// Live refresh for the WakaTime numbers.
//
// The page arrives with a snapshot already rendered by the Lean build. This
// script fetches the public share feeds, and when anything changed it rebuilds
// the rows by cloning the page's own <template> elements, filling the slots
// marked data-slot. It writes no markup of its own, and every rule it applies
// (names, aliases, thresholds, colours, logos) comes from the page's config,
// which the build generates from the same Lean values as the snapshot.

const config = JSON.parse(document.getElementById("config").textContent);
const REFRESH_MS = 15 * 60 * 1000;

const $ = (selector) => document.querySelector(selector);
const field = (name) => document.querySelector(`[data-field="${name}"]`);
const list = (name) => document.querySelector(`[data-list="${name}"]`);
const template = (id) => document.getElementById(`tpl-${id}`).content.firstElementChild.cloneNode(true);

// Formatting, matching Site/Data.lean.
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const group = (n) => Math.floor(n).toLocaleString("en-US");
function duration(seconds) {
  const minutes = Math.floor(seconds / 60);
  const h = Math.floor(minutes / 60);
  const m = minutes % 60;
  return h === 0 ? `${m}m` : `${group(h)}h ${String(m).padStart(2, "0")}m`;
}
const wholeHours = (seconds) => group(seconds / 3600);
function monthYear(date) {
  const [y, m] = date.split("-");
  return MONTHS[Number(m) - 1] ? `${MONTHS[Number(m) - 1]} ${y}` : date;
}
function longDate(date) {
  const [y, m, d] = date.split("-");
  return MONTHS[Number(m) - 1] && d ? `${Number(d)} ${MONTHS[Number(m) - 1]} ${y}` : date;
}
const pct = (x) => String(Math.round(x * 100) / 100);
const pad2 = (n) => String(n).padStart(2, "0");
const HEX = /^#(?:[0-9a-f]{3}|[0-9a-f]{6})$/i;

// Feeds.
async function feed(id) {
  const response = await fetch(`${config.shareBase}${id}.json`, { cache: "no-store" });
  if (!response.ok) throw new Error(`WakaTime answered ${response.status}`);
  const body = await response.json();
  if (!body || typeof body.data !== "object" || body.data === null) throw new Error("WakaTime sent an unexpected response");
  return body.data;
}

function clean(data, minSeconds = 60) {
  if (!Array.isArray(data)) return [];
  const items = [];
  for (const entry of data) {
    if (!entry || typeof entry.name !== "string") continue;
    const raw = entry.name.trim();
    const name = config.aliases[raw] ?? raw;
    const seconds = Number(entry.total_seconds);
    if (!name || config.ignored.includes(raw) || config.ignored.includes(name)) continue;
    if (!Number.isFinite(seconds)) continue;
    items.push({ name, seconds, color: HEX.test(entry.color ?? "") ? entry.color : undefined });
  }
  // Add up names that the aliases made the same (cleanItems in Lean): busiest
  // first, so a merged item keeps the colour of its larger part.
  const merged = [];
  for (const it of items.sort((a, b) => b.seconds - a.seconds)) {
    const seen = merged.find((m) => m.name === it.name);
    if (seen) seen.seconds += it.seconds;
    else merged.push(it);
  }
  return merged.filter((it) => it.seconds >= minSeconds && it.seconds >= 60).sort((a, b) => b.seconds - a.seconds);
}

// Each feed's link light: waiting, then its response time or a failure.
function linkState(name, state, text) {
  const node = document.querySelector(`[data-feed="${name}"]`);
  if (!node) return;
  node.dataset.state = state;
  node.querySelector("b").textContent = text;
}

async function timedFeed(name) {
  linkState(name, "wait", "···");
  const started = performance.now();
  try {
    const data = await feed(config.feeds[name]);
    linkState(name, "ok", `${Math.round(performance.now() - started)} ms`);
    return data;
  } catch (error) {
    linkState(name, "fail", "unavailable");
    throw error;
  }
}

async function load() {
  const names = ["summary", "languages", "editors", "systems", "categories"];
  const results = await Promise.allSettled(names.map(timedFeed));
  const failed = results.find((r) => r.status === "rejected");
  if (failed) throw failed.reason;
  const [summary, languages, editors, systems, categories] = results.map((r) => r.value);
  const total = summary.grand_total ?? {};
  const range = summary.range ?? {};
  const best = summary.best_day;
  return {
    totalSeconds: Number(total.total_seconds_including_other_language ?? total.total_seconds ?? 0),
    dailyAverageSeconds: Number(total.daily_average_including_other_language ?? total.daily_average ?? 0),
    start: String(range.start ?? "").slice(0, 10),
    end: String(range.end ?? "").slice(0, 10),
    days: Number(range.days_including_holidays ?? 0),
    bestDay: best && typeof best.date === "string" ? [best.date, Number(best.total_seconds)] : null,
    languages: clean(languages, config.minListedSeconds),
    editors: clean(editors, config.minListedSeconds),
    systems: clean(systems),
    categories: clean(categories).slice(0, config.categoryLimit),
  };
}

// Colours and logos, matching Site/Page.lean.
const paletteAt = (i) => config.palette[i % config.palette.length];
const languageLogo = (name) => config.languageNames[name.toLowerCase()];
function matchLogo(table, name) {
  const lower = name.toLowerCase();
  const hit = table.find(([keys]) => keys.some((k) => lower.includes(k)));
  return hit ? hit[1] : undefined;
}
function visual(id, item, i) {
  const base = item.color ?? paletteAt(i);
  const brand = id && config.brands[id];
  return brand ? (brand.mono ? base : brand.color) : base;
}
function initials(name) {
  const cs = [...name.replace(/ /g, "")];
  return cs.length ? cs[0].toUpperCase() + (cs[1] ?? "") : "?";
}
function logo(id, name) {
  if (id) {
    const node = template("icon");
    node.querySelector("use").setAttribute("href", `icons.svg#${id}`);
    return node;
  }
  const node = template("initials");
  node.textContent = initials(name);
  return node;
}

function row(kind, { name, value, style, seconds, logoNode, rank }) {
  const node = template(kind);
  node.setAttribute("style", style);
  node.dataset.name = name;
  node.dataset.seconds = String(Math.round(seconds));
  node.title = `${name}: ${value}`;
  node.querySelector('[data-slot="name"]').textContent = name;
  const valueSlot = node.querySelector('[data-slot="value"]');
  if (valueSlot) valueSlot.textContent = value;
  node.querySelector('[data-slot="logo"]').replaceWith(logoNode);
  const rankSlot = node.querySelector('[data-slot="rank"]');
  if (rankSlot) rankSlot.textContent = rank ?? "";
  return node;
}
const rowStyle = (color, i, extra = "") => `--c:${color};--i:${i};${extra}`;

// Replace a list's rows only when they differ, so an unchanged refresh does
// not replay the entrance animations.
function signature(nodes) {
  return nodes.map((n) => `${n.getAttribute("style")}|${n.dataset.name ?? ""}|${n.textContent}`).join("\n");
}
function update(container, nodes, keep = 0) {
  if (container.hasAttribute("data-sortable")) nodes = ordered(nodes);
  const current = [...container.children].slice(keep);
  if (signature(current) === signature(nodes)) return false;
  current.forEach((n) => n.remove());
  container.append(...nodes);
  return true;
}
function setText(name, text) {
  const node = field(name);
  if (node && node.textContent !== text) node.textContent = text;
}

function odometer(value) {
  const node = field("total");
  if (node.getAttribute("aria-label") === value) return;
  node.setAttribute("aria-label", value);
  let p = 0;
  node.replaceChildren(...[...value].map((c) => {
    if (!/\d/.test(c)) {
      const sep = document.createElement("span");
      sep.textContent = c;
      return sep;
    }
    const digit = template("digit");
    digit.firstElementChild.setAttribute("style", `--p:${p++};transform:translateY(-${Number(c) + 10}em)`);
    return digit;
  }));
}

// How many of the waffle's 100 squares each item gets; the same sums, in the
// same order, as waffleCounts in Site/Page.lean.
function waffleCounts(items) {
  const total = items.reduce((sum, it) => sum + it.seconds, 0);
  if (total <= 0) return items.map(() => 0);
  const shares = items.map((it) => (it.seconds / total) * 100);
  const counts = shares.map((x) => Math.max(1, Math.floor(x)));
  const sum = counts.reduce((a, b) => a + b, 0);
  if (sum < 100) {
    const frac = (x) => x - Math.floor(x);
    const order = shares.map((x, i) => [x, i]).filter(([x]) => x >= 1)
      .sort(([a, i], [b, j]) => (frac(a) > frac(b) || (frac(a) === frac(b) && i <= j) ? -1 : 1)).map(([, i]) => i);
    for (const i of order.slice(0, 100 - sum)) counts[i] += 1;
  } else {
    for (let n = 0; n < sum - 100; n++) {
      let big = 0;
      counts.forEach((c, i) => { if (c > counts[big]) big = i; });
      counts[big] -= 1;
    }
  }
  return counts;
}


function render(s) {
  setText("range", `${longDate(s.start)} – ${longDate(s.end)}`);
  setText("days-sub", `since ${longDate(s.start)}`);
  setText("daily", duration(s.dailyAverageSeconds));
  setText("days", group(s.days));
  setText("best", s.bestDay ? duration(s.bestDay[1]) : "—");
  setText("best-sub", s.bestDay ? `on ${longDate(s.bestDay[0])}` : "");
  setText("languages-count", `${s.languages.length} tracked`);
  setText("editors-count", `${s.editors.length} tracked`);
  setText("categories-count", `top ${s.categories.length}`);
  odometer(wholeHours(s.totalSeconds));

  // Both log axes, as in Site/Page.lean: 1h to 1,000h, further if an item
  // passes it; every item keeps a sliver so it shows.
  const axisTop = (items) => Math.max(1000, 10 ** Math.ceil(Math.log10(Math.max(1, ...items.map((it) => it.seconds / 3600))))) * 3600;
  const logPos = (sec, top, floor = 1.5) => Math.max(floor, (Math.log10(Math.max(1, sec / 3600)) / Math.log10(Math.max(10, top / 3600))) * 100);
  const axisTicks = (top) => [1, 10, 100, 1000, 10000, 100000].filter((h) => h * 3600 <= top);

  // Languages: horizontal lollipops under one axis; the marks' places go on
  // the body and the labels are redrawn if a decade is added.
  const langTop = axisTop(s.languages);
  const langBody = document.getElementById("languages-body");
  const langTicks = axisTicks(langTop);
  for (let i = 0; i < 6; i++) {
    const h = langTicks[i];
    if (h) langBody?.style.setProperty(`--t${i + 1}`, `${pct((Math.log10(h) / Math.log10(langTop / 3600)) * 100)}%`);
    else langBody?.style.removeProperty(`--t${i + 1}`);
  }
  const langAxis = document.getElementById("languages-axis");
  const labels = langTicks.map((h) => `${group(h)}h`);
  if (langAxis && [...langAxis.children].map((n) => n.textContent).join() !== labels.join()) {
    langAxis.replaceChildren(...labels.map((text, i) => {
      const label = document.createElement("span");
      label.setAttribute("style", `--t:var(--t${i + 1})`);
      label.textContent = text;
      return label;
    }));
  }
  list("languages").style.setProperty("--rows", String(Math.max(1, s.languages.length)));
  update(list("languages"), s.languages.map((it, i) => {
    const id = languageLogo(it.name);
    return row("language", { name: it.name, value: duration(it.seconds), seconds: it.seconds, logoNode: logo(id, it.name), rank: pad2(i + 1),
      style: rowStyle(visual(id, it, i), i, `--w:${pct(logPos(it.seconds, langTop))}%`) });
  }));

  // Editors: vertical bars with their gridlines.
  const edTop = axisTop(s.editors);
  update(list("ticks"), axisTicks(edTop).map((h) => {
    const tick = template("tick");
    tick.setAttribute("style", `--y:${pct(logPos(h * 3600, edTop))}%`);
    tick.firstElementChild.textContent = `${group(h)}h`;
    return tick;
  }));
  list("editors").parentElement.style.setProperty("--n", String(Math.max(1, s.editors.length)));
  update(list("editors"), s.editors.map((it, i) => {
    const id = matchLogo(config.editorKeys, it.name);
    return row("editor", { name: it.name, value: duration(it.seconds), seconds: it.seconds, logoNode: logo(id, it.name),
      style: rowStyle(visual(id, it, i), i, `--w:${pct(logPos(it.seconds, edTop))}%`) });
  }));
  update(list("editor-legend"), s.editors.map((it, i) => {
    const id = matchLogo(config.editorKeys, it.name);
    return row("legend", { name: it.name, value: duration(it.seconds), seconds: it.seconds, logoNode: logo(id, it.name),
      style: rowStyle(visual(id, it, i), i) });
  }));

  // The waffle's legend shows each system's hours.
  update(list("systems"), s.systems.map((it, i) => {
    const id = matchLogo(config.osKeys, it.name);
    return row("legend", { name: it.name, value: duration(it.seconds), seconds: it.seconds, logoNode: logo(id, it.name),
      style: rowStyle(visual(id, it, i), i) });
  }));
  // The waffle: a colour strip the 100 squares look through, laid out A–Z;
  // counts and colours by hours (waffleRuns and waffleStyle in Lean).
  const counts = waffleCounts(s.systems);
  const runs = s.systems.map((it, i) => ({ it, i })).sort((a, b) => {
    const x = a.it.name.toLowerCase();
    const y = b.it.name.toLowerCase();
    return x < y ? -1 : x > y ? 1 : 0;
  });
  const tone = (c) => `oklch(from ${c} clamp(var(--tone-min),l,var(--tone-max)) min(c,var(--chroma-max)) h)`;
  let k = 0;
  const stops = runs.map(({ it, i }) => {
    const color = visual(matchLogo(config.osKeys, it.name), it, i);
    const stop = `${tone(color)} ${pct((k / 101) * 100)}% ${pct(((k + counts[i]) / 101) * 100)}%`;
    k += counts[i];
    return stop;
  });
  const waffleGrid = list("waffle");
  if (runs.length) {
    const first = visual(matchLogo(config.osKeys, runs[0].it.name), runs[0].it, runs[0].i);
    waffleGrid.style.setProperty("--seq", `linear-gradient(90deg,${stops.join(",")},${tone(first)} ${pct((100 / 101) * 100)}% 100%)`);
  }
  update(list("waffle"), runs.length ? Array.from({ length: 100 }, (_, n) => {
    const square = template("part");
    square.setAttribute("style", `--i:${n}`);
    return square;
  }) : []);

  // The stacked strip and its legend.
  const catTotal = s.categories.reduce((sum, it) => sum + it.seconds, 0);
  update(list("stack"), s.categories.map((it, i) => {
    const part = template("part");
    part.setAttribute("style", rowStyle(paletteAt(i), i, `--w:${pct(catTotal ? (it.seconds / catTotal) * 100 : 0)}%`));
    part.dataset.name = it.name;
    part.dataset.seconds = String(Math.round(it.seconds));
    part.title = `${it.name}: ${duration(it.seconds)}`;
    return part;
  }));
  update(list("categories"), s.categories.map((it, i) =>
    row("legend", { name: it.name, value: duration(it.seconds), seconds: it.seconds, logoNode: template("swatch"),
      style: rowStyle(paletteAt(i), i) })));
}

// Sorting: every list shows A–Z by default (as the page is built), or by
// hours on request. The waffle keeps its hours order: its shape is laid out
// from it.
let sortBy = "name";
const byName = (a, b) => {
  const x = a.dataset.name.toLowerCase();
  const y = b.dataset.name.toLowerCase();
  return x < y ? -1 : x > y ? 1 : 0;
};
const byHours = (a, b) => Number(b.dataset.seconds) - Number(a.dataset.seconds);
const ordered = (nodes) => [...nodes].sort(sortBy === "name" ? byName : byHours);
function sortAll() {
  for (const container of document.querySelectorAll("[data-sortable]")) container.append(...ordered(container.children));
}
const sorter = $(".sort");
sorter.hidden = false;
sorter.addEventListener("click", (event) => {
  const button = event.target.closest("button[data-sort]");
  if (!button) return;
  sortBy = button.dataset.sort;
  for (const b of sorter.querySelectorAll("button")) b.setAttribute("aria-pressed", String(b === button));
  sortAll();
});

// Sync state.
const status = $("#status");
const statusLabel = $("#status-label");
const syncButton = $("#sync");
const alertBox = $("#alert");
syncButton.hidden = false;
let busy = false;
let lastSync = 0;

function setState(state, label) {
  status.dataset.state = state;
  statusLabel.textContent = label;
}

async function refresh() {
  if (busy) return;
  busy = true;
  syncButton.disabled = true;
  syncButton.setAttribute("aria-busy", "true");
  const previous = status.dataset.state;
  setState("syncing", "Syncing");
  try {
    render(await load());
    alertBox.hidden = true;
    setState("live", "Live");
    lastSync = Date.now();
    const now = new Date();
    setText("synced", `Synced ${now.toISOString().slice(11, 16)} UTC`);
  } catch (error) {
    const reason = error instanceof Error ? error.message : "unknown error";
    alertBox.textContent = previous === "live"
      ? `Couldn't refresh from WakaTime (${reason}). Showing the last numbers it sent.`
      : `Couldn't reach WakaTime (${reason}). Showing the snapshot from the last build.`;
    alertBox.hidden = false;
    setState("offline", previous === "live" ? "Stale" : "Snapshot");
  } finally {
    busy = false;
    syncButton.disabled = false;
    syncButton.removeAttribute("aria-busy");
  }
}

// Ship's clock, in UTC.
function tick() {
  const now = new Date();
  setText("clock", now.toISOString().slice(11, 19));
  setText("date", `UTC · ${longDate(now.toISOString().slice(0, 10))}`);
}
tick();
setInterval(tick, 1000);

syncButton.addEventListener("click", () => void refresh());
void refresh();
setInterval(() => {
  if (document.visibilityState === "visible") void refresh();
}, REFRESH_MS);
// A tab left in the background catches up when it is looked at again.
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible" && Date.now() - lastSync > REFRESH_MS) void refresh();
});
