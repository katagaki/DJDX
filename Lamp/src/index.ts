import { issueChallenge } from "./auth";
import type { Env } from "./env";
import { HttpError, errorResponse, json, nowSeconds } from "./http";
import { purgeExpiredIPWindows } from "./iplimit";
import { limitByIP, today } from "./limits";
import { log } from "./log";
import { isPublicPath, servePage } from "./pages";
import { handleAdmin } from "./routes/admin";
import { deleteSelf, deleteWithCode, enroll, heartbeat, purgeInactiveContributors } from "./routes/contributors";
import { submitReport } from "./routes/reports";
import { uploadScores } from "./routes/scores";
import { rebuildAllSnapshots, serveSnapshot } from "./snapshots";
import { STATS_KEY } from "./stats";

const INACTIVITY_LIMIT_SECONDS = 180 * 86400;
const CLOSED_REPORT_RETENTION_SECONDS = 90 * 86400;
const DAILY_REBUILD_CRON = "0 20 * * *";

async function route(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  const { pathname } = url;
  const method = request.method;

  if (pathname === "/admin" || pathname.startsWith("/admin/")) return handleAdmin(request, env, url);

  if (method === "GET" || method === "HEAD") {
    if (isPublicPath(pathname)) return servePage(request, env, "public, max-age=300");
    if (pathname === "/v1/stats.json") return serveSnapshot(request, env, STATS_KEY);
    const snapshot = pathname.match(/^\/v1\/snapshots\/((?:index)|(?:[a-z]+\/[a-z0-9-]+))\.json$/);
    if (snapshot) return serveSnapshot(request, env, `${snapshot[1]}.json`);
  }

  if (method === "POST" && pathname === "/v1/challenge") {
    await limitByIP(request, env, "challenge");
    return json(await issueChallenge(env));
  }
  if (method === "POST" && pathname === "/v1/contributors") return enroll(request, env);
  if (method === "DELETE" && pathname === "/v1/contributors/me") return deleteSelf(request, env);
  if (method === "POST" && pathname === "/v1/heartbeat") return heartbeat(request, env);
  if (method === "POST" && pathname === "/v1/deletions") return deleteWithCode(request, env);
  if (method === "POST" && pathname === "/v1/scores") return uploadScores(request, env);
  if (method === "POST" && pathname === "/v1/reports") return submitReport(request, env);

  throw new HttpError(404, "not_found");
}

async function runScheduled(cron: string, env: Env): Promise<void> {
  await env.DB.batch([
    env.DB.prepare("DELETE FROM challenges WHERE expires_at <= ?").bind(nowSeconds()),
    env.DB.prepare("DELETE FROM usage_counters WHERE day < ?").bind(today() - 2),
    env.DB.prepare("DELETE FROM reports WHERE status != 'open' AND resolved_at < ?").bind(nowSeconds() - CLOSED_REPORT_RETENTION_SECONDS),
    purgeExpiredIPWindows(env),
  ]);
  if (cron !== DAILY_REBUILD_CRON) return;
  await purgeInactiveContributors(env, INACTIVITY_LIMIT_SECONDS);
  await rebuildAllSnapshots(env);
}

export default {
  async fetch(request, env): Promise<Response> {
    const started = Date.now();
    const url = new URL(request.url);
    const fields = {
      ray: request.headers.get("CF-Ray"),
      method: request.method,
      path: url.pathname,
      country: request.cf?.country,
      userAgent: request.headers.get("User-Agent"),
    };
    try {
      const response = await route(request, env);
      log.info("request", { ...fields, status: response.status, durationMs: Date.now() - started });
      return response;
    } catch (error) {
      const response = errorResponse(error);
      if (error instanceof HttpError) {
        const entry = { ...fields, status: response.status, code: error.code, message: error.message, durationMs: Date.now() - started };
        if (error.status >= 500) log.error("request", error, entry);
        else log.warn("request", entry);
      } else {
        log.error("request", error, { ...fields, status: response.status, durationMs: Date.now() - started });
      }
      return response;
    }
  },

  async scheduled(controller, env, ctx): Promise<void> {
    ctx.waitUntil(
      (async () => {
        const started = Date.now();
        const fields = { cron: controller.cron, scheduledTime: new Date(controller.scheduledTime).toISOString() };
        try {
          await runScheduled(controller.cron, env);
          log.info("scheduled", { ...fields, durationMs: Date.now() - started });
        } catch (error) {
          log.error("scheduled", error, { ...fields, durationMs: Date.now() - started });
          throw error;
        }
      })(),
    );
  },
} satisfies ExportedHandler<Env>;
