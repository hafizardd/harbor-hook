extends SceneTree
## Verifies the redesigned Lyngvik Town noticeboard panel (#231):
##  - All 4 tabs (Townsfolk, Kitchen, Notice Board, Restoration) render cleanly
##  - Selection switching on Townsfolk (polaroid cards) and Restoration (list + map pins 1-10)
##  - All 10 map pins land inside the Lyngvik map bounds and sync with the detail card
##  - Zero best-ending spoilers before ending is reached; EndingGuide appears only after ending
##  - Fits cleanly in English and Indonesian at 1280x720 and 2560x1440 with zero forbidden glyphs
##  - Clean exit via App.quit(0) with zero leaks

const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·"]
const SPOILER_FRAGMENTS := ["Best ending", "best ending", "4.0 rep", "8 restored", "60% sea health"]
const ALL_PROJECT_IDS := [
	"pella_cafe", "lighthouse", "slipway", "fish_market_hall", "ice_house",
	"net_makers_cottage", "ferry_pier", "aquarium", "festival_stage", "boat_club",
]

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	SaveGame.save_dir = "user://verify_ui_town_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)

	var sim: HarborSim = scene.sim
	var hud := scene.get_node("HUD/HarborHUD") as HarborHUD
	sim.story.begin_new_game(false)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.guide.skip()
	sim.unlocks.open_all()
	sim.company.money = 2230.0
	sim.company.reputation = 1.9
	sim.town.set_project_open("pella_cafe", true)
	sim.town.add_hearts("pella", 1.5)

	# Give player a favorite fish for Pella + Herring for Kitchen
	var cr := CatchResult.new()
	cr.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.1, "handling": 0.9})
	for _i in range(3):
		cr.add_hand_catch(sim.species_db.get_by_id("herring"), {"weight_kg": 0.4, "handling": 0.9})
	sim.ingest_catch_result(cr)
	sim.quests.refresh_board(true)
	await _frames(3)
	hud.get_cutscene_player().skip()
	hud.get_dialogue_box().finish()
	hud.get_modal().visible = false

	hud.open_panel("town")
	await _frames(3)
	var tp := hud.get_panel("town") as TownPanel
	_assert(tp != null and tp.visible, "TownPanel exists and opens")
	if tp == null:
		_finish(scene)
		return

	# Check all 4 tabs in English & Indonesian at 1280x720 and 2560x1440
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1440)]:
		root.size = res
		for locale: String in ["en", "id"]:
			TranslationServer.set_locale(locale)
			for tab_id: String in ["npcs", "kitchen", "board", "town"]:
				tp.set_tab(tab_id)
				tp.refresh()
				await _frames(3)
				var tag := "%s:%s@%dx%d" % [tab_id, locale, res.x, res.y]
				_check_bounds(tp, tag)
				_check_no_forbidden_glyphs(tp, tag)
				if tab_id == "town":
					_check_no_ending_spoilers(tp, tag)

	# Behavioral checks in English at 1280x720
	TranslationServer.set_locale("en")
	root.size = Vector2i(1280, 720)

	# 1. Townsfolk selection switching
	tp.set_tab("npcs")
	tp.refresh()
	await _frames(3)
	_assert(tp.find_child("NpcPhotoGrid", true, false) != null, "NpcPhotoGrid exists")
	_assert(tp.find_child("TalkBtn_pella", true, false) != null, "Default selected NPC is Pella")
	_assert(tp.find_child("GiftBtn_pella", true, false) != null, "GiftBtn_pella visible")
	var gunnar_btn := tp.find_child("NpcHit_gunnar", true, false) as Button
	_assert(gunnar_btn != null, "NpcHit_gunnar exists")
	if gunnar_btn != null:
		gunnar_btn.pressed.emit()
		await _frames(2)
	_assert(tp.get_selected_npc() == "gunnar", "Clicking NpcHit_gunnar selects Gunnar")
	_assert(tp.find_child("TalkBtn_gunnar", true, false) != null, "TalkBtn_gunnar shown after selecting Gunnar")

	# 2. Restoration map pins 1-10 + click synchronization + no spoiler before ending
	tp.set_tab("town")
	tp.refresh()
	await _frames(3)
	_assert(tp.find_child("EndingMeters", true, false) != null, "EndingMeters present")
	_assert(tp.find_child("EndingGuide", true, false) == null, "EndingGuide absent before ending")
	var map_canvas := tp.find_child("RestorationMapCanvas", true, false) as Control
	_assert(map_canvas != null, "RestorationMapCanvas present")
	var map_rect := map_canvas.get_global_rect() if map_canvas != null else Rect2()
	for pid: String in ALL_PROJECT_IDS:
		var pin := tp.find_child("MapPin_%s" % pid, true, false) as Button
		_assert(pin != null, "MapPin_%s exists" % pid)
		if pin != null and map_canvas != null:
			var pr := pin.get_global_rect()
			_assert(pr.position.x >= map_rect.position.x - 4.0 and pr.end.x <= map_rect.end.x + 4.0 and pr.position.y >= map_rect.position.y - 4.0 and pr.end.y <= map_rect.end.y + 4.0,
				"MapPin_%s stays inside map bounds (%s in %s)" % [pid, str(pr), str(map_rect)])

	# Clicking map pin 4 (fish_market_hall) selects it and reveals its Restore button
	var pin4 := tp.find_child("MapPin_fish_market_hall", true, false) as Button
	if pin4 != null:
		pin4.pressed.emit()
		await _frames(2)
	_assert(tp.get_selected_project() == "fish_market_hall", "Clicking MapPin_fish_market_hall selects Fish Market Hall")
	var restore4 := tp.find_child("RestoreBtn_fish_market_hall", true, false) as Button
	_assert(restore4 != null and not restore4.disabled, "RestoreBtn_fish_market_hall enabled with $2,230")

	# Clicking list row selects Ice House
	var row5 := tp.find_child("ProjectHit_ice_house", true, false) as Button
	_assert(row5 != null, "ProjectHit_ice_house exists")
	if row5 != null:
		row5.pressed.emit()
		await _frames(2)
	_assert(tp.get_selected_project() == "ice_house", "Clicking ProjectHit_ice_house selects Ice House")
	_assert(tp.find_child("RestoreBtn_ice_house", true, false) != null, "RestoreBtn_ice_house shown")

	# 3. EndingGuide appears ONLY after story ends
	sim.story.accept_buyout(12000.0)
	hud.get_modal().visible = false
	tp.refresh()
	await _frames(2)
	_assert(tp.find_child("EndingGuide", true, false) != null, "EndingGuide visible after story ends")

	# 4. Kitchen & Notice Board tabs preserve key node names
	tp.set_tab("kitchen")
	tp.refresh()
	await _frames(2)
	_assert(tp.find_child("KitchenTab", true, false) != null, "KitchenTab present")
	_assert(tp.find_child("Pick_pan_herring", true, false) != null, "Pick_pan_herring present")

	tp.set_tab("board")
	tp.refresh()
	await _frames(2)
	_assert(tp.find_child("TownTabs", true, false) != null, "TownTabs container present")

	hud.close_panel()
	await _frames(2)
	_finish(scene)


func _check_bounds(tp: TownPanel, tag: String) -> void:
	var prect := tp.get_global_rect()
	var vp := tp.get_viewport_rect()
	_assert(prect.end.x <= vp.end.x + 1.0 and prect.end.y <= vp.end.y + 1.0,
		"TownPanel fits viewport (%s: %s in %s)" % [tag, str(prect), str(vp)])


func _check_no_ending_spoilers(node: Node, tag: String) -> void:
	if node is Label:
		var t := (node as Label).text
		for frag: String in SPOILER_FRAGMENTS:
			_assert(not t.contains(frag), "%s must not contain best-ending spoiler '%s' (got: %s)" % [tag, frag, t])
	for ch in node.get_children():
		_check_no_ending_spoilers(ch, tag)


func _check_no_forbidden_glyphs(node: Node, tag: String) -> void:
	if node is Label:
		var t := (node as Label).text
		for g: String in FORBIDDEN_GLYPHS:
			_assert(not t.contains(g), "%s Label '%s' contains forbidden glyph '%s'" % [tag, t, g])
	elif node is Button:
		var t := (node as Button).text
		for g: String in FORBIDDEN_GLYPHS:
			_assert(not t.contains(g), "%s Button '%s' contains forbidden glyph '%s'" % [tag, t, g])
	for ch in node.get_children():
		_check_no_forbidden_glyphs(ch, tag)


func _finish(scene: Node) -> void:
	TranslationServer.set_locale("en")
	if scene != null and is_instance_valid(scene):
		scene.queue_free()
	await _frames(3)
	if _failures.is_empty():
		print("UI_TOWN_OK: all Town noticeboard checks passed")
	else:
		printerr("UI_TOWN_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)
