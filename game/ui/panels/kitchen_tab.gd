class_name KitchenTab
extends VBoxContainer
## Pella's kitchen (#111) in the Town panel: what is on the stove, the dish of
## the week, and one card per recipe. The open card picks crates and shows the
## price before anything is cooked.

const HEADING_FONT := preload("res://ui/fonts/Nunito-800.ttf")
const BUYER_NOTE := "Fish in a dish leaves the Cold Store. Pella sells the dish tomorrow."
const TIER_NAMES := {"rough": "Rough", "good": "Good", "perfect": "Perfect"}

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
	add_theme_constant_override("separation", 10)
	var closed := kitchen.closed_reason()
	if not sim.is_home_view():
		closed = Loc.f("Pella cooks at home on %s.", SimHarbor.HOME_NAME)
	if closed != "":
		_fact(self, "lock", closed, HarborHUD.INK_MUTED)
		return
	_build_stove()
	for recipe in kitchen.recipes:
		_build_recipe(recipe)


func _build_stove() -> void:
	var card := _card(self, "Stove", false)
	var head := HBoxContainer.new()
	card.add_child(head)
	_label(head, "On the stove", 14, HudIcons.INK, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, Loc.f("%d of %d pots used", [kitchen.dishes.size(), kitchen.pots()]), 12, HarborHUD.INK_MUTED)
	for dish in kitchen.dishes:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		row.add_child(ChoiceCard.icon_rect("galley", 16.0))
		_label(row, str((kitchen.recipes_by_id[dish["recipe_id"]] as Dictionary)["name"]), 13, HudIcons.INK).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(row, str(TIER_NAMES[dish["tier"]]), 12, HudIcons.TEAL)
		_label(row, Loc.f("$%.0f tomorrow", float(dish["pay"])), 13, HarborHUD.GOOD_GREEN, true)
	if kitchen.dishes.is_empty():
		_label(card, "Empty. Pick a dish below.", 12, HarborHUD.INK_MUTED)
	card.tooltip_text = BUYER_NOTE


func _build_recipe(recipe: Dictionary) -> void:
	var id := str(recipe["id"])
	var known := kitchen.is_known(id)
	var is_open := known and str(choice.get("recipe", "")) == id
	var card := _card(self, "Recipe_%s" % id, is_open)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	card.add_child(head)
	for need: Dictionary in recipe["ingredients"] as Array:
		head.add_child(_fish_picture(str((need["species"] as Array)[0]), 40.0, known))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 2)
	head.add_child(words)
	_label(words, str(recipe["name"]), 15, HudIcons.INK if known else HarborHUD.INK_MUTED, true)
	if not known:
		_fact(words, "heart", Loc.f("Pella teaches this at %d heart%s", [int(recipe["hearts"]), "" if int(recipe["hearts"]) == 1 else "s"]), HarborHUD.INK_MUTED)
		return
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 12)
	words.add_child(tags)
	if kitchen.special == id:
		_fact(tags, "star", Loc.f("Dish of the week +%d%%", int(float(kitchen.rules["special_bonus"]) * 100.0)), HarborHUD.ACCENT_ORANGE)
	var made := kitchen.repeats(id)
	if made > 0:
		_fact(tags, "repeat", Loc.f("Made %dx this week, pays less", made), HarborHUD.INK_MUTED)
	if tags.get_child_count() == 0:
		_fact(tags, "check" if kitchen.learned.has(id) else "galley",
			"Pella can make it too" if kitchen.learned.has(id) else "Cook it well to teach Pella", HarborHUD.INK_MUTED)
	var pick := Button.new()
	pick.name = "Pick_%s" % id
	pick.text = "Close" if is_open else "Choose"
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
		_build_order(card, recipe)


## Crates, price and the two ways to cook.
func _build_order(card: VBoxContainer, recipe: Dictionary) -> void:
	var id := str(recipe["id"])
	var ingredients: Array = recipe["ingredients"]
	var picks := _valid_picks(id, ingredients.size())
	for slot in ingredients.size():
		_build_slot(card, recipe, slot, picks)

	var quote := kitchen.quote_dish(id, picks) if picks.size() == ingredients.size() else {"ok": false, "reason": "No crate fits yet."}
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
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	for by: String in ["hand", "pella"]:
		if by == "pella" and not kitchen.learned.has(id):
			continue
		var why := kitchen.start_reason(id, picks, by) if bool(quote["ok"]) else str(quote["reason"])
		var btn := Button.new()
		btn.name = "Cook_%s" % by
		btn.text = "Cook it" if by == "hand" else "Let Pella cook"
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.y = 36
		btn.disabled = why != ""
		btn.tooltip_text = why if why != "" else BUYER_NOTE
		btn.pressed.connect(_cook.bind(id, picks, by))
		row.add_child(btn)
		if by == "hand" and why == "":
			HarborHUD.style_primary(btn)
		if by == "hand" and why != "":
			_fact(card, "alert", why, HarborHUD.INK_MUTED)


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
	_label(head, str(need["label"]), 13, HudIcons.INK, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, Loc.f("%d fish, Grade %s or better", [int(need["qty"]), str(need["min_grade"])]), 12, HarborHUD.INK_MUTED)
	if options.is_empty():
		_label(card, "No crate in the Cold Store fits.", 12, HarborHUD.ACCENT_ORANGE)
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
		btn.add_theme_font_size_override("font_size", 12)
		btn.toggle_mode = true
		btn.button_pressed = chosen
		btn.tooltip_text = Loc.f("Grade %s, %d in the crate. The dish takes %d.", [str(crate["grade"]), int(crate["qty"]), int(need["qty"])])
		if bool(option["reserved"]):
			btn.icon = HudIcons.get_icon("quest")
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

func _card(parent: Node, node_name: String, lit: bool) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.name = node_name
	var sb := StyleBoxFlat.new()
	sb.bg_color = TownPanel.TINT_BG
	sb.border_color = HarborHUD.ACCENT_ORANGE if lit else TownPanel.RULE_COLOR
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pc.add_child(box)
	return box


func _tile(parent: Node, icon: String, value: String, caption: String) -> void:
	var tile := HarborMenu.fact_tile(icon, value, caption, HarborHUD.INK_MUTED, 20)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(tile)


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


func _label(parent: Node, words: String, px: int, color: Color, heavy: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = words
	lbl.add_theme_font_size_override("font_size", px)
	lbl.add_theme_color_override("font_color", color)
	if heavy:
		lbl.add_theme_font_override("font", HEADING_FONT)
	parent.add_child(lbl)
	return lbl
