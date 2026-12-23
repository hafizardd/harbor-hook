class_name RodModel
extends RefCounted
## Code-built tiered fishing rod & reel (#170), merged to 1 draw call for the
## diorama and bendable via rod_bend.gdshader in FishingView.
##
## Origin sits at the angler's grip (0, 0, 0); the tip extends along +Y.
## Contract: build(rod_tier, reel_tier, line_tier, bendable=false) -> Node3D
## with meta "rod_length", "tip_local", "rod_tier", "reel_tier", "line_tier".

const ROD_SHADER := preload("res://shaders/rod_bend.gdshader")
const BEND_START: float = 0.30

const ROD_LENGTHS: Array[float] = [2.15, 2.20, 2.28, 2.38]

const BLANK_COLORS: Array[Color] = [
	Color(0.69, 0.53, 0.29), # T1 bamboo
	Color(0.20, 0.50, 0.54), # T2 teal fiberglass
	Color(0.18, 0.21, 0.25), # T3 graphite carbon
	Color(0.38, 0.19, 0.13), # T4 Gunnar's lacquered master rod
]
const WRAP_COLORS: Array[Color] = [
	Color(0.36, 0.25, 0.14), # T1 dark bamboo node / twine
	Color(0.92, 0.85, 0.70), # T2 cream wraps
	Color(0.54, 0.60, 0.66), # T3 slate-silver wraps
	Color(0.86, 0.66, 0.26), # T4 brass/gold wraps
]
const TIP_COLORS: Array[Color] = [
	Color(0.86, 0.36, 0.20), # T1 painted tip
	Color(0.95, 0.44, 0.18), # T2 bright orange tip
	Color(0.96, 0.34, 0.22), # T3 coral carbon tip
	Color(0.98, 0.78, 0.28), # T4 gold master tip
]
const GRIP_COLORS: Array[Color] = [
	Color(0.64, 0.46, 0.29), # T1 warm cork
	Color(0.52, 0.37, 0.24), # T2 dark cork
	Color(0.17, 0.19, 0.22), # T3 matte charcoal EVA
	Color(0.46, 0.31, 0.19), # T4 finished walnut/cork
]
const REEL_COLORS: Array[Color] = [
	Color(0.36, 0.39, 0.42), # T1 weathered iron
	Color(0.26, 0.44, 0.50), # T2 smooth slate-teal
	Color(0.20, 0.23, 0.27), # T3 heavy-duty graphite
	Color(0.30, 0.22, 0.14), # T4 dark bronze big-game
]
const SPOOL_COLORS: Array[Color] = [
	Color(0.66, 0.68, 0.68), # T1 worn silver
	Color(0.86, 0.82, 0.72), # T2 cream alloy
	Color(0.76, 0.56, 0.28), # T3 bronze spool
	Color(0.88, 0.68, 0.26), # T4 brass spool
]
const LINE_COLORS: Array[Color] = [
	Color(0.96, 0.96, 0.91, 0.82), # T1 mono 6 kg
	Color(0.72, 0.87, 0.96, 0.86), # T2 mono 12 kg
	Color(0.32, 0.68, 0.50, 0.94), # T3 braid 25 kg
	Color(0.92, 0.95, 0.90, 0.55), # T4 fluoro leader (stealthy)
]


static func rod_length(rod_tier: int) -> float:
	return ROD_LENGTHS[clampi(rod_tier, 1, 4) - 1]


static func tip_local(rod_tier: int = 1) -> Vector3:
	return Vector3(0.0, rod_length(rod_tier), 0.0)


static func line_color(line_tier: int) -> Color:
	return LINE_COLORS[clampi(line_tier, 1, 4) - 1]


## Builds a merged 1-draw-call rod & reel node.
## Set `bendable = true` in FishingView to attach the rod_bend vertex shader.
static func build(rod_tier: int, reel_tier: int, line_tier: int, bendable: bool = false) -> Node3D:
	var rt := clampi(rod_tier, 1, 4)
	var rlt := clampi(reel_tier, 1, 4)
	var lt := clampi(line_tier, 1, 4)
	var length := rod_length(rt)
	var root := Node3D.new()
	root.name = "RodModel"
	root.set_meta("rod_tier", rt)
	root.set_meta("reel_tier", rlt)
	root.set_meta("line_tier", lt)
	root.set_meta("rod_length", length)
	root.set_meta("tip_local", Vector3(0.0, length, 0.0))

	var blank_col := BLANK_COLORS[rt - 1]
	var wrap_col := WRAP_COLORS[rt - 1]
	var tip_col := TIP_COLORS[rt - 1]
	var grip_col := GRIP_COLORS[rt - 1]
	var reel_col := REEL_COLORS[rlt - 1]
	var spool_col := SPOOL_COLORS[rlt - 1]
	var brass_col := WRAP_COLORS[3]

	# Butt cap and grip (below bend_start so they remain rigid)
	var butt_r := 0.030 + 0.004 * float(rt - 1)
	var butt_col := brass_col if rt == 4 else (wrap_col if rt == 3 else HarborArt.TIMBER_DARK)
	root.add_child(_taper("ButtCap", butt_r * 1.12, butt_r * 1.05, 0.045, -0.17, butt_col, 8))
	root.add_child(_taper("Grip", butt_r, butt_r * 0.96, 0.34, 0.0, grip_col, 8))
	# Foregrip trim ring / reel seat
	root.add_child(_taper("ReelSeat", butt_r * 1.08, butt_r * 1.08, 0.09, 0.16, brass_col if rt == 4 else HarborArt.IRON, 8))
	if rt == 4:
		root.add_child(_taper("GripInlay", butt_r * 1.06, butt_r * 1.06, 0.025, -0.05, brass_col, 8))
	elif rt == 3:
		root.add_child(_taper("GripTrim", butt_r * 1.05, butt_r * 1.05, 0.022, -0.12, tip_col, 8))

	# Main blank (tapered in two sections for a clean silhouette & painted tip)
	var base_r := 0.025 if rt == 1 else (0.022 if rt == 2 else (0.019 if rt == 3 else 0.021))
	var mid_r := base_r * 0.54
	var tip_r := 0.007 if rt >= 3 else 0.009
	var tip_len := 0.16
	var mid_y := 0.20 + (length - tip_len - 0.20) * 0.52
	root.add_child(_taper("BlankLower", base_r, mid_r, mid_y - 0.20, (mid_y + 0.20) * 0.5, blank_col, 7))
	root.add_child(_taper("BlankUpper", mid_r, tip_r * 1.15, (length - tip_len) - mid_y, (length - tip_len + mid_y) * 0.5, blank_col, 6))
	root.add_child(_taper("BlankTip", tip_r * 1.15, tip_r * 0.72, tip_len, length - tip_len * 0.5, tip_col, 6))

	# Tier-specific shaft details: bamboo nodes, wraps and guide rings
	var guide_fracs: Array[float]
	match rt:
		1:
			# Visible bamboo nodes along the shaft + simple twine wrap
			for f: float in [0.22, 0.34, 0.46, 0.58, 0.70, 0.82]:
				var ny := length * f
				var nr := lerpf(base_r, tip_r, (ny - 0.20) / (length - 0.20))
				root.add_child(_taper("Node", nr * 1.32, nr * 1.32, 0.026, ny, wrap_col, 7))
			guide_fracs = [0.46, 0.70, 0.90]
		2:
			# Teal fiberglass: crisp cream ferrule & wraps + 4 guides
			root.add_child(_taper("Ferrule", mid_r * 1.24, mid_r * 1.24, 0.055, mid_y, HarborArt.CREAM, 7))
			guide_fracs = [0.34, 0.54, 0.72, 0.88]
		3:
			# Carbon graphite: minimalist metallic wraps + 5 guides
			root.add_child(_taper("Ferrule", mid_r * 1.20, mid_r * 1.20, 0.045, mid_y, wrap_col, 7))
			guide_fracs = [0.28, 0.44, 0.60, 0.76, 0.90]
		_:
			# Gunnar's master rod: ornate brass ferrule, twin wraps + 6 brass guides
			root.add_child(_taper("Ferrule", mid_r * 1.32, mid_r * 1.32, 0.075, mid_y, brass_col, 8))
			root.add_child(_taper("FerruleAccent", mid_r * 1.36, mid_r * 1.36, 0.022, mid_y + 0.05, HarborArt.CREAM, 8))
			guide_fracs = [0.24, 0.38, 0.52, 0.66, 0.80, 0.92]

	for i in guide_fracs.size():
		var f: float = guide_fracs[i]
		var gy := length * f
		var gr := lerpf(base_r, tip_r, clampf((gy - 0.20) / (length - 0.20), 0.0, 1.0))
		var wrap_h := 0.036 if rt == 4 else 0.026
		root.add_child(_taper("Wrap%d" % i, gr * 1.26, gr * 1.26, wrap_h, gy, wrap_col, 6))
		# Small protruding guide ring on the +Z (line/reel) side
		var loop_r := lerpf(0.022, 0.010, f) * (1.18 if rt == 4 else 1.0)
		var g_foot := HarborArt.box("GuideFoot%d" % i, Vector3(0.008, 0.014, gr + loop_r * 1.2), Vector3(0.0, gy, gr + loop_r * 0.55), HarborArt.mat(wrap_col, 0.72))
		root.add_child(g_foot)
		var g_ring := _taper("GuideRing%d" % i, loop_r, loop_r, 0.008, gy, wrap_col, 6)
		g_ring.position = Vector3(0.0, gy, gr + loop_r * 1.15)
		root.add_child(g_ring)

	# Tip-top guide eyelet
	root.add_child(_taper("TipEye", 0.013, 0.013, 0.018, length, brass_col if rt == 4 else tip_col, 6))

	# Tiered spinning / big-game reel mounted below the reel seat on +Z
	var reel_s := lerpf(0.85, 1.38, float(rlt - 1) / 3.0)
	var stem := HarborArt.box("ReelStem", Vector3(0.018, 0.026, 0.075 * reel_s), Vector3(0.0, 0.16, 0.042 * reel_s), HarborArt.mat(reel_col, 0.72))
	root.add_child(stem)
	var body := _taper("ReelBody", 0.042 * reel_s, 0.042 * reel_s, 0.068 * reel_s, 0.16, reel_col, 8)
	body.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	body.position = Vector3(0.0, 0.145, 0.088 * reel_s)
	root.add_child(body)
	var spool := _taper("ReelSpool", 0.036 * reel_s, 0.032 * reel_s, 0.052 * reel_s, 0.16, spool_col, 8)
	spool.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	spool.position = Vector3(0.0, 0.145, 0.126 * reel_s)
	root.add_child(spool)
	# Line coil band wrapped around the spool so the line tier reads up close
	var coil := _taper("LineCoil", 0.033 * reel_s, 0.033 * reel_s, 0.026 * reel_s, 0.16, Color(LINE_COLORS[lt - 1].r, LINE_COLORS[lt - 1].g, LINE_COLORS[lt - 1].b), 8)
	coil.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	coil.position = Vector3(0.0, 0.145, 0.128 * reel_s)
	root.add_child(coil)
	# Crank arm & knob on +X
	var crank := HarborArt.box("ReelCrank", Vector3(0.012, 0.068 * reel_s, 0.014), Vector3(0.042 * reel_s, 0.175, 0.088 * reel_s), HarborArt.mat(HarborArt.IRON if rlt < 4 else brass_col, 0.72))
	root.add_child(crank)
	var knob := HarborArt.box("ReelKnob", Vector3(0.028 * reel_s, 0.022, 0.022), Vector3(0.056 * reel_s, 0.205, 0.088 * reel_s), HarborArt.mat(grip_col, 0.72))
	root.add_child(knob)

	var merged := HarborArt.merge_static(root, "RodMesh", false)
	if merged != null:
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if bendable:
			var sm := ShaderMaterial.new()
			sm.shader = ROD_SHADER
			sm.set_shader_parameter("use_vertex_color", 1.0)
			sm.set_shader_parameter("rod_length", length)
			sm.set_shader_parameter("bend_start", BEND_START)
			sm.set_shader_parameter("bend", 0.0)
			sm.set_shader_parameter("bend_dir", Vector2(0.0, 1.0))
			merged.material_override = sm
			root.set_meta("rod_material", sm)
		else:
			merged.material_override = HarborArt.batch_material(0.68)
	return root


static func _taper(node_name: String, bottom_r: float, top_r: float, height: float, y_center: float, color: Color, sides: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var cm := CylinderMesh.new()
	cm.bottom_radius = bottom_r
	cm.top_radius = top_r
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.position = Vector3(0.0, y_center, 0.0)
	mi.material_override = HarborArt.mat(color, 0.72)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
