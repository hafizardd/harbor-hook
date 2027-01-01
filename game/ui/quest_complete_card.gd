class_name QuestCompleteCard
extends VBoxContainer
## What a finished quest looks like inside HudModal (M20 #167): a ribbon, the
## person who asked for it, what was done, a row of equal reward tiles and what
## comes next. Unknown rewards are left out, so an empty dictionary still reads.

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const CARD_WIDTH := 460.0
const TILE_GAP := 8
const TILE_MAX := 132.0
const MAX_STEPS := 4

var hud: HarborHUD
var _medal: Control
var _pops: Array[Control] = [] # they pop in one after another


## The ribbon across the top, a little wider than the card, ends folded back.
class Ribbon extends Control:
	const OVERHANG := 30.0
	const FACE := HarborHUD.ACCENT_ORANGE
	var text: String = ""

	func _init() -> void:
		custom_minimum_size = Vector2(0, 40)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var l := -OVERHANG
		var r := size.x + OVERHANG
		var h := 34.0
		for side: float in [-1.0, 1.0]:
			var edge := l if side < 0.0 else r
			# The tail hangs lower and behind, the fold sits in its shadow.
			draw_colored_polygon(PackedVector2Array([
				Vector2(edge + side * -14.0, 8.0), Vector2(edge + side * 22.0, 8.0),
				Vector2(edge + side * 11.0, 8.0 + h * 0.5), Vector2(edge + side * 22.0, 8.0 + h),
				Vector2(edge + side * -14.0, 8.0 + h),
			]), FACE.darkened(0.16))
			draw_colored_polygon(PackedVector2Array([
				Vector2(edge, h), Vector2(edge + side * -14.0, h), Vector2(edge + side * -14.0, h + 8.0),
			]), FACE.darkened(0.42))
		draw_rect(Rect2(l, 0.0, r - l, h), FACE)
		draw_rect(Rect2(l, h - 3.0, r - l, 3.0), FACE.darkened(0.12))
		for y: float in [4.0, h - 7.0]:
			draw_dashed_line(Vector2(l + 6.0, y), Vector2(r - 6.0, y), Color(1, 1, 1, 0.45), 1.5, 6.0)
		var shown := Loc.t(text)
		var font := HarborKit.font_alfa()
		var w := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(font, Vector2((size.x - w) * 0.5, 23.0), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)


## Soft rays behind the portrait.
class Rays extends Control:
	func _draw() -> void:
		var c := size * 0.5
		for i in 16:
			var a := TAU * float(i) / 16.0
			var reach := 62.0 if i % 2 == 0 else 50.0
			draw_polygon(
				PackedVector2Array([c, c + Vector2.from_angle(a - 0.10) * reach, c + Vector2.from_angle(a + 0.10) * reach]),
				PackedColorArray([Color(HudIcons.GOLD, 0.75), Color(HudIcons.GOLD, 0.0), Color(HudIcons.GOLD, 0.0)]))
		draw_circle(c, 39.0, HudIcons.GOLD, true, -1.0, true)
		draw_circle(c, 36.0, Color(0.99, 0.96, 0.90), true, -1.0, true)


func setup(p_hud: HarborHUD) -> void:
	hud = p_hud
	name = "QuestCompleteCard"
	visible = false
	add_theme_constant_override("separation", 12)


func close() -> void:
	visible = false
	_pops.clear()
	for c in get_children():
		remove_child(c)
		c.queue_free()


## Fills the card. Returns the Continue button.
func open(quest: Dictionary, rewards: Dictionary, on_continue: Callable) -> Button:
	close()
	visible = true
	var ribbon := Ribbon.new()
	ribbon.name = "QuestRibbon"
	ribbon.text = "Contract Complete" if str(quest.get("type", "")) == "contract" else "Quest Complete"
	add_child(ribbon)
	_add_medal(quest)

	var tag := _label(self, tag_for(quest), 12, HudIcons.TEAL, true)
	tag.name = "QuestTag"
	var title := _label(self, str(quest.get("title", "Quest")), 24, HudIcons.INK, true)
	title.name = "QuestTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_summary(quest)
	_add_rewards(rewards)
	_add_next(rewards)

	var go := Button.new()
	go.name = "QuestContinue"
	go.text = "Continue"
	go.custom_minimum_size = Vector2(200, 42)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.add_theme_font_size_override("font_size", 16)
	go.pressed.connect(on_continue)
	add_child(go)
	HarborHUD.style_primary(go)
	return go


## Tiles and next steps pop in one by one, stars fly off the portrait. Nothing
## moves with reduced motion.
func celebrate() -> void:
	if not visible or HudMotion.is_reduced(self):
		return
	hud.get_motion().play_level_up_burst(_medal)
	for i in _pops.size():
		HudMotion.pop_in(_pops[i], 0.16 + 0.07 * float(i))


static func tag_for(quest: Dictionary) -> String:
	match str(quest.get("type", "")):
		"story":
			return str((SimQuests.CHAPTER_NAMES.get(str(quest.get("chapter", "")), ["Story"]) as Array)[0])
		"contract":
			return "Contract"
	return "Side Quest"


## Reward tiles as [icon, value, caption], only what was really given.
static func reward_specs(rewards: Dictionary, sim: HarborSim) -> Array[Array]:
	var out: Array[Array] = []
	var money := float(rewards.get("money", 0.0))
	if money > 0.0:
		out.append(["coin", "+" + Money.text(money), "Cash"])
	var know_how := int(rewards.get("know_how", 0))
	if know_how > 0:
		out.append(["book", "+%d" % know_how, "Know-how"])
	var rep := sim.company.reputation_for(float(rewards.get("reputation", 0.0)))
	if rep > 0.0:
		out.append(["star", Loc.f("+%s", String.num(rep, 2)), "Reputation"])
	var hearts: Variant = rewards.get("hearts", {})
	if typeof(hearts) == TYPE_DICTIONARY:
		for npc_id: Variant in (hearts as Dictionary):
			var amount := float((hearts as Dictionary)[npc_id])
			if amount > 0.0:
				out.append(["heart", Loc.f("+%s", String.num(amount, 1)), sim.town.short_name(str(npc_id))])
	return out


func _add_medal(quest: Dictionary) -> void:
	_medal = Rays.new()
	_medal.name = "QuestMedal"
	_medal.custom_minimum_size = Vector2(80, 80)
	_medal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_medal)
	var giver := hud.sim.town.get_npc(str(quest.get("giver", "")))
	var tex := hud.sim.town.npc_portrait_texture(giver) if not giver.is_empty() else null
	var inner: Control
	if tex != null:
		inner = HarborMenu.portrait(tex, 68.0)
	else:
		var ic := TextureRect.new()
		ic.texture = HudIcons.get_icon("quest" if str(quest.get("type", "")) == "story" else "board")
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.custom_minimum_size = Vector2(38, 38)
		inner = ic
	_medal.add_child(inner)
	inner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)


## What was done: the finished steps, or one line when there is no list.
func _add_summary(quest: Dictionary) -> void:
	var steps: Array[String] = []
	for raw: Variant in quest.get("objectives", []) as Array:
		var label := str((raw as Dictionary).get("label", ""))
		if label != "":
			steps.append(label)
	if steps.is_empty():
		var line := "Delivered in full and on time." if str(quest.get("type", "")) == "contract" else str(quest.get("description", ""))
		if line != "":
			_label(self, line, 14, HarborHUD.INK_MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var list := VBoxContainer.new()
	list.name = "QuestSteps"
	list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	list.add_theme_constant_override("separation", 4)
	add_child(list)
	for step: String in steps.slice(0, MAX_STEPS):
		_icon_line(list, "check", step, 14, HarborHUD.INK_MUTED)


func _add_rewards(rewards: Dictionary) -> void:
	var specs := reward_specs(rewards, hud.sim)
	if specs.is_empty():
		return
	# Rows of up to four equal tiles, centred: five make 3 and 2.
	var per_row := specs.size() if specs.size() <= 4 else 3
	var tile_w := minf(TILE_MAX, (CARD_WIDTH - 32.0 - float(TILE_GAP * (per_row - 1))) / float(per_row))
	var rows := VBoxContainer.new()
	rows.name = "QuestRewards"
	rows.add_theme_constant_override("separation", TILE_GAP)
	add_child(rows)
	var row: HBoxContainer
	for i in specs.size():
		if i % per_row == 0:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", TILE_GAP)
			rows.add_child(row)
		var spec := specs[i]
		var tile := HarborMenu.fact_tile(str(spec[0]), str(spec[1]), str(spec[2]), HarborHUD.INK_MUTED, 26)
		tile.name = "Reward_%d" % i
		tile.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tile.custom_minimum_size.x = floorf(tile_w)
		row.add_child(tile)
		_pops.append(tile)


## New places and the next quest, on one quiet strip.
func _add_next(rewards: Dictionary) -> void:
	if Demo.is_over(hud.sim):
		return # the thank-you card is next, not another quest
	var lines: Array[Array] = []
	for raw: Variant in rewards.get("unlocks", []) as Array:
		lines.append(["unlock", Loc.f("Unlocked: %s", str(raw))])
	if lines.is_empty():
		var project := str(rewards.get("open_project", ""))
		for p in hud.sim.town.get_projects():
			if project != "" and str(p.get("id", "")) == project:
				lines.append(["unlock", Loc.f("Unlocked: %s", str(p.get("name", project.capitalize())))])
	if lines.size() > 3:
		var more := lines.size() - 2
		lines = lines.slice(0, 2)
		lines.append(["unlock", Loc.f("and %d more", more)])
	var next := str(rewards.get("next_quest_title", ""))
	if next != "":
		lines.append(["quest", Loc.f("Next: %s", next)])
	if lines.is_empty():
		return
	var strip := PanelContainer.new()
	strip.name = "QuestNext"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(HudIcons.TEAL, 0.10)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	strip.add_theme_stylebox_override("panel", sb)
	add_child(strip)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 4)
	strip.add_child(col)
	for line in lines:
		_icon_line(col, str(line[0]), str(line[1]), 14, HudIcons.INK, true)
	_pops.append(strip)


func _icon_line(parent: Control, icon: String, text: String, font_size: int, color: Color, heavy: bool = false) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon)
	ic.custom_minimum_size = Vector2(15, 15)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var lbl := _label(row, text, font_size, color, heavy)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Long labels wrap inside the card instead of widening it.
	var w := lbl.get_theme_font("font").get_string_size(Loc.t(text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 2.0
	if w > CARD_WIDTH - 90.0:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size.x = CARD_WIDTH - 90.0


func _label(parent: Control, text: String, font_size: int, color: Color, heavy: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	if heavy:
		lbl.add_theme_font_override("font", HarborKit.title_font(font_size))
	parent.add_child(lbl)
	return lbl
