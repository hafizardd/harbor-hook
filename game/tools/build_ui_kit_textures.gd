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
