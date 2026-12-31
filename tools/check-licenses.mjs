// Every asset the game ships has a source and a license (#107).
//   node tools/check-licenses.mjs
// Fails when a file under game/assets or game/ui/fonts is named by no row of
// game/assets/CREDITS.md, when a row names nothing that exists, when a license
// other than CC0, CC-BY, OFL or our own shows up, or when a license text is gone.
import fs from "node:fs";
import path from "node:path";

const root = path.resolve(import.meta.dirname, "..");
const assets = path.join(root, "game/assets");
const problems = [];
const walk = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) =>
  e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
const rel = (f) => path.relative(assets, f).replaceAll("\\", "/");

const files = [...walk(assets), ...walk(path.join(root, "game/ui/fonts"))].map(rel)
  .filter((f) => !/\.(import|uid)$|(^|\/)(License[^/]*|OFL[^/]*)\.txt$|^CREDITS\.md$/.test(f));

// A row's first cell names files in backticks: a folder "x/", a file, or "x/*.png".
// After a path, a bare file name is in the same folder.
const claims = [];
const section = { title: "" };
for (const line of fs.readFileSync(path.join(assets, "CREDITS.md"), "utf8").split(/\r?\n/)) {
  if (line.startsWith("## ")) section.title = line;
  if (!line.startsWith("| `")) continue;
  const cells = line.split("|").map((c) => c.trim());
  let dir = "";
  for (const [, name] of cells[1].matchAll(/`([^`]+)`/g)) {
    const full = name.includes("/") ? name : dir + name;
    dir = full.slice(0, full.lastIndexOf("/") + 1);
    claims.push({ full, line, ours: /original/i.test(section.title) || /original to harbor hook/i.test(line) });
  }
}
const matches = (claim, file) => claim.endsWith("/") ? file.startsWith(claim)
  : new RegExp("^" + claim.replace(/[.+?^${}()|[\]\\]/g, "\\$&").replaceAll("*", "[^/]*") + "$").test(file);

for (const file of files) {
  if (!claims.some((c) => matches(c.full, file))) problems.push(`no credit for ${file}`);
}
for (const c of claims) {
  if (!files.some((f) => matches(c.full, f))) problems.push(`CREDITS.md names ${c.full}, which does not exist`);
  if (!c.ours && !/CC0|CC-BY|OFL/.test(c.line)) problems.push(`no allowed license for ${c.full}`);
  if (/\bNC\b|\bND\b|NonCommercial|NoDeriv/i.test(c.line)) problems.push(`${c.full} may not be sold`);
}
for (const kit of fs.readdirSync(path.join(assets, "models"))) {
  if (!fs.existsSync(path.join(assets, "models", kit, "License.txt"))) problems.push(`models/${kit} lost its License.txt`);
}
// The credits screen has to name every font and outside author.
const screen = fs.readFileSync(path.join(root, "game/data/credits.json"), "utf8");
for (const who of ["Kenney", "Quaternius", "Nunito", "Alfa Slab One", "Patrick Hand", "GeneralUser GS", "Godot Engine"]) {
  if (!screen.includes(who)) problems.push(`the credits screen does not name ${who}`);
}
if (problems.length) {
  console.error(problems.join("\n"));
  process.exit(1);
}
console.log(`LICENSES_OK: ${files.length} files, ${claims.length} credits.`);
