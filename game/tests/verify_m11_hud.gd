extends SceneTree
## Headless M11 HUD checks: the Harbor Board (tier ladder, next-tier card and
## construction, bespoke cove chart with plot pins, selected plot actions,
## building shelf, town ribbon), the live Harbor card, the tier reveal modal
## and the new HudIcons.
## Run: godot --headless --path game -s res://tests/verify_m11_hud.gd

const FORBIDDEN_GLYPHS: Array[String] = [
	"★", "☆", "✓", "✔", "✕", "✖", "✗", "✘",
	"○", "●", "◯", "◉", "◎", "◐", "◑",
	"▶", "►", "▸", "⚓", "✦", "✧", "◆", "◇",
]
const NEW_ICONS: Array[String] = ["harbor", "hammer", "wave", "town", "lighthouse", "plot"]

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
	_assert(sim != null and hud != null, "the scene exposes sim and HUD")

	await _check_open_and_board(sim, hud)
	_check_view_buttons(hud)
	await _check_plot_actions(sim, hud)
	await _check_tier_flow(sim, hud)
	await _check_build_on_plot(sim, hud)
	await _check_text_hygiene(hud)
	await _check_resize_2560(sim, hud)
	await _check_commands(scene, hud)
	await _check_reveal_queue(packed)
	_check_icons_clear()

	scene.queue_free()
	await process_frame
	_finish()


func _check_icons() -> void:
	var seen: Array[PackedByteArray] = []
	for icon_name: String in NEW_ICONS:
		var tex := HudIcons.get_icon(icon_name)
		_assert(tex != null, "new icon %s loads" % icon_name)
		if tex == null:
			continue
		_assert(tex.get_size() == Vector2(64, 64), "new icon %s is 64x64" % icon_name)
		var img := tex.get_image()
		var opaque := 0
		for y in range(0, 64, 4):
			for x in range(0, 64, 4):
				if img.get_pixel(x, y).a > 0.1:
					opaque += 1
		_assert(opaque > 20, "new icon %s has a visible shape" % icon_name)
		var data := img.get_data()
		for other in seen:
			_assert(other != data, "new icon %s is distinct from the other new icons" % icon_name)
		seen.append(data)
	var fallback := HudIcons.get_icon("__missing_icon__").get_image().get_data()
	for i in range(seen.size()):
		_assert(seen[i] != fallback, "new icon %d is not the fallback circle" % i)


func _check_icons_clear() -> void:
	HudIcons.clear_cache()
	_assert(HudIcons._cache.is_empty(), "HudIcons.clear_cache empties the icon cache")
	var tex := HudIcons.get_icon("harbor")
	_assert(tex != null and tex.get_size() == Vector2(64, 64), "icons load again after clear_cache")


func _check_open_and_board(sim: HarborSim, hud: HarborHUD) -> void:
	hud.open_panel("build")
	await create_timer(0.22).timeout
	await process_frame
	_assert(hud.get_active_panel() == "build", "open_panel('build') opens the Harbor Board")
	var panel := hud.get_panel("build") as BuildPanel
	_assert(panel != null and panel.panel_id == "build", "the Harbor Board keeps BuildPanel and panel_id 'build'")
	_assert(panel != null and panel.get_title() == "Harbor Board", "the panel title is Harbor Board")
	if panel == null:
		return

	# Drawer geometry at 1280x720 (same constraints as M10).
	var layer := hud.find_child("DrawerLayer", true, false) as Control
	_assert(layer != null and layer.visible, "the drawer layer opens")
	var rect := panel.get_global_rect()
	_assert(rect.position.x < 100.0, "drawer panel left edge < 100")
	_assert(rect.size.x <= 620.0, "drawer panel width <= 620")
	_assert(rect.position.x + rect.size.x < 640.0, "drawer right edge < 640 at 1280")
	_assert(rect.position.y >= 70.0, "drawer panel starts below the top bar")
	_assert(rect.position.y + rect.size.y <= 640.0, "drawer panel ends above the dock")
	var dock := hud.find_child("BottomDock", true, false) as Control
	_assert(dock != null and not rect.intersects(dock.get_global_rect()), "drawer does not cover the dock")
	var top_row := hud.find_child("TopRow", true, false) as Control
	_assert(top_row != null and not rect.intersects(top_row.get_global_rect()), "drawer does not cover the top bar")
	var right_col_chk := hud.find_child("RightCol", true, false) as Control
	_assert(right_col_chk != null and rect.position.x + rect.size.x < right_col_chk.get_global_rect().position.x, "drawer leaves the right column clear")
	_assert(panel.content.get_child_count() > 0, "Harbor Board content is non-empty")

	# Right-column Harbor card and dock button.
	var harbor_card := hud.find_child("HarborCard", true, false) as Control
	var right_col := hud.find_child("RightCol", true, false) as Control
	_assert(harbor_card != null, "the right column has a Harbor card")
	_assert(harbor_card != null and right_col != null and right_col.is_ancestor_of(harbor_card), "the Harbor card sits in the right column")
	var harbor_text := _text_of(harbor_card) if harbor_card != null else ""
	_assert(harbor_text.contains("Pier Shack"), "Harbor card shows the current tier Pier Shack")
	_assert(harbor_text.contains("Tier 1 of 4"), "Harbor card shows the tier number")
	_assert(harbor_text.contains("Dock"), "Harbor card shows the next tier Dock")
	if right_col != null and dock != null:
		for c in right_col.get_children():
			var card_rect := (c as Control).get_global_rect()
			_assert(card_rect.end.y <= dock.get_global_rect().position.y, "right card %s fits above the dock at 1280x720" % str((c as Node).name))
			_assert(not card_rect.intersects(dock.get_global_rect()), "right card %s does not overlap the dock" % str((c as Node).name))
	var dock_btn := _find_button(hud, "Harbor")
	_assert(dock_btn != null, "the dock button is named Harbor")
	_assert(dock_btn != null and dock_btn.tooltip_text.contains("(H): harbor tiers, plots and buildings"), "the Harbor dock button carries the shortcut tooltip")

	# Harbor Board tier banner, ladder and requirements.
	var text := _text_of(panel.content)
	for tier_name: String in ["Pier Shack", "Dock", "Harbor", "Port"]:
		_assert(text.contains(tier_name), "Harbor Board lists tier %s" % tier_name)
	for req_label: String in ["Chapter 1", "$3,000", "Reputation 1.5"]:
		_assert(text.contains(req_label), "Harbor Board lists requirement %s" % req_label)
	_assert(text.contains("Current") and text.contains("Upcoming"), "the tier ladder labels current and upcoming states")
	var ladder := panel.find_child("TierLadder", true, false)
	_assert(ladder != null and ladder.get_child_count() == 4, "the ladder shows four tier medallions")
	if ladder != null and ladder.get_child_count() == 4:
		_assert(str((ladder.get_child(0) as Node).get_meta("tier_state", "")) == "current", "Pier Shack is marked current at tier 1")
		_assert(str((ladder.get_child(1) as Node).get_meta("tier_state", "")) == "upcoming", "Dock is marked upcoming at tier 1")
		_assert(str((ladder.get_child(2) as Node).get_meta("tier_state", "")) == "upcoming", "Harbor is marked upcoming at tier 1")
		_assert(str((ladder.get_child(3) as Node).get_meta("tier_state", "")) == "upcoming", "Port is marked upcoming at tier 1")

	var up := panel.find_child("UpgradeTierButton", true, false) as Button
	_assert(up != null, "the UpgradeTierButton exists")
	if up != null:
		_assert(up.disabled, "fresh sim cannot upgrade the tier")
		_assert(up.tooltip_text.contains("Need $3000") or up.tooltip_text.contains("Need $3,000"), "disabled upgrade tooltip carries the sim reason (%s)" % up.tooltip_text)
		_assert(up.text.contains("Dock") and up.text.contains("$3,000"), "upgrade button names the target and cost")

	# Bespoke cove chart and pins A-H.
	var map := panel.find_child("CoveMap", true, false) as Control
	_assert(map != null, "the bespoke CoveMap control exists")
	if map != null:
		_assert(map.size.y >= 150.0 and map.size.y <= 230.0, "CoveMap height fits the chart band (%.0f)" % map.size.y)
		_assert(map.size.x >= 400.0, "CoveMap spans the panel width (%.0f)" % map.size.x)
		_assert(str(map.get("tier_name")) == "Pier Shack", "CoveMap is stamped with the current tier name")
		_assert(int(map.get("open_count")) == 4, "CoveMap counts the 4 open plots at tier 1")
	var pin_positions: Dictionary = {}
	for pid: String in ["a", "b", "c", "d", "e", "f", "g", "h"]:
		var pin := panel.find_child("PlotPin_%s" % pid, true, false) as Button
		_assert(pin != null, "map pin %s exists" % pid.to_upper())
		if pin == null:
			continue
		_assert(pin.text == pid.to_upper(), "pin %s carries its label" % pid.to_upper())
		_assert(pin.tooltip_text.contains("Plot %s" % pid.to_upper()), "pin %s names its plot in the tooltip" % pid.to_upper())
		_assert(panel.find_child("PinBadge_%s" % pid, true, false) != null, "pin %s carries a state icon badge" % pid.to_upper())
		pin_positions[pid] = pin.get_global_rect().get_center()
		if pid in ["a", "b", "c", "d"]:
			_assert(not pin.disabled, "pin %s is enabled at tier 1" % pid.to_upper())
			_assert(pin.focus_mode == Control.FOCUS_ALL, "pin %s is keyboard focusable" % pid.to_upper())
		else:
			_assert(pin.disabled, "locked pin %s is disabled" % pid.to_upper())
			_assert(pin.tooltip_text.contains("Unlocks at"), "locked pin %s tooltip explains the unlock" % pid.to_upper())
	if pin_positions.size() == 8:
		_assert((pin_positions["e"] as Vector2).x < (pin_positions["f"] as Vector2).x, "pin E sits west of pin F")
		_assert((pin_positions["g"] as Vector2).x < (pin_positions["e"] as Vector2).x, "pin G sits west of E")
		_assert((pin_positions["h"] as Vector2).x > (pin_positions["f"] as Vector2).x, "pin H sits east of F")
		_assert((pin_positions["a"] as Vector2).y > (pin_positions["e"] as Vector2).y, "pier plots A-D sit south of the quay plots E-F")
		_assert((pin_positions["c"] as Vector2).y > (pin_positions["a"] as Vector2).y, "cold store plot C sits south of office plot A")
		_assert(is_equal_approx((pin_positions["e"] as Vector2).y, (pin_positions["f"] as Vector2).y), "quay pins E and F share a latitude")
	if map != null and pin_positions.size() == 8:
		var map_rect := map.get_global_rect().grow(4.0)
		for pid: String in ["a", "b", "c", "d", "e", "f", "g", "h"]:
			_assert(map_rect.has_point(pin_positions[pid] as Vector2), "pin %s sits over the map drawing" % pid.to_upper())

	# Selected plot card, pin selection and selection across refresh.
	var selected_card := panel.find_child("SelectedPlotCard", true, false) as Control
	_assert(selected_card != null, "the selected plot card exists")
	_assert(selected_card != null and _text_of(selected_card).contains("Office"), "plot A is selected by default")
	panel.select_plot("e")
	await process_frame
	selected_card = panel.find_child("SelectedPlotCard", true, false) as Control
	var locked_text := _text_of(selected_card) if selected_card != null else ""
	_assert(locked_text.contains("Unlocks at Dock"), "locked plot E explains it unlocks at Dock")
	_assert(locked_text.contains("West Quay Plot"), "locked plot card names the plot")
	panel.select_plot("a")
	await process_frame
	var pin_b := panel.find_child("PlotPin_b", true, false) as Button
	_assert(pin_b != null, "pin B is present for selection")
	if pin_b != null:
		pin_b.pressed.emit()
		await process_frame
	_assert(panel._selected_plot == "b", "pressing a pin selects that plot")
	selected_card = panel.find_child("SelectedPlotCard", true, false) as Control
	_assert(selected_card != null and _text_of(selected_card).contains("Net Loft"), "the selected plot card shows Net Loft Plot")
	var pin_b_after := panel.find_child("PlotPin_b", true, false) as Button
	_assert(pin_b_after != null and bool(pin_b_after.get_meta("selected", false)), "the selected pin is marked selected")
	panel.refresh()
	await process_frame
	_assert(panel._selected_plot == "b", "plot selection persists across refresh")
	pin_b_after = panel.find_child("PlotPin_b", true, false) as Button
	_assert(pin_b_after != null and bool(pin_b_after.get_meta("selected", false)), "the selected pin stays selected after refresh")

	# Building shelf lists all 7 new buildings and their states.
	text = _text_of(panel.content)
	for bname: String in ["Bait Station", "Crew Mess", "Training Shed", "Sales Counter", "Boat Shed", "Aquarium", "Cannery"]:
		_assert(text.contains(bname), "building shelf lists %s" % bname)
	_assert(panel.find_child("BuildingShelf", true, false) != null, "the building shelf grid exists")
	_assert(text.contains("Unlocks at Harbor") and text.contains("Unlocks at Port"), "building shelf shows locked building tiers")
	var state_aquarium := panel.find_child("BuildingState_aquarium", true, false) as Label
	_assert(state_aquarium != null and state_aquarium.text == "Unlocks at Harbor", "Aquarium shows Unlocks at Harbor at tier 1")
	var state_cannery := panel.find_child("BuildingState_cannery", true, false) as Label
	_assert(state_cannery != null and state_cannery.text == "Unlocks at Port", "Cannery shows Unlocks at Port at tier 1")

	# Town ribbon (read-only) follows town changes.
	var ribbon_text := _text_of(panel.find_child("TownRibbon", true, false))
	_assert(ribbon_text.contains("Lyngvik") and ribbon_text.contains("0 of 10 projects open"), "town ribbon shows 0 of 10 projects open")
	sim.town.set_project_open("pella_cafe", true)
	await process_frame
	_assert(_text_of(panel.find_child("TownRibbon", true, false)).contains("1 of 10 projects open"), "town ribbon follows town_changed")
	sim.town.set_project_open("pella_cafe", false)
	await process_frame
	_assert(_text_of(panel.find_child("TownRibbon", true, false)).contains("0 of 10 projects open"), "town ribbon returns to 0 of 10")


func _check_plot_actions(sim: HarborSim, hud: HarborHUD) -> void:
	var panel := hud.get_panel("build") as BuildPanel
	if panel == null:
		_assert(false, "BuildPanel missing for plot actions")
		return
	sim.company.money = 50.0
	hud.refresh()
	await process_frame
	panel.select_plot("d")
	await process_frame
	var smoke := panel.find_child("BuildSmokehouse", true, false) as Button
	_assert(smoke != null and smoke.disabled, "Smokehouse build is disabled when cash is short")
	_assert(smoke != null and smoke.tooltip_text.contains("Need $140"), "disabled Smokehouse build explains why")
	panel.select_plot("c")
	await process_frame
	var cold := panel.find_child("UpgradeColdStore", true, false) as Button
	_assert(cold != null and cold.disabled, "Cold Store upgrade is disabled when cash is short")
	_assert(cold != null and cold.tooltip_text.contains("Need $160"), "disabled Cold Store upgrade explains why")
	panel.select_plot("b")
	await process_frame
	var loft := panel.find_child("UpgradeNetLoft", true, false) as Button
	_assert(loft != null and loft.disabled, "Net Loft upgrade is disabled when cash is short")
	_assert(loft != null and loft.tooltip_text.contains("Need $120"), "disabled Net Loft upgrade explains why")

	sim.company.money = 1000.0
	hud.refresh()
	await process_frame
	panel.select_plot("d")
	await process_frame
	smoke = panel.find_child("BuildSmokehouse", true, false) as Button
	_assert(smoke != null and not smoke.disabled, "Smokehouse build is enabled with enough cash")
	if smoke != null:
		smoke.pressed.emit()
		await process_frame
	_assert(sim.smoker_unlocked and sim.has_building("smoker"), "BuildSmokehouse calls sim.unlock_smoker")
	_assert(is_equal_approx(sim.money, 860.0), "Smokehouse costs $140")
	_assert(bool(sim.get_plot("d").get("built", false)), "plot D is built after unlocking the smoker")
	_assert(hud._toast_label.text.contains("Smokehouse"), "building the Smokehouse shows a toast")
	_assert(panel._selected_plot == "d", "building the Smokehouse keeps plot D selected")
	var shelf_smoke := panel.find_child("BuildingState_smoker", true, false) as Label
	_assert(shelf_smoke != null and shelf_smoke.text == "Built on plot D", "building shelf marks the Smoker built on plot D")

	panel.select_plot("c")
	await process_frame
	cold = panel.find_child("UpgradeColdStore", true, false) as Button
	_assert(cold != null and not cold.disabled, "Cold Store upgrade is enabled with enough cash")
	var money_before := sim.money
	if cold != null:
		cold.pressed.emit()
		await process_frame
	_assert(sim.cold_store_level == 2 and sim.get_plot_level("c") == 2, "UpgradeColdStore calls sim.upgrade_cold_store")
	_assert(is_equal_approx(sim.money, money_before - 160.0), "Cold Store Lv.2 costs $160")
	_assert(panel.find_child("UpgradeColdStore", true, false) == null and panel.find_child("UpgradeDoneNote", true, false) != null, "Cold Store shows its top-level note after upgrading")

	panel.select_plot("b")
	await process_frame
	loft = panel.find_child("UpgradeNetLoft", true, false) as Button
	_assert(loft != null and not loft.disabled, "Net Loft upgrade is enabled with enough cash")
	money_before = sim.money
	if loft != null:
		loft.pressed.emit()
		await process_frame
	_assert(sim.net_loft_level == 2 and sim.get_plot_level("b") == 2, "UpgradeNetLoft calls sim.upgrade_net_loft")
	_assert(is_equal_approx(sim.money, money_before - 120.0), "Net Loft Lv.2 costs $120")
	_assert(panel.find_child("UpgradeNetLoft", true, false) == null, "the upgrade button is gone at Lv.2")
	var shortcut := _find_button(panel, "Open Net Loft (L)")
	_assert(shortcut != null, "selected plot B offers the Net Loft shortcut")
	if shortcut != null:
		shortcut.pressed.emit()
		await process_frame
		_assert(hud.get_active_panel() == "netloft", "the selected plot shortcut opens the Net Loft panel")
		hud.open_panel("build")
		await create_timer(0.22).timeout
		await process_frame
		_assert(hud.get_active_panel() == "build" and panel.is_open(), "the Harbor Board reopens after the shortcut")


func _check_tier_flow(sim: HarborSim, hud: HarborHUD) -> void:
	var panel := hud.get_panel("build") as BuildPanel
	if panel == null:
		_assert(false, "BuildPanel missing for tier flow")
		return
	panel.select_plot("a")
	await process_frame
	sim.company.money = 4000.0
	sim.company.reputation = 1.5
	sim.story.chapter = ""
	hud.refresh()
	await process_frame
	var up := panel.find_child("UpgradeTierButton", true, false) as Button
	_assert(up != null and not up.disabled, "UpgradeTierButton enables with $3,000 and 1.5 reputation")
	_assert(up != null and not up.tooltip_text.is_empty(), "enabled upgrade button carries a tooltip")
	var reveals: Array[Dictionary] = []
	hud.tier_reveal_requested.connect(func(info: Dictionary) -> void: reveals.append(info))
	hud.set_speed(2)
	var money_before := sim.money
	if up != null:
		up.pressed.emit()
		await process_frame
		await process_frame
	_assert(sim.is_constructing(), "pressing Upgrade starts construction")
	_assert(is_equal_approx(sim.money, money_before - 3000.0), "starting Dock construction deducts $3,000")
	_assert(sim.get_harbor_tier() == 1, "tier stays 1 while Dock is under construction")
	var cons := sim.get_construction()
	_assert(int(cons.get("days_left", 0)) == 5 and int(cons.get("days_total", 0)) == 5, "Dock construction has 5 days")
	var board_text := _text_of(panel.content)
	_assert(board_text.contains("Builders on site"), "construction strip says Builders on site")
	_assert(board_text.contains("5 of 5 days left"), "construction strip shows 5 of 5 days left")
	var progress := panel.find_child("BuildProgress", true, false) as ProgressBar
	_assert(progress != null, "the construction progress bar exists")
	_assert(progress != null and is_equal_approx(progress.value, 0.0), "construction progress starts at 0 of 5 days")
	up = panel.find_child("UpgradeTierButton", true, false) as Button
	_assert(up != null and up.disabled, "UpgradeTierButton is disabled while building")
	_assert(up != null and up.tooltip_text.contains("Construction is already underway"), "disabled upgrade button explains construction")
	var harbor_text := _text_of(hud.find_child("HarborCard", true, false))
	_assert(harbor_text.contains("Building Dock (5 of 5 days left)"), "Harbor card shows the construction line with days left")
	_assert(hud._toast_label.text.contains("Dock"), "starting construction shows a toast naming Dock")

	for _i in range(4):
		sim.tick_day()
	await process_frame
	_assert(sim.is_constructing() and int(sim.get_construction().get("days_left", 0)) == 1, "four construction days leave one day")
	progress = panel.find_child("BuildProgress", true, false) as ProgressBar
	_assert(progress != null and is_equal_approx(progress.value, 4.0), "construction progress bar tracks the days done")
	_assert(reveals.is_empty(), "no reveal before the last construction day")
	_assert(hud._speed_level == 2, "the clock keeps running while builders work")

	sim.tick_day()
	await process_frame
	await process_frame
	_assert(sim.get_harbor_tier() == 2 and not sim.is_constructing(), "day 5 completes Dock")
	_assert(reveals.size() == 1 and str(reveals[0].get("name", "")) == "Dock", "tier_reveal_requested emitted once with Dock")
	_assert(hud._speed_level == 0, "the reveal modal pauses the clock")
	var modal := hud.find_child("EventModal", true, false) as Control
	_assert(modal != null and modal.visible, "the tier reveal modal shows on EventModal")
	var modal_text := _text_of(modal) if modal != null else ""
	_assert(modal_text.contains("Harbor Upgraded: Dock"), "the reveal modal title reads Harbor Upgraded: Dock")
	_assert(modal_text.contains("Quay wall, second berth, crane and plots E-F"), "the reveal modal body shows the bonus")
	_assert(modal_text.contains("Plot E") and modal_text.contains("Plot F"), "the reveal modal lists the newly opened plots E and F")
	_assert(modal_text.contains("West Quay Plot") and modal_text.contains("East Quay Plot"), "the reveal modal names the new plots")
	_assert(modal_text.contains("Quay wall") and modal_text.contains("Crane"), "the reveal modal lists the set pieces")
	var continue_btn := _find_button(modal, "Continue") if modal != null else null
	_assert(continue_btn != null, "the reveal modal has a Continue button")
	var focus_owner := modal.get_viewport().gui_get_focus_owner() if modal != null else null
	_assert(focus_owner == continue_btn, "the reveal modal focuses its first usable button")
	_assert(hud._toast_label.text.contains("Harbor upgraded to Dock!"), "completing the tier shows the upgrade toast")
	if continue_btn != null:
		continue_btn.pressed.emit()
		await process_frame
	_assert(modal == null or not modal.visible, "Continue closes the reveal modal")

	harbor_text = _text_of(hud.find_child("HarborCard", true, false))
	_assert(harbor_text.contains("Dock") and harbor_text.contains("Next: Harbor"), "Harbor card shows Dock and the next tier Harbor after completion")
	_assert(_text_of(panel.content).contains("Done"), "the tier ladder marks Pier Shack done at Dock")
	var pin_e := panel.find_child("PlotPin_e", true, false) as Button
	var pin_f := panel.find_child("PlotPin_f", true, false) as Button
	var pin_g := panel.find_child("PlotPin_g", true, false) as Button
	var pin_h := panel.find_child("PlotPin_h", true, false) as Button
	_assert(pin_e != null and not pin_e.disabled and pin_f != null and not pin_f.disabled, "plot pins E and F unlock at Dock")
	_assert(pin_g != null and pin_g.disabled and pin_g.tooltip_text.contains("Unlocks at Harbor"), "plot G stays locked until Harbor")
	_assert(pin_h != null and pin_h.disabled and pin_h.tooltip_text.contains("Unlocks at Port"), "plot H stays locked until Port")
	var map := panel.find_child("CoveMap", true, false) as Control
	_assert(map != null and str(map.get("tier_name")) == "Dock" and int(map.get("open_count")) == 6, "CoveMap updates to Dock with 6 open plots")

	# Saving and loading must not re-open the reveal modal.
	var saved := sim.to_dict()
	sim.from_dict(saved)
	await process_frame
	await process_frame
	_assert(reveals.size() == 1, "loading a save does not emit tier_reveal_requested")
	modal = hud.find_child("EventModal", true, false) as Control
	_assert(modal == null or not modal.visible, "loading a save does not show the reveal modal")


func _check_build_on_plot(sim: HarborSim, hud: HarborHUD) -> void:
	var panel := hud.get_panel("build") as BuildPanel
	if panel == null:
		_assert(false, "BuildPanel missing for plot building")
		return
	_assert(hud.get_active_panel() == "build" and panel.is_open(), "the Harbor Board is still open after the reveal")
	sim.company.money = 1000.0
	hud.refresh()
	await process_frame
	var pin_e := panel.find_child("PlotPin_e", true, false) as Button
	_assert(pin_e != null and not pin_e.disabled, "pin E is selectable after Dock")
	if pin_e != null:
		pin_e.pressed.emit()
		await process_frame
	_assert(panel._selected_plot == "e", "pressing pin E selects plot E")
	var card := panel.find_child("SelectedPlotCard", true, false) as Control
	var card_text := _text_of(card) if card != null else ""
	_assert(card_text.contains("West Quay Plot"), "selected plot card shows West Quay Plot")
	_assert(card_text.contains("Choose a building for this plot"), "an empty plot invites a building choice")
	_assert(card_text.contains("Crew Mess") and card_text.contains("Training Shed") and card_text.contains("Boat Shed"), "empty plot lists tier-2 buildings")
	_assert(not card_text.contains("Aquarium") and not card_text.contains("Cannery"), "empty plot hides higher-tier buildings")
	var build := panel.find_child("BuildPlot_e_crew_mess", true, false) as Button
	_assert(build != null and not build.disabled, "BuildPlot_e_crew_mess is offered")
	_assert(build != null and build.text == "Build here ($180)", "plot build button shows the cost")
	var money_before := sim.money
	if build != null:
		build.pressed.emit()
		await process_frame
	_assert(sim.has_building("crew_mess"), "building on plot E marks Crew Mess built")
	_assert(str(sim.layout.plot_buildings.get("e", "")) == "crew_mess", "plot_buildings['e'] maps to crew_mess")
	_assert(is_equal_approx(sim.money, money_before - 180.0), "building Crew Mess costs $180")
	_assert(hud._toast_label.text.contains("Crew Mess"), "building on a plot shows a toast")
	_assert(panel._selected_plot == "e", "building keeps plot E selected")
	card = panel.find_child("SelectedPlotCard", true, false) as Control
	card_text = _text_of(card) if card != null else ""
	_assert(card_text.contains("Crew Mess") and card_text.contains("Lv.1"), "selected plot card shows the built Crew Mess Lv.1")
	var pin_e_after := panel.find_child("PlotPin_e", true, false) as Button
	_assert(pin_e_after != null and str(pin_e_after.get_meta("state", "")) == "built", "plot E pin switches to the built state")
	var state_crew := panel.find_child("BuildingState_crew_mess", true, false) as Label
	_assert(state_crew != null and state_crew.text == "Built on plot E", "building shelf marks Crew Mess built on plot E")
	var state_aquarium := panel.find_child("BuildingState_aquarium", true, false) as Label
	_assert(state_aquarium != null and state_aquarium.text == "Unlocks at Harbor", "Aquarium still shows Unlocks at Harbor at Dock")
	var state_cannery := panel.find_child("BuildingState_cannery", true, false) as Label
	_assert(state_cannery != null and state_cannery.text == "Unlocks at Port", "Cannery still shows Unlocks at Port at Dock")

	# Cash short: build button disabled with reason; built types are not repeated.
	sim.company.money = 10.0
	hud.refresh()
	await process_frame
	panel.select_plot("f")
	await process_frame
	var shed := panel.find_child("BuildPlot_f_training_shed", true, false) as Button
	_assert(shed != null and shed.disabled, "plot build is disabled when cash is short")
	_assert(shed != null and shed.tooltip_text.contains("Need $160"), "disabled plot build explains the shortfall")
	_assert(panel.find_child("BuildPlot_f_crew_mess", true, false) == null, "already-built Crew Mess is not offered on plot F")

	# A legacy unlocked, unplaced Bait Station can be placed for $0.
	sim.company.money = 500.0
	sim.layout.bait_station_unlocked = true
	hud.refresh()
	await process_frame
	panel.select_plot("f")
	await process_frame
	var state_bait := panel.find_child("BuildingState_bait_station", true, false) as Label
	_assert(state_bait != null and state_bait.text == "Owned: place on a free plot", "shelf marks an unplaced legacy Bait Station as owned")
	var place := panel.find_child("BuildPlot_f_bait_station", true, false) as Button
	_assert(place != null and place.text == "Place here ($0)", "legacy unplaced Bait Station offers Place here ($0)")
	_assert(place != null and not place.disabled, "Place here is enabled on a free plot")
	money_before = sim.money
	if place != null:
		place.pressed.emit()
		await process_frame
	_assert(str(sim.layout.plot_buildings.get("f", "")) == "bait_station", "legacy Bait Station places on plot F")
	_assert(is_equal_approx(sim.money, money_before), "placing an owned Bait Station costs $0")
	var state_bait_after := panel.find_child("BuildingState_bait_station", true, false) as Label
	_assert(state_bait_after != null and state_bait_after.text == "Built on plot F", "shelf marks the Bait Station built on plot F")

	# Max tier: top-tier card, no upgrade button, every plot open.
	sim.debug_set_tier(4)
	hud.refresh()
	await process_frame
	panel.select_plot("h")
	await process_frame
	var top_text := _text_of(panel.content)
	_assert(panel.find_child("UpgradeTierButton", true, false) == null, "max tier shows no Upgrade button")
	_assert(top_text.contains("Top tier reached: Port"), "max tier shows the top-tier state")
	var harbor_text := _text_of(hud.find_child("HarborCard", true, false))
	_assert(harbor_text.contains("Top tier: Port"), "Harbor card shows Top tier: Port")
	var pin_g := panel.find_child("PlotPin_g", true, false) as Button
	var pin_h := panel.find_child("PlotPin_h", true, false) as Button
	_assert(pin_g != null and not pin_g.disabled and pin_h != null and not pin_h.disabled, "plot pins G and H unlock at Port")
	var map := panel.find_child("CoveMap", true, false) as Control
	_assert(map != null and str(map.get("tier_name")) == "Port" and int(map.get("open_count")) == 8, "CoveMap shows Port with 8 open plots")


func _check_text_hygiene(hud: HarborHUD) -> void:
	var panel := hud.get_panel("build") as Control
	var modal := hud.find_child("EventModal", true, false) as Control
	var problems: Array[String] = []
	if panel != null:
		_scan_texts(panel.content, problems)
	if modal != null:
		_scan_texts(modal, problems)
	_assert(problems.is_empty(), "no forbidden glyphs, empty texts or stray '__' in the board and modal: %s" % str(problems.slice(0, 6)))
	var no_tip: Array[String] = []
	if panel != null:
		for b in panel.content.find_children("*", "Button", true, false):
			var btn := b as Button
			if btn != null and btn.is_visible_in_tree() and not btn.is_queued_for_deletion() and btn.disabled:
				if btn.tooltip_text.strip_edges() == "":
					no_tip.append("%s:%s" % [str(btn.name), btn.text])
	_assert(no_tip.is_empty(), "every disabled Harbor Board button carries a tooltip: %s" % str(no_tip))


func _check_resize_2560(sim: HarborSim, hud: HarborHUD) -> void:
	root.size = Vector2i(2560, 1440)
	for _i in range(4):
		await process_frame
	var panel := hud.get_panel("build") as BuildPanel
	if panel == null:
		_assert(false, "BuildPanel missing at 2560")
		return
	var rect := panel.get_global_rect()
	_assert(rect.position.x < 100.0 and rect.size.x <= 620.0 and rect.position.x + rect.size.x < 640.0, "drawer bounds hold at 2560x1440")
	_assert(rect.position.y >= 70.0, "panel starts below the top bar at 2560")
	var dock := hud.find_child("BottomDock", true, false) as Control
	var top_row := hud.find_child("TopRow", true, false) as Control
	_assert(dock != null and not rect.intersects(dock.get_global_rect()), "drawer clears the dock at 2560")
	_assert(top_row != null and not rect.intersects(top_row.get_global_rect()), "drawer clears the top bar at 2560")
	if dock != null:
		_assert(rect.position.y + rect.size.y <= dock.get_global_rect().position.y, "drawer ends above the dock at 2560")
		var harbor_card := hud.find_child("HarborCard", true, false) as Control
		_assert(harbor_card != null and rect.position.x + rect.size.x < harbor_card.get_global_rect().position.x, "drawer leaves the Harbor card visible at 2560")
		var right_col := hud.find_child("RightCol", true, false) as Control
		if right_col != null:
			for c in right_col.get_children():
				var card_rect := (c as Control).get_global_rect()
				_assert(card_rect.end.y <= dock.get_global_rect().position.y and not card_rect.intersects(dock.get_global_rect()), "right card %s fits above the dock at 2560" % str((c as Node).name))
	var map := panel.find_child("CoveMap", true, false) as Control
	_assert(map != null and map.size.y >= 150.0 and map.size.y <= 230.0, "CoveMap keeps its height at 2560")
	if map != null:
		var map_rect := map.get_global_rect().grow(4.0)
		for pid: String in ["a", "b", "c", "d", "e", "f", "g", "h"]:
			var pin := panel.find_child("PlotPin_%s" % pid, true, false) as Control
			_assert(pin != null and map_rect.has_point(pin.get_global_rect().get_center()), "pin %s stays over the map at 2560" % pid.to_upper())
	root.size = Vector2i(1280, 720)
	for _i in range(3):
		await process_frame
	_assert(hud.size.x >= 1279.0, "the HUD returns to the 1280 layout")


func _check_commands(scene: Node, hud: HarborHUD) -> void:
	if hud.get_active_panel() != "build":
		hud.open_panel("build")
		await process_frame
	await process_frame
	scene._unhandled_input(_key_event(KEY_ESCAPE))
	await create_timer(0.2).timeout
	_assert(hud.get_active_panel() == "", "Esc closes the Harbor Board drawer")
	scene._unhandled_input(_key_event(KEY_L))
	await process_frame
	_assert(hud.get_active_panel() == "netloft", "L still opens the Net Loft")
	await create_timer(0.2).timeout
	hud.close_panel()
	await create_timer(0.2).timeout
	var was_night: bool = scene._is_night
	scene._unhandled_input(_key_event(KEY_N))
	await process_frame
	_assert(scene._is_night != was_night, "N still toggles day/night")
	# Restore the day/night state so the scene shuts down calm.
	scene._unhandled_input(_key_event(KEY_N))
	await process_frame
	_assert(scene._is_night == was_night, "N toggles day/night back")


func _check_view_buttons(hud: HarborHUD) -> void:
	var views: Array[String] = []
	hud.bookmark_requested.connect(func(name: String) -> void: views.append(name))
	for spec in [["cove", "1"], ["town", "2"], ["headland", "3"]]:
		var b := hud.find_child("View_%s" % str(spec[0]), true, false) as Button
		_assert(b != null and b.is_visible_in_tree(), "Camera Views has a %s button" % str(spec[0]))
		if b == null:
			continue
		_assert(b.custom_minimum_size.y >= 26.0, "%s view button is at least a 26 px compact target" % str(spec[0]))
		_assert(b.tooltip_text.contains(str(spec[1])), "%s view button tooltip shows its key" % str(spec[0]))
		b.pressed.emit()
	_assert(views == ["cove", "town", "headland"], "Camera Views buttons request the three bookmarks (%s)" % str(views))


## A tier completing on the same day as a harbor event must not replace the event modal.
func _check_reveal_queue(packed: PackedScene) -> void:
	var scene := packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var sim: HarborSim = scene.sim
	sim.unlocks.open_all()
	var hud: HarborHUD = scene.get_node("HUD/HarborHUD") as HarborHUD
	_assert(sim != null and hud != null, "reveal-queue scene exposes sim and HUD")
	if sim == null or hud == null:
		scene.queue_free()
		return
	sim.company.money = 4000.0
	sim.company.reputation = 1.5
	sim.story.chapter = ""
	sim.start_tier_upgrade()
	for _i in range(4):
		sim.tick_day()
	sim.events.days_since_event = 19
	sim.tick_day()
	await process_frame
	await process_frame
	var modal := hud.find_child("EventModal", true, false) as HudModal
	_assert(modal != null and modal.visible, "event modal stays open when a tier completes on the same day")
	_assert(not sim.pending_event.is_empty(), "the pending harbor event is not overwritten by the tier reveal")
	_assert(hud._pending_tier_reveals.size() == 1, "the tier reveal waits in the HUD queue")
	var event_text := _text_of(modal) if modal != null else ""
	_assert(not event_text.contains("Harbor Upgraded"), "the event modal keeps its own title and choices")
	var first_choice: Button = null
	if modal != null:
		for child in modal._buttons.get_children():
			if child is Button:
				first_choice = child as Button
				break
	_assert(first_choice != null, "the event modal still has clickable choices")
	if modal != null and first_choice != null:
		first_choice.pressed.emit()
		_assert(sim.pending_event.is_empty(), "resolving the event clears the pending event")
		await process_frame
		await process_frame
		_assert(modal.visible, "the queued tier reveal appears after the event modal closes")
		_assert(_text_of(modal).contains("Harbor Upgraded"), "the queued modal is the Harbor Upgraded reveal")
		_assert(hud._pending_tier_reveals.is_empty(), "the reveal queue drains after showing")
		var cont := _find_button(modal, "Continue")
		if cont != null:
			cont.pressed.emit()
			await process_frame
	scene.queue_free()
	await process_frame


func _key_event(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = true
	return key


func _scan_texts(node: Node, problems: Array[String]) -> void:
	if node == null or node.is_queued_for_deletion():
		return
	var lbl := node as Label
	var btn := node as Button
	if lbl != null or btn != null:
		var text := lbl.text if lbl != null else btn.text
		if text.strip_edges() == "":
			problems.append("empty %s %s" % [node.get_class(), str(node.name)])
		if text.contains("__"):
			problems.append("double underscore in: " + text)
		for glyph in FORBIDDEN_GLYPHS:
			if text.contains(glyph):
				problems.append("forbidden glyph %s in: %s" % [glyph, text])
	for child in node.get_children():
		_scan_texts(child, problems)


func _text_of(node: Node) -> String:
	if node == null:
		return ""
	var parts: Array[String] = []
	var lbl := node as Label
	if lbl != null:
		parts.append(lbl.text)
	var btn := node as Button
	if btn != null:
		parts.append(btn.text)
	for child in node.get_children():
		var child_text := _text_of(child)
		if child_text != "":
			parts.append(child_text)
	return "\n".join(parts)


func _find_button(node: Node, text: String) -> Button:
	if node == null:
		return null
	if node is Button and (node as Button).text == text and (node as Button).is_visible_in_tree():
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _assert(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("M11 HUD ASSERT FAILED: " + msg)


func _finish() -> void:
	if _failures.is_empty():
		print("M11_HUD_OK: all %d checks passed" % _checks)
		quit(0)
	else:
		printerr("M11_HUD_FAILED: %d failure(s)" % _failures.size())
		for f in _failures:
			printerr(" - " + f)
		quit(1)
