---
name: harbor-hook-hud
description: The Harbor Hook UI/HUD design standard - layout zones, color and type tokens, the parchment theme, HudIcons, panels, cards, modals, toasts, fishing gauges, motion, copy and accessibility rules, plus a review checklist. Use whenever you add or change any Godot UI in this repo (harbor HUD, management panels, modals, toasts, fishing HUD, main menu, settings, world labels or icons).
---

# Harbor Hook HUD standard

The current HUD is the reference. New UI should look like it was there from the
start. Don't restyle, add a new visual language, or "modernize" anything. Reuse
what exists, and when you need something new, build it from the tokens and
components below.

Reference code (read before you change UI):

- `game/ui/harbor_theme.tres`: global theme (panels, buttons, inputs, tooltip, scrollbars)
- `game/scripts/harbor_hud.gd`: harbor HUD layout, stat pills, cards, toolbar, toast
- `game/ui/panels/hud_panel.gd` + `*_panel.gd`: management panels
- `game/ui/hud_modal.gd`: centered event, festival and review modal
- `game/ui/panels/fish_journal_panel.gd`: collection log with card grids and a species page
- `game/ui/hud_icons.gd`: procedural icons
- `game/scripts/fishing/fishing_hud.gd`: fishing HUD and drawn gauges
- `game/scripts/harbor_art.gd`: `world_label()` and `popup()` for in-world UI

Code recipes are in `references/recipes.md` in this skill folder.

## 1. The core idea

1. **The 3D diorama is the hero.** The HUD sits on the screen edges and leaves the
   center open. Cards collapse. Containers that only lay things out use
   `mouse_filter = MOUSE_FILTER_IGNORE` so clicks reach the world.
2. **Cozy and tactile.** Warm parchment panels, soft shadows, rounded corners, and
   chunky buttons with a thicker bottom border so they look pressable. One orange
   accent, deep teal-ink text.
3. **Put status into the world when you can.** Use a floating `+$120` popup or a
   hover label (`HarborArt.popup`, `HarborArt.world_label`, `Label3D` signs) before
   adding another HUD widget.
4. **Two skins, one family.**
   - *Harbor skin* (management): light parchment `PanelContainer`s from the theme.
   - *Fishing skin* (action over water): dark translucent ink panels (`INK`) with
     paper-colored text and outlined labels, so they read against moving water.
     Pop-up cards in fishing (result card, summary) still use the parchment theme.

## 2. Layout zones (harbor HUD)

Root: full-rect `MarginContainer` with margins **14 left/right, 12 top/bottom**,
then a `VBoxContainer` with separation **10**. Lay out with containers, never
absolute positions, so nothing overlaps at any size.

| Zone | Content | Notes |
| --- | --- | --- |
| Top-left panel | Brand "Harbor Hook" (orange, 19 px, Nunito 800) + stat pills (cash, reputation, know-how) | Pills: 20 px icon + 16 px heading-font value, separation 12 |
| Top-right panel | Date, clock icon + time, `VSeparator`, speed toggles (pause / 1× / 2× / 3×), +1d, `VSeparator`, save, day/night | Separation 6 |
| Left column (min width 236) | "Harbor Goals" card with check/ring icon rows | |
| Center | Empty, showing the diorama | Never put permanent widgets here |
| Right column (min width 264, separation 8) | Stacked collapsible live cards: Active Trip, Cold Store & Smoker, Market & Buyers | Add new live info as another card here |
| Bottom center | One dock: main actions (icon + label, height 42), `VSeparator`, camera icon buttons (42×42) | Exactly one primary (orange) button: Go Fishing |
| Center overlay | `CenterContainer` holding one management panel at a time, the modal, and a toast 72 px from the top | Opening a panel closes the previous one |

Fishing HUD zones: title, clock and catch at top-left; Auto-fish / End day
buttons at top-right; lure panel at bottom-left; hint line at bottom center (16 px,
paper, 6 px outline); event banner at top center (22 px heading, 8 px outline,
fades after 2.6 s); gauges on the right edge (depth, tension, stamina, drag) and
the sonar at bottom-left; cast power and the net/gaff meter at center-bottom.
Result card and summary are centered.

## 3. Tokens

Use these existing constants. Don't type new color literals for UI that already
has a token.

### Colors: harbor skin (theme + `HarborHUD`)

| Token | Value | Use |
| --- | --- | --- |
| Panel bg | `Color(0.988, 0.969, 0.925, 0.96)` | Every `PanelContainer` (from the theme) |
| Panel border | `Color(0.80, 0.70, 0.55)`: 1 px sides, **4 px bottom** | Paper-card edge |
| Panel shadow | `Color(0.04, 0.10, 0.14, 0.22)`, size 10, offset (0, 4) | |
| Button bg / hover | `Color(0.965, 0.925, 0.845)` / `Color(1, 0.975, 0.92)` with an orange bottom border on hover | From the theme |
| Pressed / toggled | `Color(0.93, 0.42, 0.18)` with white text and icon | From the theme |
| Ink text | `Color(0.11, 0.17, 0.19)` | Default label and button text |
| `HarborHUD.INK_MUTED` | `Color(0.337, 0.408, 0.424)` | Secondary text, done goals, hints in panels |
| `HarborHUD.ACCENT_ORANGE` | `Color(0.949, 0.400, 0.169)` | Brand, card titles, section headers, primary button |
| `HarborHUD.ACCENT_ORANGE_HOVER` | `Color(0.847, 0.322, 0.114)` | Primary button pressed |
| `HarborHUD.GOOD_GREEN` | `Color(0.184, 0.561, 0.384)` | Positive values, success |
| Focus ring | `Color(0.18, 0.5, 0.54, 0.6)`, 2 px | Keyboard focus (theme) |
| Tooltip / toast bg | `Color(0.12, 0.17, 0.2, 0.95)` / `Color(0.11, 0.17, 0.20, 0.92)` | Text `Color(0.99, 0.96, 0.90)` |
| Icon palette | `HudIcons.INK, ORANGE, GOLD, TEAL, GREEN, CREAM, RED` | Inside icons |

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

Nunito only. Body is `Nunito-600.ttf` (theme default, **15 px**). Headings and
numbers are `Nunito-800.ttf`, which is `HEADING_FONT` in each script.

| Role | Size | Font |
| --- | --- | --- |
| Modal title, fishing banner, summary title | 22 | 800 |
| Result card species name | 24 | 800 |
| Panel title | 20 | 800 |
| Brand | 19 | 800, orange |
| Stat value, fishing hint | 16 | 800 / 600 |
| Card title, default body | 15 | 800 / 600 |
| Card body, goal rows | 13 | 600 |
| Gauge labels | 13 (11 for sonar ticks) | 600 on ink |

### Shape and spacing

- Corner radius: panels 14, buttons 10, inputs 8, gauge backings 8, toast 20
  (pill), scrollbars 4.
- Panel content margin 14/10/14/12. Button content margin 12/7/12/8.
- Spacing: 4 inside a card, 6 in the top-right bar and button lists, 8 in the
  dock and panel content, 10 between HUD rows and in panel and modal layouts,
  12 for the stat row and the middle row.
- Hit targets: toolbar and camera buttons are at least 42 px tall.
- Icons: 20 px in pills and buttons (`icon_max_width` 20), 18 px clock, 16 px goal
  rows, 14 px card chevrons.

## 4. Components (reuse, don't re-create)

| Need | Use | Where |
| --- | --- | --- |
| Management screen (list, actions) | Subclass `HudPanel`: set `panel_id` in `_init`, override `get_title()` and `_build()`, use `add_section/add_label/add_row/add_button` | `ui/panels/`, register in `HarborHUD._build_layout()` panel list and the dock |
| Live info on the harbor screen | `_add_titled_card(right_col, "XCard", "Title")` and fill its label in `refresh()` | `harbor_hud.gd` |
| A number in the top bar | `_make_stat_pill(stats_hbox, initial, icon, tooltip)` | `harbor_hud.gd` |
| A decision that pauses the game | `HudModal` (`_begin(title, body)` + `_add_button`); opening it pauses the clock | `ui/hud_modal.gd` |
| Short feedback | `hud.show_toast("Sold 3x Cod for $42.00")`, one line, 3.2 s | |
| The one main action on a bar | `_style_primary_button(btn)` with a white-tinted icon | Only one per bar |
| Feedback at a place in the world | `HarborArt.popup(parent, pos, "+$120", color)` or `world_label()` | |
| Fishing readout | Draw it in `FishingHUD._draw()` with `_draw_panel(rect)` + `PAPER` text, or add a label through `_label()` | |
| Icon | `HudIcons.get_icon(name, tint)` | Add new shapes to `_shade()` |

Panel behavior: open fades from alpha 0 and scale 0.97 to full in 0.16 s
(cubic ease-out), close fades in 0.13 s, and the content rebuilds on `refresh()`.
Panels have a close (✕ icon) button and a minimum size of 500×420; content scrolls
vertically only.

Card behavior: the title is a flat orange button with a chevron icon on the
right. Clicking it collapses the card body.

## 5. Icons

- All icons come from `HudIcons`: 64 px SDF shapes rasterized at runtime and
  cached. Existing names: `coin star book check ring boat fish market staff build
  pause play sun moon save load rot_left rot_right zoom_in zoom_out close
  chevron_down chevron_up crate clock`.
- **Never use emoji or Unicode symbols (★ ✓ ⚓ ○ ▶) in UI text.** They show up as
  blank boxes in the web build. Add an icon instead. Plain typography that
  Nunito has (`·`, `—`, `•`, `×`) is fine.
- New icon: add a `match` branch in `HudIcons._shade()` built from `_circle`,
  `_box`, `_seg`, `_poly` and `_over`. Make it a chunky silhouette (strokes about
  0.06–0.14 of the half-size), single color `ink` unless it is a "material" icon
  (coin, star, crate, check), with a darker copy offset down for depth.
- Tint: pass `Color.WHITE` for icons on orange or pressed buttons, `ACCENT_ORANGE`
  for chevrons, otherwise leave the default ink.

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

- Plain, friendly, short. Sentence case for messages ("Landed 3 crate(s) in Cold
  Store!"). Title Case for card, panel and button names ("Plan Trip", "Market &
  Sell").
- Show the shortcut in the button: "Go Fishing (F)", "End day (Esc)",
  "Auto-fish the rest (Q)". Every icon-only button needs a `tooltip_text` that
  includes its key: "Rotate left (Q)".
- Never pack stats or tags into `{word} · {word} · {word}` middle-dot strings. Use real UI structure instead: stat columns with `VSeparator` dividers, compact pill badges, keycap chips, or stacked label/value pairs. Money is `"$%.0f"` in the HUD and `"$%.2f"` in sale details. Weight is `"%.2f kg"`.
- Empty states say what to do: "Empty. Land a catch to fill it." Disabled buttons
  get a tooltip that says why.
- Failure messages come from the sim's `reason` string and show as a toast.

## 8. Input and accessibility

- Every action works with **mouse and keyboard**. Menus take arrows +
  `Enter`/`Space`.
- In the fishing HUD, buttons use `focus_mode = FOCUS_NONE` so `Space` stays a
  game key. The summary ignores keys for 600 ms after it opens so the same press
  can't skip it.
- Never show meaning by red/green alone. Use `_good_color()`/`_bad_color()`
  (colorblind-aware), and add a shape or label too.
- Assists (Settings → Fishing assists) apply live. Read them from `Settings`; don't
  copy them.
- Opening a modal pauses the sim clock.

## 9. Don't

- Don't add a new font, a second accent color, gradients, neon or glassmorphism,
  sharp corners, or a dark harbor-skin panel.
- Don't place harbor HUD widgets by absolute position or fixed offsets. Use
  containers. (The fishing HUD's anchored overlays and `_draw()` gauges are the
  exception, and they scale from `size`.)
- Don't open two management panels at once, or block the diorama center with
  permanent UI.
- Don't make a new `StyleBoxFlat` look for something the theme already covers.
- Don't cache textures or styleboxes in a `static var` without a clear function
  that `App.clear_caches()` calls.

## 10. Review checklist (do this before you finish)

- [ ] Uses theme, tokens, `HudIcons` and existing components. No new literals for existing roles.
- [ ] Screenshot taken (see the dev skill §5) and looked at. It matches the surrounding UI.
- [ ] Checked at 1280×720 and 2560×1440: no overlap or clipping, and panels fit.
- [ ] Mouse and keyboard both work. Shortcut shown in labels and tooltips.
- [ ] Good/bad states readable with colorblind mode on.
- [ ] No emoji or Unicode symbols in UI text.
- [ ] Layout-only containers ignore the mouse, and the diorama center stays clickable.
- [ ] `tools/run_godot_tests.sh` passes. Tests open panels by id (`hud.open_panel("market")`) and find the modal by the node name `EventModal`, so keep panel ids and node names stable.
