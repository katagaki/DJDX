import type { Env } from "./env";

const PAGE_HEADERS = {
  "Content-Security-Policy": "default-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "no-referrer",
};

const PUBLIC_PATHS = /^\/(?:|app\.css|app\.js|icon\.png|og\.png|fonts\/[A-Za-z-]+\.(?:ttf|woff2)|badges\/[a-z]+\.svg)$/;

export function isPublicPath(pathname: string): boolean {
  return PUBLIC_PATHS.test(pathname);
}

export async function servePage(request: Request, env: Env, cacheControl: string): Promise<Response> {
  const asset = await env.ASSETS.fetch(request);
  const response = new Response(asset.body, asset);
  for (const [name, value] of Object.entries(PAGE_HEADERS)) response.headers.set(name, value);
  response.headers.set("Cache-Control", cacheControl);
  return response;
}
