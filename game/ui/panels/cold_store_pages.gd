class_name ColdStorePages
extends RefCounted
## The Cold Store side of the market chalkboard, one tab per job: the fresh
## crates and when they get worse, the Smokehouse, bait and the Cannery. Each
## page opens with what the job is for, and has at most one orange button.

const TABS: Array[String] = ["stock", "smoke", "bait", "cans"]
const PER_PAGE := 4
const ROWS := 3
const MAX_LEVEL := 2
const WARN := Color("#F9A391")
const WARN_CB := Color("#F5BE58")
const FRESH := Color("#2F8F62")
const AGING := Color("#C88A2E")

var panel: MarketPanel
var _page: int = 0
var _smoke_id: int = 0
var _can_ids: Array[int] = []
## "How it works" covers the fresh page until the player is done reading.
var _lesson: bool = false

var _sim: HarborSim:
	get: return panel.sim
var _hud: HarborHUD:
	get: return panel.hud


func _init(p_panel: MarketPanel) -> void:
	panel = p_panel


func signature() -> String:
	return "%d|%d|%s|%s|%s" % [_page, _smoke_id, str(_can_ids), str(_lesson), str(_sim.inventory.is_heat_spoiling())]


func forget() -> void:
	_page = 0
	_lesson = false


func has_cannery() -> bool:
	return _sim.is_home_view() and _sim.layout.has_building("cannery")


func tabs() -> Array:
	var out := [
		["stock", _tab_text("Fresh fish", _sim.cold_store.size())],
		["smoke", _tab_text("Smokehouse", _sim.processing_batches.size() + _sim.smoked_stock.size())],
		["bait", "Bait"],
	]
	if has_cannery():
		out.append(["cans", "Tins"])
	return out


func _tab_text(label: String, count: int) -> String:
	return Loc.f("%s (%d)", [label, count]) if count > 0 else label


func build(tab: String, box: VBoxContainer, bar: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 4 if tab in ["smoke", "cans"] else 8)
	match tab:
		"smoke":
			_build_smoke(box, bar)
		"bait":
			_build_bait(box)
		"cans":
			_build_cans(box, bar)
		_:
			if _lesson:
				_build_lesson(box, bar)
			else:
				_build_fresh(box, bar)


# ----------------------------------------------------------------- fresh ----

func _build_fresh(box: VBoxContainer, bar: VBoxContainer) -> void:
	var interval := _sim.inventory.get_spoil_interval_days()
	_explain(box, "Fresh fish get worse while they wait.", Loc.f("Each crate drops one grade every %d days. Sell it, or smoke it to stop that.", interval))
	if _sim.inventory.is_heat_spoiling():
		_warning(box, "Heatwave: today fish get worse twice as fast.")
	var crates := _sim.cold_store
	if crates.is_empty():
		_empty(box, "Empty. Land a catch to fill it.")
	else:
		_shelf(box, crates, "StockCrate", func(crate: Dictionary) -> Control:
			var col := VBoxContainer.new()
			col.add_theme_constant_override("separation", 4)
			col.add_child(_crate(crate, _weight_text(crate), false, Callable(), _aging_footer(crate)))
			_add_crate_actions(col, crate)
			return col)

	_rule(box)
	var row := _row(box, 12)
	var level := _sim.cold_store_level
	var about := VBoxContainer.new()
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	about.add_theme_constant_override("separation", 0)
	about.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(about)
	about.add_child(HarborKit.make_label(Loc.f("Cold Store, level %d of %d", [level, MAX_LEVEL]), HarborKit.font_hand(), 20, HarborKit.CHALK_CREAM))
	var other := _sim.inventory.get_spoil_interval_days(1 if level >= MAX_LEVEL else MAX_LEVEL)
	var compare := Loc.f("Keeps each grade %d days. Level 1 kept it %d.", [interval, other]) if level >= MAX_LEVEL else Loc.f("Keeps each grade %d days. Level 2 keeps it %d.", [interval, other])
	about.add_child(_muted(compare))
	var how := _button("ColdStoreLesson", "How it works")
	how.pressed.connect(func() -> void: _show_lesson(true))
	row.add_child(how)

	if not crates.is_empty():
		var sell := _main_bar(bar, _tonight_text(crates), "SellAtMarketBtn", "Sell at the market")
		sell.pressed.connect(func() -> void: panel.set_tab("market"))


func _show_lesson(on: bool) -> void:
	_lesson = on
	panel.refresh()


## Four pictures of what can happen to a crate.
func _build_lesson(box: VBoxContainer, bar: VBoxContainer) -> void:
	var interval := _sim.inventory.get_spoil_interval_days()
	var chain := _row(null, 4)
	for grade: String in SimMarket.GRADE_ORDER:
		chain.add_child(_grade_chip(grade))
		chain.add_child(_icon("arrow_right", HarborKit.INK_DARK, 12))
	chain.add_child(HarborKit.make_label("thrown out", HarborKit.font_heading(), 14, HarborKit.WARN_RED))
	_lesson_step(box, "1. Fish get worse", Loc.f("Every %d days a crate drops one grade, and a lower grade sells for less. After grade D it is thrown out.", interval), chain)
	_lesson_step(box, "2. Sell them while the grade is high", "The Market tab shows who pays most today.", null)
	_lesson_step(box, "3. Or smoke them", Loc.f("%s and one night. Smoked fish never gets worse and has one price for every grade, so grade C and D gain the most.", Money.text(SimInventory.SMOKING_FEE)), null)
	_lesson_step(box, "4. Make bait from the rest", "Grade D becomes cut bait, small hand-caught fish become live bait.", null)
	var done := _main_bar(bar, "", "LessonDoneBtn", "Got it")
	done.pressed.connect(func() -> void: _show_lesson(false))


func _lesson_step(box: VBoxContainer, title: String, text: String, picture: Control) -> void:
	var col := _paper(box)
	col.add_child(HarborKit.make_label(title, HarborKit.font_heading(), 16, HarborKit.INK_DARK))
	if picture != null:
		col.add_child(picture)
	col.add_child(HarborKit.make_label(text, HarborKit.font_body(), 14, HarborKit.INK_DARK, true))


## One button, for what helps this crate most. The other tabs do the rest.
func _add_crate_actions(col: VBoxContainer, crate: Dictionary) -> void:
	var cid := int(crate["id"])
	var bait := _sim.layout.bait_station_unlocked and (can_cut(crate, _sim) or can_live(crate))
	var gain := _sim.market.appraise(crate, true) - _sim.market.appraise(crate) - SimInventory.SMOKING_FEE
	if bait and (gain <= 0.0 or not _sim.smoker_unlocked):
		col.add_child(_bait_button(crate, not can_cut(crate, _sim)))
	elif _sim.smoker_unlocked:
		var smoke := _button("SmokeCrate_%d" % cid, Loc.f("Smoke, %s", Money.text(SimInventory.SMOKING_FEE)))
		smoke.disabled = _sim.money < SimInventory.SMOKING_FEE
		smoke.tooltip_text = Loc.f("Need %s.", Money.text(SimInventory.SMOKING_FEE)) if smoke.disabled else "Smoke this crate so it never gets worse."
		smoke.pressed.connect(func() -> void: _smoke(cid))
		col.add_child(smoke)


func _bait_button(crate: Dictionary, live: bool) -> Button:
	var cid := int(crate["id"])
	var btn := _button("%s_%d" % ["CraftLive" if live else "CraftCut", cid], "Live bait" if live else "Cut for bait")
	btn.tooltip_text = Loc.f("Turn this small hand-caught fish into %d live bait." if live else "Cut this crate into %d bait.", int(crate["qty"]))
	btn.pressed.connect(func() -> void:
		var res := _sim.tackle.craft_live_bait(cid) if live else _sim.tackle.craft_cut_bait(cid)
		var done := Loc.f("Live bait: +%d." if live else "Cut %d bait.", int(res.get("count", 0)))
		_hud.show_toast(done if bool(res.get("ok", false)) else str(res.get("reason", "Cannot craft bait")))
		_hud.refresh())
	return btn


## Under the fish: how fresh it is, what it turns into and when.
func _aging_footer(crate: Dictionary) -> Control:
	var grade := str(crate.get("grade", "D"))
	var nights := nights_left(crate, _sim)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := FreshBar.new()
	bar.left = clampf(float(crate.get("days_until_spoil", 1)) / float(maxi(1, _sim.inventory.get_spoil_interval_days())), 0.08, 1.0)
	bar.color = FRESH if nights > 1 else (HarborKit.WARN_RED if grade == "D" else AGING)
	col.add_child(bar)
	var row := _row(col, 4)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_grade_chip(grade))
	if grade == "D":
		row.add_child(HarborKit.make_label("thrown out", HarborKit.font_heading(), 12, HarborKit.WARN_RED))
	else:
		row.add_child(_icon("arrow_right", HarborKit.INK_DARK, 12))
		row.add_child(_grade_chip(SimMarket.GRADE_ORDER[SimMarket.GRADE_ORDER.find(grade) + 1]))
	var when := HarborKit.make_label(Loc.f("In %d days", nights) if nights > 1 else ("Tonight" if grade == "D" else "Tomorrow"), HarborKit.font_body(), 12, HarborKit.INK_DARK)
	when.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(when)
	return col


## What happens if the player does nothing this evening.
func _tonight_text(crates: Array[Dictionary]) -> String:
	var lost := 0
	var worse := 0
	for crate in crates:
		if nights_left(crate, _sim) <= 1:
			if str(crate.get("grade", "D")) == "D":
				lost += 1
			else:
				worse += 1
	if lost > 0:
		return "1 crate is thrown out tonight" if lost == 1 else Loc.f("%d crates are thrown out tonight", lost)
	if worse > 0:
		return "1 crate loses a grade tonight" if worse == 1 else Loc.f("%d crates lose a grade tonight", worse)
	return "Nothing gets worse tonight"


# ------------------------------------------------------------ smokehouse ----

func _build_smoke(box: VBoxContainer, bar: VBoxContainer) -> void:
	_explain(box, "Smoke a crate and it never gets worse.", Loc.f("%s and one night. Every grade sells at the same smoked price, so grade C and D gain the most.", Money.text(SimInventory.SMOKING_FEE)))
	if not _sim.smoker_unlocked:
		_empty(box, "You have no Smokehouse yet.")
		var build := _main_bar(bar, "Build it on the Harbor Board", "OpenHarborBoardSmokerBtn", Loc.f("Build Smokehouse, %s", Money.text(SimHarborLayout.SMOKER_COST)))
		build.tooltip_text = "Open the Harbor Board to build the Smokehouse."
		build.pressed.connect(func() -> void:
			_hud.visit_panel("build")
			var board := _hud.get_panel("build") as BuildPanel
			if board != null:
				board.select_plot("d"))
		return

	_header(box, "1. Pick a fresh crate")
	var crates := _sim.cold_store
	var chosen := _smoke_choice(crates)
	if chosen.is_empty():
		_empty(box, "No fresh crates. Land a catch first.")
	else:
		_smoke_id = int(chosen["id"])
		_shelf(box, crates, "SmokePick", func(crate: Dictionary) -> Control:
			return _crate(crate, Loc.f("Grade %s", str(crate.get("grade", "D"))), int(crate["id"]) == _smoke_id, func(id: Variant) -> void:
				_smoke_id = int(id)
				panel.refresh()))
	_header(box, "2. In the smoker tonight")
	if _sim.processing_batches.is_empty():
		box.add_child(_muted("Nothing. A crate takes one night."))
	_rows(box, _sim.processing_batches, func(item: Dictionary) -> String:
		var left := int(item.get("days_remaining", 1))
		return "Ready tomorrow" if left <= 1 else Loc.f("Ready in %d days", left))
	_header(box, "3. Smoked, keeps forever")
	if _sim.smoked_stock.is_empty():
		box.add_child(_muted("Nothing yet. Sell smoked fish whenever a buyer pays well."))
	_rows(box, _sim.smoked_stock, func(item: Dictionary) -> String: return _worth_text(_sim.market.appraise(item, true)))

	if chosen.is_empty():
		return
	var fresh := _sim.market.appraise(chosen)
	var smoked := _sim.market.appraise(chosen, true)
	var note := Loc.f("Fresh it sells for %s today, smoked for %s", [Money.text(fresh), Money.text(smoked)])
	if smoked - SimInventory.SMOKING_FEE <= fresh:
		note = Loc.f("%s. Sell this one fresh.", note)
	var go := _main_bar(bar, note, "SmokeChosenBtn", Loc.f("Smoke %s, %s", [item_name(chosen), Money.text(SimInventory.SMOKING_FEE)]))
	go.disabled = _sim.money < SimInventory.SMOKING_FEE
	if go.disabled:
		go.tooltip_text = Loc.f("Need %s.", Money.text(SimInventory.SMOKING_FEE))
	go.pressed.connect(func() -> void: _smoke(int(chosen["id"])))


## The crate the player picked, or else the lowest grade that gains from smoking.
func _smoke_choice(crates: Array[Dictionary]) -> Dictionary:
	var best := {}
	var best_score := -INF
	for crate in crates:
		if int(crate["id"]) == _smoke_id:
			return crate
		var gain := _sim.market.appraise(crate, true) - _sim.market.appraise(crate) - SimInventory.SMOKING_FEE
		var score := gain if gain <= 0.0 else gain + 100000.0 * (1 + SimMarket.GRADE_ORDER.find(str(crate.get("grade", "D"))))
		if score > best_score:
			best_score = score
			best = crate
	return best


func _smoke(crate_id: int) -> void:
	var r := _sim.start_smoking(crate_id)
	if not bool(r.get("ok", false)):
		_hud.show_toast(str(r.get("reason", "Cannot smoke")))
	_hud.refresh()


# ------------------------------------------------------------------ bait ----

func _build_bait(box: VBoxContainer) -> void:
	_explain(box, "Turn poor fish into bait.", "Grade D fish make cut bait. Small hand-caught fish make live bait, the best there is.")
	var counts := _row(box, 24)
	for spec: Array in [["Cut bait", _sim.tackle.bait_cut], ["Live bait", _sim.tackle.bait_live]]:
		var pair := _row(counts, 8)
		pair.add_child(HarborKit.make_label(str(int(spec[1])), HarborKit.title_font(28), 28, HarborKit.CHALK_GOLD))
		pair.add_child(HarborKit.make_label(str(spec[0]), HarborKit.font_hand(), 20, HarborKit.CHALK_CREAM))
	box.add_child(_muted("Every pot takes 1 bait. Bait hooks use it too."))
	_rule(box)
	if not _sim.layout.bait_station_unlocked:
		_empty(box, "You need a Bait Station to make bait.")
		var go := _button("BaitToNetLoft", "Open the Net Loft")
		go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		go.pressed.connect(func() -> void:
			_hud.visit_panel("netloft")
			var loft := _hud.get_panel("netloft") as NetLoftPanel
			if loft != null:
				loft.set_tab("pots"))
		box.add_child(go)
		return
	_header(box, "Fish you can use")
	var listed := 0
	for crate in _sim.cold_store:
		var cut := can_cut(crate, _sim)
		if not cut and not can_live(crate):
			continue
		listed += 1
		var row := _item_row(box, crate)
		row.add_child(_icon("arrow_right", HarborKit.CHALK_CREAM, 14))
		row.add_child(HarborKit.make_label(Loc.f("%d cut bait" if cut else "%d live bait", int(crate["qty"])), HarborKit.font_heading(), 14, HarborKit.CHALK_GOLD))
		row.add_child(_bait_button(crate, not cut))
	if listed == 0:
		box.add_child(_muted("No fish for bait in the Cold Store."))


# --------------------------------------------------------------- cannery ----

func _build_cans(box: VBoxContainer, bar: VBoxContainer) -> void:
	_explain(box, "Tins never get worse.", Loc.f("%s for up to %d crates. Every grade sells at the same price, and buyers hardly get tired of tins.", [Money.text(SimInventory.CANNING_FEE), SimInventory.CANNING_MAX_CRATES]))
	_header(box, Loc.f("1. Pick up to %d crates", SimInventory.CANNING_MAX_CRATES))
	var crates := _sim.cold_store
	_can_ids = _can_ids.filter(func(id: int) -> bool: return _sim.inventory.find_item_index(crates, id) >= 0)
	if crates.is_empty():
		_empty(box, "No fresh crates. Land a catch first.")
	else:
		_shelf(box, crates, "CanPick", func(crate: Dictionary) -> Control:
			return _crate(crate, Loc.f("Grade %s", str(crate.get("grade", "D"))), int(crate["id"]) in _can_ids, _toggle_can))
	_header(box, "2. In the cannery")
	if _sim.canning_batches.is_empty():
		box.add_child(_muted("Nothing at the moment."))
	for batch in _sim.canning_batches:
		var row := _row(box, 8)
		var n := int(batch.get("crate_count", 1))
		row.add_child(HarborKit.make_label(Loc.f("%d crate%s, %d fish", [n, "" if n == 1 else "s", int(batch.get("total_qty", 0))]), HarborKit.font_hand(), 20, HarborKit.CHALK_CREAM))
		_leader(row)
		var left := int(batch.get("days_remaining", 1))
		row.add_child(HarborKit.make_label("Ready tomorrow" if left <= 1 else Loc.f("Ready in %d days", left), HarborKit.font_heading(), 14, HarborKit.CHALK_GOLD))
	_header(box, "3. Tins, keep forever")
	if _sim.canned_stock.is_empty():
		box.add_child(_muted("None yet."))
	_rows(box, _sim.canned_stock, func(_item: Dictionary) -> String: return "For sale in Market")

	if crates.is_empty():
		return
	var count := _can_ids.size()
	var go := _main_bar(bar, "One price for a batch, so fill it up", "CanBatchBtn", Loc.f("Can %d crate%s, %s", [count, "" if count == 1 else "s", Money.text(SimInventory.CANNING_FEE)]) if count > 0 else "Pick a crate")
	go.disabled = count == 0 or _sim.money < SimInventory.CANNING_FEE
	if count > 0 and go.disabled:
		go.tooltip_text = Loc.f("Need %s.", Money.text(SimInventory.CANNING_FEE))
	go.pressed.connect(func() -> void:
		var r := _sim.start_canning(_can_ids)
		_hud.show_toast(Loc.f("Canning %d crate%s", [count, "" if count == 1 else "s"]) if bool(r.get("ok", false)) else str(r.get("reason", "Cannot can")))
		_hud.refresh())


func _toggle_can(id: Variant) -> void:
	if int(id) in _can_ids:
		_can_ids.erase(int(id))
	elif _can_ids.size() < SimInventory.CANNING_MAX_CRATES:
		_can_ids.append(int(id))
	else:
		_hud.show_toast(Loc.f("A canning batch holds at most %d crates.", SimInventory.CANNING_MAX_CRATES))
	panel.refresh()


# ----------------------------------------------------------------- facts ----

static func can_cut(crate: Dictionary, p_sim: HarborSim) -> bool:
	return str(crate.get("grade", "")) == "D" or bool(p_sim.species_db.get_by_id(str(crate.get("species_id", ""))).get("bycatch", false))


static func can_live(crate: Dictionary) -> bool:
	return bool(crate.get("hand_caught", false)) and float(crate.get("weight_kg", 0.0)) / float(maxi(1, int(crate.get("qty", 1)))) <= 0.6


## Nights until this crate drops a grade, counting a heatwave.
static func nights_left(crate: Dictionary, p_sim: HarborSim) -> int:
	return maxi(1, ceili(float(crate.get("days_until_spoil", 1)) / (2.0 if p_sim.inventory.is_heat_spoiling() else 1.0)))


## What the coming night does to a crate: D is thrown out, the rest lose a grade.
static func last_day_text(grade: String, days_left: int) -> String:
	if grade != "D":
		return "Loses a grade today" if days_left <= 0 else "Loses a grade tomorrow"
	return "Spoils today!" if days_left <= 0 else "Spoils tomorrow!"


## "Golden Mackerel" for a rare morph, plain species name otherwise.
static func item_name(item: Dictionary) -> String:
	return SpeciesDB.display_name(str(item.get("species_name", "Unknown fish")), str(item.get("morph", "normal")))


static func _weight_text(crate: Dictionary) -> String:
	var kg := float(crate.get("weight_kg", 0.0))
	return Loc.f("Alive, %.1f kg", kg) if bool(crate.get("alive", false)) else Loc.f("%.1f kg", kg)


static func _worth_text(price: float) -> String:
	return Loc.f("Sells for %s", Money.text(price)) if price > 0.0 else "No buyer today"


# ---------------------------------------------------------------- pieces ----

## The cream box on top of every page: what this is for, then how it goes.
func _explain(box: VBoxContainer, what: String, how: String) -> void:
	var col := _paper(box)
	col.name = "PageExplains"
	col.add_child(HarborKit.make_label(what, HarborKit.font_heading(), 16, HarborKit.INK_DARK, true))
	col.add_child(HarborKit.make_label(how, HarborKit.font_body(), 14, HarborKit.INK_DARK, true))


func _paper(box: VBoxContainer) -> VBoxContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = HarborKit.PAPER_BG
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 8.0
	card.add_theme_stylebox_override("panel", sb)
	box.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)
	return col


## Four crates at a time, with arrows when there are more.
func _shelf(box: VBoxContainer, crates: Array[Dictionary], prefix: String, make: Callable) -> void:
	var pages := ceili(float(crates.size()) / float(PER_PAGE))
	_page = clampi(_page, 0, pages - 1)
	var shelf := _row(box, 6)
	shelf.name = prefix + "Shelf"
	for i in range(_page * PER_PAGE, (_page + 1) * PER_PAGE):
		var cell: Control = make.call(crates[i]) as Control if i < crates.size() else Control.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size.x = 98.0
		shelf.add_child(cell)
	if pages < 2:
		return
	var pager := _row(box, 12)
	pager.name = prefix + "Pager"
	pager.alignment = BoxContainer.ALIGNMENT_CENTER
	pager.add_child(_page_button(prefix + "Prev", -1, pages))
	pager.add_child(HarborKit.make_label(Loc.f("%d to %d of %d crates", [_page * PER_PAGE + 1, mini((_page + 1) * PER_PAGE, crates.size()), crates.size()]), HarborKit.font_heading(), 14, HarborKit.CHALK_CREAM))
	pager.add_child(_page_button(prefix + "Next", 1, pages))


func _page_button(node_name: String, step: int, pages: int) -> Button:
	var btn := _button(node_name, "")
	btn.icon = HudIcons.get_icon("chevron_left" if step < 0 else "chevron_right", HarborKit.INK_DARK)
	btn.add_theme_constant_override("icon_max_width", 12)
	btn.tooltip_text = "Previous crates" if step < 0 else "Next crates"
	btn.disabled = _page + step < 0 or _page + step >= pages
	btn.pressed.connect(func() -> void:
		_page += step
		panel.refresh())
	return btn


func _crate(crate: Dictionary, meta: String, selected: bool, on_select: Callable, footer: Control = null) -> Control:
	var shown := crate.duplicate(true)
	shown["species_name"] = item_name(crate)
	var opts := {"width": 98.0, "fish_height": 34.0, "selectable": on_select.is_valid(), "colorblind": _colorblind(), "hide_days": true, "meta": meta}
	if footer != null:
		opts["footer"] = footer
	return HarborKit.make_fish_crate(shown, selected, on_select, opts)


func _rows(box: VBoxContainer, items: Array[Dictionary], right: Callable) -> void:
	for i in mini(items.size(), ROWS):
		var row := _item_row(box, items[i])
		row.add_child(HarborKit.make_label(str(right.call(items[i])), HarborKit.font_heading(), 14, HarborKit.CHALK_GOLD))
	if items.size() > ROWS:
		box.add_child(_muted(Loc.f("And %d more", items.size() - ROWS)))


func _item_row(box: VBoxContainer, item: Dictionary) -> HBoxContainer:
	var row := _row(box, 8)
	var path := "res://assets/fish/%s.png" % str(item.get("species_id", ""))
	row.add_child(HarborKit.make_picture((load(path) as Texture2D) if ResourceLoader.exists(path) else HudIcons.get_icon("fish", HarborKit.CHALK_CREAM), Vector2(32, 24)))
	row.add_child(HarborKit.make_label(Loc.f("%dx %s", [int(item.get("qty", 1)), item_name(item)]), HarborKit.font_hand(), 20, HarborKit.CHALK_CREAM))
	_leader(row)
	return row


func _leader(row: HBoxContainer) -> void:
	var dots := HarborKit.make_dotted_leader(Color(HarborKit.CHALK_MUTED, 0.55), 1.1, 6.0)
	dots.custom_minimum_size = Vector2(12, 12)
	row.add_child(dots)


func _header(box: VBoxContainer, text: String) -> void:
	box.add_child(HarborKit.make_label(text, HarborKit.font_hand(), 20, HarborKit.CHALK_CREAM))


func _rule(box: VBoxContainer) -> void:
	box.add_child(HarborKit.make_dashed_divider(Color(HarborKit.CHALK_MUTED, 0.55), 6.0, 4.0))


func _muted(text: String) -> Label:
	return HarborKit.make_label(text, HarborKit.font_body(), 14, HarborKit.CHALK_MUTED, true)


func _warning(box: VBoxContainer, text: String) -> void:
	var color := WARN_CB if _colorblind() else WARN
	var row := _row(box, 6)
	row.add_child(_icon("alert", color, 14))
	var lbl := HarborKit.make_label(text, HarborKit.font_heading(), 14, color, true)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)


func _empty(box: VBoxContainer, text: String) -> void:
	var row := _row(box, 6)
	for _i in PER_PAGE:
		var slot := DashedCrateSlot.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.custom_minimum_size = Vector2(36.0, 56.0)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)
	box.add_child(_muted(text))


func _main_bar(bar: VBoxContainer, note: String, node_name: String, text: String) -> Button:
	bar.visible = true
	_rule(bar)
	var row := _row(bar, 12)
	var lbl := _muted(note)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)
	var btn := Button.new()
	btn.name = node_name
	btn.text = text
	btn.theme_type_variation = &"HarborMainButton"
	btn.custom_minimum_size = Vector2(150, 40)
	row.add_child(btn)
	return btn


func _button(node_name: String, text: String) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = text
	btn.theme_type_variation = &"HarborButton"
	btn.add_theme_font_size_override("font_size", 12)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	HarborKit.compact_button(btn, 8.0, 4.0, 6.0)
	return btn


func _grade_chip(grade: String) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = (MarketPanel.GRADE_COLORS.get(grade, HarborKit.INK_DARK) as Color).darkened(0.12)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	chip.add_theme_stylebox_override("panel", sb)
	chip.add_child(HarborKit.make_label(grade, HarborKit.font_heading(), 14, Color.WHITE))
	return chip


func _icon(icon_name: String, color: Color, px: int) -> TextureRect:
	var rect := HarborKit.make_picture(HudIcons.get_icon(icon_name, color), Vector2(px, px))
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rect


func _row(parent: Node, gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if parent != null:
		parent.add_child(row)
	return row


func _colorblind() -> bool:
	return panel.panel_colorblind()


## How much of its time in this grade a crate has left.
class FreshBar extends Control:
	var left: float = 1.0
	var color: Color = Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(0, 8)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(0, 1, size.x, 6), Color(0.78, 0.74, 0.65))
		draw_rect(Rect2(0, 1, size.x * left, 6), color)


## A dashed chalk outline where a crate could stand.
class DashedCrateSlot extends Control:
	const STROKE := Color(0.71, 0.77, 0.75, 0.45)

	func _draw() -> void:
		var r := Rect2(Vector2(1.5, 1.5), size - Vector2(3.0, 3.0))
		if r.size.x <= 4.0 or r.size.y <= 4.0:
			return
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			draw_dashed_line(corners[i], corners[(i + 1) % 4], STROKE, 1.5, 6.0, true, true)
