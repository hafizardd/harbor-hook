class_name HudPanel
extends PanelContainer
## Base for the HUD's management panels: a title row with a close button, a
## scrolling content box, and an open/close tween.
##
## A panel subclass sets `panel_id`, returns its title from get_title(), and
## fills the content box in _build(). The HUD routes to panels by id and
## calls refresh() when the sim changes; refresh() rebuilds the content.

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const OPEN_TIME: float = 0.16
## Every side panel; HarborHUD.DRAWER_WIDTH leaves 20 px around it.
const WIDTH := 548.0

var hud: HarborHUD
var sim: HarborSim
var panel_id: String = ""
var content: VBoxContainer
var scroll_box: ScrollContainer
var top_slot: VBoxContainer
var bottom_slot: VBoxContainer

var _title_lbl: Label
var _close_btn: Button
var _tween: Tween
var _closing: bool = false
var _uses_object_shell: bool = false


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	hud = p_hud
	sim = p_sim
	name = "%sPanel" % panel_id.capitalize().replace(" ", "")
	visible = false
	mouse_force_pass_scroll_events = false # a list at its end must not zoom the camera
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(WIDTH, 0)
	resized.connect(func() -> void: pivot_offset = size * 0.5)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	add_child(vbox)

	var hdr := HBoxContainer.new()
	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_override("font", HEADING_FONT)
	_title_lbl.add_theme_font_size_override("font_size", 20)
	hdr.add_child(_title_lbl)
	_close_btn = Button.new()
	_close_btn.icon = HudIcons.get_icon("close")
	_close_btn.tooltip_text = "Close"
	_close_btn.pressed.connect(func() -> void: hud.close_panel())
	hdr.add_child(_close_btn)
	vbox.add_child(hdr)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	vbox.add_child(scroll)
	scroll_box = scroll

	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)


func get_title() -> String:
	return panel_id.capitalize()


func get_title_label() -> Label:
	return _title_lbl


func get_close_button() -> Button:
	return _close_btn


## Opt-in hook for redesigned harbor-object panels (#226).
## Panels that do not call this keep the original parchment layout unchanged.
func use_object_shell(surface_kind: String, header_kind: String = "", opts: Dictionary = {}) -> Dictionary:
	if _uses_object_shell:
		return {"top_slot": top_slot, "bottom_slot": bottom_slot}
	_uses_object_shell = true
	var parts := HarborKit.apply_object_shell(self, surface_kind, header_kind, opts)
	top_slot = parts["top_slot"] as VBoxContainer
	bottom_slot = parts["bottom_slot"] as VBoxContainer
	return parts


func is_open() -> bool:
	return visible and not _closing


func open() -> void:
	_closing = false
	visible = true
	if scroll_box != null:
		scroll_box.scroll_vertical = 0
	refresh()
	if scroll_box != null:
		_restore_scroll.call_deferred(0)
	_kill_tween()
	if HudMotion.is_reduced(self):
		modulate.a = 1.0
		scale = Vector2.ONE
		return
	modulate.a = 0.0
	scale = Vector2(0.97, 0.97)
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 1.0, OPEN_TIME)
	_tween.tween_property(self, "scale", Vector2.ONE, OPEN_TIME)


func close(instant: bool = false) -> void:
	if not visible:
		return
	_kill_tween()
	if instant or HudMotion.is_reduced(self):
		_finish_close()
		return
	_closing = true
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_property(self, "modulate:a", 0.0, OPEN_TIME * 0.8)
	_tween.tween_callback(_finish_close)


## Rebuilds the content from the current sim state (only while open).
## Keeps the current scroll offset so a live refresh does not jump to the top.
func refresh() -> void:
	if not visible or _closing or sim == null:
		return
	var keep := 0
	if scroll_box != null:
		keep = scroll_box.scroll_vertical
	_title_lbl.text = get_title()
	# Keyboard play: the rebuild frees the focused button, so its successor takes over.
	var at := -1
	var held := get_viewport().gui_get_focus_owner()
	if held != null and held.has_focus(true) and content.is_ancestor_of(held):
		at = focus_stops(content).find(held)
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	_build(content)
	if at >= 0:
		var stops := focus_stops(content)
		if not stops.is_empty():
			stops[mini(at, stops.size() - 1)].grab_focus()
	if keep > 0:
		_restore_scroll.call_deferred(keep)


## Scrolls so all of a card can be seen, or its top when it is taller than the list.
func reveal(node_name: String) -> void:
	await get_tree().process_frame # a rebuilt list has no sizes before this
	var card := content.find_child(node_name, true, false) as Control
	if card != null:
		scroll_box.ensure_control_visible(card)


## What Tab can reach under `top`, in tree order.
static func focus_stops(top: Node) -> Array[Control]:
	var out: Array[Control] = []
	for node in top.find_children("*", "Control", true, false):
		var c := node as Control
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and (c as BaseButton).disabled):
			out.append(c)
	return out


func _restore_scroll(value: int) -> void:
	if visible and scroll_box != null:
		scroll_box.scroll_vertical = value


## Subclasses add their rows to `box`.
func _build(_box: VBoxContainer) -> void:
	pass


func _finish_close() -> void:
	_closing = false
	visible = false
	modulate.a = 1.0
	scale = Vector2.ONE


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


# --- Row helpers for subclasses ---

func add_label(text: String, color: Color = Color(0, 0, 0, 0), wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	if color.a > 0.0:
		l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(l)
	return l


func add_section(text: String) -> Label:
	var l := add_label(text, HarborHUD.ACCENT_ORANGE)
	l.add_theme_font_override("font", HEADING_FONT)
	return l


func add_button(text: String, on_pressed: Callable, disabled: bool = false, tooltip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.tooltip_text = tooltip
	b.pressed.connect(on_pressed)
	content.add_child(b)
	return b


## A label that expands with a button on the right.
func add_row(text: String, button_text: String, on_pressed: Callable, disabled: bool = false, tooltip: String = "") -> Button:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = text
	row.add_child(lbl)
	var b := Button.new()
	b.text = button_text
	b.disabled = disabled
	b.tooltip_text = tooltip
	b.pressed.connect(on_pressed)
	row.add_child(b)
	content.add_child(row)
	return b


## Unlock tasks for a data/unlocks.json key: lock icon, task, count and bar.
## Adds nothing and returns false when the thing is already open.
static func add_task_rows(parent: Node, p_sim: HarborSim, key: String) -> bool:
	if p_sim.unlocks.is_open(key):
		return false
	for task in p_sim.unlocks.tasks_for(key):
		var done := bool(task["done"])
		var tint := HarborHUD.GOOD_GREEN if done else HarborHUD.INK_MUTED
		var row := HBoxContainer.new()
		row.name = "TaskRow"
		row.add_theme_constant_override("separation", 5)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(row, true)
		var icon := TextureRect.new()
		icon.texture = HudIcons.get_icon("check" if done else "lock", tint)
		icon.custom_minimum_size = Vector2(13, 13)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var label := Label.new()
		label.text = str(task["label"])
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", tint if done else HudIcons.INK)
		row.add_child(label)
		var count := Label.new()
		count.text = str(task["text"])
		count.add_theme_font_override("font", HEADING_FONT)
		count.add_theme_font_size_override("font_size", 11)
		count.add_theme_color_override("font_color", tint)
		row.add_child(count)
		parent.add_child(QuestPanel.make_progress_bar(float(task["current"]), float(task["target"]), HarborHUD.ACCENT_ORANGE, done, 6.0, 3))
	return true
