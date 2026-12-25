class_name SaveSlotPicker
extends VBoxContainer
## The save slots, the same everywhere: main menu, harbor menu and top bar.
## One look and one rule: writing to a slot that holds a harbor asks first,
## inside that slot's card, and nothing is replaced without a yes.

enum Mode {
	CHOOSE, ## Pick a slot for later; the host then calls request_write().
	LOAD, ## Pick a save to open.
	MANAGE, ## Save and load buttons on every card.
}

## The player may write here: the slot is empty, or they agreed to replace it.
signal write_confirmed(slot: String)
signal load_confirmed(slot: String, path: String)
## A card is asking, so the host's own button steps back.
signal asking_changed(asking: bool)

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const LEGACY := "legacy"
const MONTHS: Array[String] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const CARD_BG := Color(0.992, 0.978, 0.945)
const CARD_EDGE := Color(0.84, 0.77, 0.65)

var mode: Mode = Mode.MANAGE
## The slot this harbor is played in; it gets the "Current" badge.
var current_slot: String = ""
var selected: String = ""
## What replacing a harbor means where this picker is used.
var replace_note: String = "That harbor is gone for good."
## Returns true when loading would throw away progress. Then loading asks too.
var loses_progress: Callable = Callable()

var _infos: Array[Dictionary] = []
var _asking: String = ""
var _asking_load: bool = false
var _fresh: String = "" # just saved


func _init(p_mode: Mode = Mode.MANAGE) -> void:
	mode = p_mode
	name = "SaveSlotPicker"
	add_theme_constant_override("separation", 6)


func _ready() -> void:
	reload()


## Reads the save files again.
func reload() -> void:
	_infos.clear()
	for slot in SaveGame.all_slots():
		if slot == SaveGame.AUTOSAVE_SLOT and mode == Mode.CHOOSE:
			continue # the game writes that one itself
		var info := SaveGame.slot_info(slot)
		info["damaged"] = not bool(info["exists"]) and FileAccess.file_exists(str(info["path"]))
		_infos.append(info)
	if mode == Mode.LOAD and SaveGame.latest_save_path() == SaveGame.legacy_v1_path:
		_infos.append({"slot": LEGACY, "label": "Old version", "exists": true, "damaged": false, "path": SaveGame.legacy_v1_path, "player_name": "Earlier harbor"})
	refresh()


## Redraws the cards. Keyboard focus and an open question stay where they are.
func refresh() -> void:
	var focus_name := ""
	var owner_ctrl := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if owner_ctrl != null and is_ancestor_of(owner_ctrl):
		focus_name = str(owner_ctrl.name)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	for info in _infos:
		_add_card(info)
	if focus_name != "":
		_focus(focus_name)


func info_of(slot: String) -> Dictionary:
	for info in _infos:
		if str(info["slot"]) == slot:
			return info
	return {}


func is_occupied(slot: String) -> bool:
	var info := info_of(slot)
	return bool(info.get("exists", false)) or bool(info.get("damaged", false))


func select(slot: String) -> void:
	selected = slot
	refresh()


## The one way to write a slot: an empty one at once, any other after a yes.
func request_write(slot: String) -> void:
	if is_occupied(slot):
		_ask(slot, false)
	else:
		write_confirmed.emit(slot)


func request_load(slot: String) -> void:
	if loses_progress.is_valid() and bool(loses_progress.call()):
		_ask(slot, true)
	else:
		load_confirmed.emit(slot, str(info_of(slot)["path"]))


func is_asking() -> bool:
	return _asking != ""


## Takes the question back. False when there was none.
func cancel_ask() -> bool:
	if _asking == "":
		return false
	var slot := _asking
	var back := "SlotPick_" + slot if mode != Mode.MANAGE else ("SlotLoad_" if _asking_load else "SlotSave_") + slot
	_end_ask()
	_focus(back)
	return true


## Shows a check on the slot that was just written.
func mark_saved(slot: String) -> void:
	_fresh = slot
	current_slot = slot
	reload()
	_focus("SlotSave_" + slot)


## Focus for keyboard play: the selected or current card, else the first usable one.
func focus_first() -> void:
	for slot: String in [selected, current_slot]:
		if slot != "" and (_focus("SlotPick_" + slot) or _focus("SlotSave_" + slot)):
			return
	for b in find_children("Slot*", "Button", true, false):
		if not (b as Button).disabled:
			(b as Button).grab_focus()
			return


## "Today, 14:05", "22 Dec, 14:05" or "3 Mar 2025, 09:30", in local time.
static func local_time_text(saved_at: int, now: int = -1) -> String:
	if saved_at <= 0:
		return ""
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var t := Time.get_datetime_dict_from_unix_time(saved_at + bias)
	var today := Time.get_datetime_dict_from_unix_time((now if now >= 0 else int(Time.get_unix_time_from_system())) + bias)
	var day := Loc.f("%d %s", [int(t["day"]), MONTHS[int(t["month"]) - 1]])
	if t["year"] != today["year"]:
		day += " %d" % int(t["year"])
	elif t["month"] == today["month"] and t["day"] == today["day"]:
		day = "Today"
	return Loc.f("%s, %02d:%02d", [day, int(t["hour"]), int(t["minute"])])


func _ask(slot: String, loading: bool) -> void:
	_asking = slot
	_asking_load = loading
	refresh()
	asking_changed.emit(true)
	_focus("SlotKeep") # the safe answer


func _end_ask() -> void:
	_asking = ""
	refresh()
	asking_changed.emit(false)


func _focus(node_name: String) -> bool:
	var c := find_child(node_name, true, false) as Control
	if c == null or not c.is_visible_in_tree() or (c is Button and (c as Button).disabled):
		return false
	c.grab_focus()
	return true


# --- Cards ---

func _add_card(info: Dictionary) -> void:
	var slot := str(info["slot"])
	var card := PanelContainer.new()
	card.name = "Slot_%s" % slot
	add_child(card)
	if _asking == slot:
		card.add_theme_stylebox_override("panel", _card_style(CARD_BG, HarborHUD.ACCENT_ORANGE, true))
		_fill_question(card, info)
		return
	var lit := slot == (selected if mode == Mode.CHOOSE else current_slot)
	if mode == Mode.MANAGE:
		card.add_theme_stylebox_override("panel", _card_style(CARD_BG, HarborHUD.ACCENT_ORANGE if lit else CARD_EDGE, true))
		_fill_facts(card, info, lit)
		return
	# The whole card is one button; its content lets the mouse through.
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var hit := Button.new()
	hit.name = "SlotPick_%s" % slot
	hit.disabled = mode == Mode.LOAD and not bool(info["exists"])
	hit.add_theme_stylebox_override("normal", _card_style(CARD_BG, HarborHUD.ACCENT_ORANGE if lit else CARD_EDGE))
	hit.add_theme_stylebox_override("hover", _card_style(Color(1, 0.975, 0.92), HarborHUD.ACCENT_ORANGE))
	hit.add_theme_stylebox_override("pressed", _card_style(Color(0.965, 0.925, 0.845), HarborHUD.ACCENT_ORANGE))
	hit.add_theme_stylebox_override("disabled", _card_style(Color(0.95, 0.93, 0.89), Color(0.86, 0.81, 0.72)))
	hit.pressed.connect(func() -> void:
		if mode == Mode.CHOOSE:
			select(slot)
		else:
			request_load(slot)
	)
	card.add_child(hit)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: Array in [["margin_left", 10], ["margin_right", 12], ["margin_top", 7], ["margin_bottom", 9]]:
		pad.add_theme_constant_override(side[0], side[1])
	card.add_child(pad)
	_fill_facts(pad, info, lit)


func _fill_facts(parent: Control, info: Dictionary, lit: bool) -> void:
	var slot := str(info["slot"])
	var exists := bool(info["exists"])
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	row.add_child(_badge(slot, exists))

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)

	var top := _line(col)
	var who := str(info.get("player_name", "")) if exists else ("Unreadable save" if bool(info["damaged"]) else "Empty")
	who = who if exists and slot != LEGACY else Loc.t(who)
	var who_lbl := _text(top, who, 14, HudIcons.INK if exists else HarborHUD.INK_MUTED, true)
	who_lbl.name = "SlotName"
	who_lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # a name the player typed
	who_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who_lbl.clip_text = true
	who_lbl.custom_minimum_size.x = minf(HEADING_FONT.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 2.0, 120.0)
	_text(top, str(info["label"]), 11, HarborHUD.INK_MUTED)
	if slot == current_slot and slot != "":
		top.add_child(_pill("Current", HarborHUD.ACCENT_ORANGE))
	_gap(top)
	if exists and info.has("money"):
		var coin := _icon("coin", 13)
		top.add_child(coin)
		_text(top, Money.short(float(info["money"])), 13, HudIcons.INK, true)

	var low := _line(col)
	var line := str(info.get("date", ""))
	if bool(info["damaged"]):
		line = "This file can't be opened."
	elif not exists:
		line = "Nothing saved here yet."
	elif line == "":
		line = "Saved by an older version."
	_text(low, line, 11, HarborHUD.INK_MUTED)
	_gap(low)
	if slot == _fresh:
		low.add_child(_icon("check", 12))
		_text(low, "Saved", 11, HarborHUD.GOOD_GREEN, true)
	else:
		_text(low, local_time_text(int(info.get("saved_at", 0))), 11, HarborHUD.INK_MUTED).name = "SlotTime"

	match mode:
		Mode.CHOOSE:
			row.add_child(_icon("check" if lit else "ring", 18))
		Mode.LOAD:
			row.add_child(_icon("chevron_right", 13, HarborHUD.ACCENT_ORANGE if exists else Color(0.70, 0.66, 0.58)))
		Mode.MANAGE:
			var acts := HBoxContainer.new()
			acts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			acts.add_theme_constant_override("separation", 4)
			row.add_child(acts)
			if slot != SaveGame.AUTOSAVE_SLOT:
				_card_button(acts, "SlotSave_" + slot, "Save", func() -> void: request_write(slot))
			var load_btn := _card_button(acts, "SlotLoad_" + slot, "Load", func() -> void: request_load(slot))
			load_btn.disabled = not exists
			if load_btn.disabled:
				load_btn.tooltip_text = "Nothing to load here."


## The same card, asking.
func _fill_question(parent: Control, info: Dictionary) -> void:
	var slot := str(info["slot"])
	var label := str(info["label"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	row.add_child(_icon("alert", 26))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var question := Loc.f("Replace %s's harbor in %s?", [str(info.get("player_name", "Skipper")), label])
	var note := Loc.f("%s, $%.0f. %s", [str(info.get("date", "")), float(info.get("money", 0.0)), replace_note])
	var yes := "Replace"
	if _asking_load:
		question = Loc.f("Load %s?", label)
		note = "What you did since your last save is lost."
		yes = "Load"
	elif bool(info["damaged"]):
		question = Loc.f("Replace the unreadable save in %s?", label)
		note = "The file can't be opened, so nothing playable is lost."
	elif slot == current_slot:
		question = Loc.f("Save over %s?", label)
		note = Loc.f("Your save from %s is replaced by today.", str(info.get("date", "earlier")))
		yes = "Save Over"
	for spec: Array in [[question, 13, HudIcons.INK, true], [note, 11, HarborHUD.INK_MUTED, false]]:
		var lbl := _text(col, spec[0], spec[1], spec[2], spec[3])
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 6)
	acts.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(acts)
	var keep := _card_button(acts, "SlotKeep", "Go Back", func() -> void: cancel_ask())
	var go := _card_button(acts, "SlotConfirm", yes, _on_yes)
	HarborHUD.style_primary(go)
	for b: Button in [keep, go]:
		b.custom_minimum_size = Vector2(92, 30)


func _on_yes() -> void:
	var slot := _asking
	var loading := _asking_load
	_end_ask()
	if loading:
		load_confirmed.emit(slot, str(info_of(slot)["path"]))
	else:
		write_confirmed.emit(slot)


# --- Pieces ---

func _badge(slot: String, exists: bool) -> Control:
	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(34, 34)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(HudIcons.TEAL, 0.16 if exists else 0.07)
	sb.set_corner_radius_all(8)
	tile.add_theme_stylebox_override("panel", sb)
	if slot in SaveGame.SLOTS:
		var num := _text(tile, slot.trim_prefix("slot_"), 17, HudIcons.TEAL if exists else HarborHUD.INK_MUTED, true)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		var ic := _icon("repeat" if slot == SaveGame.AUTOSAVE_SLOT else "book", 17, HudIcons.TEAL if exists else HarborHUD.INK_MUTED)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tile.add_child(ic)
	return tile


func _line(parent: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 6)
	parent.add_child(line)
	return line


func _gap(parent: Control) -> void:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(gap)


func _text(parent: Control, text: String, font_size: int, color: Color, heavy: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if heavy:
		lbl.add_theme_font_override("font", HEADING_FONT)
	parent.add_child(lbl)
	return lbl


func _icon(icon_name: String, px: int, tint: Color = Color(0, 0, 0, 0)) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, tint)
	ic.custom_minimum_size = Vector2(px, px)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ic


static func _pill(text: String, color: Color) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color, 0.14)
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 1.0
	pc.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HEADING_FONT)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", color)
	pc.add_child(lbl)
	return pc


func _card_button(parent: Control, node_name: String, text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(on_pressed)
	parent.add_child(b)
	return b


static func _card_style(bg: Color, edge: Color, padded: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(10)
	sb.anti_aliasing_size = 1.2
	if padded:
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 7.0
		sb.content_margin_bottom = 9.0
	return sb
