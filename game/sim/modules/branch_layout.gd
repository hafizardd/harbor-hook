class_name SimBranchLayout
extends SimHarborLayout
## Buildings of a branch harbor (PLAN §5.5): three plots from
## data/branches.json, two of them prebuilt, and its own berth tiers. Same API
## as the home harbor, so the Build Board, Stock and Fleet panels work here.

var branch_def: Dictionary = {}


func load_data() -> void:
	super.load_data()
	var allowed: Array = branch_def.get("buildings", [])
	var starters: Dictionary = {}
	plots = SimModule.copy_dict_array(branch_def.get("plots", []))
	plots_by_id.clear()
	for plot in plots:
		plots_by_id[str(plot["id"])] = plot
		var starter := str(plot.get("starter_building", ""))
		if starter != "":
			starters[starter] = true
	var kept: Array[Dictionary] = []
	buildings_by_id.clear()
	for b in buildings:
		var bid := str(b.get("id", ""))
		if not allowed.has(bid):
			continue
		b["starter"] = starters.has(bid)
		b["unlock_tier"] = 1
		kept.append(b)
		buildings_by_id[bid] = b
	buildings = kept
	tiers.clear()
	tiers_by_id.clear()
	for t in SimModule.copy_dict_array(branch_def.get("tiers", [])):
		tiers.append(t)
		tiers_by_id[int(t["tier"])] = t
	plot_buildings.clear()
	plot_levels.clear()
	_ensure_starter_plots()
	_sync_starter_levels()


func _ensure_starter_plots() -> void:
	for plot: Dictionary in plots:
		var pid := str(plot.get("id", ""))
		var starter := str(plot.get("starter_building", ""))
		if starter != "" and str(plot_buildings.get(pid, "")) == "":
			plot_buildings[pid] = starter


func _sync_starter_levels() -> void:
	for pid: Variant in plot_buildings:
		var is_cold := str(plot_buildings[pid]) == "cold_store"
		if is_cold or not plot_levels.has(pid):
			plot_levels[pid] = cold_store_level if is_cold else 1


func free_plot_id() -> String:
	for plot: Dictionary in plots:
		var pid := str(plot.get("id", ""))
		if str(plot_buildings.get(pid, "")) == "":
			return pid
	return ""


func build_on_plot(plot_id: String, building_id: String) -> Dictionary:
	var res := super.build_on_plot(plot_id, building_id)
	if bool(res.get("ok", false)) and building_id == "smoker":
		smoker_unlocked = true
		sim().emit_local(&"upgrades_changed")
	return res


func unlock_smoker() -> bool:
	var pid := free_plot_id()
	return pid != "" and bool(build_on_plot(pid, "smoker").get("ok", false))


func upgrade_cold_store() -> bool:
	var s := sim()
	if cold_store_level >= 2 or s.company.money < COLD_STORE_COST:
		return false
	s.company.add_money(-COLD_STORE_COST)
	s.book("building", COLD_STORE_COST)
	cold_store_level = 2
	_sync_starter_levels()
	s.emit_local(&"upgrades_changed")
	return true


## The net loft and bait station only exist on Skarra.
func upgrade_net_loft() -> bool:
	return false


func unlock_bait_station() -> bool:
	return false


func from_dict(data: Dictionary) -> void:
	super.from_dict(data)
	cold_store_level = clampi(int(data.get("cold_store_level", 1)), 1, 2)
	net_loft_level = 1
	smoker_unlocked = _placed_plot_for("smoker") != ""
	# The home harbor keeps its smoker on plot D; a branch has no such plot.
	for pid: Variant in plot_levels.keys():
		if not plots_by_id.has(pid):
			plot_levels.erase(pid)
	_sync_starter_levels()


## A new berth is a branch affair: no tier quests and no home construction art.
func _on_tier_finished() -> void:
	sim().emit_local(&"branch_tier_completed", [harbor_id, get_tier_info(tier)])


func _on_tier_begun(_info: Dictionary) -> void:
	pass
