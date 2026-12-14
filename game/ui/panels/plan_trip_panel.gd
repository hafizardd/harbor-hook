class_name PlanTripPanel
extends HudPanel
## Plan a boat trip: pick the skipper (a hired one, or the owner, who then
## hand-fishes each sea day) and deckhands, then a fishing ground.
## Send stays disabled, with the reason, until HarborSim.can_launch_trip()
## passes (PLAN.md v4 section 10.1, bug #9).

var _skipper_id: String = ""
var _deckhands: Dictionary = {} # deckhand id -> picked (default true)


func _init() -> void:
	panel_id = "trip"


func get_title() -> String:
	return "Plan Boat Trip"


func _build(_box: VBoxContainer) -> void:
	var crew := sim.crew
	var boat_id := SimFleet.DEFAULT_BOAT_ID
	var skippers: Array[Dictionary] = []
	var deckhands: Array[Dictionary] = []
	for m in sim.hired_staff:
		match str(m.get("role", "")):
			"skipper":
				skippers.append(m)
			"deckhand":
				deckhands.append(m)

	# Keep the picked skipper valid: default to the best free one. The owner
	# skippers only when picked on purpose (the "You" button).
	if _skipper_id != SimFleet.OWNER and (_skipper_id == "" or not crew.is_hired(_skipper_id) or crew.is_busy(_skipper_id)):
		_skipper_id = crew.best_skipper_id(crew.get_available("skipper"))

	var min_dh := sim.fleet.get_min_deckhands(boat_id)
	add_label("Boat: %s (needs a skipper + %d deckhand%s)" % [
		str(sim.fleet.get_boat(boat_id).get("name", "Boat")), min_dh, "" if min_dh == 1 else "s",
	], HarborHUD.INK_MUTED)

	add_section("Boat forecast")
	for line in sim.fleet.part_lines():
		var part_lbl := add_label(str(line), HarborHUD.INK_MUTED, true)
		part_lbl.add_theme_font_size_override("font_size", 12)
	add_button("Open Boat Shed", func() -> void: hud.open_panel("boatshed"))

	add_section("Skipper")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var me := Button.new()
	me.toggle_mode = true
	me.text = "You (hand-fish)"
	me.tooltip_text = "Skipper the trip yourself: fish each sea day by hand, or let the lines work."
	me.button_pressed = (_skipper_id == SimFleet.OWNER)
	me.pressed.connect(func() -> void:
		_skipper_id = SimFleet.OWNER
		refresh()
	)
	row.add_child(me)
	for m in skippers:
		var mid := str(m["id"])
		var busy := crew.is_busy(mid)
		var b := Button.new()
		b.toggle_mode = true
		b.text = "%s (%d%%)%s" % [m["name"], int(round(float(m.get("skill", 0.0)) * 100.0)), " - at sea" if busy else ""]
		b.disabled = busy
		b.button_pressed = (mid == _skipper_id)
		b.pressed.connect(func() -> void:
			_skipper_id = mid
			refresh()
		)
		row.add_child(b)
	content.add_child(row)
	if _skipper_id == SimFleet.OWNER:
		add_label("You sail with the boat: each sea day you choose to fish it by hand or let the lines work. Deckhands net alongside and help land big fish.", Color(0, 0, 0, 0), true)
	if skippers.is_empty():
		var hire := add_button("Hire crew", func() -> void: hud.open_panel("staff"))
		hire.icon = HudIcons.get_icon("staff")

	if not deckhands.is_empty():
		add_section("Deckhands")
		for m in deckhands:
			var mid := str(m["id"])
			var busy := crew.is_busy(mid)
			var cb := CheckBox.new()
			cb.text = "%s%s" % [m["name"], " - at sea" if busy else ""]
			cb.disabled = busy
			cb.button_pressed = bool(_deckhands.get(mid, true)) and not busy
			cb.toggled.connect(func(on: bool) -> void:
				_deckhands[mid] = on
				refresh()
			)
			content.add_child(cb)

	var picked: Array = []
	for m in deckhands:
		var mid := str(m["id"])
		if bool(_deckhands.get(mid, true)) and not crew.is_busy(mid):
			picked.append(mid)
	var check := sim.can_launch_trip(boat_id, _skipper_id, picked)
	var reasons: Array = check["reasons"]

	add_section("Fishing grounds")
	if not reasons.is_empty():
		add_label("Cannot sail: " + ", ".join(reasons), HarborHUD.ACCENT_ORANGE_HOVER, true)

	for g in sim.fleet.available_grounds():
		var gid := str(g["id"])
		var unlocked := sim.is_ground_unlocked(gid)
		var tooltip := ""
		if not unlocked:
			tooltip = "Needs %d know-how" % int(g["unlock_know_how"])
		elif not bool(check["ok"]):
			tooltip = "\n".join(reasons)
		var skipper_id := _skipper_id
		var ground_name := str(g["name"])
		var forecast: Dictionary = sim.fleet.trip_forecast(gid, skipper_id, picked, boat_id, {})
		var storm := int(round(float(forecast.get("storm_odds", 0.0)) * 100.0))
		var expected := int(forecast.get("expected_yield", 0))
		var ymin := int(forecast.get("expected_yield_min", expected))
		var ymax := int(forecast.get("expected_yield_max", expected))
		add_row("%s — %d day(s) (%d travel), $%.0f, about %d–%d fish, Grade %s, %d%% storm%s" % [
			ground_name, int(forecast.get("days", int(g["sea_days"]))), int(forecast.get("travel_days", 0)),
			float(forecast.get("total_cost", float(g["fuel_cost"]) + 22.0)), ymin, ymax,
			str(forecast.get("expected_grade", "C")), storm,
			"" if unlocked else " [Need %d KH]" % int(g["unlock_know_how"]),
		], "Send", func() -> void:
			var res := sim.plan_trip(gid, "", skipper_id, {}, picked, boat_id)
			if bool(res.get("ok", false)):
				hud.show_toast(("You set sail for %s!" if skipper_id == SimFleet.OWNER else "Crew departed for %s!") % ground_name)
				hud.close_panel()
			else:
				hud.show_toast(str(res.get("reason", "Cannot launch")))
		, (not unlocked) or (not bool(check["ok"])), tooltip)
