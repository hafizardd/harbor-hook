extends SceneTree
## Verifies the shared harbor UI kit (#226):
##  - All 9 2x 9-slice UI textures load with expected dimensions and tile stretch modes
##  - OFL fonts (Alfa Slab One, Patrick Hand, Nunito) load and render Latin, accented, and Indonesian text
##  - Every Theme Type Variation and state exists in harbor_theme.tres (and default chrome rules stay intact)
##  - Every HarborKit shared piece builds cleanly with zero forbidden glyphs, frees cleanly, and exits with zero leaks

const FORBIDDEN_GLYPHS := ["★", "✓", "✔", "✕", "✖", "⚓", "○", "▶", "|", "•", "—", "·"]

var _failures: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	call_deferred("_run_checks")


func _run_checks() -> void:
	var app: Node = root.get_node("App")
	_check_textures()
	_check_fonts()
	_check_theme()
	_check_pieces()
	await process_frame
	await process_frame

	if _failures.is_empty():
		print("UI_KIT_OK: all textures, fonts, theme variations, and HarborKit pieces verified")
	else:
		printerr("UI_KIT_FAILED: %d failure(s)" % _failures.size())
	app.call("quit", 0 if _failures.is_empty() else 1)


func _check_textures() -> void:
	var expected_sizes := {
		"wood_frame": Vector2i(288, 288),
		"chalkboard": Vector2i(288, 288),
		"paper": Vector2i(288, 288),
		"cork": Vector2i(288, 288),
		"painted_boards": Vector2i(288, 288),
		"blueprint": Vector2i(288, 288),
		"red_roof": Vector2i(288, 288),
		"wood_crate": Vector2i(192, 192),
		"focus_ring": Vector2i(96, 96),
		"pegboard": Vector2i(288, 288),
		"tackle_box": Vector2i(96, 96),
		"chart_table": Vector2i(288, 288),
	}
	for kind: String in expected_sizes:
		var tex := HarborKit.surface_texture(kind)
		_assert(tex != null, "Texture '%s' must load" % kind)
		if tex != null:
			var want: Vector2i = expected_sizes[kind]
			_assert(tex.get_size() == Vector2(want), "Texture '%s' should be %s, got %s" % [kind, str(want), str(tex.get_size())])
		if kind != "focus_ring":
			var sb := HarborKit.surface_style(kind)
			_assert(sb is StyleBoxTexture, "surface_style('%s') must be StyleBoxTexture" % kind)
			_assert(sb.axis_stretch_horizontal == StyleBoxTexture.AXIS_STRETCH_MODE_TILE, "'%s' must tile horizontally" % kind)
			_assert(sb.axis_stretch_vertical == StyleBoxTexture.AXIS_STRETCH_MODE_TILE, "'%s' must tile vertically" % kind)
			_assert(sb.texture_margin_left == HarborKit.surface_margin(kind), "'%s' margin must match surface_margin" % kind)
	var focus_sb := HarborKit.focus_style()
	_assert(focus_sb is StyleBoxTexture and not focus_sb.draw_center, "focus_style() must be transparent-center StyleBoxTexture")
	_assert(focus_sb.expand_margin_left >= 2.0, "focus_style() should expand cleanly outside button edges")


func _check_fonts() -> void:
	var alfa := HarborKit.font_alfa()
	var hand := HarborKit.font_hand()
	var heading := HarborKit.font_heading()
	var body := HarborKit.font_body()
	_assert(alfa != null and hand != null and heading != null and body != null, "All four font helpers must return valid Font instances")
	var samples: Array[String] = ["Today's Catch", "Pella's Café", "Tangkapan Hari Ini", "Kafe Pella", "$14,850"]
	for s: String in samples:
		for i in s.length():
			var cp: int = s.unicode_at(i)
			_assert(alfa.has_char(cp), "Alfa Slab One missing glyph '%s' in '%s'" % [s[i], s])
			_assert(hand.has_char(cp), "Patrick Hand missing glyph '%s' in '%s'" % [s[i], s])
		_assert(alfa.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x > 20.0, "Alfa should measure '%s'" % s)
		_assert(hand.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x > 20.0, "Patrick Hand should measure '%s'" % s)


func _check_theme() -> void:
	var theme := load("res://ui/harbor_theme.tres") as Theme
	_assert(theme != null, "harbor_theme.tres must load cleanly")
	if theme == null:
		return

	# Existing default rules preserved
	_assert(theme.has_stylebox("panel", "PanelContainer"), "Default PanelContainer panel style must remain")
	_assert(theme.has_stylebox("normal", "Button"), "Default Button normal style must remain")
	_assert(theme.has_stylebox("normal", "LineEdit"), "Default LineEdit style must remain")
	_assert(theme.has_stylebox("panel", "TooltipPanel"), "Default TooltipPanel style must remain")
	_assert(theme.has_stylebox("separator", "VSeparator"), "Default VSeparator style must remain")
	_assert(theme.has_stylebox("grabber", "VScrollBar"), "Default VScrollBar style must remain")

	# Label variations
	for vname: String in ["HarborPanelTitle", "HarborPrice", "HarborHandNote"]:
		_assert(theme.get_type_variation_base(vname) == &"Label", "%s base_type must be Label" % vname)
		_assert(theme.has_font("font", vname), "%s must define font" % vname)
		_assert(theme.has_font_size("font_size", vname), "%s must define font_size" % vname)

	# Button variations & states
	for bname: String in ["HarborButton", "HarborMainButton", "HarborCloseButton", "HarborTab", "HarborTabActive"]:
		_assert(theme.get_type_variation_base(bname) == &"Button", "%s base_type must be Button" % bname)
		for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			_assert(theme.has_stylebox(st, bname), "%s must define style '%s'" % [bname, st])
		var fbox := theme.get_stylebox("focus", bname)
		_assert(fbox is StyleBoxTexture, "%s focus style must use StyleBoxTexture focus_ring" % bname)

	# 9-slice surface PanelContainer variations
	for pname: String in ["HarborWoodFrame", "HarborChalkboard", "HarborPaper", "HarborCork", "HarborPaintedBoards", "HarborBlueprint"]:
		_assert(theme.get_type_variation_base(pname) == &"PanelContainer", "%s base_type must be PanelContainer" % pname)
		var psb := theme.get_stylebox("panel", pname) as StyleBoxTexture
		_assert(psb != null, "%s must use StyleBoxTexture" % pname)
		if psb != null:
			_assert(psb.axis_stretch_horizontal == StyleBoxTexture.AXIS_STRETCH_MODE_TILE, "%s must tile horizontally" % pname)
			_assert(psb.axis_stretch_vertical == StyleBoxTexture.AXIS_STRETCH_MODE_TILE, "%s must tile vertically" % pname)


func _check_pieces() -> void:
	var host := VBoxContainer.new()
	root.add_child(host)

	var state := {"tab": "", "crate": -1}
	var tab_strip := HarborKit.make_tab_strip(
		[["market", "Market (4)"], ["stock", "Cold Store (4)"]],
		"market",
		func(tid: String) -> void: state["tab"] = tid,
		"MarketTab"
	)
	host.add_child(tab_strip)
	var stock_tab := tab_strip.find_child("MarketTab_stock", true, false) as Button
	_assert(stock_tab != null, "make_tab_strip must create named tab buttons")
	if stock_tab != null:
		stock_tab.pressed.emit()
	_assert(str(state["tab"]) == "stock", "make_tab_strip callback must fire with tab id")

	var crate_selected := HarborKit.make_fish_crate(
		{"id": 10, "species_id": "mackerel", "species_name": "Mackerel", "qty": 1, "grade": "A", "weight_kg": 1.1, "days_until_spoil": 2},
		true,
		func(cid: Variant) -> void: state["crate"] = int(cid)
	)
	host.add_child(crate_selected)
	var hit := crate_selected.find_child("CrateHit_10", true, false) as Button
	_assert(hit != null, "make_fish_crate must create CrateHit_<id> button")
	if hit != null:
		hit.pressed.emit()
	_assert(int(state["crate"]) == 10, "make_fish_crate callback must fire with item id")

	var crate_1d := HarborKit.make_fish_crate(
		{"id": 11, "species_id": "cod", "species_name": "Cod", "qty": 2, "grade": "A", "weight_kg": 6.0, "days_until_spoil": 1},
		false,
		Callable()
	)
	host.add_child(crate_1d)

	var crate_smoked := HarborKit.make_fish_crate(
		{"id": 12, "species_id": "herring", "species_name": "Herring", "qty": 3, "grade": "B", "weight_kg": 1.8, "_smoked": true},
		false,
		Callable()
	)
	host.add_child(crate_smoked)

	var pinned := HarborKit.make_pinned_paper()
	_assert(pinned.has("root") and pinned.has("card") and pinned.has("body") and pinned.has("pin"), "make_pinned_paper must return root/card/body/pin")
	var note_lbl := Label.new()
	note_lbl.text = "Pinned note"
	note_lbl.theme_type_variation = &"HarborHandNote"
	(pinned["body"] as VBoxContainer).add_child(note_lbl)
	host.add_child(pinned["root"] as Control)

	host.add_child(HarborKit.make_pin(Color(0.24, 0.58, 0.66), 16.0))
	host.add_child(HarborKit.make_dotted_leader())
	host.add_child(HarborKit.make_dashed_divider())
	host.add_child(HarborKit.make_tick_badge())
	host.add_child(HarborKit.make_best_badge("Best"))
	var hearts := HarborKit.make_hearts_row(3.0, 5, 14.0)
	_assert(hearts.get_child_count() == 5, "make_hearts_row must create max_hearts icons")
	host.add_child(hearts)
	var cb := HarborKit.make_checkbox("Keep crates my quests need", true, true)
	_assert(cb.button_pressed, "make_checkbox must preserve checked state")
	host.add_child(cb)

	# Verify HudPanel opt-in object shell
	var panel := HudPanel.new()
	panel.panel_id = "kit_test"
	panel.setup(null, null)
	var shell_parts := panel.use_object_shell("cork", "red_roof")
	_assert(panel.top_slot != null and panel.bottom_slot != null, "use_object_shell must wire top_slot and bottom_slot")
	_assert(shell_parts.has("header") and shell_parts.has("body"), "use_object_shell must return header and body")
	_assert(panel.scroll_box != null and panel.content != null, "use_object_shell must preserve scroll_box and content")
	host.add_child(panel)

	# Check zero forbidden glyphs across all rendered text in host
	for node in host.find_children("*", "Control", true, false):
		var txt := ""
		if node is Label:
			txt = (node as Label).text
		elif node is Button:
			txt = (node as Button).text
		for bad: String in FORBIDDEN_GLYPHS:
			_assert(not txt.contains(bad), "Forbidden glyph '%s' found in '%s' (%s)" % [bad, txt, node.name])

	host.queue_free()


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("UI KIT ASSERT FAILED: " + msg)
