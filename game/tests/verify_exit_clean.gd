extends SceneTree
## Exit-leak check (#10, #13). Boots the main menu, starts a new harbor through
## SceneRouter, opens the fishing view, runs each for a while, then quits
## through App.quit().
##
## This script cannot see leaks itself (Godot reports them after the script
## is gone). tools/run_godot_tests.sh fails the run when stderr contains
## "leaked at exit", "Pages in use exist at exit" or "were never freed".
## Headless uses a dummy renderer; also run it locally with the OpenGL driver:
##   godot --rendering-driver opengl3 --path game -s res://tests/verify_exit_clean.gd

const FRAMES_PER_STEP := 120

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	# Autoload names do not resolve while a -s script compiles; fetch the nodes.
	var router: Node = root.get_node("SceneRouter")
	var app: Node = root.get_node("App")
	_assert(not auto_accept_quit, "App should turn off auto_accept_quit so window close goes through App.quit()")

	_assert(router.go_to("menu"), "SceneRouter should open the menu")
	await router.transition_finished
	await _frames(FRAMES_PER_STEP)
	_assert(current_scene != null and current_scene.name == "MainMenu", "Main menu should be the current scene")

	_assert(router.go_to("diorama", {"load_save": false, "player_name": "Leak Test", "player_look": "knit"}), "SceneRouter should start a harbor")
	await router.transition_finished
	await _frames(FRAMES_PER_STEP)
	_assert(current_scene != null and current_scene.get("sim") != null, "Harbor scene should own a HarborSim")
	_assert(current_scene.sim.player_name == "Leak Test", "Launch params should reach the harbor scene")
	_assert(router.get_host() == current_scene, "Harbor scene should register as the view host")

	_assert(router.go_to("fishing"), "SceneRouter should enter the fishing view")
	await router.transition_finished
	await _frames(30)
	_assert(router.current_view == "fishing", "Router should report the fishing view")
	_assert(router.go_to("diorama"), "SceneRouter should return to the diorama")
	await router.transition_finished
	_assert(not router.go_to("sea_chart"), "Sea chart is not available yet and must be refused")

	if _failures.is_empty():
		print("EXIT_CLEAN_OK: scenes ran, quitting through App.quit()")
	else:
		printerr("EXIT_CLEAN_FAILED: %d failure(s)" % _failures.size())
	app.quit(0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("EXIT ASSERT FAILED: " + msg)
