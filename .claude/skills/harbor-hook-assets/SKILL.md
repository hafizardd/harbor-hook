---
name: harbor-hook-assets
description: How to use and add art assets in Harbor Hook - the Kenney CC0 model inventory and HarborArt.model() loader, the clay-toy Nordic palette and matte materials, code-built architecture, textures, blob shadows, character animation clips, juice tweens, fonts, the 2D sprite pipeline (harbor-assets.js / Asset Foundry / manifest), licensing and web performance budgets. Use whenever you place, load, add, replace or style any 3D model, texture, material, sprite, font or sound in this repo.
---

# Harbor Hook asset standard

The look is set (PLAN.md §0): a **cozy Nordic / New England harbor shaded like
clay toys**. That means weathered timber, red and ochre sheds, slate-teal water,
warm lanterns, matte surfaces and soft light. The camera is a narrow-FOV (~30°)
perspective with 90° Q/E rotation and 3 zoom steps, plus a continuous
day → dusk → night cycle. Every asset has to fit this look at 60 fps in a browser.

## 1. What exists

### 3D models: `game/assets/models/<kit>/<name>.glb` (Kenney, CC0)

Only these files are in the repo. Each kit keeps its `License.txt` and `Textures/`.

| Kit | Models |
| --- | --- |
| `mini-characters` | `character-female-a…d`, `character-male-a…e`, `character-worker` (rigged, 32 clips) |
| `watercraft-kit` | `boat-fishing-small`, `boat-row-small`, `boat-tug-a`, `buoy`, `buoy-flag`, `cargo-pile-a` |
| `pirate-kit` | `barrel`, `boat-row-small`, `crate`, `crate-bottles`, `flag-pennant`, `mast-ropes` |
| `survival-kit` | `barrel`, `box`, `box-large`, `bucket`, `fish`, `fish-large`, `resource-planks`, `signpost`, `tool-shovel`, `workbench` |
| `food-kit` | `fish`, `fish-bones`, `mussel` |
| `nature-kit` | `grass_large`, `lily_large`, `log_stack`, `plant_bush`, `rock_largeA/B`, `rock_smallA/C`, `stone_tallA`, `tree_pineDefaultA`, `tree_pineRoundA` |

Character clips: `idle, walk, sprint, jump, fall, crouch, sit, drive, die,
pick-up, emote-yes, emote-no, holding-right/left/both, holding-*-shoot,
attack-*, interact-right/left, wheelchair-*`. For harbor work use `idle`, `walk`,
`sprint`, `sit`, `drive`, `pick-up`, `holding-both` (carrying),
`holding-right` (rod), `interact-*` (working) and `emote-yes/no`.

### Textures: `game/assets/textures/*.png` (original)

`pier_planks`, `concrete_quay`, `wall_clapboard`, `wall_cold_metal`, `cold_tile`,
`office_oak`, `loft_timber`, `brick_smoker`, `proc_stone`, `water_day`,
`water_night`, `water_caustics`. These are seamless tiles. Load them with
`load("res://assets/textures/x.png")` and apply them through `HarborArt.tex_mat()`.

### Other

- Fish card sprites: `game/assets/fish/*.png` (bream, cod, jellyfish, mackerel,
  sardine, snapper, squid).
- Shaders: `game/shaders/harbor_water`, `fish_shadow`, `rod_bend`.
- Fonts: `game/ui/fonts/Nunito-600.ttf` (body), `Nunito-800.ttf` (headings), OFL.
- HUD icons are procedural (`game/ui/hud_icons.gd`), so there are no icon files.
  See the HUD skill.
- 2D pipeline (mock and marketing art, outside Godot): `assets/harbor-assets.js` →
  `assets/png/`, `assets/sheets/`, `assets/manifest.json`.

## 2. Use a model

```gdscript
var boat := HarborArt.model("watercraft-kit", "boat-fishing-small", 1.4)
add_child(boat)
boat.add_child(HarborArt.blob_shadow(0.9))        # contact shadow under it
HarborArt.pop_in(boat)                             # squash-and-stretch entrance

var deckhand := HarborArt.model("mini-characters", "character-worker", 0.9)
add_child(deckhand)
HarborArt.play_anim(deckhand, "holding-both")      # looping clips loop on their own
```

- Always go through `HarborArt.model(kit, name, scale)`. It caches the
  `PackedScene` and returns an empty `Node3D` with a warning if the file is
  missing. Don't `load()` a `.glb` directly.
- Scale stays uniform. Typical scales: characters 0.8–1.0, small props 0.6–1.2,
  boats 1.2–1.6. Match nearby objects in a screenshot.
- Put a `blob_shadow` under things that stand on the ground or float. Only the sun
  casts real shadows.
- Many copies of one mesh (crates, rocks, houses, planks) go in a `MultiMeshInstance3D`.

## 3. Materials and palette

Use `HarborArt.mat(color, roughness = 0.9, emission = BLACK)`. It is cached and
matte (`metallic_specular` 0.25). Pick colors from the palette constants:

| Constant | Color | For |
| --- | --- | --- |
| `TIMBER`, `TIMBER_LIGHT`, `TIMBER_DARK` | `(0.55,0.40,0.28)`, `(0.70,0.54,0.38)`, `(0.30,0.21,0.15)` | Piers, frames, crates |
| `PILING` | `(0.26,0.19,0.14)` | Posts in water |
| `SHED_RED`, `SHED_OCHRE`, `SHED_SLATE` | `(0.66,0.20,0.16)`, `(0.83,0.62,0.27)`, `(0.29,0.42,0.48)` | Building walls (one per building) |
| `CREAM` | `(0.93,0.89,0.80)` | Trim, window frames, sails |
| `ROOF_DARK` | `(0.22,0.25,0.28)` | Roofs |
| `STONE`, `IRON` | `(0.58,0.58,0.56)`, `(0.17,0.19,0.21)` | Quay, fittings |
| `ROPE` | `(0.78,0.68,0.48)` | Ropes, nets |
| `LANTERN`, `EMBER`, `FROST` | `(1.0,0.78,0.42)`, `(1.0,0.52,0.22)`, `(0.62,0.86,1.0)` | Emission only: lamps, smoker, cold store |

Rules:

- Roughness is 0.8–0.95, metallic is 0. No shiny PBR or chrome.
- Saturation stays moderate. A new color has to sit between existing palette
  entries. If you need it more than once, add it as a constant in `HarborArt`.
- Glow comes from `emission` (lanterns at night), not from extra lights. Add an
  `OmniLight3D` only where night-time readability needs one, without shadows.
- Textured surfaces use `HarborArt.tex_mat(tex, tint, uv_scale)` with a tint from
  the palette.

## 4. Code-built architecture

There is no Blender on the main dev machine, so buildings, piers and rooms are built
in code from `HarborArt.box()`, `cylinder()` and `gable_roof()` with palette
materials and textures (see `harbor_set.gd`, `cutaway_room.gd`). Rules:

- Build from many small chamfered-looking parts (planks, posts, trim), not single
  big boxes. **A plain primitive box as a placeholder is never acceptable.**
- Rooms are cut away: walls facing the camera hide on Q/E rotation
  (`cutaway_room.gd`). New rooms follow the same pattern.
- Signs use `Label3D` with Nunito 800 in `TIMBER_DARK` on the wall. Floating labels
  and popups use `HarborArt.world_label()` / `popup()`.
- Check the result at day, dusk and night (`time_of_day.gd`) and at all 4
  rotations and 3 zoom levels.

## 5. Motion (juice)

- Things appearing: `HarborArt.pop_in(node, delay)`.
- Click or sale feedback: `HarborArt.bounce(node)` + `HarborArt.popup(parent, pos, "+$42", color)`.
- Idle life: slow sine bob and sway on boats, buoys, flags and gulls (see
  `harbor_set.gd`). Keep it subtle (a few cm, periods of 2–6 s) and vary the phase
  per instance.
- Characters animate with Kenney clips via `play_anim`. Distant ones stay in `idle`.

## 6. Adding a new asset

1. **License:** CC0 first (Kenney, Quaternius, Poly Pizza CC0), then CC-BY or
   OFL with credit. Nothing ripped, AI-traced from a commercial game, or "free for
   personal use". No recreation of characters or art from an existing game.
2. **Kenney kit download:** fetch the asset page with a browser User-Agent and a
   cookie jar, then request
   `https://kenney.nl/download-link/<hex of "assets/<slug>">` with that page as
   Referer to get a signed zip URL (`curl --ssl-no-revoke` on Windows). Unzip into
   a temp folder outside the repo.
3. **Copy only what you use** into `game/assets/models/<kit>/`: the `.glb` files,
   the kit's `Textures/` and `License.txt`. Don't commit whole kits, FBX/OBJ
   duplicates or previews.
4. Import with `godot --headless --import --path game` and commit the generated
   `.import` files.
5. Add a row to `game/assets/CREDITS.md` (asset, source, license).
6. **Budget check:** keep the web download under 35 MB. Check a screenshot and run
   the fishing bench or a diorama capture if the asset appears many times.
7. Planned sources (PLAN §9, §14): Quaternius *Lowpoly Animated Fish* (CC0) for
   3D fish, Kenney audio packs for UI and stingers, CC0/CC-BY music (lazy-loaded
   on web).

Original textures go in `game/assets/textures/`: seamless, 256×256 px, matte
painterly, palette-matched. Check the 2×2 wrap in the Asset Foundry
(`tools/asset-studio/index.html`).

## 7. The 2D sprite pipeline

- `assets/harbor-assets.js` is a deterministic Canvas 2D generator for characters,
  goods, fish, props and textures.
- `tools/asset-studio/index.html` (Asset Foundry) lets you tweak them and export
  at 1×, 2× or 4×.
- `node tools/export-assets.mjs` (Node 24 + headless Chrome/Edge) regenerates
  `assets/png/`, `assets/sheets/` and `assets/manifest.json`.
- **Never hand-edit the generated PNGs or the manifest.** Change the generator and
  re-export. CI checks that every manifest entry exists.

## 8. Performance (non-negotiable)

- Renderer: `gl_compatibility` (WebGL 2). No SSAO, SSR, SDFGI, volumetric fog,
  Decals or compute.
- The sun is the only shadow caster. Set `cast_shadow = OFF` on small props,
  water and blob shadows.
- Budgets: ≤ 400 draw calls in the diorama, ≤ 20 animated characters on screen,
  60 fps on a mid-range laptop iGPU in the browser.
- Caching: if you add a `static var` that holds a Resource, also add a clear
  function and call it from `App.clear_caches()`, or Godot leaks at exit.
- Particles and extra effects check `Settings.is_low_effects()` (Settings → effects quality low/high) and cut back when it is on.

## 9. Checklist

- [ ] Loaded through `HarborArt.model()`, `mat()`, `tex_mat()` with palette colors.
- [ ] Matte, palette-matched, no placeholder primitives. Blob shadow where it touches the ground or water.
- [ ] Looks right at day, dusk and night, from 4 rotations and 3 zooms (screenshot checked).
- [ ] License is CC0, CC-BY or OFL, recorded in `game/assets/CREDITS.md`, and the kit `License.txt` is kept.
- [ ] Only the used files committed, with their `.import` files.
- [ ] Draw calls and web size within budget. Tests (including the exit-leak check) pass.
