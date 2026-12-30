extends SceneTree
## Dev-only: M20 stream A screenshots (#163, #164, #165, #167).
## Run hidden: powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_m20_menus.gd <out_dir> [width height] [groups]

const TEST_DIR := "user://cap_m20_menus_saves"
const GROUPS: Array[String] = ["menu", "harbor"]

var _out: String = "user://"
var _tag: String = ""
var _scene: Node
var _hud: HarborHUD


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	var w := int(args[1]) if args.size() > 2 else 1280
	var h := int(args[2]) if args.size() > 2 else 720
	root.size = Vector2i(w, h)
	_tag = "%dx%d_" % [w, h]
	var groups: PackedStringArray = args[3].split(",") if args.size() > 3 else PackedStringArray(GROUPS)
	DirAccess.make_dir_recursive_absolute(_out)
	SaveGame.save_dir = TEST_DIR
	SaveGame.legacy_v1_path = TEST_DIR.path_join("legacy_v1.json")
	_clear_saves()

	if groups.has("menu"):
		await _capture_menu()
	if groups.has("harbor"):
		await _capture_harbor()

	_clear_saves()
	print("M20_MENUS_CAPTURE_OK")
	root.get_node("App").call("quit", 0)


func _clear_saves() -> void:
	if DirAccess.dir_exists_absolute(TEST_DIR):
		for f in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(f))
		DirAccess.remove_absolute(TEST_DIR)


func _seed_saves() -> void:
	var s1 := HarborSim.new(101)
	s1.player_name = "Astrid"
	s1.company.money = 1240.0
	s1.calendar.day_of_season = 9
	s1.save_slot("slot_1")
	var s2 := HarborSim.new(202)
	s2.player_name = "Bjorn"
	s2.company.money = 530.0
	s2.calendar.day_of_season = 4
	s2.save_slot("slot_2")
	s2.autosave("weekly")


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(label: String) -> void:
	await _frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(_tag + label + ".png"))


func _capture_menu() -> void:
	# Empty state first (disabled Continue with reason).
	var empty_menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(empty_menu)
	await _frames(35)
	await _shot("menu_home_empty")
	empty_menu.queue_free()
	await _frames(3)

	_seed_saves()
	var menu := (load("res://scenes/main_menu.tscn") as PackedScene).instantiate() as Control
	root.add_child(menu)
	await _frames(45)
	await _shot("menu_home_golden")
	menu.set_time_of_day(0.28)
	await _shot("menu_home_morning")
	menu.set_time_of_day(0.90)
	await _shot("menu_home_night")
	menu.set_time_of_day(0.66)

	menu.show_view("new", false)
	menu.select_look("captain")
	await _frames(35)
	await _shot("menu_new_harbor")
	var new_picker := menu.find_child("NewSlotPicker", true, false) as SaveSlotPicker
	menu.show_new_step(2)
	new_picker.select("slot_1")
	new_picker.request_write("slot_1")
	await _shot("menu_new_overwrite")
	new_picker.cancel_ask()

	menu.show_view("load", false)
	await _shot("menu_load_picker")

	menu.show_view("settings", false)
	await _shot("menu_settings")

	menu.show_view("help", false)
	await _shot("menu_help")

	menu.queue_free()
	await _frames(3)


func _capture_harbor() -> void:
	_seed_saves()
	_scene = (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await _frames(10)
	_hud = _scene.get_node("HUD/HarborHUD") as HarborHUD
	_hud.get_dialogue_box().finish()
	_scene._time_of_day.running = false
	_scene._time_of_day.set_time(0.32)
	_scene.sim.current_slot = "slot_1"
	_scene.sim.player_name = "Astrid"
	_scene.sim.company.money = 1240.0
	_hud.mark_saved()
	_hud.refresh()
	await _frames(10)
	await _shot("hud_topbar_idle")

	# Pause menu home, Save/Load, and Return to Title unsaved prompt.
	_hud.open_harbor_menu()
	await _shot("pause_home")
	(_hud.find_child("MenuSaves", true, false) as Button).pressed.emit()
	await _shot("pause_saves")
	_scene.sim.company.money += 45.0
	_hud.close_harbor_menu()
	_hud.open_harbor_menu()
	(_hud.find_child("MenuReturnToTitle", true, false) as Button).pressed.emit()
	await _shot("pause_leave_unsaved")
	_hud.close_harbor_menu()

	# Gunnar tip pill + Sea Chart open.
	_hud.guide.skip()
	_hud.guide._offer({"id": "cap_chart", "title": "Chart", "text": "Click a ground to inspect its fish and season.", "panel": "chart"})
	_hud.open_sea_chart()
	await _shot("hud_seachart_gunnar")
	_hud.guide.confirm_tip()
	_hud.close_sea_chart()

	# Level-up burst on top-left pill (captured mid-flight).
	var old_reduce := bool(root.get_node("Settings").call("is_reduce_motion"))
	root.get_node("Settings").call("set_value", "ui/reduce_motion", false, false)
	_hud.get_motion().play_level_up_burst(_hud._level_lbl.get_parent() as Control, "Lv.4!")
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(_tag + "hud_levelup_burst.png"))
	root.get_node("Settings").call("set_value", "ui/reduce_motion", old_reduce, false)
	await _frames(45)

	# Quest complete modals: story (with portrait, rewards, unlocks & next quest) and contract.
	_hud._on_quest_completed({
		"id": "q_story",
		"type": "story",
		"chapter": "ch1",
		"giver": "gunnar",
		"title": "First Lines Out",
		"objectives": [{"label": "Catch 3 cod from the pier"}, {"label": "Sell a fresh crate at the Market"}],
	}, {
		"money": 180.0,
		"know_how": 12,
		"reputation": 0.45,
		"hearts": {"gunnar": 1.0},
		"unlocks": ["Pier Smoker"],
		"next_quest_title": "Smoke on the Water",
	})
	await _frames(45)
	await _shot("quest_complete_story")
	(_hud.find_child("QuestContinue", true, false) as Button).pressed.emit()
	_hud._on_quest_completed({
		"id": "q_contract",
		"type": "contract",
		"title": "Harbor Bistro Weekly Order",
		"objectives": [],
	}, {
		"money": 320.0,
		"know_how": 6,
		"reputation": 0.2,
	})
	await _frames(14)
	await _shot("quest_complete_contract")
	(_hud.find_child("QuestContinue", true, false) as Button).pressed.emit()

	_scene.queue_free()
	await _frames(3)
