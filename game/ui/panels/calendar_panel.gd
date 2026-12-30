class_name CalendarPanel
extends HudPanel
## The wall calendar (#291, #295): one season a page with 30 days, what happens on
## the chosen day in a slip below, and the season goal on a taped note on top.

const COLUMNS := 6
const SEASON_COLORS: Array[Color] = [Color("#4F7A46"), Color("#A9741A"), Color("#A4501F"), Color("#3F6A85")]

var _page: int = -1 # season number on show, -1 follows today
var _picked: int = -1 # day number on the slip, -1 follows today
var _header: PanelContainer


func _init() -> void:
	panel_id = "calendar"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	var parts := use_object_shell("paper", "", {"title_dark": false})
	_header = parts["header"] as PanelContainer
	content.add_theme_constant_override("separation", 8)


func get_title() -> String:
	return "Calendar"


func open() -> void:
	_page = -1
	_picked = -1
	super.open()


func _state_signature() -> String:
	return "%d|%d|%d|%s|%s|%s" % [_page, _picked, SimAgenda.today(sim), str(SimAgenda.items(sim, _first_day(), _first_day() + SimCalendar.DAYS_PER_SEASON - 1)), str(sim.ambitions.get_current()), panel_locale()]


func _shown_page() -> int:
	return _page if _page >= 0 else SimAmbitions.season_number(sim)


func _first_day() -> int:
	return _shown_page() * SimCalendar.DAYS_PER_SEASON


func turn_page(by: int) -> void:
	_page = maxi(0, _shown_page() + by)
	_picked = -1 if _page == SimAmbitions.season_number(sim) else _first_day()
	refresh()


func pick_day(day: int) -> void:
	_picked = day
	refresh()


func _build(_box: VBoxContainer) -> void:
	var season := _shown_page() % 4
	var head := StyleBoxFlat.new()
	head.bg_color = SEASON_COLORS[season]
	head.set_corner_radius_all(4)
	head.content_margin_left = 16.0
	head.content_margin_right = 12.0
	head.content_margin_top = 8.0
	head.content_margin_bottom = 8.0
	_header.add_theme_stylebox_override("panel", head)
	content.add_child(_season_row(season))
	content.add_child(_grid())
	content.add_child(_slip())
	content.add_child(_goal())


func _season_row(season: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var back := _page_button("chevron_left", "Season before", -1)
	back.name = "CalendarBack"
	back.disabled = _shown_page() == 0
	row.add_child(back)
	var name_lbl := PaperKit.title(Loc.f("%s, Year %d", [SimCalendar.SEASONS[season].capitalize(), _shown_page() / 4 + 1]), 20)
	name_lbl.name = "CalendarSeason"
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_lbl)
	var next := _page_button("chevron_right", "Season after", 1)
	next.name = "CalendarNext"
	next.disabled = _shown_page() >= SimAmbitions.season_number(sim) + 3
	row.add_child(next)
	return row


func _page_button(icon: String, tip: String, by: int) -> Button:
	var btn := Button.new()
	btn.theme_type_variation = &"HarborButton"
	btn.icon = HudIcons.get_icon(icon, HarborKit.INK_DARK)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.custom_minimum_size = Vector2(40, 32)
	btn.tooltip_text = tip
	btn.pressed.connect(turn_page.bind(by))
	return btn


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.name = "CalendarGrid"
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	var first := _first_day()
	var now := SimAgenda.today(sim)
	var by_day: Dictionary = {}
	for it in SimAgenda.items(sim, first, first + SimCalendar.DAYS_PER_SEASON - 1):
		if str(it["kind"]) != "season":
			(by_day.get_or_add(int(it["day"]), []) as Array).append(it)
	for i in SimCalendar.DAYS_PER_SEASON:
		var cell := DayCell.new()
		cell.name = "Day_%d" % (i + 1)
		cell.day = i + 1
		cell.is_today = first + i == now
		cell.is_past = first + i < now
		cell.chosen = first + i == _picked_day()
		var names := PackedStringArray()
		for it: Dictionary in by_day.get(first + i, []) as Array:
			cell.icons.append(str(it["icon"]))
			cell.big = cell.big or str(it["kind"]) in ["festival", "vote"]
			names.append(Loc.t(str(it["title"])))
		cell.tooltip_text = "\n".join(names)
		cell.pressed.connect(pick_day.bind(first + i))
		grid.add_child(cell)
	return grid


func _picked_day() -> int:
	return _picked if _picked >= 0 else SimAgenda.today(sim)


## What happens on the chosen day, or what comes next when it is empty.
func _slip() -> Control:
	var slip := PaperKit.note(PaperKit.NOTE_BLUE, 1, Vector2(13, 9), 0.0)
	slip.name = "CalendarSlip"
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	slip.add_child(col)
	var day := _picked_day()
	var now := SimAgenda.today(sim)
	var date := SimAgenda.date_of(day)
	var when := "Today" if day == now else ("Tomorrow" if day == now + 1 else (Loc.f("In %d days", day - now) if day > now else Loc.f("%d days ago", now - day)))
	col.add_child(PaperKit.heading(Loc.f("%s Day %d", [SimCalendar.SEASONS[date[1]].capitalize(), date[2]]), when))
	var list := SimAgenda.items(sim, day, day)
	for it in list:
		col.add_child(_item_row(it))
	if list.is_empty():
		var next := SimAgenda.next_festival(sim)
		var line := "Nothing planned for this day."
		if not next.is_empty() and day == now:
			line = Loc.f("Nothing planned today. %s is in %d days.", [str(next["title"]), int(next["in_days"])])
		col.add_child(PaperKit.hand(line, 20, HarborKit.INK_DARK, true))
	return slip


func _item_row(it: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var icon := ChoiceCard.icon_rect(str(it["icon"]), 18.0)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(PaperKit.bold(str(it["title"]), 14))
	if str(it["text"]) != "":
		words.add_child(PaperKit.body(str(it["text"]), 12, HarborKit.INK_DARK, true))
	if str(it["panel"]) != "":
		var go := Button.new()
		go.text = "Show"
		go.theme_type_variation = &"HarborButton"
		go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		go.pressed.connect(func() -> void: hud.visit_panel(str(it["panel"])))
		row.add_child(go)
	return row


# --- The season goal ---

func _goal() -> Control:
	var box := VBoxContainer.new()
	box.name = "SeasonGoal"
	box.add_theme_constant_override("separation", 4)
	var goal := sim.ambitions.get_current()
	box.add_child(PaperKit.heading("Season goal", "" if goal.is_empty() else str(goal["name"])))
	if goal.is_empty():
		var btn := Button.new()
		btn.name = "ChooseGoal"
		btn.text = "Choose a goal"
		btn.theme_type_variation = &"HarborMainButton"
		btn.custom_minimum_size.y = 38
		btn.pressed.connect(func() -> void: hud.get_modal().show_season_goals())
		box.add_child(btn)
		return box
	box.add_child(goal_row(goal))
	return box


## "Land 24 fish by hand", its bar and the three medals.
static func goal_row(goal: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 4)
	row.add_child(words)
	var line := HBoxContainer.new()
	words.add_child(line)
	var what := PaperKit.body(str(goal["label"]), 14)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(what)
	line.add_child(PaperKit.bold(Loc.f("%s of %s", [Money.digits(float(goal["current"])), Money.digits(float(goal["target"]))]), 14))
	words.add_child(PaperKit.progress(float(goal["current"]), float(goal["target"])))
	for i in 3:
		var medal := Medal.new()
		medal.step = i
		medal.earned = i < int(goal["reached"])
		medal.tooltip_text = Loc.f("%s: %s", [SimAmbitions.MEDALS[i], Money.digits(float((goal["steps"] as Array)[i]))])
		row.add_child(medal)
	return row


## One day on the page: its number, up to three icons, a pencil cross when it is
## over and a pen ring around today.
class DayCell extends Button:
	var day: int = 1
	var icons: Array[String] = []
	var is_today: bool = false
	var is_past: bool = false
	var chosen: bool = false
	var big: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(76, 42)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _ready() -> void:
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("#F5DFA8") if big else (Color("#FFFDF4") if state == "normal" else Color("#F3E6C6"))
			sb.border_color = HarborKit.INK_DARK if chosen else Color("#C9BC9A")
			sb.set_border_width_all(2 if chosen else 1)
			sb.set_corner_radius_all(4)
			add_theme_stylebox_override(state, sb)

	func _draw() -> void:
		var font := HarborKit.font_heading()
		var ink := HarborKit.INK_MUTED_DARK if is_past else HarborKit.INK_DARK
		draw_string(font, Vector2(8, 18), str(day), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
		if is_today:
			draw_arc(Vector2(14.0 if day > 9 else 12.0, 13.0), 12.0, 0.2, TAU + 0.05, 28, HarborKit.ORANGE_MAIN, 2.0, true)
		var shown := mini(icons.size(), 3)
		for i in shown:
			var tex := HudIcons.get_icon(icons[i], HarborKit.INK_DARK)
			var px := 24.0 if big and i == 0 else 18.0
			draw_texture_rect(tex, Rect2(Vector2(size.x - 6.0 - px - i * 21.0, size.y - 5.0 - px), Vector2(px, px)), false, Color(1, 1, 1, 0.45 if is_past else 1.0))
		if is_past:
			draw_line(Vector2(6, size.y - 6), Vector2(24, size.y - 18), Color(0.29, 0.34, 0.35, 0.5), 1.5, true)
			draw_line(Vector2(6, size.y - 18), Vector2(24, size.y - 6), Color(0.29, 0.34, 0.35, 0.5), 1.5, true)


## A round medal on a short ribbon; only its outline until it is earned.
class Medal extends Control:
	const METALS: Array[Color] = [Color("#B8743C"), Color("#A9B4BA"), Color("#E0AE3A")]
	var step: int = 0
	var earned: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(28, 38)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		var mid := Vector2(size.x * 0.5, size.y - 13.0)
		var ribbon := Color("#2F6F86") if earned else Color("#C9BC9A")
		draw_colored_polygon(PackedVector2Array([Vector2(mid.x - 9, 1), Vector2(mid.x - 2, 1), Vector2(mid.x + 4, mid.y - 6), Vector2(mid.x - 3, mid.y - 6)]), ribbon)
		draw_colored_polygon(PackedVector2Array([Vector2(mid.x + 9, 1), Vector2(mid.x + 2, 1), Vector2(mid.x - 4, mid.y - 6), Vector2(mid.x + 3, mid.y - 6)]), ribbon.darkened(0.15))
		draw_circle(mid, 11.0, METALS[step] if earned else Color("#EFE7D0"), true, -1.0, true)
		draw_arc(mid, 11.0, 0.0, TAU, 28, METALS[step].darkened(0.3) if earned else Color("#A79C7E"), 1.5, true)
		var txt := str(step + 1)
		var font := HarborKit.font_heading()
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(font, mid + Vector2(-w * 0.5, 4.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HarborKit.INK_DARK if earned else Color("#8A8168"))
