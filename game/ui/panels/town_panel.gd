class_name TownPanel
extends HudPanel
## Lyngvik Town panel (#231) redesigned as the town square noticeboard:
## - Wood frame + barn-red plank roof header + shared timber tab strip + corkboard body
## - Townsfolk: 3x3 pinned polaroid photo grid + pinned cream paper detail card
## - Kitchen: pinned recipe & stove cards on corkboard (KitchenTab)
## - Notice Board: pinned delivery request notes on corkboard
## - Restoration: standing strip + 10-project list + interactive 3D map with pins 1-10
##   + before/after 3D previews (never displays best-ending requirements before ending).

const RULE_COLOR := Color(0.82, 0.74, 0.60, 0.75)
const TINT_BG := Color(0.96, 0.92, 0.84, 0.55)
const PIN_TEAL := Color("#3C899A")
const PIN_RED := Color("#C24412")
const PIN_GOLD := Color("#D9A436")
const PIN_CREAM := Color("#EDE4CF")
const TEAL_TAG := Color("#2B6E7A")
const PHOTO_BG := Color("#E5DEC9")
const CARD_BORDER := Color("#C5B496")

## Pella explains her kitchen the first time it opens (#299).
const KITCHEN_TALK := "pella_kitchen_intro"

const MAP_TEXTURE_PATH := "res://assets/town/lyngvik_map.png"

## Exact camera-projected normalized [0..1, 0..1] pin positions on lyngvik_map.png
## (derived from TownSet.PROJECT_SPOTS + HarborSet Lighthouse tower, lightly separated
## where adjacent terraces overlap vertically at 1280x720).
const PROJECT_PIN_UVS := {
	"pella_cafe": Vector2(0.410, 0.285),
	"lighthouse": Vector2(0.760, 0.598),
	"slipway": Vector2(0.147, 0.635),
	"fish_market_hall": Vector2(0.405, 0.425),
	"ice_house": Vector2(0.577, 0.425),
	"net_makers_cottage": Vector2(0.268, 0.190),
	"ferry_pier": Vector2(0.138, 0.785),
	"aquarium": Vector2(0.558, 0.285),
	"festival_stage": Vector2(0.375, 0.190),
	"boat_club": Vector2(0.722, 0.190),
}

var _tab: String = "npcs"
var _selected_npc: String = "pella"
var _selected_project: String = "pella_cafe"
var _kitchen_choice: Dictionary = {} # see KitchenTab.choice


func _init() -> void:
	panel_id = "town"


func setup(p_hud: HarborHUD, p_sim: HarborSim) -> void:
	super.setup(p_hud, p_sim)
	use_object_shell("cork", "red_roof", {"frame_pad": 10.0, "body_pad_x": 10.0, "body_pad_y": 8.0})


func get_title() -> String:
	return "Lyngvik Town"


func set_tab(tab_id: String) -> void:
	_tab = tab_id
	if visible:
		refresh()


func get_tab() -> String:
	return _tab


func select_npc(npc_id: String) -> void:
	if npc_id == "":
		return
	_selected_npc = npc_id
	if visible:
		refresh()


func get_selected_npc() -> String:
	return _selected_npc


func select_project(project_id: String) -> void:
	if project_id == "":
		return
	_selected_project = project_id
	if visible:
		refresh()


func get_selected_project() -> String:
	return _selected_project


## Switches to Townsfolk, selects the NPC so Talk/Gift buttons show immediately,
## and pulses their polaroid card.
func focus_npc(npc_id: String) -> void:
	_tab = "npcs"
	if npc_id != "":
		_selected_npc = npc_id
	if visible:
		refresh()
		if npc_id != "":
			QuestJump.scroll_and_pulse.call_deferred(self, "NpcCard_%s" % npc_id)


## Opens the Kitchen with one recipe's card unfolded.
func focus_recipe(recipe_id: String) -> void:
	_tab = "kitchen"
	_kitchen_choice = {"recipe": recipe_id}
	if visible:
		refresh()
		QuestJump.scroll_and_pulse.call_deferred(self, "Recipe_%s" % recipe_id if recipe_id != "" else "KitchenTab")


## Switches to Restoration, selects the project so its Restore button shows immediately,
## and pulses its project row.
func focus_project(project_id: String) -> void:
	_tab = "town"
	if project_id != "":
		_selected_project = project_id
	if visible:
		refresh()
		if project_id != "":
			_reveal_project_row.call_deferred(project_id)
			QuestJump.scroll_and_pulse.call_deferred(self, "ProjectCard_%s" % project_id)


func _reveal_project_row(project_id: String) -> void:
	await get_tree().process_frame
	var list_scroll := find_child("ProjectListScroll", true, false) as ScrollContainer
	var card := find_child("ProjectCard_%s" % project_id, true, false) as Control
	if list_scroll != null and card != null:
		list_scroll.ensure_control_visible(card)


func _state_signature() -> String:
	if sim == null or sim.town == null:
		return ""
	var parts := PackedStringArray([
		sim.view_harbor().id, _tab, _selected_npc, _selected_project,
		"%.2f" % sim.money, "%.2f" % sim.reputation, str(sim.calendar.total_days),
		sim.story.ending_reached, str(sim.story.ng_plus_count), "1" if sim.story.buyout_accepted else "0",
		str(sim.story.flags), str(sim.inventory.to_dict()),
		"1" if sim.company.has_active_loan() else "0",
		"%.2f" % sim.company.get_total_debt(), str(sim.unlocks.to_dict()),
		"1" if panel_colorblind() else "0", panel_locale(),
	])
	match _tab:
		"npcs":
			parts.append("n:%s" % str(sim.town.get_npcs(false)))
			parts.append("t:%s" % str(sim.town.to_dict()))
			for n in sim.town.get_npcs(false):
				parts.append("m:" + sim.talk.mark_of(str(n["id"])))
			for cr: Dictionary in sim.cold_store:
				parts.append("cs:%d:%s:%s" % [int(cr.get("id", 0)), str(cr.get("species_id", "")), str(cr.get("grade", ""))])
		"kitchen":
			parts.append("k:%s:%s:%s" % [
				str(_kitchen_choice), str(sim.kitchen.to_dict()), str(sim.town.to_dict()),
			])
		"board":
			parts.append("bo:%s" % str(sim.quests.get_board_offers()))
			parts.append("ex:%d:%s" % [sim.quests.expired_log.size(), str(sim.quests.expired_log)])
			parts.append("q:%s" % str(sim.quests.quest_states))
		"town":
			parts.append("meters:%s" % str(sim.story.get_ending_meters()))
			for p: Dictionary in sim.town.get_projects():
				parts.append("p:%s:%s" % [str(p.get("id", "")), str(p)])
			parts.append("ch:%d|tier:%d|sea:%.1f" % [sim.story.completed_chapters.size(), sim.get_harbor_tier(), sim.ecology.get_sea_health() if sim.ecology != null else 100.0])
	return "|".join(parts)


func _build(_box: VBoxContainer) -> void:
	_clear_slot(top_slot)
	_clear_slot(bottom_slot)
	if bottom_slot != null:
		bottom_slot.visible = false
	_build_tab_bar()
	content.add_theme_constant_override("separation", 8)
	match _tab:
		"npcs":
			_build_npcs_tab()
		"kitchen":
			if sim.kitchen.closed_reason() == "" and sim.kitchen.cooked.is_empty() and not sim.story.has_seen_dialogue(KITCHEN_TALK):
				sim.story.request_dialogue.call_deferred(KITCHEN_TALK)
			var kitchen := KitchenTab.new()
			content.add_child(kitchen)
			kitchen.setup(hud, sim, _kitchen_choice)
		"board":
			_build_board_tab()
		"town":
			_build_town_tab()


func _clear_slot(slot: VBoxContainer) -> void:
	if slot == null:
		return
	for c in slot.get_children():
		slot.remove_child(c)
		c.queue_free()


func _build_tab_bar() -> void:
	var host: VBoxContainer = top_slot if top_slot != null else content
	var tabs := [
		["npcs", "Townsfolk"],
		["kitchen", "Kitchen"],
		["board", "Notice Board"],
		["town", "Restoration"],
	]
	var strip := HarborKit.make_tab_strip(tabs, _tab, func(tid: String) -> void:
		set_tab(tid)
	, "TownTab")
	if strip.get_child_count() > 0:
		strip.get_child(0).name = "TownTabs"
	host.add_child(strip)


# ==================================================================== NPCS ===

func _build_npcs_tab() -> void:
	var npcs := sim.town.get_npcs(false)
	if npcs.is_empty():
		return
	var selected_dict: Dictionary = npcs[0]
	var found := false
	for npc: Dictionary in npcs:
		if str(npc.get("id", "")) == _selected_npc:
			selected_dict = npc
			found = true
			break
	if not found:
		_selected_npc = str(selected_dict.get("id", ""))

	var split := HBoxContainer.new()
	split.name = "TownsfolkSplit"
	split.add_theme_constant_override("separation", 10)
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(split)

	# Left column: 3x3 pinned polaroid grid + legend strip
	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(246, 0)
	left_col.add_theme_constant_override("separation", 6)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(left_col)

	var grid := GridContainer.new()
	grid.name = "NpcPhotoGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(grid)

	for npc: Dictionary in npcs:
		grid.add_child(_build_npc_polaroid(npc, str(npc.get("id", "")) == _selected_npc))

	left_col.add_child(_build_npc_legend())

	# Right column: pinned cream paper detail card for selected NPC
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(right_col)
	right_col.add_child(_build_npc_detail_card(selected_dict))


func _build_npc_polaroid(npc: Dictionary, selected: bool) -> Control:
	var nid := str(npc.get("id", ""))
	var hearts := float(npc.get("hearts", 0.0))
	var talked_today := bool(npc.get("talked_today", false))
	var gifted_today := bool(npc.get("gifted_today", false))
	var has_fav := (not gifted_today) and _has_favorite_fish_in_store(nid)

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card_sb := get_cached_style("polaroid_card", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = HarborKit.PAPER_BG
		s.border_color = CARD_BORDER
		s.set_border_width_all(1)
		s.set_corner_radius_all(3)
		s.content_margin_left = 4.0
		s.content_margin_right = 4.0
		s.content_margin_top = 6.0
		s.content_margin_bottom = 4.0
		return s
	)
	card.add_theme_stylebox_override("panel", card_sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vb)

	# Photo box with portrait + bottom corner status badges
	var photo := PanelContainer.new()
	photo.custom_minimum_size = Vector2(0, 62)
	photo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var photo_sb := get_cached_style("polaroid_photo", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = PHOTO_BG
		s.border_color = Color("#D2C6AF")
		s.set_border_width_all(1)
		s.set_corner_radius_all(2)
		s.content_margin_left = 1.0
		s.content_margin_right = 1.0
		s.content_margin_top = 1.0
		s.content_margin_bottom = 1.0
		return s
	)
	photo.add_theme_stylebox_override("panel", photo_sb)
	vb.add_child(photo)

	var pic := TextureRect.new()
	pic.texture = sim.town.npc_portrait_texture(npc)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.add_child(pic)

	var mark := str(Townsfolk.MARKS.get(sim.talk.mark_of(nid), ""))
	if mark != "":
		var ml := Label.new()
		ml.name = "Mark"
		ml.text = mark
		ml.size_flags_horizontal = Control.SIZE_SHRINK_END
		ml.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		ml.add_theme_font_override("font", HarborKit.font_heading())
		ml.add_theme_font_size_override("font_size", 24)
		ml.add_theme_color_override("font_color", HarborHUD.ACCENT_ORANGE)
		ml.add_theme_color_override("font_outline_color", HarborKit.PAPER_BG)
		ml.add_theme_constant_override("outline_size", 8)
		photo.add_child(ml)
	if not talked_today or has_fav:
		var overlay := Control.new()
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		photo.add_child(overlay)
		if not talked_today:
			var tb := _status_corner_badge("talk")
			tb.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
			tb.offset_left = 1.0
			tb.offset_top = -17.0
			tb.offset_right = 17.0
			tb.offset_bottom = -1.0
			overlay.add_child(tb)
		if has_fav:
			var gb := _status_corner_badge("gift")
			gb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			gb.offset_left = -17.0
			gb.offset_top = -17.0
			gb.offset_right = -1.0
			gb.offset_bottom = -1.0
			overlay.add_child(gb)

	var name_lbl := Label.new()
	name_lbl.text = sim.town.short_name(nid)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_override("font", HarborKit.font_heading())
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(name_lbl)

	var hrow := HBoxContainer.new()
	hrow.alignment = BoxContainer.ALIGNMENT_CENTER
	hrow.add_theme_constant_override("separation", 3)
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hrow)

	var hic := HudPanel.make_icon_rect("heart" if hearts >= 1.0 else "heart_empty", HarborKit.WARN_RED if hearts >= 1.0 else Color("#73665A"), 11.0)
	hrow.add_child(hic)

	var hlbl := Label.new()
	hlbl.text = "%.1f" % hearts
	hlbl.add_theme_font_override("font", HarborKit.font_heading())
	hlbl.add_theme_font_size_override("font_size", 11)
	hlbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	hlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(hlbl)

	# Full-rect transparent hit button for mouse click + keyboard focus
	var hit := Button.new()
	hit.name = "NpcHit_%s" % nid
	hit.text = ""
	hit.tooltip_text = str(npc.get("name", nid))
	var empty_sb := get_cached_style("polaroid_hit_empty", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0, 0, 0, 0)
		s.set_corner_radius_all(3)
		return s
	)
	var hover_sb := get_cached_style("polaroid_hit_hover", func() -> StyleBox:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.11, 0.17, 0.19, 0.10)
		s.border_color = HarborKit.INK_DARK
		s.set_border_width_all(2)
		s.set_corner_radius_all(3)
		return s
	)
	hit.add_theme_stylebox_override("normal", empty_sb)
	hit.add_theme_stylebox_override("hover", hover_sb)
	hit.add_theme_stylebox_override("pressed", hover_sb)
	hit.add_theme_stylebox_override("hover_pressed", hover_sb)
	hit.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	hit.pressed.connect(func() -> void: select_npc(nid))
	card.add_child(hit)

	# Selection wrapper: yellow frame #F0C44C + dark edge #1C2B30 + circular tick badge
	var wrapped := HarborKit.make_selection_wrapper(card, selected)
	wrapped.name = "NpcCard_%s" % nid
	wrapped.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Centered pushpin at the top edge
	var pin_layer := Control.new()
	pin_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pin := HarborKit.make_pin(PIN_TEAL, 12.0)
	pin.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pin.offset_left = -6.0
	pin.offset_top = -3.0
	pin.offset_right = 6.0
	pin.offset_bottom = 9.0
	pin_layer.add_child(pin)
	wrapped.add_child(pin_layer)

	return wrapped


func _status_corner_badge(icon_name: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(16, 16)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = HarborKit.PAPER_BG
	sb.border_color = HarborKit.INK_DARK
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 2.0
	sb.content_margin_right = 2.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	pc.add_theme_stylebox_override("panel", sb)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, HarborKit.INK_DARK)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(ic)
	return pc


func _build_npc_legend() -> PanelContainer:
	var strip := PanelContainer.new()
	strip.name = "TownsfolkLegend"
	strip.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 8.0, 5.0))
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 4)
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(flow)
	_legend_item(flow, "talk", "Not talked today")
	_legend_item(flow, "gift", "Has a gift")
	return strip


func _legend_item(parent: Node, icon_name: String, label_txt: String) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(hb)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name, HarborKit.INK_DARK)
	ic.custom_minimum_size = Vector2(13, 13)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.add_theme_font_override("font", HarborKit.font_heading())
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)


func _build_npc_detail_card(npc: Dictionary) -> Control:
	var nid := str(npc.get("id", ""))
	var hearts := float(npc.get("hearts", 0.0))
	var hearts_int := int(floor(hearts))

	var sheet := HarborKit.make_pinned_paper(PIN_TEAL, 11.0, 9.0)
	var root_ctrl := sheet["root"] as Control
	root_ctrl.name = "NpcDetailCard"
	root_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := sheet["body"] as VBoxContainer
	body.add_theme_constant_override("separation", 7)

	# Top row: portrait + name + role + 5 hearts
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 9)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(top)

	var pframe := PanelContainer.new()
	pframe.custom_minimum_size = Vector2(68, 68)
	pframe.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = PHOTO_BG
	fsb.border_color = CARD_BORDER
	fsb.set_border_width_all(1)
	fsb.set_corner_radius_all(4)
	fsb.content_margin_left = 2.0
	fsb.content_margin_right = 2.0
	fsb.content_margin_top = 2.0
	fsb.content_margin_bottom = 2.0
	pframe.add_theme_stylebox_override("panel", fsb)
	top.add_child(pframe)

	var pic := TextureRect.new()
	pic.texture = sim.town.npc_portrait_texture(npc)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pframe.add_child(pic)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(info)

	var name_lbl := Label.new()
	name_lbl.text = str(npc.get("name", nid))
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_font_override("font", HarborKit.font_alfa())
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	info.add_child(name_lbl)

	var role_lbl := Label.new()
	role_lbl.text = str(npc.get("role", ""))
	role_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role_lbl.add_theme_font_override("font", HarborKit.font_body())
	role_lbl.add_theme_font_size_override("font_size", 12)
	role_lbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
	info.add_child(role_lbl)

	var hrow := HarborKit.make_hearts_row(hearts, 5, 13.0)
	hrow.name = "NpcHearts_%s" % nid
	info.add_child(hrow)

	var hnum := Label.new()
	hnum.text = Loc.f("%.1f of 5", hearts)
	hnum.add_theme_font_override("font", HarborKit.font_heading())
	hnum.add_theme_font_size_override("font_size", 11)
	hnum.add_theme_color_override("font_color", HarborKit.INK_DARK)
	info.add_child(hnum)

	# Framed next-heart bonus box
	var milestone := _next_heart_milestone(npc, hearts_int)
	var bonus_box := PanelContainer.new()
	bonus_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color("#FBF7EC")
	bsb.border_color = TEAL_TAG
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(5)
	bsb.content_margin_left = 8.0
	bsb.content_margin_right = 8.0
	bsb.content_margin_top = 6.0
	bsb.content_margin_bottom = 6.0
	bonus_box.add_theme_stylebox_override("panel", bsb)
	body.add_child(bonus_box)

	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 2)
	bvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bonus_box.add_child(bvb)

	var bhead := HBoxContainer.new()
	bhead.add_theme_constant_override("separation", 5)
	bhead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bvb.add_child(bhead)

	var bhic := TextureRect.new()
	bhic.texture = HudIcons.get_icon("heart", HarborKit.WARN_RED)
	bhic.custom_minimum_size = Vector2(12, 12)
	bhic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bhic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bhic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bhic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bhead.add_child(bhic)

	var btitle := Label.new()
	btitle.text = str(milestone["title"])
	btitle.add_theme_font_override("font", HarborKit.font_heading())
	btitle.add_theme_font_size_override("font_size", 12)
	btitle.add_theme_color_override("font_color", HarborKit.INK_DARK)
	bhead.add_child(btitle)

	var bdesc := Label.new()
	bdesc.text = str(milestone["body"])
	bdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bdesc.add_theme_font_override("font", HarborKit.font_body())
	bdesc.add_theme_font_size_override("font_size", 12)
	bdesc.add_theme_color_override("font_color", HarborKit.INK_DARK)
	bvb.add_child(bdesc)

	# Handwritten catch reaction (or NPC bio) in Patrick Hand
	var reaction: String = sim.town.get_npc_catch_reaction(nid)
	var quote := Label.new()
	quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quote.add_theme_font_override("font", HarborKit.font_hand())
	quote.add_theme_font_size_override("font_size", 15)
	quote.add_theme_color_override("font_color", HarborKit.INK_DARK)
	if reaction != "":
		quote.name = "NpcCatchReaction_%s" % nid
		quote.text = Loc.f("\"%s\"", reaction)
	else:
		quote.text = str(npc.get("bio", ""))
	body.add_child(quote)

	# Loves: favorite 3D fish sprites with species names underneath
	var favs: Array = npc.get("favorite_fish", []) as Array
	if not favs.is_empty():
		var loves_hdr := Label.new()
		loves_hdr.text = "Loves"
		loves_hdr.add_theme_font_override("font", HarborKit.font_alfa())
		loves_hdr.add_theme_font_size_override("font_size", 13)
		loves_hdr.add_theme_color_override("font_color", HarborKit.INK_DARK)
		body.add_child(loves_hdr)

		var frow := HBoxContainer.new()
		frow.add_theme_constant_override("separation", 6)
		frow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(frow)

		for fsp: Variant in favs:
			var sp := sim.species_db.get_by_id(str(fsp))
			var sp_name := str(sp.get("name", str(fsp).capitalize()))
			var sprite_path := str(sp.get("sprite", ""))
			var fcol := VBoxContainer.new()
			fcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			fcol.add_theme_constant_override("separation", 2)
			fcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frow.add_child(fcol)

			var fwrap := Control.new()
			fwrap.custom_minimum_size = Vector2(54, 28)
			fwrap.clip_contents = true
			fwrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			fwrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fcol.add_child(fwrap)

			var ftex := TextureRect.new()
			if sprite_path != "" and ResourceLoader.exists(sprite_path):
				ftex.texture = load(sprite_path) as Texture2D
			else:
				ftex.texture = HudIcons.get_icon("fish", HarborKit.INK_DARK)
			ftex.set_anchors_preset(Control.PRESET_CENTER)
			ftex.offset_left = -28.0
			ftex.offset_right = 28.0
			ftex.offset_top = -28.0
			ftex.offset_bottom = 28.0
			ftex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ftex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ftex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fwrap.add_child(ftex)

			var fn := Label.new()
			fn.text = sp_name
			fn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			fn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			fn.add_theme_font_override("font", HarborKit.font_heading())
			fn.add_theme_font_size_override("font_size", 11)
			fn.add_theme_color_override("font_color", HarborKit.INK_DARK)
			fcol.add_child(fn)

	# Full-width Talk button (cream HarborButton)
	var talk_btn := Button.new()
	talk_btn.name = "TalkBtn_%s" % nid
	talk_btn.text = "Talk"
	talk_btn.theme_type_variation = &"HarborButton"
	talk_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talk_btn.custom_minimum_size = Vector2(0, 32)
	talk_btn.tooltip_text = "You already chatted today. Gifts and requests build friendship faster." \
		if bool(npc.get("talked_today", false)) else "The first chat of the day brings you a little closer."
	talk_btn.pressed.connect(func() -> void:
		sim.talk.talk_to(nid)
		hud.refresh()
	)
	body.add_child(talk_btn)

	# Full-width Gift button (orange HarborMainButton ONLY for a favorite fish)
	var gift_btn := Button.new()
	gift_btn.name = "GiftBtn_%s" % nid
	gift_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gifted_today := bool(npc.get("gifted_today", false))
	var gift_crate := sim.town.best_gift_crate(nid)
	if gifted_today:
		gift_btn.theme_type_variation = &"HarborButton"
		gift_btn.text = "Gifted today"
		gift_btn.custom_minimum_size = Vector2(0, 34)
		gift_btn.disabled = true
		gift_btn.tooltip_text = "Come back tomorrow with another fish."
	elif gift_crate.is_empty():
		gift_btn.theme_type_variation = &"HarborButton"
		gift_btn.text = "No fresh fish to gift"
		gift_btn.custom_minimum_size = Vector2(0, 34)
		gift_btn.disabled = true
		gift_btn.tooltip_text = "Catch a fresh fish for the Cold Store to give a gift."
	else:
		var sp_name := str(gift_crate.get("species_name", "fish"))
		var is_fav := sim.town.is_favorite_fish(nid, str(gift_crate.get("species_id", "")))
		gift_btn.tooltip_text = "Favorite fish gives +1.0 heart; other fresh fish give +0.35."
		if is_fav:
			gift_btn.theme_type_variation = &"HarborMainButton"
			gift_btn.text = ""
			gift_btn.custom_minimum_size = Vector2(0, 46)
			var gvb := VBoxContainer.new()
			gvb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			gvb.alignment = BoxContainer.ALIGNMENT_CENTER
			gvb.add_theme_constant_override("separation", 0)
			gvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gift_btn.add_child(gvb)

			var gmain := Label.new()
			gmain.text = Loc.f("Gift %s", sp_name)
			gmain.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			gmain.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			gmain.add_theme_font_override("font", HarborKit.font_alfa())
			gmain.add_theme_font_size_override("font_size", 15)
			gmain.add_theme_color_override("font_color", Color.WHITE)
			gmain.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gvb.add_child(gmain)

			var gsub_row := HBoxContainer.new()
			gsub_row.alignment = BoxContainer.ALIGNMENT_CENTER
			gsub_row.add_theme_constant_override("separation", 4)
			gsub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gvb.add_child(gsub_row)

			var ghic := TextureRect.new()
			ghic.texture = HudIcons.get_icon("heart", Color.WHITE)
			ghic.custom_minimum_size = Vector2(11, 11)
			ghic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ghic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ghic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ghic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gsub_row.add_child(ghic)

			var gsub := Label.new()
			gsub.text = "Favorite, +1 heart"
			gsub.add_theme_font_override("font", HarborKit.font_heading())
			gsub.add_theme_font_size_override("font_size", 11)
			gsub.add_theme_color_override("font_color", Color(1.0, 0.96, 0.90))
			gsub.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gsub_row.add_child(gsub)
		else:
			gift_btn.theme_type_variation = &"HarborButton"
			gift_btn.text = Loc.f("Gift %s", sp_name)
			gift_btn.custom_minimum_size = Vector2(0, 34)
		var cid := int(gift_crate.get("id", -1))
		gift_btn.pressed.connect(func() -> void:
			var r := sim.town.gift_fish(nid, cid)
			if bool(r.get("ok", false)):
				var msg := Loc.f("%s loved the %s (+%.2f heart)", [str(r["npc_name"]), str(r["species_name"]), float(r["delta"])]) if bool(r["favorite"]) else Loc.f("Gifted %s to %s (+%.2f heart)", [str(r["species_name"]), str(r["npc_name"]), float(r["delta"])])
				hud.show_toast(msg)
			else:
				hud.show_toast(str(r.get("reason", "Could not gift fish.")))
			hud.refresh()
		)
	body.add_child(gift_btn)

	return root_ctrl


func _next_heart_milestone(npc: Dictionary, hearts_int: int) -> Dictionary:
	var unlocks: Variant = npc.get("heart_unlocks", {})
	if typeof(unlocks) == TYPE_DICTIONARY:
		var dict := unlocks as Dictionary
		var best_h := 999
		var best_txt := ""
		for raw_k: Variant in dict.keys():
			var h_req := int(str(raw_k))
			if h_req > hearts_int and h_req < best_h:
				best_h = h_req
				best_txt = str(dict[raw_k])
		if best_h < 999:
			var title := Loc.f("At %d heart", best_h) if best_h == 1 else Loc.f("At %d hearts", best_h)
			return {"title": title, "body": best_txt}
	return {"title": "Active bonus", "body": str(npc.get("bonus_active", npc.get("heart_bonus_short", "")))}


func _has_favorite_fish_in_store(npc_id: String) -> bool:
	for c: Dictionary in sim.inventory.cold_store:
		if sim.town.is_favorite_fish(npc_id, str(c.get("species_id", ""))):
			return true
	return false


# ============================================================ NOTICE BOARD ===

func _build_board_tab() -> void:
	var offers := sim.quests.get_board_offers()
	var intro_sheet := HarborKit.make_pinned_paper(PIN_CREAM, 12.0, 8.0)
	var intro_body := intro_sheet["body"] as VBoxContainer
	var note := Label.new()
	note.text = "Fresh requests post weekly. Missed deadlines expire and rotate back into the harbor board."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_override("font", HarborKit.font_hand())
	note.add_theme_font_size_override("font_size", 16)
	note.add_theme_color_override("font_color", HarborKit.INK_DARK)
	intro_body.add_child(note)
	content.add_child(intro_sheet["root"] as Control)

	if offers.is_empty():
		var empty_sheet := HarborKit.make_pinned_paper(PIN_TEAL, 12.0, 10.0)
		var eb := empty_sheet["body"] as VBoxContainer
		var elbl := Label.new()
		elbl.text = "The notice board is quiet today. Advance a few days for fresh requests."
		elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elbl.add_theme_font_override("font", HarborKit.font_body())
		elbl.add_theme_font_size_override("font_size", 13)
		elbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
		eb.add_child(elbl)
		content.add_child(empty_sheet["root"] as Control)

	var pin_palette: Array[Color] = [PIN_RED, PIN_TEAL, PIN_GOLD]
	for idx in range(offers.size()):
		var offer: Dictionary = offers[idx]
		var oid := str(offer.get("id", ""))
		var sheet := HarborKit.make_pinned_paper(pin_palette[idx % pin_palette.size()], 12.0, 9.0)
		var root_note := sheet["root"] as Control
		root_note.name = "BoardOffer_%s" % oid
		var vb := sheet["body"] as VBoxContainer
		vb.add_theme_constant_override("separation", 5)

		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		vb.add_child(head)
		var npc := sim.town.get_npc(str(offer.get("giver", "")))
		var tl := Label.new()
		tl.text = str(offer.get("title", oid))
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.add_theme_font_override("font", HarborKit.font_alfa())
		tl.add_theme_font_size_override("font_size", 15)
		tl.add_theme_color_override("font_color", HarborKit.INK_DARK)
		head.add_child(tl)

		var dleft := int(offer.get("days_left", 0))
		var urgent := dleft <= 2
		var dl := Label.new()
		dl.text = Loc.f("%dd left", dleft)
		dl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		dl.add_theme_font_override("font", HarborKit.font_heading())
		dl.add_theme_font_size_override("font_size", 12)
		dl.add_theme_color_override("font_color", _bad_color() if urgent else HarborKit.INK_MUTED_DARK)
		head.add_child(dl)

		var giver_lbl := Label.new()
		giver_lbl.text = Loc.f("From %s", str(npc.get("name", str(offer.get("giver", "Town")))))
		giver_lbl.add_theme_font_override("font", HarborKit.font_hand())
		giver_lbl.add_theme_font_size_override("font_size", 15)
		giver_lbl.add_theme_color_override("font_color", TEAL_TAG)
		vb.add_child(giver_lbl)

		var desc := Label.new()
		desc.text = str(offer.get("description", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_override("font", HarborKit.font_body())
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", HarborKit.INK_DARK)
		vb.add_child(desc)

		vb.add_child(HarborKit.make_dashed_divider(CARD_BORDER))

		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 12)
		vb.add_child(foot)
		var rew: Dictionary = offer.get("rewards", {}) as Dictionary
		if float(rew.get("money", 0.0)) > 0.0:
			_inline_metric(foot, "coin", Money.text(float(rew["money"])), _good_color(), true)
		if int(rew.get("know_how", 0)) > 0:
			_inline_metric(foot, "book", Loc.f("%d KH", int(rew["know_how"])), TEAL_TAG, false)
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(sp)
		var acc := Button.new()
		acc.name = "AcceptOffer_%s" % oid
		acc.text = "Accept"
		acc.theme_type_variation = &"HarborButton"
		acc.custom_minimum_size = Vector2(88, 30)
		acc.pressed.connect(func() -> void:
			var r := sim.quests.accept_board_offer(oid)
			if bool(r.get("ok", false)):
				hud.show_toast(Loc.f("Accepted request: %s", str(offer.get("title", oid))))
			else:
				hud.show_toast(str(r.get("reason", "Could not accept request.")))
			hud.refresh()
		)
		foot.add_child(acc)
		content.add_child(root_note)

	if not sim.quests.expired_log.is_empty():
		var exp_sheet := HarborKit.make_pinned_paper(PIN_CREAM, 12.0, 8.0)
		var exb := exp_sheet["body"] as VBoxContainer
		var eh := Label.new()
		eh.text = "Recently expired"
		eh.add_theme_font_override("font", HarborKit.font_heading())
		eh.add_theme_font_size_override("font_size", 12)
		eh.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
		exb.add_child(eh)
		for ex: Dictionary in sim.quests.expired_log:
			var el := Label.new()
			el.text = Loc.f("%s: %s", [str(ex.get("title", "Request")), str(ex.get("reason", "Expired."))])
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			el.add_theme_font_override("font", HarborKit.font_body())
			el.add_theme_font_size_override("font_size", 11)
			el.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
			exb.add_child(el)
		content.add_child(exp_sheet["root"] as Control)


# ============================================================= RESTORATION ===

func _build_town_tab() -> void:
	var meters := sim.story.get_ending_meters()
	var projects := sim.town.get_projects()
	projects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 0)) < int(b.get("order", 0))
	)

	var selected_proj: Dictionary = projects[0] if not projects.is_empty() else {}
	var found := false
	for p: Dictionary in projects:
		if str(p.get("id", "")) == _selected_project:
			selected_proj = p
			found = true
			break
	if not found and not projects.is_empty():
		_selected_project = str(selected_proj.get("id", ""))

	# Top cream paper standing strip (EndingMeters)
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 10.0, 6.0))
	content.add_child(strip)

	var grid := HBoxContainer.new()
	grid.name = "EndingMeters"
	grid.add_theme_constant_override("separation", 8)
	strip.add_child(grid)

	var title_lbl := Label.new()
	title_lbl.text = "Town today"
	title_lbl.custom_minimum_size = Vector2(46, 0)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.add_theme_font_override("font", HarborKit.font_heading())
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	grid.add_child(title_lbl)

	_standing_metric(grid, "%.1f" % float(meters["reputation"]), Loc.f("of %d", 5), "Reputation")
	_vrule(grid)
	_standing_metric(grid, "%d" % int(meters["restoration"]), Loc.f("of %d", int(meters["restoration_max"])), "Restored")
	_vrule(grid)
	_standing_metric(grid, "%d%%" % int(round(float(meters["sea_health"]))), "", "Sea health")

	if sim.story.is_buyout_open():
		var bbtn := Button.new()
		bbtn.name = "BuyoutOfferBtn"
		bbtn.text = "Buyout offer"
		bbtn.theme_type_variation = &"HarborButton"
		bbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bbtn.custom_minimum_size = Vector2(0, 30)
		bbtn.add_theme_font_size_override("font_size", 12)
		bbtn.tooltip_text = "Read Calder Voss's offer for the bay again."
		bbtn.pressed.connect(func() -> void:
			sim.story.request_buyout_offer()
		)
		grid.add_child(bbtn)
	elif bool(meters["buyout_accepted"]):
		var sold_lbl := Label.new()
		sold_lbl.text = "Sold"
		sold_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sold_lbl.add_theme_font_override("font", HarborKit.font_heading())
		sold_lbl.add_theme_font_size_override("font_size", 12)
		sold_lbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
		grid.add_child(sold_lbl)

	# Post-ending banner ONLY after the story has ended (never reveal best-ending criteria beforehand!)
	var ending_id := str(meters.get("ending_reached", ""))
	var has_loan := sim.company != null and sim.company.has_active_loan()
	var has_ng := sim.story != null and sim.story.ng_plus_count > 0
	if ending_id != "" or has_loan or has_ng:
		var status_strip := PanelContainer.new()
		status_strip.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 10.0, 5.0))
		content.add_child(status_strip)
		var svb := VBoxContainer.new()
		svb.add_theme_constant_override("separation", 2)
		status_strip.add_child(svb)
		if ending_id != "":
			var guide := Label.new()
			guide.name = "EndingGuide"
			guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			guide.add_theme_font_override("font", HarborKit.font_heading())
			guide.add_theme_font_size_override("font_size", 12)
			guide.text = Loc.f("The story is told: %s", str(sim.story.last_ending_result.get("title", "Lyngvik")))
			guide.add_theme_color_override("font_color", HarborKit.INK_DARK)
			svb.add_child(guide)
		if has_loan:
			var loan_lbl := Label.new()
			loan_lbl.name = "ActiveLoanStatus"
			loan_lbl.text = Loc.f("Bank loan balance: $%.0f remaining", sim.company.get_total_debt())
			loan_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			loan_lbl.add_theme_font_override("font", HarborKit.font_heading())
			loan_lbl.add_theme_font_size_override("font_size", 11)
			loan_lbl.add_theme_color_override("font_color", HarborKit.ORANGE_MAIN)
			svb.add_child(loan_lbl)
		if has_ng:
			var ng_lbl := Label.new()
			ng_lbl.text = Loc.f("New Game+ Cycle %d (journal and perks carried over)", sim.story.ng_plus_count)
			ng_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ng_lbl.add_theme_font_override("font", HarborKit.font_body())
			ng_lbl.add_theme_font_size_override("font_size", 11)
			ng_lbl.add_theme_color_override("font_color", TEAL_TAG)
			svb.add_child(ng_lbl)

	# 2-column split on the corkboard: left 10-project list, right map + detail card
	var split := HBoxContainer.new()
	split.name = "RestorationSplit"
	split.add_theme_constant_override("separation", 8)
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(split)

	# Left column: scrollable cream paper list of all 10 projects
	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(266, 356)
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 4.0, 4.0))
	split.add_child(list_panel)

	var list_scroll := ScrollContainer.new()
	list_scroll.name = "ProjectListScroll"
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.follow_focus = true
	list_scroll.mouse_force_pass_scroll_events = false
	list_panel.add_child(list_scroll)

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 0)
	list_scroll.add_child(list_vb)

	for i in range(projects.size()):
		var proj: Dictionary = projects[i]
		var pid := str(proj.get("id", ""))
		list_vb.add_child(_build_project_list_row(proj, pid == _selected_project, i < projects.size() - 1))

	# Right column: map frame + before/after detail card
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 4)
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(right_col)

	right_col.add_child(_build_restoration_map(projects))
	if not selected_proj.is_empty():
		right_col.add_child(_build_project_detail_card(selected_proj))


func _standing_metric(parent: Node, big_val: String, suffix_txt: String, caption_txt: String) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(vb)

	var val_row := HBoxContainer.new()
	val_row.alignment = BoxContainer.ALIGNMENT_CENTER
	val_row.add_theme_constant_override("separation", 3)
	val_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(val_row)

	var vl := Label.new()
	vl.text = big_val
	vl.add_theme_font_override("font", HarborKit.font_alfa())
	vl.add_theme_font_size_override("font_size", 15)
	vl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	val_row.add_child(vl)

	if suffix_txt != "":
		var sl := Label.new()
		sl.text = suffix_txt
		sl.size_flags_vertical = Control.SIZE_SHRINK_END
		sl.add_theme_font_override("font", HarborKit.font_heading())
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", HarborKit.INK_DARK)
		val_row.add_child(sl)

	var cap := Label.new()
	cap.text = caption_txt
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_override("font", HarborKit.font_body())
	cap.add_theme_font_size_override("font_size", 11)
	cap.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
	vb.add_child(cap)


func _build_project_list_row(proj: Dictionary, selected: bool, show_divider: bool) -> Control:
	var pid := str(proj.get("id", ""))
	var order_num := int(proj.get("order", 0))
	var opened := bool(proj.get("open", false))
	var cost := float(proj.get("cost", 0.0))
	var affordable := cost > 0.0 and sim.company.money >= cost

	var wrap := VBoxContainer.new()
	wrap.name = "ProjectCard_%s" % pid
	wrap.add_theme_constant_override("separation", 0)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var row_box := PanelContainer.new()
	row_box.custom_minimum_size = Vector2(0, 48)
	row_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rsb := StyleBoxFlat.new()
	rsb.content_margin_left = 6.0
	rsb.content_margin_right = 6.0
	rsb.content_margin_top = 5.0
	rsb.content_margin_bottom = 5.0
	rsb.set_corner_radius_all(4)
	if selected:
		rsb.bg_color = Color("#FDF5D7")
		rsb.border_color = HarborKit.SELECT_YELLOW
		rsb.set_border_width_all(3)
	else:
		rsb.bg_color = Color(0, 0, 0, 0)
		rsb.draw_center = false
		rsb.set_border_width_all(0)
	row_box.add_theme_stylebox_override("panel", rsb)

	var row_outer := row_box
	if selected:
		var dark_edge := PanelContainer.new()
		dark_edge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dsb := StyleBoxFlat.new()
		dsb.bg_color = Color(0, 0, 0, 0)
		dsb.draw_center = false
		dsb.border_color = HarborKit.INK_DARK
		dsb.set_border_width_all(1)
		dsb.set_corner_radius_all(5)
		dsb.set_content_margin_all(0.0)
		dark_edge.add_theme_stylebox_override("panel", dsb)
		dark_edge.add_child(row_box)
		row_outer = dark_edge
	wrap.add_child(row_outer)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 7)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_box.add_child(hb)

	# Circled order number (1-10)
	hb.add_child(_circle_number_badge(order_num, selected, opened))

	# Middle: project name + concise single-line reward or missing cash
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_theme_constant_override("separation", 0)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(mid)

	var name_lbl := Label.new()
	name_lbl.text = str(proj.get("name", pid))
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_font_override("font", HarborKit.font_heading())
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(name_lbl)

	var sub_lbl := Label.new()
	if opened:
		sub_lbl.text = str(proj.get("bonus_short", proj.get("bonus", "")))
		sub_lbl.add_theme_color_override("font_color", _good_color())
	elif cost > 0.0 and not affordable:
		sub_lbl.text = Loc.f("Need %s more", Money.text(cost - sim.company.money))
		sub_lbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
	else:
		sub_lbl.text = str(proj.get("bonus_short", proj.get("bonus", "")))
		sub_lbl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.add_theme_font_override("font", HarborKit.font_body())
	sub_lbl.add_theme_font_size_override("font_size", 11)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(sub_lbl)

	# Right: price, Quest tag, or Open badge
	if opened:
		hb.add_child(_pill_tag("Open", _good_color(), "tick"))
	elif cost <= 0.0:
		hb.add_child(_pill_tag("Quest", TEAL_TAG, ""))
	else:
		var price := Label.new()
		price.text = Money.text(cost)
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		price.add_theme_font_override("font", HarborKit.font_alfa())
		price.add_theme_font_size_override("font_size", 14)
		price.add_theme_color_override("font_color", HarborKit.INK_DARK if affordable else Color("#6E6A62"))
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(price)

	# Full-rect transparent hit button for mouse & keyboard
	var hit := Button.new()
	hit.name = "ProjectHit_%s" % pid
	hit.text = ""
	hit.tooltip_text = str(proj.get("name", pid))
	var empty_sb := StyleBoxFlat.new()
	empty_sb.bg_color = Color(0, 0, 0, 0)
	empty_sb.set_corner_radius_all(4)
	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = Color(0.11, 0.17, 0.19, 0.08)
	hover_sb.set_corner_radius_all(4)
	hit.add_theme_stylebox_override("normal", empty_sb)
	hit.add_theme_stylebox_override("hover", hover_sb)
	hit.add_theme_stylebox_override("pressed", hover_sb)
	hit.add_theme_stylebox_override("hover_pressed", hover_sb)
	hit.add_theme_stylebox_override("focus", HarborKit.focus_style(1.0))
	hit.pressed.connect(func() -> void: select_project(pid))
	row_box.add_child(hit)

	if show_divider and not selected:
		var div := ColorRect.new()
		div.color = Color("#DED2BA")
		div.custom_minimum_size = Vector2(0, 1)
		div.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(div)

	return wrap


func _circle_number_badge(num: int, selected: bool, opened: bool) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(22, 22)
	pc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(11)
	sb.set_border_width_all(2 if selected else 1)
	sb.set_content_margin_all(0.0)
	sb.anti_aliasing_size = 1.0
	if selected:
		sb.bg_color = HarborKit.SELECT_YELLOW
		sb.border_color = HarborKit.INK_DARK
	elif opened:
		sb.bg_color = _good_color()
		sb.border_color = _good_color().darkened(0.25)
	else:
		sb.bg_color = HarborKit.PAPER_BG
		sb.border_color = HarborKit.INK_DARK
	pc.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = str(num)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", HarborKit.font_heading())
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color.WHITE if (opened and not selected) else HarborKit.INK_DARK)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(lbl)
	return pc


func _pill_tag(text_val: String, bg: Color, icon_name: String) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	pc.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(hb)

	if icon_name != "":
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon(icon_name, Color.WHITE)
		ic.custom_minimum_size = Vector2(10, 10)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(ic)

	var lbl := Label.new()
	lbl.text = text_val
	lbl.add_theme_font_override("font", HarborKit.font_heading())
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(lbl)
	return pc


func _build_restoration_map(projects: Array[Dictionary]) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.name = "RestorationMapCard"
	frame.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 5.0, 5.0))

	var canvas := Control.new()
	canvas.name = "RestorationMapCanvas"
	canvas.custom_minimum_size = Vector2(218, 146)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	frame.add_child(canvas)

	var map_tex := TextureRect.new()
	map_tex.name = "LyngvikMapImage"
	if ResourceLoader.exists(MAP_TEXTURE_PATH):
		map_tex.texture = load(MAP_TEXTURE_PATH) as Texture2D
	map_tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_tex.stretch_mode = TextureRect.STRETCH_SCALE
	map_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(map_tex)

	# Place unselected pins first, then the selected pin on top so it is never covered.
	var selected_entry: Dictionary = {}
	for proj: Dictionary in projects:
		var pid := str(proj.get("id", ""))
		if pid == _selected_project:
			selected_entry = proj
			continue
		canvas.add_child(_build_map_pin(proj, false))
	if not selected_entry.is_empty():
		canvas.add_child(_build_map_pin(selected_entry, true))

	return frame


func _build_map_pin(proj: Dictionary, selected: bool) -> Button:
	var pid := str(proj.get("id", ""))
	var order_num := int(proj.get("order", 0))
	var opened := bool(proj.get("open", false))
	var uv: Vector2 = PROJECT_PIN_UVS.get(pid, Vector2(0.5, 0.5)) as Vector2

	var diameter := 24.0 if selected else 19.0
	var r := diameter * 0.5
	var btn := Button.new()
	btn.name = "MapPin_%s" % pid
	btn.text = str(order_num)
	btn.tooltip_text = str(proj.get("name", pid))
	btn.anchor_left = uv.x
	btn.anchor_right = uv.x
	btn.anchor_top = uv.y
	btn.anchor_bottom = uv.y
	btn.offset_left = -r
	btn.offset_right = r
	btn.offset_top = -r
	btn.offset_bottom = r
	btn.add_theme_font_override("font", HarborKit.font_heading())
	btn.add_theme_font_size_override("font_size", 12 if selected else 10)

	var fill_col: Color
	var fg_col: Color
	if selected:
		fill_col = HarborKit.SELECT_YELLOW
		fg_col = HarborKit.INK_DARK
	elif opened:
		fill_col = _good_color()
		fg_col = Color.WHITE
	else:
		fill_col = HarborKit.PAPER_BG
		fg_col = HarborKit.INK_DARK

	var normal_sb := _circle_pin_style(fill_col, HarborKit.INK_DARK, 2, int(ceil(r)))
	var hover_sb := _circle_pin_style(fill_col.lightened(0.14), HarborKit.INK_DARK, 2, int(ceil(r)))
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", hover_sb)
	btn.add_theme_stylebox_override("hover_pressed", hover_sb)
	btn.add_theme_stylebox_override("focus", HarborKit.focus_style(2.0))
	for st: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(st, fg_col)

	btn.pressed.connect(func() -> void: select_project(pid))
	return btn


func _circle_pin_style(bg: Color, border: Color, bw: int, rad: int) -> StyleBoxFlat:
	var key := "cpin|%s|%s|%d|%d" % [bg.to_html(true), border.to_html(true), bw, rad]
	return get_cached_style(key, func() -> StyleBox:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(bw)
		sb.set_corner_radius_all(rad)
		sb.set_content_margin_all(0.0)
		sb.shadow_color = Color(0.06, 0.08, 0.10, 0.35)
		sb.shadow_size = 2
		sb.shadow_offset = Vector2(0, 1)
		sb.anti_aliasing_size = 1.0
		return sb
	) as StyleBoxFlat


func _build_project_detail_card(proj: Dictionary) -> Control:
	var pid := str(proj.get("id", ""))
	var pname := str(proj.get("name", pid))
	var opened := bool(proj.get("open", false))
	var cost := float(proj.get("cost", 0.0))

	var sheet := HarborKit.make_pinned_paper(PIN_CREAM, 9.0, 8.0)
	var root_ctrl := sheet["root"] as Control
	root_ctrl.name = "ProjectDetailCard"
	root_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := sheet["body"] as VBoxContainer
	body.add_theme_constant_override("separation", 5)

	# Side-by-side Now & Restored 3D thumbnails
	var thumbs := HBoxContainer.new()
	thumbs.add_theme_constant_override("separation", 6)
	thumbs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(thumbs)
	thumbs.add_child(_build_preview_thumb("res://assets/town/%s_now.png" % pid, "Now", false))
	thumbs.add_child(_build_preview_thumb("res://assets/town/%s_restored.png" % pid, "Restored", true))

	var title := Label.new()
	title.text = pname
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_override("font", HarborKit.font_alfa())
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", HarborKit.INK_DARK)
	body.add_child(title)

	var desc := Label.new()
	desc.text = str(proj.get("bonus", proj.get("description", "")))
	desc.tooltip_text = str(proj.get("description", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_override("font", HarborKit.font_body())
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", HarborKit.INK_DARK)
	body.add_child(desc)

	if opened:
		var done_row := PanelContainer.new()
		done_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dsb := StyleBoxFlat.new()
		dsb.bg_color = _good_color()
		dsb.set_corner_radius_all(6)
		dsb.content_margin_left = 10.0
		dsb.content_margin_right = 10.0
		dsb.content_margin_top = 6.0
		dsb.content_margin_bottom = 6.0
		done_row.add_theme_stylebox_override("panel", dsb)
		var dhb := HBoxContainer.new()
		dhb.alignment = BoxContainer.ALIGNMENT_CENTER
		dhb.add_theme_constant_override("separation", 5)
		done_row.add_child(dhb)
		var ck := TextureRect.new()
		ck.texture = HudIcons.get_icon("tick", Color.WHITE)
		ck.custom_minimum_size = Vector2(13, 13)
		ck.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ck.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ck.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dhb.add_child(ck)
		var dl := Label.new()
		dl.text = "Restored"
		dl.add_theme_font_override("font", HarborKit.font_heading())
		dl.add_theme_font_size_override("font_size", 13)
		dl.add_theme_color_override("font_color", Color.WHITE)
		dhb.add_child(dl)
		body.add_child(done_row)
	else:
		var can_res := sim.town.can_restore_project(pid)
		var can_ok := bool(can_res.get("ok", false))
		var rbtn := Button.new()
		rbtn.name = "RestoreBtn_%s" % pid
		rbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rbtn.custom_minimum_size = Vector2(0, 36)
		rbtn.disabled = not can_ok
		if can_ok:
			rbtn.theme_type_variation = &"HarborMainButton"
			rbtn.add_theme_font_size_override("font_size", 14)
		else:
			rbtn.theme_type_variation = &"HarborButton"
			rbtn.add_theme_font_size_override("font_size", 13)
		rbtn.text = Loc.f("Restore for %s", Money.text(cost)) if cost > 0.0 else "Quest unlock"
		rbtn.tooltip_text = Loc.f("Fund and open %s.", pname) if can_ok else str(can_res.get("reason", "Locked."))
		var cap_pid := pid
		rbtn.pressed.connect(func() -> void:
			var res := sim.town.restore_project(cap_pid)
			if bool(res.get("ok", false)):
				hud.show_toast(Loc.f("Restored %s!", str(res.get("name", cap_pid))))
			else:
				hud.show_toast(str(res.get("reason", "Cannot restore.")))
			hud.refresh()
		)
		body.add_child(rbtn)

	return root_ctrl


func _build_preview_thumb(tex_path: String, caption_txt: String, highlight: bool) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = HarborKit.PAPER_BG
	sb.border_color = HarborKit.SELECT_YELLOW if highlight else CARD_BORDER
	sb.set_border_width_all(2 if highlight else 1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(0.0)
	frame.add_theme_stylebox_override("panel", sb)

	var pic_box := Control.new()
	pic_box.custom_minimum_size = Vector2(88, 68)
	pic_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pic_box.clip_contents = true
	pic_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic_box)

	var tr := TextureRect.new()
	if ResourceLoader.exists(tex_path):
		tr.texture = load(tex_path) as Texture2D
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic_box.add_child(tr)

	# Bottom-left crisp cream caption tag (auto-sized to text)
	var tag_anchor := MarginContainer.new()
	tag_anchor.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tag_anchor.grow_horizontal = Control.GROW_DIRECTION_END
	tag_anchor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tag_anchor.add_theme_constant_override("margin_left", 3)
	tag_anchor.add_theme_constant_override("margin_bottom", 3)
	tag_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic_box.add_child(tag_anchor)

	var tag := PanelContainer.new()
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tag.size_flags_vertical = Control.SIZE_SHRINK_END
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.985, 0.96, 0.90, 0.94)
	tsb.set_corner_radius_all(3)
	tsb.content_margin_left = 5.0
	tsb.content_margin_right = 5.0
	tsb.content_margin_top = 0.0
	tsb.content_margin_bottom = 1.0
	tag.add_theme_stylebox_override("panel", tsb)
	tag_anchor.add_child(tag)

	var cl := Label.new()
	cl.text = caption_txt
	cl.add_theme_font_override("font", HarborKit.font_heading())
	cl.add_theme_font_size_override("font_size", 10)
	cl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(cl)

	return frame


# ================================================================= HELPERS ===

func _is_colorblind() -> bool:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return false
	var s := tree.root.get_node_or_null("Settings")
	return s != null and bool(s.call("get_value", "assists/colorblind_cues"))


func _good_color() -> Color:
	return Color("#1B5A96") if _is_colorblind() else HarborKit.SAFE_GREEN


func _bad_color() -> Color:
	return Color("#B85A00") if _is_colorblind() else HarborKit.WARN_RED


func _inline_metric(parent: Node, icon_name: String, text_val: String, col: Color, use_alfa: bool = false) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(h)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon_name)
	ic.custom_minimum_size = Vector2(13, 13)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var l := Label.new()
	l.text = text_val
	l.add_theme_font_override("font", HarborKit.font_alfa() if use_alfa else HarborKit.font_heading())
	l.add_theme_font_size_override("font_size", 14 if use_alfa else 12)
	l.add_theme_color_override("font_color", col)
	h.add_child(l)


func _vrule(parent: Node) -> void:
	var r := ColorRect.new()
	r.color = CARD_BORDER
	r.custom_minimum_size = Vector2(1, 28)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
