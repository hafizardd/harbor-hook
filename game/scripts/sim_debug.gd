extends Control
## M2 Gray-box Management Sim Debug UI.
## Exercises HarborSim: calendar, trip pipeline, spoil clock, market & saturation,
## smoking, upgrades, and sale reports.

var sim: HarborSim

@onready var header_label: Label = $Margin/RootVBox/HeaderPanel/HeaderHBox/StatsLabel
@onready var next_day_btn: Button = $Margin/RootVBox/HeaderPanel/HeaderHBox/NextDayBtn
@onready var next_week_btn: Button = $Margin/RootVBox/HeaderPanel/HeaderHBox/NextWeekBtn
@onready var ground_option: OptionButton = $Margin/RootVBox/Columns/LeftCol/TripPanel/TripVBox/GroundOption
@onready var plan_trip_btn: Button = $Margin/RootVBox/Columns/LeftCol/TripPanel/TripVBox/PlanTripBtn
@onready var trip_status_label: Label = $Margin/RootVBox/Columns/LeftCol/TripPanel/TripVBox/TripStatusLabel
@onready var unlock_smoker_btn: Button = $Margin/RootVBox/Columns/LeftCol/UpgradesPanel/UpgradesVBox/UnlockSmokerBtn
@onready var upgrade_cold_btn: Button = $Margin/RootVBox/Columns/LeftCol/UpgradesPanel/UpgradesVBox/UpgradeColdBtn
@onready var market_label: Label = $Margin/RootVBox/Columns/LeftCol/MarketPanel/MarketVBox/MarketLabel
@onready var stock_vbox: VBoxContainer = $Margin/RootVBox/Columns/RightCol/StockPanel/StockScroll/StockVBox
@onready var log_label: Label = $Margin/RootVBox/Columns/RightCol/ReportPanel/ReportVBox/LogLabel

var _log_lines: Array[String] = []
var _ground_list: Array[Dictionary] = []


func _ready() -> void:
	sim = HarborSim.new(2026)
	sim.catch_landed.connect(_on_catch_landed)
	sim.spoil_occurred.connect(_on_spoil_occurred)
	sim.sale_completed.connect(_on_sale_completed)

	next_day_btn.pressed.connect(func() -> void:
		sim.tick_day()
		_refresh_ui()
	)
	next_week_btn.pressed.connect(func() -> void:
		for _i in range(7):
			sim.tick_day()
		_refresh_ui()
	)
	plan_trip_btn.pressed.connect(_on_plan_trip)
	unlock_smoker_btn.pressed.connect(func() -> void:
		if sim.unlock_smoker():
			_append_log("Unlocked Smoker ($140). Fresh crates can now be smoked into durable stock.")
		else:
			_append_log("Cannot unlock smoker (already unlocked or need $140).")
		_refresh_ui()
	)
	upgrade_cold_btn.pressed.connect(func() -> void:
		if sim.upgrade_cold_store():
			_append_log("Upgraded Cold Store to Level 2 ($160): spoil interval now %d days." % sim.get_spoil_interval_days())
		else:
			_append_log("Cannot upgrade Cold Store (maxed or need $160).")
		_refresh_ui()
	)

	_populate_grounds()
	_append_log("Harbor Hook M2 Sim ready. Plan a trip, advance days, and balance selling vs smoking.")
	_refresh_ui()


func _populate_grounds() -> void:
	ground_option.clear()
	_ground_list = sim.fleet.available_grounds()
	for i in range(_ground_list.size()):
		var g: Dictionary = _ground_list[i]
		ground_option.add_item("%s (%dd sea, $%d fuel)" % [g["name"], int(g["sea_days"]), int(g["fuel_cost"])], i)


func _on_plan_trip() -> void:
	var idx := ground_option.selected
	if idx < 0 or idx >= _ground_list.size():
		return
	var g: Dictionary = _ground_list[idx]
	if not sim.crew.has_role("skipper"):
		# Debug convenience: crew trips need a hired skipper (bug #9).
		for cand in sim.get_available_staff():
			if str(cand["role"]) == "skipper" and bool(sim.hire_staff(str(cand["id"])).get("ok", false)):
				_append_log("Hired %s as skipper for the trip." % cand["name"])
				break
	var res := sim.plan_trip(str(g["id"]), "", "crew")
	if bool(res.get("ok", false)):
		_append_log("Planned crew trip to %s (cost $%.2f)." % [g["name"], float(res["trip"]["total_cost"])])
	else:
		_append_log("Trip blocked: %s" % str(res.get("reason", "")))
	_refresh_ui()


func _on_catch_landed(crates: Array[Dictionary]) -> void:
	var total_qty := 0
	for c in crates:
		total_qty += int(c["qty"])
	_append_log("Trip landed %d fish across %d crate(s) in Cold Store." % [total_qty, crates.size()])


func _on_spoil_occurred(events: Array[Dictionary]) -> void:
	for ev in events:
		_append_log("Spoil clock: %s dropped %s -> %s." % [ev["species"], ev["from"], ev["to"]])


func _on_sale_completed(report: Dictionary) -> void:
	var why_str := "; ".join(report["why"])
	_append_log("Sold %dx %s to %s for $%.2f (profit $%.2f) — %s" % [
		int(report["qty"]),
		str(report["species_name"]),
		str(report["buyer_name"]),
		float(report["net"]),
		float(report["profit"]),
		why_str,
	])


func _append_log(line: String) -> void:
	_log_lines.push_front("[D%d] %s" % [sim.total_days, line])
	if _log_lines.size() > 10:
		_log_lines.resize(10)


func _refresh_ui() -> void:
	header_label.text = "%s   |   Money: $%.2f   |   Rep: %.2f   |   Know-how: %d" % [
		sim.get_date_string(),
		sim.money,
		sim.reputation,
		sim.know_how,
	]

	if sim.active_trip.is_empty():
		trip_status_label.text = "No active trip."
		plan_trip_btn.disabled = false
	else:
		trip_status_label.text = "Active: %s — %s (%d day(s) left)" % [
			str(sim.active_trip["ground_name"]),
			str(sim.active_trip["phase"]).capitalize(),
			int(sim.active_trip["days_remaining"]),
		]
		plan_trip_btn.disabled = true

	unlock_smoker_btn.disabled = sim.smoker_unlocked or sim.money < 140.0
	unlock_smoker_btn.text = "Smoker Unlocked" if sim.smoker_unlocked else "Unlock Smoker ($140)"
	upgrade_cold_btn.disabled = sim.cold_store_level >= 2 or sim.money < 160.0
	upgrade_cold_btn.text = "Cold Store Lv.2 (3d/grade)" if sim.cold_store_level >= 2 else "Upgrade Cold Store ($160)"

	# Market demand + buyer saturation
	var m_lines: Array[String] = ["Demand trends:"]
	for sp in sim.species_db.all_species():
		var sid := str(sp["id"])
		m_lines.append("  %s: %d%%" % [sp["name"], int(round(float(sim.demand.get(sid, 1.0)) * 100.0))])
	m_lines.append("Buyer saturation:")
	for b in sim.buyers:
		var bid := str(b["id"])
		m_lines.append("  %s: %d%% price" % [b["name"], int(round(sim.get_buyer_saturation_mult(bid) * 100.0))])
	market_label.text = "\n".join(m_lines)

	# Stock list (Cold store + Smoked stock)
	for child in stock_vbox.get_children():
		child.queue_free()

	if sim.cold_store.is_empty() and sim.smoked_stock.is_empty() and sim.processing_batches.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Cold store & smoker are empty."
		stock_vbox.add_child(empty_lbl)
	else:
		for crate in sim.cold_store:
			stock_vbox.add_child(_build_stock_row(crate, false))
		for batch in sim.processing_batches:
			var lbl := Label.new()
			lbl.text = "[Smoking] %dx %s (%d day left)" % [int(batch["qty"]), str(batch["species_name"]), int(batch["days_remaining"])]
			stock_vbox.add_child(lbl)
		for stock in sim.smoked_stock:
			stock_vbox.add_child(_build_stock_row(stock, true))

	log_label.text = "\n".join(_log_lines)


func _build_stock_row(item: Dictionary, is_smoked: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if is_smoked:
		lbl.text = "[SMOKED] %dx %s (%.1f kg)" % [int(item["qty"]), str(item["species_name"]), float(item["weight_kg"])]
	else:
		lbl.text = "[Grade %s | %dd left] %dx %s" % [str(item["grade"]), int(item["days_until_spoil"]), int(item["qty"]), str(item["species_name"])]
	row.add_child(lbl)

	var item_id := int(item["id"])
	for b in sim.buyers:
		var bid := str(b["id"])
		var q := sim.quote_sale(item_id, bid, is_smoked)
		var btn := Button.new()
		if bool(q.get("ok", false)):
			btn.text = "%s ($%.0f)" % [bid.capitalize(), float(q["net"])]
			btn.pressed.connect(func() -> void:
				sim.sell_item(item_id, bid, is_smoked)
				_refresh_ui()
			)
		else:
			btn.text = "%s (locked)" % bid.capitalize()
			btn.disabled = true
		row.add_child(btn)

	if not is_smoked and sim.smoker_unlocked:
		var sbtn := Button.new()
		sbtn.text = "Smoke ($4)"
		sbtn.disabled = sim.money < 4.0
		sbtn.pressed.connect(func() -> void:
			sim.start_smoking(item_id)
			_refresh_ui()
		)
		row.add_child(sbtn)

	return row
