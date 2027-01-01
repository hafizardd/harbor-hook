#!/usr/bin/env node
// Checks Harbor Hook's Web Demo download budgets (#254) and optionally prepares
// an exported web directory (externalized music/ folder + precompressed .br/.gz).
//
// Usage:
//   node tools/check-web-budget.mjs                        # auto: exports/web -> --pack -> --static
//   node tools/check-web-budget.mjs --pack [--preset Web]  # build .pck via godot --export-pack and audit
//   node tools/check-web-budget.mjs --dir exports/web [--prepare]
//   node tools/check-web-budget.mjs --static               # fast config & asset check (no Godot needed)

import { execFileSync, spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import zlib from "node:zlib";

const REPO_ROOT = path.resolve(import.meta.dirname, "..");
const GAME_DIR = path.join(REPO_ROOT, "game");
const PRESETS_EXAMPLE = path.join(GAME_DIR, "export_presets.example.cfg");
const PRESETS_ACTIVE = path.join(GAME_DIR, "export_presets.cfg");
const MUSIC_SRC_DIR = path.join(GAME_DIR, "assets", "audio", "music");

// Budgets from #254 (decimal MB limits, stricter than binary MiB):
const MAX_DEMO_PCK_BYTES = 7_000_000;          // <= 7.00 MB uncompressed Web Demo .pck
const MAX_BROTLI_FIRST_LOAD_BYTES = 20_000_000; // <= 20.00 MB Brotli first download
const REF_WASM_BROTLI_BYTES = 9_500_000;        // Godot 4.8 single-threaded web .wasm (~32 MB raw -> ~9.5 MB br)
const REF_JS_BROTLI_BYTES = 90_000;             // Godot web loader .js (~0.3 MB raw -> ~0.09 MB br)

const SURFACE_3D_TEXTURES = [
  "brick_smoker.png",
  "cold_tile.png",
  "concrete_quay.png",
  "ground_dabs.png",
  "loft_timber.png",
  "office_oak.png",
  "pier_planks.png",
  "proc_stone.png",
  "wall_clapboard.png",
  "wall_cold_metal.png",
];

const UNUSED_WATER_TEXTURES = [
  "water_caustics.png",
  "water_day.png",
  "water_night.png",
];

const KENNEY_COLORMAP_KITS = [
  "food-kit",
  "mini-characters",
  "pirate-kit",
  "survival-kit",
  "watercraft-kit",
];

const DEMO_MUSIC_TRACKS = [
  "menu.ogg",
  "harbor_day.ogg",
  "harbor_night.ogg",
  "fishing_calm.ogg",
  "fishing_fight.ogg",
  "fishing_legendary.ogg",
  "festival.ogg",
  "festival_spring.ogg",
  "festival_summer.ogg",
  "festival_winter.ogg",
  "storm.ogg",
  "story.ogg",
  "cooking.ogg",
];

function fmtMB(bytes) {
  return `${(bytes / 1_000_000).toFixed(2)} MB (${(bytes / 1_048_576).toFixed(2)} MiB)`;
}

function fmtKB(bytes) {
  return `${(bytes / 1024).toFixed(1)} KB`;
}

function compressBrotli(buf, quality = 11) {
  return zlib.brotliCompressSync(buf, {
    params: { [zlib.constants.BROTLI_PARAM_QUALITY]: quality },
  });
}

function compressGzip(buf) {
  return zlib.gzipSync(buf, { level: 9 });
}

function findGodot() {
  if (process.env.GODOT && fs.existsSync(process.env.GODOT)) return process.env.GODOT;
  const cmd = process.platform === "win32" ? "where" : "which";
  const res = spawnSync(cmd, ["godot"], { encoding: "utf8" });
  if (res.status === 0) {
    const first = res.stdout.trim().split(/\r?\n/)[0];
    if (first && fs.existsSync(first)) return first;
  }
  return null;
}

function parseIniSections(text) {
  const sections = {};
  let current = "";
  for (const rawLine of text.split(/\r?\n/)) {
    const line = rawLine.trim();
    if (!line || line.startsWith(";") || line.startsWith("#")) continue;
    const secMatch = line.match(/^\[(.+)\]$/);
    if (secMatch) {
      current = secMatch[1];
      sections[current] ||= {};
      continue;
    }
    const eq = line.indexOf("=");
    if (eq > 0 && current) {
      const k = line.slice(0, eq).trim();
      const v = line.slice(eq + 1).trim();
      sections[current][k] = v;
    }
  }
  return sections;
}

function unquote(val = "") {
  return val.replace(/^"(.*)"$/, "$1");
}

function parsePckEntries(buf) {
  if (buf.subarray(0, 4).toString("ascii") !== "GDPC") {
    throw new Error("Not a valid Godot .pck file (missing GDPC magic)");
  }
  const packVer = buf.readUInt32LE(4);
  let pos = packVer >= 3 ? Number(buf.readBigUInt64LE(32)) : 32 + 16 * 4;
  const fileCount = buf.readUInt32LE(pos);
  pos += 4;
  const entries = [];
  for (let i = 0; i < fileCount; i++) {
    const slen = buf.readUInt32LE(pos);
    pos += 4;
    const filePath = buf.subarray(pos, pos + slen).toString("utf8").replace(/\0+$/, "");
    pos += slen;
    pos += 8; // offset
    const size = Number(buf.readBigUInt64LE(pos));
    pos += 8 + 16 + 4; // size + md5 + flags
    entries.push({ path: filePath, size });
  }
  return entries;
}

function checkStaticConfig() {
  const failures = [];
  if (!fs.existsSync(PRESETS_EXAMPLE)) {
    failures.push(`Missing ${path.relative(REPO_ROOT, PRESETS_EXAMPLE)}`);
    return failures;
  }
  const sections = parseIniSections(fs.readFileSync(PRESETS_EXAMPLE, "utf8"));
  const webPreset = Object.values(sections).find((s) => unquote(s.name) === "Web");
  if (!webPreset) {
    failures.push('No "Web" preset found in game/export_presets.example.cfg');
  } else {
    const filter = unquote(webPreset.export_filter);
    const exclude = unquote(webPreset.exclude_filter);
    if (filter === "all_resources") {
      failures.push('Web preset should use selective export_filter (e.g. "exclude"), not "all_resources"');
    }
    if (!exclude.includes("assets/audio/music/*")) {
      failures.push('Web preset exclude_filter must exclude "assets/audio/music/*" so music loads after menu');
    }
    if (!exclude.includes("assets/textures/water_*.png")) {
      failures.push('Web preset exclude_filter must exclude "assets/textures/water_*.png"');
    }
  }

  for (const name of UNUSED_WATER_TEXTURES) {
    const p = path.join(GAME_DIR, "assets", "textures", name);
    if (fs.existsSync(p)) {
      failures.push(`Unused water texture still present in game/: ${path.relative(REPO_ROOT, p)}`);
    }
  }

  for (const name of SURFACE_3D_TEXTURES) {
    const impPath = path.join(GAME_DIR, "assets", "textures", `${name}.import`);
    if (!fs.existsSync(impPath)) {
      failures.push(`Missing 3D surface texture import: ${path.relative(REPO_ROOT, impPath)}`);
      continue;
    }
    const text = fs.readFileSync(impPath, "utf8");
    if (!/^mipmaps\/generate=true$/m.test(text)) {
      failures.push(`3D surface texture lacks mipmaps/generate=true: ${name}`);
    }
  }

  for (const kit of KENNEY_COLORMAP_KITS) {
    const impPath = path.join(GAME_DIR, "assets", "models", kit, "Textures", "colormap.png.import");
    if (!fs.existsSync(impPath)) {
      failures.push(`Missing Kenney colormap import: ${path.relative(REPO_ROOT, impPath)}`);
      continue;
    }
    const text = fs.readFileSync(impPath, "utf8");
    if (!/^compress\/mode=0$/m.test(text) || !/^process\/size_limit=256$/m.test(text)) {
      failures.push(`Kenney colormap ${kit} is not configured for lossless 256px import`);
    }
  }

  // Report static raw music size deferred from initial download.
  let musicBytes = 0;
  let musicCount = 0;
  if (fs.existsSync(MUSIC_SRC_DIR)) {
    for (const fn of fs.readdirSync(MUSIC_SRC_DIR)) {
      if (fn.endsWith(".ogg")) {
        musicBytes += fs.statSync(path.join(MUSIC_SRC_DIR, fn)).size;
        musicCount += 1;
      }
    }
  }
  console.log(`Static checks: ${failures.length === 0 ? "PASS" : "FAIL"} (${musicCount} music tracks = ${fmtMB(musicBytes)} deferred from Web .pck)`);
  return failures;
}

function auditPckFile(pckPath, label, enforceDemoBudget = true) {
  const failures = [];
  const buf = fs.readFileSync(pckPath);
  const entries = parsePckEntries(buf);
  const br = fs.existsSync(`${pckPath}.br`) ? fs.readFileSync(`${pckPath}.br`) : compressBrotli(buf, 11);
  const gz = fs.existsSync(`${pckPath}.gz`) ? fs.readFileSync(`${pckPath}.gz`) : compressGzip(buf);

  console.log(`\n=== ${label}: ${path.basename(pckPath)} ===`);
  console.log(`  Raw .pck : ${fmtMB(buf.length)} (${buf.length.toLocaleString("en-US")} B, ${entries.length} entries)`);
  console.log(`  Brotli-11: ${fmtMB(br.length)} (${br.length.toLocaleString("en-US")} B)`);
  console.log(`  Gzip-9   : ${fmtMB(gz.length)} (${gz.length.toLocaleString("en-US")} B)`);

  // Verify excluded categories are actually absent for Web Demo.
  const musicAudio = entries.filter((e) =>
    /\/imported\/(menu|harbor_day|harbor_night|fishing_calm|fishing_fight|fishing_legendary|festival|storm|story|ending)\.ogg-/.test(e.path)
  );
  if (musicAudio.length > 0) {
    failures.push(`Web .pck still contains ${musicAudio.length} bundled music track(s)`);
  }
  const waterTex = entries.filter((e) => /water_(caustics|day|night)\.png/.test(e.path));
  if (waterTex.length > 0) {
    failures.push(`Web .pck still contains ${waterTex.length} unused water texture(s)`);
  }
  if (enforceDemoBudget) {
    const lateHarborMasks = entries.filter((e) => /shore_mask_(saltbridge|kestrel)\.png/.test(e.path));
    if (lateHarborMasks.length > 0) {
      failures.push(`Web Demo .pck still contains ${lateHarborMasks.length} Chapter 4 shore mask(s)`);
    }
    const rareMorphCards = entries.filter((e) => /_(golden|albino|spotted|dusk)\.png/.test(e.path));
    if (rareMorphCards.length > 0) {
      failures.push(`Web Demo .pck still contains ${rareMorphCards.length} rare fish morph card thumbnail(s)`);
    }
    const debugFiles = entries.filter((e) => /sim_debug/.test(e.path));
    if (debugFiles.length > 0) {
      failures.push(`Web Demo .pck still contains ${debugFiles.length} sim_debug file(s)`);
    }
  }

  const top = [...entries].sort((a, b) => b.size - a.size).slice(0, 10);
  console.log("  Top 10 entries:");
  for (const e of top) {
    console.log(`    ${fmtKB(e.size).padStart(9)}  ${e.path}`);
  }

  if (enforceDemoBudget && buf.length > MAX_DEMO_PCK_BYTES) {
    failures.push(`Web Demo .pck (${fmtMB(buf.length)}) exceeds ${fmtMB(MAX_DEMO_PCK_BYTES)} budget`);
  }

  return { rawBytes: buf.length, brBytes: br.length, gzBytes: gz.length, failures };
}

function runPackCheck(presetName) {
  const godot = findGodot();
  if (!godot) {
    console.error("ERROR: godot binary not found (set GODOT=/path/to/godot or use --static)");
    process.exit(2);
  }
  const hadPresets = fs.existsSync(PRESETS_ACTIVE);
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "harbor-pck-budget-"));
  const outPck = path.join(tmpDir, `${presetName.toLowerCase().replace(/\s+/g, "_")}.pck`);
  try {
    if (!hadPresets) {
      fs.copyFileSync(PRESETS_EXAMPLE, PRESETS_ACTIVE);
    }
    execFileSync(godot, ["--headless", "--path", GAME_DIR, "--export-pack", presetName, outPck], {
      stdio: ["ignore", "pipe", "pipe"],
    });
    const isDemo = presetName === "Web";
    const res = auditPckFile(outPck, `Exported preset "${presetName}"`, isDemo);
    const estBrotliTotal = res.brBytes + REF_WASM_BROTLI_BYTES + REF_JS_BROTLI_BYTES;
    console.log(
      `  Estimated Brotli first load (.pck.br + ~9.5 MB .wasm.br + ~0.09 MB .js.br): ${fmtMB(estBrotliTotal)} (budget <= ${fmtMB(MAX_BROTLI_FIRST_LOAD_BYTES)})`
    );
    if (isDemo && estBrotliTotal > MAX_BROTLI_FIRST_LOAD_BYTES) {
      res.failures.push(`Estimated Brotli first load (${fmtMB(estBrotliTotal)}) exceeds ${fmtMB(MAX_BROTLI_FIRST_LOAD_BYTES)} budget`);
    }
    return res.failures;
  } finally {
    if (!hadPresets && fs.existsSync(PRESETS_ACTIVE)) {
      fs.unlinkSync(PRESETS_ACTIVE);
    }
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
}

function prepareWebDir(webDir, demoOnly) {
  const musicDest = path.join(webDir, "music");
  fs.mkdirSync(musicDest, { recursive: true });
  const wanted = demoOnly
    ? DEMO_MUSIC_TRACKS
    : fs.readdirSync(MUSIC_SRC_DIR).filter((f) => f.endsWith(".ogg"));
  let copied = 0;
  for (const fn of wanted) {
    const src = path.join(MUSIC_SRC_DIR, fn);
    if (fs.existsSync(src)) {
      fs.copyFileSync(src, path.join(musicDest, fn));
      copied += 1;
    }
  }
  console.log(`Prepared ${musicDest}: copied ${copied} deferred music track(s).`);

  const precompressTargets = fs
    .readdirSync(webDir)
    .filter((f) => /\.(wasm|pck|js|html|svg)$/.test(f));
  for (const fn of precompressTargets) {
    const full = path.join(webDir, fn);
    const raw = fs.readFileSync(full);
    const br = compressBrotli(raw, 11);
    const gz = compressGzip(raw);
    fs.writeFileSync(`${full}.br`, br);
    fs.writeFileSync(`${full}.gz`, gz);
    console.log(`  Precompressed ${fn}: raw=${fmtKB(raw.length)} -> .br=${fmtKB(br.length)}, .gz=${fmtKB(gz.length)}`);
  }
}

function runDirCheck(webDir, prepare, demoOnly) {
  const absDir = path.resolve(webDir);
  if (!fs.existsSync(absDir)) {
    console.error(`ERROR: directory not found: ${absDir}`);
    process.exit(2);
  }
  if (prepare) {
    prepareWebDir(absDir, demoOnly);
  }
  const failures = [];
  const pckFile = fs.readdirSync(absDir).find((f) => f.endsWith(".pck"));
  if (!pckFile) {
    failures.push(`No .pck file found in ${absDir}`);
    return failures;
  }
  const pckRes = auditPckFile(path.join(absDir, pckFile), `Web export dir (${absDir})`, true);
  failures.push(...pckRes.failures);

  // Sum first-load files (everything loaded before menu appears; excludes music/ subfolder and .br/.gz sidecars).
  let totalRaw = 0;
  let totalBr = 0;
  let totalGz = 0;
  console.log("\n=== First-load files ===");
  for (const fn of fs.readdirSync(absDir).sort()) {
    const full = path.join(absDir, fn);
    if (!fs.statSync(full).isFile()) continue;
    if (/\.(br|gz)$/.test(fn)) continue;
    if (!/\.(wasm|pck|js|html)$/.test(fn)) continue;
    const raw = fs.readFileSync(full);
    const br = fs.existsSync(`${full}.br`) ? fs.readFileSync(`${full}.br`) : compressBrotli(raw, 11);
    const gz = fs.existsSync(`${full}.gz`) ? fs.readFileSync(`${full}.gz`) : compressGzip(raw);
    totalRaw += raw.length;
    totalBr += br.length;
    totalGz += gz.length;
    console.log(`  ${fn.padEnd(28)} raw=${fmtMB(raw.length)}  br=${fmtMB(br.length)}  gz=${fmtMB(gz.length)}`);
  }
  console.log(`  ${"TOTAL FIRST LOAD".padEnd(28)} raw=${fmtMB(totalRaw)}  br=${fmtMB(totalBr)}  gz=${fmtMB(totalGz)}`);
  if (totalBr > MAX_BROTLI_FIRST_LOAD_BYTES) {
    failures.push(`Brotli first load (${fmtMB(totalBr)}) exceeds ${fmtMB(MAX_BROTLI_FIRST_LOAD_BYTES)} budget`);
  }
  return failures;
}

// --- CLI ---
const args = process.argv.slice(2);
let mode = "auto";
let dirArg = "";
let presetArg = "Web";
let prepareFlag = false;
let demoOnlyFlag = false;

for (let i = 0; i < args.length; i++) {
  const a = args[i];
  if (a === "--static") mode = "static";
  else if (a === "--pack") mode = "pack";
  else if (a === "--dir") {
    mode = "dir";
    dirArg = args[++i] || "";
  } else if (a === "--preset") {
    presetArg = args[++i] || "Web";
  } else if (a === "--prepare") {
    prepareFlag = true;
  } else if (a === "--demo-music") {
    demoOnlyFlag = true;
  } else if (a === "--help" || a === "-h") {
    console.log("Usage: node tools/check-web-budget.mjs [--static | --pack [--preset Web] | --dir <web_dir> [--prepare] [--demo-music]]");
    process.exit(0);
  }
}

const failures = checkStaticConfig();
if (mode === "auto") {
  const defaultWebDir = path.join(REPO_ROOT, "exports", "web");
  if (fs.existsSync(path.join(defaultWebDir, "index.pck"))) {
    failures.push(...runDirCheck(defaultWebDir, prepareFlag, demoOnlyFlag));
  } else if (findGodot()) {
    failures.push(...runPackCheck(presetArg));
  }
} else if (mode === "pack") {
  failures.push(...runPackCheck(presetArg));
} else if (mode === "dir") {
  failures.push(...runDirCheck(dirArg, prepareFlag, demoOnlyFlag));
}

if (failures.length > 0) {
  console.error("\nWEB_BUDGET_FAILED:");
  for (const f of failures) console.error(`  - ${f}`);
  process.exit(1);
}
console.log("\nWEB_BUDGET_OK: all checks within budget.");
