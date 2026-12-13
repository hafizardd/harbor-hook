class_name CrewPanel
extends HudPanel
## Hired crew (with who is at sea) and candidates to hire.


func _init() -> void:
	panel_id = "staff"


func get_title() -> String:
	return "Harbor Staff (Crew Skill: %d%%)" % int(round(sim.crew_skill * 100.0))


func _build(_box: VBoxContainer) -> void:
	add_section("Hired (%d) — Daily Wages: $%.0f/day" % [sim.hired_staff.size(), sim.get_daily_wages()])
	if sim.hired_staff.is_empty():
		add_label("Nobody yet. A skipper lets you send the boat on crew trips.", HarborHUD.INK_MUTED, true)
	for m in sim.hired_staff:
		add_label("  • %s (%s, %s, $%d/d)%s" % [
			m["name"], str(m["role"]).capitalize(), m["trait"], int(m["daily_wage"]),
			" - at sea" if sim.crew.is_busy(str(m["id"])) else "",
		])

	add_section("Available to Hire")
	for cand in sim.get_available_staff():
		add_row("%s — %s (%s, $%d/d)" % [cand["name"], str(cand["role"]).capitalize(), cand["trait"], int(cand["daily_wage"])],
			"Hire ($%d)" % int(cand["hire_cost"]),
			_on_hire.bind(str(cand["id"]), str(cand["name"])),
			sim.money < float(cand["hire_cost"]))


func _on_hire(staff_id: String, staff_name: String) -> void:
	var r := sim.hire_staff(staff_id)
	hud.show_toast(("Hired %s!" % staff_name) if bool(r.get("ok", false)) else str(r.get("reason", "Cannot hire")))
