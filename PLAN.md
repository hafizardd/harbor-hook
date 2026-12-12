# Harbor Hook — Working Plan (v3: management sim + hands-on fishing)

Status: design direction set. Reference: *The Executive – Movie Industry Tycoon*
(camera, layout and game structure only; theme, art, names and UI are our own).
Last updated: 2026-12-12

## 0. Decisions so far

| Topic | Decision |
| --- | --- |
| Genre | Fishing-company management sim with an isometric cut-away diorama, like The Executive |
| Hands-on fishing | **Kept.** The player can fish themselves (the v1 cast loop), from the pier or as skipper of a boat trip |
| Player character | **Visible** in the diorama: the owner, who works in the office and can walk out to fish |
| Era | Present-day small harbor, no decade-by-decade tech history (see §2) |
| Name | **Harbor Hook** |
| Web build | **Yes**, as the playable mock/demo; desktop (Windows) is the main release |
| Platform | PC first, mouse + keyboard; mobile not a v1 goal |
| Business model | Premium ($10–15), no ads |
| Central twist | Fish starts losing value the day it lands (the spoil clock) |

## 1. Goal

- Build a small, original fishing-company management sim where you can also
  fish yourself, as a paid side project.
- Web build first as the playable mock (itch.io), then a Windows build for Steam.
- Prove the loop before content: a stranger plays one in-game year (~45 min),
  fishes at least once by choice after the tutorial, understands *why* each
  trip earned what it did, and asks for "one more season".
- Out of scope for v1: multiplayer, accounts, cloud save, mobile, AI rival
  companies, multiple harbors, modding, paid DLC.

## 2. Concept

One-liner: *Grow a one-rod pier business into a harbor fishing company: fish
with your own hands, crew the boats, beat the spoil clock, and sell before the
market floods.*

**Two layers, one world:**

1. **Hands-on fishing (60–90 s per session).** The v1 cast loop: choose a depth
   band, cast, steer the line past hazards, hook, reel in a timing bar, land the
   fish. Played from the pier, or from the boat when you skipper a trip.
2. **Management (the main game).** From the diorama office: plan trips, hire
   crew, build rooms, process and sell. Crewed trips run without you.

**Why you keep fishing yourself** (so it never feels like a chore or optional
filler):

- **Early game:** you start with one rod and a pier. Fishing pays for the first
  boat's fuel. Fishing is the tutorial.
- **Better results:** trips you skipper land a higher grade and can catch
  species only you can hook (rare and trophy fish).
- **Know-how:** your first hand-catch of a species reveals its depth, season
  and best gear for the whole company (feeds the trip planner).
- **Festival:** the yearly harbor festival has a fishing contest you play.
- **Never forced:** any trip can be auto-fished. Auto uses your crew's skill,
  so playing it yourself is worth more but skipping is never a punishment.

**Central twist — the spoil clock.** Every catch, yours or the crew's, loses
grade every day on the dock. Sell fast and cheap (dock auction), sell slow and
dear (wholesaler, restaurant contract), or process it (smoke, later can) into
stock that keeps. Visible in the diorama: crates in the cold store turn
green → yellow → red.

**Era and tone:** present-day small harbor, warm and cozy, light humor. No
historical tech timeline (simpler, fits CC0 low-poly kits, no research on
period detail). Progress comes from know-how, rooms and boats instead.
Career: 20 in-game years with a score, then endless mode.

**Reference mapping** (Executive mechanic → ours):

| The Executive | Harbor Hook |
| --- | --- |
| Film project (pre-production → production → post) | **Trip**: Plan → Provision → At sea → Landing & grading → Process → Sell |
| Genre + theme choice | Fishing ground + target species + gear |
| Director / star / crew | Skipper (you or a hire) / deckhands / processors, each with traits |
| Budget split across departments | Trip budget split: fuel (range), ice (freshness), bait/gear (yield) |
| Critics score vs audience score | **Grade** (quality, freshness) vs **Price** (demand on sale day) |
| Profitable film → sequel | Profitable product → **house brand** (e.g. "Harbor Hook Smoked Mackerel") |
| Genre/theme trends % | Market demand % per species and product |
| Genre / franchise fatigue | **Market saturation**: sell too much to one buyer and the price drops, recovers when rested |
| Distributor vs self-release | Dock auction (instant, low) vs wholesaler (takes a cut and the risk) vs direct contracts (best price, needs reputation) |
| Ancillaries / back catalogue | Processed stock and standing contracts that pay over time |
| Research points | **Know-how** points → grounds, species, gear, processing, buyers |
| Studio star rating | Harbor reputation (stars) |
| Awards season | Yearly harbor festival: fishing contest + best-product prize |
| Production incidents | Storms, engine failure, net loss, record haul, inspector visit |
| Office grows | Building grows: pier shack → dock office → warehouse, room by room |
| *(no equivalent)* | **You fish yourself** — the hands-on layer |

## 3. Audience and session

- PC players who like light management sims (Game Dev Tycoon, The Executive,
  cozy builders) and casual fishing games. 18–45.
- Sessions of 30–90 min; pause anytime; save anywhere.
- Mouse first, keyboard shortcuts for time, speed and panels. Readable at
  1080p and on a laptop; no color-only cues (grade = letter + color + icon).
- Web mock must run in a desktop browser; phone browsers are not a target.

## 4. Views and camera

Two views of the same world, swapped with a short camera move.

### 4a. Diorama view (management, ~80% of play time)

What the reference does (from your screenshot and reviews): one building as a
floating cut-away room, two near walls removed, on a thick slab, surrounded by
a themed backdrop on a plain ground; high fixed angle; staff at desks with name
tags. Reviewers said the room is mostly a backdrop to menus.

What we do:

- **Camera:** orthographic `Camera3D`, pitch ~30°, yaw 45°. Pan bounded, 3 zoom
  steps, rotate in 90° steps (Q/E); the walls facing the camera hide.
- **Diorama:** the building on a pier slab cut out of the sea; water plane,
  berths, crane, crates, gulls, lamp post; a stylized sea fading to fog beyond
  (our version of the film-set backdrop). Day/night and weather tint.
- **The room does work:**
  - The **player character** (you pick a look at start) sits at the office desk,
    walks to the pier to fish, boards the boat to skipper. Click them for your
    actions.
  - Boats visibly leave and return; a trip chip floats over the empty berth.
  - Cold-store crates appear per catch and change color as grade drops.
  - Smoker smokes, stock stacks on shelves.
  - Staff walk between rooms (waypoints, not full pathfinding), with mood
    icons and simple faces/hats (reviewers disliked faceless NPCs).
  - Clicking a room or person opens its panel.
- **Rooms (unlock order):** Office → Cold store → Processing floor → Net loft →
  Sales counter → Crew mess → second berth. 2–3 upgrade tiers each, visible.

### 4b. Fishing view (hands-on)

- Camera moves from the diorama down to the pier or boat and switches to a
  **side cut-away of the water**: surface at top, 3 depth bands below, the
  player character's silhouette on the pier/boat. Same low-poly art, same palette,
  so it reads as the same world.
- Pier fishing uses the shallow band only. Boat fishing opens the bands the
  ground has (shallow / mid / deep).
- Exit back to the diorama at any time; the catch goes to the cold store.

## 5. UI layout

Mirrors genre conventions, not the reference's art.

- **Top-left:** money, reputation stars, know-how points.
- **Top-right:** pause / 1× / 2× / 3×, date (day, month, season, year), menu.
- **Left:** goals checklist (also the tutorial).
- **Right, stacked collapsible cards:** Market (demand % with arrows), Stock &
  contracts income, one card per active trip or batch with a progress bar and
  next step.
- **Bottom toolbar (8):** Plan trip, **Go fishing**, Fleet, Staff, Market,
  Know-how, Build, Finances.
- **Trip report** after each sale: grade, price, costs, profit, and *why*
  ("Gillnet poor for cod −15%", "Mackerel low: sold here 3× this month",
  "You skippered: +1 grade").
- **Fishing HUD (4b):** depth band selector, line tension/timing bar, catch
  counter, day timer, "Auto-fish the rest" button.

## 6. Core loop

Session: check market + goals → plan a trip (choose crew skipper, or yourself)
→ crew trip leaves; meanwhile run the office or fish from the pier → boats land
→ grade, store or process → choose buyer and timing → trip report → spend
money / know-how → repeat.

**Trip pipeline** (one card on the right; 4–8 in-game days):

1. **Plan** — ground, target species, gear, skipper and crew, budget sliders.
2. **Provision** — 1 day, costs paid.
3. **At sea** — crew skipper: days pass with 0–1 event (choice). **You as
   skipper:** each day at sea is one fishing session (60–90 s) in view 4b, or
   press auto for that day. The game clock is paused while you fish.
4. **Landing & grading** — haul by species and grade (A–D).
5. **Store / Process** — cold store loses grade daily; processing converts to
   stock.
6. **Sell** — buyer choice, saturation updates, trip report.

**Pier fishing:** available any day from the toolbar or by clicking your
character. One session costs one in-game day of your time (you are not in the
office that day: no hiring or building). Small, common fish; good early cash,
bait, and first-catch know-how.

**Meta loop:** profit → rooms and boats → know-how → contracts and festival →
year-end review.

## 7. Systems (first-pass rules, tune in a spreadsheet)

### Hands-on fishing (from v1, refined)

- **Controls:** click to choose depth band, click+hold to cast (power), move
  the mouse (or A/D) to steer the sinking line around hazards, click when a fish
  bites to hook, then hold/release to keep the reel marker inside a moving
  safe zone. Keyboard-only alternative for all of it.
- **Depth bands:** shallow (common, easy, cheap), mid (seasonal, medium),
  deep (rare, hard reel, hazards like snags and jellyfish). Ground decides which
  bands exist.
- **Fish:** each species has depth, season, fight pattern (steady, darting,
  heavy) and a distinct silhouette. Rare/trophy fish only on hand-fishing.
- **Failure:** a lost fish or snapped line wastes time and a bit of bait;
  never lose the boat or money. A bad session is a speed bump.
- **Grade from skill:** clean reel (few slack/strain moments) = higher grade.
- **Gear:** rod/reel/line upgrades in the Net loft widen the safe zone, add
  line strength, unlock deep band.
- **Auto-fish:** result = expected haul × crew skill, never better than a good
  hand session. Avoids forcing the minigame in late game.

### Business

- **Time:** 1 tick = 1 in-game day; paused during fishing sessions. Seasons
  change species and storm odds.
- **Haul (crew trips):** `base(ground, species, season) × gear_fit ×
  skipper_skill × crew_morale × bait_budget × event`, shown as a range on the
  plan screen that narrows with know-how.
- **Grade:** start from skipper (or your session) + ice budget; drops one step
  every N days in the cold store; N grows with upgrades.
- **Price:** `species_base × demand_trend × saturation(buyer) × grade_mult ×
  buyer_terms`. Demand drifts with mean reversion; festivals and events spike.
  Saturation per buyer: pressure decays ~10%/day; multiplier `1/(1 + k × pressure)`.
  Always shown before you commit.
- **Staff:** role (skipper, deckhand, processor, clerk), 1–3 skills, one trait,
  salary, morale. Trait pairs adjust morale. Gentle, visible decay.
- **Reputation:** 0–5 stars from grades sold, contracts met, festival. Unlocks
  buyers. Slow decay only when you stop delivering.
- **Know-how:** per trip, more for new grounds/species and first hand-catches.
  ~8 nodes in the slice.
- **Brands (post-slice):** 3 profitable batches of one product → house brand
  with a price bonus that fades if over-produced.
- **Parallel work:** a crew trip can be at sea while you fish from the pier and
  the last catch is processed (answers the reference's "one film at a time" complaint).

## 8. Vertical slice scope

**In scope (one in-game year, ~45 min):**

- One harbor, building with 4 rooms (Office, Cold store, Processing, Net loft),
  2 tiers each.
- Player character (3 looks), pier fishing, 1 boat you or a hire can skipper.
- Fishing view with 3 depth bands, 2 hazards, 3 fight patterns, auto-fish.
- 3 grounds (1 locked), 6 species (3 common, 2 seasonal, 1 rare hand-only).
- Products: fresh, smoked. Buyers: dock auction, wholesaler, 1 restaurant contract.
- 6–8 hireable staff, 4 roles. 5 events, 1 festival with fishing contest,
  year-end summary.
- Full HUD, trip report, goals as tutorial, save/load, settings.
- **Web build (the mock)** + Windows build.

**Out of scope for the slice:** canning, brands, multiple boats, rivals, loans,
second harbor, endless mode, localization, achievements, gamepad.

## 9. First five minutes (beat by beat)

1. **0:00** Camera fades in on a tiny pier shack. Your character stands on the
   pier with a rod. Goal: "Catch 3 fish".
2. **0:15** Click your character → fishing view. Shallow band only. Cast, steer,
   hook, reel. First fish lands with a splash and coin pop. Species card:
   "Mackerel — shallow, spring–autumn" (first-catch know-how).
3. **1:30** Third fish. Back to the diorama; three green crates in the cold corner.
   Goal: "Sell your catch".
4. **1:50** Market card: auction pays now; the café pays more but wants 5 fish by
   Friday. Most players sell now.
5. **2:10** Goal: "Fix up the boat" (money from fish). The boat at the berth
   loses its tarp. Goal: "Take her out yourself".
6. **2:40** Plan screen: one ground, you as skipper. Boat leaves; camera follows
   to the fishing view with shallow + mid bands. A mid-band fish fights harder.
7. **3:40** Back on the dock: a bigger haul. Goal: "Hire a deckhand". They walk
   in. Next day the unsold crates turn yellow (grade B): spoil clock learned
   without text.
8. **4:20** Trip report with two "why" lines ("You skippered: +1 grade").
9. **4:40** Goal: "Send the crew out while you fish the pier". Two things now
   happen at once. The loop is open.

## 10. Technical plan

- **Engine:** Godot 4.8-stable (pinned in `game/project.godot`). GDScript, so the web build
  works (Godot 4 C# cannot export to web).
- **Rendering:** low-poly 3D, orthographic diorama, Compatibility renderer
  (required for web); no SSR/SDFGI/volumetrics. The fishing view is the same 3D
  scene with a side-on camera and a stylized water cross-section.
- **Architecture:** simulation is plain data and code with no nodes: `Sim`
  ticks days, owns state, emits signals. Diorama, fishing view and UI read state
  and send commands. The fishing minigame is a self-contained scene that returns
  a `CatchResult` to the sim. Enables a headless "auto-play 10 years" balance
  script and clean saves.
- **Data:** species (incl. depth, fight pattern), grounds, gear, buyers, traits,
  rooms, know-how, events as Resources/JSON.
- **Scenes:** Boot, Main Menu, Harbor (diorama + HUD), Fishing, modal panels.
- **UI:** one Godot `Theme` from day one; reusable card, stat row, progress
  bar, tooltip.
- **Save:** versioned JSON in `user://` (IndexedDB on web), autosave weekly.
- **Web mock:** single-threaded export (no special server headers, works on
  itch.io), Brotli, compressed textures. Budget: first load under ~20 MB,
  60 fps on a mid-range laptop browser.
- **Build/CI:** GitHub Actions exports web + Windows on tags.
- **Tools:** Git + LFS, Blender (glTF), CC0 kits (Kenney, Quaternius) recolored
  to one palette, Audacity, a balance spreadsheet.

## 11. Milestones (8–10 h/week)

- **M0 (week 1) — DONE:** repo, this plan, Godot 4.8-stable (`gl_compatibility`)
  camera spike (`game/scenes/harbor_spike.tscn`): orthographic diorama with one
  cut-away office room, automatic 2-wall hiding on 90° Q/E rotate, 3 zoom steps,
  bounded pan, and smooth camera move into a 3-band side water view. Verified
  headlessly (`game/tests/verify_m0_spike.gd`) and via single-threaded Web export
  (`8.09 MB` Brotli / `9.75 MB` gzip, `0.50 MB` `.pck`, zero console errors in
  Chromium/Edge WebGL 2.0 without COOP/COEP headers). Gate passed; ready for M1.
- **M1 (weeks 2–3) — DONE:** gray-box **fishing** (v1 loop) implemented in
  `game/scenes/fishing_session.tscn` + `game/scripts/fishing_session.gd`, backed
  by `game/data/species.json`, `game/sim/species_db.gd`, and `game/sim/catch_result.gd`:
  3 depth bands (Shallow/Mid/Deep, with pier vs boat restrictions), cast power bar,
  mouse + keyboard (`A`/`D`) sinking-line steering past moon jellyfish and kelp snags,
  bite/hook timing window, tension/safe-zone reel bar with 3 fight patterns
  (`steady`, `darting`, `heavy`), skill-based grading (`A`–`D`), auto-fish fallback,
  and `CatchResult` hand-off wired into `harbor_spike.tscn` (`F`). Verified headlessly
  via `game/tests/verify_m1_fishing.gd`. Ready for M2 (gray-box management sim).
- **M2 (weeks 4–6) — DONE:** plain-data **sim** (`game/sim/harbor_sim.gd`, no Nodes)
  backed by `game/data/grounds.json` and `game/data/buyers.json`, plus M2 Debug UI
  (`game/scenes/sim_debug.tscn`): 120-day 4-season calendar, trip pipeline
  (`Plan → Provision → At sea → Landing → Cold Store / Smoker → Sell`), daily spoil
  clock (`A→B→C→D`), market demand drift & buyer saturation (`1/(1 + k×p)`, 10%/day
  recovery), quote-vs-sale parity with `"why"` report lines, and M1 `CatchResult`
  ingestion. Verified by headless 1-year run (`game/tests/verify_m2_sim.gd`): blind
  auction dumping ends Year 1 at `$-452.49` (`0.60★`) vs smart selling + smoking at
  `$5,604.63` (`5.00★`). Gate passed; ready for M3 (diorama hookup).
- **M3 (weeks 7–9) — DONE:** diorama hookup (`game/scripts/harbor_diorama.gd`,
  `game/scripts/harbor_hud.gd`, `game/data/staff.json`, wired into `harbor_spike.tscn`):
  Office, Cold Store (live grade-colored 3D catch crates reflecting the spoil clock),
  Smoker Shed (unbuilt/built states + rising smoke puffs), Net Loft upgrade, boat
  departure/return with floating `Label3D` berth trip chip, 6 hireable staff across
  4 roles walking pier waypoints, 3D raycast click-to-open hitboxes, real Harbor HUD
  (Pause/1×/2×/3×/+1d, live Trip/Stock/Market cards, slide-out Plan Trip / Market /
  Staff / Build panels), and live M1 `FishingSession` → M2 `HarborSim` catch ingestion.
  Verified via `game/tests/verify_m3_diorama.gd`. Ready for M4 (slice content, events,
  festival, goals/tutorial, save/load).
- **M4 (weeks 10–12) — DONE:** vertical-slice content wired end-to-end:
  5 harbor events (`game/data/events.json`) with choice modals, Yearly Harbor
  Festival on Autumn Day 15 (45 s fishing contest vs named rivals Mara Quinn /
  Captain Hal / Juno Park), 6-step progressive tutorial Goals checklist in HUD,
  Year-End Review modal, and versioned JSON save/load (`user://harbor_save_v1.json`,
  schema v1, manual Save/Load + weekly autosave). Verified via
  `game/tests/verify_m4_slice.gd` and clean single-threaded Web export
  (`exports/web/index.html`). Ready for M5 (playtests, balance, juice, sound).
- **M5 (weeks 13–14) — DONE (build ready for playtests):** procedural cozy SFX
  synthesizer (`game/scripts/harbor_audio.gd` — cast, bite, catch, snap, coin, click;
  persisted mute/volume settings), Main Menu with Skipper Name & 3 looks
  (`Oilskin` / `Knit` / `Captain`) + Continue Save (`game/scenes/main_menu.tscn` set
  as main scene), and verified via `game/tests/verify_m5_polish.gd`.
- **M6 (weeks 15–16) — DONE (CI & export pipeline ready):** automated GitHub Actions
  release workflow (`.github/workflows/release.yml`) running all M0–M5 headless tests
  and exporting single-threaded Web + Windows Desktop builds on `v*` tags or manual
  dispatch. Ready for external playtests and public demo tag (`v0.5.0`).

Two games in one is the biggest scope risk; that is why fishing (M1) and the
sim (M2) each get their own gate before art.

## 12. Validation

- Observe 5–10 players for 30–45 min without helping. Track: time to first
  catch and first sale; whether they fish again after the tutorial; ratio of
  self-skippered to auto trips; whether they notice the spoil clock without text;
  whether they ever wait or process instead of dumping at auction; whether they
  can explain one trip report; whether they start year 2.
- Gates: if nobody fishes after the tutorial, the hands-on rewards are too
  weak (or the minigame isn't fun). If everyone always skippers, auto is too
  weak and the management layer gets ignored. If everyone dumps at auction,
  the spoil/sell choice isn't working.

## 13. Market and positioning

- The Executive (Aniki Games, Feb 2025, $14.99): Very Positive on Steam (~80%,
  1,000+ reviews). Praised for layered management; criticized for repetition,
  menus over visuals, one project at a time, opaque balance, harsh star decay,
  abrupt ending. §4–§7 answer each.
- Fishing management is getting crowded (*Fishing Company Tycoon: Harbor to
  Market* Q1 2027, *AquaCo*, *Fishing Tycoon Simulator*, a processing builder in
  Early Access). Market saturation alone isn't new. Ours: **diorama-first
  presentation + you fish yourself + spoil clock + named crew.**
- $10–15 premium; free web demo; diorama + fishing GIFs lead marketing.

## 14. Risks

- **Two games in one:** separate gates (M1, M2); fishing kept to one view and
  one control scheme; no fishing-only content tracks.
- **Fishing becomes a chore late game:** auto-fish, hand-only rewards stay
  special (rare fish, festival), not required for income.
- **UI workload:** theme and components early; one layout pattern everywhere.
- **Balance:** headless auto-play + spreadsheet; formulas shown in trip reports.
- **Repetition:** seasons, event choices, contracts with deadlines, visible upgrades.
- **Web performance:** M0 gate; low poly; fall back to desktop-only demo if needed.
- **Looking like a clone:** our theme, palette, building, names, icons; never
  copy the reference's UI art or text.
- **Asset licensing:** CC0/CC-BY only, attribution log.
- **Solo burnout:** weekly goals, stop rules, playtest each milestone.

## 15. Decided 2026-12-12 (and the mock)

- **Player look:** simple customization: name + 3 looks (oilskin, knit, captain).
  Colors per look can come later.
- **Festival contest:** score-based against named rivals. Rivals post their best
  weight before the day (e.g. Mara Quinn 5.2 kg); you fish 45 s and the heaviest
  total wins. Simple to build (no rival AI), still gives the harbor characters.
  Rivals improve each year.
- **Name:** "Harbor Hook" is locked for store pages.
- **Clickable HTML mock:** `mock/index.html` (also published as a private
  artifact). It plays the first-five-minutes path: pick a look, pier fishing,
  selling with spoil and saturation, boat repair, a self-skippered trip, hiring,
  a crew trip with a radio event, building processing and smoking, and the
  festival contest.
- **Procedural Asset Foundry & Starter Asset Pack:**
  - `assets/harbor-assets.js`: deterministic Canvas 2D procedural engine generating
    seamless tileable textures (`256×256` coastal sea day/night, caustics, pier
    planks, office oak, cold-store tile, processing stone, loft pine, quay
    concrete, clapboard walls, corrugated cold metal, kiln brick), customizable
    characters (`160×220` + side-view angler poses + circular portraits),
    graded ice-packed fish crates (`A`–`D` across species), smoked goods & harbor
    cargo, 6 fish species + moon jellyfish, and isometric props, lighthouse, and
    trawler sprites (`boat_repaired`, `boat_tarped`).
  - `tools/asset-studio/index.html`: interactive **Harbor Hook Asset Foundry**
    web workbench (specimen tray, cutting-mat stage with pivot crosshair and
    2×2 seamless tile wrap checker, live inspector, and 1×/2×/4× PNG, JSON spec,
    category sprite sheet, and contact sheet downloads).
  - `tools/export-assets.mjs` + `tools/asset-studio/export.html`: automated
    headless Chrome/Edge pipeline exporting 65 starter PNGs into `assets/png/`,
    4 packed sprite sheets + `contact_sheet.png` in `assets/sheets/`, and
    `assets/manifest.json`.
  - `mock/index.html` now bakes and renders these procedural textures, sprites,
    portraits, graded fish crates, fishing view fish/angler sprites, and animated
    sea caustics directly in the playable mock.

## Sources

- Reviews: [Finger Guns](https://fingerguns.net/reviews/2025/02/16/the-executive-movie-industry-tycoon-review-pc-blah-blah-land/),
  [Bonus Action](https://bonus-action.com/review/the-executive-review-a-promising-sim-with-plot-holes/),
  [KeenGamer](https://www.keengamer.com/articles/reviews/pc-reviews/the-executive-movie-industry-tycoon-review-movie-moguls-making-moolah-pc/),
  [Steam page](https://store.steampowered.com/app/2315430),
  [Vaporlens review summary](https://vaporlens.app/app/2315430/the_executive_movie_industry_tycoon),
  [Metacritic](https://www.metacritic.com/game/the-executive-a-movie-industry-tycoon/),
  [Gamer Social Club](https://gamersocialclub.ca/2025/02/08/the-executive-movie-industry-tycoon-review)
- Competitors: [Fishing Company Tycoon coverage](https://www.playnews.gg/en/news/fishing-company-tycoon-shows-its-fishing-to-market-gameplay),
  [Steam app 5452400](https://store.steampowered.com/app/5452400),
  [Fishing Tycoon Simulator](https://store.steampowered.com/app/3570170)
- Design clarity: [Clarity in Game Dev Tycoon](https://dshen6.github.io/posts/clarity-in-game-dev-tycoon)
- Tech: [Kenney: isometric sprites in Godot](https://www.kenney.nl/knowledge-base/learning/rendering-isometric-sprites-using-godot)
