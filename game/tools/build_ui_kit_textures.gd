extends SceneTree
## Generates the shared 2x 9-slice UI textures in game/assets/textures/ui/ (#226).
## Corners stay fixed; every middle tile is mathematically periodic so StyleBoxTexture
## tiles seamlessly without stretching at 1280x720 and 2560x1440.
##
## Run: godot --headless --path game -s res://tools/build_ui_kit_textures.gd [-- name ...]
## With names, only those textures are written again.

const OUT_DIR := "res://assets/textures/ui"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var makers := {
		"wood_frame": _make_wood_frame, "chalkboard": _make_chalkboard, "paper": _make_paper, "cork": _make_cork,
		"painted_boards": _make_painted_boards, "blueprint": _make_blueprint, "red_roof": _make_red_roof,
		"wood_crate": _make_wood_crate, "focus_ring": _make_focus_ring,
		"pegboard": _make_pegboard, "tackle_box": _make_tackle_box,
		"chart_table": _make_chart_table, "sea_chart": _make_sea_chart,
	}
	var only := OS.get_cmdline_user_args()
	for id: String in makers:
		if only.is_empty() or only.has(id):
			_save(id + ".png", (makers[id] as Callable).call() as Image)

	print("UI_KIT_TEXTURES_OK: textures written to %s" % OUT_DIR)
	quit(0)


func _save(file_name: String, img: Image) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(file_name))
	var err := img.save_png(path)
	if err != OK:
		push_error("Failed saving %s: %d" % [path, err])


# ---- Periodic deterministic noise helpers ----

func _hash2(ix: int, iy: int, seed_val: int) -> float:
	var n: int = ix * 374761393 + iy * 668265263 + seed_val * 1442695041
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / 2147483647.0


func _wrap_i(v: int, period: int) -> int:
	var m := v % period
	return m + period if m < 0 else m


func _pnoise(x: float, y: float, period_x: int, period_y: int, cell: float, seed_val: int) -> float:
	var cells_x: int = maxi(1, int(round(float(period_x) / cell)))
	var cells_y: int = maxi(1, int(round(float(period_y) / cell)))
	var gx: float = x / float(period_x) * float(cells_x)
	var gy: float = y / float(period_y) * float(cells_y)
	var ix0: int = int(floor(gx))
	var iy0: int = int(floor(gy))
	var fx: float = gx - float(ix0)
	var fy: float = gy - float(iy0)
	var ux: float = fx * fx * (3.0 - 2.0 * fx)
	var uy: float = fy * fy * (3.0 - 2.0 * fy)
	var x0 := _wrap_i(ix0, cells_x)
	var x1 := _wrap_i(ix0 + 1, cells_x)
	var y0 := _wrap_i(iy0, cells_y)
	var y1 := _wrap_i(iy0 + 1, cells_y)
	var a := _hash2(x0, y0, seed_val)
	var b := _hash2(x1, y0, seed_val)
	var c := _hash2(x0, y1, seed_val)
	var d := _hash2(x1, y1, seed_val)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


func _rbox_sdf(p: Vector2, half: Vector2, r: float) -> float:
	var q := p.abs() - half + Vector2(r, r)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


func _blend(dst: Color, src: Color, alpha: float) -> Color:
	var a := clampf(alpha, 0.0, 1.0)
	return Color(
		lerpf(dst.r, src.r, a),
		lerpf(dst.g, src.g, a),
		lerpf(dst.b, src.b, a),
		dst.a
	)


# ---- 1. Wood frame (288x288, margin 16, middle 256x256, vertical 16px planks) ----

func _make_wood_frame() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2 # 256
	var plank_w := 16 # 16 exact planks in 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := Vector2(size * 0.5, size * 0.5)
	var border_col := Color("#382011")
	var seam_col := Color("#462916")
	var hi_col := Color("#875C3B")
	var tones: Array[Color] = [
		Color("#6E462A"), Color("#613C23"), Color("#754B2E"), Color("#5C3820"),
		Color("#6B4428"), Color("#734A2D"), Color("#5E3A21"), Color("#6C4529"),
	]
	for y in range(size):
		for x in range(size):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - half
			var sdf := _rbox_sdf(p, half - Vector2(0.5, 0.5), 10.0)
			var alpha := clampf(0.5 - sdf, 0.0, 1.0)
			if alpha <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var plank_idx := (mx / plank_w) % tones.size()
			var local_x := mx % plank_w
			var c := tones[plank_idx]
			# Subtle periodic vertical wood grain
			var g1 := _pnoise(float(mx), float(my), mid, mid, 6.0, 11)
			var g2 := _pnoise(float(mx) * 3.0, float(my) * 0.35, mid, mid, 16.0, 23)
			var grain := (g1 - 0.5) * 0.055 + (g2 - 0.5) * 0.075
			c = Color(clampf(c.r + grain, 0.0, 1.0), clampf(c.g + grain * 0.85, 0.0, 1.0), clampf(c.b + grain * 0.65, 0.0, 1.0), 1.0)
			# Plank groove + subtle highlight lip
			if local_x == 0:
				c = _blend(c, seam_col, 0.78)
			elif local_x == plank_w - 1:
				c = _blend(c, seam_col, 0.32)
			elif local_x == 1:
				c = _blend(c, hi_col, 0.24)
			# Outer 2px border + inner bevel
			if sdf > -2.2:
				var b_mix := clampf((sdf + 2.2) / 1.1, 0.0, 1.0)
				c = _blend(c, border_col, b_mix)
			elif sdf > -4.0:
				var is_top_left := (p.y < -half.y + 8.0) or (p.x < -half.x + 8.0)
				c = _blend(c, hi_col if is_top_left else seam_col, 0.28)
			c.a = alpha
			img.set_pixel(x, y, c)
	return img


# ---- 2. Chalkboard (288x288, margin 16, middle 256x256) ----

func _make_chalkboard() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color("#1D3131")
	var dust := Color("#2B4442")
	var rim := Color("#132222")
	for y in range(size):
		for x in range(size):
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var cloud := _pnoise(float(mx), float(my), mid, mid, 64.0, 31)
			var smear := _pnoise(float(mx), float(my), mid, mid, 16.0, 47)
			var fine := _hash2(mx, my, 53)
			var c := _blend(base, dust, cloud * 0.24 + (smear - 0.5) * 0.08)
			var speck := (fine - 0.5) * 0.022
			c = Color(clampf(c.r + speck, 0.0, 1.0), clampf(c.g + speck, 0.0, 1.0), clampf(c.b + speck, 0.0, 1.0), 1.0)
			# Soft inner edge near frame border
			var edge := mini(mini(x, size - 1 - x), mini(y, size - 1 - y))
			if edge < 4:
				c = _blend(c, rim, float(4 - edge) / 4.0 * 0.55)
			img.set_pixel(x, y, c)
	return img


# ---- 3. Paper (288x288, margin 16, middle 256x256) ----

func _make_paper() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color("#FAF2DF")
	var warm := Color("#F3E7CC")
	var edge_col := Color("#C8B594")
	var hi_col := Color("#FFFBF0")
	for y in range(size):
		for x in range(size):
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var fiber := _pnoise(float(mx), float(my), mid, mid, 32.0, 61)
			var fine := _hash2(mx, my, 71)
			var c := _blend(base, warm, fiber * 0.14)
			var speck := (fine - 0.5) * 0.018
			c = Color(clampf(c.r + speck, 0.0, 1.0), clampf(c.g + speck * 0.95, 0.0, 1.0), clampf(c.b + speck * 0.85, 0.0, 1.0), 1.0)
			# Crisp 1px warm tan border + subtle 2px bottom edge shade + top highlight
			if x == 0 or x == size - 1 or y == 0 or y == size - 1:
				c = edge_col
			elif y >= size - 3:
				c = _blend(c, edge_col, 0.35)
			elif y == 1:
				c = _blend(c, hi_col, 0.65)
			img.set_pixel(x, y, c)
	return img


# ---- 4. Cork (288x288, margin 16, middle 256x256, 8px dot grid) ----

func _make_cork() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2
	var step := 8 # 256 / 8 = 32 exact periods
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color("#C69862")
	var warm_hi := Color("#D2A670")
	var dot_col := Color("#8F6232")
	var border_col := Color("#9A6E3D")
	for y in range(size):
		for x in range(size):
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var n1 := _pnoise(float(mx), float(my), mid, mid, 32.0, 83)
			var n2 := _hash2(mx, my, 97)
			var c := _blend(base, warm_hi, (n1 - 0.4) * 0.25)
			var grain := (n2 - 0.5) * 0.032
			c = Color(clampf(c.r + grain, 0.0, 1.0), clampf(c.g + grain * 0.85, 0.0, 1.0), clampf(c.b + grain * 0.65, 0.0, 1.0), 1.0)
			# Regular cozy corkboard pore dot every 8x8 px
			var cx := mx / step
			var cy := my / step
			var lx := float(mx % step) + 0.5 - float(step) * 0.5
			var ly := float(my % step) + 0.5 - float(step) * 0.5
			var jitter := (_hash2(cx, cy, 101) - 0.5) * 0.35
			var dist := Vector2(lx + jitter, ly - jitter).length()
			var dot_r := 1.25 + (_hash2(cx, cy, 109) - 0.5) * 0.25
			var cov := clampf(dot_r - dist + 0.45, 0.0, 1.0)
			if cov > 0.0:
				var strength := 0.50 + _hash2(cx, cy, 113) * 0.22
				c = _blend(c, dot_col, cov * strength)
			# Soft inner border along the edges
			var edge := mini(mini(x, size - 1 - x), mini(y, size - 1 - y))
			if edge == 0:
				c = _blend(c, border_col, 0.72)
			elif edge < 4:
				c = _blend(c, border_col, float(4 - edge) / 4.0 * 0.32)
			img.set_pixel(x, y, c)
	return img


# ---- 5. Painted boards (288x288, margin 16, middle 256x256, 64px horizontal boards) ----

func _make_painted_boards() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2
	var board_h := 64 # 4 exact boards in 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var groove := Color("#74919B")
	var hi_lip := Color("#B4CED6")
	var edge_col := Color("#7D99A3")
	var tones: Array[Color] = [
		Color("#9AB5BD"), Color("#94B0B8"), Color("#9DB8C0"), Color("#96B2BA"),
	]
	for y in range(size):
		for x in range(size):
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var b_idx := (my / board_h) % tones.size()
			var ly := my % board_h
			var c := tones[b_idx]
			# Subtle horizontal painted wood grain
			var g1 := _pnoise(float(mx) * 0.35, float(my) * 2.5, mid, mid, 16.0, 127)
			var g2 := _hash2(mx, my, 131)
			var v := (g1 - 0.5) * 0.032 + (g2 - 0.5) * 0.012
			c = Color(clampf(c.r + v, 0.0, 1.0), clampf(c.g + v, 0.0, 1.0), clampf(c.b + v, 0.0, 1.0), 1.0)
			# Tongue-and-groove horizontal seam
			if ly == 0:
				c = _blend(c, groove, 0.82)
			elif ly == 1:
				c = _blend(c, hi_lip, 0.60)
			elif ly == board_h - 1:
				c = _blend(c, groove, 0.25)
			# Subtle outer frame edge
			if x == 0 or x == size - 1 or y == 0 or y == size - 1:
				c = _blend(c, edge_col, 0.65)
			img.set_pixel(x, y, c)
	return img


# ---- 6. Blueprint (288x288, margin 16, middle 256x256, 16px minor / 64px major grid) ----

func _make_blueprint() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2
	var minor_step := 16
	var major_step := 64 # 4 exact major squares in 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color("#19497A")
	var wash := Color("#21568B")
	var minor_col := Color("#74B2DC")
	var major_col := Color("#A8D6F5")
	var rim := Color("#103357")
	for y in range(size):
		for x in range(size):
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var cloud := _pnoise(float(mx), float(my), mid, mid, 64.0, 139)
			var fine := _hash2(mx, my, 149)
			var c := _blend(base, wash, cloud * 0.18)
			var speck := (fine - 0.5) * 0.015
			c = Color(clampf(c.r + speck, 0.0, 1.0), clampf(c.g + speck, 0.0, 1.0), clampf(c.b + speck, 0.0, 1.0), 1.0)
			var is_major := (mx % major_step == 0) or (my % major_step == 0)
			var is_minor := (mx % minor_step == 0) or (my % minor_step == 0)
			if is_major:
				c = _blend(c, major_col, 0.36)
			elif is_minor:
				c = _blend(c, minor_col, 0.18)
			# Crisp outer edge
			var edge := mini(mini(x, size - 1 - x), mini(y, size - 1 - y))
			if edge == 0:
				c = _blend(c, rim, 0.75)
			elif edge < 3:
				c = _blend(c, rim, 0.25)
			img.set_pixel(x, y, c)
	return img


# ---- 7. Red roof (288x288, margin 16, middle 256x256, 16px barn-red vertical boards) ----

func _make_red_roof() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2
	var rib_w := 16 # 16 exact boards in 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var rib_dark := Color("#661E11")
	var hi_edge := Color("#B04833")
	var eave := Color("#4E150B")
	var tones: Array[Color] = [
		Color("#963522"), Color("#8E311E"), Color("#9D3A26"), Color("#8A2E1D"),
	]
	for y in range(size):
		for x in range(size):
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var b_idx := (mx / rib_w) % tones.size()
			var lx := mx % rib_w
			var c := tones[b_idx]
			var g1 := _pnoise(float(mx) * 2.0, float(my) * 0.4, mid, mid, 16.0, 157)
			var g2 := _hash2(mx, my, 163)
			var v := (g1 - 0.5) * 0.045 + (g2 - 0.5) * 0.018
			c = Color(clampf(c.r + v, 0.0, 1.0), clampf(c.g + v * 0.65, 0.0, 1.0), clampf(c.b + v * 0.55, 0.0, 1.0), 1.0)
			if lx == 0 or lx == 1:
				c = _blend(c, rib_dark, 0.72 if lx == 0 else 0.35)
			elif lx == 2:
				c = _blend(c, hi_edge, 0.30)
			if y <= 1 or x == 0 or x == size - 1:
				c = _blend(c, eave, 0.75)
			elif y >= size - 3:
				c = _blend(c, eave, 0.65 if y == size - 1 else 0.32)
			img.set_pixel(x, y, c)
	return img


# ---- 8. Wood crate (192x192, margin 12, middle 168x168, 24px horizontal slats) ----

func _make_wood_crate() -> Image:
	var size := 192
	var margin := 12
	var mid := size - margin * 2 # 168
	var slat_h := 24 # 7 exact slats in 168
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := Vector2(size * 0.5, size * 0.5)
	var outer := Color("#3E2412")
	var frame_wood := Color("#744B27")
	var frame_hi := Color("#8E6137")
	var frame_in := Color("#4E2F16")
	var groove := Color("#6E4724")
	var slat_hi := Color("#C99B62")
	var nail := Color("#2B190C")
	var tones: Array[Color] = [
		Color("#B1824B"), Color("#A67742"), Color("#B88952"), Color("#AA7C46"),
	]
	var nails: Array[Vector2] = [
		Vector2(5.5, 5.5), Vector2(float(size) - 5.5, 5.5),
		Vector2(5.5, float(size) - 5.5), Vector2(float(size) - 5.5, float(size) - 5.5),
	]
	for y in range(size):
		for x in range(size):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - half
			var sdf := _rbox_sdf(p, half - Vector2(0.5, 0.5), 4.0)
			var alpha := clampf(0.5 - sdf, 0.0, 1.0)
			if alpha <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var edge := mini(mini(x, size - 1 - x), mini(y, size - 1 - y))
			var c: Color
			if edge < 8:
				# Nailed outer wooden rail inside the 12px margin
				c = frame_wood
				var ng := (_hash2(x, y, 173) - 0.5) * 0.035
				c = Color(clampf(c.r + ng, 0.0, 1.0), clampf(c.g + ng * 0.85, 0.0, 1.0), clampf(c.b + ng * 0.65, 0.0, 1.0), 1.0)
				if sdf > -2.0:
					c = _blend(c, outer, clampf((sdf + 2.0) / 0.9, 0.0, 1.0))
				elif edge == 2:
					c = _blend(c, frame_hi, 0.35)
				elif edge == 7:
					c = _blend(c, frame_in, 0.72)
				# Subtle corner nails
				var px := Vector2(float(x) + 0.5, float(y) + 0.5)
				for np in nails:
					var nd := px.distance_to(np)
					if nd < 2.2:
						c = _blend(c, nail, clampf(1.8 - nd, 0.0, 1.0) * 0.85)
			else:
				# Horizontal warm pine planks (periodic in middle)
				var s_idx := (my / slat_h) % tones.size()
				var ly := my % slat_h
				c = tones[s_idx]
				var g1 := _pnoise(float(mx) * 0.4, float(my) * 2.5, mid, mid, 14.0, 181)
				var g2 := _hash2(mx, my, 191)
				var v := (g1 - 0.5) * 0.055 + (g2 - 0.5) * 0.022
				c = Color(clampf(c.r + v, 0.0, 1.0), clampf(c.g + v * 0.85, 0.0, 1.0), clampf(c.b + v * 0.65, 0.0, 1.0), 1.0)
				if ly == 0:
					c = _blend(c, groove, 0.82)
				elif ly == 1:
					c = _blend(c, slat_hi, 0.42)
				elif ly == slat_h - 1:
					c = _blend(c, groove, 0.28)
				# Subtle shadow cast by the wood rail inside the 12px margin
				if edge < 11:
					c = _blend(c, frame_in, float(11 - edge) / 3.0 * 0.35)
			c.a = alpha
			img.set_pixel(x, y, c)
	return img


# ---- 9. Focus ring (96x96, margin 12, 3 concentric crisp rings: dark-cream-dark) ----

func _make_focus_ring() -> Image:
	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := Vector2(size * 0.5, size * 0.5)
	var dark := Color("#0F191E")
	var bright := Color("#FFF9E8")
	var outer_half := half - Vector2(0.5, 0.5)
	var radius := 10.0
	for y in range(size):
		for x in range(size):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - half
			var d := _rbox_sdf(p, outer_half, radius) # 0 at outer border, negative inside
			# Outer edge coverage (d <= 0) and inner cutout (d >= -5.6)
			var outer_cov := clampf(0.5 - d, 0.0, 1.0)
			var inner_cov := clampf(d + 5.6 + 0.5, 0.0, 1.0)
			var ring_alpha := outer_cov * inner_cov
			if ring_alpha <= 0.001:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			# Depth inward from outer boundary: 0.0 .. 5.6
			var depth := -d
			# Layer 1 (outer dark): 0.0 .. 1.8
			# Layer 2 (middle bright cream): 1.8 .. 3.8
			# Layer 3 (inner dark): 3.8 .. 5.6
			var bright_in := clampf((depth - 1.55) / 0.6, 0.0, 1.0)
			var bright_out := clampf((4.05 - depth) / 0.6, 0.0, 1.0)
			var bright_mix := bright_in * bright_out
			var c := Color(
				lerpf(dark.r, bright.r, bright_mix),
				lerpf(dark.g, bright.g, bright_mix),
				lerpf(dark.b, bright.b, bright_mix),
				ring_alpha
			)
			img.set_pixel(x, y, c)
	return img


# ---- 10. Pegboard (288x288, margin 16, middle 256x256, two rows of holes every 32px) ----

func _make_pegboard() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2
	var step := 32 # 8 exact periods in 256, with a second hole in the middle of each square
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Color("#8AAD91")
	var tone := Color("#84A88C")
	var hole := Color("#3F6650")
	var lip := Color("#A9C6AE")
	var rim := Color("#4F765F")
	for y in range(size):
		for x in range(size):
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var c := _blend(base, tone, 1.0 if _pnoise(float(mx), float(my), mid, mid, 64.0, 211) > 0.5 else 0.0)
			for off: int in [0, step / 2]:
				var lx := float(_wrap_i(mx + off, step)) + 0.5 - float(step) * 0.5
				var ly := float(_wrap_i(my + off, step)) + 0.5 - float(step) * 0.5
				var d := Vector2(lx, ly).length()
				c = _blend(c, lip, clampf(3.0 - Vector2(lx - 0.6, ly - 0.8).length(), 0.0, 1.0) * 0.55)
				c = _blend(c, hole, clampf(2.4 - d, 0.0, 1.0))
			var edge := mini(mini(x, size - 1 - x), mini(y, size - 1 - y))
			if edge < 2:
				c = _blend(c, rim, 0.85 if edge == 0 else 0.35)
			img.set_pixel(x, y, c)
	return img


# ---- 11. Tackle box (96x96, margin 12, red enamel tray with a rolled edge) ----

func _make_tackle_box() -> Image:
	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := Vector2(size * 0.5, size * 0.5)
	var outline := Color("#561A10")
	var edge_col := Color("#CC5440")
	var edge_lo := Color("#8C2D1D")
	var floor_col := Color("#A83826")
	for y in range(size):
		for x in range(size):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - half
			var depth := -_rbox_sdf(p, half - Vector2(0.5, 0.5), 9.0)
			var c := floor_col
			# Light from the top left: the rolled edge is bright there and dark below.
			var lit := p.x + p.y < 0.0
			if depth < 2.0:
				c = outline
			elif depth < 5.0:
				c = edge_col if lit else edge_col.lerp(edge_lo, 0.45)
			elif depth < 6.5:
				c = edge_lo
			elif depth < 9.0 and lit:
				c = floor_col.lerp(edge_lo, 0.5)
			c.a = clampf(depth + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, c)
	return img


# ---- 12. Chart table (288x288, margin 16, wide planks lying flat, dark rim) ----

func _make_chart_table() -> Image:
	var size := 288
	var margin := 16
	var mid := size - margin * 2
	var plank_h := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := Vector2(size * 0.5, size * 0.5)
	var tones: Array[Color] = [
		Color("#6B3E28"), Color("#653A25"), Color("#70432C"), Color("#623824"),
		Color("#6D402A"), Color("#673B26"), Color("#6F412A"), Color("#643925"),
	]
	var seam := Color("#3F2114")
	var lip := Color("#83523A")
	var rim := Color("#47210F")
	for y in range(size):
		for x in range(size):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - half
			var sdf := _rbox_sdf(p, half - Vector2(0.5, 0.5), 11.0)
			var mx := _wrap_i(x - margin, mid)
			var my := _wrap_i(y - margin, mid)
			var row := my / plank_h
			var ly := my % plank_h
			var c := tones[row % tones.size()]
			var wave := _pnoise(float(mx), float(my) * 4.0, mid, mid * 4, 32.0, 211)
			var streak := _pnoise(float(mx) * 0.5, float(my) * 3.0, mid / 2, mid * 3, 8.0, 223)
			var grain := (wave - 0.5) * 0.045 + (streak - 0.5) * 0.05
			c = Color(c.r + grain, c.g + grain * 0.8, c.b + grain * 0.6, 1.0)
			if ly == 0:
				c = _blend(c, seam, 0.8)
			elif ly == 1:
				c = _blend(c, lip, 0.35)
			# One joint per plank, shifted from row to row.
			if mx == _wrap_i(40 + row * 101, mid) and ly > 0:
				c = _blend(c, seam, 0.7)
			if sdf > -8.0:
				c = rim if sdf < -1.6 else Color("#2C140A")
				c = _blend(c, lip, 0.35 if sdf < -1.6 and sdf > -3.0 and p.x + p.y < 0.0 else 0.0)
			elif sdf > -12.0:
				c = _blend(c, seam, (sdf + 12.0) / 4.0 * 0.55)
			c.a = clampf(0.5 - sdf, 0.0, 1.0)
			img.set_pixel(x, y, c)
	return img


# ---- 13. Sea Chart (one picture at 2x: water, coasts, folds, border and compass) ----
## All places are in the pixels of the chart on screen, SeaChartArt.CHART.

const CHART_SCALE := 2
const CHART_INNER := Rect2(11, 11, 884, 453)
const FIELD_CELL := 4
const COAST_INK := Color("#1C2B30")
const SKARRA_LAND: Array[Vector2] = [
	Vector2(361, 70), Vector2(368, 48), Vector2(386, 35), Vector2(411, 32), Vector2(446, 29), Vector2(466, 18), Vector2(496, 17), Vector2(529, 23),
	Vector2(559, 35), Vector2(573, 50), Vector2(586, 60), Vector2(589, 80), Vector2(588, 98), Vector2(579, 103), Vector2(556, 103), Vector2(529, 110),
	Vector2(509, 106), Vector2(496, 95), Vector2(486, 88), Vector2(473, 95), Vector2(459, 107), Vector2(446, 111), Vector2(418, 113), Vector2(388, 100),
	Vector2(374, 97), Vector2(364, 83),
]
const SALTBRIDGE_LAND: Array[Vector2] = [
	Vector2(-60, -60), Vector2(214, -60), Vector2(211, 12), Vector2(182, 52), Vector2(158, 92), Vector2(138, 113), Vector2(114, 127), Vector2(113, 143),
	Vector2(128, 167), Vector2(129, 180), Vector2(118, 207), Vector2(88, 227), Vector2(78, 243), Vector2(53, 260), Vector2(48, 273), Vector2(11, 312), Vector2(-60, 330),
]
const KESTREL_LAND: Array[Vector2] = [
	Vector2(779, 80), Vector2(783, 68), Vector2(799, 58), Vector2(826, 58), Vector2(846, 67), Vector2(856, 83), Vector2(846, 97), Vector2(823, 106), Vector2(803, 106), Vector2(786, 95),
]
## Rocks over shoals: middle and size. The water gets deep quickly around them.
const ROCKS: Array[Rect2] = [
	Rect2(327, 155, 7, 5), Rect2(341, 164, 5, 3), Rect2(211, 250, 7, 6), Rect2(608, 270, 10, 6), Rect2(594, 285, 7, 5),
	Rect2(625, 279, 6, 4), Rect2(667, 272, 7, 5), Rect2(682, 283, 6, 4), Rect2(761, 182, 9, 5), Rect2(770, 190, 5, 4),
]


func _make_sea_chart() -> Image:
	var size := Vector2i(906, 475) * CHART_SCALE
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var field := _chart_field()
	var cols := 906 / FIELD_CELL + 2
	var jag := _chart_noise(21, 26.0, 4)
	var bend := _chart_noise(22, 95.0, 3)
	var blots := _chart_noise(23, 170.0, 4)
	var bands: Array[Color] = [Color("#76B7BA"), Color("#9BCAC4"), Color("#BBD8CB"), Color("#D0DDCB"), Color("#DFE3CB")]
	var depths: Array[float] = [21.0, 43.0, 72.0, 106.0]
	var land := Color("#EDCF92")
	var paper := Color("#F0E2BC")
	var contour := Color("#4F8F93")
	for py in size.y:
		var y := (float(py) + 0.5) / CHART_SCALE
		for px in size.x:
			var x := (float(px) + 0.5) / CHART_SCALE
			var at := Vector2(x, y)
			if not CHART_INNER.has_point(at):
				img.set_pixel(px, py, paper)
				continue
			var gx := x / FIELD_CELL
			var gy := y / FIELD_CELL
			var i := int(gy) * cols + int(gx)
			var fx := gx - floorf(gx)
			var d := lerpf(lerpf(field[i], field[i + 1], fx), lerpf(field[i + cols], field[i + cols + 1], fx), gy - floorf(gy))
			var shore := d + jag.get_noise_2d(x, y) * 3.2
			var sea := d + jag.get_noise_2d(x, y) * 4.5 + bend.get_noise_2d(x, y) * minf(24.0, maxf(d, 0.0) * 0.55)
			var c := land
			if shore > 0.0:
				var band := 0
				var line := 99.0
				for k in depths.size():
					if sea > depths[k]:
						band = k + 1
					line = minf(line, absf(sea - depths[k]))
				c = bands[band].lerp(contour, clampf(1.05 - line, 0.0, 1.0) * (0.85 - band * 0.10))
			var blot := blots.get_noise_2d(x, y)
			c = c.lerp(Color("#C9B98A"), clampf(blot * 0.42, 0.0, 0.20)).lightened(clampf(-blot * 0.22, 0.0, 0.10))
			c = c.lerp(COAST_INK, clampf(1.5 + jag.get_noise_2d(y * 3.0, x * 3.0) * 1.5 - absf(shore), 0.0, 1.0))
			img.set_pixel(px, py, c)
	_chart_rhumbs(img)
	_chart_places(img)
	_chart_border(img)
	_chart_folds(img)
	_chart_compass(img, Vector2(832, 396))
	return img


func _chart_noise(seed_value: int, cell_px: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0 / cell_px
	noise.fractal_octaves = octaves
	return noise


## Distance to the nearest coast on a coarse grid, below zero on land.
func _chart_field() -> PackedFloat32Array:
	var cols := 906 / FIELD_CELL + 2
	var rows := 475 / FIELD_CELL + 2
	var out := PackedFloat32Array()
	for gy in rows:
		for gx in cols:
			var p := Vector2(gx, gy) * FIELD_CELL
			var d := 9999.0
			for shape: Array[Vector2] in [SKARRA_LAND, SALTBRIDGE_LAND, KESTREL_LAND]:
				d = minf(d, _poly_distance(p, shape))
			for rock in ROCKS:
				var off := p - rock.position
				d = minf(d, (off / rock.size).length() * minf(rock.size.x, rock.size.y) * 0.95 - rock.size.y + maxf(0.0, off.length() - 12.0) * 0.45)
			out.append(d)
	return out


func _poly_distance(p: Vector2, shape: Array[Vector2]) -> float:
	var d := 9999.0
	for i in shape.size():
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, shape[i], shape[(i + 1) % shape.size()])))
	return -d if Geometry2D.is_point_in_polygon(p, PackedVector2Array(shape)) else d


func _fill_shape(img: Image, shape: PackedVector2Array, color: Color) -> void:
	var box := Rect2(shape[0], Vector2.ZERO)
	for p in shape:
		box = box.expand(p)
	var from := Vector2i((box.position * CHART_SCALE).floor())
	var to := Vector2i((box.end * CHART_SCALE).ceil())
	for y in range(maxi(from.y, 0), mini(to.y, img.get_height())):
		for x in range(maxi(from.x, 0), mini(to.x, img.get_width())):
			var hits := 0
			for sub in 16:
				var p := (Vector2(x, y) + Vector2(sub % 4 + 0.5, sub / 4 + 0.5) * 0.25) / CHART_SCALE
				if Geometry2D.is_point_in_polygon(p, shape):
					hits += 1
			if hits > 0:
				img.set_pixel(x, y, _blend(img.get_pixel(x, y), color, color.a * hits / 16.0))


func _ink_line(img: Image, line: PackedVector2Array, color: Color, width: float) -> void:
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(width + 1.0)
		for y in range(maxi(int(box.position.y * CHART_SCALE), 0), mini(int(box.end.y * CHART_SCALE) + 1, img.get_height())):
			for x in range(maxi(int(box.position.x * CHART_SCALE), 0), mini(int(box.end.x * CHART_SCALE) + 1, img.get_width())):
				var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / CHART_SCALE
				var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				var cover := clampf((width * 0.5 - d) * CHART_SCALE + 0.5, 0.0, 1.0)
				if cover > 0.0:
					img.set_pixel(x, y, _blend(img.get_pixel(x, y), color, color.a * cover))


func _drawn(img: Image, shape: PackedVector2Array, color: Color, ink: float = 1.2) -> void:
	_fill_shape(img, shape, color)
	var line := shape.duplicate()
	line.append(shape[0])
	_ink_line(img, line, COAST_INK, ink)


func _chart_rhumbs(img: Image) -> void:
	var hub := Vector2(832, 396)
	var faint := Color(COAST_INK, 0.13)
	for i in 16:
		var way := Vector2.from_angle(TAU * i / 16.0)
		var reach := 2000.0
		if absf(way.x) > 0.01:
			reach = minf(reach, ((CHART_INNER.end.x if way.x > 0.0 else CHART_INNER.position.x) - hub.x) / way.x)
		if absf(way.y) > 0.01:
			reach = minf(reach, ((CHART_INNER.end.y if way.y > 0.0 else CHART_INNER.position.y) - hub.y) / way.y)
		_ink_line(img, PackedVector2Array([hub + way * 46.0, hub + way * reach]), faint, 0.9)


func _chart_places(img: Image) -> void:
	for hill: Array in [[Vector2(442, 71), 46.0, 30.0], [Vector2(541, 62), 50.0, 27.0], [Vector2(31, 268), 36.0, 14.0]]:
		_hill(img, hill[0], hill[1], hill[2])
	for tree: Vector2 in [Vector2(386, 82), Vector2(398, 89), Vector2(496, 61), Vector2(554, 88), Vector2(564, 80), Vector2(576, 74), Vector2(42, 195), Vector2(31, 205), Vector2(40, 247)]:
		_tree(img, tree)
	var red := Color("#B5402C")
	for house: Array in [[Vector2(441, 76), Color("#F4ECD8")], [Vector2(453, 86), Color("#DDA63A")], [Vector2(434, 93), red], [Vector2(468, 93), Color("#3F7F98")],
			[Vector2(484, 82), red], [Vector2(69, 162), red], [Vector2(90, 170), red], [Vector2(102, 156), red], [Vector2(79, 186), red], [Vector2(807, 94), Color("#8C9698")]]:
		_house(img, house[0], house[1])
	_drawn(img, PackedVector2Array([Vector2(54, 156), Vector2(60, 156), Vector2(60, 183), Vector2(54, 183)]), Color("#96452F"), 1.0)
	_light_tower(img, Vector2(574, 99))
	_light_tower(img, Vector2(824, 94))


func _hill(img: Image, foot: Vector2, width: float, height: float) -> void:
	var arc := PackedVector2Array()
	for i in 15:
		var t := i / 14.0
		arc.append(foot + Vector2((t - 0.5) * width, -height * sin(PI * pow(t, 0.92))))
	_fill_shape(img, arc, Color("#CDAA6D"))
	_ink_line(img, arc, Color("#7E6540"), 1.2)
	for i in 2:
		var top := foot + Vector2(width * (0.10 + 0.08 * i), -height * (0.80 - 0.10 * i))
		_ink_line(img, PackedVector2Array([top, top + Vector2(width * 0.10, height * 0.26)]), Color("#7E6540"), 1.0)


func _tree(img: Image, foot: Vector2) -> void:
	_ink_line(img, PackedVector2Array([foot, foot + Vector2(0, -4)]), COAST_INK, 1.6)
	_drawn(img, PackedVector2Array([foot + Vector2(-4.5, -3), foot + Vector2(0, -15), foot + Vector2(4.5, -3)]), Color("#6E9A62"), 0.9)


func _house(img: Image, foot: Vector2, wall: Color) -> void:
	_drawn(img, PackedVector2Array([foot + Vector2(-6, 0), foot + Vector2(-6, -8), foot + Vector2(6, -8), foot + Vector2(6, 0)]), wall, 1.0)
	_fill_shape(img, PackedVector2Array([foot + Vector2(-1.6, 0), foot + Vector2(-1.6, -5), foot + Vector2(1.6, -5), foot + Vector2(1.6, 0)]), Color("#F8F0DC"))
	_drawn(img, PackedVector2Array([foot + Vector2(-8, -7), foot + Vector2(0, -14), foot + Vector2(8, -7)]), Color("#6B4A35"), 1.0)


func _light_tower(img: Image, foot: Vector2) -> void:
	var white := Color("#FBF3E0")
	var red := Color("#C2392B")
	for i in 4:
		var low := 5.4 - i * 0.55
		var top := low - 0.55
		_fill_shape(img, PackedVector2Array([foot + Vector2(-low, -6.0 * i), foot + Vector2(-top, -6.0 * (i + 1)), foot + Vector2(top, -6.0 * (i + 1)), foot + Vector2(low, -6.0 * i)]), white if i % 2 == 0 else red)
	_ink_line(img, PackedVector2Array([foot + Vector2(-5.4, 0), foot + Vector2(-3.2, -24), foot + Vector2(3.2, -24), foot + Vector2(5.4, 0), foot + Vector2(-5.4, 0)]), COAST_INK, 1.0)
	_drawn(img, PackedVector2Array([foot + Vector2(-3, -24), foot + Vector2(-3, -29), foot + Vector2(3, -29), foot + Vector2(3, -24)]), Color("#F2C04A"), 1.0)
	_drawn(img, PackedVector2Array([foot + Vector2(-5, -29), foot + Vector2(0, -35), foot + Vector2(5, -29)]), red, 1.0)


## Paper edge, two ink lines and the black and white scale around the chart.
func _chart_border(img: Image) -> void:
	var outer := Rect2(3.5, 3.5, 899, 468)
	for frame: Array in [[outer, 1.0], [CHART_INNER, 1.6]]:
		var r: Rect2 = frame[0]
		_ink_line(img, PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), COAST_INK, frame[1])
	var step := 29.5
	var x := 41.0
	while x < 870.0:
		for y: float in [5.0, 466.5]:
			_fill_shape(img, PackedVector2Array([Vector2(x, y), Vector2(x + step, y), Vector2(x + step, y + 3.5), Vector2(x, y + 3.5)]), COAST_INK)
		x += step * 2.0
	var y2 := 39.0
	while y2 < 440.0:
		for x2: float in [5.0, 897.5]:
			_fill_shape(img, PackedVector2Array([Vector2(x2, y2), Vector2(x2 + 3.5, y2), Vector2(x2 + 3.5, y2 + 28.5), Vector2(x2, y2 + 28.5)]), COAST_INK)
		y2 += 57.0


## Two folds down and one across: a shadow on one side, a worn light line on the other.
func _chart_folds(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			for off: float in [x / 2.0 - 302.0, x / 2.0 - 604.0, y / 2.0 - 236.0]:
				if off > -9.0 and off < 0.0:
					c = _blend(c, Color("#6B5A38"), (9.0 + off) / 9.0 * 0.24)
				elif off >= 0.0 and off < 9.0:
					c = _blend(c, Color("#FFFBEF"), (9.0 - off) / 9.0 * (0.62 if off < 1.2 else 0.26))
			img.set_pixel(x, y, c)


func _chart_compass(img: Image, hub: Vector2) -> void:
	var ring := PackedVector2Array()
	for i in 65:
		ring.append(Vector2.from_angle(TAU * i / 64.0))
	var disc := PackedVector2Array()
	for p in ring:
		disc.append(hub + p * 34.0)
	disc.remove_at(64)
	_fill_shape(img, disc, Color("#EADFBD"))
	disc.append(disc[0])
	_ink_line(img, disc, COAST_INK, 1.2)
	for i in 36:
		_ink_line(img, PackedVector2Array([hub + Vector2.from_angle(TAU * i / 36.0) * 28.0, hub + Vector2.from_angle(TAU * (i + 0.45) / 36.0) * 28.0]), Color(COAST_INK, 0.7), 0.8)
	for spec: Array in [[PI * 0.25, 27.0, 6.0], [0.0, 42.0, 7.5]]:
		for i in 4:
			var way := Vector2.from_angle(float(spec[0]) + PI * 0.5 * i - PI * 0.5)
			var tip := hub + way * float(spec[1])
			var north := i == 0 and float(spec[0]) == 0.0
			for side: float in [-1.0, 1.0]:
				var waist := hub + way.rotated(PI * 0.25 * side) * float(spec[2])
				var dark := Color("#A8281F") if north else COAST_INK
				_fill_shape(img, PackedVector2Array([hub, waist, tip]), dark if side < 0.0 else (Color("#C9493B") if north else Color("#F8F0DA")))
			var a := hub + way.rotated(-PI * 0.25) * float(spec[2])
			var b := hub + way.rotated(PI * 0.25) * float(spec[2])
			_ink_line(img, PackedVector2Array([a, tip, b]), COAST_INK, 1.0)
	var hub_disc := PackedVector2Array()
	for i in 20:
		hub_disc.append(hub + ring[i * 3] * 3.0)
	_drawn(img, hub_disc, Color("#E2AE3C"), 1.0)
