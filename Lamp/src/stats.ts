import { ELIGIBLE_SCORES, MIN_CONTRIBUTOR_AGE_SECONDS, MIN_SAMPLE } from "./eligibility";
import type { Env } from "./env";
import { DIFFICULTIES, PLAY_TYPES } from "./games/iidx";
import titles from "./games/iidx-titles.json";
import { nowSeconds } from "./http";

export const STATS_KEY = "stats.json";
const HISTORY_DAYS = 90;
const TOP_CHARTS = 10;
const JST_OFFSET_SECONDS = 9 * 3600;

export interface ChartGroup {
  game: string;
  source: string;
  play_type: string;
  difficulty: string;
  n: number;
  charts: number;
}

interface TopRow {
  game: string;
  source: string;
  song_key: string;
  play_type: string;
  difficulty: string;
  n: number;
}

export interface Tally {
  charts: number;
  scores: number;
}

export interface HistoryEntry extends Tally {
  date: string;
  contributors: number;
  eligible: number;
}

type SongEntry = [title: string, isNew: number, levels: number[]];

export function dateInJapan(seconds: number): string {
  return new Date((seconds + JST_OFFSET_SECONDS) * 1000).toISOString().slice(0, 10);
}

export function histogramBucket(n: number): string {
  if (n < 5) return String(n);
  return n < 10 ? "5-9" : "10+";
}

export function summarizeCharts(groups: ChartGroup[]) {
  const total: Tally = { charts: 0, scores: 0 };
  const sources = new Map<string, { game: string; source: string } & Tally>();
  const difficulties = new Map<string, Tally>(DIFFICULTIES.map((name) => [name, { charts: 0, scores: 0 }]));
  const playTypes = new Map<string, Tally>(PLAY_TYPES.map((name) => [name, { charts: 0, scores: 0 }]));
  const histogram = new Map<string, number>(["1", "2", "3", "4", "5-9", "10+"].map((bucket) => [bucket, 0]));

  for (const { game, source, play_type, difficulty, n, charts } of groups) {
    const bucket = histogramBucket(n);
    histogram.set(bucket, histogram.get(bucket)! + charts);
    const sourceKey = `${game}/${source}`;
    const sourceTally = sources.get(sourceKey) ?? { game, source, charts: 0, scores: 0 };
    sources.set(sourceKey, sourceTally);
    if (n < MIN_SAMPLE) continue;
    for (const tally of [total, sourceTally, difficulties.get(difficulty), playTypes.get(play_type)]) {
      if (!tally) continue;
      tally.charts += charts;
      tally.scores += charts * n;
    }
  }

  return {
    ...total,
    sources: [...sources.values()].sort((a, b) => b.charts - a.charts || a.source.localeCompare(b.source)),
    difficulties: [...difficulties].map(([difficulty, tally]) => ({ difficulty, ...tally })),
    playTypes: [...playTypes].map(([playType, tally]) => ({ playType, ...tally })),
    histogram: [...histogram].map(([players, charts]) => ({ players, charts })),
  };
}

export function appendHistory(history: HistoryEntry[], entry: HistoryEntry): HistoryEntry[] {
  return [...history.filter(({ date }) => date < entry.date), entry].slice(-HISTORY_DAYS);
}

function describeChart(row: TopRow) {
  const song = (titles as unknown as Record<string, SongEntry>)[row.song_key];
  const level = row.play_type === "SP" ? song?.[2][DIFFICULTIES.indexOf(row.difficulty as (typeof DIFFICULTIES)[number])] : undefined;
  return {
    game: row.game,
    source: row.source,
    title: song?.[0] ?? row.song_key,
    isNew: song?.[1] === 1,
    playType: row.play_type,
    difficulty: row.difficulty,
    level: level || null,
    players: row.n,
  };
}

export async function rebuildStats(env: Env): Promise<void> {
  const generatedAt = nowSeconds();
  const cutoff = generatedAt - MIN_CONTRIBUTOR_AGE_SECONDS;
  const charts = `SELECT s.game, s.source, s.song_key, s.play_type, s.difficulty, COUNT(*) AS n ${ELIGIBLE_SCORES} GROUP BY 1, 2, 3, 4, 5`;
  const [contributorRows, groupRows, topRows] = await env.DB.batch([
    env.DB.prepare("SELECT COUNT(*) AS contributors, COALESCE(SUM(created_at <= ?), 0) AS eligible FROM contributors WHERE excluded = 0").bind(cutoff),
    env.DB.prepare(`SELECT game, source, play_type, difficulty, n, COUNT(*) AS charts FROM (${charts}) GROUP BY 1, 2, 3, 4, 5`).bind(cutoff),
    env.DB.prepare(`${charts} HAVING n >= ${MIN_SAMPLE} ORDER BY n DESC, s.song_key, s.source, s.play_type, s.difficulty LIMIT ${TOP_CHARTS}`).bind(cutoff),
  ]);
  const { contributors, eligible } = contributorRows!.results[0] as { contributors: number; eligible: number };
  const summary = summarizeCharts(groupRows!.results as ChartGroup[]);
  const previous = await env.SNAPSHOTS.get(STATS_KEY);
  const history = previous ? (await previous.json<{ history: HistoryEntry[] }>()).history : [];

  const stats = {
    version: 1,
    generatedAt,
    minSample: MIN_SAMPLE,
    contributors,
    eligible,
    ...summary,
    top: (topRows!.results as TopRow[]).map(describeChart),
    history: appendHistory(history, { date: dateInJapan(generatedAt), contributors, eligible, charts: summary.charts, scores: summary.scores }),
  };
  await env.SNAPSHOTS.put(STATS_KEY, JSON.stringify(stats), { httpMetadata: { contentType: "application/json; charset=utf-8" } });
}
