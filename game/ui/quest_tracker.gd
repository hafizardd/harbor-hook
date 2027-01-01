class_name QuestTracker
extends VBoxContainer
## Top left: the quest you follow. Who asked, what it is, what is left to do, where,
## and one button that takes you there. What the day brings and the season goal
## stand apart on a second card, so they never read as part of the quest.

const WIDTH := 272.0
const FACE := 48.0
const MAX_STEPS := 3

var hud: HarborHUD
var sim: HarborSim

var _card: PanelContainer
var _box: VBoxContainer
var _notes: PanelContainer
var _notes_box: VBoxContainer
var _wait: float = 0.0
var _shown_where: String = ""


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	hud = p_hud
	sim = p_sim
	name = "QuestTracker"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	add_theme_constant_override("separation", 6)
	_card = _paper("TrackerCard", 12.0)
	_box = _column(_card, 8)
	_notes = _paper("TrackerNotes", 8.0)
	_notes_box = _column(_notes, 6)


## Paper you can read on, whatever the harbor behind it looks like.
func _paper(node_name: String, pad: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = node_name
	var style := StyleBoxFlat.new()
	style.bg_color = Color(HarborKit.PAPER_BG, 0.98)
	style.border_color = Color("#CDB78F")
	style.set_border_width_all(1)
	style.border_width_bottom = 3
	style.set_corner_radius_all(8)
	style.set_content_margin_all(pad)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	card.add_theme_stylebox_override("panel", style)
	add_child(card)
	return card


func _column(card: PanelContainer, gap: int) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", gap)
	card.add_child(col)
	return col


## People walk about, and the quest goes with them.
func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not is_visible_in_tree():
		return
	_wait = 1.0
	if _where() != _shown_where:
		rebuild()


## Everything the cards show, to rebuild them only when it changes.
func signature() -> String:
	var quest := sim.quests.get_focused_quest()
	var parts: Array = [quest.get("id", ""), quest.get("title", ""), quest.get("days_left", -1), sim.story.is_over(), sim.quests.chapter_info(),
		sim.ambitions.get_current(), sim.today.line(), sim.quests.waiting_lines(), _where(), sim.places.seen.size(), sim.is_home_view(),
		sim.angler.perk_points(), sim.pots.status_line()]
	for obj: Dictionary in quest.get("objectives", []) as Array:
		parts.append([obj.get("label", ""), snappedf(float(obj.get("current", 0.0)), 0.01), obj.get("target", 1.0), obj.get("done", false)])
	if not quest.is_empty():
		parts.append(QuestJump.resolve(sim, QuestJump.first_open_objective(quest)).get("label", ""))
	return str(parts)


func rebuild() -> void:
	for box: VBoxContainer in [_box, _notes_box]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var quest := sim.quests.get_focused_quest()
	_shown_where = _where()
	if quest.is_empty():
		_box.add_child(PaperKit.body("The story is told. The harbor is yours." if sim.story.is_over() else "No quest picked. The Quest Journal has some.", 14, HarborKit.INK_DARK, true))
		_box.add_child(_journal_button("Quest Journal (G)"))
	else:
		_box.add_child(_heading(quest))
		_box.add_child(PaperKit.rule(Color("#DDCDA9")))
		_box.add_child(_steps(quest))
		_box.add_child(_buttons(quest))
	_fill_notes()


# --- The quest ---

func _heading(quest: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_face(quest))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var top := HBoxContainer.new()
	words.add_child(top)
	var kind := PaperKit.bold(_kind(quest), 12, HarborKit.ORANGE_MAIN if str(quest["type"]) == "story" else HudIcons.TEAL)
	kind.name = "TrackerChapter"
	kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(kind)
	var chapter := sim.quests.chapter_info()
	if str(quest["type"]) == "story" and not chapter.is_empty():
		kind.tooltip_text = Loc.f("%s: %s", [str(chapter["label"]), str(chapter["name"])])
	var days := int(quest.get("days_left", -1))
	if days >= 0:
		top.add_child(PaperKit.bold(Loc.f("%d days left", days) if days != 1 else "1 day left", 12, HarborKit.WARN_RED if days <= 2 else HarborKit.INK_MUTED_DARK))
	var title := PaperKit.title(str(quest["title"]), 16)
	title.name = "TrackerTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(title)
	return row


func _kind(quest: Dictionary) -> String:
	match str(quest["type"]):
		"story":
			return str(sim.quests.chapter_info().get("label", "Story"))
		"contract":
			return "Contract"
		"collection":
			return "Atlas"
	return "Side quest"


## Who asked for it; a contract and the like show their sign instead.
func _face(quest: Dictionary) -> Control:
	var npc := sim.town.get_npc(str(quest.get("giver", "")))
	var frame := PanelContainer.new()
	frame.name = "TrackerFace"
	frame.custom_minimum_size = Vector2(FACE, FACE)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color("#EBDFC7")
	ring.set_corner_radius_all(99)
	frame.add_theme_stylebox_override("panel", ring)
	frame.tooltip_text = str(npc.get("name", ""))
	var face := TextureRect.new()
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if npc.is_empty():
		ring.set_content_margin_all(12.0)
		face.texture = HudIcons.get_icon("contract" if str(quest["type"]) == "contract" else "quest")
	else:
		face.texture = sim.town.npc_portrait_texture(npc)
	frame.add_child(face)
	return frame


## The to-do list: what is done has a tick, what is next has its count and a bar.
func _steps(quest: Dictionary) -> Control:
	var col := VBoxContainer.new()
	col.name = "TrackerSteps"
	col.add_theme_constant_override("separation", 6)
	var now := QuestJump.first_open_objective(quest)
	var list: Array = quest.get("objectives", []) as Array
	var from := clampi(list.find(now) - 1, 0, maxi(0, list.size() - MAX_STEPS))
	for obj: Dictionary in list.slice(from, from + MAX_STEPS):
		var done := bool(obj.get("done", false))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		col.add_child(row)
		var sign_rect := ChoiceCard.icon_rect("check" if done else "ring", 16.0)
		sign_rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(sign_rect)
		var text := PaperKit.bold(str(obj.get("label", "")), 14, HarborKit.INK_DARK, true) if obj == now and not done \
			else PaperKit.body(str(obj.get("label", "")), 14, HarborKit.INK_MUTED_DARK, true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var target := float(obj.get("target", 1.0))
		if target > 1.0 and not done:
			var count := PaperKit.bold(Loc.f("%s of %s", [Money.digits(floorf(float(obj.get("current", 0.0)))), Money.digits(target)]), 14, HudIcons.TEAL)
			count.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			row.add_child(count)
			if obj == now:
				col.add_child(QuestPanel.make_progress_bar(float(obj.get("current", 0.0)), target, HudIcons.TEAL, false, 8.0, 4))
	var where := _shown_where
	if where != "":
		var line := HBoxContainer.new()
		line.name = "TrackerWhere"
		line.add_theme_constant_override("separation", 8)
		line.add_child(ChoiceCard.icon_rect("pin", 16.0))
		line.add_child(PaperKit.body(where, 14, HarborKit.INK_MUTED_DARK))
		col.add_child(line)
	var tip := str(quest.get("card_tip", ""))
	if tip != "":
		var hint := HBoxContainer.new()
		hint.name = "TrackerTip"
		hint.add_theme_constant_override("separation", 8)
		var bulb := ChoiceCard.icon_rect("help", 16.0)
		bulb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hint.add_child(bulb)
		var words := PaperKit.body(tip, 12, HarborKit.INK_DARK, true)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.add_child(words)
		col.add_child(hint)
	return col


func _where() -> String:
	return "" if hud.map_guide == null else str(hud.map_guide.quest_goal().get("where", ""))


func _buttons(quest: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var obj := QuestJump.first_open_objective(quest)
	if not obj.is_empty():
		var to := QuestJump.resolve(sim, obj)
		var go := Button.new()
		go.name = "TrackerGoButton"
		go.text = QuestJump.action_text(sim, obj) if hud.is_panel_known(str(to["panel"])) else "Walk there"
		go.tooltip_text = str(to["tooltip"])
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.clip_text = true
		go.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		go.custom_minimum_size.y = 32.0
		go.add_theme_font_size_override("font_size", 14)
		hud._tighten_button_style(go, true, 8.0, 4.0)
		go.pressed.connect(func() -> void: QuestJump.perform(hud, obj))
		row.add_child(go)
	row.add_child(_journal_button("Journal"))
	return row


func _journal_button(text: String) -> Button:
	var btn := Button.new()
	btn.name = "OpenQuestJournalButton"
	btn.text = text
	btn.tooltip_text = "Open Quest Journal (G)"
	btn.custom_minimum_size.y = 32.0
	btn.add_theme_font_size_override("font_size", 14)
	hud._tighten_button_style(btn, false, 8.0, 4.0)
	btn.pressed.connect(func() -> void: hud.open_panel("quests"))
	return btn


# --- Today and the season ---

func _fill_notes() -> void:
	var points := sim.angler.perk_points()
	if points > 0:
		_note("TrackerPerk", "perk", "1 perk point to spend. Press P to get better at fishing." if points == 1 else Loc.f("%d perk points to spend. Press P to get better at fishing.", points))
	if sim.pots.status_line() != "":
		_note("TrackerPots", "pot", sim.pots.status_line())
	for text in sim.quests.waiting_lines():
		_note("TrackerWait", "calendar", text)
	if sim.today.line() != "":
		_note("TrackerToday", "sun", sim.today.line())
	var goal := sim.ambitions.get_current()
	if not goal.is_empty():
		var row := _note("TrackerGoal", str(goal["icon"]), str(goal["label"]))
		row.tooltip_text = Loc.f("Season goal: %s. Open the calendar with Y.", str(goal["name"]))
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var count := PaperKit.bold(Loc.f("%s of %s", [Money.digits(floorf(float(goal["current"]))), Money.digits(float(goal["target"]))]), 12, HudIcons.TEAL)
		count.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(count)
		_notes_box.add_child(QuestPanel.make_progress_bar(float(goal["current"]), float(goal["target"]), HudIcons.TEAL, int(goal["reached"]) >= 3, 5.0, 2))
	_notes.visible = _notes_box.get_child_count() > 0


func _note(node_name: String, icon: String, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = node_name
	row.add_theme_constant_override("separation", 8)
	var sign_rect := ChoiceCard.icon_rect(icon, 16.0)
	sign_rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(sign_rect)
	var words := PaperKit.body(text, 12, HarborKit.INK_DARK, true)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	_notes_box.add_child(row)
	return row
