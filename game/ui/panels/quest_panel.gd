class_name QuestPanel
extends HudPanel
## The Quest Journal (M13 #67, #71; M20 #175; #271): a spiral-bound notebook with a
## red cloth cover, lined paper and four index tabs on its right edge.
## - Story: the chapter's steps, the current quest with the giver's photo, a to-do
##   list, the hint, the reward and one button to the right place; finished steps below.
## - Side quests: one list (Doing, On offer, Finished); the taped note shows the chosen one.
## - Unlocks: what opens next, where, and how far it is.
## - Awards: a stamp page.
## Quest names and texts are handwritten; facts and progress stay in Nunito.

const TABS := [["story", "Story", "#2F6F86"], ["side", "Side quests", "#1F6B4C"], ["unlocks", "Unlocks", "#85551F"], ["awards", "Awards", "#5A4777"]]
## Where an unlock waits: [place, panel].
const PLACES := {
	"ground": ["Sea Chart", "chart"], "rod": ["Net Loft", "netloft"], "reel": ["Net Loft", "netloft"], "line": ["Net Loft", "netloft"],
	"lure": ["Net Loft", "netloft"], "gear": ["Net Loft", "netloft"], "hull": ["Boat Shed", "boatshed"], "part": ["Boat Shed", "boatshed"],
	"building": ["Harbor Board", "build"], "buyer": ["Market", "market"],
}
const PART_ICONS := {"engine": "engine", "sonar": "sonar", "icebox": "icebox", "winch": "winch", "lights": "lights", "hull": "hull"}
## The picture and paper color of every award's stamp.
const STAMPS := {
	"ms_first_catch": ["fish/cod", "#BFDEDC"], "ms_ten_hand_catches": ["gear/rod_1", "#EFD9A4"], "ms_golden_morph": ["fish/bream_golden", "#2C6A86"],
	"ms_sell_hundred_kg": ["fish/mackerel", "#F0C9A8"], "ms_sell_one_tonne": ["fish/bluefin_tuna", "#BFDEDC"], "ms_clean_trips_10": ["boats/cutter", "#CFE3D2"],
	"ms_species_10": ["gear/rod_4", "#EFD9A4"], "ms_species_20": ["fish/flounder", "#D9D3EA"], "ms_festival_win": ["town/festival_stage_restored", "#FFFFFF"],
	"ms_contracts_3": ["town/fish_market_hall_restored", "#FFFFFF"], "ms_town_5": ["town/pella_cafe_restored", "#FFFFFF"], "ms_tier_4": ["harbor_board/tier_4", "#FFFFFF"],
}
const COVER := Color("#7B322F")
const COVER_EDGE := Color("#4A1A19")
const PAGE_W := 446.0
const URGENT_DAYS := 2

var _tab: String = "story"
## The side quest on the taped note; "" picks the first one.
var _picked: String = ""
var _reading: bool = false # "Story so far" is open on the story page
var _tabs: Dictionary = {} # id -> PaperKit.IndexTab
var _chapter: Label


func _init() -> void:
	panel_id = "quests"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	_bind_book()


func get_title() -> String:
	return "Quest Journal"


## Accepts "story", "side", "unlocks" and "awards"; older links used other names for the side quests.
func set_tab(tab_id: String) -> void:
	if tab_id in ["active", "requests", "atlas", "contracts"]:
		tab_id = "side"
	_tab = tab_id if _tabs.has(tab_id) else "story"
	_reading = false
	if visible:
		refresh()
		scroll_box.scroll_vertical = 0


func get_tab() -> String:
	return _tab


## Puts one side quest on the taped note.
func select_quest(quest_id: String) -> void:
	_picked = quest_id
	_tab = "side"
	if visible:
		refresh()


func get_selected_quest() -> String:
	return _picked


func _state_signature() -> String:
	if sim == null or sim.quests == null:
		return ""
	return "|".join(PackedStringArray([
		_tab, _picked, str(_reading), str(sim.today.letters_read), str(sim.story.seen_dialogues.size()), sim.quests.focused_id, str(sim.calendar.total_days),
		sim.story.active_chapter, sim.story.chapter, str(sim.story.flags),
		str(sim.quests.quest_states), str(sim.quests.board_offers),
		str(sim.quests.active_contracts), str(sim.quests.unlocked_milestones),
		str(sim.quests.expired_log), str(sim.quests.stats), str(sim.ambitions.medals),
		str(sim.unlocks.to_dict()), str(sim.home.fleet.grounds),
		str(sim.inventory.discovered_species.size()),
		str(sim.get_harbors().size()), "1" if panel_colorblind() else "0", panel_locale(),
	]))


## The note below the list is rebuilt too, so its buttons keep the keyboard as well.
func refresh() -> void:
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var from_note := held != null and held.has_focus(true) and bottom_slot.is_ancestor_of(held)
	var held_name := str(held.name) if from_note else ""
	super.refresh()
	if not from_note:
		return
	var same := bottom_slot.find_child(held_name, true, false) as Button
	if same == null or same.disabled:
		same = content.find_child("QuestRow_%s" % _picked, true, false) as Button
	if same != null:
		same.grab_focus()


func _build(_box: VBoxContainer) -> void:
	for old in bottom_slot.get_children():
		bottom_slot.remove_child(old)
		old.queue_free()
	for id: String in _tabs:
		(_tabs[id] as PaperKit.IndexTab).active = id == _tab
	_place_tabs()
	_chapter.text = _chapter_name() if _tab == "story" else ""
	content.add_theme_constant_override("separation", 8)
	match _tab:
		"story":
			_build_story()
		"side":
			_build_side()
		"unlocks":
			_build_unlocks()
		"awards":
			_build_awards()


# --- The book itself ---

## Swaps the plain panel for the notebook: cover, page, rings and index tabs.
func _bind_book() -> void:
	var cover := StyleBoxFlat.new()
	cover.bg_color = COVER
	cover.border_color = COVER_EDGE
	cover.set_border_width_all(2)
	cover.set_corner_radius_all(8)
	cover.shadow_color = Color(0, 0, 0, 0.28)
	cover.shadow_size = 7
	cover.shadow_offset = Vector2(0, 4)
	cover.content_margin_left = 24.0
	cover.content_margin_top = 12.0
	cover.content_margin_right = 12.0
	cover.content_margin_bottom = 16.0
	add_theme_stylebox_override("panel", cover)

	var old := get_child(0)
	for node: Control in [_title_lbl, _close_btn, scroll_box]:
		node.get_parent().remove_child(node)
	remove_child(old)
	old.queue_free()

	var page := LinedPage.new()
	page.name = "JournalPage"
	add_child(page)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	page.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	_title_lbl.theme_type_variation = &"HarborPanelTitle"
	_title_lbl.remove_theme_font_override("font")
	_title_lbl.remove_theme_font_size_override("font_size")
	_title_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	head.add_child(_title_lbl)
	_chapter = PaperKit.hand("", 20, HarborKit.INK_DARK)
	_chapter.name = "JournalChapter"
	_chapter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_chapter)
	var corner := Control.new() # room for the close button
	corner.custom_minimum_size.x = 22.0
	head.add_child(corner)

	col.add_child(scroll_box)
	# The scroll bar gets its own strip, so it never touches the numbers on the right.
	var strip := MarginContainer.new()
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_box.remove_child(content)
	scroll_box.add_child(strip)
	strip.add_child(content)
	var bar := scroll_box.get_v_scroll_bar()
	bar.visibility_changed.connect(func() -> void: strip.add_theme_constant_override("margin_right", 8 if bar.visible else 0))
	bottom_slot = VBoxContainer.new()
	bottom_slot.name = "BottomSlot"
	col.add_child(bottom_slot)

	var top := Control.new()
	top.name = "JournalBinding"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var rings := SpiralRings.new()
	rings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top.add_child(rings)
	for spec: Array in TABS:
		var id := str(spec[0])
		var tab := PaperKit.IndexTab.new()
		tab.name = "QuestTab_%s" % id
		tab.label = str(spec[1])
		tab.color = Color(str(spec[2]))
		tab.tooltip_text = str(spec[1])
		tab.pressed.connect(set_tab.bind(id))
		top.add_child(tab)
		_tabs[id] = tab

	_close_btn.theme_type_variation = &"HarborCloseButton"
	_close_btn.icon = HudIcons.get_icon("close", HarborKit.INK_DARK)
	_close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_close_btn.custom_minimum_size = Vector2(34, 34)
	top.add_child(_close_btn)
	_close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_close_btn.offset_left = -24.0
	_close_btn.offset_right = 10.0
	_close_btn.offset_top = -15.0
	_close_btn.offset_bottom = 19.0


## Every tab is as long as its name, which changes with the language.
func _place_tabs() -> void:
	var y := 40.0
	for spec: Array in TABS:
		var tab := _tabs[str(spec[0])] as PaperKit.IndexTab
		var length := tab.length()
		tab.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		tab.offset_left = 12.0
		tab.offset_right = 12.0 + tab.depth
		tab.offset_top = y
		tab.offset_bottom = y + length
		y += length + 8.0


# --- Story ---

func _chapter_name() -> String:
	if sim.story.is_over():
		return "After the story"
	return str(sim.quests.chapter_info().get("label", "Freeplay"))


func _build_story() -> void:
	if _reading:
		_build_story_so_far()
		return
	var active := sim.quests.get_quests_by_type("story", "active")
	_build_steps()
	if not sim.quests.get_quests_by_type("story", "completed").is_empty():
		content.add_child(_reading_button("Story so far", "book", true))
	if sim.story.is_over():
		var told := PaperKit.hand("The story of Lyngvik is told, and its quests are closed. The harbor goes on: festivals, legends, contracts and awards are still yours.", 20, PaperKit.PEN_BLUE, true)
		told.name = "StoryTold"
		content.add_child(told)
	elif active.is_empty():
		content.add_child(PaperKit.hand("No story step is active right now. Side quests has requests and contracts from the harbor.", 20, PaperKit.PEN_BLUE, true))
	for i in active.size():
		_build_story_quest(active[i], i == 0)

	var done := sim.quests.get_quests_by_type("story", "completed")
	if done.is_empty():
		return
	content.add_child(_gap(4.0))
	content.add_child(PaperKit.heading("Done", str(done.size())))
	done.reverse()
	for q: Dictionary in done:
		content.add_child(_done_row(q))


## The chapter's name, "Step 2 of 5" and its path. A chapter's next steps show no names.
func _build_steps() -> void:
	var info := sim.quests.chapter_info()
	if info.is_empty():
		return
	var ids := sim.quests.chapter_steps(str(info["id"]))
	var states: Array[String] = []
	for quest_id in ids:
		states.append(sim.quests.get_quest_state(quest_id))
	var row := HBoxContainer.new()
	row.name = "ChapterSteps"
	content.add_child(row)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var name_lbl := PaperKit.hand(str(info["name"]), 24, HarborKit.INK_DARK)
	name_lbl.name = "ChapterName"
	words.add_child(name_lbl)
	var text := Loc.f("Step %d of %d", [int(info["step"]), int(info["total"])]) if states.has("active") else Loc.f("%d of %d steps done", [int(info["done"]), int(info["total"])])
	words.add_child(PaperKit.bold(text, 14))
	var path := StepPath.new()
	path.states = states
	path.custom_minimum_size = Vector2(minf(250.0, 62.0 * (ids.size() - 1) + 28.0), 28.0)
	path.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	path.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(path)


func _build_story_quest(q: Dictionary, first: bool) -> void:
	var quest_id := str(q["id"])
	var card := VBoxContainer.new()
	card.name = "QuestCard_%s" % quest_id
	card.add_theme_constant_override("separation", 8)
	content.add_child(card)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	card.add_child(top)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	var name_lbl := PaperKit.title(str(q["title"]), 20)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_constant_override("line_spacing", -4)
	words.add_child(name_lbl)
	words.add_child(PaperKit.hand(str(q["description"]), 20, PaperKit.PEN_BLUE, true))
	top.add_child(_giver_photo(q, Vector2(98, 98)))

	for obj: Dictionary in q["objectives"]:
		card.add_child(_todo(obj))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	if str(q["tip"]) != "":
		var hint := PaperKit.note(PaperKit.NOTE_BLUE, 1, Vector2(13, 9), -0.7)
		hint.name = "QuestHint"
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.size_flags_stretch_ratio = 2.0
		hint.add_child(PaperKit.hand(str(q["tip"]), 16, HarborKit.INK_DARK, true))
		row.add_child(hint)
	var prize := VBoxContainer.new()
	prize.add_theme_constant_override("separation", 4)
	prize.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prize.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(prize)
	prize.add_child(PaperKit.bold("Reward", 14))
	prize.add_child(_rewards(q["rewards"]))
	card.add_child(_action_row(q, first))


func _reading_button(text: String, icon: String, open: bool) -> Button:
	var btn := Button.new()
	btn.name = "StorySoFarButton" if open else "StoryBackButton"
	btn.theme_type_variation = &"HarborButton"
	btn.text = text
	btn.icon = HudIcons.get_icon(icon, HarborKit.INK_DARK)
	btn.add_theme_constant_override("icon_max_width", 15)
	btn.add_theme_font_size_override("font_size", 14)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	HarborKit.compact_button(btn, 12.0, 4.0, 6.0)
	btn.pressed.connect(func() -> void:
		_reading = open
		refresh()
		scroll_box.scroll_vertical = 0
		var other := content.find_child("StoryBackButton" if open else "StorySoFarButton", true, false) as Button
		if other != null:
			other.grab_focus())
	return btn


## What happened up to now, chapter by chapter, with the torn pages and the
## letters from the sea to read again (#294).
func _build_story_so_far() -> void:
	content.add_child(_reading_button("Back to the quest", "chevron_left", false))
	for chapter: String in SimQuests.CHAPTERS:
		var told: Array[String] = []
		for quest_id in sim.quests.chapter_steps(chapter):
			if sim.quests.is_quest_completed(quest_id):
				told.append(Loc.t(str(sim.quests.get_quest_def(quest_id).get("recap", ""))))
		if told.is_empty():
			continue
		var names: Array = SimQuests.CHAPTER_NAMES[chapter]
		content.add_child(PaperKit.heading(Loc.f("%s: %s", [str(names[0]), str(names[1])])))
		var text := PaperKit.hand(" ".join(PackedStringArray(told)), 20, PaperKit.PEN_BLUE, true)
		text.name = "Recap_%s" % chapter
		content.add_child(text)
	var pages := sim.story.read_pages()
	if not pages.is_empty():
		content.add_child(_gap(4.0))
		content.add_child(PaperKit.heading("Solveig's torn pages", Loc.f("%d of %d", [pages.size(), 5])))
		for entry in pages:
			_paper("TornPage_%d" % int(entry["page"]), entry["text"] as Array, int(entry["page"]))
	if sim.today.letters_read > 0:
		var letters: Array = sim.today.rules["letters"]
		content.add_child(_gap(4.0))
		content.add_child(PaperKit.heading("Letters in bottles", Loc.f("%d of %d", [sim.today.letters_read, letters.size()])))
		for i in sim.today.letters_read:
			_paper("BottleLetter_%d" % (i + 1), [str((letters[i] as Dictionary)["text"])], i)


func _paper(node_name: String, texts: Array, turn: int) -> void:
	var card := PaperKit.note(PaperKit.NOTE_BLUE if node_name.begins_with("Bottle") else PaperKit.NOTE_WHITE, 1, Vector2(16, 11), -0.4 if turn % 2 == 0 else 0.4)
	card.name = node_name
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var words: Array[String] = []
	for text: String in texts:
		words.append(Loc.t(text))
	card.add_child(PaperKit.hand("\n".join(PackedStringArray(words)), 20, HarborKit.INK_DARK, true))
	content.add_child(card)


func _done_row(q: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "QuestCard_%s" % q["id"]
	row.add_theme_constant_override("separation", 12)
	row.add_child(PaperKit.check(true, 21.0))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -3)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var name_lbl := PaperKit.struck(str(q["title"]), 20)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name_lbl)
	words.add_child(PaperKit.body(_goal_text(q), 12, HarborKit.INK_MUTED_DARK, true))
	var prize := _rewards(q["rewards"], false)
	prize.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(prize)
	return row


# --- Side quests ---

func _build_side() -> void:
	content.add_theme_constant_override("separation", 0)
	var doing := sim.quests.get_side_quests("active")
	var offers := sim.quests.get_side_quests("available")
	var done := sim.quests.get_side_quests("completed")
	var all: Dictionary = {} # id -> [view, state]
	for part: Array in [[done, "completed"], [offers, "available"], [doing, "active"]]:
		for q: Dictionary in part[0]:
			all[str(q["id"])] = [q, part[1]]
	if not all.has(_picked):
		_picked = ""
		for part: Array[Dictionary] in [doing, offers, done]:
			if _picked == "" and not part.is_empty():
				_picked = str(part[0]["id"])

	_side_list("Doing", doing, "active", "Nothing yet. Accept an offer below.")
	var over := sim.story.is_over()
	_side_list("On offer", offers, "available", "The Notice Board is empty. Only buyers still ask for contracts." if over else "Nothing new on the Notice Board. New requests come every few days.")
	var later := sim.quests.locked_side_quest_count()
	if later > 0:
		var more := PaperKit.body(Loc.f("%d more side quest%s open in later story chapters.", [later, "" if later == 1 else "s"]), 12, HarborKit.INK_MUTED_DARK, true)
		more.name = "LaterSideQuests"
		content.add_child(more)
	if not done.is_empty():
		_side_list("Finished", done, "completed", "")
	if all.has(_picked):
		bottom_slot.add_child(_side_note(all[_picked][0], str(all[_picked][1])))


func _side_list(head: String, quests: Array[Dictionary], state: String, empty: String) -> void:
	if content.get_child_count() > 0:
		content.add_child(_gap(6.0))
	content.add_child(PaperKit.heading(head, str(quests.size())))
	if quests.is_empty():
		content.add_child(PaperKit.body(empty, 12, HarborKit.INK_MUTED_DARK, true))
	for q in quests:
		content.add_child(_side_row(q, state))
		content.add_child(PaperKit.rule())


func _side_row(q: Dictionary, state: String) -> MarginContainer:
	var quest_id := str(q["id"])
	var contract := str(q["type"]) == "contract"
	var blocked := str(q.get("blocked", "")) != "" and state == "available"
	var chosen := quest_id == _picked
	var card := MarginContainer.new()
	card.name = ("QuestCard_%s" if not contract or state == "completed" else ("ActiveContract_%s" if state == "active" else "ContractOffer_%s")) % quest_id
	card.custom_minimum_size.y = 40.0
	if chosen:
		var marker := PaperKit.Highlighter.new()
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(marker)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(_gap(0.0))
	var face := PaperKit.photo(_giver_picture(q), "", Vector2(27, 27), 0.0, false)
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(face)

	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var name_lbl := PaperKit.struck(str(q["title"]), 20) if state == "completed" else PaperKit.hand(str(q["title"]), 20, HarborKit.INK_DARK)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(name_lbl)
	var goal := PaperKit.body(_goal_text(q, state != "completed"), 12)
	goal.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(goal)

	var days := int(q.get("days_left", -1))
	var urgent := state == "active" and days >= 0 and days <= URGENT_DAYS
	if blocked or urgent:
		row.add_child(make_icon_rect("lock" if blocked else "alert", HarborKit.INK_MUTED_DARK if blocked else _bad(), 13.0))
	row.add_child(PaperKit.bold(_days_text(q, state), 12, _bad()) if urgent else PaperKit.body(_days_text(q, state), 12))
	var pay := HarborKit.make_label(Money.text(float((q["rewards"] as Dictionary).get("money", 0.0))), HarborKit.font_alfa(), 16, HarborKit.INK_DARK)
	pay.custom_minimum_size.x = 56.0
	pay.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(pay)
	row.add_child(_gap(0.0, 15.0))
	if chosen:
		var tick := HarborKit.make_tick_badge(19.0)
		var corner := MarginContainer.new()
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corner.size_flags_horizontal = Control.SIZE_SHRINK_END
		corner.add_child(tick)
		card.add_child(corner)
	var hit := HarborKit.make_hit_button()
	hit.name = "QuestRow_%s" % quest_id
	hit.tooltip_text = Loc.join("\n", [str(q["title"]), _goal_text(q, true)])
	hit.add_theme_stylebox_override("hover", get_cached_style("row_hover", func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.17, 0.43, 0.49, 0.14)
		sb.set_corner_radius_all(4)
		return sb))
	hit.add_theme_stylebox_override("focus", HarborKit.focus_style(0.0))
	hit.pressed.connect(select_quest.bind(quest_id))
	card.add_child(hit)
	return card


func _side_note(q: Dictionary, state: String) -> PaperKit.NoteCard:
	var quest_id := str(q["id"])
	var contract := str(q["type"]) == "contract"
	var blocked := str(q.get("blocked", "")) if state == "available" else ""
	var note := PaperKit.note(PaperKit.NOTE_WHITE, 2, Vector2(15, 11), -0.35)
	note.name = "QuestNote"
	note.custom_minimum_size.y = 196.0
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	note.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(top)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	var name_lbl := PaperKit.title(str(q["title"]), 16)
	name_lbl.name = "QuestNoteTitle"
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(name_lbl)
	words.add_child(PaperKit.hand(str(q["description"]), 20, PaperKit.PEN_BLUE, true))
	if state == "active":
		for obj: Dictionary in q["objectives"]:
			words.add_child(PaperKit.bold(Loc.f("%s (%s)", [str(obj["label"]), _progress_text(obj)]), 14, HarborKit.INK_DARK, true))
	var facts := _facts(q, state)
	if facts != "":
		words.add_child(PaperKit.body(facts, 12, HarborKit.INK_DARK, true))
	if contract and state != "completed":
		var risk := HBoxContainer.new()
		risk.add_theme_constant_override("separation", 4)
		risk.add_child(make_icon_rect("alert", _bad(), 13.0))
		var risk_lbl := PaperKit.bold(Loc.f("Miss a delivery: -%.2f reputation", float(q.get("breach_rep_penalty", 0.2))), 12, _bad(), true)
		risk_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		risk.add_child(risk_lbl)
		words.add_child(risk)
	top.add_child(_giver_photo(q, Vector2(70, 70), false))
	col.add_child(PaperKit.rule(Color("#D8CDAF")))

	if state == "active":
		col.add_child(_rewards(q["rewards"]))
		col.add_child(_action_row(q, true))
		return note
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	col.add_child(foot)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(left)
	left.add_child(_rewards(q["rewards"]))
	if state == "completed":
		foot.add_child(PaperKit.check(true, 22.0))
		foot.add_child(PaperKit.bold(_days_text(q, state), 14, _good()))
		return note
	if blocked != "":
		var why := HBoxContainer.new()
		why.name = "BlockedReason"
		why.add_theme_constant_override("separation", 4)
		why.add_child(make_icon_rect("lock", HarborKit.INK_MUTED_DARK, 13.0))
		var why_lbl := PaperKit.bold(blocked, 12, HarborKit.INK_DARK, true)
		why_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		why.add_child(why_lbl)
		left.add_child(why)
	var take := Button.new()
	take.name = ("SignContract_%s" if contract else "AcceptOffer_%s") % quest_id
	take.theme_type_variation = &"HarborMainButton"
	take.text = "Sign" if contract else "Accept"
	take.disabled = blocked != ""
	take.custom_minimum_size = Vector2(98, 38)
	take.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	take.tooltip_text = blocked if blocked != "" else ("Sign this standing contract" if contract else "Accept and start tracking this quest")
	take.pressed.connect(func() -> void:
		var res := sim.quests.accept_side_quest(quest_id)
		hud.show_toast(Loc.f("Accepted: %s", str(q["title"])) if bool(res.get("ok", false)) else str(res.get("reason", "Could not accept quest.")))
		hud.refresh())
	foot.add_child(take)
	return note


## What the row has no room for: the clock, what counts, the cycles, the tip.
func _facts(q: Dictionary, state: String) -> String:
	var parts: Array = []
	if state == "completed":
		return ""
	if str(q["type"]) == "contract":
		if state == "active":
			parts.append(Loc.f("Delivery %d of %d.", [int(q["cycle"]), int(q["cycles_total"])]))
		else:
			parts.append(Loc.f("%d deliveries, one every %d days.", [int(q["cycles_total"]), int(q["interval_days"])]))
	elif state == "available":
		var limit := int(q["deadline_days"])
		if limit > 0:
			parts.append(Loc.f("%d days to finish.", limit))
	if state == "available":
		parts.append(SimQuests.fairness_note(q))
		var stays := int(q.get("days_left", -1))
		if str(q["type"]) == "request" and stays >= 0:
			parts.append("On the board until tomorrow." if stays <= 1 else Loc.f("On the board for %d more days.", stays))
	if str(q["tip"]) != "":
		parts.append(str(q["tip"]))
	return Loc.join(" ", parts)


func _days_text(q: Dictionary, state: String) -> String:
	if state == "completed":
		var times := int(q.get("times", 1))
		return Loc.f("Done %d times", times) if times > 1 else "Done"
	if state == "active":
		var days := int(q["days_left"])
		if days < 0:
			return "No limit"
		return "Last day" if days == 0 else ("1 day left" if days == 1 else Loc.f("%d days left", days))
	if str(q["type"]) == "contract":
		return Loc.f("%d x %d days", [int(q["cycles_total"]), int(q["interval_days"])])
	return Loc.f("%d days", int(q["deadline_days"])) if int(q["deadline_days"]) > 0 else "No limit"


# --- Unlocks ---

func _build_unlocks() -> void:
	var defs := sim.unlocks.defs
	var opened := defs.filter(func(d: Dictionary) -> bool: return sim.unlocks.is_open(str(d["id"]))).size()
	content.add_theme_constant_override("separation", 4)
	content.add_child(PaperKit.heading("Opens next", Loc.f("%d of %d open", [opened, defs.size()])))
	var list := sim.unlocks.upcoming()
	if list.is_empty():
		content.add_child(PaperKit.hand("Everything in reach is open.", 20))
	for entry: Dictionary in list:
		content.add_child(_unlock_row(entry))
		content.add_child(PaperKit.rule())


func _unlock_row(entry: Dictionary) -> MarginContainer:
	var key := str(entry["id"])
	var place: Array = PLACES.get(key.get_slice(":", 0), ["Harbor", "build"])
	var card := MarginContainer.new()
	card.name = "Unlock_%s" % key.replace(":", "_")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(_unlock_picture(key))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -3)
	words.custom_minimum_size.x = 172.0
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	words.add_child(HarborKit.make_fitted_label(str(entry["name"]), HarborKit.font_hand(), 20, HarborKit.INK_DARK, 172.0, 14))
	var gives := PaperKit.body(str(entry["gives"]), 12, HarborKit.INK_DARK, true)
	gives.name = "UnlockGives"
	gives.add_theme_constant_override("line_spacing", -2)
	words.add_child(gives)
	var tasks := VBoxContainer.new()
	tasks.add_theme_constant_override("separation", 4)
	tasks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tasks.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tasks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tasks)
	var need := HBoxContainer.new()
	need.add_theme_constant_override("separation", 4)
	need.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tasks.add_child(need)
	need.add_child(make_icon_rect("lock", HarborKit.INK_MUTED_DARK, 13.0))
	need.add_child(PaperKit.body("To unlock", 12, HarborKit.INK_MUTED_DARK))
	for task: Dictionary in entry["tasks"]:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tasks.add_child(line)
		var what := PaperKit.body(str(task["label"]), 12, HarborKit.INK_DARK, true)
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		what.add_theme_constant_override("line_spacing", -3)
		line.add_child(what)
		var count := PaperKit.bold(Loc.f("%s of %s", Array(str(task["text"]).split("/"))), 12)
		count.size_flags_vertical = Control.SIZE_SHRINK_END
		line.add_child(count)
		tasks.add_child(PaperKit.progress(float(task["current"]), float(task["target"])))
	var hit := HarborKit.make_hit_button()
	hit.name = "UnlockGo_%s" % key.replace(":", "_")
	hit.tooltip_text = Loc.join("\n", [str(entry["name"]), str(entry["gives"]), str(entry.get("where", ""))])
	hit.pressed.connect(func() -> void:
		if str(place[1]) == "chart":
			hud.open_sea_chart()
		else:
			hud.open_panel(str(place[1])))
	card.add_child(hit)
	return card


func _unlock_picture(key: String) -> Control:
	var parts := key.split(":")
	var path := ""
	match parts[0]:
		"rod", "reel", "line":
			path = "gear/%s_%s" % [parts[0], parts[1]]
		"lure":
			path = "gear/lure_%s" % parts[1]
		"gear":
			path = "gear/pot"
		"hull":
			path = "boats/%s" % parts[1]
		"building":
			path = "harbor_board/b_%s" % parts[1]
		"ground":
			return _ground_fish(parts[1])
	path = "res://assets/%s.png" % path
	if ResourceLoader.exists(path):
		return HarborKit.make_picture(load(path) as Texture2D, Vector2(66, 46))
	var holder := CenterContainer.new()
	holder.custom_minimum_size = Vector2(66, 46)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(make_icon_rect("market" if parts[0] == "buyer" else str(PART_ICONS.get(parts[1], "lock")), Color(0, 0, 0, 0), 32.0))
	return holder


## A fish that lives at a ground; only its shape while it is not in the Logbook.
func _ground_fish(ground_id: String) -> TextureRect:
	for sp: Dictionary in sim.species_db.all_species():
		if sim.species_db.grounds_for(sp).has(ground_id):
			var pic := HarborKit.make_picture(load(str(sp["sprite"])) as Texture2D, Vector2(66, 46))
			if not sim.inventory.discovered_species.has(str(sp["id"])):
				pic.self_modulate = Color(0.22, 0.28, 0.31, 0.75)
			return pic
	return HarborKit.make_picture(null, Vector2(66, 46))


# --- Awards ---

func _build_awards() -> void:
	_build_medals()
	var list := sim.quests.get_milestones()
	var earned := list.filter(func(m: Dictionary) -> bool: return bool(m["unlocked"])).size()
	content.add_child(PaperKit.heading("Stamps", Loc.f("%d of %d earned", [earned, list.size()])))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	content.add_child(grid)
	for i in list.size():
		grid.add_child(_award(list[i], i))


## A shelf with the best medal of every finished season (#295).
func _build_medals() -> void:
	content.add_child(PaperKit.heading("Season medals", str(sim.ambitions.medals.size())))
	if sim.ambitions.medals.is_empty():
		content.add_child(PaperKit.body("Reach a step of your season goal, and its medal hangs here when the season ends.", 12, HarborKit.INK_MUTED_DARK, true))
		return
	var shelf := HFlowContainer.new()
	shelf.name = "MedalShelf"
	shelf.add_theme_constant_override("h_separation", 8)
	content.add_child(shelf)
	for won in sim.ambitions.medals:
		var medal := CalendarPanel.Medal.new()
		medal.step = int(won["reached"]) - 1
		medal.earned = true
		var date := SimAgenda.date_of(int(won["season"]) * SimCalendar.DAYS_PER_SEASON)
		medal.tooltip_text = Loc.f("%s, Year %d: %s", [SimCalendar.SEASONS[date[1]].capitalize(), date[0], str((sim.ambitions.defs_by_id[str(won["id"])] as Dictionary)["name"])])
		shelf.add_child(medal)


func _award(award: Dictionary, index: int) -> VBoxContainer:
	var id := str(award["id"])
	var earned := bool(award["unlocked"])
	var look: Array = STAMPS.get(id, ["fish/cod", "#BFDEDC"])
	var width := (PAGE_W - 26.0) / 4.0
	var col := VBoxContainer.new()
	col.name = "Milestone_%s" % id
	col.add_theme_constant_override("separation", -3)
	col.custom_minimum_size.x = width
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.tooltip_text = str(award["description"])
	col.mouse_filter = Control.MOUSE_FILTER_STOP
	var stamp := Stamp.new()
	stamp.earned = earned
	stamp.paper = Color(str(look[1]))
	stamp.tex = HarborKit.picture("res://assets/%s.png" % str(look[0]), not earned)
	stamp.whole = str(look[1]) == "#FFFFFF"
	stamp.tilt = deg_to_rad([-2.0, 1.5, -1.0, 2.0][index % 4])
	stamp.custom_minimum_size = Vector2(width, 77.0)
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(stamp)
	var lines: Array[Label] = [
		HarborKit.make_fitted_label(str(award["title"]), HarborKit.font_hand(), 16, HarborKit.INK_DARK, width, 12),
		PaperKit.body(str(award.get("label", award["description"])), 12, HarborKit.INK_DARK if earned else HarborKit.INK_MUTED_DARK, true),
		PaperKit.bold("Earned" if earned else Loc.f("%s of %s", [Money.digits(floorf(float(award["current"]))), Money.digits(float(award["target"]))]), 14, _good() if earned else HarborKit.INK_DARK),
	]
	lines[1].add_theme_constant_override("line_spacing", -3)
	for lbl in lines:
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(lbl)
	return col


# --- Shared pieces ---

## "Sell catch worth $10 or more", ticked when done, with its progress.
func _todo(obj: Dictionary) -> VBoxContainer:
	var done := bool(obj["done"])
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	row.add_child(PaperKit.check(done, 22.0))
	var what := PaperKit.bold(str(obj["label"]), 16, HarborKit.INK_DARK, true)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(what)
	row.add_child(PaperKit.bold(_progress_text(obj), 16))
	if float(obj["target"]) > 1.0:
		col.add_child(PaperKit.progress(float(obj["current"]), float(obj["target"]), 12.0))
	return col


func _progress_text(obj: Dictionary) -> String:
	var current := floorf(float(obj["current"]))
	var target := float(obj["target"])
	if str(obj.get("kind", "")) == "sell_total":
		return Loc.f("%s of %s", [Money.text(current), Money.text(target)])
	return Loc.f("%s of %s", [Money.digits(current), Money.digits(target)])


func _goal_text(q: Dictionary, with_progress: bool = false) -> String:
	var parts: Array = []
	for obj: Dictionary in q["objectives"]:
		if with_progress and float(obj["target"]) > 1.0 and float(obj["current"]) > 0.0:
			parts.append(Loc.f("%s (%s)", [str(obj["label"]), _progress_text(obj)]))
		else:
			parts.append(str(obj["label"]))
	return Loc.join(", ", parts)


func _rewards(rewards: Dictionary, flow: bool = true) -> Container:
	var row: Container = HFlowContainer.new() if flow else HBoxContainer.new()
	row.name = "Rewards"
	if flow:
		row.add_theme_constant_override("h_separation", 12)
		row.add_theme_constant_override("v_separation", 4)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		row.add_theme_constant_override("separation", 12)
	if float(rewards.get("money", 0.0)) > 0.0:
		_prize(row, "coin", Money.text(float(rewards["money"])), "Money")
	if int(rewards.get("know_how", 0)) > 0:
		_prize(row, "book", str(int(rewards["know_how"])), "Know-how")
	if float(rewards.get("reputation", 0.0)) > 0.0:
		_prize(row, "star", "+%.2f" % sim.company.reputation_for(float(rewards["reputation"])), "Reputation")
	var hearts: Dictionary = rewards.get("hearts", {})
	for npc_id: String in hearts:
		_prize(row, "heart", sim.town.short_name(npc_id), Loc.f("Friendship with %s: +%.1f hearts", [sim.town.short_name(npc_id), float(hearts[npc_id])]))
	return row


func _prize(parent: Container, icon: String, text: String, tip: String) -> void:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 4)
	item.tooltip_text = tip
	item.mouse_filter = Control.MOUSE_FILTER_PASS
	item.add_child(make_icon_rect(icon, HarborKit.WARN_RED if icon == "heart" else Color(0, 0, 0, 0), 14.0))
	item.add_child(PaperKit.bold(text, 14))
	parent.add_child(item)


## Show it on the harbor screen, and go where it is done.
func _action_row(q: Dictionary, main: bool) -> HBoxContainer:
	var quest_id := str(q["id"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var shown := sim.quests.is_focused(quest_id)
	var pin := Button.new()
	pin.name = "PinQuest_%s" % quest_id
	pin.theme_type_variation = &"HarborButton"
	pin.text = "Shown on harbor screen" if shown else "Show on harbor screen"
	pin.icon = HudIcons.get_icon("tick" if shown else "pin", HarborKit.INK_DARK)
	pin.add_theme_constant_override("icon_max_width", 13)
	pin.toggle_mode = true
	pin.button_pressed = shown
	pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pin.tooltip_text = "The harbor screen shows this quest at the top left"
	HarborKit.compact_button(pin, 12.0, 4.0, 6.0)
	pin.add_theme_font_size_override("font_size", 14)
	pin.pressed.connect(func() -> void:
		sim.quests.focus_quest(quest_id)
		hud.refresh())
	row.add_child(pin)
	var gap := _gap(0.0)
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var next := QuestJump.first_open_objective(q)
	if not next.is_empty():
		var go := Button.new()
		go.name = "GoQuest_%s" % quest_id
		go.theme_type_variation = &"HarborMainButton" if main else &"HarborButton"
		go.text = QuestJump.action_text(sim, next)
		go.tooltip_text = str(QuestJump.resolve(sim, next).get("tooltip", ""))
		go.custom_minimum_size.y = 38.0
		go.pressed.connect(func() -> void: QuestJump.perform(hud, next))
		row.add_child(go)
	return row


func _giver_photo(q: Dictionary, px: Vector2, taped: bool = true) -> Control:
	var giver := str(q["giver"])
	var known := not sim.town.get_npc(giver).is_empty()
	var pic := PaperKit.photo(_giver_picture(q), sim.town.short_name(giver) if known else "", px, 3.0 if taped else 2.0, taped)
	pic.tooltip_text = str(sim.town.get_npc(giver).get("name", giver))
	return pic


## The giver's portrait; a contract comes from a buyer, who has none.
func _giver_picture(q: Dictionary) -> Texture2D:
	var npc := sim.town.get_npc(str(q["giver"]))
	return HudIcons.get_icon("market") if npc.is_empty() else sim.town.npc_portrait_texture(npc)


func _gap(height: float, width: float = 0.0) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(width, height)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


func _good() -> Color:
	return Color("#1B5A96") if panel_colorblind() else HarborKit.SAFE_GREEN


func _bad() -> Color:
	return Color("#8A4300") if panel_colorblind() else HarborKit.WARN_RED


# --- Drawn parts of the notebook ---

class LinedPage extends PanelContainer:
	const LINE := 29.0

	func _init() -> void:
		var sb := StyleBoxEmpty.new()
		sb.content_margin_left = 44.0 # off-scale: the red margin line
		sb.content_margin_top = 12.0
		sb.content_margin_right = 24.0
		sb.content_margin_bottom = 16.0
		add_theme_stylebox_override("panel", sb)

	func _draw() -> void:
		for i in range(2, -1, -1): # the pages below this one
			var sb := StyleBoxFlat.new()
			sb.bg_color = PaperKit.PAGE if i == 0 else PaperKit.PAGE.darkened(0.05 * i)
			sb.border_color = PaperKit.PAGE_EDGE
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(8)
			draw_style_box(sb, Rect2(0.0, 0.0, size.x - 5.0 + i * 2.5, size.y - 5.0 + i * 2.5))
		var y := 52.0
		while y < size.y - 14.0:
			draw_line(Vector2(6.0, y), Vector2(size.x - 8.0, y), Color(PaperKit.RULE, 0.42), 1.0)
			y += LINE
		draw_line(Vector2(34.0, 1.0), Vector2(34.0, size.y - 6.0), Color(PaperKit.MARGIN_RED, 0.75), 1.5)


class SpiralRings extends Control:
	const STEP := 30.0

	func _draw() -> void:
		var count := int((size.y - 24.0) / STEP)
		var first := (size.y - STEP * (count - 1)) * 0.5
		for i in count:
			var y := first + STEP * i
			draw_circle(Vector2(15.0, y + 5.0), 4.2, Color("#3B2A20"))
			var ring := PackedVector2Array()
			for step in 17:
				var a := lerpf(0.12 * PI, 1.72 * PI, step / 16.0)
				ring.append(Vector2(-7.0 + cos(a) * 23.0, y + sin(a) * 8.0))
			draw_polyline(ring, Color("#4B3010"), 6.0, true)
			draw_polyline(ring, Color("#C08D2C"), 3.8, true)
			var shine := ring.slice(8, 15)
			for j in shine.size():
				shine[j] += Vector2(0.0, -0.8)
			draw_polyline(shine, Color("#F4DB92"), 1.4, true)


class StepPath extends Control:
	var states: Array[String] = []

	func _draw() -> void:
		var r := 12.0
		var y := size.y * 0.5
		var step := (size.x - r * 2.0 - 4.0) / maxf(1.0, states.size() - 1)
		var font := HarborKit.font_hand()
		for i in states.size():
			var at := Vector2(size.x - r - 2.0 - step * (states.size() - 1 - i), y)
			if i > 0:
				draw_dashed_line(at + Vector2(-step + r + 2.0, 0.0), at + Vector2(-r - 2.0, 0.0), HarborKit.INK_DARK, 1.5, 6.0)
			match states[i]:
				"completed":
					draw_circle(at, r, Color("#FFFDF5"), true, -1.0, true)
					draw_arc(at, r, 0.0, TAU, 32, HarborKit.INK_DARK, 2.0, true)
					PaperKit.draw_tick(self, Rect2(at - Vector2(7, 7), Vector2(14, 14)), HarborKit.SAFE_GREEN, 3.0)
					continue
				"active":
					draw_circle(at, r + 2.0, HarborKit.SELECT_YELLOW, true, -1.0, true)
					draw_arc(at, r + 2.0, 0.0, TAU, 32, HarborKit.INK_DARK, 2.0, true)
				_:
					for part in 8:
						draw_arc(at, r, TAU * part / 8.0, TAU * (part + 0.6) / 8.0, 6, HarborKit.INK_DARK, 1.6, true)
			var text := str(i + 1)
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x
			draw_string(font, at + Vector2(-width * 0.5, 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, HarborKit.INK_DARK)


## An award: a perforated stamp when earned, else a dashed place with a pencil picture.
class Stamp extends Control:
	var earned := false
	var paper := Color.WHITE
	var tex: Texture2D
	var whole := false ## The picture fills the stamp.
	var tilt := 0.0

	func _draw() -> void:
		var card := Vector2(minf(100.0, size.x - 6.0), 67.0)
		var center := size * 0.5
		if not earned:
			var area := Rect2(center - card * 0.5, card)
			if tex != null:
				_picture(area.grow(-3.0), Color(1, 1, 1, 0.34))
			var corners := [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
			for i in 4:
				draw_dashed_line(corners[i], corners[(i + 1) % 4], HarborKit.INK_MUTED_DARK, 1.6, 5.0)
			return
		PaperKit.draw_sheet(self, Rect2(center - card * 0.5, card), tilt, PaperKit.NOTE_WHITE)
		draw_set_transform(center, tilt)
		var inner := Rect2(-card * 0.5, card).grow(-6.0)
		draw_rect(inner, paper)
		_picture(inner, Color.WHITE)
		var x := -card.x * 0.5 + 4.0
		while x < card.x * 0.5:
			draw_circle(Vector2(x, -card.y * 0.5), 1.9, PaperKit.PAGE)
			draw_circle(Vector2(x, card.y * 0.5), 1.9, PaperKit.PAGE)
			x += 6.0
		var y := -card.y * 0.5 + 4.0
		while y < card.y * 0.5:
			draw_circle(Vector2(-card.x * 0.5, y), 1.9, PaperKit.PAGE)
			draw_circle(Vector2(card.x * 0.5, y), 1.9, PaperKit.PAGE)
			y += 6.0
		var seal := card * 0.5 - Vector2(14, 14)
		draw_circle(seal, 14.0, PaperKit.NOTE_WHITE, true, -1.0, true)
		draw_arc(seal, 14.0, 0.0, TAU, 36, HarborKit.SAFE_GREEN, 2.0, true)
		PaperKit.draw_tick(self, Rect2(seal - Vector2(8, 8), Vector2(16, 16)), HarborKit.SAFE_GREEN, 3.4)
		draw_set_transform(Vector2.ZERO)

	func _picture(area: Rect2, tint: Color) -> void:
		var full := tex.get_size()
		if whole: # cut to the shape of the stamp
			var cut := area.size * minf(full.x / area.size.x, full.y / area.size.y)
			draw_texture_rect_region(tex, area, Rect2((full - cut) * 0.5, cut), tint)
			return
		var share := minf(area.size.x / full.x, area.size.y / full.y) * (1.35 if absf(full.x - full.y) < 1.0 else 1.0)
		draw_texture_rect(tex, Rect2(area.get_center() - full * share * 0.5, full * share), false, tint)


## Builds Option 1 (Segmented Tally Pips) for countable integer goals up to 10 steps,
## and falls back cleanly to a matching chunky recessed smooth bar above 10 steps.
static func make_progress_bar(current: float, target: float, accent_color: Color, is_done: bool, height: float = 10.0, gap: int = 5) -> Control:
	var tgt := maxf(1.0, target)
	var cur := clampf(current, 0.0, tgt)
	var tgt_int := int(round(tgt))
	var fill_col := HarborHUD.GOOD_GREEN if (is_done or cur >= tgt - 0.001) else accent_color
	var rad := int(ceil(height * 0.5))

	if tgt_int >= 1 and tgt_int <= 10 and absf(tgt - float(tgt_int)) < 0.01:
		var filled := tgt_int if (is_done or cur >= tgt - 0.001) else clampi(int(floor(cur + 0.0001)), 0, tgt_int)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", gap)
		for i in range(tgt_int):
			var seg := Panel.new()
			seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			seg.custom_minimum_size = Vector2(0, height)
			seg.add_theme_stylebox_override("panel", _tally_seg_style(fill_col, i < filled, rad))
			row.add_child(seg)
		return row

	var bar := ProgressBar.new()
	bar.max_value = tgt
	bar.value = cur
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(0, height)
	bar.add_theme_stylebox_override("background", _tally_seg_style(fill_col, false, rad))
	bar.add_theme_stylebox_override("fill", _tally_seg_style(fill_col, true, rad))
	return bar


static func _tally_seg_style(fill_color: Color, filled: bool, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if filled:
		sb.bg_color = fill_color
		sb.border_color = fill_color.darkened(0.24)
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 2
	else:
		sb.bg_color = Color(0.925, 0.886, 0.812, 1.0)
		sb.border_color = Color(0.816, 0.753, 0.647, 1.0)
		sb.border_width_left = 1
		sb.border_width_top = 2
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing_size = 1.1
	return sb
