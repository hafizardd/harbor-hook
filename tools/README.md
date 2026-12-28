# Developer tools

Scripts here are run from the repo root with the Godot 4.8 console binary and
`--path game`. They are dev-only: nothing in `game/tools/` ships in the export.

## Tests

```bash
GODOT=/path/to/Godot_v4.8-stable_console tools/run_godot_tests.sh
GODOT=/path/to/Godot_v4.8-stable_console tools/run_godot_tests.sh verify_m9_art
```

## Soundtrack (#108)

`tools/soundtrack/compose.py` holds the original music as code: it writes MIDI,
renders melody, bed and percussion with FluidSynth and mixes them to
`exports/soundtrack/`. Needs numpy, ffmpeg, FluidSynth 2 and GeneralUser GS:

```bash
FLUIDSYNTH=/path/to/fluidsynth SOUNDFONT=/path/to/GeneralUser-GS.sf2 python tools/soundtrack/compose.py menu
```

## Fish art pipeline (M9, #32 #33 #36)

| File | What it is |
| --- | --- |
| `game/scripts/fish_mesh.gd` | `FishMeshBuilder`: code-built low-poly meshes for all 40 species and 5 morphs |
| `game/shaders/fish_swim.gdshader` | The one swim shader: vertex wave, fake form shading, depth tint |
| `game/tools/render_fish_cards.gd` | Renders the journal cards into `game/assets/fish/` |
| `game/tests/verify_m9_art.gd` | Checks meshes, cards, shader and cache clearing |

The meshes are original geometry, not imported assets. Model space is nose at
`+X`, tail at `-X`, exactly 1.0 long on X at scale 1.0. The cards scale by
`base_length_cm / 100.0`; the fishing view applies a 1.65x readability lift
(floored at 0.38, capped at 2.4) so a small species still reads at 10-18 m.
Bodies are lofted and flat-shaded with vertex colours from the species palette;
the pattern (`stripes`, `spots`, `bands`, `mottled`, `speckles`) is baked per
vertex. Vertex colours are sRGB: `StandardMaterial3D` linearises them, and the
swim shader does it once in the fragment. The ten archetypes in
`species.json.body` (`round`, `slim`, `flat`, `eel`, `tuna`, `shark`, `angler`,
`blob`, `squid`, `lobster`) get their own silhouette, and the weight/length
ratio varies girth within an archetype.

The morph palettes are `golden`, `albino`, `spotted` and `dusk` on top of
`normal`. Meshes are cached by `id|morph`; `FishMeshBuilder.clear_caches()` is
called from `App.clear_caches()` so the GPU resources do not outlive the
RenderingServer (test #10).

### Render the cards

```bash
& "D:\tools\godot\Godot_v4.8-stable_win64_console.exe" --path game --rendering-driver opengl3 -s res://tools/render_fish_cards.gd -- game/assets/fish 256
& "D:\tools\godot\Godot_v4.8-stable_win64_console.exe" --headless --path game --import
```

Args are the output folder (default `res://assets/fish`) and the card size
(default 256). Every species and morph is rendered from a transparent
`SubViewport` (soft key light, ambient environment, front three-quarter camera)
and saved as `<id>.png` for normal and `<id>_<morph>.png` for the four morphs:
40 x 5 = 200 PNGs. Commit the PNGs with their generated `.import` files. The
card set is ~1.8 MB at 256 px.

Regenerate every card when the mesh, palette or lights change; do not hand-edit
a PNG. The journal, HUD and summary modal read the cards through
`species.json.sprite`.

### Look at the fish in the water

```bash
& "D:\tools\godot\Godot_v4.8-stable_win64_console.exe" --path game --rendering-driver opengl3 -s res://tools/capture_fishing.gd -- <out_dir> pier 1280x720
& "D:\tools\godot\Godot_v4.8-stable_win64_console.exe" --path game --rendering-driver opengl3 -s res://tools/capture_fishing.gd -- <out_dir> boat 2560x1440
```

Put captures in a temp folder outside the repo. The swim shader must compile
under `--rendering-driver opengl3`, not only headless.

### Reference

The Quaternius *Lowpoly Animated Fish* pack (CC0) is a shape/proportion
reference only; no file from it is copied, committed or loaded. Credit is in
`game/assets/CREDITS.md`.
