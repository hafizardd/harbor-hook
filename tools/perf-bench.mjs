#!/usr/bin/env node
// Single-command performance benchmark runner for Harbor Hook (#255).
// Zero external npm dependencies (Node.js ESM). Supports:
//   - Desktop Godot `--bench=<mode>` matrix runner (paired runs after warmup)
//   - Optional web runner (Playwright if installed, else zero-dep Chrome CDP)
//   - GPU clock/power/utilization telemetry via `nvidia-smi` when available
//   - JSON report + clean Markdown summary & baseline comparison table
//   - Configurable draw-call, freeze-ms, node-count and FPS budget enforcement
//
// Examples:
//   node tools/perf-bench.mjs --suite=quick
//   node tools/perf-bench.mjs --suite=standard --runs=2 --warmup-runs=1 --out-dir=/tmp/bench
//   node tools/perf-bench.mjs --benches=m11,m11_night,m11_winter_3d --compare=/tmp/before/results.json
//   node tools/perf-bench.mjs --mode=web --web-dir=exports/web --benches=m11,m11_hud,fishing
//   node tools/perf-bench.mjs --headless --suite=quick --runs=1 --warmup-runs=0 --duration=0.3 --warmup=0.1

import { execFile, execFileSync, spawn } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const GAME_DIR = path.join(ROOT, "game");

const SUITES = {
  quick: ["m11", "m11_night", "m11_hud", "fishing"],
  standard: [
    "m11",
    "m11_night",
    "m11_hud",
    "m11_tier1",
    "m11_winter",
    "m11_storm",
    "m11_panels",
    "m11_walk",
    "m11_saltbridge",
    "m11_kestrel",
    "fishing",
  ],
  seasons: ["m11_spring_3d", "m11_summer_3d", "m11_autumn_3d", "m11_winter_3d"],
  shaders: ["m11", "m11_night", "m11_winter_3d", "m11_storm_3d"],
  presets: ["m11_hud", "fishing"],
};

function parseArgs(argv) {
  const opts = {
    suite: "standard",
    benches: null,
    presets: null,
    runs: 2,
    warmupRuns: 1,
    warmupSec: null,
    durationSec: null,
    resolution: "1280x720",
    mode: "desktop", // desktop | web | both
    webDir: path.join(ROOT, "exports", "web"),
    godot: process.env.GODOT || "godot",
    headless: false,
    nvidia: "auto", // auto | on | off
    outDir: path.join(os.tmpdir(), "harbor-perf-bench"),
    compare: null,
    timeoutSec: 120,
    budgetDrawCalls: 400,
    budgetFreezeMs: 400,
    budgetNodeCount: 5000,
    budgetFpsMin: 0,
    failBudget: true,
    label: "",
    help: false,
  };
  for (const arg of argv) {
    if (arg === "--help" || arg === "-h") opts.help = true;
    else if (arg === "--headless") opts.headless = true;
    else if (arg === "--nvidia") opts.nvidia = "on";
    else if (arg === "--no-nvidia") opts.nvidia = "off";
    else if (arg === "--no-fail-budget") opts.failBudget = false;
    else if (arg.startsWith("--suite=")) opts.suite = arg.slice(8);
    else if (arg.startsWith("--benches=")) opts.benches = arg.slice(10).split(",").map((s) => s.trim()).filter(Boolean);
    else if (arg.startsWith("--presets=")) opts.presets = arg.slice(10).split(",").map((s) => s.trim()).filter(Boolean);
    else if (arg.startsWith("--runs=")) opts.runs = Math.max(1, Number(arg.slice(7)));
    else if (arg.startsWith("--warmup-runs=")) opts.warmupRuns = Math.max(0, Number(arg.slice(14)));
    else if (arg.startsWith("--warmup=")) opts.warmupSec = Number(arg.slice(9));
    else if (arg.startsWith("--duration=")) opts.durationSec = Number(arg.slice(11));
    else if (arg.startsWith("--resolution=")) opts.resolution = arg.slice(13);
    else if (arg.startsWith("--mode=")) opts.mode = arg.slice(7);
    else if (arg.startsWith("--web-dir=")) opts.webDir = path.resolve(arg.slice(10));
    else if (arg.startsWith("--godot=")) opts.godot = arg.slice(8);
    else if (arg.startsWith("--out-dir=")) opts.outDir = path.resolve(arg.slice(10));
    else if (arg.startsWith("--compare=")) opts.compare = path.resolve(arg.slice(10));
    else if (arg.startsWith("--timeout=")) opts.timeoutSec = Math.max(15, Number(arg.slice(10)));
    else if (arg.startsWith("--budget-draw-calls=")) opts.budgetDrawCalls = Number(arg.slice(20));
    else if (arg.startsWith("--budget-freeze-ms=")) opts.budgetFreezeMs = Number(arg.slice(19));
    else if (arg.startsWith("--budget-node-count=")) opts.budgetNodeCount = Number(arg.slice(20));
    else if (arg.startsWith("--budget-fps-min=")) opts.budgetFpsMin = Number(arg.slice(17));
    else if (arg.startsWith("--label=")) opts.label = arg.slice(8);
    else {
      console.error(`Unknown argument: ${arg}`);
      process.exit(2);
    }
  }
  if (!opts.benches) {
    if (!SUITES[opts.suite]) {
      console.error(`Unknown suite '${opts.suite}'. Available: ${Object.keys(SUITES).join(", ")}`);
      process.exit(2);
    }
    opts.benches = [...SUITES[opts.suite]];
  }
  if (!opts.presets) {
    opts.presets = opts.suite === "presets" ? ["low", "medium", "high"] : ["high"];
  }
  return opts;
}

function printHelp() {
  console.log(`Harbor Hook performance benchmark runner (#255)

Usage: node tools/perf-bench.mjs [options]

Suites (--suite=<name>):
  quick      ${SUITES.quick.join(", ")}
  standard   ${SUITES.standard.join(", ")}
  seasons    ${SUITES.seasons.join(", ")}
  shaders    ${SUITES.shaders.join(", ")}
  presets    ${SUITES.presets.join(", ")} across low/medium/high

Options:
  --benches=a,b,...         Explicit benchmark modes (overrides --suite)
  --presets=low,medium,high Graphics presets to test (default: high)
  --runs=<N>                Measured runs per case (default: 2)
  --warmup-runs=<N>         Discarded warmup runs before measuring (default: 1)
  --warmup=<sec>            Override in-bench warmup seconds
  --duration=<sec>          Override in-bench sampling seconds
  --resolution=WxH          Desktop/web viewport size (default: 1280x720)
  --mode=desktop|web|both   Runner target (default: desktop)
  --web-dir=<path>          Exported web directory (default: exports/web)
  --godot=<path>            Godot binary (default: $GODOT or godot)
  --headless                Run desktop Godot headless
  --nvidia / --no-nvidia    Force or disable WSL NVIDIA D3D12 env vars
  --out-dir=<path>          Output directory for results.json and report.md
  --compare=<results.json>  Compare current run against a baseline JSON file
  --label=<text>            Optional label recorded in results.json / report.md
  --timeout=<sec>           Per-run timeout in seconds (default: 120)

Budgets (exit code 1 on breach unless --no-fail-budget):
  --budget-draw-calls=<N>   Max draw calls (default: 400; 0 disables)
  --budget-freeze-ms=<N>    Max longest_freeze_ms (default: 400; 0 disables)
  --budget-node-count=<N>   Max node_count (default: 5000; 0 disables)
  --budget-fps-min=<N>      Min fps_avg (default: 0 = disabled)
  --no-fail-budget          Report breaches without failing exit code`);
}

function findNvidiaSmi() {
  for (const candidate of ["/usr/lib/wsl/lib/nvidia-smi", "nvidia-smi"]) {
    try {
      execFileSync(candidate, ["--version"], { stdio: "ignore", timeout: 3000 });
      return candidate;
    } catch {
      // try next
    }
  }
  return null;
}

const GPU_QUERY_ARGS = [
  "--query-gpu=name,pstate,clocks.current.graphics,clocks.max.graphics,power.draw,utilization.gpu,temperature.gpu",
  "--format=csv,noheader,nounits",
];

function parseGpuLine(out) {
  const line = String(out || "").trim().split(/\r?\n/)[0];
  if (!line) return null;
  const [name, pstate, clockMhz, maxClockMhz, powerW, utilPct, tempC] = line.split(",").map((s) => s.trim());
  return {
    name,
    pstate,
    clock_mhz: Number(clockMhz) || 0,
    max_clock_mhz: Number(maxClockMhz) || 0,
    power_w: Number(powerW) || 0,
    util_pct: Number(utilPct) || 0,
    temp_c: Number(tempC) || 0,
  };
}

function sampleGpu(nvidiaSmi) {
  if (!nvidiaSmi) return null;
  try {
    const out = execFileSync(nvidiaSmi, GPU_QUERY_ARGS, { encoding: "utf8", timeout: 4000 });
    return parseGpuLine(out);
  } catch {
    return null;
  }
}

// Non-blocking GPU sample for intervals: synchronous nvidia-smi calls on WSL can
// block Node while a benchmark renders, starving stdout/close events into timeouts.
function sampleGpuAsync(nvidiaSmi) {
  return new Promise((resolve) => {
    if (!nvidiaSmi) {
      resolve(null);
      return;
    }
    try {
      execFile(nvidiaSmi, GPU_QUERY_ARGS, { encoding: "utf8", timeout: 4000 }, (err, stdout) => {
        resolve(err ? null : parseGpuLine(stdout));
      });
    } catch {
      resolve(null);
    }
  });
}

function startGpuSampler(nvidiaSmi, samples) {
  if (!nvidiaSmi) return null;
  let inFlight = false;
  const timer = setInterval(() => {
    if (inFlight) return;
    inFlight = true;
    sampleGpuAsync(nvidiaSmi)
      .then((s) => {
        if (s) samples.push(s);
      })
      .catch(() => {})
      .finally(() => {
        inFlight = false;
      });
  }, 2500);
  timer.unref();
  return timer;
}

function gitHeadInfo() {
  try {
    const sha = execFileSync("git", ["rev-parse", "--short", "HEAD"], { cwd: ROOT, encoding: "utf8" }).trim();
    const branch = execFileSync("git", ["rev-parse", "--abbrev-ref", "HEAD"], { cwd: ROOT, encoding: "utf8" }).trim();
    return { sha, branch };
  } catch {
    return { sha: "unknown", branch: "unknown" };
  }
}

function buildDesktopEnv(opts, nvidiaSmi, userDataDir) {
  const env = { ...process.env, XDG_DATA_HOME: userDataDir };
  const hasWslLib = fs.existsSync("/usr/lib/wsl/lib");
  const useNvidia = !opts.headless && (opts.nvidia === "on" || (opts.nvidia === "auto" && hasWslLib && nvidiaSmi));
  if (useNvidia) {
    env.GALLIUM_DRIVER = "d3d12";
    env.MESA_D3D12_DEFAULT_ADAPTER_NAME = "NVIDIA";
    env.LD_LIBRARY_PATH = env.LD_LIBRARY_PATH ? `/usr/lib/wsl/lib:${env.LD_LIBRARY_PATH}` : "/usr/lib/wsl/lib";
    // Isolate Mesa's disk cache per run. A shared cache on WSLg D3D12 can be left
    // corrupt/locked by another Godot process, stalling later runs indefinitely.
    env.MESA_SHADER_CACHE_DISABLE = "1";
    // Do not force vblank_mode=0 here: the in-bench code turns desktop vsync off,
    // and the WSL D3D12 driver rejects/oscillates on the override.
  }
  return env;
}

function runDesktopSingle(opts, bench, preset, nvidiaSmi) {
  const userDataDir = fs.mkdtempSync(path.join(os.tmpdir(), "harbor-bench-xdg-"));
  const env = buildDesktopEnv(opts, nvidiaSmi, userDataDir);
  const args = ["--path", GAME_DIR];
  if (opts.headless) {
    args.push("--headless");
  } else {
    args.push("--rendering-driver", "opengl3", "--audio-driver", "Dummy", "--resolution", opts.resolution);
  }
  args.push("--", `--bench=${bench}`, `--bench-preset=${preset}`);
  if (opts.warmupSec !== null) args.push(`--bench-warmup=${opts.warmupSec}`);
  if (opts.durationSec !== null) args.push(`--bench-duration=${opts.durationSec}`);

  return new Promise((resolve, reject) => {
    const startedAt = Date.now();
    const gpuSamples = [];
    let stdout = "";
    let stderr = "";
    let settled = false;

    const proc = spawn(opts.godot, args, { env, stdio: ["ignore", "pipe", "pipe"] });
    const gpuTimer = startGpuSampler(nvidiaSmi, gpuSamples);

    const timeout = setTimeout(() => {
      if (settled) return;
      settled = true;
      if (gpuTimer) clearInterval(gpuTimer);
      proc.kill("SIGKILL");
      cleanupDir(userDataDir);
      const tail = `${stdout}\n${stderr}`.split(/\r?\n/).slice(-10).join("\n");
      reject(
        new Error(`Timeout after ${opts.timeoutSec}s running desktop bench '${bench}' (${preset}).\nTail:\n${tail}`)
      );
    }, opts.timeoutSec * 1000);
    timeout.unref();

    proc.stdout.on("data", (chunk) => {
      stdout += chunk.toString();
    });
    proc.stderr.on("data", (chunk) => {
      stderr += chunk.toString();
    });
    proc.on("error", (err) => {
      if (settled) return;
      settled = true;
      clearTimeout(timeout);
      if (gpuTimer) clearInterval(gpuTimer);
      cleanupDir(userDataDir);
      reject(err);
    });
    proc.on("close", (code) => {
      if (settled) return;
      settled = true;
      clearTimeout(timeout);
      if (gpuTimer) clearInterval(gpuTimer);
      cleanupDir(userDataDir);

      const combined = `${stdout}\n${stderr}`;
      const match = combined.match(/^HARBOR_BENCH\s+(\{.*\})\s*$/m);
      if (!match) {
        reject(
          new Error(
            `No HARBOR_BENCH line from '${bench}' (${preset}), exit=${code}.\nTail:\n${combined.split(/\r?\n/).slice(-20).join("\n")}`
          )
        );
        return;
      }
      let parsed;
      try {
        parsed = JSON.parse(match[1]);
      } catch (e) {
        reject(new Error(`Invalid HARBOR_BENCH JSON for '${bench}': ${e.message}`));
        return;
      }
      const leaks = /leaked at exit|Pages in use exist at exit|were never freed|ObjectDB instances were leaked/.test(combined);
      const scriptErrors = /SCRIPT ERROR|Parse Error|Compile Error/.test(combined);
      resolve({
        ...parsed,
        runner: opts.headless ? "desktop-headless" : "desktop",
        wall_ms: Date.now() - startedAt,
        exit_code: code,
        leaks,
        script_errors: scriptErrors,
        gpu_telemetry: summarizeGpu(gpuSamples),
      });
    });
  });
}

function summarizeGpu(samples) {
  if (!samples.length) return null;
  const avg = (arr) => Number((arr.reduce((a, b) => a + b, 0) / arr.length).toFixed(1));
  const max = (arr) => Number(Math.max(...arr).toFixed(1));
  return {
    name: samples[0].name,
    samples: samples.length,
    clock_mhz_avg: avg(samples.map((s) => s.clock_mhz)),
    clock_mhz_max: max(samples.map((s) => s.clock_mhz)),
    power_w_avg: avg(samples.map((s) => s.power_w)),
    power_w_max: max(samples.map((s) => s.power_w)),
    util_pct_avg: avg(samples.map((s) => s.util_pct)),
    temp_c_max: max(samples.map((s) => s.temp_c)),
  };
}

function cleanupDir(dir) {
  try {
    fs.rmSync(dir, { recursive: true, force: true, maxRetries: 3, retryDelay: 150 });
  } catch {
    // ignore cleanup failures
  }
}

function findChrome() {
  const candidates = [
    process.env.CHROME,
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
    "C:/Program Files/Google/Chrome/Application/chrome.exe",
    "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
  ].filter(Boolean);
  return candidates.find((p) => fs.existsSync(p)) || null;
}

async function startStaticServer(webDir) {
  const mime = {
    ".html": "text/html",
    ".js": "text/javascript",
    ".wasm": "application/wasm",
    ".pck": "application/octet-stream",
    ".png": "image/png",
    ".svg": "image/svg+xml",
    ".json": "application/json",
  };
  const server = http.createServer((req, res) => {
    const clean = path.basename(new URL(req.url, "http://127.0.0.1").pathname) || "index.html";
    const file = path.join(webDir, clean);
    if (!fs.existsSync(file)) {
      res.writeHead(404).end();
      return;
    }
    res.writeHead(200, {
      "Content-Type": mime[path.extname(file)] ?? "application/octet-stream",
      "Cross-Origin-Opener-Policy": "same-origin",
      "Cross-Origin-Embedder-Policy": "require-corp",
    });
    fs.createReadStream(file).pipe(res);
  });
  await new Promise((ok) => server.listen(0, "127.0.0.1", ok));
  return { server, port: server.address().port };
}

async function runWebSingle(opts, bench, preset, port, nvidiaSmi) {
  const [w, h] = opts.resolution.split("x").map(Number);
  const params = new URLSearchParams({ bench, bench_preset: preset });
  if (opts.warmupSec !== null) params.set("bench_warmup", String(opts.warmupSec));
  if (opts.durationSec !== null) params.set("bench_duration", String(opts.durationSec));
  const url = `http://127.0.0.1:${port}/index.html?${params.toString()}`;

  // Prefer Playwright when available in the environment; fall back to zero-dep Chrome CDP.
  let playwright = null;
  try {
    playwright = await import("playwright");
  } catch {
    playwright = null;
  }

  const startedAt = Date.now();
  const gpuSamples = [];
  const gpuTimer = startGpuSampler(nvidiaSmi, gpuSamples);

  try {
    if (playwright?.chromium) {
      const browser = await playwright.chromium.launch({ headless: true, args: ["--mute-audio"] });
      try {
        const page = await browser.newPage({ viewport: { width: w || 1280, height: h || 720 } });
        await page.goto(url, { waitUntil: "domcontentloaded", timeout: opts.timeoutSec * 1000 });
        await page.waitForFunction(() => Boolean(window.harborBench), null, { timeout: opts.timeoutSec * 1000 });
        const result = await page.evaluate(() => window.harborBench);
        return {
          ...result,
          runner: "web-playwright",
          wall_ms: Date.now() - startedAt,
          exit_code: 0,
          leaks: false,
          script_errors: false,
          gpu_telemetry: summarizeGpu(gpuSamples),
        };
      } finally {
        await browser.close();
      }
    }

    const chrome = findChrome();
    if (!chrome) {
      throw new Error("Web runner requested, but neither Playwright nor Chrome/Chromium was found.");
    }
    const profile = fs.mkdtempSync(path.join(os.tmpdir(), "harbor-bench-chrome-"));
    const cdpPort = 22000 + Math.floor(Math.random() * 18000);
    const proc = spawn(
      chrome,
      [
        "--headless=new",
        `--user-data-dir=${profile}`,
        `--remote-debugging-port=${cdpPort}`,
        `--window-size=${w || 1280},${h || 720}`,
        "--mute-audio",
        "--no-first-run",
        "about:blank",
      ],
      { stdio: "ignore" }
    );
    let ws;
    try {
      let wsUrl = null;
      for (let i = 0; i < 60 && !wsUrl; i++) {
        try {
          const targets = await (await fetch(`http://127.0.0.1:${cdpPort}/json`)).json();
          wsUrl = targets.find((t) => t.type === "page")?.webSocketDebuggerUrl ?? null;
        } catch {
          await new Promise((r) => setTimeout(r, 300));
        }
      }
      if (!wsUrl) throw new Error("Chrome CDP did not respond");
      ws = await new Promise((ok, no) => {
        const s = new WebSocket(wsUrl);
        s.onopen = () => ok(s);
        s.onerror = no;
      });
      let reqId = 0;
      const pending = new Map();
      ws.onmessage = (ev) => {
        const msg = JSON.parse(ev.data);
        if (msg.id && pending.has(msg.id)) {
          pending.get(msg.id)(msg);
          pending.delete(msg.id);
        }
      };
      const send = (method, p = {}) =>
        new Promise((ok, no) => {
          const id = ++reqId;
          pending.set(id, (d) => (d.error ? no(new Error(JSON.stringify(d.error))) : ok(d.result)));
          ws.send(JSON.stringify({ id, method, params: p }));
        });
      await send("Page.enable");
      await send("Runtime.enable");
      await send("Emulation.setDeviceMetricsOverride", {
        width: w || 1280,
        height: h || 720,
        deviceScaleFactor: 1,
        mobile: false,
      });
      await send("Page.navigate", { url });
      const deadline = Date.now() + opts.timeoutSec * 1000;
      let benchResult = null;
      while (Date.now() < deadline && !benchResult) {
        await new Promise((r) => setTimeout(r, 500));
        const ev = await send("Runtime.evaluate", {
          expression: "window.harborBench ? JSON.stringify(window.harborBench) : ''",
          returnByValue: true,
        });
        if (ev?.result?.value) benchResult = JSON.parse(ev.result.value);
      }
      if (!benchResult) throw new Error(`Web bench '${bench}' timed out after ${opts.timeoutSec}s`);
      return {
        ...benchResult,
        runner: "web-cdp",
        wall_ms: Date.now() - startedAt,
        exit_code: 0,
        leaks: false,
        script_errors: false,
        gpu_telemetry: summarizeGpu(gpuSamples),
      };
    } finally {
      if (ws) ws.close();
      proc.kill();
      cleanupDir(profile);
    }
  } finally {
    if (gpuTimer) clearInterval(gpuTimer);
  }
}

function median(values) {
  if (!values.length) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid];
}

function round1(n) {
  return Number((Number(n) || 0).toFixed(1));
}

function aggregateRuns(runs) {
  const first = runs[0];
  return {
    key: `${first.runner}:${first.bench}:${first.preset}`,
    runner: first.runner,
    bench: first.bench,
    preset: first.preset,
    hud_visible: Boolean(first.hud_visible),
    season: first.season ?? "",
    weather: first.weather ?? "",
    harbor: first.harbor ?? "",
    viewport: first.viewport ?? "",
    renderer: first.renderer ?? "",
    run_count: runs.length,
    fps_avg: round1(median(runs.map((r) => r.fps_avg))),
    fps_1pct_low: round1(median(runs.map((r) => r.fps_1pct_low))),
    frame_ms_p99: round1(median(runs.map((r) => r.frame_ms_p99))),
    frame_ms_max: round1(Math.max(...runs.map((r) => r.frame_ms_max))),
    longest_freeze_ms: round1(Math.max(...runs.map((r) => r.longest_freeze_ms))),
    load_ms: round1(median(runs.map((r) => r.load_ms))),
    draw_calls_max: Math.max(...runs.map((r) => r.draw_calls_max)),
    draw_calls_avg: round1(median(runs.map((r) => r.draw_calls_avg))),
    primitives_max: Math.max(...runs.map((r) => r.primitives_max)),
    node_count: Math.max(...runs.map((r) => r.node_count)),
    leaks: runs.some((r) => r.leaks),
    script_errors: runs.some((r) => r.script_errors),
    states_visited: first.states_visited ?? undefined,
    panels_toured: first.panels_toured ?? undefined,
    panel_open_ms_max:
      first.panel_open_ms_max !== undefined
        ? round1(Math.max(...runs.map((r) => r.panel_open_ms_max ?? 0)))
        : undefined,
    runs,
  };
}

function evaluateBudgets(row, opts) {
  const breaches = [];
  if (row.leaks) breaches.push("exit leaks detected");
  if (row.script_errors) breaches.push("script errors detected");
  if (opts.budgetDrawCalls > 0 && row.draw_calls_max > opts.budgetDrawCalls) {
    breaches.push(`draw_calls_max ${row.draw_calls_max} > ${opts.budgetDrawCalls}`);
  }
  if (opts.budgetFreezeMs > 0 && row.longest_freeze_ms > opts.budgetFreezeMs) {
    breaches.push(`longest_freeze_ms ${row.longest_freeze_ms} > ${opts.budgetFreezeMs}`);
  }
  if (opts.budgetNodeCount > 0 && row.node_count > opts.budgetNodeCount) {
    breaches.push(`node_count ${row.node_count} > ${opts.budgetNodeCount}`);
  }
  if (opts.budgetFpsMin > 0 && row.fps_avg < opts.budgetFpsMin) {
    breaches.push(`fps_avg ${row.fps_avg} < ${opts.budgetFpsMin}`);
  }
  return breaches;
}

function fmtDelta(cur, base, higherIsBetter = true, unit = "") {
  if (base === undefined || base === null || base === 0) return "—";
  const diff = cur - base;
  const pct = (diff / Math.abs(base)) * 100;
  const sign = diff > 0 ? "+" : "";
  const good = higherIsBetter ? diff >= 0 : diff <= 0;
  const tag = Math.abs(pct) < 1.0 ? "" : good ? " (better)" : " (worse)";
  return `${sign}${diff.toFixed(1)}${unit} (${sign}${pct.toFixed(1)}%)${tag}`;
}

function formatMarkdown(report, baselineReport) {
  const lines = [];
  lines.push(`# Harbor Hook Performance Benchmark Report${report.meta.label ? ` — ${report.meta.label}` : ""}`);
  lines.push("");
  lines.push(`- **Date:** ${report.meta.timestamp}`);
  lines.push(`- **Commit:** \`${report.meta.git.sha}\` (${report.meta.git.branch})`);
  lines.push(`- **Mode:** ${report.meta.mode}${report.meta.headless ? " (headless)" : ""} · **Resolution:** ${report.meta.resolution} · **Runs:** ${report.meta.runs} measured after ${report.meta.warmup_runs} warmup`);
  if (report.meta.gpu_start) {
    const g = report.meta.gpu_start;
    lines.push(`- **GPU:** ${g.name} (start: ${g.pstate}, ${g.clock_mhz}/${g.max_clock_mhz} MHz, ${g.power_w} W, ${g.temp_c}°C)`);
  }
  lines.push(
    `- **Budgets:** draw_calls <= ${report.meta.budgets.draw_calls_max || "off"}, freeze <= ${report.meta.budgets.longest_freeze_ms || "off"} ms, nodes <= ${report.meta.budgets.node_count || "off"}${report.meta.budgets.fps_min ? `, fps >= ${report.meta.budgets.fps_min}` : ""}`
  );
  lines.push("");
  lines.push("| Bench | Preset | HUD | FPS avg | 1% low | p99 ms | Max ms | Freeze ms | Load ms | Draws max (avg) | Prims max | Nodes | Status |");
  lines.push("| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |");
  for (const row of report.summary) {
    const status = row.breaches.length === 0 ? "PASS" : `FAIL (${row.breaches.join("; ")})`;
    lines.push(
      `| \`${row.bench}\` | ${row.preset} | ${row.hud_visible ? "on" : "off"} | ${row.fps_avg.toFixed(1)} | ${row.fps_1pct_low.toFixed(1)} | ${row.frame_ms_p99.toFixed(1)} | ${row.frame_ms_max.toFixed(1)} | ${row.longest_freeze_ms.toFixed(1)} | ${row.load_ms.toFixed(0)} | ${row.draw_calls_max} (${row.draw_calls_avg.toFixed(1)}) | ${row.primitives_max} | ${row.node_count} | ${status} |`
    );
  }

  if (baselineReport?.summary?.length) {
    const baseByKey = new Map(baselineReport.summary.map((r) => [r.key, r]));
    lines.push("");
    lines.push(`## Comparison vs Baseline (\`${baselineReport.meta?.git?.sha ?? "unknown"}\`${baselineReport.meta?.label ? ` — ${baselineReport.meta.label}` : ""})`);
    lines.push("");
    lines.push("| Bench | Preset | Base FPS | New FPS | FPS Delta | Base p99 ms | New p99 ms | Draws Base -> New | Nodes Base -> New |");
    lines.push("| --- | --- | ---: | ---: | --- | ---: | ---: | ---: | ---: |");
    for (const row of report.summary) {
      const base = baseByKey.get(row.key) ?? baselineReport.summary.find((b) => b.bench === row.bench && b.preset === row.preset);
      if (!base) continue;
      lines.push(
        `| \`${row.bench}\` | ${row.preset} | ${base.fps_avg.toFixed(1)} | ${row.fps_avg.toFixed(1)} | ${fmtDelta(row.fps_avg, base.fps_avg, true)} | ${base.frame_ms_p99.toFixed(1)} | ${row.frame_ms_p99.toFixed(1)} | ${base.draw_calls_max} -> ${row.draw_calls_max} | ${base.node_count} -> ${row.node_count} |`
      );
    }
  }
  lines.push("");
  return lines.join("\n");
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) {
    printHelp();
    process.exit(0);
  }
  const nvidiaSmi = findNvidiaSmi();
  const gpuStart = sampleGpu(nvidiaSmi);
  const git = gitHeadInfo();
  const baselineReport = opts.compare ? JSON.parse(fs.readFileSync(opts.compare, "utf8")) : null;

  fs.mkdirSync(opts.outDir, { recursive: true });

  const targets = opts.mode === "both" ? ["desktop", "web"] : [opts.mode];
  let webServer = null;
  if (targets.includes("web")) {
    if (!fs.existsSync(path.join(opts.webDir, "index.html"))) {
      console.error(`Web export not found at ${opts.webDir} (missing index.html).`);
      process.exit(2);
    }
    webServer = await startStaticServer(opts.webDir);
  }

  const summary = [];
  const allBreaches = [];

  try {
    for (const target of targets) {
      for (const preset of opts.presets) {
        for (const bench of opts.benches) {
          for (let w = 0; w < opts.warmupRuns; w++) {
            console.log(`[warmup ${w + 1}/${opts.warmupRuns}] ${target} ${bench} (${preset})...`);
            if (target === "desktop") await runDesktopSingle(opts, bench, preset, nvidiaSmi);
            else await runWebSingle(opts, bench, preset, webServer.port, nvidiaSmi);
          }
          const runs = [];
          for (let r = 0; r < opts.runs; r++) {
            console.log(`[run ${r + 1}/${opts.runs}] ${target} ${bench} (${preset})...`);
            const res =
              target === "desktop"
                ? await runDesktopSingle(opts, bench, preset, nvidiaSmi)
                : await runWebSingle(opts, bench, preset, webServer.port, nvidiaSmi);
            console.log(
              `  -> ${res.fps_avg} fps avg, ${res.fps_1pct_low} 1% low, p99 ${res.frame_ms_p99} ms, freeze ${res.longest_freeze_ms} ms, draws ${res.draw_calls_max}, nodes ${res.node_count}`
            );
            runs.push(res);
          }
          const agg = aggregateRuns(runs);
          agg.breaches = evaluateBudgets(agg, opts);
          if (agg.breaches.length > 0) {
            allBreaches.push(`${agg.key}: ${agg.breaches.join("; ")}`);
          }
          summary.push(agg);
        }
      }
    }
  } finally {
    if (webServer) webServer.server.close();
  }

  const report = {
    meta: {
      timestamp: new Date().toISOString(),
      label: opts.label,
      git,
      mode: opts.mode,
      headless: opts.headless,
      resolution: opts.resolution,
      runs: opts.runs,
      warmup_runs: opts.warmupRuns,
      gpu_start: gpuStart,
      gpu_end: sampleGpu(nvidiaSmi),
      budgets: {
        draw_calls_max: opts.budgetDrawCalls,
        longest_freeze_ms: opts.budgetFreezeMs,
        node_count: opts.budgetNodeCount,
        fps_min: opts.budgetFpsMin,
      },
    },
    summary,
    passed: allBreaches.length === 0,
    breaches: allBreaches,
  };

  const jsonPath = path.join(opts.outDir, "results.json");
  const mdPath = path.join(opts.outDir, "report.md");
  const markdown = formatMarkdown(report, baselineReport);
  fs.writeFileSync(jsonPath, JSON.stringify(report, null, 2) + "\n");
  fs.writeFileSync(mdPath, markdown);

  console.log("\n" + markdown);
  console.log(`Saved JSON: ${jsonPath}`);
  console.log(`Saved Markdown: ${mdPath}`);

  if (allBreaches.length > 0) {
    console.error("\nBUDGET BREACHES:");
    for (const b of allBreaches) console.error(` - ${b}`);
    if (opts.failBudget) process.exit(1);
  }
}

main().catch((err) => {
  console.error(err?.stack || String(err));
  process.exit(1);
});
