---
name: harbor-hook-hud
description: The Harbor Hook UI/HUD design standard - layout zones, harbor-object management panels, color and type tokens, 9-slice textures, HudIcons, panels, cards, modals, toasts, fishing gauges, motion, copy and accessibility rules, plus a review checklist. Use whenever you add or change any Godot UI in this repo (harbor HUD, management panels, modals, toasts, fishing HUD, main menu, settings, world labels or icons).
---

# Harbor Hook HUD standard

**Every management panel looks like a real harbor object**, built from the
shared harbor kit (reference mockups: `docs/mockups/ui-redesign/`):

| Panel | Harbor object | Surface |
| --- | --- | --- |
| **Market** | Chalkboard at the fish stall | `chalk + crates` |
| **Crew** | ID cards on the office wall | `painted boards + paper` |
| **Boat Shed** | Blueprint on the workbench | `blueprint` |
| **Town** | Noticeboard on the square | `cork + paper` |
| **Plan Trip** | Sea chart and a trip ticket | `chart + ticket` |
| **Harbor Board** | Builder's sign with a site plan | `painted boards + paper` |
| **Net Loft** (Gear) | Pegboard with paper tags; a red tackle box for the lures | `pegboard + tackle box` |
| **Logbook** | Open leather book over the harbor, no panel around it; index tabs, ribbon, folded corners | drawn in code, `LogbookArt` |
| **Quest Journal** | Spiral-bound notebook with a red cloth cover, lined paper and four index tabs on the right edge | drawn in code, `PaperKit` |
| **Credits** | Noticeboard with a pinned note per maker, 1168x640, over the main menu or the ending | `wood_frame` + `cork` + `paper`, `CreditsPage` |
| **Sea Chart** | Folded paper chart, a paper slip and a boat tray on a wooden table | `chart_table` + `sea_chart.png`, `SeaChartArt` |

The **top bar, dock, camera pill, and fishing screen stay as they are** (approved
exception: a locked dock button on the first day, see §4). Keep
**one panel in the left drawer** at a time with the harbor diorama in view. All
harbor-object panels share one title, tab strip, and close button, built from
shared 2× 9-slice textures (`game/assets/textures/ui/`) and the tokens and
components below.

Reference code (read before you change UI):

- `game/ui/harbor_theme.tres`: global theme (panels, buttons, inputs, tooltip, scrollbars)
- `game/scripts/harbor_hud.gd`: slim idle HUD, stat pills, contextual cards, 7-button dock, camera pill, drawer & Sea Chart scrim
- `game/ui/panels/hud_panel.gd` + `*_panel.gd`: management panels (`548 px` in the left drawer, `sea_chart_panel.gd` full-width overlay)
- `game/ui/hud_modal.gd`: every popup (events, festival, trip report, crew perk, tier reveal, endings), built from a hero picture, tiles, lines and cards
- `game/ui/panels/fish_journal_panel.gd`: collection log with card grids and a species page
- `game/ui/hud_icons.gd`: procedural icons
- `game/scripts/fishing/fishing_hud.gd`: fishing HUD and drawn gauges
- `game/scripts/harbor_art.gd`: `world_label()` and `popup()` for in-world UI

Code recipes are in `references/recipes.md` in this skill folder.

## 1. The core idea

1. **The 3D diorama is the hero.** The HUD sits on the screen edges and leaves the
   center open. Cards collapse. Containers that only lay things out use
   `mouse_filter = MOUSE_FILTER_IGNORE` so clicks reach the world.
2. **Cozy and tactile.** Warm parchment chrome on the idle HUD and popups, and
   textured 2× 9-slice harbor-object surfaces in management panels (wood frame,
   chalkboard, paper, cork, painted boards, blueprint — corners stay fixed,
   middle repeats and never stretches). Chunky buttons with a thicker bottom
   border so they look pressable. **Orange (`#C24412`) is for one main action
   per screen, or none when all choices are equal** (e.g., Crew Hiring). Deep
   teal-ink text on light surfaces; crisp paper/chalk light text on dark
   chalkboard and blueprint surfaces.
3. **Put status into the world when you can.** Use a floating `+$120` popup or a
   hover label (`HarborArt.popup`, `HarborArt.world_label`, `Label3D` signs) before
   adding another HUD widget.
4. **Three surfaces, one family.**
   - *Idle harbor chrome & popups*: light parchment `PanelContainer`s from
     `harbor_theme.tres` (top bar, dock, camera pill, contextual cards, modals).
     Top bar, dock, and camera pill stay as they are.
   - *Harbor-object management panels*: textured 2× 9-slice panels
     (`game/assets/textures/ui/`), including dark chalkboard (Market) and dark
     blueprint (Boat Shed), sharing one title, tab strip, and close button.
   - *Fishing skin* (action over water): stays as it is — dark translucent ink
     panels (`INK`) with paper-colored text and outlined labels, so they read
     against moving water. The day's summary still uses the parchment
     theme; a landed fish shows its paper tag (`CatchTag`).
5. **Compare first.** Prices, effects, and risks of all choices show without a
   click; selecting an item only changes the detail area.
6. **Never show the requirements for the best ending.** Players discover it.

## 2. Layout zones (harbor HUD)

Root: full-rect `MarginContainer` with margins **12 left/right, 10 top/bottom**,
then a `VBoxContainer` with separation **8**. Lay out with containers, never
absolute positions, so nothing overlaps at any size. Keep the idle HUD compact
and unobstructed so the 3D harbor, boats and lighthouse stay the hero.

| Zone | Content | Notes |
| --- | --- | --- |
| Top-left pill (`TopLeftStats`) | Stat pills only (cash, reputation, know-how, angler level) — no static brand label in-game | Slim chrome: 15 px icon + 13 px heading value, separation 12 |
| Top-right pill (`TopRightTimeBar`) | Short date (`Y1 Spring D1`), clock icon + time, `VSeparator`, Pause toggle, cycling speed button (`1×`/`2×`/`3×`), `+1d`, `VSeparator`, Save icon, icon-only Night/Day toggle, harbor menu (`Esc`) | Height 26 px, tooltips carry every shortcut |
| Left column (`LeftCol`, min width 180) | One focused quest: title, objective, progress, a jump button and `Journal` | Open by default while a story quest runs. Never list every quest here |
| Center | Empty, showing the diorama | Never put permanent widgets here |
| Right column (`RightCol`, min width 186) | **Contextual-only** live cards: `Fleet` (only when a boat is at sea or owner sea day is ready), `Harbor` (only while constructing or upgrade-ready), `Spoil Alert` (only when any crate has `≤ 1d` left) | Justify-between headers (title left, summary + chevron right). Keep hidden backing nodes only for legacy tests |
| Bottom center (`BottomDock`) | One compact dock: **7 one-word buttons** (`Fleet`, `Fish`, `Market`, `Crew`, `Gear`, `Harbor`, `Book`), height 32 px, hotkeys in tooltips only | Exactly one primary (orange) button: `Fish`. `Market` unifies `Market` & `Cold Store` tabs |
| Bottom right (`ViewsCard`) | Single translucent icon-only camera pill (3 view bookmarks + `VSeparator` + rotate L/R + zoom +/-) | 0.72 alpha idle, 1.0 on hover; 26×28 buttons |
| Left column (`LeftCol`) | `QuestTracker` (272 px paper cards: the quest, then today and the season goal) on top, `MiniMap` at the bottom, both hidden while a drawer is open | A shortcut for a panel goes through `hud.use_shortcut(id)`, a link through `hud.visit_panel(id)`: both respect places the player has not visited (`SimPlaces`) |
| Left drawer (`DrawerLayer`) | `DRAWER_WIDTH := 568`, `DRAWER_TOP := 72`, `DRAWER_BOTTOM := 84`, subtle click-to-close backdrop | Holds one `548 px` management panel at a time (keeps top bar, dock and right column clear) |
| Full-width overlay (`SeaChartLayer`) | `SeaChartPanel` over a dimmed navy click-to-close scrim (`SeaChartBackdrop`, alpha `0.62`) | Opened with `M` or `Chart` inside `Plan Trip` |
| Center overlay (`CenterOverlays`) | `HudModal` (`EventModal`, 580 wide) over a full-screen `ModalBackdrop`, and the toast: a paper slip in the middle, at a fifth of the height, above every other layer. Clicks go through it | Centered headers + symmetric stat tiles. The backdrop blocks clicks, camera and hotkeys |

Fishing HUD zones: title, clock and catch at top-left; Auto-fish / End day
buttons at top-right; lure panel at bottom-left; hint line at bottom center (16 px,
paper, 6 px outline); event banner at top center (22 px heading, 8 px outline,
fades after 2.6 s); Logbook clue panel under the top-left card and as wide (picture, name, verdict pill,
one tile per wish); recall button (`R` or right click) at the bottom; depth bar on the
right edge while retrieving; sonar at bottom-left; cast power at center-bottom.
**A fight has one cluster, bottom center** (`_draw_fight`): the gauge arc with its
green and red zones, one status line, the clean streak, then Fish HP, the reel button
and Distance. Only the warning pill (`_draw_callout`) sits by the fish: what it is
doing, the answer, and a time bar.
A landed fish hangs large over the water with a paper tag on a string (`CatchTag`): name,
rarity, size, grade stamp and worth on the tag, no card behind the fish. Only a first
catch or a record gets the brass banner and the light rays. The summary is centered.

## 3. Tokens

Use these existing constants. Don't type new color literals for UI that already
has a token.

### Colors: harbor skin (theme + `HarborHUD` + harbor-object panels)

| Token | Value | Use |
| --- | --- | --- |
| Panel bg (parchment chrome) | `Color(0.988, 0.969, 0.925, 0.96)` | Idle HUD `PanelContainer`s and modals (from the theme) |
| Panel border (parchment) | `Color(0.80, 0.70, 0.55)`: 1 px sides, **3 px bottom** | Paper-card edge |
| Panel shadow | `Color(0.04, 0.10, 0.14, 0.22)`, size 10, offset (0, 4) | |
| 9-slice panel textures | `game/assets/textures/ui/` (drawn at 2× for 1440p) | Wood frame, chalkboard, paper, cork, painted boards, blueprint, red roof, wood crate, pegboard, tackle box, focus ring. Corners stay fixed; the middle repeats and never stretches |
| Button bg / hover | `Color(0.965, 0.925, 0.845)` / `Color(1, 0.975, 0.92)` with a clear hover state | Quiet paper buttons; hover must look visually distinct from selected |
| Main action button orange | `#C24412` (`Color(0.761, 0.267, 0.071)`) with white text and icon | **One main action per screen, or none when all choices are equal** (e.g., Crew Hiring) |
| Ink text (light surfaces) | `Color(0.11, 0.17, 0.19)` (`#1C2B30`) | Default label and button text on paper, painted boards, cork, chart |
| Chalk / blueprint text (dark surfaces) | `Color(0.99, 0.96, 0.90)` | Primary text on chalkboard and blueprint surfaces |
| `HarborHUD.INK_MUTED` | `Color(0.337, 0.408, 0.424)` | Secondary text, done goals, hints on light surfaces |
| `HarborHUD.ACCENT_ORANGE` | The same `#C24412` | Card titles, small headings, chevrons and the toggle that is on. Titles of panels and popups are ink, not orange |
| `HarborHUD.ACCENT_ORANGE_HOVER` | `Color(0.643, 0.212, 0.047)` | Main button while pressed, short warnings |
| `HarborHUD.GOOD_GREEN` | `Color(0.184, 0.561, 0.384)` | Positive values, success |
| Selected state | Yellow frame `#F0C44C` (`Color(0.941, 0.769, 0.298)`), dark edge `#1C2B30` (`Color(0.110, 0.169, 0.188)`), and a circular tick badge | Selected item/card/crate. Hover must look clearly different from selected (never identical) |
| Focus ring | Dark-light-dark triple-layer focus ring (shared texture/style) | Keyboard focus across every surface (paper, chalkboard, painted boards, cork, blueprint), contrast ≥ 3:1 |
| Tooltip / toast bg | `Color(0.12, 0.17, 0.2, 0.95)` / `Color(0.11, 0.17, 0.20, 0.92)` | Text `Color(0.99, 0.96, 0.90)` |
| Icon palette | `HudIcons.INK, ORANGE, GOLD, TEAL, GREEN, CREAM, RED` | Inside icons |

Color & contrast rules:
- **Orange restraint**: `#C24412` is for **one main action per screen, or none** when all choices are equal. Avoid cards inside cards, pills everywhere, and orange on titles, tags, prices, and buttons at once.
- **Contrast minimums**: normal text ≥ 4.5:1, large text ≥ 3:1, selection frames and focus rings ≥ 3:1 on every surface (light and dark).

### Colors: fishing skin (`FishingHUD`)

| Token | Value | Use |
| --- | --- | --- |
| `INK` | `Color(0.07, 0.13, 0.17, 0.86)` | Gauge backing, radius 8, grown 6 px around the gauge |
| `PAPER` | `Color(0.99, 0.96, 0.9)` | Text and markers on ink |
| Track | `Color(0.15, 0.22, 0.26)` | Empty bar |
| Outline | `Color(0.05, 0.09, 0.12)` | Label outline over water |
| Accent fill | `Color(0.98, 0.55, 0.2)` power, `Color(1.0, 0.8, 0.3)` lure and highlights, `Color(0.95, 0.75, 0.25)` stamina | |
| Good / bad | `_good_color()` / `_bad_color()` | **Always use these.** They switch to blue/orange when colorblind mode is on |
| Banner kinds | good `(0.55, 0.95, 0.7)`, warn `(1.0, 0.82, 0.35)`, bad `(1.0, 0.5, 0.42)` | Through `show_message(text, kind)` |

### Typography

**Three OFL fonts, three jobs** (all in `game/ui/fonts/`):

- **Alfa Slab One** (`AlfaSlabOne-Regular.ttf`): titles of panels, popups, menus and notes, prices, and the main action button. `HarborKit.title_font(px)` picks it from 20 px up.
- **Patrick Hand** (`PatrickHand-Regular.ttf`): short lines a person wrote (handwritten prompts, chalkboard lines, buyer names/notes, pinned notes).
- **Nunito** (`Nunito-600.ttf` body default **16 px**, `Nunito-800.ttf` `HEADING_FONT`): tabs, facts, small buttons, long text, idle cards and fishing gauges. The game's name on the title screen is its logo and stays Nunito.

**Six sizes** (#310): 12, 14, 16, 20, 24 and 28, plus 56 for the game's name.
Nothing is smaller than 12. `tools/check-ui-scale.mjs` checks them too, also in
`draw_string` and in the label helpers.

| Size | Use | Font |
| --- | --- | --- |
| 28 | Panel title, Logbook page title | Alfa Slab One |
| 24 | Popup, menu and result card title, fishing banner, long handwriting | Alfa Slab One / Nunito 800 (banner) / Patrick Hand |
| 20 | Price, page title inside a menu, handwritten line | Alfa Slab One / Patrick Hand |
| 16 | Main button, section title, note title, default text | Alfa Slab One / Nunito |
| 14 | Tabs, small buttons, names and values in a card, popup text | Nunito 600 / 800 |
| 12 | Captions, facts, tags, dock, top bar, map labels | Nunito 600 / 800 |

When text does not fit, use `HarborKit.make_fitted_label` (it steps down this
scale), a shorter word, or more room. Never a size of its own.

### Shape and spacing

One scale (#310). `node tools/check-ui-scale.mjs` fails on any other number and
CI runs it; `--fix` moves a number to the nearest step.

| What | Steps | Use |
| --- | --- | --- |
| Space (gaps, padding, margins) | 0, 2, 4, 6, 8, 12, 16, 24 | 4 between an icon and its word, 8 between things in a card, 12 padding of a card and between cards, 16 panel edge, 24 page edge |
| Border | 0, 1, 2, 3 | 1 a line, 2 a strong line, 3 the lower edge of a button or panel |
| Corner | 0, 2, 4, 6, 8, 12, 99 | 4 paper and tags, 6 buttons on a harbor object, 8 buttons and tiles, 12 panels and popups, 99 pills and circles |

- A negative gap (to -8) may overlap on purpose. A number that follows a picture
  carries `# off-scale: <reason>` on its line, such as the red margin line of the
  Quest Journal.
- A button's words sit 2 px above the middle, on the face over the thick lower
  edge (6 on top, 8 below), and swap when pressed so they sink with it. Small
  buttons use `HarborKit.compact_button(btn, x, top, bottom)`.
- Hit targets: dock buttons are 32 px tall, top-right controls 26 px, camera
  pill buttons 26×28.
- Icons: 15 px in top-left stat pills, 14 px clock and dock buttons, 12–13 px
  camera pill and card chevrons.

## 4. Components (reuse, don't re-create)

| Need | Use | Where |
| --- | --- | --- |
| Management screen (list, actions) | Subclass `HudPanel`: set `panel_id` in `_init`, override `get_title()` and `_build()`, use `add_section/add_label/add_row/add_button` | `ui/panels/`, register in `HarborHUD._build_layout()` panel list and the dock |
| Live info on the harbor screen | `_add_titled_card(right_col, "XCard", "Title")` and fill its label in `refresh()` | `harbor_hud.gd` |
| A number in the top bar | `_make_stat_pill(stats_hbox, initial, icon, tooltip)` | `harbor_hud.gd` |
| A decision that pauses the game | `HudModal`: `_begin(title, body, tag)`, then `_hero_icon`, `_add_tiles`, `_add_line`, `_add_card`, `_add_button`, `_add_quiet`; opening it pauses the clock. Show it through `hud.queue_modal()` so it waits for an open modal or cutscene | `ui/hud_modal.gd` |
| Two choices side by side | `ChoiceCard` through `HudModal._add_card`: picture or icon, name, short rows | `ui/choice_card.gd` |
| Choosing a save slot | `SaveSlotPicker` (`CHOOSE`, `LOAD` or `MANAGE` mode; asks before overwriting) | `ui/save_slot_picker.gd` |
| A finished quest | `QuestCompleteCard` (story and accepted side quests; milestones use the banner) | `ui/quest_complete_card.gd` |
| "Take me there" button | `QuestJump` | `ui/quest_jump.gd` |
| Anything with levels to buy | Every level as a picture with a tag (name, main stat, price or state); the chosen one goes to one strip with stats before and after, the money left and the only main button | `NetLoftPanel._gear_strip()`, `ui/panels/net_loft_panel.gd` |
| Paper things in a book: taped photo or note, check box, crossed-out line, index tab, ink progress bar | `PaperKit.photo()`, `note()`, `check()`, `struck()`, `IndexTab`, `progress()`; handwriting is `PaperKit.hand()`, facts and numbers stay in Nunito | `ui/paper_kit.gd` |
| Chosen card or tag | `HarborKit.add_selection_frame(container)` over it and `HarborKit.make_hit_button()` for mouse and keyboard; neither changes its size | `ui/harbor_kit.gd` |
| Text that must stay on one line | `HarborKit.make_fitted_label()`: a smaller size when the translation is longer | `ui/harbor_kit.gd` |
| Picture of something locked | `HarborKit.picture(path, true)`: grey tones, always with a lock icon and its task next to it | `ui/harbor_kit.gd` |
| Hover text or a nameplate in the world | Register it with `WorldLabels`, which spaces labels and hides the less important one | `scripts/world_labels.gd` |
| Short feedback | `hud.show_toast("Sold 3x Cod for $42.00", "coin")`: short text, the `HudIcons` name that fits, 3.2 s. `TOAST_GOOD` and `TOAST_BAD` list the icons with a green or red badge | |
| The one main action on a bar | `_style_primary_button(btn)` with a white-tinted icon | Only one per bar |
| Feedback at a place in the world | `HarborArt.popup(parent, pos, "+$120", color)` or `world_label()` | |
| New HUD layer or floating label | Photo mode must hide it: add the layer to the list in `harbor_spike.gd` `open_photo_mode()`, and make labels with `world_label()` (they join its group) | `scripts/photo_mode.gd` |
| Harbor switch, manager rules, freight, reports | `BranchPanel` (id `branch`, key `B`); emit `hud.sail_requested(id)` to sail | `ui/panels/branch_panel.gd` |
| A check row | `CheckBox` with soft styles (see `BranchPanel._soft_check`); the theme's default turns orange when checked and competes with the primary button | |
| Fishing readout | Draw it in `FishingHUD._draw()` with `_draw_panel(rect)` + `PAPER` text, or add a label through `_label()` | |
| A key or mouse button in a sentence | `KeyHint` (pressed state included); never spell out "click LMB" | `ui/key_hint.gd` |
| Money in a text | `Money.text()` (`$1,400`), `Money.short()` (`$1.25M`) where room is short; `Loc.f` groups `$%d` by itself | `scripts/money.gd` |
| A line that nobody says aloud | `kind` on a dialogue line: `thought`, `memory`, `letter`, `logbook`; plain speech has none | `ui/dialogue_box.gd` |
| A curved gauge | `GaugeArc` (the fight and Pella's stove share it): segments, ticks and the colorblind-aware good and bad colors | `ui/gauge_arc.gd` |
| Pointing at a button (tutorial, tips) | `HarborGuide`: a yellow ring and a paper tag with "Click here" and the key. Never draw a mouse arrow, it looks like a second cursor | `ui/harbor_guide.gd` |
| A dock button that is locked for now | `hud.lock_dock_button(btn, true)`: flat, name kept, a small lock in place of the icon, tooltip says why. Nothing is laid over the button | `harbor_hud.gd` |
| Icon | `HudIcons.get_icon(name, tint)` | Add new shapes to `_shade()` |

Panel behavior: open fades from alpha 0 and scale 0.97 to full in 0.16 s
(cubic ease-out), close fades in 0.12 s, and the content rebuilds on `refresh()`.
Standard management panels are `HudPanel.WIDTH` (`548 px`) wide inside the
`568 px` left drawer (exception: the Logbook book, `1252 px`). Every
harbor-object management panel shares one title, tab strip, and close (`close`
icon) button, uses 2× 9-slice textures (`game/assets/textures/ui/`) with fixed
corners and repeating middles, and scrolls vertically only. Use **centered**,
**evenly expanded**, or **justify-between** layouts — avoid left-clumped grids
that leave empty space on the right.

Panel content (PLAN §0e & harbor-object standard):
- **Compare first**: prices, effects, and risks of all choices show without a
  click; selecting an item only changes the detail area.
- **No cards inside cards, no pills everywhere**: put rows directly on the
  harbor-object surface (e.g., dot-leader buyer rows on the chalkboard) and keep
  orange (`#C24412`) for at most one main action per screen, or none when all
  choices are equal.
- **Selected vs. hover**: selected items show the yellow frame (`#F0C44C`), dark
  edge (`#1C2B30`), and circular tick badge; hover must look clearly different
  from selected.
- **Never show the requirements for the best ending.** Players discover it.
- Text is 12 px or larger, cards have 12 px of
  padding and sit 8-12 px apart. Say each fact once: a blocker that stops every
  trip belongs to the Crew step, and a ground card adds only its own reason.
  Descriptions go in tooltips; cards show icons, numbers and bars.
  A stat the next level leaves alone shows once, without an arrow. Look at every panel with `game/tools/capture_panels.gd` (run it hidden).

Crew portraits & fish sprites: display real 3D bust renders from `game/assets/crew/`
via `SimCrew.portrait_texture(member)` (roster 68 px, hiring 58 px, training 36–38 px,
chips 20 px) and fish card sprites from `game/assets/fish/<id>.png` in crates,
Market, Cold Store and Journal.

The Cold Store (`ColdStorePages`, drawn by `MarketPanel`) has one tab per job: Fresh fish,
Smokehouse, Bait, and Tins once the Cannery stands. Every page opens with a cream box that
says what the job is for and has one orange button. Crates show what they turn into and
when. "How it works" opens the lesson.

Idle live card behavior (`RightCol`): the title row uses a justify-between
layout (orange title left, compact live summary + chevron icon right). Clicking
it collapses the card body.

## 5. Icons

- All icons come from `HudIcons`: 64 px SDF shapes rasterized at runtime and
  cached. Existing names: `coin star book check ring boat fish market staff build
  pause play sun moon menu save load rot_left rot_right zoom_in zoom_out close
  chevron_down chevron_up crate clock chart compass wrench galley heart bolt
  repeat alert arrow_right train lock perk rod winch net bait harbor wave town lighthouse`.
- **Never use emoji, Unicode symbols (★ ✓ ⚓ ○ ▶), or text-separator slop (`|`, `•`, `—`, `·`) in UI text.**
  Symbols show up as blank boxes on web, and glued separators clutter cards. Use
  real structure instead: `VSeparator`, pill badges, rounded stat tiles, or
  separate horizontal labels.
- New icon: add a `match` branch in `HudIcons._shade()` built from `_circle`,
  `_box`, `_seg`, `_poly` and `_over`. Make it a chunky silhouette (strokes about
  0.06–0.14 of the half-size), single color `ink` unless it is a "material" icon
  (coin, star, crate, check), with a darker copy offset down for depth.
- Tint: pass `Color.WHITE` for icons on orange or pressed buttons, light paper/chalk ink on dark chalkboard/blueprint surfaces, `ACCENT_ORANGE` for idle-card chevrons, otherwise leave the default ink.

## 6. Motion

Keep motion short and springy. Nothing loops in the HUD except live gauges.

- Panel open 0.16 s cubic out, close 0.13 s cubic in.
- Card or result pop: scale 0.85 → 1 in 0.25 s with `TRANS_BACK` / `EASE_OUT`.
- Toast 3.2 s. Fishing banner 2.6 s with a 0.4 s fade.
- Bite flash: gold screen-edge border and a big "!" that decays about 0.4 s.
- World: `HarborArt.pop_in`, `bounce`, `popup` (rise 1.6 m and fade).
- Planned (PLAN §13.3): coin fly-to-counter, crate grade flip, quest banner,
  level-up burst. Build these with the same timings.

## 7. Words on screen

- **Show it, don't explain it.** A number goes in a tile, a choice on a card, an effect
  in an icon row. A popup gets one short sentence at most, and never says a thing
  twice.
- **Compare first.** Show prices, effects, and risks of all choices upfront without
  a click; selecting an item only changes the detail area.
- **Never show the requirements for the best ending.** Players discover it — do not
  list best-ending thresholds, hidden criteria, or ending checklists anywhere in the UI.
- Plain, friendly, short. Sentence case for messages ("Landed 3 crate(s) in Cold
  Store!"). Title Case for card, panel and button names ("Plan Trip", "Market &
  Sell").
- Show shortcuts in tooltips on dock and icon-only buttons ("Fleet & Trips (M for Sea Chart)", "Rotate left (Q)"), and in key modal/panel labels where helpful. Keep dock buttons to crisp single words (`Fleet`, `Fish`, `Market`, `Crew`, `Gear`, `Harbor`, `Book`).
- Never pack stats or tags into `|`, `•`, `—`, or `·` delimited strings. Use real UI structure instead: expanded centered stat tiles, `VSeparator` dividers, compact pill badges, or justify-between label/value pairs. Money goes through `Money`. Weight is `"%.2f kg"`.
- Empty states say what to do: "Empty. Land a catch to fill it." Disabled buttons
  get a tooltip that says why.
- Failure messages come from the sim's `reason` string and show as a toast.
- Other languages are up to 40% longer. Let labels wrap or grow, and write sentences
  with values through `Loc.f()` (dev skill §4.10).

## 8. Input and accessibility

- Every action works with **mouse and keyboard**. Menus take arrows +
  `Enter`/`Space`.
- **Keyboard focus & contrast**: use the dark-light-dark triple-layer focus ring
  so focus stays clearly visible on paper, chalkboard, painted boards, cork, and
  blueprint (contrast ≥ 3:1). Selected items use the yellow frame (`#F0C44C`),
  dark edge (`#1C2B30`), and circular tick badge (contrast ≥ 3:1), and hover
  must look visually distinct from selected. Normal text keeps ≥ 4.5:1 contrast;
  large text keeps ≥ 3:1.
- In the fishing HUD, buttons use `focus_mode = FOCUS_NONE` so `Space` stays a
  game key. The summary ignores keys for 600 ms after it opens so the same press
  can't skip it.
- Never show meaning by red/green alone. Use `_good_color()`/`_bad_color()`
  (colorblind-aware), and add a shape or label too.
- Assists (Settings → Fishing assists) apply live. Read them from `Settings`; don't
  copy them.
- Opening a modal pauses the sim clock.
- Hour and date are one clock (`TimeOfDay`, `HarborHUD.DAY_SECONDS`). Never advance
  the date on a timer of its own.
- **Pause stops the whole world.** Clock, daylight, people, boats, sea, flags,
  birds, smoke and weather all hold still; the camera, the HUD and pop-ups keep
  real time. World scripts take their time from `WorldTime.scaled(delta)`, shaders
  read the global uniform `world_time` (never `TIME`), and particle clouds are
  frozen by `WorldTime.freeze_particles()`. Anyone who walks or works also gets a
  `set_paused()` called from `harbor_spike.gd` `_sync_world_pause()`. `+1d` lets
  the world run for 2 s.
- **Never name an ending** ("Ending A", "best ending") or say what leads to one,
  before or after it. A choice that cannot be undone says so, without saying where
  it leads.
- `Esc` backs out one layer at a time (sea chart, panel), then opens the harbor
  menu. `Space` toggles pause unless a button shows its focus ring.
- A list that can outgrow 720 px goes in a `ScrollContainer` with
  `follow_focus = true` and a height capped to the viewport (see the Settings
  page in `ui/settings_page.gd`, shared by the main menu and the harbor menu).
- A thing locked behind a task (`data/unlocks.json`) shows its tasks on its own
  card with `HudPanel.add_task_rows(parent, sim, key)`; its button is disabled and
  the tooltip repeats `sim.unlocks.reason(key)`.
- The Logbook (`fish_journal_panel.gd`) is the one wide panel: a book of a fixed
  size (`LogbookArt.SIZE`) with a left and a right page and nothing around it. Cover, pages, watercolor
  plate, pen circles, stamps and page corners are in `ui/logbook_art.gd`; the two textures come from
  `tools/build_logbook_textures.gd`. It never scrolls: a longer list gets more pages. Everything must
  fit both pages at 1280x720 (`verify_ui_logbook` checks every fish). The 3D fish rests side-on, turns
  only while dragged and is drawn again only while it moves.
- The Sea Chart (`sea_chart_panel.gd`) is a table of a fixed size (`SeaChartArt.TABLE`), centered over the
  scrim. The coasts are baked into `sea_chart.png`, so moving a harbor or a ground means changing
  `tools/build_ui_kit_textures.gd` (run it with `-- chart_table sea_chart`) and `SeaChartArt` together. Every
  ground shows its days, cost and storm risk without a click; the slip has the rest and the one main
  button. All ground marks are drawn together, like with like (`GroundInk`), to save draw calls. Only
  things afloat move. `verify_ui_sea_chart` checks that no name, tag or boat covers another in both languages.
- Gunnar's guide (`ui/harbor_guide.gd`) has one card: bottom right above the camera
  pill, under the day buttons while fishing, in the top bar's gap over the Logbook
  and Sea Chart (a running tour only says it is on hold there: steps don't fit). Its texts and targets are in `data/tutorial.json`. A step says why in one
  line (110 characters at most) and lists actions in `do`: words, `keys` (drawn by `KeyHint`) and an
  `until` that ticks it off. Fishing moments have a moving `GuideDemo` instead of a paragraph. Targets are node
  names, so keep `Dock_*`, `Sell_*`, `Hire_*`, `SetSail_*` and `TalkBtn_*` stable. Its
  ring and arrow pulse on purpose (still with reduced motion); nothing else does.
  A new feature gets a tip there, which also puts it on the Help page.
- `Tab` with nothing focused starts at `HarborHUD.focus_first()`; `HudPanel.refresh()` keeps
  the keyboard's place. A panel sets `mouse_force_pass_scroll_events = false`, or the wheel
  zooms the harbor at the end of its list. Every dock button has a key.
- `HarborHUD._place_popups()` places the toast and the banner. Don't
  position them anywhere else.
- The player never sees how long a chapter is: no step counts or progress dots for the story.
- A hint belongs where it is needed: a quest's `card_tip` shows on the quest card, `SimGear.advice()` on the
  end-of-day card, `SimPots.status_line()` and unspent perk points under the quest card.
- Fishing is one button: hold and let go. Don't add lure rhythms, drag, rod leaning or
  timing taps back (`PLAN.md` §0e).

## 9. Don't

- Don't add unapproved fonts (use only the three OFL fonts: Alfa Slab One,
  Patrick Hand, and Nunito), gradients, neon, glassmorphism, or sharp unframed
  boxes.
- Don't put cards inside cards, scatter pills everywhere, or put orange on
  titles, tags, prices, and buttons at once (`#C24412` is for at most one main
  action per screen, or none when all choices are equal).
- Don't stretch the middle of a 9-slice panel texture — corners stay fixed and
  the middle repeats.
- Don't make hover look identical to the selected state (yellow `#F0C44C` frame,
  dark `#1C2B30` edge, circular tick badge).
- Don't hide prices, effects, or risks behind clicks (compare first), and
  **never show the requirements for the best ending**.
- Don't change the top bar, dock, camera pill, or fishing screen — those stay
  as they are.
- Don't place harbor HUD widgets by absolute position or fixed offsets. Use
  containers. (The fishing HUD's anchored overlays and `_draw()` gauges are the
  exception, and they scale from `size`.)
- Don't open two management panels at once, or block the diorama center with
  permanent UI.
- Don't make a new `StyleBoxFlat` look for something the theme or shared harbor
  kit already covers.
- Don't cache textures or styleboxes in a `static var` without a clear function
  that `App.clear_caches()` calls.

## 10. Review checklist (do this before you finish)

- [ ] Uses theme, shared harbor-object 9-slice textures (fixed corners, repeating middle), shared title/tab strip/close button, `HudIcons`, and existing components. Top bar, dock, camera pill, and fishing screen stay untouched.
- [ ] Uses only the three OFL fonts in their assigned jobs (Alfa Slab One, Patrick Hand, Nunito). Orange (`#C24412`) on at most one main action per screen, or none when choices are equal; no cards inside cards or pill clutter.
- [ ] Compare first: prices, effects, and risks of all choices show without a click; selecting an item only changes the detail area. Best-ending requirements are never shown.
- [ ] Selected state uses yellow frame (`#F0C44C`), dark edge (`#1C2B30`), and circular tick badge, and looks distinct from hover. Dark-light-dark triple-layer focus ring visible on every surface. Contrast ≥ 4.5:1 normal text, ≥ 3:1 large text / selection / focus.
- [ ] Screenshot taken (see the dev skill §5) and looked at. It matches the surrounding UI and `docs/mockups/ui-redesign/`.
- [ ] `node tools/check-ui-scale.mjs` passes.
- [ ] Checked at 1280×720 and 2560×1440: no overlap or clipping, and panels fit.
- [ ] Mouse and keyboard both work. Shortcut shown in labels and tooltips.
- [ ] Good/bad states readable with colorblind mode on.
- [ ] No emoji, Unicode symbols, or text-separator slop (`|`, `•`, `—`, `·`) in UI text.
- [ ] Balanced alignment: centered headers/chips, expanded metric tiles, justify-between key/value rows.
- [ ] Layout-only containers ignore the mouse, and the diorama center stays clickable.
- [ ] `tools/run_godot_tests.sh` passes. Tests open panels by id (`hud.open_panel("market")`) and find the modal by the node name `EventModal`, so keep panel ids and node names stable.
