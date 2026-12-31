// Opens the exported web build in headless Chrome or Edge and in Firefox, presses
// through the given steps, takes screenshots and lists console errors.
//
//   node tools/web_check.mjs <web_dir> <out_dir> chrome|firefox ["click 188 355; wait 3; shot new"]
//
// Steps: click X Y, key NAME, wait SECONDS, shot NAME, reload. The page is 1280x720.
// Exits with 1 when the game does not start or the console has an error.
import { spawn } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";

const [webDir, outDir, browser = "chrome", steps = "shot menu"] = process.argv.slice(2);
if (!webDir || !outDir) {
  console.error("usage: web_check.mjs <web_dir> <out_dir> chrome|firefox [steps]");
  process.exit(2);
}
const sleep = (s) => new Promise((r) => setTimeout(r, s * 1000));
const types = { ".html": "text/html", ".js": "text/javascript", ".wasm": "application/wasm", ".png": "image/png" };
const server = http.createServer((req, res) => {
  const f = path.join(webDir, path.basename(new URL(req.url, "http://x").pathname) || "index.html");
  if (!fs.existsSync(f)) return res.writeHead(404).end();
  res.writeHead(200, { "Content-Type": types[path.extname(f)] ?? "application/octet-stream" });
  fs.createReadStream(f).pipe(res);
});
await new Promise((r) => server.listen(0, "127.0.0.1", r));
const url = `http://127.0.0.1:${server.address().port}/index.html`;

const places = {
  chrome: ["C:/Program Files/Google/Chrome/Application/chrome.exe", "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe", "/usr/bin/google-chrome", "/usr/bin/chromium"],
  firefox: ["C:/Program Files/Mozilla Firefox/firefox.exe", "/usr/bin/firefox"],
};
const exe = (places[browser] ?? []).find((p) => fs.existsSync(p));
if (!exe) {
  console.error(`No ${browser} found`);
  process.exit(2);
}
fs.mkdirSync(outDir, { recursive: true });
const profile = fs.mkdtempSync(path.join(os.tmpdir(), "harbor-web-"));
// Firefox has no --mute-audio: without this the hidden game is heard on the speakers.
fs.writeFileSync(path.join(profile, "user.js"), 'user_pref("media.volume_scale", "0.0");\n');
const port = 20000 + Math.floor(Math.random() * 20000);
const args = browser === "firefox"
  ? ["--headless", "--no-remote", "--profile", profile, `--remote-debugging-port=${port}`, "--width=1280", "--height=720", "about:blank"]
  : ["--headless=new", `--user-data-dir=${profile}`, `--remote-debugging-port=${port}`, "--window-size=1280,720", "--mute-audio", "--no-first-run", "about:blank"];
const proc = spawn(exe, args, { stdio: "ignore" });
proc.on("exit", (code) => process.env.DEBUG && console.log("browser exit", code));

const errors = [];
let id = 0;
const waiting = new Map();
let ws;
async function connect(address) {
  for (let i = 0; i < 60; i++) {
    try {
      const target = typeof address === "function" ? await address() : address;
      ws = await new Promise((ok, no) => {
        const w = new WebSocket(target);
        w.onopen = () => ok(w);
        w.onerror = no;
      });
      break;
    } catch {
      await sleep(0.5);
    }
  }
  if (!ws) throw new Error("The browser did not answer");
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id && waiting.has(d.id)) waiting.get(d.id)(d);
    else onEvent(d);
  };
}
const send = (method, params = {}) => new Promise((ok, no) => {
  const n = ++id;
  setTimeout(() => no(new Error(`${method}: no answer in 60 s`)), 60000).unref();
  waiting.set(n, (d) => (d.error ? no(new Error(`${method}: ${JSON.stringify(d.message ?? d.error)}`)) : ok(d.result)));
  ws.send(JSON.stringify({ id: n, method, params }));
});
function onEvent(d) {
  const p = d.params ?? {};
  if (d.method === "Runtime.consoleAPICalled" && p.type === "error") errors.push(p.args.map((a) => a.value ?? a.description).join(" "));
  if (d.method === "Runtime.exceptionThrown") errors.push(p.exceptionDetails.exception?.description ?? p.exceptionDetails.text);
  if (d.method === "log.entryAdded" && p.level === "error") errors.push(p.text);
}

const KEYS = { Enter: ["Enter", 13, "\uE007"], Escape: ["Escape", 27, "\uE00C"], Space: [" ", 32, " "], Tab: ["Tab", 9, "\uE004"] };
let page;
if (browser === "firefox") {
  await connect(`ws://127.0.0.1:${port}/session`);
  await send("session.new", { capabilities: {} });
  await send("session.subscribe", { events: ["log.entryAdded"] });
  const context = (await send("browsingContext.getTree")).contexts[0].context;
  await send("browsingContext.setViewport", { context, viewport: { width: 1280, height: 720 } });
  page = {
    open: () => send("browsingContext.navigate", { context, url, wait: "complete" }),
    eval: async (expression) => (await send("script.evaluate", { expression, target: { context }, awaitPromise: true })).result?.value,
    shot: async () => (await send("browsingContext.captureScreenshot", { context })).data,
    click: (x, y) => send("input.performActions", { context, actions: [{ type: "pointer", id: "m", actions: [
      { type: "pointerMove", x, y }, { type: "pause", duration: 200 }, { type: "pointerDown", button: 0 }, { type: "pause", duration: 100 }, { type: "pointerUp", button: 0 }] }] }),
    key: (k) => send("input.performActions", { context, actions: [{ type: "key", id: "k", actions: [
      { type: "keyDown", value: KEYS[k][2] }, { type: "pause", duration: 100 }, { type: "keyUp", value: KEYS[k][2] }] }] }),
  };
} else {
  await connect(async () => (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((t) => t.type === "page").webSocketDebuggerUrl);
  await send("Runtime.enable");
  await send("Page.enable");
  await send("Emulation.setDeviceMetricsOverride", { width: 1280, height: 720, deviceScaleFactor: 1, mobile: false });
  const mouse = (type, x, y, buttons) => send("Input.dispatchMouseEvent", { type, x, y, button: type === "mouseMoved" ? "none" : "left", buttons, clickCount: 1 });
  page = {
    open: () => send("Page.navigate", { url }),
    eval: async (expression) => (await send("Runtime.evaluate", { expression, awaitPromise: true })).result?.value,
    shot: async () => (await send("Page.captureScreenshot", { format: "png" })).data,
    click: async (x, y) => {
      await mouse("mouseMoved", x, y, 0);
      await sleep(0.2);
      await mouse("mousePressed", x, y, 1);
      await sleep(0.1);
      await mouse("mouseReleased", x, y, 0);
    },
    key: async (k) => {
      const base = { key: KEYS[k][0], code: k, windowsVirtualKeyCode: KEYS[k][1] };
      await send("Input.dispatchKeyEvent", { type: "keyDown", ...base });
      await sleep(0.1);
      await send("Input.dispatchKeyEvent", { type: "keyUp", ...base });
    },
  };
}

let failed = false;
try {
  const start = Date.now();
  console.log(`${browser}: opening ${url}`);
  await page.open();
  let started = false;
  for (let i = 0; i < 80 && !started; i++) {
    await sleep(0.5);
    // Godot's page takes its loading cover away once the engine runs.
    started = await page.eval("!document.getElementById('status') || getComputedStyle(document.getElementById('status')).visibility === 'hidden' || getComputedStyle(document.getElementById('status')).display === 'none'");
  }
  console.log(started ? `${browser}: started after ${((Date.now() - start) / 1000).toFixed(1)} s` : `${browser}: the game did not start`);
  failed = !started;
  await sleep(3);
  for (const step of steps.split(";").map((s) => s.trim()).filter(Boolean)) {
    const [what, a, b] = step.split(/\s+/);
    if (what === "click") await page.click(Number(a), Number(b));
    else if (what === "key") await page.key(a);
    else if (what === "reload") await page.open();
    else if (what === "wait") await sleep(Number(a));
    else if (what === "shot") fs.writeFileSync(path.join(outDir, `${browser}_${a}.png`), Buffer.from(await page.shot(), "base64"));
    else throw new Error(`Unknown step: ${step}`);
  }
} catch (e) {
  console.error(String(e));
  failed = true;
}
for (const e of errors) console.log(`${browser} console error: ${e}`);
console.log(`${browser}: ${errors.length} console errors`);
ws.close();
proc.kill();
server.close();
await sleep(1);
try {
  fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 });
} catch { /* the browser may still hold its profile */ }
process.exit(failed || errors.length ? 1 : 0);
