// Collects every English text of the game into game/locale/harbor.pot (#114).
//   node tools/i18n-collect.mjs            write the template
//   node tools/i18n-collect.mjs --check    fail when the template is out of date,
//                                          or a translation misses a text or a value
//   node tools/i18n-collect.mjs --missing  list what game/locale/id.po still needs
// A string that is no text for the player goes into game/locale/not_text.txt.
import fs from "node:fs";
import path from "node:path";

const root = path.resolve(import.meta.dirname, "../game");
const locale = path.join(root, "locale");
const SKIP_CODE = /sim_debug|_bench|play_log|scripts\/loc\.gd|dev_mode|dev_overlay/;
// Files whose one-word strings are words for the player, not node names.
const WORDS_IN = /^(ui\/|sim\/|scripts\/(harbor_hud|harbor_spike|main_menu|photo_mode|hud_motion|cutscene_player|world_labels|fishing\/fishing_(hud|controller|lure)|fishing\/fish_fight|fishing\/catch_tag))/;
// Data fields the player reads.
const FIELDS = new Set(("name short_name short title description label text tagline specialty hint bonus bonus_short clue condition_summary banner role location bio gift_note " +
  "heart_bonus_short tip quest_label message flavor effect group cast reel strike fight result enough note where gives speaker place next buyer_name species_name trait species_label source ask thing line who recap card_tip wide_text").split(" "));
const NOT_IN = { "data/cutscenes.json": /^(?!title$)/, "data/tutorial.json": /^place$/, "data/staff.json": /^role$/ };
// Words made from ids with capitalize().
const FROM_IDS = ("Spring Summer Autumn Winter Shallow Mid Deep Normal Golden Albino Melanistic Giant Finesse Strength Instinct Trader Skipper Deckhand Mechanic Cook Processor Clerk Crew " +
  "Provision Rod Reel Line Engine Hull Sonar Winch Lights Common Uncommon Rare Epic Legendary Dawn Day Night Any " +
  "Sales Wages Overhead Trips Smoking Repairs Freight Storms Building Hiring Pots Dishes Spoiled").split(" ");

const found = new Map(); // text -> Set of places
const add = (text, where) => {
  if (!/\p{L}/u.test(text.replace(/%[-+0-9.]*[sdfx]/g, ""))) return;
  if (!found.has(text)) found.set(text, new Set());
  found.get(text).add(where);
};

const walk = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) =>
  e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
const rel = (f) => path.relative(root, f).replaceAll("\\", "/");
const unescape = (s) => s.replace(/\\(.)/gs, (_, c) => ({ n: "\n", t: "\t" })[c] ?? c);

function collectCode(file) {
  const name = rel(file);
  const src = fs.readFileSync(file, "utf8").replaceAll("\r\n", "\n");
  const literal = /"""[\s\S]*?"""|#[^\n]*|([&^$%]?)"((?:[^"\\]|\\[\s\S])*)"/g;
  for (const m of src.matchAll(literal)) {
    if (m[2] === undefined || m[1]) continue;
    const text = unescape(m[2]);
    const before = src.slice(src.lastIndexOf("\n", m.index) + 1, m.index);
    const after = src.slice(m.index + m[0].length, m.index + m[0].length + 3);
    if (/Loc\.[tf]\($/.test(before)) { add(text, name); continue; }
    if (/push_\w+\(|print\w*\(|\.name = |find_child\(|get_node\w*\(|has_node\(|preload\(|load\(|set_meta\($|get_meta\($|has_signal|emit_signal|play_sfx\($|\.get\($|\[$|_shader_parameter\(|theme_\w+_override\($|@export|call\($/.test(before) && !/\["?$|, \["?$/.test(before.slice(-3))) {
      if (!/ /.test(text) || /push_|print/.test(before)) continue;
    }
    if (/^(res|user):\/\/|^#[0-9a-f]{6}|\.(png|json|gd|ogg|tscn|log|glb|cfg)$/.test(text)) continue;
    if (/^\s*:/.test(after) && !/ /.test(text)) continue; // a dictionary key
    // The text of these calls is always for the player.
    if (/(popup|_pill|_ledger_stat)\([^"]*$/.test(before)) { add(text, name); continue; }
    const words = text.replace(/%[-+0-9.]*[sdfx]/g, "").trim();
    if (!/\p{L}{2,}/u.test(words)) continue;
    if (/ /.test(words)) { if (/\p{L}{2,} |[ (]\p{L}{2,}/u.test(words) && !/^[a-z_]+(, ?[a-z_]+)+$/.test(words) && !/[a-z]_[a-z]/.test(words)) add(text, name); continue; }
    if (/^[A-Z]{4,}$/.test(words) && !/^(GDSHADER|HTTP)/.test(words)) { add(text, name); continue; } // a painted sign
    if (WORDS_IN.test(name) && /^[A-Z][a-z]+[.!?:]?$|^[A-Z]{3,}$|^[A-Z][a-z]+(-[a-z]+)+$/.test(words)) add(text, name);
  }
}

function collectData(value, file, key = "") {
  if (Array.isArray(value)) { for (const v of value) collectData(v, file, key); return; }
  if (value && typeof value === "object") {
    for (const [k, v] of Object.entries(value)) collectData(v, file, k);
    return;
  }
  if (typeof value !== "string" || value === "" || NOT_IN[file]?.test(key)) return;
  if ((FIELDS.has(key) || /^\d+$/.test(key)) && !/^[a-z]+(_[a-z0-9]+)*$/.test(value)) add(value, file);
}

function collectScene(file) {
  const src = fs.readFileSync(file, "utf8");
  for (const m of src.matchAll(/^(?:text|tooltip_text|placeholder_text) = "((?:[^"\\]|\\[\s\S])*)"/gm)) add(unescape(m[1]), rel(file));
}

for (const dir of ["scripts", "ui", "sim", "autoload"])
  for (const f of walk(path.join(root, dir))) if (f.endsWith(".gd") && !SKIP_CODE.test(rel(f))) collectCode(f);
for (const f of walk(path.join(root, "data"))) if (f.endsWith(".json")) collectData(JSON.parse(fs.readFileSync(f, "utf8")), rel(f));
for (const f of walk(path.join(root, "scenes"))) if (f.endsWith(".tscn")) collectScene(f);
for (const w of [...FROM_IDS, "At Sea"]) add(w, "ids");

const quote = (s) => '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"';
const skipFile = path.join(locale, "not_text.txt");
const notText = new Set(fs.existsSync(skipFile) ? fs.readFileSync(skipFile, "utf8").split(/\r?\n/).filter((l) => l && !l.startsWith("## ")).map(unescape) : []);
const keys = [...found.keys()].filter((k) => !notText.has(k)).sort((a, b) => {
  const [x, y] = [[...found.get(a)].sort()[0], [...found.get(b)].sort()[0]];
  return x < y ? -1 : x > y ? 1 : a < b ? -1 : 1;
});
const pot = 'msgid ""\nmsgstr ""\n"Content-Type: text/plain; charset=UTF-8\\n"\n' +
  keys.map((k) => `\n#: ${[...found.get(k)].sort().slice(0, 3).join(" ")}\nmsgid ${quote(k)}\nmsgstr ""\n`).join("");

function readPo(file) {
  const out = new Map();
  const src = fs.readFileSync(file, "utf8").replaceAll("\r\n", "\n");
  const joined = (s) => [...s.matchAll(/"((?:[^"\\]|\\[\s\S])*)"/g)].map((m) => unescape(m[1])).join("");
  for (const m of src.matchAll(/^msgid ((?:"(?:[^"\\]|\\.)*"\n?)+)msgstr ((?:"(?:[^"\\]|\\.)*"\n?)+)/gm)) out.set(joined(m[1]), joined(m[2]));
  out.delete("");
  return out;
}

// The values a translation uses must exist in the English line, with the same type.
function badValues(id, str) {
  const specs = (s) => [...s.replaceAll("%%", "").matchAll(/%(?:(\d+)\$)?([-+0-9.]*[sdfx])/g)].map((m) => [m[1], m[2]]);
  const [a, b] = [specs(id), specs(str)];
  if (b.some(([n]) => n)) return b.some(([n, t]) => !n || a[n - 1]?.[1] !== t);
  if (a.length !== b.length || a.some(([, t], i) => t !== b[i][1])) return true;
  const names = (s) => [...s.matchAll(/\{\w+\}/g)].map((m) => m[0]).sort().join();
  return names(id) !== names(str);
}

const potFile = path.join(locale, "harbor.pot");
const poFile = path.join(locale, "id.po");
const missing = () => { const po = fs.existsSync(poFile) ? readPo(poFile) : new Map(); return keys.filter((k) => !po.get(k)); };
if (process.argv.includes("--missing")) {
  for (const k of missing()) console.log(quote(k));
} else if (process.argv.includes("--check")) {
  let bad = 0;
  const fail = (msg) => { console.error(msg); bad++; };
  if (fs.readFileSync(potFile, "utf8").replaceAll("\r\n", "\n") !== pot) fail("harbor.pot is out of date: run node tools/i18n-collect.mjs");
  if (fs.existsSync(poFile)) {
    const po = readPo(poFile);
    for (const k of missing()) fail(`id.po has no text for ${quote(k)}`);
    for (const [k, v] of po) if (v && badValues(k, v)) fail(`id.po has other values than English: ${quote(k)} -> ${quote(v)}`);
  }
  if (bad) process.exit(1);
  console.log(`Checked ${keys.length} texts.`);
} else {
  fs.writeFileSync(potFile, pot);
  console.log(`Wrote ${keys.length} texts to game/locale/harbor.pot`);
}
