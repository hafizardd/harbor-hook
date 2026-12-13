class_name BuildPanel
extends HudPanel
## Harbor buildings and upgrades.


func _init() -> void:
	panel_id = "build"


func get_title() -> String:
	return "Build & Harbor Upgrades"


func _build(_box: VBoxContainer) -> void:
	var lay := sim.layout
	add_button(
		"Smoker Shed Unlocked" if lay.smoker_unlocked else "Build Smoker Shed ($%d)" % int(SimHarborLayout.SMOKER_COST),
		_on_build_smoker,
		lay.smoker_unlocked or sim.money < SimHarborLayout.SMOKER_COST)
	add_button(
		"Cold Store Lv.2 (3d/grade)" if lay.cold_store_level >= 2 else "Upgrade Cold Store to Lv.2 ($%d)" % int(SimHarborLayout.COLD_STORE_COST),
		_on_upgrade_cold_store,
		lay.cold_store_level >= 2 or sim.money < SimHarborLayout.COLD_STORE_COST)
	add_button(
		"Net Loft Lv.2 (+Crew Skill)" if lay.net_loft_level >= 2 else "Upgrade Net Loft to Lv.2 ($%d)" % int(SimHarborLayout.NET_LOFT_COST),
		_on_upgrade_net_loft,
		lay.net_loft_level >= 2 or sim.money < SimHarborLayout.NET_LOFT_COST)


func _on_build_smoker() -> void:
	if sim.unlock_smoker():
		hud.show_toast("Built Smoker Shed on the pier!")


func _on_upgrade_cold_store() -> void:
	if sim.upgrade_cold_store():
		hud.show_toast("Upgraded Cold Store — fish keeps longer!")


func _on_upgrade_net_loft() -> void:
	if sim.upgrade_net_loft():
		hud.show_toast("Upgraded Net Loft!")
