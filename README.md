# Harbor Hook

A cozy fishing-company management sim with hands-on fishing and an isometric cut-away harbor diorama. Grow a one-rod pier operation into a harbor company: fish yourself or hire skippers and deckhands, manage the daily spoil clock, smoke catch into durable stock, and sell before the market floods.

See [PLAN.md](PLAN.md) for the full design document, milestone roadmap, and Godot 4 technical plan.

## Workspace layout

| Path | Description |
| --- | --- |
| `PLAN.md` | Working game design, vertical slice scope, Godot 4 architecture, and decisions log |
| `game/` | Godot 4.8 (`gl_compatibility`) project — M0 camera spike, M8 3D hand fishing (`scenes/fishing_3d.tscn`, `scripts/fishing/`), M2 management sim (`sim/harbor_sim.gd`, `scenes/sim_debug.tscn`), M3 live diorama & HUD (`scripts/harbor_diorama.gd`, `scripts/harbor_hud.gd`, `data/staff.json`), and headless tests (`tests/verify_*.gd`) |
| `game/sim/harbor_sim.gd` + `game/sim/modules/` | Management sim: a thin `HarborSim` facade over plain-data modules (calendar, company, harbor layout, crew, market, inventory, fleet, events, quests; stubs for story, town, ecology, weather, branches). `game/sim/save_game.gd` holds save schema v2, the v1 migration and the save slots |
| `game/autoload/` | `App` (lifecycle, safe quit), `Settings` (`user://settings.cfg`), `SceneRouter` (menu / diorama / fishing / later sea chart and cutscenes) |
| `game/ui/panels/` | HUD management panels, one script each on a shared `HudPanel` base (plan trip, market, cold store, crew, build, save & load, Logbook journal + angler, Net Loft, Boat Shed) |
| `game/scripts/harbor_set.gd`, `harbor_art.gd`, `time_of_day.gd`, `game/shaders/harbor_water.gdshader`, `game/ui/hud_icons.gd` | Visual overhaul: plank-by-plank pier, shoreline + lighthouse, ambient life (gulls, buoys, jumping fish), stylized water, day→dusk→night cycle, procedural HUD icons. CC0 Kenney models + Nunito font are credited in `game/assets/CREDITS.md` |
| `mock/index.html` | Self-contained clickable HTML/JS/Canvas mock implementing the core loop and textured harbor visuals |
| `assets/harbor-assets.js` | Deterministic Canvas 2D procedural engine for sprites, portraits, fish, props, and seamless textures |
| `assets/png/` | Exported transparent PNGs (`characters/`, `goods/`, `fish/`, `textures/`, `props/`) |
| `assets/sheets/` | Packed category sprite sheets and labeled `contact_sheet.png` |
| `assets/manifest.json` | Frame atlas, dimensions, anchors, and metadata for web and Godot import |
| `tools/asset-studio/index.html` | Interactive **Harbor Hook Asset Foundry** web workbench (`1×`/`2×`/`4×` PNG, JSON spec, and sheet exports) |
| `AGENTS.md`, `.agents/skills/` | Rules and skills for coding agents (mirrored to `.claude/skills/`, `.agent/skills/` by `tools/sync-agent-skills.mjs`) |
| `tools/export-assets.mjs` | Automated Node 24 + headless Chrome/Edge exporter regenerating `assets/png/`, `assets/sheets/`, and `assets/manifest.json` |

## Quick commands

- **Godot 4.8 M0 Camera Spike:** open `game/project.godot` in Godot 4.8-stable and run `scenes/harbor_spike.tscn` (`WASD`/right-drag pan, `Q`/`E` 90° rotate with cut-away walls, mouse wheel 3-step zoom on a narrow-FOV perspective camera, `F` fishing view, `N` skip to night/morning; hover buildings for labels).
- **Fishing controls** (`F` or the toolbar's Go Fishing in the harbor; every step works with mouse or keyboard alone):

  | Step | Mouse | Keyboard |
  | --- | --- | --- |
  | Aim | Move the mouse over the water | `A`/`D` turn, `W`/`S` near/far |
  | Cast | Hold left click, let go at the power marker | Hold `Space`/`Enter`, let go |
  | Retrieve | Hold = steady, tap = twitch, let go = pause/sink | Same with `Space` |
  | Change lure (between casts) | Lure button opens the Tackle bag | `Tab` opens the bag, `1`–`7` select |
  | Strike | Click on BITE | `Space` |
  | Fight | Hold to reel, mouse left/right for the rod, wheel for drag | `Space` reel, `A`/`D` rod, `W`/`S` drag |
  | Net / gaff | Click when the marker is in the window | `Space` |
  | Result card | Click | `Space` |
  | Auto-fish the rest / end the day | Buttons, top right | `Q` / `Esc` |
  | Logbook: fish journal | Dock's Logbook button | `J` |
  | Logbook: angler perks | Logbook → Angler tab | `P` |
  | Net Loft: gear, lures, bait | Dock's Net Loft button | `L` |
  | Boat Shed: boat parts | Plan Trip → Open Boat Shed | — |
  | Summary | Buttons | `Space` fish again or next sea day, `Esc` back to the harbor |

  Menus and harbor prompts take arrows + `Enter`/`Space`. Assists (auto-strike, wider band, no snap, slower fish, toggle reel, colorblind-safe cues) are under Settings → Fishing assists and apply live.
- **Run all headless tests (M0–M10 + exit-leak check):**

```bash
GODOT=/path/to/godot_console tools/run_godot_tests.sh            # every game/tests/verify_*.gd
GODOT=/path/to/godot_console tools/run_godot_tests.sh verify_m2_sim  # one script
```

  The runner fails on a non-zero exit, a timeout, any `SCRIPT ERROR`, or a leak reported at exit (`leaked at exit`, `Pages in use exist at exit`, `were never freed`, `ObjectDB instances were leaked`). Logs land in `game/.godot/test-logs/`. CI runs it on every pull request ([`verify.yml`](.github/workflows/verify.yml)).

- **Automated Web + Windows Release CI:** push a version tag (`v*`) or run [`.github/workflows/release.yml`](.github/workflows/release.yml) via `workflow_dispatch` to run every test and export Web + Windows artifacts.

### Release checklist

1. `tools/run_godot_tests.sh` passes (headless, dummy renderer).
2. **Exit-leak check on a real renderer.** Headless uses a dummy renderer, so before each release also run the exit test locally with OpenGL (opens a window for a few seconds):

   ```bash
   GODOT=/path/to/godot_console GODOT_ARGS="--rendering-driver opengl3" tools/run_godot_tests.sh verify_exit_clean
   ```

3. Bug sweep (see [Bug-sweep checklist](#bug-sweep-checklist)).
4. Tag `vX.Y.Z` and push; download the Web and Windows artifacts from the release workflow.

- **Fishing benchmark (#18):** open the web build as `index.html?bench=fishing`, or run desktop with `godot --path game -- --bench=fishing`. The game skips the menu, plays a boat day by itself for 23 s and reports `HARBOR_BENCH {fps_avg, fps_1pct_low, draw_calls_max, ...}` in the console (and `window.harborBench` on web). It never saves. Results so far are in PLAN.md §15.3.
- **Fishing playtest (#31):** every finished fishing day appends one line to a local play log (`user://playtest/fishing_log.jsonl`; on web also `window.harborPlayLog`). Nothing is sent anywhere. `godot --headless --path game -s res://tools/playtest_report.gd -- [log]` prints the gate numbers. The full protocol is in [docs/playtest-m8.md](docs/playtest-m8.md).
- **Web export setup:** copy `game/export_presets.example.cfg` to `game/export_presets.cfg`, install Godot 4.8.stable export templates, then export the single-threaded `Web` preset to `exports/web/index.html`.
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
- [ ] Play one full in-game year at 3× speed: events, the Autumn festival and the year-end review all appear and can be closed.
- [ ] Save, quit and load **mid-trip**: the boat is still at sea, the crew are still marked at sea, and the trip lands.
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
