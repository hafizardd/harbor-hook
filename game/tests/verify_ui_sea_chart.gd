extends SceneTree
## Verifies the Sea Chart as a paper chart on a table (#276):
##  - every ground shows its days, cost and storm risk, or why it is closed, without a click
##  - names, boats and tags never cover each other, in English and Indonesian, however busy the sea is
##  - the slip shows the chosen ground, boat or harbor with at most one main button
##  - grounds, harbors, boats and berths work with the keyboard, and the focus stays after a refresh
##  - the tray has a place for every berth: a boat, an empty one or a locked one
##  - only things afloat move, and nothing moves with reduced motion

const States := preload("res://tools/sea_chart_states.gd")
const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·", "■", "□", "→"]

var _failures := PackedStringArray()
var _sim: HarborSim
var _hud: HarborHUD
var _chart: SeaChartPanel


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	SaveGame.save_dir = "user://verify_ui_sea_chart_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	_sim = scene.sim
	_sim.autosave_enabled = false
	_hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	_sim.story.begin_new_game(false)
	_quiet()
	_hud.set_speed(0)
	States.early(_sim)
	await _open()
	await _test_grounds()
	await _test_boats()
	await _test_closed_harbor()
	await _test_keyboard()
	await _test_fit("early")
	States.late(_sim)
	_quiet()
	await _test_harbors()
	await _test_stock()
	await _test_fit("late")
	States.crowded(_sim)
	_quiet()
	await _test_fit("crowded")
	for ground: String in ["harbor_shallows", "kelp_trench", "the_deep"]:
		States.crowded(_sim, ground)
		await _test_fit("all boats to " + ground)
	await _test_long_forecast()
	await _test_motion()
	await _test_sizes()
	TranslationServer.set_locale("en")
	scene.queue_free()
	await _frames(3)
	if _failures.is_empty():
		print("UI_SEA_CHART_OK")
	else:
		printerr("UI_SEA_CHART_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _test_grounds() -> void:
	for id: String in ["harbor_shallows", "outer_shelf", "kelp_trench"]:
		var mark := _mark(id)
		var facts := " ".join(mark.facts.map(func(f: Array) -> String: return str(f[1])))
		_assert(mark.open and facts.contains("days") and facts.contains("$") and facts.contains("%"), "%s shows days, cost and storm risk (%s)" % [id, facts])
	_assert(str(_mark("seal_rocks").lines) == str([["Log 2 Kelp Trench species", false], ["1 of 2", true]]), "a closed ground shows its next task and count")
	_assert(str(_mark("cannery_deeps").lines).contains("Fished from Saltbridge"), "a ground of a closed harbor names that harbor")
	_button("ChartGround_outer_shelf").pressed.emit()
	await _frames(2)
	var slip := _text(_find("ChartInspector"))
	for part: String in ["Outer Shelf", "Time at sea", "4 days", "Fuel and prep", "$58", "Expected catch", "Storm risk", "2 of 5", "2 pots, ready to haul"]:
		_assert(slip.contains(part), "the slip of Outer Shelf shows '%s'" % part)
	_assert(_mark("outer_shelf").chosen and _marks_chosen() == 1, "one ground is marked as chosen")
	_assert(not _button("ChartPlanTripButton").disabled and _main_buttons() == 1, "Plan trip is the one main button")
	_button("HaulPots_900").pressed.emit()
	await _frames(2)
	_assert(_sim.pots.strings_at("outer_shelf").is_empty() and not _has("HaulPots_900"), "Haul in brings the pots home")
	_button("SetPots2").pressed.emit()
	await _frames(2)
	_assert(_sim.pots.strings_at("outer_shelf").size() == 1 and _mark("outer_shelf").buoys == 1, "Set pots puts a buoy on the chart")
	_button("ChartGround_seal_rocks").pressed.emit()
	await _frames(2)
	slip = _text(_find("ChartInspector"))
	_assert(slip.contains("Not open yet") and slip.contains("Reach 20 know-how") and slip.contains(" of 20"), "a closed ground lists every task (%s)" % slip)
	_assert(_button("ChartPlanTripButton").disabled and _button("ChartPlanTripButton").tooltip_text.contains("Kelp Trench"), "Plan trip is off with a reason")
	_button("ChartGround_kelp_trench").pressed.emit()
	await _frames(2)
	_button("ChartPlanTripButton").pressed.emit()
	await _frames(3)
	var plan := _hud.get_panel("trip") as PlanTripPanel
	_assert(_hud.get_active_panel() == "trip" and not _hud.is_sea_chart_open() and _text(plan).contains("Kelp Trench"), "Plan trip opens for the chosen ground")
	await _open()
	_button("ChartLogbookButton").pressed.emit()
	await _frames(3)
	_assert(_hud.get_active_panel() == "journal" and _text(_hud.get_panel("journal")).contains("Kelp Trench"), "Open in Logbook opens that ground's page")
	await _open()


func _test_boats() -> void:
	_button("ChartBoat_boat_2").pressed.emit()
	await _frames(2)
	var slip := _text(_find("ChartInspector"))
	for part: String in ["Amber Lantern", "Cutter, holds 14 crates", "Fishing at Kelp Trench", "Day 3 of 5", "Home on Spring D4", "82%", "Nadia", "Skipper", "Tomas"]:
		_assert(slip.contains(part), "the slip of a boat at sea shows '%s'" % part)
	_assert(_main_buttons() == 0, "a boat has no main button")
	_button("FleetChip_boat_1").pressed.emit()
	await _frames(2)
	_assert(_text(_find("ChartInspector")).contains("Moored at berth 1") and not _has("ChartRepairButton"), "a boat at berth in good shape needs no repair")
	var boat := _sim.fleet.get_boat("boat_1")
	boat["condition"] = 28.0
	boat["standing_order"] = {"enabled": true, "ground_id": "harbor_shallows", "crew_ids": [], "trips_completed": 4, "paused_reason": "Condition below 30%: repair needed."}
	_chart.refresh()
	await _frames(2)
	slip = _text(_find("ChartInspector"))
	_assert(slip.contains("4 done") and slip.contains("Condition below 30%"), "a paused repeat trip says why")
	_assert(_text(_find("ChartFleetRibbon")).contains("Repeat trip paused"), "the tray says that the repeat trip is paused")
	_button("ChartRepairButton").pressed.emit()
	await _frames(2)
	_assert(float(boat["condition"]) > 99.0 and not _has("ChartRepairButton"), "Repair hull repairs the boat")
	boat["standing_order"] = {}
	_button("ChartBoatShedButton").pressed.emit()
	await _frames(3)
	_assert(_hud.get_active_panel() == "boatshed", "Open Boat Shed opens it")
	await _open()
	_assert(_find("LockedBerth_3") != null and _text(_find("LockedBerth_3")).contains("Harbor tier") and _text(_find("LockedBerth_4")).contains("Port tier"), "locked berths name their tier")
	_sim.layout.debug_set_tier(3)
	_chart.refresh()
	await _frames(2)
	_button("EmptyBerth").pressed.emit()
	await _frames(3)
	_assert(_hud.get_active_panel() == "boatshed", "an empty berth opens the Boat Shed to buy a boat")
	_sim.layout.debug_set_tier(2)
	await _open()


func _test_closed_harbor() -> void:
	_button("ChartPort_kestrel_rock").pressed.emit()
	await _frames(2)
	var slip := _text(_find("ChartInspector"))
	_assert(slip.contains("Not open yet") and slip.contains("Open Saltbridge first") and slip.contains("$3,200"), "a closed harbor lists what it needs")
	_assert(_main_buttons() == 1, "Charter is its one main button")
	_button("ChartPort_skarra").pressed.emit()
	await _frames(2)
	_assert(_text(_find("ChartInspector")).contains("Boats out") and _button("ChartSailButton").disabled, "the harbor on screen says you are here")


func _test_harbors() -> void:
	_button("ChartPort_saltbridge").pressed.emit()
	await _frames(2)
	var slip := _text(_find("ChartInspector"))
	for part: String in ["Ingrid Holm", "1 of 1", "+$640", "On the ferry", "Arrives tomorrow", "Saltbridge waters", "Cannery Deeps"]:
		_assert(slip.contains(part), "the slip of Saltbridge shows '%s'" % part)
	var asked := []
	var note := func(id: String) -> void: asked.append(id)
	for other: Dictionary in _hud.sail_requested.get_connections():
		_hud.sail_requested.disconnect(other["callable"])
	_hud.sail_requested.connect(note)
	_button("ChartSailButton").pressed.emit()
	_button("ChartGround_cannery_deeps").pressed.emit()
	await _frames(2)
	_assert(_button("ChartPlanTripButton").text.contains("Saltbridge"), "a ground of another harbor offers to sail there")
	_button("ChartPlanTripButton").pressed.emit()
	_assert(asked == ["saltbridge", "saltbridge"], "Sail asks to go to that harbor (%s)" % str(asked))
	await _open()


func _test_stock() -> void:
	_button("StockOverlayToggle").pressed.emit()
	_button("ChartGround_kelp_trench").pressed.emit()
	await _frames(2)
	_assert(_mark("kelp_trench").stock_text.contains("Overfished") and _mark("harbor_shallows").stock_text == "78% Healthy" and _mark("outer_shelf").stock_text == "54% Thin", "the fish stock has a word next to its number")
	var slip := _text(_find("ChartInspector"))
	_assert(slip.contains("Leave it alone for 30 days") and slip.contains("Almost gone") and slip.contains("Whole sea"), "the slip shows the stock of every fish and what to do")
	_button("ChartTripsButton").pressed.emit()
	await _frames(2)
	_assert(_mark("kelp_trench").stock < 0.0 and not _mark("kelp_trench").facts.is_empty(), "Trips brings back days, cost and storm risk")


func _test_keyboard() -> void:
	for id: String in ["ChartGround_harbor_shallows", "ChartPort_saltbridge", "ChartBoat_boat_2", "FleetChip_boat_1"]:
		var btn := _button(id)
		btn.grab_focus()
		await _frames(1)
		_assert(btn.has_focus(), "%s takes the keyboard focus" % id)
		await _key(KEY_ENTER)
		var now := root.gui_get_focus_owner()
		_assert(now != null and now.name == id, "the focus stays on %s after choosing it (%s)" % [id, now.name if now != null else &"none"])
	await _key(KEY_ESCAPE)
	_assert(not _hud.is_sea_chart_open(), "Esc closes the chart")
	await _open()


## Every state in both languages: nothing covers a name, and no text leaves its place.
func _test_fit(state: String) -> void:
	for lang: String in ["en", "id"]:
		TranslationServer.set_locale(lang)
		for stock: bool in [false, true]:
			_chart.set_stock_overlay(stock)
			_chart.refresh()
			await _frames(2)
			_check_overlaps("%s, %s%s" % [state, lang, ", stock" if stock else ""])
		_chart.set_stock_overlay(false)
		var stops: Array[Callable] = []
		for g in _sim.fleet.grounds:
			stops.append(_chart._on_ground_clicked.bind(str(g["id"])))
		for b in _sim.fleet.boats:
			stops.append(_chart._on_boat_clicked.bind(str(b["id"])))
		for port in SeaChartPanel.HARBORS:
			stops.append(_chart.select_port.bind(port))
		for go in stops:
			go.call()
			await _frames(1)
			var where := "%s, %s, %s" % [state, lang, str(go.get_bound_arguments()[0])]
			_assert(_main_buttons() <= 1, "at most one main button (%s)" % where)
			_check_slip(where)
	TranslationServer.set_locale("en")
	_chart._on_ground_clicked("harbor_shallows")
	await _frames(1)


func _test_long_forecast() -> void:
	_sim.town.set_project_open("lighthouse", true)
	_sim.town.add_hearts("old_ebbe", 3.0)
	_chart.refresh()
	await _frames(2)
	_assert(_has("ForecastPill_3"), "the lighthouse adds days to the forecast")
	await _test_fit("three days of forecast")


func _check_overlaps(where: String) -> void:
	var places: Array = [["title", _rect(_find("ChartTitleBox"))], ["switch", _rect(_find("ChartSwitch"))]]
	for port in SeaChartPanel.HARBORS:
		places.append([port, _rect(_button("ChartPort_" + port))])
	for g in _sim.fleet.grounds:
		var mark := _mark(str(g["id"]))
		var n := 0
		for area in mark.areas():
			n += 1
			places.append(["%s %d" % [g["id"], n], area])
	var chart := Rect2(Vector2.ZERO, SeaChartArt.CHART)
	for node in _find("Afloat").get_children():
		if str(node.name).begins_with("BoatMark") or str(node.name).begins_with("Ferry") or str(node.name).begins_with("OtherBoat"):
			places.append([str(node.name), _rect(node as Control).grow(-2.0)])
	for i in places.size():
		var a: Rect2 = places[i][1]
		_assert(chart.encloses(a), "%s stays on the chart (%s)" % [places[i][0], where])
		for k in range(i + 1, places.size()):
			if str(places[i][0]).get_slice(" ", 0) == str(places[k][0]).get_slice(" ", 0):
				continue
			var over := a.intersection(places[k][1])
			_assert(minf(over.size.x, over.size.y) <= 3.0, "%s and %s do not cover each other (%s: %s)" % [places[i][0], places[k][0], where, over.size])


func _check_slip(where: String) -> void:
	var slip := _find("ChartInspector").get_global_rect()
	for box: String in ["ChartInspector", "ChartFleetRibbon"]:
		var area := _find(box).get_global_rect().grow(1.0)
		for node in _find(box).find_children("*", "Label", true, false):
			var lbl := node as Label
			if not lbl.is_visible_in_tree():
				continue
			var place := lbl.get_global_rect()
			_assert(place.position.x >= area.position.x and place.end.x <= area.end.x, "'%s' stays inside (%s)" % [lbl.text, where])
			for glyph: String in FORBIDDEN_GLYPHS:
				_assert(not lbl.text.contains(glyph), "'%s' has no '%s'" % [lbl.text, glyph])
	_assert(_find("ChartInspector").size.is_equal_approx(SeaChartArt.SLIP.size), "the slip keeps its size (%s, %s)" % [_find("ChartInspector").size, where])
	for node in _find("ChartInspectorFoot").get_children():
		var btn := node as Button
		_assert(btn.get_global_rect().end.x <= slip.end.x and btn.get_global_rect().end.y <= slip.end.y, "'%s' fits on the slip (%s)" % [btn.text, where])


func _test_motion() -> void:
	var settings := root.get_node("Settings")
	settings.call("set_value", "ui/reduce_motion", false) # an earlier test may have left it on
	await _frames(2)
	var boat := _find("BoatMark_boat_2")
	var tag := _mark("harbor_shallows")
	var before := [boat.position, tag.position]
	await _frames(12)
	_assert(boat.position != before[0] and tag.position == before[1], "boats bob and names stay still")
	settings.call("set_value", "ui/reduce_motion", true)
	await _frames(2)
	before = [boat.position]
	await _frames(12)
	_assert(boat.position == before[0], "nothing moves with reduced motion")
	settings.call("set_value", "ui/reduce_motion", false)


func _test_sizes() -> void:
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(1600, 900), Vector2i(2560, 1080), Vector2i(2560, 1440)]:
		root.size = size
		await _frames(3)
		var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		_assert(view.encloses(_chart.get_global_rect()), "the table fits a %s window (%s in %s)" % [size, _chart.get_global_rect(), view])
	root.size = Vector2i(1280, 720)


func _open() -> void:
	_quiet()
	if not _hud.is_sea_chart_open():
		_hud.open_sea_chart()
	_chart = _hud.find_child("SeaChartOverlay", true, false) as SeaChartPanel
	await _frames(3)


## Puts away dialogs and scenes that the test states set off.
func _quiet() -> void:
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.guide.skip()
	_hud._modal_queue.clear()
	_hud.get_modal().visible = false


func _mark(ground_id: String) -> SeaChartArt.GroundMark:
	return _find("GroundMark_" + ground_id) as SeaChartArt.GroundMark


func _marks_chosen() -> int:
	return _sim.fleet.grounds.filter(func(g: Dictionary) -> bool: return _mark(str(g["id"])).chosen).size()


func _rect(node: Control) -> Rect2:
	return Rect2(node.global_position - _find("SeaChartCanvas").global_position, node.size)


func _has(node_name: String) -> bool:
	return _chart.find_child(node_name, true, false) != null


func _find(node_name: String) -> Control:
	return _chart.find_child(node_name, true, false) as Control


func _button(node_name: String) -> Button:
	return _find(node_name) as Button


func _main_buttons() -> int:
	return _chart.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and b.theme_type_variation == &"HarborMainButton").size()


func _text(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	elif node is Button:
		out += (node as Button).text + "\n"
	for child in node.get_children():
		out += _text(child)
	return out


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		root.push_input(ev)
		await _frames(1)
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)
