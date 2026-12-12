# Harbor Hook

A cozy fishing-company management sim with hands-on fishing and an isometric cut-away harbor diorama. Grow a one-rod pier operation into a harbor company: fish yourself or hire skippers and deckhands, manage the daily spoil clock, smoke catch into durable stock, and sell before the market floods.

See [PLAN.md](PLAN.md) for the full design document, milestone roadmap, and Godot 4 technical plan.

## Workspace layout

| Path | Description |
| --- | --- |
| `PLAN.md` | Working game design, vertical slice scope, Godot 4 architecture, and decisions log |
| `game/` | Godot 4.8 (`gl_compatibility`) project — M0 camera spike, M1 gray-box fishing (`scenes/fishing_session.tscn`), M2 management sim (`sim/harbor_sim.gd`, `scenes/sim_debug.tscn`), M3 live diorama & HUD (`scripts/harbor_diorama.gd`, `scripts/harbor_hud.gd`, `data/staff.json`), and headless tests (`tests/verify_m0..m3_*.gd`) |
| `game/scripts/harbor_set.gd`, `harbor_art.gd`, `time_of_day.gd`, `game/shaders/harbor_water.gdshader`, `game/ui/hud_icons.gd` | Visual overhaul: plank-by-plank pier, shoreline + lighthouse, ambient life (gulls, buoys, jumping fish), stylized water, day→dusk→night cycle, procedural HUD icons. CC0 Kenney models + Nunito font are credited in `game/assets/CREDITS.md` |
| `mock/index.html` | Self-contained clickable HTML/JS/Canvas mock implementing the core loop and textured harbor visuals |
| `assets/harbor-assets.js` | Deterministic Canvas 2D procedural engine for sprites, portraits, fish, props, and seamless textures |
| `assets/png/` | Exported transparent PNGs (`characters/`, `goods/`, `fish/`, `textures/`, `props/`) |
| `assets/sheets/` | Packed category sprite sheets and labeled `contact_sheet.png` |
| `assets/manifest.json` | Frame atlas, dimensions, anchors, and metadata for web and Godot import |
| `tools/asset-studio/index.html` | Interactive **Harbor Hook Asset Foundry** web workbench (`1×`/`2×`/`4×` PNG, JSON spec, and sheet exports) |
| `tools/export-assets.mjs` | Automated Node 24 + headless Chrome/Edge exporter regenerating `assets/png/`, `assets/sheets/`, and `assets/manifest.json` |

## Quick commands

- **Godot 4.8 M0 Camera Spike:** open `game/project.godot` in Godot 4.8-stable and run `scenes/harbor_spike.tscn` (`WASD`/right-drag pan, `Q`/`E` 90° rotate with cut-away walls, mouse wheel 3-step zoom on a narrow-FOV perspective camera, `F` fishing view, `N` skip to night/morning; hover buildings for labels).
- **Run headless M0–M5 verification:**

```bash
godot_console --headless --path game -s res://tests/verify_m0_spike.gd
godot_console --headless --path game -s res://tests/verify_m1_fishing.gd
godot_console --headless --path game -s res://tests/verify_m2_sim.gd
godot_console --headless --path game -s res://tests/verify_m3_diorama.gd
godot_console --headless --path game -s res://tests/verify_m4_slice.gd
godot_console --headless --path game -s res://tests/verify_m5_polish.gd
```

- **Automated Web + Windows Release CI:** push a version tag (`v*`) or run [`.github/workflows/release.yml`](.github/workflows/release.yml) via `workflow_dispatch` to run all M0–M5 tests and export Web + Windows artifacts.

- **Web export setup:** copy `game/export_presets.example.cfg` to `game/export_presets.cfg`, install Godot 4.8.stable export templates, then export the single-threaded `Web` preset to `exports/web/index.html`.
- **Playable mock:** open `mock/index.html` directly in a desktop browser (works over `file://` or any static HTTP server).
- **Asset Foundry:** open `tools/asset-studio/index.html` in a browser to tweak characters, crates, fish, seamless tileable textures (`2×2` wrap check), or isometric props.
- **Regenerate exported assets** (requires Node 24 and Chrome or Edge):

```bash
node tools/export-assets.mjs
```

## Development workflow

- `main` is the stable base branch; work on short-lived feature/fix branches (`feat/<topic>`, `fix/<topic>`, `docs/<topic>`, `chore/<topic>`) and open Pull Requests into `main`.
- Use Conventional Commits (`<type>(<scope>): <imperative subject>`).
- Pull requests and pushes to `main` run [`.github/workflows/verify.yml`](.github/workflows/verify.yml) to check JavaScript syntax and `assets/manifest.json` integrity.
