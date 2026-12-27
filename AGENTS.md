# Harbor Hook: agent instructions

These are the project rules for every coding agent (Claude Code, Codex, OpenCode,
Antigravity, Gemini CLI, Cursor and anything else that reads `AGENTS.md`).
`CLAUDE.md` and `GEMINI.md` only point here, so edit this file and nothing else.

Harbor Hook is a cozy fishing-company management sim in **Godot 4.8**
(`gl_compatibility` renderer, GDScript). You run a harbor diorama, fish by hand in
a 3D fishing view, and manage crew, stock and market. Read `README.md` for
commands and `PLAN.md` for the design. The decisions in `PLAN.md` §0 are settled,
so build on them and don't propose alternatives.

## Skills: read the one for your task before you start

Each skill is a plain Markdown file. If your tool loads skills, it finds them on
its own. If it doesn't, open the file yourself.

| Task | Skill file |
| --- | --- |
| Any code change: branches, commits, tests, Godot gotchas, verification | `.agents/skills/harbor-hook-dev/SKILL.md` |
| Any UI: HUD, panels, modals, toasts, fishing gauges, menus, icons | `.agents/skills/harbor-hook-hud/SKILL.md` |
| 3D models, textures, materials, palette, animation, fonts, 2D sprites, new assets | `.agents/skills/harbor-hook-assets/SKILL.md` |

The files in `.agents/skills/` are the source. `.claude/skills/` and
`.agent/skills/` are generated copies (see "Skill mirrors" below), so never edit
those directly.

## Hard rules (short form; the skills explain why)

1. Work on a short-lived branch (`feat/…`, `fix/…`, `docs/…`, `chore/…`) off
   `main`. Use Conventional Commits: `<type>(<scope>): <imperative subject>`.
2. Before calling work done, run `tools/run_godot_tests.sh` and make it pass.
   GDScript warnings count as errors.
3. Quit only through `App.quit()`. Every `static var` that caches a Resource needs
   a clear function that `App.clear_caches()` calls. Every node made with
   `.new()`/`instantiate()` goes into the tree or gets freed.
4. UI follows the harbor HUD standard: theme `game/ui/harbor_theme.tres`,
   harbor-object management panels, the three OFL fonts (Alfa Slab One, Patrick
   Hand, Nunito), `HudIcons` for icons (no emoji or Unicode symbols), `#C24412`
   for one main action per screen (or none when all choices are equal),
   compare-first layouts, and keyboard and mouse for every action.
5. Art follows the clay-toy Nordic look: Kenney CC0 kits through
   `HarborArt.model()`, matte `HarborArt.mat()` materials from the palette, and
   code-built architecture. No placeholder boxes, no ortho camera, no SSAO, SSR,
   SDFGI or volumetrics.
6. Only CC0, CC-BY or OFL assets, each credited in `game/assets/CREDITS.md`.
7. Target 60 fps in a web build on a mid-range laptop iGPU. A diorama scene stays
   at or under 400 draw calls.

## Skill mirrors

After editing anything under `.agents/skills/`, run:

```bash
node tools/sync-agent-skills.mjs          # copy to .claude/skills and .agent/skills
node tools/sync-agent-skills.mjs --check  # CI runs this; fails if the copies drift
```
