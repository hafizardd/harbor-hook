extends SceneTree
## Verifies that wrapped texts keep a readable width and that the Sea Chart land
## can be drawn at every size:
##  - The Harbor Board tier tab shows "New building: ..." on one or two lines at tiers 1 to 3,
##    on the upgrade card and on the construction card, in English and Indonesian (#274)
##  - No management panel has a wrapped label so narrow that it breaks inside words (#274)
##  - Every coast and island outline on the Sea Chart can be filled from 100x100 to 2560x1440 (#275)

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(2560, 1440)]
const PANEL_TABS := {
	"trip": [], "market": ["market", "stock"], "stock": [], "journal": [],
	"staff": ["roster", "hire", "train"], "build": ["plots", "tier"], "saves": [], "netloft": ["gear", "lures", "pots"],
	"boatshed": ["parts", "fleet", "buy"], "quests": ["story", "side", "unlocks", "awards"],
	"town": ["npcs", "kitchen", "board", "town"], "aquarium": ["tanks", "trophies", "ledger"],
	"branch": ["harbor", "freight", "reports"],
}

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	SaveGame.save_dir = "user://verify_ui_harbor_board_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	hud.set_speed(0)
	sim.unlocks.open_all()
	sim.company.money = 90000.0

	await _check_tier_tab(hud, sim)
	await _check_all_panels(hud, sim)
	_check_chart_land(sim)
	_finish(scene)


func _check_tier_tab(hud: HarborHUD, sim: HarborSim) -> void:
	hud.open_panel("build")
	var board := hud.get_panel("build") as BuildPanel
	board.set_tab("tier")
	for px: Vector2i in SIZES:
		root.size = px
		for locale: String in ["en", "id"]:
			TranslationServer.set_locale(locale)
			for tier: int in [1, 2, 3]:
				sim.debug_set_tier(tier)
				for building: bool in [false, true]:
					if building:
						sim.layout.construction = {"to_tier": tier + 1, "days_left": 3, "days_total": 5}
					board.refresh()
					await _frames(3)
					var tag := "tier %d%s %s @%dx%d" % [tier, " under construction" if building else "", locale, px.x, px.y]
					_assert((board.find_child("ConstructionStrip", true, false) != null) == building, "The right card shows (%s)" % tag)
					_check_labels(board, tag)
					var lbl := board.find_child("NewBuildingLabel", true, false) as Label
					_assert(lbl != null, "The tier opens a new building (%s)" % tag)
					if lbl != null:
						_assert(lbl.get_line_count() <= 2, "New building takes one or two lines (%s: %d)" % [tag, lbl.get_line_count()])
	sim.debug_set_tier(4)
	TranslationServer.set_locale("en")
	root.size = SIZES[0]
	hud.close_panel()
	await _frames(2)


func _check_all_panels(hud: HarborHUD, _sim: HarborSim) -> void:
	for locale: String in ["en", "id"]:
		TranslationServer.set_locale(locale)
		for panel_id: String in PANEL_TABS:
			hud.open_panel(panel_id)
			var panel := hud.get_panel(panel_id)
			var tabs: Array = PANEL_TABS[panel_id]
			for tab: String in (tabs if not tabs.is_empty() else [""]):
				if tab != "":
					panel.call("set_tab", tab)
				await _frames(3)
				_check_labels(panel, "%s %s %s" % [panel_id, tab, locale])
	hud.close_panel()
	TranslationServer.set_locale("en")
	await _frames(2)


## A label with more lines than words is breaking its words apart.
func _check_labels(node: Node, tag: String) -> void:
	var lbl := node as Label
	if lbl != null and lbl.is_visible_in_tree() and lbl.autowrap_mode != TextServer.AUTOWRAP_OFF and lbl.text != "":
		var shown := lbl.atr(lbl.text) if lbl.can_auto_translate() else lbl.text
		var words := shown.replace("\n", " ").replace("-", " ").split(" ", false).size()
		_assert(lbl.get_line_count() <= maxi(words, 1), "'%s' keeps its words whole (%s: %d lines, %.0f px wide)" % [shown, tag, lbl.get_line_count(), lbl.size.x])
	for child in node.get_children():
		_check_labels(child, tag)


func _check_chart_land(sim: HarborSim) -> void:
	var canvas := SeaChartPanel._SeaChartCanvas.new()
	canvas.sim = sim
	var bad: PackedStringArray = PackedStringArray()
	for w: int in [100, 160, 240, 320, 400, 453, 454, 640, 896, 1280, 1474, 1920, 2560]:
		for h: int in [100, 150, 200, 278, 279, 360, 468, 720, 1080, 1440]:
			canvas.size = Vector2(w, h)
			for land: String in SeaChartPanel.PORT_UV:
				var pts := canvas.land_outline(land)
				if Geometry2D.triangulate_polygon(pts).is_empty() \
						or Geometry2D.triangulate_polygon(canvas.land_inner(land, pts)).is_empty():
					bad.append("%s %dx%d" % [land, w, h])
	canvas.free()
	_assert(bad.is_empty(), "Every coast can be filled at every chart size (fails: %s)" % ", ".join(bad))


func _finish(scene: Node) -> void:
	TranslationServer.set_locale("en")
	scene.queue_free()
	await _frames(3)
	if _failures.is_empty():
		print("UI_HARBOR_BOARD_OK: tier tab, wrapped labels and chart land checks passed")
	else:
		printerr("UI_HARBOR_BOARD_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)
