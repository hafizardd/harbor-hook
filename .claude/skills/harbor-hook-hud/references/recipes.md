# HUD recipes

Copy-ready patterns taken from the shipped code. Match names and spacing exactly.

## New management panel

`game/ui/panels/bait_panel.gd`:

```gdscript
class_name BaitPanel
extends HudPanel
## Lures and bait for sale at the Bait Station.


func _init() -> void:
	panel_id = "bait"


func get_title() -> String:
	return "Bait Station"


func _build(_box: VBoxContainer) -> void:
	add_label("Lures you own stay in your tackle box between days.", HarborHUD.INK_MUTED, true)

	add_section("For sale (%d)" % sim.get_bait_offers().size())
	if sim.get_bait_offers().is_empty():
		add_label("Sold out. New stock arrives on Monday.", HarborHUD.INK_MUTED)
	for offer in sim.get_bait_offers():
		var oid := str(offer["id"])
		add_row("%s: %s" % [offer["name"], offer["blurb"]],
			"Buy ($%d)" % int(offer["price"]),
			_on_buy.bind(oid),
			sim.money < float(offer["price"]),
			"Not enough cash" if sim.money < float(offer["price"]) else "")


func _on_buy(offer_id: String) -> void:
	var r := sim.buy_bait(offer_id)
	hud.show_toast("Bought!" if bool(r.get("ok", false)) else str(r.get("reason", "Cannot buy")))
	hud.refresh()
```

Then in `HarborHUD._build_layout()`:

1. Add `BaitPanel.new()` to the panel list (`for panel in [PlanTripPanel.new(), …]`).
2. If it needs a dock button, add `["Bait", "bait", false, "<icon>"]` to the dock spec list.
   The `false` means it is not the primary button.
3. Run `godot --headless --import --path game` (new `class_name`) and add
   `hud.open_panel("bait")` to the M3 panel loop test or the milestone test.

(`get_bait_offers`/`buy_bait` are examples. Use the real sim API and return
`{"ok": bool, "reason": String}` from new sim actions.)

## New live card on the harbor screen

```gdscript
# _build_layout(), right column, after the existing cards:
_weather_card_lbl = _add_titled_card(right_col, "WeatherCard", "Weather")

# refresh():
_kv_row(_weather_box, str(w.name), "wind %.0f m/s" % w.wind, HudIcons.TEAL)
_kv_row(_weather_box, "Storm warning", "%dd" % int(w.storm_in), HarborHUD.ACCENT_ORANGE)
```

Keep a card to 2–4 short lines. Put details in a panel.

## New stat pill in the top bar

```gdscript
_fuel_lbl = _make_stat_pill(stats_hbox, "100%", "boat", "Fuel")   # icon must exist in HudIcons
```

## Modal with choices

```gdscript
func show_storm_warning(info: Dictionary) -> void:
	_begin("Storm coming", "Boats at sea come home early.", "Weather warning")
	_hero_icon("storm")
	_add_tiles([["calendar", "%d days" % int(info["days"]), "Until it hits"]])
	_add_button("Recall the boat", func() -> void:
		visible = false
		sim.recall_trip()
	, true)
	_add_quiet("Stay out", _dismiss)
```

`_begin` shows the modal and emits `opened`, which pauses the clock.

## New icon

In `HudIcons._shade()`:

```gdscript
		"anchor":
			c = _over(c, ink, _cov(absf(_circle(p, Vector2(0, -0.62), 0.18)) - 0.07))   # ring
			c = _over(c, ink, _cov(_seg(p, Vector2(0, -0.44), Vector2(0, 0.62), 0.09)))  # shank
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.36, -0.18), Vector2(0.36, -0.18), 0.08)))  # stock
			var arm := absf(_circle(p, Vector2(0, 0.05), 0.6)) - 0.09
			if p.y < 0.2:
				arm = 1.0   # keep only the lower arc
			c = _over(c, ink, _cov(arm))
```

Coordinates go from -1 to 1 with y pointing down. Check the icon at 16 px and 20 px
in a screenshot.

## Fishing gauge (drawn)

```gdscript
# in FishingHUD._draw(), gated on the state it belongs to:
if c.state == S.FIGHT:
	_draw_heat(Rect2(sz.x - 200, sz.y * 0.22, 22, sz.y * 0.3))

func _draw_heat(r: Rect2) -> void:
	_draw_panel(r)                                   # ink backing, radius 8, grown 6 px
	draw_rect(r, Color(0.15, 0.22, 0.26))            # track
	var h := r.size.y * clampf(controller.fight.heat, 0.0, 1.0)
	draw_rect(Rect2(r.position.x, r.end.y - h, r.size.x, h), _bad_color() if controller.fight.heat > 0.8 else Color(0.95, 0.75, 0.25))
	draw_string(BODY_FONT, r.position + Vector2(-4, -10), "Reel", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, PAPER)
```

Place it relative to `size` so it scales, keep it clear of the existing tension
column (x = width - 140) and the depth bar (width - 62), and label it in 13 px
paper text.

## Toast vs banner vs popup

| Situation | Use |
| --- | --- |
| Management result ("Hired Sven!", a sim failure reason) | `hud.show_toast()` |
| Fishing moment ("Snapped!", "Perfect cast") | `controller.message.emit(text, "good"|"warn"|"bad")`, shown by the banner |
| Something happened at a place (sale at the market stall, crate landed) | `HarborArt.popup(parent, pos, "+$42", HarborHUD.GOOD_GREEN)` |
