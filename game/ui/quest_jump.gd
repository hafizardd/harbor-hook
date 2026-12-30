class_name QuestJump
extends RefCounted
## Resolves any quest objective to a real in-game destination and jumps there
## through public HUD methods (M20 #175). Highlights the target briefly with a
## pulse that respects reduced motion.

const PULSE_COLOR := Color(HarborHUD.ACCENT_ORANGE, 0.95)
const PULSE_SECONDS := 1.1


## Picks the first incomplete objective, or the first objective when all are done.
static func first_open_objective(quest_view: Dictionary) -> Dictionary:
	var objs: Array = quest_view.get("objectives", []) as Array
	for raw_obj: Variant in objs:
		if typeof(raw_obj) == TYPE_DICTIONARY and not bool((raw_obj as Dictionary).get("done", false)):
			return raw_obj as Dictionary
	if not objs.is_empty() and typeof(objs[0]) == TYPE_DICTIONARY:
		return objs[0] as Dictionary
	return {}


## Short button text for a quest card or the HUD focused-quest widget.
static func button_label(sim: HarborSim, obj: Dictionary) -> String:
	var r := resolve(sim, obj)
	return str(r.get("label", "Go"))


## The words for one big button: "Plan Trip" as it is, a place as "Go to Market".
static func action_text(sim: HarborSim, obj: Dictionary) -> String:
	var label := button_label(sim, obj)
	if label in ["Go Fish", "Build Smokehouse", "Hire Crew", "Plan Trip"] or str(obj.get("kind", "")) in ["talk", "answer", "restore_project", "find"]:
		return label
	return Loc.f("Go to %s", label)


## Resolves one objective dictionary into a concrete navigation descriptor:
## {ok, label, panel, tab, target_id, target_node_name, bookmark, tooltip}.
static func resolve(sim: HarborSim, obj: Dictionary) -> Dictionary:
	var kind := str(obj.get("kind", ""))
	match kind:
		"catch":
			var night := bool(obj.get("night_only", false))
			var sp_id := str(obj.get("species_id", ""))
			var sp_name := _species_name(sim, sp_id)
			var tip := "Open Go Fishing to cast your line."
			if night:
				tip = "Press N for night, then open Go Fishing (F) to catch a night-active fish."
			elif sp_name != "":
				tip = Loc.f("Open Go Fishing to catch %s.", sp_name)
			return {
				"ok": true,
				"label": "Go Fish",
				"panel": "fish",
				"tab": "",
				"target_id": sp_id,
				"target_node_name": "FishSpot_pier",
				"bookmark": "",
				"tooltip": tip,
			}
		"deliver":
			var buyer_id := str(obj.get("buyer_id", ""))
			var is_smoked := bool(obj.get("is_smoked", false))
			if is_smoked and sim != null and not sim.smoker_unlocked:
				return {
					"ok": true,
					"label": "Build Smokehouse",
					"panel": "build",
					"tab": "",
					"target_id": "smoker",
					"target_node_name": "PlotPin_d",
					"bookmark": "cove",
					"tooltip": "Build the Smokehouse on the Harbor Board first.",
				}
			if is_smoked and sim != null and sim.smoked_stock.is_empty() and not sim.cold_store.is_empty():
				return {
					"ok": true,
					"label": "Cold Store",
					"panel": "market",
					"tab": "stock",
					"target_id": "",
					"target_node_name": "MarketTab_stock",
					"bookmark": "",
					"tooltip": "Smoke a crate in Cold Store first, then sell it in Market.",
				}
			var bname := _buyer_name(sim, buyer_id)
			var label := bname if bname != "" else "Market"
			var tip := Loc.f("Open Market and highlight %s.", bname) if bname != "" else "Open Market to sell your catch."
			return {
				"ok": true,
				"label": label,
				"panel": "market",
				"tab": "market",
				"target_id": buyer_id,
				"target_node_name": "",
				"bookmark": "",
				"tooltip": tip,
			}
		"cook":
			return {
				"ok": true,
				"label": "Pella's Kitchen",
				"panel": "town",
				"tab": "kitchen",
				"target_id": str(obj.get("recipe_id", "")),
				"target_node_name": "Recipe_%s" % str(obj["recipe_id"]) if obj.has("recipe_id") else "KitchenTab",
				"bookmark": "",
				"tooltip": "Open Pella's kitchen in Town and pick a dish.",
			}
		"sell_total":
			var sbuyer_id := str(obj.get("buyer_id", ""))
			var sbname := _buyer_name(sim, sbuyer_id)
			return {
				"ok": true,
				"label": sbname if sbname != "" else "Market",
				"panel": "market",
				"tab": "market",
				"target_id": sbuyer_id,
				"target_node_name": "",
				"bookmark": "",
				"tooltip": Loc.f("Open Market and sell to %s.", sbname) if sbname != "" else "Open Market to sell fish.",
			}
		"build":
			var bid := str(obj.get("building_id", ""))
			var plot_id := _find_plot_for_building(sim, bid)
			var b_label := bid.replace("_", " ").capitalize() if bid != "" else "Harbor Board"
			return {
				"ok": true,
				"label": "Harbor Board",
				"panel": "build",
				"tab": "",
				"target_id": bid,
				"target_node_name": ("PlotPin_%s" % plot_id) if plot_id != "" else "TierBanner",
				"bookmark": "cove",
				"tooltip": Loc.f("Open the Harbor Board to build the %s.", b_label),
			}
		"upgrade":
			var ut := str(obj.get("upgrade_target", ""))
			if ut in ["rod", "reel", "line"]:
				return {
					"ok": true,
					"label": "Net Loft",
					"panel": "netloft",
					"tab": "",
					"target_id": ut,
					"target_node_name": "",
					"bookmark": "",
					"tooltip": Loc.f("Open the Net Loft to upgrade your %s.", ut),
				}
			var uplot := _find_plot_for_building(sim, ut)
			var u_label := ut.replace("_", " ").capitalize() if ut != "" else "Harbor"
			return {
				"ok": true,
				"label": "Harbor Board",
				"panel": "build",
				"tab": "",
				"target_id": ut,
				"target_node_name": ("PlotPin_%s" % uplot) if uplot != "" else "TierBanner",
				"bookmark": "cove",
				"tooltip": Loc.f("Open the Harbor Board to upgrade the %s.", u_label),
			}
		"reach_tier":
			var tier := int(obj.get("tier", 2))
			return {
				"ok": true,
				"label": "Harbor Board",
				"panel": "build",
				"tab": "",
				"target_id": "tier_%d" % tier,
				"target_node_name": "TierBanner",
				"bookmark": "cove",
				"tooltip": Loc.f("Open the Harbor Board to progress toward Tier %d.", tier),
			}
		"hire":
			var role := str(obj.get("role", ""))
			return {
				"ok": true,
				"label": "Hire Crew",
				"panel": "staff",
				"tab": "hire",
				"target_id": role,
				"target_node_name": "CrewTab_hire",
				"bookmark": "",
				"tooltip": Loc.f("Open Crew Hiring%s.", (Loc.f(" to hire a %s", role) if role != "" else "")),
			}
		"trip":
			var gid := str(obj.get("ground_id", ""))
			var gname := _ground_name(sim, gid)
			return {
				"ok": true,
				"label": "Plan Trip",
				"panel": "trip",
				"tab": "",
				"target_id": gid,
				"target_node_name": ("GroundCard_%s" % gid) if gid != "" else "",
				"bookmark": "",
				"tooltip": Loc.f("Open Plan Trip for %s.", gname) if gname != "" else "Open Plan Trip to launch a voyage.",
			}
		"keep_stock":
			var kgid := str(obj.get("ground_id", ""))
			var kgname := _ground_name(sim, kgid)
			return {
				"ok": true,
				"label": "Sea Chart",
				"panel": "chart",
				"tab": "",
				"target_id": kgid,
				"target_node_name": "",
				"bookmark": "",
				"tooltip": Loc.f("Open the Sea Chart to check %s fish stock.", (kgname if kgname != "" else "ground")),
			}
		"festival_place":
			return {
				"ok": true,
				"label": "Go Fish",
				"panel": "fish",
				"tab": "",
				"target_id": "",
				"target_node_name": "FishSpot_pier",
				"bookmark": "",
				"tooltip": "Fish to get ready for the contest.",
			}
		"journal":
			var jgid := str(obj.get("ground_id", ""))
			var jgname := _ground_name(sim, jgid)
			return {
				"ok": true,
				"label": "Logbook",
				"panel": "journal",
				"tab": "",
				"target_id": jgid,
				"target_node_name": "",
				"bookmark": "",
				"tooltip": Loc.f("Open the Logbook%s.", (Loc.f(" to track %s species", jgname) if jgname != "" else "")),
			}
		"find":
			return {
				"ok": true,
				"label": "Walk There",
				"panel": "walk",
				"tab": "",
				"target_id": SimQuests.find_id(str(obj.get("quest_id", "")), str(obj.get("id", ""))),
				"target_node_name": "",
				"bookmark": "",
				"tooltip": "Walk there and pick it up.",
			}
		"talk", "answer":
			var npc_id := str(obj.get("npc_id", ""))
			var npc_name := _npc_first_name(sim, npc_id)
			return {
				"ok": true,
				"label": (Loc.f("Talk: %s", npc_name)) if npc_name != "" else "Town",
				"panel": "town",
				"tab": "npcs",
				"target_id": npc_id,
				"target_node_name": ("NpcCard_%s" % npc_id) if npc_id != "" else "",
				"bookmark": "town",
				"tooltip": Loc.f("Open Town and find %s.", (npc_name if npc_name != "" else "townsfolk")),
			}
		"restore_project":
			var pid := str(obj.get("project_id", ""))
			var pname := _project_name(sim, pid)
			var bm := "headland" if pid == "lighthouse" else "town"
			return {
				"ok": true,
				"label": (Loc.f("Restore %s", pname)) if pname != "" else "Restoration",
				"panel": "town",
				"tab": "town",
				"target_id": pid,
				"target_node_name": ("ProjectCard_%s" % pid) if pid != "" else "",
				"bookmark": bm,
				"tooltip": Loc.f("Open Town Restoration for %s.", (pname if pname != "" else "this project")),
			}
	return {
		"ok": false,
		"label": "Journal",
		"panel": "quests",
		"tab": "",
		"target_id": "",
		"target_node_name": "",
		"bookmark": "",
		"tooltip": "Open the Quest Journal.",
	}


## Executes the resolved jump via public HUD methods, scrolls to the target,
## and pulses it briefly (respecting reduced motion).
static func perform(hud: HarborHUD, obj: Dictionary) -> Dictionary:
	if hud == null:
		return {"ok": false}
	var sim: HarborSim = hud.sim
	var target := resolve(sim, obj)
	if not bool(target.get("ok", false)):
		hud.open_panel("quests")
		return target

	var panel_id := str(target.get("panel", ""))
	var tab := str(target.get("tab", ""))
	var tid := str(target.get("target_id", ""))
	var node_name := str(target.get("target_node_name", ""))

	if panel_id == "walk":
		hud.walk_requested.emit(tid)
		return target
	if str(obj.get("kind", "")) in ["talk", "answer"] and sim.talk.on_foot and tid != "" and sim.is_home_view():
		hud.walk_requested.emit("npc:" + tid) # you are out there already
		return target
	if not hud.is_panel_known(panel_id):
		hud.visit_panel(panel_id) # the first time, on foot
		return target
	if panel_id == "fish":
		hud.open_panel("fish")
		return target
	if panel_id == "chart":
		hud.open_sea_chart()
		var chart := hud.find_child("SeaChartOverlay", true, false)
		if chart != null and chart.has_method("set_stock_overlay"):
			chart.call("set_stock_overlay", true)
		return target

	var bm := str(target.get("bookmark", ""))
	if bm != "":
		hud.bookmark_requested.emit(bm)

	# Make sure the target panel opens cleanly instead of toggling closed.
	if hud.get_active_panel() != panel_id:
		hud.open_panel(panel_id)
	var panel := hud.get_panel(panel_id)
	if panel == null:
		return target

	match panel_id:
		"market":
			if tab != "" and panel.has_method("set_tab"):
				panel.call("set_tab", tab)
			if tid != "" and panel.has_method("highlight_buyer"):
				panel.call("highlight_buyer", tid)
			elif tab == "market" and panel.has_method("highlight_sell_all"):
				panel.call("highlight_sell_all")
		"town":
			if tab == "npcs" and tid != "" and panel.has_method("focus_npc"):
				panel.call("focus_npc", tid)
			elif tab == "kitchen" and panel.has_method("focus_recipe"):
				panel.call("focus_recipe", tid)
			elif tab == "town" and tid != "" and panel.has_method("focus_project"):
				panel.call("focus_project", tid)
			elif tab != "" and panel.has_method("set_tab"):
				panel.call("set_tab", tab)
		"staff":
			if tab != "" and panel.has_method("set_tab"):
				panel.call("set_tab", tab)
			if tid != "" and panel.has_method("highlight_role"):
				panel.call("highlight_role", tid)
		"trip":
			if tid != "" and panel.has_method("highlight_ground"):
				panel.call("highlight_ground", tid)
		"build":
			var plot_id := _find_plot_for_building(sim, tid)
			if plot_id != "" and panel.has_method("select_plot"):
				panel.call("select_plot", plot_id)
		"netloft":
			(panel as NetLoftPanel).set_tab("gear")
			(panel as NetLoftPanel).select_gear(tid)
			node_name = "GearCard_%s" % tid
		"journal":
			if panel.has_method("show_journal"):
				panel.call("show_journal")

	if node_name != "":
		scroll_and_pulse.call_deferred(panel, node_name)
	return target


## Scrolls `panel.scroll_box` so `target_name` is visible and pulses it briefly.
static func scroll_and_pulse(panel: HudPanel, target_name: String) -> void:
	if panel == null or not is_instance_valid(panel) or not panel.is_inside_tree():
		return
	var node := panel.find_child(target_name, true, false) as Control
	if node == null or not is_instance_valid(node):
		return
	pulse_node(node)
	# A list that was just built finds its sizes over the next two frames.
	for i in 3:
		if not is_instance_valid(panel) or not is_instance_valid(node) or not panel.is_inside_tree():
			return
		if panel.scroll_box.is_ancestor_of(node):
			panel.scroll_box.ensure_control_visible(node)
		await panel.get_tree().process_frame


## Brief highlight pulse on a Control, respecting reduced motion.
static func pulse_node(target: Control) -> void:
	if target == null or not is_instance_valid(target) or not target.is_inside_tree():
		return
	# Avoid stacking duplicate highlight overlays on repeated clicks.
	var old := target.get_node_or_null("QuestJumpPulse")
	if old != null:
		old.queue_free()

	var ring := Panel.new()
	ring.name = "QuestJumpPulse"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PULSE_COLOR.r, PULSE_COLOR.g, PULSE_COLOR.b, 0.14)
	sb.border_color = PULSE_COLOR
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.anti_aliasing_size = 1.2
	ring.add_theme_stylebox_override("panel", sb)
	target.add_child(ring)

	if HudMotion.is_reduced(target):
		var static_tw := ring.create_tween()
		static_tw.tween_interval(1.2)
		static_tw.tween_callback(ring.queue_free)
		return

	var tw := ring.create_tween()
	tw.tween_property(ring, "modulate:a", 0.35, 0.28).set_trans(Tween.TRANS_SINE)
	tw.tween_property(ring, "modulate:a", 1.0, 0.28).set_trans(Tween.TRANS_SINE)
	tw.tween_property(ring, "modulate:a", 0.0, 0.50).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(ring.queue_free)


static func _species_name(sim: HarborSim, sp_id: String) -> String:
	if sim == null or sp_id == "" or sim.species_db == null:
		return ""
	var sp := sim.species_db.get_by_id(sp_id)
	return str(sp.get("name", sp_id.replace("_", " ").capitalize()))


static func _buyer_name(sim: HarborSim, buyer_id: String) -> String:
	if sim == null or buyer_id == "" or sim.market == null:
		return ""
	var b: Dictionary = sim.market.buyers_by_id.get(buyer_id, {}) as Dictionary
	return str(b.get("name", buyer_id.replace("_", " ").capitalize()))


static func _ground_name(sim: HarborSim, ground_id: String) -> String:
	if sim == null or ground_id == "" or sim.home == null:
		return ""
	var g: Dictionary = sim.home.fleet.grounds_by_id.get(ground_id, {}) as Dictionary
	return str(g.get("name", ground_id.replace("_", " ").capitalize()))


static func _npc_first_name(sim: HarborSim, npc_id: String) -> String:
	if sim == null or npc_id == "" or sim.town == null:
		return ""
	return sim.town.short_name(npc_id)


static func _project_name(sim: HarborSim, project_id: String) -> String:
	if sim == null or project_id == "" or sim.town == null:
		return ""
	var p: Dictionary = sim.town.projects_by_id.get(project_id, {}) as Dictionary
	return str(p.get("name", project_id.replace("_", " ").capitalize()))


static func _find_plot_for_building(sim: HarborSim, building_id: String) -> String:
	if building_id == "" or sim == null or sim.home == null or sim.home.layout == null:
		return ""
	if building_id == "cold_store":
		return "c"
	if building_id == "smoker":
		return "d"
	for plot: Dictionary in sim.home.layout.get_plots():
		if str(plot.get("building", "")) == building_id:
			return str(plot.get("id", ""))
	return ""
