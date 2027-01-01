---
name: harbor-hook-dev
description: How to develop Harbor Hook (Godot 4.8 GDScript fishing-harbor sim) - project map, branch and commit rules, running the headless tests, Godot pitfalls (warnings as errors, class_name import, autoloads in -s scripts, exit leaks), screenshots, web export and perf benchmark. Use for any code change, bug fix, refactor, test, build or release task in this repo.
---

# Harbor Hook development workflow

For UI work, also read `../harbor-hook-hud/SKILL.md`. For models, textures, materials
or any new asset, also read `../harbor-hook-assets/SKILL.md`.

## 1. Know where things live

| Path | What it is |
| --- | --- |
| `PLAN.md` | Design doc. §0 holds the settled decisions, §15 the tech plan and perf budgets, §18 the milestones |
| `game/` | The Godot 4.8 project (`project.godot`, main scene `scenes/main_menu.tscn`) |
| `game/autoload/` | `App` (lifecycle, `App.quit()`, `clear_caches()`), `Settings` (`user://settings.cfg`), `SceneRouter` |
| `game/sim/harbor_sim.gd` + `sim/modules/*.gd` | Management sim: a thin `HarborSim` facade over plain-data `SimModule`s (calendar, company, crew, market, inventory, fleet, events, quests, …) |
| `game/sim/sim_harbor.gd`, `sim/modules/branches.gd`, `freight.gd`, `branch_layout.gd` | One harbor of the company, and the branch harbors, ferry and branch plots (M16) |
| `game/sim/save_game.gd` | Save schema v2, the v1 migration, slots and autosave |
| `game/scripts/harbor_spike.gd` | Harbor scene root: diorama, camera, time of day, HUD and the fishing view |
| `game/scripts/harbor_hud.gd`, `game/ui/` | Harbor HUD, panels (`ui/panels/*`), modal, theme, icons |
| `game/scripts/fishing/` | 3D hand fishing: `FishingController` (state machine), `FishFight`, `FishAgent`, `FishPond`, `FishingView`, `FishingHUD` |
| `game/scripts/fish_mesh.gd`, `game/shaders/fish_swim.gdshader` | Code-built fish meshes (ten archetypes, 150–600 tris, morph palettes) and the one Compatibility swim shader |
| `game/scripts/harbor_art.gd`, `harbor_set.gd`, `cutaway_room.gd`, `time_of_day.gd` | Art helpers, code-built harbor, rooms, day cycle |
| `game/data/*.json` | Species, lures, grounds, buyers, events, staff, boats, crew perks, traits. Gameplay numbers go here, not into code |
| `game/sim/modules/unlocks.gd`, `data/unlocks.json` | Tasks that open gear, boats, parts, buildings, buyers and grounds. Tests that stage late-game things call `sim.unlocks.open_all()` |
| `game/scripts/dev_mode.gd`, `game/ui/dev_overlay.gd`, `game/sim/dev_unlock.gd` | Dev mode (`.\play -- --dev`). A new lock or place must also be opened by `SimDevUnlock.open_all()` and listed in `closed()`; `verify_dev_unlock` checks it |
| `game/scripts/harbor_walk.gd`, `walker.gd`, `walk_map.gd` | Walking the harbor (`R`): the controller, the player's body, and the grid that says where people can stand. New buildings and props must be known to `WalkMap` (`verify_m36_walking`) |
| `game/scripts/townsfolk.gd`, `data/townsfolk.json`, `sim/modules/talk.gd`, `data/talk.json` | Daily routines of the nine named people, and what they and the crew say |
| `game/data/quests/hearts.json`, `data/dialogue/hearts.json`, `scripts/walk_finds.gd` | Personal stories at 3 and 4 hearts and the things they hide in the harbor. `find` objectives need a spot people can walk to (`verify_m37_heart_quests` checks every one) |
| `game/sim/modules/today.gd`, `data/happenings.json` | What each day brings: shoals, market moods, visitors, lost things, small finds and Solveig's bottle letters. Put `spots` in the open: the walking camera looks from the south-east, so a spot behind a house is hidden |
| `game/data/quests/*.json`, `data/dialogue/*.json`, `sim/modules/quests.gd`, `story.gd` | The story. Every story step needs a `recap` (the journal tells it back) and talk steps a `scene`; `parallel: true` runs beside the others; `call_festival_days` and `call_council_days` in `on_complete` set a date instead of waiting for the calendar. A step added in the middle is passed by itself in old saves. `verify_m39_story.gd` plays it all, `tools/balance_run.gd` measures the pace |
| `game/scripts/sight_line.gd` | Whether real meshes stand between a camera and a face; picks the camera for talks. `verify_m40_scenes` checks every townsperson from four sides |
| `game/scripts/map_guide.gd`, `game/ui/harbor_map.gd`, `game/tools/bake_harbor_maps.gd` | Minimap and big map. After a change to land, houses or paths bake the pictures again |
| `game/sim/modules/places.gd` | Places the player has visited; a new harbor opens its shortcuts one by one (`verify_m44_find_your_way`) |
| `game/scripts/cutscene_player.gd`, `cutscene_stage.gd`, `data/cutscenes.json` | Story scenes: `cast` (who, at, from, face, line), `props`, `sounds`, `view` (yaw, pitch, dist of the close shots) and `shots` by line. After a change look at it with `tools/capture_m40.gd <out> 1280 720 <scene,talk:id>`; `verify_m40_scenes.gd` checks that every speaker is in the shot |
| `data/festivals.json`, `sim/modules/festivals.gd`, `scripts/festival_day.gd`, `festival_ground.gd`, `row_race.gd` | The four festivals: date, place, who stands where, words, prizes, the dressed place and the race. After a change look at them with `tools/capture_m41.gd <out> 1280 720 <regatta,midsummer,harbor,lanterns> [locale]`; `verify_m41_festivals.gd` checks them |
| `game/sim/mood.gd`, `scripts/character_acting.gd`, `scripts/talk_portrait.gd` | Feelings in talks. Every line in `data/dialogue/*.json` and `data/talk.json` has a `mood` from `Mood.ALL`; faces are in `CharacterLook.FACES`, gestures in `CharacterActing._body_of()`. After a change look at them with `tools/capture_moods.gd <out.png> [looks]`; `verify_m49_moods.gd` checks that no line is without one |
| `data/difficulty.json`, `sim/modules/difficulty.gd` | Calm, Salty, Stormy. Multiply by `sim.difficulty.factor("…")` where a number is used; Calm is 1, so tests and old saves do not change. Big costs are scaled in the loaded data by `apply_costs()`, so read them from there as usual. Show reputation rewards through `company.reputation_for()` and wages through `crew.wage_of()`. |
| `game/tests/verify_*.gd` | Headless test scripts, one per milestone (33 scripts up to `verify_m16_*`) |
| `game/tools/*.gd` | Dev scripts: screenshots (`capture*.gd`), fish-card & crew-portrait renders, playtest report, `balance_run.gd` (auto-plays the story; run it after changing prices, rewards or requirements) |
| `tools/` | Test runner, asset exporter, skill sync |
| `mock/`, `assets/`, `tools/asset-studio/` | Older HTML mock and the 2D procedural asset pipeline |

Keep the split: **sim = plain data and rules, no nodes**. Scenes and HUD read the
sim and listen to its signals (`day_advanced`, `catch_landed`, `sale_completed`, …).
UI never changes sim fields directly; it calls sim methods such as
`sim.start_smoking(id)`, which return `{"ok": bool, "reason": String}`.

**More than one harbor (M16).** `sim.inventory`, `sim.crew`, `sim.fleet` and
`sim.layout` point at the *active* harbor, normally the one on screen. All harbors
tick every day.

- To touch another harbor, use `sim.with_harbor(id, func(): ...)` or
  `sim.get_harbor(id)`. Never store `sim.crew` and friends in a field.
- Per-harbor signals go through `sim.emit_local(...)`, which stays quiet unless
  that harbor is on screen.
- Book income and costs with `sim.book(kind, amount)` so weekly reports add up.
- Check `sim.is_home_view()` before showing anything that only Skarra has (town,
  net loft, bait station, plot letters past C).

## 2. Branches, commits, PRs

- Start from `main` on a short-lived branch: `feat/<topic>`, `fix/<topic>`,
  `docs/<topic>`, `chore/<topic>`. Milestone work may use `feat/m<N>-<topic>`.
- Conventional Commits: `<type>(<scope>): <imperative subject>`. Recent scopes:
  `fishing`, `sim`, `ui`, `tech`, `perf`, `playtest`, `repo`. Example:
  `fix(fishing): keep the safe band within reach of full reeling`.
- One logical change per commit. Commit or push only when the user asks.
- Open PRs into `main`. CI (`.github/workflows/verify.yml`) checks the JS, the
  asset manifest, the skill mirrors and runs the Godot tests.
- Reference issues as `#<n>`. The roadmap is the GitHub milestones.

## 3. Run the tests (required before calling work done)

```bash
GODOT=/path/to/Godot_v4.8-stable_console tools/run_godot_tests.sh              # all
GODOT=/path/to/Godot_v4.8-stable_console tools/run_godot_tests.sh verify_m8_fishing  # one
```

On Windows use Git Bash. Godot may not be on PATH; ask the user where it lives,
or check `D:\tools\godot\` on the main dev machine. The runner fails on a non-zero
exit, a timeout, any `SCRIPT ERROR` / `Parse Error`, or a leak message at exit.
Logs go to `game/.godot/test-logs/`.

- New feature: add checks to the current milestone's `verify_m<N>_*.gd` file (or a
  new one), in the same style.
- Before a release, also run the leak test on a real renderer:
  `GODOT_ARGS="--rendering-driver opengl3" tools/run_godot_tests.sh verify_exit_clean`,
  on Windows through `tools/godot_hidden.ps1 -Command "..."` (runs any command on the hidden desktop).
- A new asset needs a row in `game/assets/CREDITS.md`, and its author a line in
  `game/data/credits.json` (the in-game Credits page). `node tools/check-licenses.mjs` checks both; CI runs it.
- Exports strip the whitespace from data files (`game/addons/slim_data`), so JSON can stay
  readable in the repo. The demo pack has about 100 KB left under its 7 MB limit.

## 4. Godot pitfalls that have broken this project before

1. **Warnings are errors.** Type every variable whose type can't be inferred:
   `var x: float = dict["k"]`, not `var x := dict["k"]` (a Variant inference
   fails). Use `int()`, `float()`, `str()` around Dictionary reads.
2. **New `class_name` script or updated `.import` files?** Run
   `godot --headless --import --path game` once before running the game directly
   or any `-s` script, or you get "Could not find type" or missing GLB models
   from a stale `game/.godot/imported/` cache (#262). `tools/run_godot_tests.sh`
   checks `.import` timestamps and auto-refreshes before running tests.
3. **`-s` scripts compile before autoloads exist.** In tests and tools, reach them
   with `root.get_node("App")` or `get_node_or_null("/root/Settings")`, and
   `load()` scripts that use them. Don't name `Settings`/`SceneRouter` directly in
   classes those scripts compile early. This includes scene scripts a test loads:
   `branch_diorama.gd` looks `Settings` up in the tree for this reason.
4. **Tool scripts** start from `_initialize()` + `call_deferred("_run")`, not `_init`.
5. **Exit leaks (#10).** Quit only through `App.quit()`, never
   `get_tree().quit()`. Any `static var` cache of a Resource (material, mesh,
   texture, shader, PackedScene) needs a `clear` function that `App.clear_caches()`
   calls (`HarborArt.clear_caches()` and `HudIcons.clear_cache()` show how).
   A node from `.new()`/`instantiate()` must enter the tree or be freed;
   `remove_child()` alone leaks, so follow it with `queue_free()`.
6. **No RefCounted cycles.** Sim modules hold the facade weakly (`SimModule.sim()`).
7. **Line endings are LF** (`.gitattributes`). Keep `.import` and `.uid` files
   committed next to their source.
8. **Compatibility renderer only** (WebGL 2): no compute shaders, Decals, SSAO,
   SSR, SDFGI or volumetric fog. Use `HarborArt.blob_shadow()` for contact shadows.
9. Every input works with **mouse and keyboard**. Add actions to `project.godot`
   `[input]` or follow how the fishing controller reads keys. Update the
   controls table in `README.md` when you add one.
10. **Every text must be translatable (#114).** English is the key.
    - Plain text on a Label, Button, tooltip or Label3D: just set it.
    - Text with values: `Loc.f("Sold %d %s", [n, fish])`, never `"…" % x` or `"a" + b`.
    - Text you draw, measure, upper-case or split: `Loc.t("Wind")` first. Lists: `Loc.join(", ", parts)`.
    - Never compare or save shown text. Use the id, or `Loc.made_from(line, format)`.
    - Then run `node tools/i18n-collect.mjs`. CI runs it with `--check`. A string no player
      reads goes into `game/locale/not_text.txt`.
    - A new text needs its Indonesian line in `game/locale/id.po` in the same PR (`--missing`
      lists what is open; words from `docs/locale/glossary-id.md`). Leave a value out or move it
      with `%1$s`, and then number all of them. The same English word with another meaning needs
      another English text.
    - Something you build once with `Loc.f()` must be made again on `NOTIFICATION_TRANSLATION_CHANGED`.
      Words on a 3D board: `SignLabel.make()`.
    - Text a player typed (a name) gets `auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED`.

## 5. See your change (don't trust tests alone for visuals)

Screenshots need a real renderer, so `--headless` can't make them. On the main dev
machine **never open a visible Godot window**: it steals focus from whatever the
user is doing. Run capture scripts through the hidden launcher, which renders on a
separate Windows desktop:

```bash
powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m16.gd <out_dir> [w h] [name-prefix]
powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m19.gd <out_dir> [w h] [water,chart,settings,menu,retrieve]
powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m20_world.gd <out_dir> [WxH] [shots]   # state:time:focus:zoom:turn, prints draw calls
```

The harbor starts running at 1x, and a sim day ticks when `TimeOfDay` passes
midnight (`midnight_passed` -> `HarborHUD.advance_day`). A test or capture that
needs a still date calls `hud.set_speed(0)`; if it also waits for crew or boats to
move, it sets `scene.pause_freezes_world = false`. A test that saves
points `SaveGame.save_dir` at a scratch folder first. A test that emits a menu's
start or load signal disconnects the launch handler first, or a second harbor loads
in the background and steals focus.

It takes any script below (drop everything up to `--`). Elsewhere, run them
directly:

```bash
godot --path game --rendering-driver opengl3 -s res://tools/capture.gd -- <out_dir> [populated]
godot --path game --rendering-driver opengl3 -s res://tools/capture_fishing.gd -- <out_dir> pier|boat
godot --path game --rendering-driver opengl3 -s res://tools/capture_journal.gd -- <out_dir> 1280x720
godot --path game --rendering-driver opengl3 -s res://tools/capture_menu.gd -- <out_dir>
godot --path game --rendering-driver opengl3 -s res://tools/capture_m12.gd -- <out_dir>
```

Fish cards and crew portraits are generated from the real 3D meshes:
`godot --path game --rendering-driver opengl3 -s res://tools/render_fish_cards.gd -- game/assets/fish 320`
`godot --path game --rendering-driver opengl3 -s res://tools/render_crew_portraits.gd -- game/assets/crew 160`
then `godot --headless --path game --import`. See `tools/README.md`.

Open the PNGs and look at them. For UI, check 1280×720 and 2560×1440 (see the HUD
skill checklist). Put screenshots in a temp folder, not in the repo.

## 6. Web export and performance

- Copy `game/export_presets.example.cfg` to `game/export_presets.cfg` (gitignored),
  install the 4.8.stable export templates, then:
  `godot --headless --path game --export-release "Web" ../exports/web/index.html`.
- Serve with `python -m http.server` from `exports/web`.
- Benchmark modes: desktop `godot --path game -- --bench=<mode>`, web
  `index.html?bench=<mode>`. Each prints one `HARBOR_BENCH {json}` line (web also sets
  `window.harborBench`). Legacy modes stay compatible: `fishing` (boat day autopilot),
  `m11` (built Tier 4 Skarra, day, HUD hidden, cove) and `m11_night` (same at night, headland).
  Extended modes (#255):
  - diorama: `m11_hud`, `m11_night_hud`, `m11_tier1`, `m11_spring|summer|autumn|winter`
    (HUD visible) and `..._3d` (HUD hidden), `m11_storm`, `m11_storm_3d`, `m11_fog`,
    `m11_panels` (tours all 13 management panels), `m11_saltbridge`, `m11_kestrel`.
  - on foot: `m11_walk`, `m11_walk_night` (a tour of the harbor with the HUD on; `places_reached`).
  - fishing: `fishing_pier`, `fishing_deep`, `fishing_hud_off`.
  Overrides: `--bench-warmup=<s>`, `--bench-duration=<s>`, `--bench-preset=low|medium|high`
  (web: `?bench_warmup=`, `?bench_duration=`, `?bench_preset=`; presets are not saved).
  JSON includes `fps_avg`, `fps_1pct_low`, `frame_ms_p99`, `frame_ms_max`, `load_ms`,
  `longest_freeze_ms`, `draw_calls_max`, `draw_calls_avg`, `primitives_max`, `node_count`,
  `preset`, `hud_visible`, `season`, `weather`, `harbor`, `viewport`, `renderer`,
  `platform`, `vsync`; panels add `panels_toured`/`panel_open_ms_max`, fishing adds
  `fish`/`states_visited`/`catches_landed`.
- Single-command runner: `node tools/perf-bench.mjs` (Node ESM, no npm deps):
  `node tools/perf-bench.mjs --suite=quick` (or `--suite=standard|seasons|shaders|presets`,
  or `--benches=m11,m11_winter_3d,fishing --presets=low,medium,high`). It runs optional
  warm-up runs, keeps the median of `--runs` (default 2 after 1 warmup), records GPU
  clock/power/temperature from `nvidia-smi` when present, writes `results.json` and
  `report.md` to `--out-dir` (default temp), and supports `--compare=<baseline results.json>`.
  Desktop uses the WSLg NVIDIA D3D12 env automatically when available (`--headless` for
  smoke runs); `--mode=web --web-dir=exports/web` uses Playwright if installed, else
  headless Chrome CDP, and exits clearly if neither exists.
- Budgets: 60 fps on a mid-range iGPU in the browser, ≤ 400 draw calls in the
  diorama, ≤ 400 ms longest freeze, ≤ 5000 nodes, ≤ 35 MB first web load,
  ≤ 20 animated characters on screen. `perf-bench.mjs` enforces draw calls, freeze,
  node count and an optional `--budget-fps-min`, exits 1 on a breach (prove it with
  `--budget-node-count=100` or `--budget-draw-calls=100`), and `--no-fail-budget`
  only reports. Keep failures out of CI fixtures unless deliberate.
- Paired-run method (world/shader/UI perf PRs): run the same command on the base
  commit (`--label=before`) and branch (`--label=after --compare=<before>/results.json`)
  on an idle machine, same resolution/preset/GPU, 2 measured runs after 1 warmup.
  On the RTX 4050 WSLg desktop expect ~20 s shader startup per fresh process, so do
  not shorten `--timeout`; note CPU load or battery/clock swings from nvidia-smi and
  rerun noisy cases. Quote `fps_avg`, `fps_1pct_low`, `frame_ms_p99`, `draw_calls_max`
  and `node_count` in the PR table.
- Shader invariants to keep when editing: `season_land.gdshader` branches per season
  and skips the `glow_tex` fetch when `glow_energy <= 0`; `harbor_water.gdshader`
  skips detail beyond 141 m view depth (max weather fog end 125 m + zoom shift 15.9 m,
  update both if fog changes) and under the baked land mask (shore_mask G > 0.5), and
  skips the glint `pow` when `glint_mask` is zero. Verify shader edits with
  `verify_m25_seasons` / `verify_m20_graphics_perf` and a real-renderer screenshot.

## 7. Data, saves and tuning

- Gameplay numbers (species, lures, prices, events, staff) live in `game/data/*.json`.
  Change them there, and keep fields consistent across entries.
- Adding a sim field: add it to the module's `to_dict`/`from_dict` with a default,
  so old saves still load. Bump the schema and add a migration in `save_game.gd`
  only for breaking changes. The save round-trip test must still pass.
- Fishing playtests append to `user://playtest/fishing_log.jsonl`;
  `godot --headless --path game -s res://tools/playtest_report.gd -- [log]` prints the
  gate numbers (`docs/playtest-m8.md`).

## 8. Definition of done

- [ ] Change is on a feature branch with Conventional Commit messages.
- [ ] `tools/run_godot_tests.sh` passes, and new behavior has a check in a `verify_*.gd`.
- [ ] No new warnings, leaks or `push_warning` spam in the log.
- [ ] UI follows `harbor-hook-hud`, and assets follow `harbor-hook-assets`.
- [ ] Visual changes were checked in a screenshot.
- [ ] `README.md` (controls, commands) and `PLAN.md` (decisions, shipped list) are
      updated when behavior or scope changed.
- [ ] Report what you ran and what passed, failed or was skipped.
