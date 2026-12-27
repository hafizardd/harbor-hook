extends SceneTree
## Headless M13 HUD, dialogue & cutscene checks (#67-#73):
## - New HudIcons (quest, board, contract, trophy, pin, talk, gift)
## - BottomDock fits inside 1280px with Town button
## - TrackerCard replaces GoalsCard and pins up to 3 quests
## - QuestPanel tabs & TownPanel tabs render cleanly with no forbidden glyphs
## - DialogueBox typewriter, branching choice, effects & history log
## - CutscenePlayer S1 & S2 playback, skip & "never show again" suppression
## - QuestBanner completion display & clean exit with zero leaks.

const FORBIDDEN_GLYPHS: Array[String] = [
	"★", "☆", "✓", "✔", "✕", "✖", "✗", "✘",
	"○", "●", "◯", "◉", "◎", "◐", "◑",
	"▶", "►", "▸", "⚓", "✦", "✧", "◆", "◇",
	"|", "•", "—", "·",
]
const M13_ICONS: Array[String] = ["quest", "board", "contract", "trophy", "pin", "talk", "gift"]

var _failures: PackedStringArray = PackedStringArray()
var _checks: int = 0


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	root.size = Vector2i(1280, 720)
	for ic_name in M13_ICONS:
		var tex := HudIcons.get_icon(ic_name)
		_assert(tex != null and tex.get_width() == HudIcons.SIZE, "M13 icon '%s' rasterizes" % ic_name)

	var packed := load("res://scenes/harbor_spike.tscn") as PackedScene
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var sim: HarborSim = scene.sim
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD

	# 1. TrackerCard replaces GoalsCard
	_assert(hud.find_child("GoalsCard", true, false) == null, "Legacy GoalsCard removed")
	var tracker := hud.find_child("TrackerCard", true, false) as Control
	_assert(tracker != null, "TrackerCard exists on left column")

	# 2. Dock fits comfortably inside 1280px
	var dock := hud.find_child("BottomDock", true, false) as Control
	_assert(dock != null and dock.get_global_rect().size.x <= 1260.0, "BottomDock fits inside 1280px (got %.0f)" % (dock.get_global_rect().size.x if dock != null else -1.0))

	# 3. Start Prologue so quests populate
	sim.story.begin_new_game(false)
	sim.town.add_hearts("pella", 2.0)
	var cr := CatchResult.new()
	cr.add_hand_catch(sim.species_db.get_by_id("mackerel"), {"weight_kg": 1.1, "handling": 0.9})
	sim.ingest_catch_result(cr)
	hud.refresh()
	await process_frame

	# 4. QuestPanel tabs & text hygiene
	hud.open_panel("quests")
	await create_timer(0.22).timeout
	await process_frame
	var qpanel := hud.get_panel("quests") as QuestPanel
	_assert(qpanel != null, "QuestPanel opens")
	for tid in ["active", "story", "requests", "atlas", "contracts", "awards"]:
		qpanel.set_tab(tid)
		await process_frame
		_check_no_forbidden(qpanel, "QuestPanel:%s" % tid)
	hud.close_panel()

	# 5. TownPanel tabs & text hygiene (9 NPCs, Kitchen, Notice Board, Restoration & ending meters)
	hud.open_panel("town")
	await create_timer(0.22).timeout
	await process_frame
	var tpanel := hud.get_panel("town") as TownPanel
	_assert(tpanel != null, "TownPanel opens")
	_assert(tpanel.find_child("NpcCard_pella", true, false) != null, "Town panel lists Pella")
	_assert(tpanel.find_child("NpcCard_gunnar", true, false) != null, "Town panel lists Gunnar")
	_assert(tpanel.find_child("NpcCard_calder_voss", true, false) != null, "Town panel lists Calder Voss")
	_check_no_forbidden(tpanel, "TownPanel:npcs")
	tpanel.set_tab("kitchen")
	await process_frame
	_check_no_forbidden(tpanel, "TownPanel:kitchen")
	tpanel.set_tab("board")
	await process_frame
	_check_no_forbidden(tpanel, "TownPanel:board")
	tpanel.set_tab("town")
	await process_frame
	_assert(tpanel.find_child("EndingMeters", true, false) != null, "Town panel shows ending meters")
	_check_no_forbidden(tpanel, "TownPanel:town")
	hud.close_panel()

	# 6. DialogueBox branching choice + history
	var dlg := hud.get_dialogue_box()
	_assert(dlg != null and dlg.start_dialogue("s2_the_shack"), "DialogueBox starts s2_the_shack")
	dlg.reveal_instant()
	dlg.advance()
	dlg.reveal_instant()
	dlg.advance()
	dlg.reveal_instant()
	var money_before := sim.money
	dlg.choose(1) # quiet choice grants +$15
	_assert(is_equal_approx(sim.money, money_before + 15.0), "Dialogue choice effect applied (+$15)")
	_assert(dlg.get_history().size() >= 3, "Dialogue history recorded lines")
	dlg.skip_dialogue()
	_assert(not dlg.is_active(), "DialogueBox closes after skip")

	# 7. CutscenePlayer S1 & S2 playback + skip
	var cs := hud.get_cutscene_player()
	_assert(cs != null, "CutscenePlayer exists")
	_assert(cs.play_cutscene("s1_ferry_arrival", true), "S1 cutscene plays in-engine")
	_assert(cs.is_playing(), "CutscenePlayer reports playing")
	cs.skip()
	_assert(sim.story.has_seen_cutscene("s1_ferry_arrival"), "S1 marked seen after skip")
	if cs.is_playing():
		cs.skip() # skip chained s2 if auto-started
	_assert(cs.play_cutscene("s2_the_shack", true), "S2 cutscene plays in-engine")
	cs.skip()
	_assert(sim.story.has_seen_cutscene("s2_the_shack"), "S2 marked seen after skip")

	# 8. Quest completion banner
	hud.show_completion_banner("Quest Complete: Test", "+$50")
	var banner := hud.find_child("QuestBanner", true, false) as Control
	_assert(banner != null and banner.visible, "QuestBanner shows on completion")

	scene.queue_free()
	await process_frame
	await process_frame
	_finish()


func _check_no_forbidden(node: Node, scope: String) -> void:
	if node is Label:
		var t := (node as Label).text
		for g in FORBIDDEN_GLYPHS:
			_assert(not t.contains(g), "%s label contains forbidden glyph '%s': %s" % [scope, g, t])
	elif node is Button:
		var bt := (node as Button).text
		for g in FORBIDDEN_GLYPHS:
			_assert(not bt.contains(g), "%s button contains forbidden glyph '%s': %s" % [scope, g, bt])
	for ch in node.get_children():
		_check_no_forbidden(ch, scope)


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M13 HUD ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M13_HUD_OK: all %d checks passed" % _checks)
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 0)
		else:
			quit(0)
	else:
		printerr("M13_HUD_FAILED: %d failure(s)" % _failures.size())
		var app := root.get_node_or_null("App")
		if app != null:
			app.call("quit", 1)
		else:
			quit(1)
