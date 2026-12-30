class_name KitchenTab
extends VBoxContainer
## Pella's kitchen (#111) in the Town noticeboard panel (#231): pinned cream paper
## cards on corkboard showing what is on the stove, dish of the week, and each recipe.
## The unfolded recipe picks crates and shows prices before anything is cooked.

const BUYER_NOTE := "Fish in a dish leaves the Cold Store. Pella sells the dish tomorrow."
const TIER_NAMES := {"rough": "Rough", "good": "Good", "perfect": "Perfect"}
const PIN_TEAL := Color("#3C899A")
const PIN_RED := Color("#C24412")
const PIN_CREAM := Color("#EDE4CF")
const TEAL_TAG := Color("#2B6E7A")

var hud: HarborHUD
var sim: HarborSim
var kitchen: SimKitchen
## Kept by the panel between rebuilds: {recipe: String, crates: Array[int]}.
var choice: Dictionary


func setup(p_hud: HarborHUD, p_sim: HarborSim, p_choice: Dictionary) -> void:
	name = "KitchenTab"
	hud = p_hud
	sim = p_sim
	kitchen = sim.kitchen
	choice = p_choice
	add_theme_constant_override("separation", 8)
	var closed := kitchen.closed_reason()
	if not sim.is_home_view():
		closed = Loc.f("Pella cooks at home on %s.", SimHarbor.HOME_NAME)
	if closed != "":
		var closed_card := _pinned_card(self, "KitchenClosed", false, PIN_CREAM)
		_fact(closed_card, "lock", closed, HarborKit.INK_DARK)
		return
	if kitchen.cooked.is_empty():
		_build_how_to()
	_build_stove()
	var ready: Array[Dictionary] = []
	var missing: Array[Dictionary] = []
	var later: Array[Dictionary] = []
	for recipe in kitchen.recipes:
		if not kitchen.is_known(str(recipe["id"])):
			later.append(recipe)
		elif kitchen.is_ready(str(recipe["id"])):
			ready.append(recipe)
		else:
			missing.append(recipe)
	_build_shelf("Ready to cook", ready)
	_build_shelf("Fish still missing", missing)
	_build_shelf("Pella teaches these later", later)


## Three steps in the order they happen, until the first dish is made.
func _build_how_to() -> void:
	var card := _pinned_card(self, "KitchenSteps", false, PIN_TEAL)
	_label(card, "How to cook", 16, HarborKit.INK_DARK, false, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	for step: Array in [["galley", "1. Choose a dish"], ["crate", "2. Give Pella the fish"], ["clock", "3. Keep the pan warm"]]:
		_fact(row, str(step[0]), str(step[1]), HarborKit.INK_DARK)
	var note := HarborKit.make_label("The dish sells the next day, for more than the raw fish.", HarborKit.font_hand(), 16, HarborKit.INK_MUTED_DARK, true)
	card.add_child(note)


func _build_shelf(title: String, list: Array[Dictionary]) -> void:
	if list.is_empty():
		return
	var head := _label(self, Loc.f("%s (%d)", [title, list.size()]), 14, HarborKit.INK_DARK, false, true)
	head.name = "Shelf_%s" % ("ready" if title.begins_with("Ready") else ("missing" if title.begins_with("Fish") else "later"))
	for recipe in list:
		_build_recipe(recipe)


func _build_stove() -> void:
	var card := _pinned_card(self, "Stove", false, PIN_RED)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	card.add_child(head)
	var title := _label(head, "On the stove", 16, HarborKit.INK_DARK, false, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, Loc.f("%d of %d pots used", [kitchen.dishes.size(), kitchen.pots()]), 12, HarborKit.INK_MUTED_DARK, true)
	for dish in kitchen.dishes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		row.add_child(ChoiceCard.icon_rect("galley", 16.0))
		_label(row, str((kitchen.recipes_by_id[dish["recipe_id"]] as Dictionary)["name"]), 14, HarborKit.INK_DARK, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(row, str(TIER_NAMES[dish["tier"]]), 12, TEAL_TAG, true)
		_label(row, Loc.f("$%.0f tomorrow", float(dish["pay"])), 14, _good_color(), false, true)
	if kitchen.dishes.is_empty():
		var empty := Label.new()
		empty.text = "Empty. Pick a dish below."
		empty.add_theme_font_override("font", HarborKit.font_hand())
		empty.add_theme_font_size_override("font_size", 16)
		empty.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
		card.add_child(empty)
	card.tooltip_text = BUYER_NOTE


func _build_recipe(recipe: Dictionary) -> void:
	var id := str(recipe["id"])
	var known := kitchen.is_known(id)
	var is_open := known and str(choice.get("recipe", "")) == id
	var card := _pinned_card(self, "Recipe_%s" % id, is_open, PIN_TEAL if known else PIN_CREAM)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	card.add_child(head)
	for need: Dictionary in recipe["ingredients"] as Array:
		head.add_child(_fish_picture(str((need["species"] as Array)[0]), 40.0, known))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 2)
	head.add_child(words)
	_label(words, str(recipe["name"]), 16, HarborKit.INK_DARK if known else HarborKit.INK_MUTED_DARK, false, true)
	if not known:
		_fact(words, "heart", Loc.f("Pella teaches this at %d heart%s", [int(recipe["hearts"]), "" if int(recipe["hearts"]) == 1 else "s"]), HarborKit.INK_MUTED_DARK)
		return
	if kitchen.is_ready(id):
		_fact(words, "check", "Pella has all the fish", _good_color())
	elif not is_open:
		_fact(words, "crate", _missing_line(recipe), HarborKit.INK_DARK)
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 12)
	words.add_child(tags)
	if kitchen.special == id:
		_fact(tags, "star", Loc.f("Dish of the week +%d%%", int(float(kitchen.rules["special_bonus"]) * 100.0)), HarborKit.ORANGE_MAIN)
	var made := kitchen.repeats(id)
	if made > 0:
		_fact(tags, "repeat", Loc.f("Made %dx this week, pays less", made), HarborKit.INK_MUTED_DARK)
	if tags.get_child_count() == 0:
		_fact(tags, "check" if kitchen.learned.has(id) else "galley",
			"Pella can make it too" if kitchen.learned.has(id) else "Cook it well to teach Pella", HarborKit.INK_MUTED_DARK)
	var pick := Button.new()
	pick.name = "Pick_%s" % id
	pick.text = "Close" if is_open else ("Choose" if kitchen.is_ready(id) else "Look")
	pick.theme_type_variation = &"HarborButton"
	pick.custom_minimum_size = Vector2(84, 32)
	pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pick.pressed.connect(func() -> void:
		choice["recipe"] = "" if is_open else id
		choice["crates"] = [] as Array[int]
		hud.refresh()
		if not is_open:
			hud.get_panel("town").reveal.call_deferred("Recipe_%s" % id)
	)
	head.add_child(pick)
	if is_open:
		card.add_child(HarborKit.make_dashed_divider(TownPanel.CARD_BORDER))
		_build_order(card, recipe)


## Crates, price and the two ways to cook.
func _build_order(card: VBoxContainer, recipe: Dictionary) -> void:
	var id := str(recipe["id"])
	var ingredients: Array = recipe["ingredients"]
	var picks := _valid_picks(id, ingredients.size())
	for slot in ingredients.size():
		_build_slot(card, recipe, slot, picks)

	if picks.size() < ingredients.size():
		_build_shopping(card, recipe)
		return
	var quote := kitchen.quote_dish(id, picks)
	if bool(quote["ok"]):
		var tiles := HBoxContainer.new()
		tiles.name = "DishPrices"
		tiles.add_theme_constant_override("separation", 8)
		card.add_child(tiles)
		_tile(tiles, "crate", Money.text(float(quote["best_raw"])), "Best price raw")
		_tile(tiles, "galley", Loc.f("$%.0f to $%.0f", [float(quote["rough"]), float(quote["perfect"])]), "You cook")
		if kitchen.learned.has(id):
			_tile(tiles, "staff", Money.text(float(quote["pella"])), "Pella cooks")

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	for by: String in ["hand", "pella"]:
		if by == "pella" and not kitchen.learned.has(id):
			continue
		var why := kitchen.start_reason(id, picks, by) if bool(quote["ok"]) else str(quote["reason"])
		var btn := Button.new()
		btn.name = "Cook_%s" % by
		btn.text = "Cook it" if by == "hand" else "Let Pella cook"
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.y = 38
		btn.disabled = why != ""
		btn.tooltip_text = why if why != "" else BUYER_NOTE
		btn.theme_type_variation = &"HarborMainButton" if (by == "hand" and why == "") else &"HarborButton"
		btn.pressed.connect(_cook.bind(id, picks, by))
		row.add_child(btn)
		if by == "hand" and why != "":
			_fact(card, "alert", why, HarborKit.INK_MUTED_DARK)


## The kept picks while they still fit, else the cheapest crates.
func _valid_picks(id: String, slots: int) -> Array[int]:
	var picks: Array[int] = []
	picks.assign(choice.get("crates", []) as Array)
	if picks.size() == slots:
		var ok := true
		for slot in slots:
			ok = ok and kitchen.crates_for(id, slot).any(func(o: Dictionary) -> bool: return int((o["crate"] as Dictionary)["id"]) == picks[slot])
		if ok:
			return picks
	picks = kitchen.suggest_crates(id)
	choice["crates"] = picks
	return picks


func _build_slot(card: VBoxContainer, recipe: Dictionary, slot: int, picks: Array[int]) -> void:
	var id := str(recipe["id"])
	var need: Dictionary = (recipe["ingredients"] as Array)[slot]
	var options := kitchen.crates_for(id, slot)
	var head := HBoxContainer.new()
	card.add_child(head)
	_label(head, str(need["label"]), 14, HarborKit.INK_DARK, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, Loc.f("%d fish, Grade %s or better", [int(need["qty"]), str(need["min_grade"])]), 12, HarborKit.INK_MUTED_DARK)
	if options.is_empty():
		var held := kitchen.stock_for(id, slot)
		var line := Loc.f("You have %d of %d", [int(held["best"]), int(held["need"])])
		if int(held["best"]) == 0 and bool(held["poor"]):
			line = Loc.f("Your fish is under Grade %s. Catch a fresher one.", str(need["min_grade"]))
		_fact(card, "crate", line, HarborKit.ORANGE_MAIN)
		return
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	card.add_child(grid)
	for option in options:
		var crate: Dictionary = option["crate"]
		var crate_id := int(crate["id"])
		var chosen := slot < picks.size() and picks[slot] == crate_id
		var btn := Button.new()
		btn.name = "Crate_%d_%d" % [slot, crate_id]
		btn.text = Loc.f("%dx %s, %s", [int(crate["qty"]), str(crate["species_name"]), str(crate["grade"])])
		btn.theme_type_variation = &"HarborButton"
		btn.add_theme_font_size_override("font_size", 12)
		btn.toggle_mode = true
		btn.button_pressed = chosen
		if chosen:
			var sel_sb := StyleBoxFlat.new()
			sel_sb.bg_color = HarborKit.SELECT_YELLOW
			sel_sb.border_color = HarborKit.INK_DARK
			sel_sb.set_border_width_all(2)
			sel_sb.set_corner_radius_all(6)
			sel_sb.content_margin_left = 12.0
			sel_sb.content_margin_right = 12.0
			sel_sb.content_margin_top = 4.0
			sel_sb.content_margin_bottom = 4.0
			btn.add_theme_stylebox_override("pressed", sel_sb)
			btn.add_theme_stylebox_override("hover_pressed", sel_sb)
		btn.tooltip_text = Loc.f("Grade %s, %d in the crate. The dish takes %d.", [str(crate["grade"]), int(crate["qty"]), int(need["qty"])])
		if bool(option["reserved"]):
			btn.icon = HudIcons.get_icon("quest", HarborKit.INK_DARK)
			btn.add_theme_constant_override("icon_max_width", 13)
			btn.tooltip_text += " A quest or contract wants this fish."
		btn.disabled = picks.has(crate_id) and not chosen
		btn.pressed.connect(func() -> void:
			if slot < picks.size():
				picks[slot] = crate_id
				choice["crates"] = picks
			hud.refresh()
		)
		grid.add_child(btn)


## The short version for a folded card: "2 of 3 Herring or sardine".
func _missing_line(recipe: Dictionary) -> String:
	var id := str(recipe["id"])
	var needs: Array = recipe["ingredients"]
	for slot in needs.size():
		if kitchen.crates_for(id, slot).is_empty():
			var held := kitchen.stock_for(id, slot)
			return Loc.f("You have %d of %d: %s", [int(held["best"]), int(held["need"]), str((needs[slot] as Dictionary)["label"])])
	return "Each fish has to come from its own crate"


## Where the missing fish swims, and one button that goes and gets it.
func _build_shopping(card: VBoxContainer, recipe: Dictionary) -> void:
	var id := str(recipe["id"])
	var needs: Array = recipe["ingredients"]
	var found := false
	for slot in needs.size():
		if not kitchen.crates_for(id, slot).is_empty():
			continue
		var spot := kitchen.where_to_catch(id, slot)
		if spot.is_empty():
			_fact(card, "calendar", Loc.f("%s: not in season where you can sail now", str((needs[slot] as Dictionary)["label"])), HarborKit.INK_MUTED_DARK)
			continue
		found = true
		_fact(card, "fish", Loc.f("Catch %s at %s", [str(spot["species"]), str(spot["ground"])]), HarborKit.INK_DARK)
	var btn := Button.new()
	btn.name = "KitchenGoFish"
	btn.text = "Go fishing" if found else "Look at the Sea Chart"
	btn.custom_minimum_size.y = 38
	btn.theme_type_variation = &"HarborMainButton"
	btn.pressed.connect(func() -> void:
		if found:
			hud.visit_panel("fish")
		else:
			hud.visit_panel("chart")
	)
	card.add_child(btn)


func _cook(id: String, picks: Array[int], by: String) -> void:
	var species: Array[Dictionary] = []
	for slot in picks.size():
		for option in kitchen.crates_for(id, slot):
			var crate: Dictionary = option["crate"]
			if int(crate["id"]) == picks[slot]:
				var need: Dictionary = (kitchen.recipes_by_id[id]["ingredients"] as Array)[slot]
				for i in int(need["qty"]):
					species.append(sim.species_db.get_by_id(str(crate["species_id"])))
	var result := kitchen.start_dish(id, picks, by)
	if not bool(result["ok"]):
		hud.show_toast(str(result["reason"]))
		return
	choice["recipe"] = ""
	choice["crates"] = [] as Array[int]
	var dish: Dictionary = result["dish"]
	if by == "hand":
		hud.get_modal().show_cooking(dish, species)
	else:
		hud.show_toast(Loc.f("Pella is cooking. It sells for $%.0f tomorrow.", float(dish["pay"])))
	hud.refresh()


# --- Small pieces ---

func _pinned_card(parent: Node, node_name: String, lit: bool, pin_color: Color) -> VBoxContainer:
	var sheet := HarborKit.make_pinned_paper(pin_color, 12.0, 12.0)
	var root_ctrl := sheet["root"] as Control
	var body := sheet["body"] as VBoxContainer
	body.add_theme_constant_override("separation", 8)
	if lit:
		var wrapped := HarborKit.make_selection_wrapper(root_ctrl, true)
		wrapped.name = node_name
		parent.add_child(wrapped)
	else:
		root_ctrl.name = node_name
		parent.add_child(root_ctrl)
	return body


func _tile(parent: Node, icon: String, value: String, caption: String) -> void:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#F5ECDA")
	sb.border_color = TownPanel.CARD_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(vb)

	var vrow := HBoxContainer.new()
	vrow.alignment = BoxContainer.ALIGNMENT_CENTER
	vrow.add_theme_constant_override("separation", 4)
	vrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(vrow)

	var ic := TextureRect.new()
	ic.texture = HudIcons.get_icon(icon, HarborKit.INK_DARK)
	ic.custom_minimum_size = Vector2(14, 14)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vrow.add_child(ic)

	var vl := Label.new()
	vl.text = value
	vl.add_theme_font_override("font", HarborKit.font_alfa())
	vl.add_theme_font_size_override("font_size", 14)
	vl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	vrow.add_child(vl)

	var cl := Label.new()
	cl.text = caption
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cl.add_theme_font_override("font", HarborKit.font_body())
	cl.add_theme_font_size_override("font_size", 12)
	cl.add_theme_color_override("font_color", HarborKit.INK_MUTED_DARK)
	vb.add_child(cl)


func _fish_picture(species_id: String, px: float, known: bool) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = load(str(sim.species_db.get_by_id(species_id)["sprite"])) as Texture2D
	pic.custom_minimum_size = Vector2(px, px)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not known:
		pic.modulate = ChoiceCard.SILHOUETTE
	return pic


func _fact(parent: Node, icon: String, words: String, color: Color) -> void:
	var row := ChoiceCard.fact_row(icon, words, color, 12)
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(row)


func _label(parent: Node, words: String, px: int, color: Color, heavy: bool = false, alfa: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = words
	lbl.add_theme_font_size_override("font_size", px)
	lbl.add_theme_color_override("font_color", color)
	if alfa:
		lbl.add_theme_font_override("font", HarborKit.font_alfa())
	elif heavy:
		lbl.add_theme_font_override("font", HarborKit.font_heading())
	parent.add_child(lbl)
	return lbl


func _good_color() -> Color:
	var tree := get_tree()
	var s: Node = tree.root.get_node_or_null("Settings") if (tree != null and tree.root != null) else null
	return Color("#1B5A96") if (s != null and bool(s.call("get_value", "assists/colorblind_cues"))) else HarborKit.SAFE_GREEN
