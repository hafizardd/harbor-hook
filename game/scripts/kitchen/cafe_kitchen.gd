class_name CafeKitchen
extends SubViewportContainer
## Inside Pella's Café while the player cooks: the two of them behind the range,
## the pot or the pan in front, and the harbor through the window. It sits
## behind the popup and shows how the dish is doing: flames, steam, smoke and
## Pella's face. The harbor itself is not drawn while this is up.

const RANGE_TOP := 1.0 # height of the hot plate
const STAND := 0.60 # both stand on a platform behind the range, so their faces show
const CHARACTER_SCALE := 1.75
const POT_AT := Vector3(0.0, RANGE_TOP, 0.62)
const CAM_POS := Vector3(0.0, 2.35, 6.3)
const CAM_AIM := Vector3(0.0, 0.94, 0.0)
const PLASTER := Color(0.88, 0.80, 0.66)
const BRICK := Color(0.56, 0.28, 0.22)
const LEAF := Color(0.34, 0.47, 0.29)
const COPPER := Color(0.66, 0.40, 0.26)
const POT_DISHES: Array[String] = ["fish_soup", "black_stew", "lantern_supper"]

var camera: Camera3D
var fish: Array[Node3D] = [] # what lies in the pot

var _view: SubViewport
var _world: Node3D
var _recipe_id: String = ""
var _species: Array[Dictionary] = []
var _embers: StandardMaterial3D
var _fire: OmniLight3D
var _steam: CPUParticles3D
var _steam_mat: StandardMaterial3D
var _pella: CharacterAnimator
var _cook: CharacterAnimator
var _heat: float = 0.0
var _heat_goal: float = 0.0
var _lit: bool = false
var _burning: bool = false
var _mood: String = ""
var _mood_in: float = 0.0 # seconds until Pella shows it again
var _clock: float = 0.0
var _side: float = 0.0
var _low: bool = false


## time_of_day is TimeOfDay.time. species: the fish on their way into the pot.
func setup(recipe_id: String, species: Array[Dictionary], cook_model: String, pella_model: String, time_of_day: float) -> void:
	name = "CafeKitchen"
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_recipe_id = recipe_id
	_species = species
	_view = SubViewport.new()
	_view.own_world_3d = true
	var _st := get_node_or_null("/root/Settings")
	_view.msaa_3d = _st.call("get_viewport_msaa") as Viewport.MSAA if _st != null and _st.has_method("get_viewport_msaa") else Viewport.MSAA_2X
	add_child(_view)
	_world = Node3D.new()
	_view.add_child(_world)
	_build_light(time_of_day)
	_build_room(time_of_day)
	_build_range()
	_build_dish()
	_cook = _person(cook_model, Vector3(0.30, STAND, -0.22), -0.08, 21)
	_pella = _person(pella_model, Vector3(-1.12, STAND, -0.15), 0.42, 34)
	camera = Camera3D.new()
	camera.fov = 30.0
	_world.add_child(camera)
	camera.look_at_from_position(CAM_POS, CAM_AIM)
	camera.current = true


func _enter_tree() -> void:
	# One 3D view at a time: the harbor behind this one costs nothing.
	get_viewport().disable_3d = true
	var settings := get_node_or_null("/root/Settings")
	_low = settings != null and bool(settings.call("is_low_effects"))


func _exit_tree() -> void:
	get_viewport().disable_3d = false


## Follows the gauge each frame.
func follow(gauge: HeatGauge) -> void:
	_lit = gauge.lit
	_heat_goal = gauge.heat
	_burning = gauge.heat >= HeatGauge.BURN_LEVEL
	if not gauge.lit:
		_set_mood("Idle")
	elif _burning:
		_set_mood("Sad")
	else:
		_set_mood("Celebrate" if gauge.in_band() and gauge.score() > 0.35 else "Idle")


## The dish is off the heat: the room moves left, the plate comes out.
func serve(tier: String) -> void:
	_lit = false
	_burning = false
	_heat_goal = 0.0
	_side = 1.10
	_mood = ""
	_set_mood("Celebrate" if tier != "rough" else "Idle")
	if _cook != null:
		_cook.set_state("Idle")
		if tier == "perfect":
			_cook.trigger_oneshot("Celebrate", "Idle")
	var plate := Node3D.new()
	plate.name = "ServedPlate"
	plate.position = Vector3(-1.18, RANGE_TOP, 0.74)
	_world.add_child(plate)
	_fill_plate(plate)
	HarborArt.pop_in(plate)


func _set_mood(state: String) -> void:
	if state == _mood:
		return
	_mood = state
	_mood_in = 0.0


func _process(delta: float) -> void:
	_clock += delta
	_mood_in -= delta
	if _mood_in <= 0.0 and _mood in ["Celebrate", "Sad"] and _pella != null:
		_mood_in = 3.5
		_pella.trigger_oneshot(_mood, "Idle")
	_heat = lerpf(_heat, _heat_goal, 1.0 - exp(-5.0 * delta))
	var flicker := 1.0 + 0.10 * sin(_clock * 11.0) + 0.06 * sin(_clock * 17.3)
	var glow := (0.35 + 1.5 * _heat) * flicker if _lit else 0.12
	_embers.emission_energy_multiplier = lerpf(_embers.emission_energy_multiplier, glow, 1.0 - exp(-8.0 * delta))
	_fire.light_energy = _embers.emission_energy_multiplier * 0.8
	_steam.emitting = _lit and _heat > 0.25
	_steam.speed_scale = 0.6 + _heat * 0.8
	_steam_mat.albedo_color = _steam_mat.albedo_color.lerp(Color(0.16, 0.14, 0.13, 0.55) if _burning else Color(0.96, 0.95, 0.92, 0.26), 1.0 - exp(-4.0 * delta))
	if _lit and not _low:
		for i in fish.size():
			var hop := maxf(0.0, sin(_clock * (9.0 + float(i) * 1.7) + float(i) * 2.0))
			fish[i].position.y = float(fish[i].get_meta("rest")) + hop * 0.022 * _heat
	camera.h_offset = lerpf(camera.h_offset, _side, 1.0 - exp(-4.0 * delta))


# --------------------------------------------------------------------- room ----

## 1 by day, 0 at night, on the scale of TimeOfDay.time.
static func _daylight(t: float) -> float:
	return smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.66, 0.80, t))


func _build_light(t: float) -> void:
	var day := _daylight(t)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.15, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.60, 0.52).lerp(Color(0.86, 0.84, 0.80), day)
	env.ambient_light_energy = lerpf(0.26, 0.37, day)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var env_node := WorldEnvironment.new()
	env_node.environment = env
	_world.add_child(env_node)
	var key := DirectionalLight3D.new()
	key.name = "KitchenKey"
	key.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	key.light_color = Color(1.0, 0.82, 0.60).lerp(Color(1.0, 0.95, 0.86), day)
	key.light_energy = lerpf(0.30, 0.48, day)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 14.0
	_world.add_child(key)
	_fire = OmniLight3D.new()
	_fire.name = "FireLight"
	_fire.position = Vector3(0.0, 0.62, 1.55)
	_fire.omni_range = 2.6
	_fire.light_color = HarborArt.EMBER
	_fire.light_energy = 0.0
	_world.add_child(_fire)
	var lamp := OmniLight3D.new()
	lamp.name = "LampLight"
	lamp.position = Vector3(0.0, 2.45, 0.4)
	lamp.omni_range = 4.6
	lamp.light_color = HarborArt.LANTERN
	lamp.light_energy = lerpf(0.75, 0.15, day)
	_world.add_child(lamp)


func _build_room(t: float) -> void:
	var tex := func(file: String) -> Texture2D: return load("res://assets/textures/" + file) as Texture2D
	_world.add_child(HarborArt.box("Floor", Vector3(14.0, 0.1, 6.0), Vector3(0.0, -0.05, 0.6), HarborArt.tex_mat(tex.call("office_oak.png") as Texture2D, Color(0.90, 0.80, 0.68), Vector3(7.8, 3.0, 1.0), 0.85)))
	var b := WorldBatch.new()
	var dark := HarborArt.TIMBER_DARK
	var cream := HarborArt.CREAM
	# Back wall around the window, plaster over painted boards.
	var win := Rect2(1.05, 1.28, 1.90, 1.05) # x, y, width, height
	var z := -1.75
	b.box_at(Vector3(win.position.x + 7.0, 3.6, 0.12), Vector3((win.position.x - 7.0) * 0.5, 1.8, z), PLASTER)
	b.box_at(Vector3(7.0 - win.end.x, 3.6, 0.12), Vector3((7.0 + win.end.x) * 0.5, 1.8, z), PLASTER)
	b.box_at(Vector3(win.size.x, win.position.y, 0.12), Vector3(win.get_center().x, win.position.y * 0.5, z), PLASTER)
	b.box_at(Vector3(win.size.x, 3.6 - win.end.y, 0.12), Vector3(win.get_center().x, (3.6 + win.end.y) * 0.5, z), PLASTER)
	for i in 46:
		var x := -6.75 + float(i) * 0.3
		b.box_at(Vector3(0.28, 1.05, 0.05), Vector3(x, 0.60, z + 0.08), HarborArt.SHED_SLATE.lightened(0.10 + 0.05 * float(i % 3)))
	b.box_at(Vector3(14.0, 0.08, 0.12), Vector3(0.0, 1.16, z + 0.10), cream)
	b.box_at(Vector3(14.0, 0.16, 0.09), Vector3(0.0, 0.08, z + 0.10), dark)
	for bx: float in [-3.3, 0.1, 3.5]: # ceiling beams
		b.box_at(Vector3(0.18, 0.2, 4.0), Vector3(bx, 3.05, 0.0), dark)
	b.box_at(Vector3(14.0, 0.22, 0.2), Vector3(0.0, 2.98, z + 0.12), dark)
	_window(b, win, z, t)
	_shelves(b, z)
	_corner(b)
	# Duckboard behind the range.
	for i in 9:
		b.slab(Vector3(0.44, 0.10, 1.0), Transform3D(Basis.IDENTITY, Vector3(-1.9 + float(i) * 0.47, 0.02, -0.25)), HarborArt.TIMBER.lightened(0.04 * float(i % 2)))
	_world.add_child(b.node("CafeRoom", HarborArt.batch_material(), true))
	_sign(z)


func _window(b: WorldBatch, win: Rect2, z: float, t: float) -> void:
	var c := Vector3(win.get_center().x, win.get_center().y, z)
	for y: float in [win.position.y - 0.03, win.end.y + 0.03]:
		b.box_at(Vector3(win.size.x + 0.24, 0.11, 0.2), Vector3(c.x, y, z + 0.03), HarborArt.CREAM)
	for x: float in [win.position.x - 0.05, win.end.x + 0.05]:
		b.box_at(Vector3(0.11, win.size.y + 0.1, 0.2), Vector3(x, c.y, z + 0.03), HarborArt.CREAM)
	b.box_at(Vector3(0.05, win.size.y, 0.08), c, HarborArt.CREAM)
	b.box_at(Vector3(win.size.x, 0.05, 0.08), c + Vector3(0.0, 0.12, 0.0), HarborArt.CREAM)
	b.slab(Vector3(win.size.x + 0.3, 0.06, 0.32), Transform3D(Basis.IDENTITY, Vector3(c.x, win.position.y - 0.12, z + 0.17)), HarborArt.TIMBER_LIGHT)
	for i in 3: # herbs on the sill
		var at := Vector3(win.position.x + 0.28 + float(i) * 0.62, win.position.y - 0.06, z + 0.2)
		b.cyl(0.075, 0.10, 0.15, Transform3D(Basis.IDENTITY, at), COPPER.lightened(0.06 * float(i)), 9)
		for k in 4:
			var a := float(k) * TAU / 4.0 + float(i)
			b.blob(Vector3(0.075, 0.10, 0.075), Transform3D(Basis.IDENTITY, at + Vector3(cos(a) * 0.05, 0.22 + 0.03 * float(k % 2), sin(a) * 0.05)), LEAF.lightened(0.06 * float(k % 3)), 6, 4)
	for side: float in [-1.0, 1.0]: # checked half curtains
		for k in 3:
			b.box_at(Vector3(0.12, 0.62 - 0.05 * float(k), 0.05), Vector3(c.x + side * (win.size.x * 0.5 - 0.05 - 0.11 * float(k)), win.end.y - 0.30, z + 0.13 + 0.02 * float(k % 2)), HarborArt.SHED_RED if k % 2 == 0 else HarborArt.CREAM)
	# The harbor outside: sky, sea, the headland with its light, two sheds.
	var day := _daylight(t)
	var low_sun := clampf(1.0 - minf(absf(t - 0.03), absf(t - 0.70)) * 9.0, 0.0, 1.0)
	var sky := Color(0.10, 0.15, 0.25).lerp(Color(0.66, 0.82, 0.88), day).lerp(Color(0.95, 0.66, 0.42), low_sun * 0.7)
	var sea := Color(0.07, 0.13, 0.20).lerp(Color(0.28, 0.50, 0.56), day).lerp(Color(0.62, 0.46, 0.40), low_sun * 0.4)
	var out := WorldBatch.new()
	out.box_at(Vector3(6.0, 3.0, 0.02), Vector3(c.x, 2.9, -4.2), sky)
	out.box_at(Vector3(6.0, 1.2, 0.02), Vector3(c.x, 1.0, -4.1), sea)
	var land := sea.lerp(Color(0.24, 0.34, 0.28), 0.6)
	out.blob(Vector3(1.0, 0.34, 0.1), Transform3D(Basis.IDENTITY, Vector3(c.x + 1.0, 1.58, -4.0)), land, 12, 6)
	out.blob(Vector3(0.7, 0.2, 0.1), Transform3D(Basis.IDENTITY, Vector3(c.x + 0.3, 1.58, -4.02)), land.lightened(0.06), 12, 6)
	out.cyl(0.07, 0.05, 0.42, Transform3D(Basis.IDENTITY, Vector3(c.x + 0.95, 1.86, -3.95)), HarborArt.CREAM.lerp(sky, 0.35), 8)
	out.cyl(0.06, 0.01, 0.10, Transform3D(Basis.IDENTITY, Vector3(c.x + 0.95, 2.28, -3.95)), HarborArt.SHED_RED.lerp(sky, 0.3), 8)
	for k in 2:
		out.box_at(Vector3(0.3, 0.2, 0.05), Vector3(c.x - 0.75 + float(k) * 0.36, 1.62, -3.9), [HarborArt.SHED_RED, HarborArt.SHED_OCHRE][k].lerp(sky, 0.3))
		out.box_at(Vector3(0.34, 0.05, 0.06), Vector3(c.x - 0.75 + float(k) * 0.36, 1.74, -3.9), HarborArt.ROOF_DARK.lerp(sky, 0.25))
	var flat := HarborArt.batch_material().duplicate() as StandardMaterial3D
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_world.add_child(out.node("HarborOutside", flat))


func _shelves(b: WorldBatch, z: float) -> void:
	var tones: Array[Color] = [HarborArt.CREAM, HarborArt.SHED_SLATE.lightened(0.2), HarborArt.SHED_OCHRE, HarborArt.SHED_RED.lightened(0.1)]
	for row in 2:
		var y := 1.55 + float(row) * 0.52
		b.slab(Vector3(1.75, 0.06, 0.30), Transform3D(Basis.IDENTITY, Vector3(-2.65, y, z + 0.22)), HarborArt.TIMBER_LIGHT)
		for bx: float in [-3.35, -1.95]:
			b.box_at(Vector3(0.05, 0.14, 0.2), Vector3(bx, y - 0.06, z + 0.17), HarborArt.TIMBER_DARK)
		for i in 7:
			var at := Vector3(-3.36 + float(i) * 0.235, y + 0.06, z + 0.23)
			var tone := tones[(i + row * 2) % tones.size()]
			if (i + row) % 3 == 0: # a stack of bowls
				for k in 3:
					b.cyl(0.055, 0.10, 0.05, Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.035 * float(k), 0.0)), tone, 10)
			else: # a jar with its lid
				b.cyl(0.08, 0.08, 0.17 + 0.05 * float(i % 2), Transform3D(Basis.IDENTITY, at), tone, 9)
				b.cyl(0.085, 0.07, 0.04, Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.17 + 0.05 * float(i % 2), 0.0)), HarborArt.TIMBER_DARK, 9)
	# Copper pans and bunches of herbs on the rail.
	b.pipe(Vector3(-1.75, 2.62, z + 0.35), Vector3(0.98, 2.62, z + 0.35), 0.022, HarborArt.IRON, 6)
	for i in 4: # beside the menu board, not in front of it
		var x: float = [-1.58, -1.22, 0.56, 0.86][i]
		b.box_at(Vector3(0.02, 0.12, 0.02), Vector3(x, 2.55, z + 0.35), HarborArt.IRON)
		if i % 2 == 0:
			var r := 0.14 + 0.01 * float(i)
			b.box_at(Vector3(0.035, 0.24, 0.02), Vector3(x, 2.40, z + 0.35), HarborArt.TIMBER_DARK)
			b.cyl(r, r * 0.9, 0.06, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 2.30 - r, z + 0.32)), COPPER, 14)
		else:
			for k in 3:
				b.blob(Vector3(0.07, 0.15, 0.06), Transform3D(Basis(Vector3.BACK, 0.25 * float(k - 1)), Vector3(x + 0.05 * float(k - 1), 2.36, z + 0.35)), LEAF.lightened(0.05 * float(k)), 6, 4)


## Two set tables near the camera and what stands on the floor.
func _corner(b: WorldBatch) -> void:
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 3.15, 0.0, 0.55)
		b.cyl(0.05, 0.05, 0.72, Transform3D(Basis.IDENTITY, at), HarborArt.IRON, 8)
		b.cyl(0.30, 0.10, 0.05, Transform3D(Basis.IDENTITY, at), HarborArt.IRON, 10)
		b.cyl(0.58, 0.60, 0.06, Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.72, 0.0)), HarborArt.TIMBER_LIGHT, 16)
		b.box_at(Vector3(0.44, 0.012, 0.44), at + Vector3(0.0, 0.79, 0.0), HarborArt.SHED_RED if side < 0.0 else HarborArt.SHED_SLATE, Vector3(0.0, 24.0, 0.0))
		b.cyl(0.05, 0.06, 0.12, Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.79, 0.0)), HarborArt.CREAM, 9)
		for k in 3:
			b.blob(Vector3(0.05, 0.05, 0.05), Transform3D(Basis.IDENTITY, at + Vector3(-0.05 + 0.05 * float(k), 0.98 + 0.03 * float(k % 2), 0.0)), [HarborArt.SHED_RED.lightened(0.15), HarborArt.SHED_OCHRE, HarborArt.CREAM][k], 6, 4)
		for sx: float in [-0.75, 0.75]:
			b.cyl(0.20, 0.22, 0.07, Transform3D(Basis.IDENTITY, at + Vector3(sx, 0.42, 0.1)), HarborArt.TIMBER, 10)
			for k in 3:
				var a := TAU * float(k) / 3.0
				b.beam(at + Vector3(sx + cos(a) * 0.18, 0.0, 0.1 + sin(a) * 0.18), at + Vector3(sx + cos(a) * 0.10, 0.44, 0.1 + sin(a) * 0.10), 0.04, HarborArt.TIMBER_DARK)
	b.model("pirate-kit", "crate", 0.55, Vector3(-2.2, 0.0, -1.2), 0.2)
	b.model("pirate-kit", "barrel", 0.60, Vector3(2.35, 0.0, -1.25), 0.0)
	for lx: float in [-2.45, 2.45]: # hanging lamps
		b.pipe(Vector3(lx, 3.0, 0.35), Vector3(lx, 2.46, 0.35), 0.012, HarborArt.IRON, 5)
		b.cyl(0.24, 0.05, 0.17, Transform3D(Basis.IDENTITY, Vector3(lx, 2.32, 0.35)), HarborArt.SHED_SLATE, 14)
		var bulb := HarborArt.cylinder("Bulb", 0.07, 0.08, Vector3(lx, 2.31, 0.35), HarborArt.mat(HarborArt.LANTERN, 0.6, HarborArt.LANTERN), 10)
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(bulb)


func _sign(z: float) -> void:
	var b := WorldBatch.new()
	var at := Vector3(-0.35, 1.86, z + 0.10)
	b.box_at(Vector3(1.40, 0.86, 0.05), at, HarborArt.TIMBER)
	b.box_at(Vector3(1.28, 0.74, 0.06), at + Vector3(0.0, 0.0, 0.005), Color(0.15, 0.20, 0.19))
	_world.add_child(b.node("MenuBoard"))
	var head := SignLabel.make("Pella's Café", 40, 0.0042, 1.28)
	head.modulate = HarborArt.CREAM
	head.position = at + Vector3(0.0, 0.20, 0.045)
	_world.add_child(head)
	for i in 3: # chalk lines for the menu
		var chalk := HarborArt.box("Chalk", Vector3([0.80, 0.62, 0.72][i], 0.022, 0.004), at + Vector3(0.0, 0.02 - 0.13 * float(i), 0.04), HarborArt.mat(HarborArt.CREAM.darkened(0.25)))
		chalk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(chalk)


# -------------------------------------------------------- the range and food ----

func _build_range() -> void:
	var b := WorldBatch.new()
	var iron := HarborArt.IRON
	var brass := Color(0.72, 0.56, 0.30)
	b.slab(Vector3(1.62, 0.12, 0.95), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.62)), HarborArt.STONE)
	b.box_at(Vector3(1.50, 0.80, 0.84), Vector3(0.0, 0.52, 0.62), iron.lightened(0.05))
	b.slab(Vector3(1.64, 0.09, 0.98), Transform3D(Basis.IDENTITY, Vector3(0.0, RANGE_TOP - 0.09, 0.62)), iron.lightened(0.14), 0.03)
	b.pipe(Vector3(-0.74, 0.86, 1.13), Vector3(0.74, 0.86, 1.13), 0.022, brass, 7)
	for x: float in [-0.70, 0.70]:
		b.box_at(Vector3(0.04, 0.05, 0.12), Vector3(x, 0.86, 1.08), brass)
	for x: float in [-0.38, 0.38]: # fire doors, a glowing grate in each
		b.box_at(Vector3(0.62, 0.48, 0.05), Vector3(x, 0.47, 1.05), iron.lightened(0.12))
		for k in 4:
			b.box_at(Vector3(0.44, 0.022, 0.03), Vector3(x, 0.40 + 0.075 * float(k), 1.10), iron)
		b.box_at(Vector3(0.05, 0.12, 0.05), Vector3(x + 0.25 * signf(-x), 0.50, 1.10), brass)
	for side: float in [-1.0, 1.0]: # worktops left and right, with towels and drawers
		var x := side * 1.62
		b.box_at(Vector3(1.50, 0.84, 0.80), Vector3(x, 0.44, 0.62), HarborArt.SHED_OCHRE.darkened(0.05))
		b.slab(Vector3(1.60, 0.10, 0.96), Transform3D(Basis.IDENTITY, Vector3(x, RANGE_TOP - 0.10, 0.62)), HarborArt.TIMBER_LIGHT, 0.03)
		b.box_at(Vector3(1.50, 0.10, 0.82), Vector3(x, 0.05, 0.62), HarborArt.TIMBER_DARK)
		for k in 2:
			var dx := x - 0.36 + 0.72 * float(k)
			b.box_at(Vector3(0.62, 0.52, 0.04), Vector3(dx, 0.42, 1.03), HarborArt.CREAM.darkened(0.04))
			b.box_at(Vector3(0.50, 0.40, 0.045), Vector3(dx, 0.42, 1.035), HarborArt.CREAM)
			b.box_at(Vector3(0.62, 0.13, 0.05), Vector3(dx, 0.78, 1.03), HarborArt.CREAM.darkened(0.04))
			b.box_at(Vector3(0.14, 0.03, 0.05), Vector3(dx, 0.78, 1.06), brass)
			b.box_at(Vector3(0.03, 0.12, 0.05), Vector3(dx + (0.2 if k == 0 else -0.2), 0.52, 1.06), brass)
	# Chopping board, knife, lemon and herbs on the left.
	b.slab(Vector3(0.62, 0.05, 0.40), Transform3D(Basis(Vector3.UP, 0.12), Vector3(-2.02, RANGE_TOP, 0.62)), HarborArt.TIMBER)
	b.box_at(Vector3(0.24, 0.015, 0.05), Vector3(-1.95, RANGE_TOP + 0.06, 0.74), Color(0.74, 0.77, 0.78), Vector3(0.0, 18.0, 0.0))
	b.box_at(Vector3(0.13, 0.03, 0.04), Vector3(-1.78, RANGE_TOP + 0.065, 0.69), HarborArt.TIMBER_DARK, Vector3(0.0, 18.0, 0.0))
	for k in 3:
		b.blob(Vector3(0.06, 0.05, 0.05), Transform3D(Basis.IDENTITY, Vector3(-2.18 + 0.11 * float(k), RANGE_TOP + 0.09, 0.55)), Color(0.90, 0.76, 0.30) if k < 2 else LEAF, 8, 5)
	# Plates, a jug and salt on the right.
	for k in 5:
		b.cyl(0.13, 0.19, 0.025, Transform3D(Basis.IDENTITY, Vector3(2.12, RANGE_TOP + 0.026 * float(k), 0.55)), HarborArt.CREAM if k % 2 == 0 else HarborArt.SHED_SLATE.lightened(0.25), 14)
	b.cyl(0.10, 0.07, 0.24, Transform3D(Basis.IDENTITY, Vector3(1.62, RANGE_TOP, 0.80)), HarborArt.SHED_SLATE.lightened(0.15), 10)
	b.cyl(0.05, 0.05, 0.10, Transform3D(Basis.IDENTITY, Vector3(1.36, RANGE_TOP, 0.86)), HarborArt.CREAM, 8)
	_world.add_child(b.node("RangeMesh", HarborArt.batch_material(), true))
	_embers = StandardMaterial3D.new()
	_embers.albedo_color = Color(0.20, 0.08, 0.05)
	_embers.roughness = 0.9
	_embers.emission_enabled = true
	_embers.emission = HarborArt.EMBER
	_embers.emission_energy_multiplier = 0.1
	var fire := WorldBatch.new()
	for x: float in [-0.38, 0.38]:
		fire.box_at(Vector3(0.44, 0.30, 0.02), Vector3(x, 0.51, 1.085), Color.WHITE)
	_world.add_child(fire.node("Fire", _embers))


func _build_dish() -> void:
	var b := WorldBatch.new()
	var deep := POT_DISHES.has(_recipe_id)
	var at := POT_AT + Vector3(0.0, 0.005, 0.05)
	var rim := 0.40 if deep else 0.46
	var wall := 0.26 if deep else 0.09
	var skin := HarborArt.SHED_RED if deep else HarborArt.IRON
	b.cyl(rim * 0.92, rim, wall, Transform3D(Basis.IDENTITY, at), skin, 24, false)
	b.cyl(rim * 0.86, rim * 0.86, 0.03, Transform3D(Basis.IDENTITY, at), skin.darkened(0.3), 24)
	# The inside of the wall, seen from above.
	for i in 24:
		var a0 := TAU * float(i) / 24.0
		var a1 := TAU * float(i + 1) / 24.0
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var up := Vector3(0.0, wall, 0.0)
		b.quad(at + d1 * rim * 0.90, at + d0 * rim * 0.90, at + d0 * rim * 0.95 + up, at + d1 * rim * 0.95 + up, skin.darkened(0.15))
		b.quad(at + d0 * rim + up, at + d1 * rim + up, at + d1 * rim * 0.95 + up, at + d0 * rim * 0.95 + up, skin.lightened(0.2))
	if deep:
		for side: float in [-1.0, 1.0]:
			b.box_at(Vector3(0.12, 0.04, 0.16), at + Vector3(side * (rim + 0.05), wall - 0.05, 0.0), skin.darkened(0.1))
		var broth: Color = {"fish_soup": Color(0.88, 0.70, 0.42), "black_stew": Color(0.24, 0.17, 0.20)}.get(_recipe_id, Color(0.80, 0.42, 0.24))
		b.cyl(rim * 0.93, rim * 0.93, 0.004, Transform3D(Basis.IDENTITY, at + Vector3(0.0, wall - 0.05, 0.0)), broth, 24)
		for k in 9:
			var a := float(k) * 2.4
			var r := rim * (0.25 + 0.55 * fmod(float(k) * 0.37, 1.0))
			var bit: Color = [Color(0.90, 0.52, 0.24), LEAF.lightened(0.1), HarborArt.CREAM][k % 3]
			b.blob(Vector3(0.05, 0.025, 0.045), Transform3D(Basis(Vector3.UP, a), at + Vector3(cos(a) * r, wall - 0.04, sin(a) * r)), bit, 7, 4)
	else:
		b.beam(at + Vector3(0.40, wall - 0.02, 0.22), at + Vector3(0.95, wall + 0.05, 0.52), 0.06, HarborArt.TIMBER_DARK, 0.04)
		b.cyl(rim * 0.88, rim * 0.88, 0.004, Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.032, 0.0)), Color(0.80, 0.58, 0.24), 24)
	var pot := b.node("Pot", HarborArt.batch_material(), true)
	_world.add_child(pot)
	_lay_fish(at + Vector3(0.0, wall - 0.03 if deep else 0.07, 0.0), 0.34 if deep else 0.52)
	_steam = CPUParticles3D.new()
	_steam.name = "Steam"
	_steam.amount = 8 if _low else 20
	_steam.lifetime = 2.0
	_steam.position = at + Vector3(0.0, wall + 0.05, 0.0)
	_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_steam.emission_sphere_radius = 0.24
	_steam.direction = Vector3.UP
	_steam.spread = 12.0
	_steam.gravity = Vector3(0.05, 0.18, 0.0)
	_steam.initial_velocity_min = 0.25
	_steam.initial_velocity_max = 0.55
	_steam.scale_amount_min = 0.5
	_steam.scale_amount_max = 1.1
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.2))
	fade.add_point(Vector2(0.4, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	_steam.scale_amount_curve = fade
	var puff := SphereMesh.new()
	puff.radius = 0.13
	puff.height = 0.26
	puff.radial_segments = 10
	puff.rings = 5
	_steam.mesh = puff
	_steam_mat = StandardMaterial3D.new()
	_steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_steam_mat.albedo_color = Color(0.96, 0.95, 0.92, 0.26)
	_steam.material_override = _steam_mat
	_steam.emitting = false
	_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_steam)


func _lay_fish(at: Vector3, length: float) -> void:
	var count := clampi(_species.size(), 0, 3)
	for i in count:
		var mi := _fish_node(_species[i], length)
		var off := float(i) - float(count - 1) * 0.5
		mi.position = at + Vector3(0.03 * off, 0.0, 0.20 * off)
		mi.rotation.y = 0.16 * off + 0.1
		mi.set_meta("rest", mi.position.y)
		_world.add_child(mi)
		fish.append(mi)


## A fish on its side (crabs and lobsters on their legs), as long as `length`.
func _fish_node(species: Dictionary, length: float) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = FishMeshBuilder.mesh_for(species)
	mi.material_override = FishMaterials.surface_material(species, "normal")
	var box := mi.mesh.get_aabb()
	var s := length / maxf(box.size.x, maxf(box.size.y, box.size.z))
	mi.scale = Vector3.ONE * s
	if box.size.y > box.size.z:
		mi.rotation.x = PI * 0.5
	mi.position = -(mi.transform.basis * box.get_center())
	root.add_child(mi)
	return root


func _fill_plate(plate: Node3D) -> void:
	var b := WorldBatch.new()
	b.cyl(0.24, 0.36, 0.045, Transform3D.IDENTITY, HarborArt.CREAM, 22)
	b.cyl(0.25, 0.25, 0.003, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.046, 0.0)), HarborArt.SHED_SLATE.lightened(0.3), 22)
	for k in 4:
		b.blob(Vector3(0.05, 0.035, 0.05), Transform3D(Basis.IDENTITY, Vector3(-0.18 + 0.1 * float(k), 0.07, 0.17)), LEAF if k % 2 == 0 else Color(0.90, 0.76, 0.30), 7, 4)
	plate.add_child(b.node("Plate", HarborArt.batch_material(), true))
	if not _species.is_empty():
		var one := _fish_node(_species[0], 0.44)
		one.position = Vector3(0.0, 0.09, -0.02)
		one.rotation.y = 0.2
		plate.add_child(one)


func _person(model: String, at: Vector3, yaw: float, rng_seed: int) -> CharacterAnimator:
	var body := HarborArt.model("mini-characters", model, CHARACTER_SCALE)
	body.position = at
	body.rotation.y = yaw
	_world.add_child(body)
	var anim := CharacterAnimator.attach(body, rng_seed)
	if anim != null and rng_seed == 21:
		anim.set_state("Work", true, 0.7)
	return anim
