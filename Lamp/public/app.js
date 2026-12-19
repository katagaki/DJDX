const STRINGS = {
  en: {
    title: "DJDX Community",
    description: "Daily community statistics from DJDX players.",
    updated: (when) => `Updated ${when} (JST)`,
    stores: {
      ios: [["Download on the"], "App Store"],
      windows: [["Download for"], "Windows"],
      android: [["Join the"], "Android Beta"],
    },
    overview: "Overview",
    contributors: "Contributors",
    eligible: "Counted contributors",
    charts: "Published charts",
    scores: "Scores in charts",
    since: (delta, day) => `${delta} since ${day}`,
    same: (day) => `No change since ${day}`,
    breakdown: "Breakdown",
    source: "Charts by version",
    difficulty: "Charts by difficulty",
    playType: "Charts by play type",
    steps: "From first score to published",
    playerRange: (range) => `${range} players`,
    collecting: "Collecting",
    near: "Almost published",
    published: "Published",
    trend: "Daily trend",
    top: "Charts with the most players",
    players: "Players",
    empty: "The first daily snapshot is not ready yet.",
    failed: "The statistics could not be loaded. Reload the page to try again.",
  },
  ja: {
    title: "DJDX コミュニティ",
    description: "DJDXユーザーから集めた統計を毎日公開しています。",
    updated: (when) => `${when} 更新（日本時間）`,
    stores: {
      ios: ["App Store", ["からダウンロード"]],
      windows: ["Windows版", ["をダウンロード"]],
      android: ["Android版ベータ", ["に参加"]],
    },
    overview: "概要",
    contributors: "参加者",
    eligible: "集計対象の参加者",
    charts: "公開中の譜面",
    scores: "譜面のスコア数",
    since: (delta, day) => `${day}から ${delta}`,
    same: (day) => `${day}から変化なし`,
    breakdown: "内訳",
    source: "バージョン別の譜面数",
    difficulty: "難易度別の譜面数",
    playType: "プレースタイル別の譜面数",
    steps: "譜面が公開されるまで",
    playerRange: (range) => `${range.replace("+", "")}人${range.endsWith("+") ? "以上" : ""}`,
    collecting: "収集中",
    near: "まもなく公開",
    published: "公開中",
    trend: "日別推移",
    top: "プレー人数の多い譜面",
    players: "人",
    empty: "最初の集計はまだ完了していません。",
    failed: "統計を読み込めませんでした。ページを再読み込みしてください。",
  },
};
const STORES = [
  { platform: "ios", url: "https://apps.apple.com/app/id6502867123", mark: "apple" },
  { platform: "windows", url: "https://github.com/katagaki/DJDX/releases/latest", mark: "windows" },
  { platform: "android", url: "https://groups.google.com/g/djdx-testers" },
];
const VERSIONS = { 31: "EPOLIS", 32: "Pinky Crush", 33: "Sparkle Shower", 34: "ZINRAI" };

const language = navigator.languages.map((tag) => tag.slice(0, 2)).find((tag) => Object.hasOwn(STRINGS, tag)) ?? "en";
const t = STRINGS[language];
const number = new Intl.NumberFormat(language);
const signed = new Intl.NumberFormat(language, { signDisplay: "always" });
const day = (date) => new Intl.DateTimeFormat(language, { month: "short", day: "numeric", timeZone: "UTC" }).format(new Date(`${date}T00:00:00Z`));

function el(tag, className, ...children) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  node.append(...children.map((child) => (child instanceof Node ? child : String(child))));
  return node;
}

function sized(node, property, value, max) {
  node.style[property] = value > 0 ? `max(2px, ${(value / max) * 100}%)` : "0";
  return node;
}

function fitDigits(node, values) {
  node.style.setProperty("--digits", Math.max(...values.map((value) => number.format(value).length)));
  return node;
}

function section(title, body) {
  return el("section", "", el("h2", "section-header", title), body);
}

function card(title, body, className = "") {
  return el("div", `card ${className}`, el("h3", "label", title), body);
}

function sourceName(source) {
  if (source === "infinitas") return "INFINITAS";
  const version = source.replace("arcade-", "");
  return VERSIONS[version] ?? `IIDX ${version}`;
}

function badge(difficulty, level) {
  const node = el("span", `badge ${difficulty}${level ? "" : " nameonly"}`, el("span", "slash", difficulty));
  if (level) node.append(el("span", "level", level));
  return node;
}

function tile(title, key, rail, stats, previous) {
  const node = el("div", `card tile ${rail}`, el("div", "number", number.format(stats[key])), el("div", "label", title));
  if (previous) {
    const delta = stats[key] - previous[key];
    const text = delta === 0 ? t.same(day(previous.date)) : t.since(signed.format(delta), day(previous.date));
    node.append(el("div", `delta ${delta > 0 ? "up" : delta < 0 ? "down" : ""}`, text));
  }
  return node;
}

function bars(rows) {
  const max = Math.max(1, ...rows.map(({ charts }) => charts));
  return el(
    "div",
    "bars",
    ...rows.flatMap(({ name, charts, className = "" }) => [
      name instanceof Node ? name : el("span", "name", name),
      el("div", "track", sized(el("div", `fill ${className}`), "width", charts, max)),
      el("span", "number", number.format(charts)),
    ]),
  );
}

function steps(rows, minimum) {
  const stages = [
    { name: t.collecting, range: `1–${minimum - 3}`, className: "", from: 1, to: minimum - 3 },
    { name: t.near, range: `${minimum - 2}–${minimum - 1}`, className: "near", from: minimum - 2, to: minimum - 1 },
    { name: t.published, range: `${minimum}+`, className: "published", from: minimum, to: Infinity },
  ].map((stage) => {
    const buckets = rows.filter(({ players }) => parseInt(players, 10) >= stage.from && parseInt(players, 10) <= stage.to);
    return { ...stage, buckets, total: buckets.reduce((sum, { charts }) => sum + charts, 0) };
  });
  const items = stages.map(({ name, range, className, buckets, total }) =>
    el(
      "li",
      `step ${className}`,
      el("div", "stage", name),
      el(
        "div",
        "body",
        el("div", "number total", number.format(total)),
        el("div", "label", t.playerRange(range)),
        ...buckets.map(({ players, charts }) => el("div", "detail", el("span", "label", players.replace("-", "–")), el("span", "number", number.format(charts)))),
      ),
    ),
  );
  return fitDigits(el("ol", "steps", ...items), stages.map(({ total }) => total));
}

function trend(history) {
  const max = Math.max(1, ...history.map(({ charts }) => charts));
  const days = history.map((entry) => {
    const node = el("div", "day", sized(el("div", "fill"), "height", entry.charts, max));
    node.title = `${day(entry.date)}: ${number.format(entry.charts)}`;
    return node;
  });
  const plot = el("div", "trend", ...days);
  plot.setAttribute("role", "img");
  plot.setAttribute("aria-label", `${t.charts}: ${days[0].title}, ${days.at(-1).title}`);
  return el("div", "", plot, el("div", "range label", el("span", "", days[0].title), el("span", "", days.at(-1).title)));
}

function song(chart) {
  const title = el("span", `title${chart.isNew ? " new" : ""}`, el("span", "", chart.title));
  title.dataset.text = chart.title;
  return el(
    "li",
    `card song ${chart.difficulty}`,
    title,
    el("div", "meta", el("span", "label", `${sourceName(chart.source)} ${chart.playType}`), badge(chart.difficulty, chart.level)),
    el("div", "players", el("div", "number", number.format(chart.players)), el("div", "label", t.players)),
  );
}

function render(stats) {
  const previous = stats.history.at(-2);
  const updated = new Intl.DateTimeFormat(language, { dateStyle: "medium", timeStyle: "short", timeZone: "Asia/Tokyo" }).format(new Date(stats.generatedAt * 1000));
  document.getElementById("updated").textContent = t.updated(updated);

  const sections = [
    section(
      t.overview,
      fitDigits(
        el(
          "div",
          "tiles",
          tile(t.charts, "charts", "clear", stats, previous),
          tile(t.scores, "scores", "blue", stats, previous),
          tile(t.contributors, "contributors", "green", stats, previous),
          tile(t.eligible, "eligible", "orange", stats, previous),
        ),
        [stats.charts, stats.scores, stats.contributors, stats.eligible],
      ),
    ),
    section(
      t.breakdown,
      el(
        "div",
        "cards",
        card(t.difficulty, bars(stats.difficulties.map(({ difficulty, charts }) => ({ name: badge(difficulty), charts, className: difficulty })))),
        card(t.steps, steps(stats.histogram, stats.minSample)),
        card(t.source, bars(stats.sources.map(({ source, charts }) => ({ name: sourceName(source), charts })))),
        card(t.playType, bars(stats.playTypes.map(({ playType, charts }) => ({ name: playType, charts })))),
      ),
    ),
  ];
  if (stats.history.length > 1) sections.push(section(t.trend, card(t.charts, trend(stats.history))));
  if (stats.top.length > 0) sections.push(section(t.top, el("ol", "songs", ...stats.top.map(song))));
  document.getElementById("content").replaceChildren(...sections);
}

function currentPlatform() {
  if (/Android/i.test(navigator.userAgent)) return "android";
  if (/Windows/i.test(navigator.userAgent)) return "windows";
  return "ios";
}

function store({ platform, url, mark }) {
  const name = el("span", "name", ...t.stores[platform].map((part) => (Array.isArray(part) ? el("small", "", part[0]) : part)));
  const link = el("a", `store${mark ? "" : " beta"}${platform === currentPlatform() ? " current" : ""}`, name);
  if (mark) link.prepend(el("span", `mark ${mark}`));
  link.href = url;
  link.draggable = false;
  return link;
}

function showMessage(message) {
  document.getElementById("content").replaceChildren(el("div", "card empty", message));
}

async function load() {
  document.documentElement.lang = language;
  document.title = t.title;
  document.querySelector('meta[name="description"]').content = t.description;
  document.getElementById("badges").replaceChildren(...STORES.map(store));
  try {
    const response = await fetch("/v1/stats.json");
    if (response.status === 404) return showMessage(t.empty);
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    render(await response.json());
  } catch {
    showMessage(t.failed);
  }
}

load();
