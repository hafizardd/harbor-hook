extends SceneTree
## Headless M14 HUD, weather visuals, Sea Chart stock overlay & Aquarium checks (#76-#81).

const FORBIDDEN_GLYPHS: Array[String] = [
	"★", "☆", "✓", "✔", "✕", "✖", "✗", "✘",
	"○", "●", "◯", "◉", "◎", "◐", "◑",
	"▶", "►", "▸", "⚓", "✦", "✧", "◆", "◇",
	"|", "•", "—", "·",
]
const M14_ICONS: Array[String] = [
	"weather_clear", "weather_cloudy", "weather_fog",
	"weather_rain", "weather_windy", "weather_storm", "aquarium",
]

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	root.size = Vector2i(1280, 720)
	for ic_name: String in M14_ICONS:
		var tex := HudIcons.get_icon(ic_name)
		_assert(tex != null and tex.get_width() == HudIcons.SIZE, "M14 icon '%s' rasterizes" % ic_name)

	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	var tod: TimeOfDay = scene.get_node("TimeOfDay") as TimeOfDay
	var vfx: WeatherVFX = scene.get_node("HarborWorld/WeatherVFX") as WeatherVFX
	var hset: HarborSet = scene.get_node("HarborWorld/HarborSet") as HarborSet
	var diorama: HarborDiorama = scene.get_node("HarborWorld/HarborDiorama") as HarborDiorama

	# 1. WeatherIcon on TopRightTimeBar
	var w_icon := hud.find_child("WeatherIcon", true, false) as TextureRect
	_assert(w_icon != null and w_icon.texture != null, "Top bar displays WeatherIcon")

	# 2. All 6 weather states produce valid visuals on TimeOfDay / WeatherVFX / HarborSet
	var fog_ends := {}
	var wave_heights := {}
	for sid: String in SimWeather.STATE_ORDER:
		sim.weather.set_override(sim.total_days, sid)
		scene._apply_weather_visuals(true)
		await process_frame
		_assert(tod.get_weather_id() == sid, "TimeOfDay applied weather '%s'" % sid)
		fog_ends[sid] = tod.get_fog_end()
		wave_heights[sid] = tod.get_wave_height()
		if sid in ["rain", "storm"]:
			_assert(vfx.is_rain_emitting(), "Rain particles emit in '%s'" % sid)
		if sid == "storm":
			_assert(vfx.is_spray_emitting(), "Spray particles emit in storm")
	_assert(float(fog_ends["fog"]) < float(fog_ends["clear"]), "Fog tightens visibility vs clear")
	_assert(float(wave_heights["storm"]) > float(wave_heights["clear"]), "Storm raises wave height vs clear")
	_assert(vfx.get_particle_budget() <= 250, "Weather particle budget stays web-safe (%d)" % vfx.get_particle_budget())
	_assert(hset != null, "HarborSet present for wind sway")

	# 3. Sea Chart weather forecast pills + locked/unlocked stock overlay
	sim.town.set_project_open("lighthouse", true)
	sim.town.add_hearts("old_ebbe", 3.0)
	hud.open_sea_chart()
	await create_timer(0.22).timeout
	await process_frame
	var chart := hud.find_child("SeaChartOverlay", true, false) as SeaChartPanel
	_assert(chart != null, "SeaChartOverlay exists")
	if chart == null:
		scene.queue_free()
		await process_frame
		_finish()
		return
	_assert(chart.find_child("ForecastPill_1", true, false) != null, "Sea Chart shows +1d forecast pill")
	_assert(chart.find_child("ForecastPill_3", true, false) != null, "Sea Chart shows +3d forecast pill")
	var stock_btn := chart.find_child("StockOverlayToggle", true, false) as Button
	_assert(stock_btn != null and stock_btn.disabled, "Stock overlay locked before Dr. Haddad / Ch2")

	# Unlock stock info via Dr. Haddad & deplete Outer Shelf visibly
	sim.town.add_hearts("noor_haddad", 2.0)
	sim.ecology.set_stock("outer_shelf", "mackerel", 32.0)
	chart.refresh()
	chart._on_ground_clicked("outer_shelf")
	await process_frame
	stock_btn = chart.find_child("StockOverlayToggle", true, false) as Button
	stock_btn.pressed.emit()
	await process_frame
	_assert(stock_btn != null and not stock_btn.disabled and chart.is_stock_overlay_visible(), "Stock overlay unlocks & turns on")
	_assert(chart.find_child("StockSurveySection", true, false) != null, "Ground inspector displays stock survey section")
	_assert(chart.find_child("StockBar_outer_shelf_mackerel", true, false) != null, "Per-species stock bar present for mackerel")
	_assert(chart.find_child("ChartSeaHealthLabel", true, false) != null, "Chart shows overall Sea Health")
	_check_no_forbidden(chart, "SeaChartOverlay")
	hud.close_sea_chart()

	# 4. AquariumPanel: locked -> built -> stocked -> 3D fish -> tabs hygiene
	hud.open_panel("aquarium")
	await create_timer(0.22).timeout
	await process_frame
	var aq_panel := hud.get_panel("aquarium") as AquariumPanel
	_assert(aq_panel != null, "AquariumPanel opens")
	_check_no_forbidden(aq_panel, "AquariumPanel:locked")
	hud.close_panel()

	sim.company.money = 5000.0
	sim.debug_set_tier(3)
	sim.build_on_plot("g", "aquarium")
	var live_res := CatchResult.new()
	live_res.add_hand_catch(sim.species_db.get_by_id("cod"), {"weight_kg": 4.5, "handling": 0.9, "morph": "golden", "alive": true})
	var crates := sim.ingest_catch_result(live_res)
	sim.aquarium.stock_tank(0, int(crates[0]["id"]))
	sim.aquarium.tick_day()
	diorama.sync_all()
	await process_frame
	var aq_room := diorama.get_plot_room("g")
	_assert(aq_room != null and aq_room.get_node_or_null("LiveTankFish/TankFish_0") != null, "Aquarium room spawns live 3D swimming fish")

	hud.open_panel("aquarium")
	await create_timer(0.22).timeout
	await process_frame
	for tid: String in ["tanks", "trophies", "ledger"]:
		aq_panel.set_tab(tid)
		await process_frame
		_check_no_forbidden(aq_panel, "AquariumPanel:%s" % tid)
	_assert(aq_panel.find_child("AquariumKpiStrip", true, false) != null, "Aquarium KPI strip visible")
	aq_panel.set_tab("ledger")
	await process_frame
	_assert(aq_panel.find_child("AquariumFinanceSummary", true, false) != null, "Aquarium finances visible")
	hud.close_panel()

	# MarketPanel surfaces aquarium income
	hud.open_panel("market")
	await create_timer(0.22).timeout
	await process_frame
	var m_res := CatchResult.new()
	m_res.add_catch(sim.species_db.get_by_id("sardine"), 0.8, true)
	sim.ingest_catch_result(m_res)
	hud.get_panel("market").refresh()
	await process_frame
	_assert(hud.get_panel("market").find_child("MarketAquariumIncome", true, false) != null, "Market panel surfaces aquarium income")
	hud.close_panel()

	scene.queue_free()
	await process_frame
	var app := root.get_node_or_null("App")
	if app != null and app.has_method("clear_caches"):
		app.call("clear_caches")
	_finish()


func _check_no_forbidden(node: Node, label: String) -> void:
	if node is Label:
		var t := (node as Label).text
		for g: String in FORBIDDEN_GLYPHS:
			_assert(t.find(g) < 0, "%s label contains forbidden glyph '%s': %s" % [label, g, t])
	elif node is Button:
		var t := (node as Button).text
		for g: String in FORBIDDEN_GLYPHS:
			_assert(t.find(g) < 0, "%s button contains forbidden glyph '%s': %s" % [label, g, t])
	for child in node.get_children():
		_check_no_forbidden(child, label)


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		print("FAIL: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("VERIFY_M14_HUD_OK (%d checks)" % _checks)
		quit(0)
	else:
		print("VERIFY_M14_HUD_FAILED (%d/%d failed)" % [_failures.size(), _checks])
		quit(1)
