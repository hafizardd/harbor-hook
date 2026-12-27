# Web Export Hosting, Compression & Size Budgets

Harbor Hook's web build is the free Chapter 1 demo (`Web` preset in
`game/export_presets.example.cfg`, feature tag `demo`). Players load the engine
(`.wasm`), game data (`.pck`) and loader (`.js`) before the main menu appears,
so keeping both the raw `.pck` and the compressed first transfer small directly
controls time-to-menu.

## 1. Download budgets (#254)

| Artifact | Budget | Measured (`Web` preset) |
| --- | --- | --- |
| Web Demo `.pck` (uncompressed) | **≤ 7.00 MB** | **6.71 MB** (6.40 MiB) — down from 15.25 MB (14.54 MiB) |
| Web Demo `.pck` (Brotli-11) | — | **5.77 MB** (5.50 MiB) — down from 12.98 MB (12.38 MiB) |
| Engine `.wasm` (single-threaded 4.8) | — | ~32.0 MB raw → ~9.5 MB Brotli |
| First load total (Brotli) | **≤ 20.00 MB** | **~15.4 MB** — down from ~22.6 MB |
| Deferred soundtrack (`music/*.ogg`) | Loaded after menu | **5.32 MB** (9 OGG tracks, fetched on demand after startup) |

What shrank the `.pck` from **15.25 MB → 6.71 MB (-56%)**:

1. **Deferred web music (-5.56 MB):** `assets/audio/music/*` is excluded from
   the `Web` and `Web Full` `.pck` presets. On Web builds, `Music`
   (`game/autoload/music.gd`) fetches `music/<state>.ogg` asynchronously via
   `HTTPRequest` after the main menu is already visible and decodes it with
   `AudioStreamOggVorbis.load_from_buffer()`. If `music/` is omitted or offline,
   the game stays silent with zero errors or warnings. Desktop builds keep all
   9 tracks bundled in the `.pck`.
2. **Kenney colormaps (-0.81 MB):** The five Kenney `colormap.png` files are
   gradient palette strips where all 23,911 model UVs sit at strip centers.
   Importing them at `256×256` lossless (`compress/mode=0`,
   `process/size_limit=256`, `detect_3d/compress_to=0`) replaces five 174.8 KB
   S3TC `.ctex` files (874 KB total) with 60.6 KB total and removes BC1 block
   quantization noise.
3. **Unused water textures removed (-0.07 MB):** `water_caustics.png`,
   `water_day.png`, and `water_night.png` were removed from
   `game/assets/textures/` and excluded in `export_presets.example.cfg` (the 2D
   mock copies under `assets/png/textures/` stay intact).
4. **3D surface texture mipmaps (+0.17 MB):** Enabled `mipmaps/generate=true` on
   all 10 3D surface textures under `game/assets/textures/` to eliminate distant
   aliasing shimmer and reduce texture-cache misses.
5. **Selective demo filtering (-2.17 MB):** `Web` uses `export_filter="exclude"`
   instead of `all_resources`, leaving out dev/test files, Chapter 4 branch
   harbor shore masks (`shore_mask_saltbridge.png`, `shore_mask_kestrel.png`),
   `sim_debug`, and rare color-morph thumbnail cards (`*_golden.png`,
   `*_albino.png`, `*_spotted.png`, `*_dusk.png`) whose 3D meshes and turntables
   are already generated procedurally.

## 2. Exporting and preparing a web release

```bash
cp game/export_presets.example.cfg game/export_presets.cfg
mkdir -p exports/web
godot --headless --path game --export-release "Web" ../exports/web/index.html

# Copy deferred music/*.ogg beside index.html, precompress .br/.gz sidecars,
# and fail if any budget (<= 7 MB .pck, <= 20 MB Brotli first load) is exceeded:
node tools/check-web-budget.mjs --dir exports/web --prepare
```

Pass `--demo-music` with `--prepare` to copy only the 8 Chapter 1 tracks
(omitting `ending.ogg`).

Without Godot export templates installed (for example in local checks or CI),
you can still measure the exact `.pck` budget via `--export-pack`:

```bash
node tools/check-web-budget.mjs --pack        # builds real Web Demo .pck via Godot
node tools/check-web-budget.mjs --static      # fast preset & asset check (no Godot)
```

## 3. Hosting compression headers (Brotli / gzip)

Godot's single-threaded `index.wasm` (~32 MB uncompressed) compresses to
**~9.5 MB** with Brotli (`~11.5 MB` with gzip). **Never serve `.wasm` or `.pck`
uncompressed** — players on an uncompressed host download ~39 MB instead of
~15 MB.

Verify what your live host actually sends:

```bash
curl -sI -H "Accept-Encoding: br, gzip" https://<your-host>/index.wasm | grep -iE "content-type|content-encoding|content-length"
curl -sI -H "Accept-Encoding: br, gzip" https://<your-host>/index.pck  | grep -iE "content-type|content-encoding|content-length"
```

Expected headers:

- `Content-Type: application/wasm` for `.wasm` (required for streaming WebAssembly
  compilation in browsers)
- `Content-Type: application/octet-stream` for `.pck`
- `Content-Type: audio/ogg` for `music/*.ogg`
- `Content-Encoding: br` (preferred) or `Content-Encoding: gzip` for `.wasm`,
  `.pck`, `.js`, and `.html`
- `Vary: Accept-Encoding` whenever compressed variants are served
- Do **not** double-compress `music/*.ogg` (Ogg Vorbis is already compressed)

> **Note on `Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy`:**
> Harbor Hook exports with `variant/thread_support=false` (single-threaded), so
> `SharedArrayBuffer` and COOP/COEP headers are **not** required.

### Host recipes

#### itch.io
Upload a `.zip` containing `index.html`, `index.js`, `index.wasm`, `index.pck`,
icons, and `music/*.ogg` (do **not** include `.br`/`.gz` sidecars; itch.io's
CDN negotiates compression automatically, and verify with `curl -sI` after
upload that `.wasm` and `.pck` receive `content-encoding: br` or `gzip`).

#### Cloudflare Pages
Cloudflare Pages automatically serves Brotli/gzip on the fly for `.html`, `.js`,
`.wasm`, and `.pck` (up to Cloudflare's 25 MB per-file limit — keep `index.wasm`
compressed or use a custom smaller template if `.wasm` exceeds 25 MB, as
Cloudflare Pages caps individual uploaded files at **25 MiB**). Set caching
headers in `exports/web/_headers`:

```text
/*.wasm
  Content-Type: application/wasm
  Cache-Control: public, max-age=31536000, immutable

/*.pck
  Content-Type: application/octet-stream
  Cache-Control: public, max-age=31536000, immutable

/music/*.ogg
  Content-Type: audio/ogg
  Cache-Control: public, max-age=31536000, immutable
```

#### Nginx (using precompressed `.br` and `.gz` sidecars)
Run `node tools/check-web-budget.mjs --dir exports/web --prepare` so `.br` and
`.gz` files sit next to `.wasm`, `.pck`, and `.js`, then enable `brotli_static`
and `gzip_static`:

```nginx
location / {
    brotli_static on;
    gzip_static on;
    types {
        text/html html;
        application/javascript js;
        application/wasm wasm;
        application/octet-stream pck;
        audio/ogg ogg;
        image/png png;
        image/svg+xml svg;
    }
    add_header Vary Accept-Encoding always;
}
```

#### Caddy
Caddy automatically serves precompressed `.br` and `.gz` files next to the
uncompressed asset when `precompressed br gzip` is enabled:

```caddyfile
file_server {
    precompressed br gzip
}
```

#### Local testing
Python's `http.server` does **not** serve precompressed `.br` files, so raw size
is transferred locally (which is fine for local testing). Make sure `music/` is
copied into `exports/web/music/` so lazy-loaded tracks resolve with HTTP 200.

## 4. Future follow-up: custom smaller Web export template

The remaining ~9.5 MB Brotli (~32 MB raw) comes from Godot 4.8's stock
single-threaded Web `.wasm`, which compiles in unused engine modules (3D
physics engines, XR, navigation, Vulkan/Forward+ pieces, unused audio/image
codecs). Building a custom Web template with `scons platform=web
disable_physics_3d=yes disable_xr=yes disable_navigation=yes optimize=size lto=full`
(see Godot's [Optimizing a build for size](https://docs.godotengine.org/en/4.8/engine_details/development/compiling/optimizing_for_size.html))
can cut the `.wasm` by roughly 35–45% and bring the total Brotli first load near
10 MB.
