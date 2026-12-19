import { describe, expect, it } from "vitest";
import { appendHistory, dateInJapan, summarizeCharts } from "../src/stats";

const group = (source: string, play_type: string, difficulty: string, n: number, charts: number) => ({ game: "iidx", source, play_type, difficulty, n, charts });

describe("summarizeCharts", () => {
  const summary = summarizeCharts([
    group("infinitas", "SP", "HYPER", 1, 7),
    group("arcade-34", "SP", "HYPER", 4, 3),
    group("arcade-34", "SP", "HYPER", 5, 2),
    group("arcade-34", "DP", "ANOTHER", 12, 1),
  ]);

  it("counts only charts with enough players towards the totals", () => {
    expect(summary).toMatchObject({ charts: 3, scores: 22 });
    expect(summary.playTypes).toEqual([{ playType: "SP", charts: 2, scores: 10 }, { playType: "DP", charts: 1, scores: 12 }]);
  });

  it("keeps sources and difficulties without published charts", () => {
    expect(summary.sources.map(({ source, charts }) => [source, charts])).toEqual([["arcade-34", 3], ["infinitas", 0]]);
    expect(summary.difficulties.find(({ difficulty }) => difficulty === "BEGINNER")).toEqual({ difficulty: "BEGINNER", charts: 0, scores: 0 });
  });

  it("puts every chart in the histogram", () => {
    expect(summary.histogram.map(({ charts }) => charts)).toEqual([7, 0, 0, 3, 2, 1]);
  });
});

describe("history", () => {
  const entry = (date: string, charts: number) => ({ date, contributors: 1, eligible: 1, charts, scores: 0 });

  it("replaces an entry from the same day and keeps 90 days", () => {
    expect(appendHistory([entry("2026-12-18", 1), entry("2026-12-19", 2)], entry("2026-12-19", 3)).map(({ charts }) => charts)).toEqual([1, 3]);
    const long = Array.from({ length: 90 }, (_, i) => entry(dateInJapan(i * 86400), i));
    expect(appendHistory(long, entry("2026-12-19", 99))).toHaveLength(90);
  });

  it("uses the Japanese date", () => {
    expect(dateInJapan(Date.UTC(2026, 11, 18, 20) / 1000)).toBe("2026-12-19");
  });
});
