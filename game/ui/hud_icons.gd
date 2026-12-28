class_name HudIcons
extends RefCounted
## Procedural, anti-aliased HUD icons rasterised from signed-distance shapes into ImageTextures.
## Avoids font glyph gaps on Web (★ ✓ ○ ⚓ …) and keeps the UI asset-free and crisp at any scale.

const SIZE := 64
const RASTER_SIZE := 32 # rasterise SDF at 32x32 (4x fewer GDScript pixels), native resize to 64x64
static var _cache: Dictionary = {}
static var _star_cache: Dictionary = {}


## Drops the cached icon textures (App.quit() calls this, see #10).
static func clear_cache() -> void:
	_cache = {}

const INK := Color(0.16, 0.20, 0.22)
const ORANGE := Color(0.93, 0.42, 0.18)
const GOLD := Color(0.96, 0.74, 0.22)
const TEAL := Color(0.18, 0.50, 0.54)
const GREEN := Color(0.24, 0.62, 0.40)
const CREAM := Color(0.99, 0.96, 0.90)
const RED := Color(0.78, 0.25, 0.20)


static func get_icon(icon_name: String, tint: Color = Color(0, 0, 0, 0)) -> ImageTexture:
	var key := icon_name + "|" + tint.to_html()
	if _cache.has(key):
		return _cache[key]
	var buf := PackedByteArray()
	buf.resize(RASTER_SIZE * RASTER_SIZE * 4)
	var inv_size := 2.0 / float(RASTER_SIZE)
	var idx := 0
	for y in range(RASTER_SIZE):
		var py := (float(y) + 0.5) * inv_size - 1.0
		for x in range(RASTER_SIZE):
			var p := Vector2((float(x) + 0.5) * inv_size - 1.0, py)
			var c := _shade(icon_name, p, tint)
			if c.a > 0.0:
				buf[idx] = clampi(int(c.r * 255.0 + 0.5), 0, 255)
				buf[idx + 1] = clampi(int(c.g * 255.0 + 0.5), 0, 255)
				buf[idx + 2] = clampi(int(c.b * 255.0 + 0.5), 0, 255)
				buf[idx + 3] = clampi(int(c.a * 255.0 + 0.5), 0, 255)
			idx += 4
	var img := Image.create_from_data(RASTER_SIZE, RASTER_SIZE, false, Image.FORMAT_RGBA8, buf)
	img.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# ---- SDF primitives (p in -1..1, y down) ----
static func _circle(p: Vector2, c: Vector2, r: float) -> float:
	return p.distance_to(c) - r


static func _box(p: Vector2, c: Vector2, half: Vector2, r: float = 0.0) -> float:
	var d := (p - c).abs() - half + Vector2(r, r)
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0) - r


static func _seg(p: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - r


static func _poly(p: Vector2, pts: PackedVector2Array) -> float:
	var d := (p - pts[0]).dot(p - pts[0])
	var s := 1.0
	var j := pts.size() - 1
	for i in range(pts.size()):
		var e := pts[j] - pts[i]
		var w := p - pts[i]
		var b := w - e * clampf(w.dot(e) / e.dot(e), 0.0, 1.0)
		d = minf(d, b.dot(b))
		var c1 := p.y >= pts[i].y
		var c2 := p.y < pts[j].y
		var c3 := e.x * w.y > e.y * w.x
		if (c1 and c2 and c3) or (not c1 and not c2 and not c3):
			s = -s
		j = i
	return s * sqrt(d)


static func _star_pts(r_out: float, r_in: float, center: Vector2) -> PackedVector2Array:
	var key := "%.3f|%.3f|%.3f|%.3f" % [r_out, r_in, center.x, center.y]
	if _star_cache.has(key):
		return _star_cache[key] as PackedVector2Array
	var pts := PackedVector2Array()
	for i in range(10):
		var a := -PI * 0.5 + float(i) * PI / 5.0
		var r := r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	_star_cache[key] = pts
	return pts


static func _cov(d: float) -> float:
	# anti-aliased coverage, ~1.5px feather at raster resolution
	return clampf(0.5 - d * float(RASTER_SIZE) * 0.5 / 1.4, 0.0, 1.0)


static func _over(dst: Color, col: Color, cov: float) -> Color:
	if cov <= 0.0:
		return dst
	var a := col.a * cov
	var out_a := a + dst.a * (1.0 - a)
	if out_a <= 0.0:
		return Color(0, 0, 0, 0)
	var rgb := (Color(col.r, col.g, col.b) * a + Color(dst.r, dst.g, dst.b) * dst.a * (1.0 - a)) / out_a
	return Color(rgb.r, rgb.g, rgb.b, out_a)


static func _shade(icon_name: String, p: Vector2, tint: Color) -> Color:
	var c := Color(0, 0, 0, 0)
	var ink := tint if tint.a > 0.0 else INK
	match icon_name:
		"coin":
			c = _over(c, Color(0.72, 0.50, 0.12), _cov(_circle(p, Vector2(0, 0.06), 0.82)))
			c = _over(c, GOLD, _cov(_circle(p, Vector2(0, -0.02), 0.80)))
			c = _over(c, Color(1.0, 0.86, 0.45), _cov(_circle(p, Vector2(0, -0.02), 0.56)))
			c = _over(c, Color(0.80, 0.56, 0.14), _cov(_box(p, Vector2(0, -0.02), Vector2(0.12, 0.34), 0.06)))
		"star":
			var col: Color = tint if tint.a > 0.0 else GOLD
			c = _over(c, col.darkened(0.28), _cov(_poly(p, _star_pts(0.92, 0.42, Vector2(0, 0.08)))))
			c = _over(c, col, _cov(_poly(p, _star_pts(0.88, 0.40, Vector2(0, 0.0)))))
		"book":
			if tint.a > 0.0:
				c = _over(c, ink, _cov(_box(p, Vector2(0, 0.0), Vector2(0.70, 0.74), 0.10)))
				var spine := _cov(_seg(p, Vector2(-0.36, -0.58), Vector2(-0.36, 0.58), 0.06))
				var l1 := _cov(_seg(p, Vector2(-0.14, -0.26), Vector2(0.44, -0.26), 0.07))
				var l2 := _cov(_seg(p, Vector2(-0.14, 0.04), Vector2(0.44, 0.04), 0.07))
				var l3 := _cov(_seg(p, Vector2(-0.14, 0.34), Vector2(0.28, 0.34), 0.07))
				c.a *= 1.0 - maxf(maxf(spine, l1), maxf(l2, l3)) * 0.92
			else:
				c = _over(c, TEAL.darkened(0.3), _cov(_box(p, Vector2(0, 0.06), Vector2(0.72, 0.74), 0.1)))
				c = _over(c, TEAL, _cov(_box(p, Vector2(0, 0.0), Vector2(0.70, 0.72), 0.1)))
				c = _over(c, CREAM, _cov(_box(p, Vector2(0.12, 0.0), Vector2(0.44, 0.56), 0.04)))
				c = _over(c, TEAL.darkened(0.2), _cov(_seg(p, Vector2(-0.05, -0.25), Vector2(0.4, -0.25), 0.05)))
				c = _over(c, TEAL.darkened(0.2), _cov(_seg(p, Vector2(-0.05, 0.0), Vector2(0.4, 0.0), 0.05)))
		"check":
			c = _over(c, GREEN.darkened(0.25), _cov(_circle(p, Vector2(0, 0.05), 0.86)))
			c = _over(c, GREEN, _cov(_circle(p, Vector2(0, 0), 0.84)))
			var dc := minf(_seg(p, Vector2(-0.42, 0.02), Vector2(-0.12, 0.32), 0.12), _seg(p, Vector2(-0.12, 0.32), Vector2(0.44, -0.3), 0.12))
			c = _over(c, Color.WHITE, _cov(dc))
		"tick":
			var dt := minf(_seg(p, Vector2(-0.48, 0.04), Vector2(-0.14, 0.40), 0.14), _seg(p, Vector2(-0.14, 0.40), Vector2(0.50, -0.36), 0.14))
			c = _over(c, ink, _cov(dt))
		"ring":
			var dr := absf(_circle(p, Vector2.ZERO, 0.7)) - 0.12
			c = _over(c, Color(0.55, 0.50, 0.42), _cov(dr))
		"boat":
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.9, 0.1), Vector2(0.9, 0.1), Vector2(0.6, 0.62), Vector2(-0.6, 0.62)]))))
			c = _over(c, ink, _cov(_box(p, Vector2(-0.1, -0.12), Vector2(0.34, 0.22), 0.06)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.2, -0.8), Vector2(0.2, 0.1), 0.06)))
		"fish":
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(0.55, 0.0), Vector2(0.95, -0.42), Vector2(0.95, 0.42)]))))
			var body := (Vector2(p.x / 0.72, p.y / 0.42) - Vector2(-0.15 / 0.72, 0)).length() - 1.0
			c = _over(c, ink, _cov(body * 0.42))
			c = _over(c, Color(1, 1, 1, 0.95), _cov(_circle(p, Vector2(-0.4, -0.08), 0.09)))
		"market":
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.9, -0.3), Vector2(0.0, -0.85), Vector2(0.9, -0.3)]))))
			c = _over(c, ink, _cov(_box(p, Vector2(0, 0.28), Vector2(0.72, 0.52), 0.06)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_box(p, Vector2(0, 0.42), Vector2(0.22, 0.38), 0.04)))
		"staff":
			c = _over(c, ink, _cov(_circle(p, Vector2(0, -0.42), 0.32)))
			c = _over(c, ink, _cov(_box(p, Vector2(0, 0.5), Vector2(0.66, 0.4), 0.3)))
		"build":
			var hd := _box(p.rotated(-0.78), Vector2(0.0, -0.55), Vector2(0.48, 0.18), 0.06)
			c = _over(c, ink, _cov(hd))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.1, -0.1), Vector2(0.62, 0.7), 0.13)))
		"pause":
			c = _over(c, ink, _cov(_box(p, Vector2(-0.3, 0), Vector2(0.16, 0.62), 0.06)))
			c = _over(c, ink, _cov(_box(p, Vector2(0.3, 0), Vector2(0.16, 0.62), 0.06)))
		"play":
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.5, -0.7), Vector2(0.75, 0.0), Vector2(-0.5, 0.7)]))))
		"sun":
			c = _over(c, GOLD, _cov(_circle(p, Vector2.ZERO, 0.42)))
			for i in range(8):
				var a := float(i) * PI / 4.0
				c = _over(c, GOLD, _cov(_seg(p, Vector2(cos(a), sin(a)) * 0.6, Vector2(cos(a), sin(a)) * 0.86, 0.08)))
		"moon":
			var dm := maxf(_circle(p, Vector2(0, 0), 0.72), -_circle(p, Vector2(0.38, -0.28), 0.58))
			c = _over(c, Color(0.42, 0.50, 0.78), _cov(dm))
		"menu":
			for y in [-0.5, 0.0, 0.5]:
				c = _over(c, ink, _cov(_seg(p, Vector2(-0.58, y), Vector2(0.58, y), 0.13)))
		"save":
			c = _over(c, ink, _cov(_box(p, Vector2(0, 0), Vector2(0.74, 0.74), 0.12)))
			var shutter := _cov(_box(p, Vector2(0, -0.42), Vector2(0.4, 0.2), 0.03))
			var hub := _cov(_circle(p, Vector2(0, 0.3), 0.22))
			if tint.a == 0.0:
				c = _over(c, Color(1, 1, 1, 0.9), shutter)
				c = _over(c, Color(1, 1, 1, 0.9), hub)
			else:
				# Punch the label & hub through when drawn in a single tint (e.g. white on orange).
				c.a *= 1.0 - maxf(shutter, hub) * 0.92
		"load":
			c = _over(c, ink, _cov(_box(p, Vector2(0, 0.12), Vector2(0.8, 0.56), 0.1)))
			c = _over(c, ink, _cov(_box(p, Vector2(-0.4, -0.5), Vector2(0.38, 0.14), 0.06)))
		"rot_left", "rot_right":
			var q := p if icon_name == "rot_right" else Vector2(-p.x, p.y)
			var arc := absf(_circle(q, Vector2(0.0, 0.08), 0.56)) - 0.12
			if q.x > 0.0 and q.y < 0.08:
				arc = 1.0 # gap in the top-right quadrant where the arrow head sits
			c = _over(c, ink, _cov(arc))
			c = _over(c, ink, _cov(_poly(q, PackedVector2Array([Vector2(0.28, 0.1), Vector2(0.86, 0.1), Vector2(0.57, -0.38)]))))
		"zoom_in", "zoom_out":
			var lens := absf(_circle(p, Vector2(-0.15, -0.15), 0.52)) - 0.11
			c = _over(c, ink, _cov(lens))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.25, 0.25), Vector2(0.72, 0.72), 0.14)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.38, -0.15), Vector2(0.08, -0.15), 0.07)))
			if icon_name == "zoom_in":
				c = _over(c, ink, _cov(_seg(p, Vector2(-0.15, -0.38), Vector2(-0.15, 0.08), 0.07)))
		"close":
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.5, -0.5), Vector2(0.5, 0.5), 0.12)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.5, -0.5), Vector2(-0.5, 0.5), 0.12)))
		"chevron_down":
			c = _over(c, ink, _cov(minf(_seg(p, Vector2(-0.5, -0.2), Vector2(0.0, 0.3), 0.11), _seg(p, Vector2(0.0, 0.3), Vector2(0.5, -0.2), 0.11))))
		"chevron_up":
			c = _over(c, ink, _cov(minf(_seg(p, Vector2(-0.5, 0.2), Vector2(0.0, -0.3), 0.11), _seg(p, Vector2(0.0, -0.3), Vector2(0.5, 0.2), 0.11))))
		"crate":
			if tint.a > 0.0:
				c = _over(c, ink, _cov(_box(p, Vector2(0, 0.0), Vector2(0.76, 0.60), 0.08)))
				var slat1 := _cov(_seg(p, Vector2(-0.62, -0.20), Vector2(0.62, -0.20), 0.07))
				var slat2 := _cov(_seg(p, Vector2(-0.62, 0.20), Vector2(0.62, 0.20), 0.07))
				c.a *= 1.0 - maxf(slat1, slat2) * 0.92
			else:
				c = _over(c, Color(0.56, 0.38, 0.22), _cov(_box(p, Vector2(0, 0.06), Vector2(0.78, 0.6), 0.08)))
				c = _over(c, Color(0.72, 0.52, 0.32), _cov(_box(p, Vector2(0, 0.0), Vector2(0.76, 0.58), 0.08)))
				c = _over(c, Color(0.56, 0.38, 0.22), _cov(_seg(p, Vector2(-0.7, -0.2), Vector2(0.7, -0.2), 0.06)))
				c = _over(c, Color(0.56, 0.38, 0.22), _cov(_seg(p, Vector2(-0.7, 0.2), Vector2(0.7, 0.2), 0.06)))
		"camera":
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.12), Vector2(0.84, 0.52), 0.14)))
			c = _over(c, ink, _cov(_box(p, Vector2(-0.08, -0.46), Vector2(0.32, 0.16), 0.07)))
			c.a *= 1.0 - _cov(absf(_circle(p, Vector2(0.0, 0.12), 0.30)) - 0.08)
		"filter":
			# Three overlapping lenses.
			for i in range(3):
				var fa := -PI * 0.5 + float(i) * TAU / 3.0
				c = _over(c, ink, _cov(absf(_circle(p, Vector2(cos(fa), sin(fa)) * 0.36 + Vector2(0.0, 0.08), 0.44)) - 0.09))
		"frame":
			c = _over(c, ink, _cov(absf(_box(p, Vector2.ZERO, Vector2(0.72, 0.60), 0.06)) - 0.09))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.52, 0.40), Vector2(-0.14, -0.16), Vector2(0.12, 0.18), Vector2(0.26, 0.02), Vector2(0.54, 0.40)]))))
			c = _over(c, ink, _cov(_circle(p, Vector2(0.30, -0.24), 0.11)))
		"vignette":
			c = _over(c, ink, _cov(maxf(_box(p, Vector2.ZERO, Vector2(0.82, 0.70), 0.08), -(Vector2(p.x / 0.62, p.y / 0.50).length() - 1.0) * 0.5)))
		"eye":
			c = _over(c, ink, _cov(maxf(_circle(p, Vector2(0.0, 0.52), 0.98), _circle(p, Vector2(0.0, -0.52), 0.98))))
			c.a *= 1.0 - _cov(absf(_circle(p, Vector2.ZERO, 0.24)) - 0.08)
		"clock":
			c = _over(c, ink, _cov(absf(_circle(p, Vector2.ZERO, 0.72)) - 0.11))
			c = _over(c, ink, _cov(_seg(p, Vector2.ZERO, Vector2(0.0, -0.45), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2.ZERO, Vector2(0.32, 0.12), 0.08)))
		"lock":
			var shackle := absf(_circle(p, Vector2(0, -0.24), 0.36)) - 0.11
			if p.y > -0.24:
				shackle = 1.0
			c = _over(c, ink, _cov(shackle))
			if tint.a > 0.0 and ink.get_luminance() > 0.65:
				c = _over(c, ink, _cov(_box(p, Vector2(0, 0.24), Vector2(0.62, 0.46), 0.08)))
				var kh := maxf(_cov(_circle(p, Vector2(0, 0.20), 0.11)), _cov(_box(p, Vector2(0, 0.36), Vector2(0.06, 0.13), 0.03)))
				c.a *= 1.0 - kh * 0.92
			else:
				c = _over(c, ink.darkened(0.18), _cov(_box(p, Vector2(0, 0.24), Vector2(0.62, 0.46), 0.08)))
				c = _over(c, CREAM, _cov(_circle(p, Vector2(0, 0.20), 0.10)))
				c = _over(c, CREAM, _cov(_box(p, Vector2(0, 0.36), Vector2(0.05, 0.12), 0.03)))
		"perk":
			# A medal: a chunky disc on two ribbon tails.
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.42, 0.2), Vector2(-0.5, 0.92), Vector2(-0.12, 0.66), Vector2(0.0, 0.9)]))))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(0.42, 0.2), Vector2(0.5, 0.92), Vector2(0.12, 0.66), Vector2(0.0, 0.9)]))))
			c = _over(c, ink, _cov(_circle(p, Vector2(0, -0.18), 0.56)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_poly(p, _star_pts(0.28, 0.12, Vector2(0, -0.18)))))
		"rod":
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.7, 0.78), Vector2(0.62, -0.7), 0.1)))
			c = _over(c, ink, _cov(_circle(p, Vector2(-0.24, 0.26), 0.2)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_circle(p, Vector2(-0.24, 0.26), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.62, -0.7), Vector2(0.7, 0.5), 0.05)))
			c = _over(c, ink, _cov(_circle(p, Vector2(0.7, 0.62), 0.1)))
		"net":
			c = _over(c, ink, _cov(absf(_circle(p, Vector2(0, -0.1), 0.58)) - 0.1))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.36, 0.38), Vector2(0.78, 0.86), 0.11)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.4, -0.1), Vector2(0.4, -0.1), 0.05)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0, -0.68), Vector2(0, 0.48), 0.05)))
		"pot":
			c = _over(c, ink, _cov(absf(_box(p, Vector2(0, 0.2), Vector2(0.72, 0.42), 0.16)) - 0.08))
			c = _over(c, ink, _cov(maxf(absf(_circle(p, Vector2(0, -0.2), 0.52)) - 0.08, p.y + 0.2)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.36, -0.16), Vector2(-0.36, 0.6), 0.05)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.36, -0.16), Vector2(0.36, 0.6), 0.05)))
			c = _over(c, ink, _cov(_circle(p, Vector2(0, 0.24), 0.2)))
		"bait":
			c = _over(c, ink, _cov(_seg(p, Vector2(0.1, -0.8), Vector2(0.1, 0.1), 0.1)))
			var hook := absf(_circle(p, Vector2(-0.08, 0.2), 0.36)) - 0.09
			if p.y < 0.2:
				hook = 1.0
			c = _over(c, ink, _cov(hook))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.1, -0.8), Vector2(-0.18, -0.8), 0.09)))
			c = _over(c, ink, _cov(_circle(p, Vector2(0.5, 0.32), 0.2)))
			c = _over(c, Color(1, 1, 1, 0.85), _cov(_circle(p, Vector2(0.5, 0.32), 0.08)))
		"engine":
			c = _over(c, ink, _cov(_box(p, Vector2(-0.16, 0.04), Vector2(0.5, 0.4), 0.08)))
			c = _over(c, ink, _cov(_box(p, Vector2(-0.16, -0.48), Vector2(0.26, 0.12), 0.04)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.34, 0.04), Vector2(0.66, 0.04), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.66, -0.34), Vector2(0.66, 0.42), 0.09)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.66, -0.2), Vector2(0.88, 0.04), 0.09)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.66, 0.28), Vector2(0.88, 0.04), 0.09)))
		"hull":
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.9, -0.28), Vector2(0.9, -0.28), Vector2(0.58, 0.5), Vector2(-0.58, 0.5)]))))
			c = _over(c, Color(1, 1, 1, 0.85), _cov(_seg(p, Vector2(-0.66, -0.04), Vector2(0.66, -0.04), 0.06)))
			c = _over(c, Color(1, 1, 1, 0.85), _cov(_seg(p, Vector2(-0.3, -0.28), Vector2(-0.2, 0.5), 0.05)))
			c = _over(c, Color(1, 1, 1, 0.85), _cov(_seg(p, Vector2(0.3, -0.28), Vector2(0.2, 0.5), 0.05)))
		"sonar":
			c = _over(c, ink, _cov(_box(p, Vector2(0, 0.04), Vector2(0.78, 0.6), 0.1)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_box(p, Vector2(0, 0.04), Vector2(0.62, 0.44), 0.05)))
			for i in range(1, 4):
				c = _over(c, ink, _cov(absf(_circle(p, Vector2(-0.24, 0.3), 0.16 * float(i))) - 0.04))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.42, -0.56), Vector2(0.42, -0.56), 0.06)))
		"icebox":
			c = _over(c, ink, _cov(_box(p, Vector2(0, 0.1), Vector2(0.66, 0.66), 0.08)))
			c = _over(c, ink, _cov(_box(p, Vector2(0, -0.52), Vector2(0.72, 0.14), 0.05)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_seg(p, Vector2(-0.66, -0.1), Vector2(0.66, -0.1), 0.06)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_seg(p, Vector2(-0.4, 0.24), Vector2(0.4, 0.24), 0.05)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_seg(p, Vector2(-0.4, 0.46), Vector2(0.4, 0.46), 0.05)))
		"winch":
			c = _over(c, ink, _cov(absf(_circle(p, Vector2(0, -0.1), 0.48)) - 0.12))
			c = _over(c, ink, _cov(_circle(p, Vector2(0, -0.1), 0.14)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.42, -0.1), Vector2(0.78, -0.1), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.78, -0.1), Vector2(0.78, 0.42), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.78, 0.42), Vector2(0.54, 0.62), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.66, 0.62), Vector2(0.66, 0.62), 0.1)))
		"lights":
			c = _over(c, ink, _cov(_seg(p, Vector2(0.0, -0.12), Vector2(-0.52, 0.72), 0.05)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.0, -0.12), Vector2(0.52, 0.72), 0.05)))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.3, 0.7), Vector2(0.3, 0.7), Vector2(0.16, 0.92), Vector2(-0.16, 0.92)]))))
			c = _over(c, ink, _cov(_circle(p, Vector2(0, -0.34), 0.3)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_circle(p, Vector2(0, -0.34), 0.12)))
			c = _over(c, ink, _cov(_box(p, Vector2(0, -0.02), Vector2(0.42, 0.1), 0.04)))
		"bag":
			var handle := absf(_circle(p, Vector2(0, -0.28), 0.32)) - 0.07
			if p.y > -0.28:
				handle = 1.0
			c = _over(c, ink, _cov(handle))
			c = _over(c, ink, _cov(_box(p, Vector2(0, 0.18), Vector2(0.68, 0.5), 0.12)))
			c = _over(c, Color(1, 1, 1, 0.85), _cov(_seg(p, Vector2(-0.56, 0.02), Vector2(0.56, 0.02), 0.05)))
			c = _over(c, Color(1, 1, 1, 0.85), _cov(_box(p, Vector2(0, 0.12), Vector2(0.13, 0.1), 0.03)))
		"storm":
			c = _over(c, ink, _cov(minf(_circle(p, Vector2(-0.34, -0.22), 0.3), _circle(p, Vector2(0.14, -0.3), 0.38))))
			c = _over(c, ink, _cov(_box(p, Vector2(-0.06, -0.06), Vector2(0.52, 0.2), 0.1)))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([
				Vector2(0.08, 0.08), Vector2(-0.16, 0.08), Vector2(-0.02, 0.34),
				Vector2(-0.2, 0.34), Vector2(0.2, 0.88), Vector2(0.08, 0.48),
				Vector2(0.28, 0.48),
			]))))
		"harbor":
			# A pier shack on a timber deck with pilings.
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.6, -0.2), Vector2(0.0, -0.72), Vector2(0.6, -0.2)]))))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.04), Vector2(0.42, 0.26), 0.04)))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.36), Vector2(0.86, 0.08), 0.03)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.58, 0.44), Vector2(-0.58, 0.78), 0.07)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.58, 0.44), Vector2(0.58, 0.78), 0.07)))
			if tint.a > 0.0 and ink.get_luminance() > 0.65:
				c.a *= 1.0 - _cov(_box(p, Vector2(0.0, 0.08), Vector2(0.13, 0.18), 0.03)) * 0.92
			else:
				c = _over(c, Color(1, 1, 1, 0.88), _cov(_box(p, Vector2(0.0, 0.06), Vector2(0.12, 0.16), 0.03)))
		"hammer":
			# A chunky mallet: heavy head, straight handle.
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, -0.5), Vector2(0.58, 0.2), 0.07)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.0, -0.32), Vector2(0.0, 0.78), 0.11)))
			c = _over(c, Color(1, 1, 1, 0.8), _cov(_box(p, Vector2(-0.38, -0.5), Vector2(0.05, 0.12), 0.02)))
		"wave":
			# Two stacked chunky wave crests.
			for row in range(2):
				var wy := -0.32 + float(row) * 0.64
				var arc_left := absf(_circle(p, Vector2(-0.3, wy), 0.3)) - 0.11
				var arc_right := absf(_circle(p, Vector2(0.3, wy), 0.3)) - 0.11
				if p.y > wy:
					arc_left = 1.0
				if p.y < wy:
					arc_right = 1.0
				c = _over(c, ink, _cov(arc_left))
				c = _over(c, ink, _cov(arc_right))
		"town":
			# A row of three gabled houses on a quay line.
			c = _over(c, ink, _cov(_box(p, Vector2(-0.52, 0.34), Vector2(0.24, 0.34), 0.03)))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.86, 0.02), Vector2(-0.52, -0.38), Vector2(-0.18, 0.02)]))))
			c = _over(c, ink, _cov(_box(p, Vector2(0.54, 0.4), Vector2(0.22, 0.28), 0.03)))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(0.24, 0.14), Vector2(0.54, -0.22), Vector2(0.84, 0.14)]))))
			c = _over(c, ink, _cov(_box(p, Vector2(0.02, 0.28), Vector2(0.28, 0.4), 0.03)))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.36, -0.1), Vector2(0.02, -0.6), Vector2(0.4, -0.1)]))))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.24, -0.48), Vector2(0.24, -0.82), 0.07)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_box(p, Vector2(0.02, 0.2), Vector2(0.1, 0.12), 0.03)))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.7), Vector2(0.88, 0.06), 0.03)))
		"lighthouse":
			# A banded tower with a lantern roof and light rays.
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.34, 0.78), Vector2(0.34, 0.78), Vector2(0.2, -0.08), Vector2(-0.2, -0.08)]))))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, -0.22), Vector2(0.28, 0.14), 0.04)))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.26, -0.36), Vector2(0.0, -0.7), Vector2(0.26, -0.36)]))))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_box(p, Vector2(0.0, 0.2), Vector2(0.19, 0.07), 0.02)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_box(p, Vector2(0.0, 0.5), Vector2(0.21, 0.07), 0.02)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.4, -0.24), Vector2(0.68, -0.36), 0.06)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.4, -0.12), Vector2(0.7, -0.06), 0.06)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.4, -0.24), Vector2(-0.68, -0.36), 0.06)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.4, -0.12), Vector2(-0.7, -0.06), 0.06)))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.84), Vector2(0.56, 0.07), 0.03)))
		"plot":
			# A map pin marking a harbor plot.
			var pin_round := _circle(p, Vector2(0.0, -0.26), 0.46)
			var pin_tip := _poly(p, PackedVector2Array([Vector2(-0.42, 0.02), Vector2(0.42, 0.02), Vector2(0.0, 0.86)]))
			c = _over(c, ink, _cov(minf(pin_round, pin_tip)))
			c = _over(c, CREAM, _cov(_circle(p, Vector2(0.0, -0.26), 0.19)))
		"chart":
			# Folded nautical sea chart with route line and X mark.
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.84, -0.58), Vector2(-0.28, -0.76), Vector2(0.28, -0.56), Vector2(0.84, -0.74), Vector2(0.84, 0.58), Vector2(0.28, 0.76), Vector2(-0.28, 0.56), Vector2(-0.84, 0.74)]))))
			c = _over(c, CREAM, _cov(_poly(p, PackedVector2Array([Vector2(-0.70, -0.46), Vector2(-0.28, -0.60), Vector2(0.28, -0.42), Vector2(0.70, -0.56), Vector2(0.70, 0.46), Vector2(0.28, 0.60), Vector2(-0.28, 0.42), Vector2(-0.70, 0.56)]))))
			c = _over(c, TEAL, _cov(_seg(p, Vector2(-0.46, 0.22), Vector2(-0.08, -0.10), 0.07)))
			c = _over(c, TEAL, _cov(_seg(p, Vector2(-0.08, -0.10), Vector2(0.32, 0.06), 0.07)))
			c = _over(c, ORANGE, _cov(_circle(p, Vector2(0.36, 0.04), 0.14)))
		"compass":
			c = _over(c, ink, _cov(absf(_circle(p, Vector2.ZERO, 0.76)) - 0.10))
			if tint.a > 0.0:
				c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(0.0, -0.60), Vector2(0.19, 0.0), Vector2(-0.19, 0.0)]))))
				c = _over(c, Color(ink.r, ink.g, ink.b, 0.55), _cov(_poly(p, PackedVector2Array([Vector2(0.0, 0.60), Vector2(0.19, 0.0), Vector2(-0.19, 0.0)]))))
				c.a *= 1.0 - _cov(_circle(p, Vector2.ZERO, 0.11)) * 0.92
			else:
				c = _over(c, ORANGE, _cov(_poly(p, PackedVector2Array([Vector2(0.0, -0.60), Vector2(0.18, 0.0), Vector2(-0.18, 0.0)]))))
				c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(0.0, 0.60), Vector2(0.18, 0.0), Vector2(-0.18, 0.0)]))))
				c = _over(c, CREAM, _cov(_circle(p, Vector2.ZERO, 0.10)))
		"wrench":
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.62, 0.62), Vector2(0.28, -0.28), 0.16)))
			var head := _circle(p, Vector2(0.40, -0.40), 0.36)
			var bite := _box(p.rotated(0.785), Vector2(0.0, -0.78), Vector2(0.18, 0.26), 0.02)
			c = _over(c, ink, _cov(maxf(head, -bite)))
		"galley":
			# Warm stew pot with lid handle and steam curl.
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.24), Vector2(0.62, 0.42), 0.14)))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, -0.20), Vector2(0.70, 0.09), 0.05)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.16, -0.34), Vector2(0.16, -0.34), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.78, 0.08), Vector2(-0.62, 0.08), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.62, 0.08), Vector2(0.78, 0.08), 0.08)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.22, -0.56), Vector2(-0.14, -0.78), 0.06)))
			c = _over(c, ink, _cov(_seg(p, Vector2(0.18, -0.56), Vector2(0.26, -0.78), 0.06)))
		"heart":
			var hl := _circle(p, Vector2(-0.34, -0.22), 0.38)
			var hr := _circle(p, Vector2(0.34, -0.22), 0.38)
			var hb := _poly(p, PackedVector2Array([Vector2(-0.70, -0.06), Vector2(0.70, -0.06), Vector2(0.0, 0.78)]))
			c = _over(c, tint if tint.a > 0.0 else RED, _cov(minf(minf(hl, hr), hb)))
		"heart_empty":
			var hel := _circle(p, Vector2(-0.34, -0.22), 0.38)
			var her := _circle(p, Vector2(0.34, -0.22), 0.38)
			var heb := _poly(p, PackedVector2Array([Vector2(-0.70, -0.06), Vector2(0.70, -0.06), Vector2(0.0, 0.78)]))
			var he_sdf := absf(minf(minf(hel, her), heb) + 0.08) - 0.10
			c = _over(c, ink, _cov(he_sdf))
		"bolt":
			c = _over(c, tint if tint.a > 0.0 else GOLD, _cov(_poly(p, PackedVector2Array([
				Vector2(0.18, -0.84), Vector2(-0.44, 0.06), Vector2(-0.02, 0.06),
				Vector2(-0.20, 0.84), Vector2(0.46, -0.10), Vector2(0.02, -0.10),
			]))))
		"repeat":
			var r_arc := absf(_circle(p, Vector2.ZERO, 0.56)) - 0.11
			if p.x > 0.1 and p.y > -0.35 and p.y < 0.25:
				r_arc = 1.0
			c = _over(c, ink, _cov(r_arc))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(0.18, -0.78), Vector2(0.68, -0.34), Vector2(0.14, -0.18)]))))
		"alert":
			var alert_bg: Color = tint if tint.a > 0.0 else ORANGE
			var alert_fg: Color = INK if alert_bg.get_luminance() > 0.65 else CREAM
			c = _over(c, alert_bg, _cov(_poly(p, PackedVector2Array([Vector2(0.0, -0.82), Vector2(0.84, 0.72), Vector2(-0.84, 0.72)]))))
			c = _over(c, alert_fg, _cov(_seg(p, Vector2(0.0, -0.34), Vector2(0.0, 0.20), 0.10)))
			c = _over(c, alert_fg, _cov(_circle(p, Vector2(0.0, 0.48), 0.10)))
		"train":
			# Training anchor/lifebuoy badge -> upward chevron stack.
			c = _over(c, ink, _cov(minf(_seg(p, Vector2(-0.56, 0.44), Vector2(0.0, -0.12), 0.12), _seg(p, Vector2(0.0, -0.12), Vector2(0.56, 0.44), 0.12))))
			c = _over(c, ink, _cov(minf(_seg(p, Vector2(-0.56, -0.04), Vector2(0.0, -0.60), 0.12), _seg(p, Vector2(0.0, -0.60), Vector2(0.56, -0.04), 0.12))))
		"quest":
			# Rolled parchment scroll with orange wax seal.
			c = _over(c, ink.darkened(0.22), _cov(_box(p, Vector2(0.0, 0.08), Vector2(0.62, 0.72), 0.12)))
			c = _over(c, CREAM if tint.a == 0.0 else ink, _cov(_box(p, Vector2(0.0, 0.0), Vector2(0.56, 0.66), 0.10)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.34, -0.32), Vector2(0.34, -0.32), 0.06)))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.34, -0.06), Vector2(0.34, -0.06), 0.06)))
			c = _over(c, ORANGE if tint.a == 0.0 else Color.WHITE, _cov(_circle(p, Vector2(0.18, 0.30), 0.20)))
		"board":
			# Wooden notice board with two pinned notes.
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.0), Vector2(0.84, 0.64), 0.10)))
			c = _over(c, CREAM if tint.a == 0.0 else Color(1, 1, 1, 0.9), _cov(_box(p, Vector2(-0.32, -0.04), Vector2(0.28, 0.36), 0.04)))
			c = _over(c, CREAM if tint.a == 0.0 else Color(1, 1, 1, 0.9), _cov(_box(p, Vector2(0.34, 0.04), Vector2(0.28, 0.30), 0.04)))
			c = _over(c, ORANGE if tint.a == 0.0 else ink, _cov(_circle(p, Vector2(-0.32, -0.28), 0.09)))
			c = _over(c, TEAL if tint.a == 0.0 else ink, _cov(_circle(p, Vector2(0.34, -0.16), 0.09)))
		"contract":
			# Sealed ledger contract sheet.
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.0), Vector2(0.60, 0.78), 0.10)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_seg(p, Vector2(-0.34, -0.40), Vector2(0.34, -0.40), 0.06)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_seg(p, Vector2(-0.34, -0.14), Vector2(0.34, -0.14), 0.06)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_seg(p, Vector2(-0.34, 0.12), Vector2(0.10, 0.12), 0.06)))
			c = _over(c, GOLD if tint.a == 0.0 else Color.WHITE, _cov(_circle(p, Vector2(0.24, 0.42), 0.18)))
		"trophy":
			# Compact harbor cup.
			var col_t: Color = tint if tint.a > 0.0 else GOLD
			c = _over(c, col_t.darkened(0.25), _cov(_box(p, Vector2(0.0, 0.68), Vector2(0.42, 0.12), 0.05)))
			c = _over(c, col_t, _cov(_seg(p, Vector2(0.0, 0.24), Vector2(0.0, 0.64), 0.12)))
			c = _over(c, col_t, _cov(_poly(p, PackedVector2Array([Vector2(-0.56, -0.66), Vector2(0.56, -0.66), Vector2(0.36, 0.24), Vector2(-0.36, 0.24)]))))
			c = _over(c, col_t.darkened(0.15), _cov(absf(_circle(p, Vector2(-0.54, -0.34), 0.22)) - 0.07))
			c = _over(c, col_t.darkened(0.15), _cov(absf(_circle(p, Vector2(0.54, -0.34), 0.22)) - 0.07))
		"pin":
			# Tracker thumbtack.
			c = _over(c, ink, _cov(_seg(p, Vector2(0.0, 0.12), Vector2(0.0, 0.80), 0.09)))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.06), Vector2(0.48, 0.14), 0.06)))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, -0.36), Vector2(0.28, 0.34), 0.08)))
		"talk":
			# Speech bubble.
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, -0.10), Vector2(0.76, 0.54), 0.24)))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(-0.42, 0.32), Vector2(-0.10, 0.32), Vector2(-0.56, 0.78)]))))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_circle(p, Vector2(-0.30, -0.10), 0.09)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_circle(p, Vector2(0.0, -0.10), 0.09)))
			c = _over(c, Color(1, 1, 1, 0.9), _cov(_circle(p, Vector2(0.30, -0.10), 0.09)))
		"gift":
			# Ribbon-wrapped box.
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.22), Vector2(0.68, 0.52), 0.08)))
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, -0.26), Vector2(0.76, 0.18), 0.06)))
			c = _over(c, ORANGE if tint.a == 0.0 else Color.WHITE, _cov(_box(p, Vector2(0.0, 0.12), Vector2(0.11, 0.62), 0.02)))
			c = _over(c, ORANGE if tint.a == 0.0 else Color.WHITE, _cov(absf(_circle(p, Vector2(-0.22, -0.56), 0.18)) - 0.07))
			c = _over(c, ORANGE if tint.a == 0.0 else Color.WHITE, _cov(absf(_circle(p, Vector2(0.22, -0.56), 0.18)) - 0.07))
		"chevron_right", "chevron_left":
			var cp := p if icon_name == "chevron_right" else Vector2(-p.x, p.y)
			# Crisp solid play-chevron triangle pointing right for active dialogue choices.
			c = _over(c, ink, _cov(_poly(cp, PackedVector2Array([
				Vector2(-0.34, -0.54), Vector2(0.46, 0.0), Vector2(-0.34, 0.54),
			]))))
		"arrow_right":
			c = _over(c, ink, _cov(minf(_seg(p, Vector2(-0.78, 0.0), Vector2(0.70, 0.0), 0.10),
				minf(_seg(p, Vector2(0.32, -0.40), Vector2(0.74, 0.0), 0.10), _seg(p, Vector2(0.32, 0.40), Vector2(0.74, 0.0), 0.10)))))
		"weather_clear":
			var sc: Color = tint if tint.a > 0.0 else GOLD
			c = _over(c, sc.darkened(0.18), _cov(_circle(p, Vector2(0.0, 0.05), 0.36)))
			c = _over(c, sc, _cov(_circle(p, Vector2(0.0, 0.0), 0.36)))
			for i in range(8):
				var a := float(i) * PI * 0.25
				var d := Vector2(cos(a), sin(a))
				c = _over(c, sc, _cov(_seg(p, d * 0.54, d * 0.78, 0.08)))
		"weather_cloudy":
			var cc: Color = tint if tint.a > 0.0 else Color(0.56, 0.65, 0.70)
			var cld := minf(
				minf(_circle(p, Vector2(-0.30, 0.16), 0.30), _circle(p, Vector2(0.32, 0.18), 0.28)),
				minf(_circle(p, Vector2(0.02, -0.10), 0.36), _box(p, Vector2(0.01, 0.28), Vector2(0.38, 0.18), 0.08))
			)
			c = _over(c, cc.darkened(0.18), _cov(cld + Vector2(0.0, -0.05).y * 0.0))
			c = _over(c, cc, _cov(cld))
		"weather_fog":
			var fc: Color = tint if tint.a > 0.0 else Color(0.48, 0.58, 0.62)
			c = _over(c, fc, _cov(_seg(p, Vector2(-0.68, -0.34), Vector2(0.56, -0.34), 0.11)))
			c = _over(c, fc, _cov(_seg(p, Vector2(-0.52, 0.02), Vector2(0.72, 0.02), 0.11)))
			c = _over(c, fc, _cov(_seg(p, Vector2(-0.64, 0.38), Vector2(0.48, 0.38), 0.11)))
		"weather_rain":
			var rc: Color = tint if tint.a > 0.0 else Color(0.46, 0.56, 0.64)
			var rdrop: Color = tint if tint.a > 0.0 else TEAL
			var rcld := minf(
				minf(_circle(p, Vector2(-0.30, -0.18), 0.28), _circle(p, Vector2(0.32, -0.16), 0.26)),
				minf(_circle(p, Vector2(0.02, -0.38), 0.32), _box(p, Vector2(0.01, -0.06), Vector2(0.36, 0.15), 0.07))
			)
			c = _over(c, rc, _cov(rcld))
			c = _over(c, rdrop, _cov(_seg(p, Vector2(-0.34, 0.30), Vector2(-0.46, 0.68), 0.08)))
			c = _over(c, rdrop, _cov(_seg(p, Vector2(0.04, 0.30), Vector2(-0.08, 0.68), 0.08)))
			c = _over(c, rdrop, _cov(_seg(p, Vector2(0.42, 0.30), Vector2(0.30, 0.68), 0.08)))
		"weather_windy":
			var wc: Color = tint if tint.a > 0.0 else TEAL
			c = _over(c, wc, _cov(_seg(p, Vector2(-0.74, -0.32), Vector2(0.42, -0.32), 0.09)))
			c = _over(c, wc, _cov(absf(_circle(p, Vector2(0.42, -0.50), 0.18)) - 0.07))
			c = _over(c, wc, _cov(_seg(p, Vector2(-0.62, 0.08), Vector2(0.68, 0.08), 0.09)))
			c = _over(c, wc, _cov(_seg(p, Vector2(-0.48, 0.44), Vector2(0.28, 0.44), 0.09)))
			c = _over(c, wc, _cov(absf(_circle(p, Vector2(0.28, 0.60), 0.15)) - 0.06))
		"weather_storm":
			var stc: Color = tint if tint.a > 0.0 else Color(0.28, 0.34, 0.42)
			var bolt_c: Color = tint if tint.a > 0.0 else GOLD
			var scld := minf(
				minf(_circle(p, Vector2(-0.30, -0.22), 0.28), _circle(p, Vector2(0.32, -0.20), 0.26)),
				minf(_circle(p, Vector2(0.02, -0.42), 0.32), _box(p, Vector2(0.01, -0.10), Vector2(0.36, 0.15), 0.07))
			)
			c = _over(c, stc, _cov(scld))
			var b_pts := PackedVector2Array([
				Vector2(0.08, 0.04), Vector2(-0.26, 0.44), Vector2(0.04, 0.44),
				Vector2(-0.14, 0.86), Vector2(0.34, 0.32), Vector2(0.04, 0.32),
			])
			c = _over(c, bolt_c, _cov(_poly(p, b_pts)))
		"aquarium":
			# Glass tank with water band and silhouette fish inside.
			var frame_c: Color = ink
			var water_c: Color = tint if tint.a > 0.0 else TEAL
			c = _over(c, frame_c, _cov(_box(p, Vector2(0.0, 0.04), Vector2(0.76, 0.56), 0.12)))
			c = _over(c, Color(0.62, 0.86, 0.94, 0.92), _cov(_box(p, Vector2(0.0, 0.08), Vector2(0.62, 0.40), 0.06)))
			c = _over(c, water_c, _cov(_box(p, Vector2(0.0, 0.20), Vector2(0.62, 0.28), 0.05)))
			c = _over(c, ORANGE if tint.a == 0.0 else CREAM, _cov(_circle(p, Vector2(-0.08, 0.14), 0.18)))
			c = _over(c, ORANGE if tint.a == 0.0 else CREAM, _cov(_poly(p, PackedVector2Array([Vector2(0.08, 0.14), Vector2(0.34, -0.02), Vector2(0.34, 0.30)]))))
		"help":
			# Lifebuoy: cream ring with four orange bands.
			var buoy := absf(_circle(p, Vector2.ZERO, 0.58)) - 0.24
			c = _over(c, ink, _cov(buoy - 0.07))
			c = _over(c, CREAM if tint.a == 0.0 else Color(0, 0, 0, 0.28), _cov(buoy))
			var band := minf(_box(p.rotated(PI * 0.25), Vector2.ZERO, Vector2(1.0, 0.17)), _box(p.rotated(PI * 0.25), Vector2.ZERO, Vector2(0.17, 1.0)))
			c = _over(c, ORANGE if tint.a == 0.0 else ink, _cov(maxf(buoy, band)))
		"gear":
			var teeth := 1.0
			for i in range(4):
				teeth = minf(teeth, _box(p.rotated(float(i) * PI * 0.25), Vector2.ZERO, Vector2(0.84, 0.16), 0.05))
			c = _over(c, ink, _cov(maxf(minf(teeth, _circle(p, Vector2.ZERO, 0.62)), -_circle(p, Vector2.ZERO, 0.26))))
		"leave":
			# Open door with an arrow out of it.
			c = _over(c, ink, _cov(maxf(_box(p, Vector2(-0.26, 0.0), Vector2(0.50, 0.78), 0.10), -_box(p, Vector2(-0.12, 0.0), Vector2(0.46, 0.58), 0.02))))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.08, 0.0), Vector2(0.48, 0.0), 0.11)))
			c = _over(c, ink, _cov(_poly(p, PackedVector2Array([Vector2(0.40, -0.34), Vector2(0.88, 0.0), Vector2(0.40, 0.34)]))))
		"calendar":
			c = _over(c, ink, _cov(_box(p, Vector2(0.0, 0.08), Vector2(0.74, 0.68), 0.12)))
			c = _over(c, CREAM, _cov(_box(p, Vector2(0.0, 0.26), Vector2(0.60, 0.38), 0.05)))
			c = _over(c, ink, _cov(minf(_seg(p, Vector2(-0.38, -0.74), Vector2(-0.38, -0.50), 0.10), _seg(p, Vector2(0.38, -0.74), Vector2(0.38, -0.50), 0.10))))
			c = _over(c, ORANGE, _cov(_box(p, Vector2(0.20, 0.32), Vector2(0.17, 0.17), 0.04)))
		"unlock":
			# The lock with its shackle swung open.
			var ush := absf(_circle(p, Vector2(-0.10, -0.34), 0.34)) - 0.09
			if p.y > -0.30 and p.x > 0.0:
				ush = 1.0
			c = _over(c, ink, _cov(ush))
			c = _over(c, ink, _cov(_seg(p, Vector2(-0.44, -0.34), Vector2(-0.44, 0.0), 0.09)))
			c = _over(c, GOLD if tint.a == 0.0 else ink, _cov(_box(p, Vector2(0.0, 0.32), Vector2(0.66, 0.46), 0.12)))
			c = _over(c, CREAM, _cov(minf(_circle(p, Vector2(0.0, 0.24), 0.12), _seg(p, Vector2(0.0, 0.28), Vector2(0.0, 0.50), 0.06))))
		_:
			c = _over(c, ink, _cov(_circle(p, Vector2.ZERO, 0.5)))
	return c
