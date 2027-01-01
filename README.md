# Harbor Hook

A cozy fishing-company management sim with hands-on fishing and an isometric cut-away harbor diorama. Grow a one-rod pier operation into a harbor company: fish yourself or hire skippers and deckhands, manage the daily spoil clock, smoke catch into durable stock, and sell before the market floods.

See [PLAN.md](PLAN.md) for the full design document, milestone roadmap, and Godot 4 technical plan.

## Workspace layout

| Path | Description |
| --- | --- |
| `PLAN.md` | Working game design, vertical slice scope, Godot 4 architecture, and decisions log |
| `game/` | Godot 4.8 (`gl_compatibility`) project — M0 camera spike, M8 3D hand fishing (`scenes/fishing_3d.tscn`, `scripts/fishing/`), M2 management sim (`sim/harbor_sim.gd`, `scenes/sim_debug.tscn`), M11 Skarra Isle diorama with coast plots, 4 harbor tiers and the Harbor Board HUD (`scripts/island_set.gd`, `town_set.gd`, `harbor_diorama.gd`, `scripts/harbor_hud.gd`, `ui/panels/build_panel.gd`), and headless tests (`tests/verify_*.gd`) |
| `game/sim/harbor_sim.gd` + `game/sim/modules/` | Management sim: a thin `HarborSim` facade over plain-data modules (calendar, company, harbor layout + plots/tiers/buildings, crew, market, inventory, fleet, events, quests/board/contracts/milestones, story/dialogue/cutscenes, town restoration + NPC friendship; weather, ecology, aquarium, branch harbors and ferry freight). `game/sim/sim_harbor.gd` is one harbor (stock, crew, boats, plots); the facade ticks all of them. `game/sim/save_game.gd` holds save schema v2, the v1 migration and the save slots |
| `game/autoload/` | `App` (lifecycle, safe quit), `Settings` (`user://settings.cfg`; 5 audio buses, `ui/reduce_motion`, web defaults to Low effects), `SceneRouter` (menu / diorama / fishing / later sea chart and cutscenes), `Music` (adaptive 9-state crossfading soundtrack + 5 stingers + web lazy-load) |
| `game/ui/panels/` | HUD management panels, one script each on a shared `HudPanel` base (plan trip, market, cold store, crew, Harbor Board/Build, save & load, Logbook journal + angler, Net Loft, Boat Shed, Quest Journal, Lyngvik Town, Harbors & Freight) |
| `game/scripts/harbor_set.gd`, `island_set.gd`, `town_set.gd`, `harbor_art.gd`, `time_of_day.gd`, `game/shaders/harbor_water.gdshader`, `game/ui/hud_icons.gd` | World and look: Skarra Isle terrain, beach/rock shelf, Lyngvik town slope with 10 restoration projects, east-headland lighthouse, pier + ambient life, stylized shore-masked water, day→dusk→night cycle, procedural HUD icons. `tools/bake_shore_mask.gd` rebuilds `assets/textures/shore_mask.png`. CC0 Kenney models + Nunito font are credited in `game/assets/CREDITS.md` |
| `game/scripts/branch_diorama.gd`, `branch_set.gd`, `saltbridge_set.gd`, `kestrel_set.gd` | M16 branch harbors: the shared live diorama and the two scenery sets. Data is in `game/data/branches.json` |
| `game/scripts/character_animator.gd`, `harbor_ambience.gd`, `harbor_audio.gd`, `game/ui/hud_motion.gd`, `game/assets/animations/fishing_anims.tres`, `game/assets/audio/` | M17 animation & audio pass: `AnimationTree` character state machine (idle variety, distance LOD, bone attachments), fishing animation library, UI motion layer (`reduce_motion`-aware), 6-layer coastal ambience mixer, sampled SFX + UI-bus synth ticks, and the original 10-state soundtrack (`tools/soundtrack/compose.py`) |
| `game/locale/`, `game/scripts/loc.gd`, `tools/i18n-collect.mjs` | English and Bahasa Indonesia, chosen in Settings or on the main menu. The English text is the key; `harbor.pot` lists every text, `id.po` holds the Indonesian. Words to use: `docs/locale/glossary-id.md` |
| `mock/index.html` | Self-contained clickable HTML/JS/Canvas mock implementing the core loop and textured harbor visuals |
| `assets/harbor-assets.js` | Deterministic Canvas 2D procedural engine for sprites, portraits, fish, props, and seamless textures |
| `assets/png/` | Exported transparent PNGs (`characters/`, `goods/`, `fish/`, `textures/`, `props/`) |
| `assets/sheets/` | Packed category sprite sheets and labeled `contact_sheet.png` |
| `assets/manifest.json` | Frame atlas, dimensions, anchors, and metadata for web and Godot import |
| `tools/asset-studio/index.html` | Interactive **Harbor Hook Asset Foundry** web workbench (`1×`/`2×`/`4×` PNG, JSON spec, and sheet exports) |
| `AGENTS.md`, `.agents/skills/` | Rules and skills for coding agents (mirrored to `.claude/skills/`, `.agent/skills/` by `tools/sync-agent-skills.mjs`) |
| `tools/export-assets.mjs` | Automated Node 24 + headless Chrome/Edge exporter regenerating `assets/png/`, `assets/sheets/`, and `assets/manifest.json` |

## Quick commands

- **Play the game (Windows):** run `.\play` in the repo root, or double-click `play.cmd`. It runs the Godot import first, so classes added by a pull or merge are found, then starts the game. Set `GODOT` if your Godot 4.8 console exe is not in `D:\tools\godot\`.
- **Developer mode:** run `.\play -- --dev`, then press `` ` `` or `F12` in the harbor. **Unlock Everything** ends the first-day tutorial and opens every panel, harbor, ground, building, boat, part, lure, recipe and buyer without moving the story. **Go To** and **Fish At** reach every harbor and all ten grounds; the folded sections start any legendary fish, festival, story scene or ending. Dev mode keeps its own saves in `user://saves_dev` (a copy of yours the first time), so your real slots stay as they are. It never runs in the demo.
- **Godot 4.8 harbor diorama:** open `game/project.godot` in Godot 4.8-stable and run `scenes/harbor_spike.tscn` (`WASD`/right-drag pan, `Q`/`E` 90° rotate with cut-away walls, mouse wheel 3-step zoom on a narrow-FOV perspective camera, `1`/`2`/`3` cove/town/headland camera bookmarks, `F` fishing view, `H` Harbor Board, `N` skip to night/morning; hover buildings for labels). The Harbor Board handles tier upgrades (`Pier Shack → Dock → Harbor → Port`), plots A–H, new buildings and town restoration progress; upgrades pay the tier cost, run a 5/7/10-day construction site and open a camera reveal. Web builds default to Low effects (no sun shadows/bloom); raise High effects in Settings if wanted.
- **On foot** (`R` or the person button beside the views; a new game starts this way): `WASD` or a click to walk, `Shift` or a double click to run, `E` to talk to or use what the paper tag names, `R` to see the harbor from above again.
- **Fishing controls** (`F` or the toolbar's Go Fishing in the harbor; every step works with mouse or keyboard alone):

  | Step | Mouse | Keyboard |
  | --- | --- | --- |
  | Aim | Move the mouse over the water | `A`/`D` turn, `W`/`S` near/far |
  | Cast | Hold left click, let go at the power marker | Hold `Space`/`Enter`, let go |
  | Work the lure | Hold to reel in, let go to sink | Same with `Space` |
  | Change lure (between casts) | Lure button opens the Tackle bag | `Tab` opens the bag, `1`–`7` select |
  | Reel in at once and recast; in a fight, let the fish go | Right click, or the button at the bottom | `R` |
  | Strike | Click on BITE | `Space` |
  | Fight | Hold to fill the gauge, let go to ease off; stay in the green until the fish is in | `Space` |
  | Result card (after 3 s) | Click | `Space` |
  | Auto-fish the rest / end the day | Buttons, top right | `Q` / `Esc` |
  | Fleet & Plan Trip | Dock's Fleet button | `Z` |
  | Market & Cold Store | Dock's Market button | `X` |
  | Crew | Dock's Crew button | `C` |
  | Logbook: fish journal | Dock's Logbook button | `J` |
  | Logbook: angler perks | Logbook → Angler tab | `P` |
  | Net Loft: gear, lures, pots, bait | Dock's Net Loft button | `L` |
  | Boat Shed: boat parts, fleet, buy & repair | Plan Trip → Open Boat Shed | — |
  | Sea Chart: grounds, routes, live fleet, set and haul pots | Dock's Chart button | `M` |
  | Map of the harbor on screen: places, people, the quest's goal, and a way to walk there | Minimap, bottom left | `O` |
  | Harbor Board: tiers, plots, buildings | Dock's Harbor button | `H` |
  | Lyngvik Town: townsfolk, Pella's kitchen, notice board, restoration | Dock's Town button | `T` |
  | Quest Journal: story, requests, contracts, awards | Tracker card button | `G` |
  | Harbors & Freight: manager rules, ferry, weekly reports | Harbor name in the top bar | `B` |
  | Sail to the next harbor | Sea Chart → harbor → Sail, or Harbors & Freight | `V` |
  | Camera bookmarks: cove / town / headland | Left column's Camera Views buttons | `1` / `2` / `3` |
  | Open the calendar (festivals, deadlines, season goal) | Click the date in the top bar | `Y` |
  | Pause / resume the harbor (everything in the world stands still) | Top bar's Pause button | `Space` |
  | Photo mode: free camera, hour, filters, frames; on the catch card you pose with the fish | Harbor menu → Photo Mode, or the catch card's button | `K`; `Enter` takes the picture, `N` writes the postcard's title, `Tab` hides the bar, `Esc` leaves |
  | Harbor menu: resume, save or load a slot, photo mode, settings, help, return to title | Top bar's menu button | `Esc` with nothing open |
  | Save or load: pick slot 1–3 (Autosave can be loaded) | Top bar's Save button | `Esc` → Save / Load |
  | Summary | Buttons | `Space` fish again or next sea day, `Esc` back to the harbor |

  In a new game a dock button and its key open once you walked up to the place: the end of the pier for fishing, the Cold Store for Market, the Harbor Office for Fleet, the Sea Chart, Crew and Harbor, the Net Loft for Gear, and Lyngvik for Town. Saves from before this rule have everything open.

  In the harbor, `Tab` moves a focus ring over the dock, the top bar and the open panel, and `Enter` presses. Menus and harbor prompts take arrows + `Enter`/`Space`. Assists (auto-strike, wider band, no snap, slower fish, toggle reel, colorblind-safe cues), 5 audio bus volumes (`Master`/`Music`/`Ambience`/`SFX`/`UI`), and **Reduce UI motion** are under Settings and apply live.
- **Run all headless tests (M0–M26 + exit-leak check):**

```bash
GODOT=/path/to/godot_console tools/run_godot_tests.sh            # every game/tests/verify_*.gd
GODOT=/path/to/godot_console tools/run_godot_tests.sh verify_m2_sim  # one script
```

  The runner automatically refreshes stale `.godot/imported` caches when any `.import` file is newer than its imported target (set `SKIP_IMPORT_CHECK=1` to bypass). After pulling commits that change `.import` files or assets, run `godot --headless --import --path game` (or run `.\play` / `tools/run_godot_tests.sh`) before launching the game directly so GLB models and textures stay in sync. It fails on a non-zero exit, a timeout, any `SCRIPT ERROR`, or a leak reported at exit (`leaked at exit`, `Pages in use exist at exit`, `were never freed`, `ObjectDB instances were leaked`). Logs land in `game/.godot/test-logs/`. CI runs it on every pull request ([`verify.yml`](.github/workflows/verify.yml)).

- **M20 screenshots and fight benchmark (hidden window, Windows):**

```bash
powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m20_world.gd <out_dir> 1280x720   # also prints draw calls
powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m20_menus.gd <out_dir> 1280 720   # also _quests, _fishing, _upgrades
godot --headless --path game -s res://tools/fight_bench.gd   # landing rate by gear tier
godot --headless --path game -s res://tools/balance_run.gd -- <out_dir> angler|captain|casual|all [seed] [days] [calm|salty|stormy]   # auto-plays the story: pace, money, reputation, a CSV per style
```

- **M21 screenshots (lighthouse, crew at work, clue card):** `powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m21.gd <out_dir> 1280 720`

- **Automated Web + Windows Release CI:** push a version tag (`v*`) or run [`.github/workflows/release.yml`](.github/workflows/release.yml) via `workflow_dispatch` to run every test and export Web + Windows artifacts. A second job then starts the exported game on a fresh Windows machine without Godot (`tools/windows_smoke.ps1`): the menu, then a walk around a Tier 4 harbor. The `windows-smoke` artifact has its screenshot and logs.

- **QA:** plan and player brief are in [docs/qa/](docs/qa/test-plan.md). `tools/qa_suite.sh <out_dir> 3` runs the suite in parallel with its own profiles; `node tools/qa_play.mjs` plays the real game hidden, by mouse, keyboard and screenshots.

### Release checklist

1. `tools/run_godot_tests.sh` passes (headless, dummy renderer).
2. **Exit-leak check on a real renderer.** Headless uses a dummy renderer, so before each release also run the exit test locally with OpenGL. On Windows, run it on the hidden desktop with `tools/godot_hidden.ps1 -Command "..."` (otherwise a window opens for a few seconds):

   ```bash
   GODOT=/path/to/godot_console GODOT_ARGS="--rendering-driver opengl3" tools/run_godot_tests.sh verify_exit_clean
   ```

3. Bug sweep (see [Bug-sweep checklist](#bug-sweep-checklist)).
4. `node tools/check-licenses.mjs` passes: every shipped file has a row in `game/assets/CREDITS.md` and every credited author is on the Credits page (`game/data/credits.json`).
5. Set `config/version` in `game/project.godot` to the same version as the tag; the release workflow stops when they differ.
6. Tag `vX.Y.Z` and push; download the Web and Windows artifacts from the release workflow.

- **Fishing benchmark (#18):** open the web build as `index.html?bench=fishing`, or run desktop with `godot --path game -- --bench=fishing`. The game skips the menu, plays a boat day by itself for 23 s and reports `HARBOR_BENCH {fps_avg, fps_1pct_low, draw_calls_max, ...}` in the console (and `window.harborBench` on web). It never saves. Results so far are in PLAN.md §15.3.
- **M11 Tier 4 benchmark (#53):** open `index.html?bench=m11` (web) or run desktop with `godot --path game -- --bench=m11`. It builds a Tier 4 port (plots E–H built, 6 town projects open, 2 staff) and prints `HARBOR_BENCH` with `draw_calls_max`, `fps_avg` and `fps_1pct_low` (also `window.harborBench` on web). `godot --path game --rendering-driver opengl3 -s res://tools/capture_m11.gd -- <out_dir>` prints `M11_PERF` (3D and HUD totals) plus screenshots. Results are in PLAN.md §15.3; web builds start on Low effects so integrated GPUs keep their frame rate.
- **Screenshots without a window (Windows):** `powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m16.gd <out_dir> [width height] [name-prefix]` renders on a separate, invisible desktop, so nothing pops up or takes focus. It works with every `capture_*.gd` script; `capture_m16.gd` also prints `M16_PERF`.
- **Fishing playtest (#31):** every finished fishing day appends one line to a local play log (`user://playtest/fishing_log.jsonl`; on web also `window.harborPlayLog`). Nothing is sent anywhere. `godot --headless --path game -s res://tools/playtest_report.gd -- [log]` prints the gate numbers. The full protocol is in [docs/playtest-m8.md](docs/playtest-m8.md).
- **Check the web build:** `node tools/web_check.mjs exports/web <out_dir> chrome "shot menu; click 188 390; wait 2; shot new"` opens the export in headless Chrome or Firefox, takes screenshots and lists console errors.
- **Web demo:** the `Web` preset has the feature tag `demo`, so it ends on the festival podium that closes Chapter 1. Try it on desktop with `godot --path game -- --demo`. The store and feedback links are empty constants in `game/scripts/demo.gd`.
- **Web export setup & budgets:** copy `game/export_presets.example.cfg` to `game/export_presets.cfg`, install Godot 4.8.stable export templates, export the single-threaded `Web` preset to `exports/web/index.html`, then run `node tools/check-web-budget.mjs --dir exports/web --prepare` to copy deferred `music/*.ogg` tracks, generate precompressed `.br`/`.gz` files, and verify the download budgets (`≤ 7 MB` demo `.pck`, `≤ 20 MB` Brotli first load). Run `node tools/check-web-budget.mjs --pack` (or `--static`) anytime to check the `.pck` budget without export templates. See [docs/web-hosting.md](docs/web-hosting.md) for host compression headers and recipes.
- **Playable mock:** open `mock/index.html` directly in a desktop browser (works over `file://` or any static HTTP server).
- **Asset Foundry:** open `tools/asset-studio/index.html` in a browser to tweak characters, crates, fish, seamless tileable textures (`2×2` wrap check), or isometric props.
- **Regenerate exported assets** (requires Node 24 and Chrome or Edge):

```bash
node tools/export-assets.mjs
```

## Development workflow

- **Coding agents** (Claude Code, Codex, OpenCode, Antigravity, Gemini CLI, …) follow [`AGENTS.md`](AGENTS.md) and the project skills in [`.agents/skills/`](.agents/skills): `harbor-hook-dev` (workflow), `harbor-hook-hud` (UI standard) and `harbor-hook-assets` (art and asset standard). Edit only `.agents/skills/`, then run `node tools/sync-agent-skills.mjs` to update the `.claude/skills/` and `.agent/skills/` copies; CI fails if they drift.
- `main` is the stable base branch; work on short-lived feature/fix branches (`feat/<topic>`, `fix/<topic>`, `docs/<topic>`, `chore/<topic>`) and open Pull Requests into `main`.
- Use Conventional Commits (`<type>(<scope>): <imperative subject>`).
- Pull requests and pushes to `main` run [`.github/workflows/verify.yml`](.github/workflows/verify.yml) to check JavaScript syntax and `assets/manifest.json` integrity.

## Bug-sweep checklist

Run before closing each milestone and before every release (PLAN.md v4 section 16, B3):

- [ ] `tools/run_godot_tests.sh` passes, and the exit-leak test passes with `--rendering-driver opengl3`.
- [ ] Play one full in-game year at 3× speed (`verify_m46_full_year` does this in about a minute): events, all four festivals and the year-end review all appear and can be closed.
- [ ] Save, quit and load **mid-trip** (`verify_m46_full_year` covers it): the boat is still at sea, the crew are still marked at sea, and the trip lands.
- [ ] Load the newest save with **Continue** from the main menu; load each slot and the autosave from the Save & Load panel.
- [ ] Resize the window to 1280×720 and 2560×1440: no HUD overlap, panels fit.
- [ ] Web build: the browser console shows no errors; a save survives a page reload.
- [ ] Quit from the menu and by closing the window: the console shows no leak messages.

## Contributing

- File bugs, tasks and playtest notes with the issue templates (**New issue** offers Bug report, Feature / task and Playtest notes). The live roadmap is the [GitHub milestones](https://github.com/hafizardd/harbor-hook/milestones).
- Quit only through `App.quit()` (never `get_tree().quit()` directly) so caches are cleared before shutdown.
- A `static var` that caches a Resource (material, mesh, texture, shader, PackedScene) needs a `clear` function that `App.clear_caches()` calls; otherwise it outlives the renderer and leaks at exit.
- Every node you create with `.new()` or `instantiate()` must be added to the tree or freed. `remove_child()` alone leaks; follow it with `queue_free()`.
- Sim modules hold the `HarborSim` facade through a weak reference (`SimModule.sim()`), so no RefCounted cycle forms.
- Tests (`-s` scripts) compile before autoloads exist: reach autoloads with `root.get_node("App")` and `load()` scripts that use them.
