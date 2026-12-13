#!/usr/bin/env node
// Mirrors the canonical agent skills in .agents/skills/ to the folders other
// agents read, so Claude Code, Codex, OpenCode, Antigravity and Gemini CLI all
// follow the same project standards.
//
//   .agents/skills/  source (Codex, OpenCode, Gemini CLI read it directly)
//   .claude/skills/  Claude Code (OpenCode reads it too)
//   .agent/skills/   Antigravity
//
// Usage:
//   node tools/sync-agent-skills.mjs          copy the source over the mirrors
//   node tools/sync-agent-skills.mjs --check  exit 1 if a mirror differs (CI)
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const SOURCE = path.join(ROOT, ".agents", "skills");
const MIRRORS = [path.join(ROOT, ".claude", "skills"), path.join(ROOT, ".agent", "skills")];
const check = process.argv.includes("--check");

function listFiles(dir, base = dir) {
  if (!fs.existsSync(dir)) return [];
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...listFiles(full, base));
    else out.push(path.relative(base, full).split(path.sep).join("/"));
  }
  return out.sort();
}

// Only the skill folders that exist in the source are managed; a mirror may
// hold other, agent-specific skills, which are left alone.
const skills = fs.readdirSync(SOURCE, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name);
const problems = [];

for (const mirror of MIRRORS) {
  for (const skill of skills) {
    const src = path.join(SOURCE, skill);
    const dst = path.join(mirror, skill);
    const srcFiles = listFiles(src);
    const dstFiles = listFiles(dst);
    const rel = path.relative(ROOT, dst).split(path.sep).join("/");
    for (const f of dstFiles) {
      if (srcFiles.includes(f)) continue;
      if (check) problems.push(`${rel}/${f} is not in the source`);
      else fs.rmSync(path.join(dst, f));
    }
    for (const f of srcFiles) {
      const a = fs.readFileSync(path.join(src, f));
      const target = path.join(dst, f);
      const same = fs.existsSync(target) && fs.readFileSync(target).equals(a);
      if (same) continue;
      if (check) problems.push(`${rel}/${f} differs from the source`);
      else {
        fs.mkdirSync(path.dirname(target), { recursive: true });
        fs.writeFileSync(target, a);
      }
    }
  }
}

if (check && problems.length) {
  console.error("Agent skill mirrors are out of date. Run: node tools/sync-agent-skills.mjs");
  for (const p of problems) console.error("  " + p);
  process.exit(1);
}
console.log(`${check ? "Checked" : "Synced"} ${skills.length} skill(s) to ${MIRRORS.length} mirror(s): ${skills.join(", ")}`);
