class_name FestivalDay
extends Node
## A festival as the player lives it (#307): who stands where, the one place to
## take part, and what happens there. HarborWalk owns it. The rules and prizes are
## in SimFestivals, the look of the place in FestivalGround.

signal track_changed

const SPOT := "Festival"
const MUSIC_REACH := 9.0
const DUSK := 16.0 # lanterns go on the water after this hour
const DANCERS: Array[String] = ["pella", "gunnar", "mayor_moen", "juno_park", "mara_quinn", "calder_voss"]
const RACE_YAW := 14.0
const RACE_HEIGHT := 9.5
const WATCH_LANTERNS := 11.0

var ground: FestivalGround
var track: String = ""

var _walk: HarborWalk
var _racing: bool = false
var _dancing: bool = false # the player is in the ring too
var _look_t: float = 0.0
var _watch_left: float = 0.0 # seconds the camera still looks at the lanterns


func setup(walk: HarborWalk, world: Node3D) -> void:
	name = "FestivalDay"
	_walk = walk
	ground = FestivalGround.new()
	ground.setup(walk.map, walk.time_of_day)
	world.add_child(ground)
	_walk.sim.festival_joined.connect(_on_joined)


## Dresses or clears the place. HarborWalk calls it whenever something changed.
func refresh() -> void:
	var f := _walk.sim.festivals
	var fest := f.today()
	if fest.is_empty():
		_dancing = false
	ground.show_festival(fest, f.progress() if str(fest.get("activity", "")) == "fire" else 0, f.is_done(), _walk.sim.company.owner_model())


## Everybody stays at the festival for the day.
func pins() -> Dictionary:
	return _walk.sim.festivals.today().get("pins", {}) as Dictionary


## The place to take part, as HarborWalk lists places; {} on an ordinary day.
func place() -> Dictionary:
	var f := _walk.sim.festivals
	var fest := f.today()
	if fest.is_empty() or _racing or _dancing:
		return {}
	var spot: Dictionary = fest["spot"]
	var activity := str(fest["activity"])
	var words := str(spot["label"])
	if f.is_done():
		if activity != "fire":
			return {}
		words = "Join the dance"
	elif activity == "fire" and f.is_ready():
		words = "Light the fire"
	elif activity == "lanterns" and f.is_ready():
		words = "Put it on the water" if _is_dusk() else "It goes on the water at dusk"
	elif f.count_text() != "":
		words = "%s (%s)" % [Loc.t(words), f.count_text()]
	var raw: Array = spot["at"]
	var at := Vector2(float(raw[0]), float(raw[1]))
	var stand := _walk.map.nearest_stand(at.x, at.y, 3.0)
	if stand != Vector2.INF:
		at = stand
	return {"id": SPOT, "at": at, "reach": 1.5, "top": Vector3(at.x, _walk.map.floor_at(at.x, at.y) + 1.5, at.y),
		"name": str(spot["name"]), "detail": words, "action": "festival"}


func _is_dusk() -> bool:
	var hour := TimeOfDay.hour_at(_walk.time_of_day.time)
	return hour >= DUSK or hour < 5.0


## Straight to the festival: the morning's "Go there".
func go_there() -> void:
	var fest := _walk.sim.festivals.today()
	if fest.is_empty():
		return
	var at: Array = fest["arrive"]
	_walk.walker.place(Vector2(float(at[0]), float(at[1])), 0.6)
	_walk.sync()


func join() -> void:
	var sim := _walk.sim
	var fest := sim.festivals.today()
	match str(fest.get("activity", "")):
		"row":
			start_race()
		"contest":
			_walk.hud.get_modal().show_festival_invite(sim.get_festival_rivals())
		"fire":
			if sim.festivals.is_done():
				_dancing = true
				_walk.walker.stop()
			elif not sim.festivals.is_ready():
				_walk.hud.show_toast(Loc.f("The pile needs %d bundles. You brought %d. Look on the shore and between the houses.", [int(fest["need"]), sim.festivals.progress()]))
			else:
				sim.festivals.light_fire()
		"lanterns":
			if not sim.festivals.is_ready():
				_walk.hud.show_toast(Loc.f("Ask people who their lantern is for. You heard %d of %d.", [sim.festivals.progress(), int(fest["need"])]))
			elif not _is_dusk():
				_walk.hud.show_toast("The lanterns go on the water when it gets dark. Stay and talk a while.")
			else:
				sim.story.play_lines(SimTalk.TALK_ID, sim.festivals.lantern_dialogue())


func _on_joined(id: String) -> void:
	match id:
		"midsummer":
			ground.light()
			_walk.hud.show_toast(Loc.f("The fire is yours! Everybody likes you a little more (+%.1f hearts, +%d know-how). Join the dance if you like.", [SimFestivals.FIRE_HEARTS, SimFestivals.FIRE_KNOW_HOW]))
		"lanterns":
			ground.float_lanterns()
			_watch_left = WATCH_LANTERNS
			if _walk.is_walking():
				_walk.rig.watch(ground.lantern_view, 8.0, 10.5)


# --- The race ---

func start_race() -> void:
	var settings := get_node("/root/Settings")
	var assists := {}
	for pair: Array in [["slow_fish", "fishing_slow_fight"], ["wide_band", "fishing_wide_band"], ["no_snap", "fishing_no_snap"]]:
		assists[pair[0]] = bool(settings.call("get_value", "assists/" + str(pair[1])))
	_racing = true
	var race := RowRace.new(_walk.sim.festivals.rivals(), assists)
	ground.show_rower(true)
	ground.follow_race(race)
	_walk.walker.stop()
	_walk.walker.visible = false
	_walk.rig.watch(ground.race_view, RACE_YAW, RACE_HEIGHT)
	_walk.hud.get_modal().show_race(race, ground.follow_race, _end_race)


func is_racing() -> bool:
	return _racing


func _end_race(place_in: int) -> void:
	_racing = false
	ground.end_race()
	ground.show_rower(false)
	_walk.walker.visible = true
	_walk.rig.watch(null)
	_walk.rig.follow(_walk.walker)
	_walk.hud.get_modal().show_race_result(_walk.sim.festivals.finish_race(place_in))
	_walk.walker.celebrate()


## Back from the lanterns to the player.
func look_away() -> void:
	if _watch_left <= 0.0:
		return
	_watch_left = 0.0
	if _walk.is_walking():
		_walk.rig.watch(null)
		_walk.rig.follow(_walk.walker)


# --- Every frame ---

func is_dancing() -> bool:
	return _dancing


func stop_dancing() -> void:
	_dancing = false
	_walk.walker.stop()


func step(delta: float) -> void:
	ground.visible = _walk.sim.is_home_view()
	ground.step(delta)
	var fest := _walk.sim.festivals.today()
	if ground.is_burning() and ground.place == "headland" and not fest.is_empty():
		var ring: Array[String] = []
		for id in DANCERS:
			if _walk.folk.is_about(id):
				ring.append(id)
		var where := {}
		for i in ring.size():
			where[ring[i]] = ground.dance_place(fest, i + 1, ring.size() + 1) # one gap, for the player
		_walk.folk.dance(where)
		if _dancing:
			var mine := ground.dance_place(fest, 0, ring.size() + 1)
			_walk.walker.dance_to(mine[0], float(mine[1]), delta)
	else:
		_walk.folk.dance({})
	if _watch_left > 0.0 and not _walk.hud.is_story_playing():
		_watch_left -= delta
		if _watch_left <= 0.0:
			_watch_left = 0.01
			look_away()
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.4
		_sync_track(fest)


## The festival has its own tune, for as long as the player is near it.
func _sync_track(fest: Dictionary) -> void:
	var want := ""
	if not fest.is_empty() and (_walk.is_walking() or _racing):
		var at: Array = fest["arrive"]
		if _racing or _walk.walker.spot().distance_to(Vector2(float(at[0]), float(at[1]))) < MUSIC_REACH:
			want = str(fest["track"])
	if want != track:
		track = want
		track_changed.emit()
