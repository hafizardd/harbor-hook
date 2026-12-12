# Harbor Hook

A cozy fishing-company management sim with hands-on fishing and an isometric cut-away harbor diorama. Grow a one-rod pier operation into a harbor company: fish yourself or hire skippers and deckhands, manage the daily spoil clock, smoke catch into durable stock, and sell before the market floods.

See [PLAN.md](PLAN.md) for the full design document, milestone roadmap, and Godot 4 technical plan.

## Workspace layout

| Path | Description |
| --- | --- |
| `PLAN.md` | Working game design, vertical slice scope, Godot 4 architecture, and decisions log |
| `mock/index.html` | Self-contained clickable HTML/JS/Canvas mock implementing the core loop and textured harbor visuals |
| `assets/harbor-assets.js` | Deterministic Canvas 2D procedural engine for sprites, portraits, fish, props, and seamless textures |
| `assets/png/` | Exported transparent PNGs (`characters/`, `goods/`, `fish/`, `textures/`, `props/`) |
| `assets/sheets/` | Packed category sprite sheets and labeled `contact_sheet.png` |
| `assets/manifest.json` | Frame atlas, dimensions, anchors, and metadata for web and Godot import |
| `tools/asset-studio/index.html` | Interactive **Harbor Hook Asset Foundry** web workbench (`1×`/`2×`/`4×` PNG, JSON spec, and sheet exports) |
| `tools/export-assets.mjs` | Automated Node 24 + headless Chrome/Edge exporter regenerating `assets/png/`, `assets/sheets/`, and `assets/manifest.json` |

## Quick commands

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
