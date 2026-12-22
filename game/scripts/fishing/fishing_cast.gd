class_name FishingCast
extends RefCounted
## Cast math (no nodes): where a cast lands for an aim, a charged power and the
## wind, plus the flight arc. The water is the plane y = 0.

const MIN_DISTANCE: float = 2.0
## How much of the wind (m/s) shows up as drift per second of flight.
const WIND_DRIFT: float = 0.35
## Power meter speed (full charge in 1 / CHARGE_RATE seconds, then it falls back).
const CHARGE_RATE: float = 0.9
## Release this close to the marker for a perfect cast; past POOR_ERROR it slaps.
const PERFECT_ERROR: float = 0.035
const PERFECT_STEADY: float = 0.02 # extra window from a steady rod (aim_steady 1.0)
const POOR_ERROR: float = 0.18
## How hard each cast hits the water, and how fast fish warm to the lure after it.
const SPLASH := {"perfect": 0.35, "good": 1.0, "poor": 1.5}
const APPEAL := {"perfect": 1.25, "good": 1.0, "poor": 0.9}


static func perfect_window(aim_steady: float = 0.0) -> float:
	return PERFECT_ERROR + PERFECT_STEADY * clampf(aim_steady, 0.0, 1.0)


## "perfect" | "good" | "poor" for a release at `power` against the marker.
static func quality(power: float, sweet: float, aim_steady: float = 0.0) -> String:
	var miss := absf(power - sweet)
	if miss <= perfect_window(aim_steady):
		return "perfect"
	return "good" if miss <= POOR_ERROR else "poor"


static func flight_time(power: float) -> float:
	return 0.55 + 0.75 * clampf(power, 0.0, 1.0)


static func distance_for_power(power: float, max_range: float) -> float:
	return lerpf(MIN_DISTANCE, max_range, clampf(power, 0.0, 1.0))


## The power that throws exactly `distance` (shown as the sweet spot on the meter).
static func power_for_distance(distance: float, max_range: float) -> float:
	if max_range <= MIN_DISTANCE:
		return 1.0
	return clampf((distance - MIN_DISTANCE) / (max_range - MIN_DISTANCE), 0.0, 1.0)


static func wind_drift(power: float, wind: Vector2) -> Vector3:
	var d := wind * flight_time(power) * WIND_DRIFT
	return Vector3(d.x, 0.0, d.y)


## Landing point on the water for a cast from `origin` towards `aim_dir`.
static func landing_point(origin: Vector3, aim_dir: Vector3, power: float, max_range: float, wind: Vector2) -> Vector3:
	var flat := Vector3(aim_dir.x, 0.0, aim_dir.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	var p := Vector3(origin.x, 0.0, origin.z) + flat * distance_for_power(power, max_range)
	return p + wind_drift(power, wind)


## Where the reticle says the lure will land when the power is charged to the
## sweet spot for `target` (target clamped to the rod's range).
static func predicted_landing(origin: Vector3, target: Vector3, max_range: float, wind: Vector2) -> Vector3:
	var flat := Vector3(target.x - origin.x, 0.0, target.z - origin.z)
	var dist := clampf(flat.length(), MIN_DISTANCE, max_range)
	var power := power_for_distance(dist, max_range)
	return landing_point(origin, flat, power, max_range, wind)


## Point on the flight arc from `from` to `to` at t in 0..1.
static func arc_point(from: Vector3, to: Vector3, t: float, apex: float) -> Vector3:
	var p := from.lerp(to, t)
	p.y += sin(t * PI) * apex
	return p


## Ping-pong charge meter: returns [power, direction] after `delta`.
static func step_charge(power: float, direction: float, delta: float) -> Array:
	power += direction * CHARGE_RATE * delta
	if power >= 1.0:
		return [1.0, -1.0]
	if power <= 0.0:
		return [0.0, 1.0]
	return [power, direction]
