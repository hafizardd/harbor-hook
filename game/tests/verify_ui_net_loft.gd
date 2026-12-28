extends SceneTree
## Verifies the Net Loft pegboard (#270):
##  - all 12 rods, reels and lines show their name, main stat and price without scrolling (English and Indonesian)
##  - choosing one changes only the strip at the bottom; one main button at most
##  - in use, replaced, for sale and locked read differently without color
##  - a shown price is the price paid, also with the town's discount
##  - Gunnar's rod, the top level, lures, pots, the unbuilt Bait Station and the bait rows
##  - a quest for a better rod opens that rod; tabs and gear work with the keyboard

const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·", "■", "□", "→"]

var _failures := PackedStringArray()
var _sim: HarborSim
var _hud: HarborHUD
var _panel: NetLoftPanel


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveGame.save_dir = "user://verify_ui_net_loft_saves"
	var scene := (load("res://scenes/harbor_spike.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(4)
	_sim = scene.sim
	_sim.autosave_enabled = false
	_hud = scene.get_node("HUD/HarborHUD") as HarborHUD
	_sim.story.begin_new_game(false)
	_hud.get_cutscene_player().skip()
	_hud.get_dialogue_box().finish()
	_hud.guide.skip()
	_hud.set_speed(0)
	_sim.company.money = 60.0
	_hud.open_panel("netloft")
	_panel = _hud.get_panel("netloft") as NetLoftPanel
	await _frames(3)
	await _test_locked()
	await _test_gear()
	await _test_master_rod()
	await _test_lures()
	await _test_pots_and_bait()
	await _test_quest_jump()
	await _test_fit()
	TranslationServer.set_locale("en")
	scene.queue_free()
	await _frames(3)
	if _failures.is_empty():
		print("UI_NET_LOFT_OK")
	else:
		printerr("UI_NET_LOFT_FAILED: %d failure(s)" % _failures.size())
	root.get_node("App").call("quit", 0 if _failures.is_empty() else 1)


func _test_locked() -> void:
	_assert(_panel.get_tab() == "gear", "the Net Loft opens on rod, reel and line")
	_panel.select_gear("reel")
	await _frames(2)
	_assert(_button("GearBuy_reel").disabled, "a locked reel cannot be bought")
	_assert(_text(_find("GearStrip")).contains("Log 3 species (0 of 3)"), "the strip shows the task and how far it is: %s" % _text(_find("GearStrip")))
	_panel.select_gear("reel", 3)
	await _frames(2)
	_assert(_button("GearBuy_reel").disabled and _text(_find("GearStrip")).contains("Get the Smooth reel first"), "a later level waits for the one before")


func _test_gear() -> void:
	_sim.unlocks.open_all()
	_panel.select_gear("line")
	await _frames(2)
	_assert(not _button("GearBuy_line").disabled, "the 12 kg line is for sale at exactly $60")
	_panel.select_gear("rod")
	await _frames(2)
	_assert(_button("GearBuy_rod").disabled and _text(_find("GearStrip")).contains("You need $90 more"), "too little money: the strip says how much is missing")

	_sim.company.money = 2000.0
	_panel.refresh()
	await _frames(2)
	_assert(_text(_find("GearStrip")).contains("You keep $1,850"), "the strip shows the money left")
	_assert(_find("GearBuy_reel") == null and _main_buttons() == 1, "one Buy button, for the chosen item")
	var row_before := _text(_find("GearCard_line"))
	_button("GearItem_line_2").pressed.emit()
	await _frames(2)
	_assert(_text(_find("GearStrip")).contains("Mono 12 kg") and _find("GearBuy_line") != null, "a click on a tag puts it in the strip")
	_assert(_text(_find("GearCard_line")) == row_before, "choosing changes nothing on the tags")

	_sim.town.set_project_open("net_makers_cottage", true)
	_panel.select_gear("rod")
	await _frames(2)
	var price := _sim.gear.price("rod", 2)
	_assert(price == 135 and _button("GearBuy_rod").text == "Buy for $135" and _text(_find("GearCard_rod")).contains("$135"), "the discounted price shows on the tag and the button")
	var before := _sim.money
	_button("GearBuy_rod").grab_focus()
	await _key(KEY_ENTER)
	_assert(_sim.gear.tier("rod") == 2 and is_equal_approx(_sim.money, before - 135.0), "Enter buys the rod for the shown price")
	_assert(_text(_find("GearStrip")).contains("Carbon rod"), "after buying, the next level is in the strip")
	var held := root.gui_get_focus_owner()
	_assert(held != null and _panel.is_ancestor_of(held), "the keyboard keeps its place after buying")
	var rods := _text(_find("GearCard_rod"))
	_assert(rods.contains("Replaced") and rods.contains("In use"), "the old rod reads Replaced and the new one In use")

	_sim.gear.tiers["reel"] = 4
	_panel.select_gear("reel")
	await _frames(2)
	_assert(_find("GearBuy_reel") == null and _text(_find("GearStrip")).contains("Best there is"), "the top reel has nothing left to buy")


func _test_master_rod() -> void:
	_sim.gear.tiers["rod"] = 3
	_panel.select_gear("rod")
	await _frames(2)
	_assert(_button("GearBuy_rod").disabled and _text(_find("GearStrip")).contains("of 10)"), "Gunnar's rod shows the species still to log")
	for id: String in ["cod", "herring", "mackerel", "sardine", "flounder", "whiting", "pollock", "haddock", "ling", "squid"]:
		_sim.inventory.discovered_species[id] = true
	_panel.refresh()
	await _frames(2)
	var before := _sim.money
	_assert(_button("GearBuy_rod").text == "Claim" and not _button("GearBuy_rod").disabled, "with ten species Gunnar's rod can be claimed")
	_button("GearBuy_rod").pressed.emit()
	await _frames(2)
	_assert(_sim.gear.tier("rod") == 4 and is_equal_approx(_sim.money, before), "Gunnar's rod is free")
	_hud.get_modal().visible = false


func _test_lures() -> void:
	_sim.unlocks.opened.erase("lure:squid_jig")
	_sim.tackle.wear["spoon"] = 0.4
	_panel.set_tab("lures")
	await _frames(2)
	_assert(_main_buttons() == 0, "the tackle box has only quiet buttons")
	var box := _text(_find("TackleBox"))
	for part: String in ["Shallow water", "Mid water", "Deep water", "Mackerel, Herring", "40% worn", "None left"]:
		_assert(box.contains(part), "the tackle box shows %s" % part)
	var squid := _text(_find("LureCard_squid_jig"))
	_assert(_button("LureBuy_squid_jig").disabled and squid.contains("Land 3 fish at Kelp Trench by hand") and squid.contains("0 of 3"), "a locked lure shows its task")
	for lure in _sim.tackle.catalog():
		for sp_id: String in lure.get("good_for", []):
			_assert((_sim.species_db.get_by_id(sp_id).get("lure_likes", []) as Array).has(lure["id"]), "%s really likes the %s" % [sp_id, lure["name"]])
	var price := _sim.tackle.lure_price("spoon")
	var before := _sim.money
	_assert(_button("LureBuy_spoon").text == "Buy $%d" % price and price == 7, "the spoon shows its discounted price")
	_button("LureBuy_spoon").pressed.emit()
	await _frames(2)
	_assert(is_equal_approx(_sim.money, before - float(price)), "a lure costs what its button says")
	_button("MakeBait").pressed.emit()
	await _frames(2)
	_assert(_panel.get_tab() == "pots", "Make bait opens the Bait Station")


func _test_pots_and_bait() -> void:
	_sim.unlocks.opened.erase("gear:pots")
	_panel.refresh()
	await _frames(2)
	_assert(_button("BuyPot").disabled and _text(_find("PotCard")).contains("Land 12 fish by hand"), "locked pots show their task")
	_sim.unlocks.open_all()
	_sim.pots.owned = 2
	_panel.refresh()
	await _frames(2)
	_assert(_text(_find("PotCard")).contains("2 of 6 pots") and _find("PotPlaces").get_child_count() == 6, "the pots card shows two of six places taken")
	_assert(_button("BuildBaitStation").text == "Build for $90" and not _button("BuildBaitStation").disabled, "the Bait Station can be built here")
	_button("BuildBaitStation").pressed.emit()
	await _frames(2)
	_assert(_text(_find("BaitStationCard")).contains("No fish for bait"), "an empty bait list says so")
	_assert(_main_buttons() == 0, "pots and bait have only quiet buttons")
	var haul := CatchResult.new()
	haul.add_hand_catch(_sim.species_db.get_by_id("sardine"), {"weight_kg": 0.4, "handling": 0.9})
	haul.add_catch(_sim.species_db.get_by_id("mackerel"), 0.1, true)
	_sim.ingest_catch_result(haul)
	_panel.refresh()
	await _frames(2)
	var text := _text(_find("BaitStationCard"))
	for part: String in ["1 Sardine", "Hand-caught, 0.4 kg", "1 live bait", "Keep alive", "1 Mackerel", "Grade D", "1 cut bait", "Cut"]:
		_assert(text.contains(part), "the bait list shows %s" % part)


func _test_quest_jump() -> void:
	_hud.get_modal().visible = false
	_hud.close_panel()
	_sim.gear.tiers["rod"] = 1
	QuestJump.perform(_hud, {"kind": "upgrade", "upgrade_target": "rod"})
	await _frames(4)
	_assert(_panel.is_open() and _panel.get_tab() == "gear" and _text(_find("GearStrip")).contains("Fiberglass rod"), "a rod quest opens the next rod")
	(_panel.top_slot.find_child("NetLoftTab_lures", true, false) as Button).grab_focus()
	await _key(KEY_ENTER)
	_assert(_panel.get_tab() == "lures" and root.gui_get_focus_owner() != null and root.gui_get_focus_owner().name == "NetLoftTab_lures", "Enter switches tabs and stays on the tab")


## Everything fits the panel in both languages, at every level of the gear.
func _test_fit() -> void:
	for lang: String in ["en", "id"]:
		TranslationServer.set_locale(lang)
		for tab: String in ["gear", "lures", "pots"]:
			_panel.set_tab(tab)
			for step: Array in ([["rod", 2], ["rod", 4], ["reel", 3], ["reel", 4], ["line", 4]] if tab == "gear" else [["rod", 2]]):
				_sim.gear.tiers = {"rod": 3, "reel": 2, "line": 3}
				_sim.inventory.discovered_species.clear()
				_sim.unlocks.opened.erase("reel:3")
				_panel.select_gear(str(step[0]), int(step[1]))
				await _frames(3)
				var where := "%s %s %s" % [lang, tab, step]
				_assert(_panel.get_combined_minimum_size().x <= HudPanel.WIDTH, "%s is not wider than the panel (%.0f)" % [where, _panel.get_combined_minimum_size().x])
				var bar := _panel.scroll_box.get_v_scroll_bar()
				_assert(tab == "pots" or bar.max_value <= bar.page, "%s needs no scrolling (%.0f in %.0f)" % [where, bar.max_value, bar.page])
				_check_labels(_panel, where)


func _check_labels(node: Node, where: String) -> void:
	if node is Label and (node as Label).is_visible_in_tree():
		var lbl := node as Label
		for glyph: String in FORBIDDEN_GLYPHS:
			_assert(not lbl.text.contains(glyph), "%s: '%s' has the glyph %s" % [where, lbl.text, glyph])
		if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var need := lbl.get_theme_font("font").get_string_size(Loc.t(lbl.text), HORIZONTAL_ALIGNMENT_LEFT, -1.0, lbl.get_theme_font_size("font_size")).x
			_assert(need <= lbl.size.x + 1.0, "%s: '%s' is cut off (%.0f in %.0f)" % [where, lbl.text, need, lbl.size.x])
	for child in node.get_children():
		_check_labels(child, where)


# --- Helpers ---

func _find(node_name: String) -> Control:
	return _panel.content.find_child(node_name, true, false) as Control


func _button(node_name: String) -> Button:
	return _find(node_name) as Button


func _main_buttons() -> int:
	return _panel.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.theme_type_variation == &"HarborMainButton").size()


func _text(node: Node) -> String:
	var out := ""
	if node is Label:
		out += (node as Label).text + "\n"
	elif node is Button:
		out += (node as Button).text + "\n"
	for child in node.get_children():
		out += _text(child)
	return out


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event)
		await _frames(2)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		printerr("FAIL: " + msg)
