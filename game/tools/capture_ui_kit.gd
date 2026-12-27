extends SceneTree
## Dev showcase for the shared harbor UI kit (#226), laid out like docs/mockups/ui-redesign/02-shared-kit.png.
## Renders all 9-slice textures stretched to big panels so tiling is unmistakable, all 8 button states
## including focus rings on paper/chalkboard/blueprint, text sizes, and all shared pieces.
##
## Run hidden:
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_ui_kit.gd C:/tmp/ui_kit_shots 1280 720
##   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 res://tools/capture_ui_kit.gd C:/tmp/ui_kit_shots_1440 2560 1440


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if not args.is_empty() else "C:/tmp/ui_kit_shots"
	var w := int(args[1]) if args.size() > 2 else 1280
	var h := int(args[2]) if args.size() > 2 else 720
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	DirAccess.make_dir_recursive_absolute(out)

	var theme := load("res://ui/harbor_theme.tres") as Theme
	var canvas := Control.new()
	canvas.theme = theme
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(canvas)

	# Warm parchment desk backdrop
	var bg := ColorRect.new()
	bg.color = Color("#EDE2CC")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	canvas.add_child(margin)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	margin.add_child(root_vb)

	# Header
	var title := Label.new()
	title.text = "Shared harbor kit"
	title.theme_type_variation = &"HarborPanelTitle"
	title.add_theme_color_override("font_color", HarborKit.INK_DARK)
	title.add_theme_font_size_override("font_size", 30)
	root_vb.add_child(title)

	# ---- Section 1: 9-slice Textures (stretched wide to prove seamless middle tiling) ----
	var tex_hdr := HBoxContainer.new()
	tex_hdr.add_theme_constant_override("separation", 16)
	root_vb.add_child(tex_hdr)
	_section_title(tex_hdr, "Textures")
	var tex_note := _lbl("Corners stay fixed, the middle repeats and never stretches. Drawn at 2x for 1440p.", 12, HarborKit.INK_MUTED_DARK, false)
	tex_note.size_flags_vertical = Control.SIZE_SHRINK_END
	tex_hdr.add_child(tex_note)

	var tex_row := HBoxContainer.new()
	tex_row.add_theme_constant_override("separation", 10)
	root_vb.add_child(tex_row)
	var swatches: Array[Array] = [
		["wood_frame", "Wood frame"],
		["chalkboard", "Chalkboard"],
		["paper", "Paper"],
		["cork", "Cork"],
		["painted_boards", "Painted boards"],
		["blueprint", "Blueprint"],
		["red_roof", "Red roof"],
	]
	for sw in swatches:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 4)
		tex_row.add_child(col)
		var swatch := PanelContainer.new()
		swatch.custom_minimum_size = Vector2(0, 96)
		swatch.add_theme_stylebox_override("panel", HarborKit.surface_style(str(sw[0]), 8.0, 8.0))
		# Demonstrate triple-layer focus ring contrast on chalkboard and blueprint too
		if str(sw[0]) == "chalkboard" or str(sw[0]) == "blueprint":
			var fdemo := Button.new()
			fdemo.text = "Focus"
			fdemo.theme_type_variation = &"HarborButton"
			fdemo.custom_minimum_size = Vector2(72, 28)
			fdemo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			fdemo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			swatch.add_child(fdemo)
			var fwrap := PanelContainer.new()
			fwrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fwrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			fwrap.add_theme_stylebox_override("panel", HarborKit.focus_style(3.0))
			fdemo.add_child(fwrap)
		col.add_child(swatch)
		col.add_child(_lbl(str(sw[1]), 12, HarborKit.INK_DARK, true))

	# ---- Section 2: Buttons (left) & Text sizes (right) ----
	var mid_row := HBoxContainer.new()
	mid_row.add_theme_constant_override("separation", 20)
	root_vb.add_child(mid_row)

	# Left: Buttons card
	var btn_col := VBoxContainer.new()
	btn_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_col.add_theme_constant_override("separation", 8)
	mid_row.add_child(btn_col)
	_section_title(btn_col, "Buttons")

	var btn_card := PanelContainer.new()
	btn_card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 16.0, 14.0))
	btn_col.add_child(btn_card)
	var btn_grid := GridContainer.new()
	btn_grid.columns = 4
	btn_grid.add_theme_constant_override("h_separation", 18)
	btn_grid.add_theme_constant_override("v_separation", 14)
	btn_card.add_child(btn_grid)

	# Row 1: HarborButton (normal, hover, keyboard focus, disabled)
	_btn_demo(btn_grid, theme, &"HarborButton", "Sell", "Normal", "normal", false)
	_btn_demo(btn_grid, theme, &"HarborButton", "Sell", "Hover", "hover", false)
	_btn_demo(btn_grid, theme, &"HarborButton", "Sell", "Keyboard focus", "normal", true)
	_btn_demo(btn_grid, theme, &"HarborButton", "Sell", "Disabled", "disabled", false)
	# Row 2: HarborMainButton (normal, hover, focus, disabled)
	_btn_demo(btn_grid, theme, &"HarborMainButton", "Sell", "Main action", "normal", false)
	_btn_demo(btn_grid, theme, &"HarborMainButton", "Sell", "Main, hover", "hover", false)
	_btn_demo(btn_grid, theme, &"HarborMainButton", "Sell", "Main, focus", "normal", true)
	_btn_demo(btn_grid, theme, &"HarborMainButton", "Sell", "Main, disabled", "disabled", false)

	# Right: Text sizes on chalkboard
	var txt_col := VBoxContainer.new()
	txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_col.add_theme_constant_override("separation", 8)
	mid_row.add_child(txt_col)
	_section_title(txt_col, "Text sizes")

	var chalk := PanelContainer.new()
	chalk.add_theme_stylebox_override("panel", HarborKit.surface_style("chalkboard", 16.0, 12.0))
	txt_col.add_child(chalk)
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 4)
	chalk.add_child(tvb)
	_type_row(tvb, "Today's Catch", HarborKit.font_alfa(), 28, HarborKit.CHALK_CREAM, "Alfa 28")
	_type_row(tvb, "$14,850", HarborKit.font_alfa(), 20, HarborKit.CHALK_CREAM, "Alfa 20")
	_type_row(tvb, "Pella's Café", HarborKit.font_hand(), 19, HarborKit.CHALK_CREAM, "Hand 19")
	_type_row(tvb, "hand-caught +15%", HarborKit.font_hand(), 19, HarborKit.CHALK_GOLD, "Highlight")
	_type_row(tvb, "Tangkapan Hari Ini", HarborKit.font_hand(), 19, HarborKit.CHALK_MUTED, "Unavailable / ID")
	_type_row(tvb, "Grade A, 1.1 kg", HarborKit.font_heading(), 13, HarborKit.CHALK_CREAM, "Nunito 13")

	# ---- Section 3: Shared Pieces on Corkboard ----
	var pieces_hdr := HBoxContainer.new()
	pieces_hdr.add_theme_constant_override("separation", 16)
	root_vb.add_child(pieces_hdr)
	_section_title(pieces_hdr, "Pieces")
	var tab_demo := HarborKit.make_tab_strip(
		[["market", "Market (4)"], ["stock", "Cold Store (4)"], ["crew", "Hiring"]],
		"market",
		Callable(),
		"KitTab"
	)
	pieces_hdr.add_child(tab_demo)

	var cork := PanelContainer.new()
	cork.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cork.add_theme_stylebox_override("panel", HarborKit.surface_style("cork", 16.0, 12.0))
	root_vb.add_child(cork)

	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 14)
	prow.alignment = BoxContainer.ALIGNMENT_CENTER
	cork.add_child(prow)

	# Crate 1: 1 day warning (unselected)
	var c1 := HarborKit.make_fish_crate(
		{"id": 1, "species_id": "cod", "species_name": "Cod", "qty": 2, "grade": "A", "weight_kg": 6.0, "days_until_spoil": 1},
		false,
		Callable()
	)
	c1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prow.add_child(c1)

	# Crate 2: 2 days (selected with yellow frame + tick badge)
	var c2 := HarborKit.make_fish_crate(
		{"id": 2, "species_id": "mackerel", "species_name": "Mackerel", "qty": 1, "grade": "A", "weight_kg": 1.1, "days_until_spoil": 2},
		true,
		Callable()
	)
	c2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prow.add_child(c2)

	# Crate 3: Smoked
	var c3 := HarborKit.make_fish_crate(
		{"id": 3, "species_id": "herring", "species_name": "Herring", "qty": 3, "grade": "B", "weight_kg": 1.8, "_smoked": true},
		false,
		Callable()
	)
	c3.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prow.add_child(c3)

	# Pinned paper note
	var pnote := HarborKit.make_pinned_paper()
	var proot := pnote["root"] as Control
	proot.custom_minimum_size = Vector2(142, 108)
	proot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var plbl := Label.new()
	plbl.text = "Pinned note"
	plbl.theme_type_variation = &"HarborHandNote"
	(pnote["body"] as VBoxContainer).add_child(plbl)
	prow.add_child(proot)

	# Standalone pins
	var pin_row := HBoxContainer.new()
	pin_row.add_theme_constant_override("separation", 8)
	pin_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pin_row.add_child(HarborKit.make_pin(Color(0.95, 0.92, 0.85), 18.0))
	pin_row.add_child(HarborKit.make_pin(Color(0.24, 0.58, 0.66), 18.0))
	prow.add_child(pin_row)

	# Dotted leader + Best badge + dashed divider on chalkboard mini-strip
	var leader_box := PanelContainer.new()
	leader_box.custom_minimum_size = Vector2(260, 0)
	leader_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leader_box.add_theme_stylebox_override("panel", HarborKit.surface_style("chalkboard", 12.0, 10.0))
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 6)
	leader_box.add_child(lvb)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 6)
	lvb.add_child(lrow)
	var buyer_lbl := Label.new()
	buyer_lbl.text = "Buyer"
	buyer_lbl.add_theme_font_override("font", HarborKit.font_hand())
	buyer_lbl.add_theme_font_size_override("font_size", 18)
	buyer_lbl.add_theme_color_override("font_color", HarborKit.CHALK_CREAM)
	lrow.add_child(buyer_lbl)
	lrow.add_child(HarborKit.make_dotted_leader())
	lrow.add_child(HarborKit.make_best_badge("Best"))
	var price_lbl := Label.new()
	price_lbl.text = "$18"
	price_lbl.theme_type_variation = &"HarborPrice"
	lrow.add_child(price_lbl)
	lvb.add_child(HarborKit.make_dashed_divider())
	var chk_row := HBoxContainer.new()
	chk_row.add_theme_constant_override("separation", 10)
	lvb.add_child(chk_row)
	chk_row.add_child(HarborKit.make_checkbox("Keep quest", true, true))
	chk_row.add_child(HarborKit.make_checkbox("All", false, true))
	prow.add_child(leader_box)

	# Hearts card + Close button
	var right_pieces := VBoxContainer.new()
	right_pieces.add_theme_constant_override("separation", 10)
	right_pieces.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prow.add_child(right_pieces)

	var hearts_card := PanelContainer.new()
	hearts_card.add_theme_stylebox_override("panel", HarborKit.surface_style("paper", 10.0, 8.0))
	hearts_card.add_child(HarborKit.make_hearts_row(3.0, 5, 16.0))
	right_pieces.add_child(hearts_card)

	var close_row := HBoxContainer.new()
	close_row.alignment = BoxContainer.ALIGNMENT_CENTER
	close_row.add_theme_constant_override("separation", 10)
	right_pieces.add_child(close_row)
	var close_btn := Button.new()
	close_btn.theme_type_variation = &"HarborCloseButton"
	close_btn.icon = HudIcons.get_icon("close", HarborKit.INK_DARK)
	close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.custom_minimum_size = Vector2(34, 34)
	close_row.add_child(close_btn)
	close_row.add_child(HarborKit.make_tick_badge(24.0))

	for _i in 6:
		await process_frame
	var out_path := out.path_join("ui_kit_%dx%d.png" % [w, h])
	root.get_texture().get_image().save_png(out_path)
	print("UI_KIT_CAPTURE_OK: %s" % out_path)
	canvas.queue_free()
	for _i in 3:
		await process_frame
	root.get_node("App").call("quit", 0)


func _section_title(parent: Node, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", HarborKit.font_alfa())
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", HarborKit.INK_DARK)
	parent.add_child(lbl)


func _lbl(text: String, sz: int, col: Color, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", HarborKit.font_heading() if bold else HarborKit.font_body())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _btn_demo(grid: GridContainer, theme: Theme, variation: StringName, text: String, caption: String, state_style: String, show_focus: bool) -> void:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	grid.add_child(col)

	var btn := Button.new()
	btn.text = text
	btn.theme_type_variation = variation
	btn.custom_minimum_size = Vector2(106, 36)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if state_style == "disabled":
		btn.disabled = true
	elif state_style == "hover":
		btn.add_theme_stylebox_override("normal", theme.get_stylebox("hover", String(variation)))
		btn.add_theme_color_override("font_color", theme.get_color("font_hover_color", String(variation)))
	if show_focus:
		var ring := PanelContainer.new()
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ring.add_theme_stylebox_override("panel", theme.get_stylebox("focus", String(variation)))
		btn.add_child(ring)
	col.add_child(btn)

	var cap := _lbl(caption, 11, HarborKit.INK_MUTED_DARK, false)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(cap)


func _type_row(parent: VBoxContainer, sample: String, font: Font, sz: int, col: Color, tag: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = sample
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	row.add_child(l)
	var r := _lbl(tag, 12, HarborKit.CHALK_MUTED, false)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(r)
