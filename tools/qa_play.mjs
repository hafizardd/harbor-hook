// Plays the real game from the command line: mouse, keyboard and screenshots.
// Nothing shows on screen, the game stands still between calls, and saves go to
// the session's own profile, never to the player's.
//
//   node tools/qa_play.mjs start <session_dir> [w h]
//   node tools/qa_play.mjs seed <session_dir>        mid-game save in slot 2, late-game in slot 3
//   node tools/qa_play.mjs do <session_dir> "click 640 360; wait 0.5; shot menu"
//   node tools/qa_play.mjs stop <session_dir>
//
// Restarting in the same session_dir keeps its saves. Commands: docs/qa/player-brief.md
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const [action, dirArg, ...rest] = process.argv.slice(2);
if (!action || !dirArg) {
  console.error("usage: qa_play.mjs start|seed|do|stop <session_dir> ...");
  process.exit(2);
}
const dir = path.resolve(dirArg);
const file = (n) => path.join(dir, n);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function waitFor(name, seconds) {
  for (let i = 0; i < seconds * 20; i++) {
    if (fs.existsSync(file(name))) return true;
    if (fs.existsSync(file("exited.txt"))) return false;
    await sleep(50);
  }
  return false;
}

async function send(text, seconds) {
  if (fs.existsSync(file("exited.txt"))) {
    console.log("The game is not running. Log: " + file("game.log"));
    return 1;
  }
  const turn = Number(fs.readFileSync(file("turn.txt"), "utf8"));
  fs.writeFileSync(file("turn.txt"), String(turn + 1));
  fs.writeFileSync(file("cmd.tmp"), text.split(";").map((s) => s.trim()).filter(Boolean).join("\n"));
  fs.renameSync(file("cmd.tmp"), file(`cmd_${turn}.txt`));
  if (await waitFor(`done_${turn}.txt`, seconds)) {
    console.log(fs.readFileSync(file(`done_${turn}.txt`), "utf8").trim() || "ok");
    return 0;
  }
  const gone = fs.existsSync(file("exited.txt"));
  console.log(gone ? "The game closed. Log: " + file("game.log") : `No answer after ${seconds} s: the game hangs or is still busy.`);
  return gone ? 0 : 1;
}

if (action === "start") {
  if (fs.existsSync(file("turn.txt")) && !fs.existsSync(file("exited.txt"))) {
    console.log("This session is already running (or crashed: delete turn.txt).");
    process.exit(1);
  }
  fs.mkdirSync(file("profile"), { recursive: true });
  for (const n of fs.readdirSync(dir)) {
    if (/^(cmd_|done_|ready|exited|turn)/.test(n)) fs.rmSync(file(n));
    if (/^shot_/.test(n)) { // keep earlier runs' evidence
      const old = file("earlier_" + Math.round(fs.statSync(file(n)).mtimeMs / 60000));
      fs.mkdirSync(old, { recursive: true });
      fs.renameSync(file(n), path.join(old, n));
    }
  }
  fs.writeFileSync(file("turn.txt"), "1");
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
  const [w = "1280", h = "720"] = rest;
  const child = spawn(process.execPath, [fileURLToPath(import.meta.url), "_host", dir, root, w, h], { detached: true, stdio: "ignore", windowsHide: true });
  child.unref();
  const ok = await waitFor("ready.txt", 90);
  console.log(ok ? "ready" : "The game did not start. Log: " + file("game.log"));
  process.exit(ok ? 0 : 1);
} else if (action === "_host") {
  const [root, w, h] = rest;
  const log = fs.openSync(file("game.log"), "a");
  const ps = spawn("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", path.join(root, "tools", "godot_hidden.ps1"),
    "-TimeoutSec", "14400", "-EngineArgs", "--fixed-fps 60", "res://tools/qa_player.gd", dir.replaceAll("\\", "/"), w, h], {
    stdio: ["ignore", log, log], windowsHide: true, env: { ...process.env, APPDATA: file("profile") },
  });
  ps.on("exit", (code) => fs.writeFileSync(file("exited.txt"), String(code)));
} else if (action === "seed") {
  fs.mkdirSync(file("profile"), { recursive: true });
  const godot = process.env.GODOT ?? "D:\\tools\\godot\\Godot_v4.8-stable_win64_console.exe";
  const game = fileURLToPath(new URL("../game", import.meta.url));
  const run = spawnSync(godot, ["--headless", "--path", game, "-s", "res://tools/qa_seed_saves.gd"], { env: { ...process.env, APPDATA: file("profile") }, encoding: "utf8", windowsHide: true });
  console.log(run.stdout, run.stderr);
  process.exit(run.status ?? 1);
} else if (action === "do") {
  process.exit(await send(rest.join(" "), 110));
} else if (action === "stop") {
  process.exit(await send("quit", 30));
} else {
  console.error("unknown action " + action);
  process.exit(2);
}
