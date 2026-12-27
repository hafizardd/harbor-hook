extends SceneTree
## Headless M12 HUD & diorama checks (#54-#63):
## Sea Chart overlay readability at 1280x720 & 2560x1440, new HudIcons,
## Crew 2.0 Roster/Hiring/Training tabs, Plan Trip boat selector/pair chemistry/standing orders,
## Boat Shed fleet/buy/repair, Dock width & text hygiene, and diorama multi-boat berths.

const FORBIDDEN_GLYPHS: Array[String] = [
	"★", "☆", "✓", "✔", "✕", "✖", "✗", "✘",
	"○", "●", "◯", "◉", "◎", "◐", "◑",
	"▶", "►", "▸", "⚓", "✦", "✧", "◆", "◇",
	"|", "•", "—", "·",
]
const NEW_ICONS: Array[String] = ["chart", "compass", "wrench", "galley", "heart", "bolt", "repeat", "alert", "train"]

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	root.size = Vector2i(1280, 720)
	_check_icons()
	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	_assert(packed != null, "harbor_spike.tscn loads")
	if packed == null:
		_finish()
		return
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	var diorama: HarborDiorama = scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama

	sim.company.money = 8000.0
	sim.debug_set_tier(3)
	var b2 := str((sim.fleet.buy_boat("cutter", "Fjord Wren")["boat"] as Dictionary)["id"])
	var b3 := str((sim.fleet.buy_boat("skiff", "East Gull")["boat"] as Dictionary)["id"])
	sim.hire_staff("mira_solis")
	sim.hire_staff("nadia_voss")
	sim.hire_staff("tomas_reed")
	sim.hire_staff("owen_hale") # early_riser + night_watch pair!
	sim.crew.grant_xp(["mira_solis"], 260, "test")
	sim.plan_trip("outer_shelf", "", "mira_solis", {}, ["tomas_reed"], b2)
	sim.plan_trip("harbor_shallows", "", "nadia_voss", {}, [], b3)
	await process_frame
	await process_frame

	_assert(diorama.get_fleet_boat_count() == 3, "diorama spawned all 3 fleet boats (got %d)" % diorama.get_fleet_boat_count())
	for m in sim.hired_staff:
		_assert(sim.crew.portrait_texture(m) != null, "portrait texture loads for %s" % str(m.get("id", "")))

	# Check dock fits inside 1280x720.
	var dock := hud.find_child("BottomDock", true, false) as Control
	_assert(dock != null and dock.get_global_rect().size.x <= 1260.0, "BottomDock fits inside 1280px (got %.0f)" % (dock.get_global_rect().size.x if dock != null else -1.0))

	# Check Sea Chart overlay at 1280x720 and 2560x1440.
	hud.open_sea_chart()
	await create_timer(0.22).timeout
	await process_frame
	_assert(hud.is_sea_chart_open(), "Sea Chart opens")
	var chart := hud.find_child("SeaChartOverlay", true, false) as Control
	_assert(chart != null and chart.visible, "SeaChartOverlay is visible")
	if chart != null:
		var r := chart.get_global_rect()
		_assert(r.position.x >= 0.0 and r.end.x <= 1280.0 and r.end.y <= 720.0, "Sea Chart fits inside 1280x720")
		var canvas := chart.find_child("SeaChartCanvas", true, false) as Control
		_assert(canvas != null and canvas.size.x >= 500.0 and canvas.size.y >= 300.0, "SeaChartCanvas has ample area")
		_check_no_forbidden(chart, "SeaChart")
	hud.close_sea_chart()

	# Check Crew 2.0 Panel (Roster, Hiring, Training).
	hud.open_panel("staff")
	await create_timer(0.22).timeout
	await process_frame
	var staff_panel := hud.get_panel("staff") as CrewPanel
	_assert(staff_panel != null, "CrewPanel exists")
	if staff_panel != null:
		_assert(staff_panel.find_child("XpBar_mira_solis", true, false) != null, "Roster shows XP bar")
		_assert(staff_panel.find_child("PickPerk_mira_solis_3", true, false) != null, "Roster shows pending Lv.3 perk button")
		_check_no_forbidden(staff_panel, "CrewPanel Roster")
		staff_panel.set_tab("hire")
		await process_frame
		_check_no_forbidden(staff_panel, "CrewPanel Hire")
		staff_panel.set_tab("train")
		await process_frame
		_check_no_forbidden(staff_panel, "CrewPanel Train")
	hud.close_panel()

	# Check Plan Trip panel (boat selector + pair chemistry + standing orders).
	hud.open_panel("trip")
	await create_timer(0.22).timeout
	await process_frame
	var trip_panel := hud.get_panel("trip") as PlanTripPanel
	_assert(trip_panel != null and trip_panel.find_child("StandingOrderCard", true, false) != null, "PlanTripPanel shows standing orders")
	_check_no_forbidden(trip_panel, "PlanTripPanel")
	hud.close_panel()

	# Check Boat Shed (parts + fleet + buy + repair across all 3 blueprint tabs).
	hud.open_panel("boatshed")
	await create_timer(0.22).timeout
	await process_frame
	var shed := hud.get_panel("boatshed") as BoatShedPanel
	_assert(shed != null and shed.find_child("InstallPart_engine", true, false) != null, "BoatShed keeps InstallPart_engine")
	_check_no_forbidden(shed, "BoatShedPanel Parts")
	if shed != null:
		shed.set_tab("fleet")
		await process_frame
		_assert(shed.find_child("OwnedBoat_boat_1", true, false) != null, "BoatShed shows owned fleet")
		_check_no_forbidden(shed, "BoatShedPanel Fleet")
		shed.set_tab("buy")
		await process_frame
		_assert(shed.find_child("BuyHull_cutter", true, false) != null, "BoatShed shows BuyHull_cutter")
		_check_no_forbidden(shed, "BoatShedPanel Buy")
		shed.set_tab("parts")
		await process_frame
	hud.close_panel()

	# Check resize to 2560x1440.
	root.size = Vector2i(2560, 1440)
	hud.open_sea_chart()
	await process_frame
	await process_frame
	if chart != null:
		_assert(chart.get_global_rect().end.x <= 2560.0 and chart.get_global_rect().end.y <= 1440.0, "Sea Chart fits at 2560x1440")
	hud.close_sea_chart()

	scene.queue_free()
	await process_frame
	_finish()


func _check_icons() -> void:
	var fallback := HudIcons.get_icon("__missing__").get_image().get_data()
	for icon_name in NEW_ICONS:
		var tex := HudIcons.get_icon(icon_name)
		_assert(tex != null and tex.get_size() == Vector2(64, 64), "icon %s generates 64x64" % icon_name)
		_assert(tex.get_image().get_data() != fallback, "icon %s is not fallback circle" % icon_name)


func _check_no_forbidden(node: Node, label: String) -> void:
	if node == null:
		return
	var text := _text_of(node)
	for g in FORBIDDEN_GLYPHS:
		_assert(not text.contains(g), "%s contains forbidden glyph %s" % [label, g])


func _text_of(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + " "
	elif node is Button:
		out += (node as Button).text + " "
	for c in node.get_children():
		out += _text_of(c)
	return out


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M12_HUD_OK (%d checks)" % _checks)
		root.get_node("App").call("quit", 0)
	else:
		print("M12_HUD_FAILED (%d/%d):" % [_failures.size(), _checks])
		for f in _failures:
			print("  - " + f)
		root.get_node("App").call("quit", 1)
