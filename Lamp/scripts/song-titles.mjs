import { readFileSync, writeFileSync } from "node:fs";
import { normalizeSongKey } from "../src/games/iidx.ts";

const csv = readFileSync(new URL("../../Apple/DJDX/SampleData.csv", import.meta.url), "utf8").replace(/^\uFEFF/, "");
const rows = csv.split(/\r?\n/).filter(Boolean).slice(1).map((line) => line.split(/,(?=(?:[^"]*"[^"]*")*[^"]*$)/).map((field) => field.replace(/^"(.*)"$/, "$1").replaceAll('""', '"')));
const newest = rows.at(-1)[0];
const entries = rows.map((row) => [normalizeSongKey(row[1]), [row[1], row[0] === newest ? 1 : 0, [5, 12, 19, 26, 33].map((column) => Number(row[column]))]]);
writeFileSync(new URL("../src/games/iidx-titles.json", import.meta.url), `{\n${entries.map(([key, value]) => `${JSON.stringify(key)}:${JSON.stringify(value)}`).join(",\n")}\n}\n`);
console.log(`${entries.length} songs, newest version ${newest}`);
