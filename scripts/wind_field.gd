extends Node
## Wind Field
## ---------------------------------------------------------------------------
## The moving air over the map. Ask it wind_at(a point in feet) and it says
## which way, and how fast, the air is moving there (feet per second). The
## flight works out his wings' forces from the air moving past him, not from
## his speed over the ground, so the wind carries him, a headwind slows him
## over the ground, and gusts bump him about.
##
## The wind has three parts:
##   1. A main wind, the same everywhere, whose direction drifts slowly back
##      and forth (and whose strength rises and falls a little).
##   2. Height: the ground slows the air, so it's calm at the ground and
##      reaches full strength around Full Wind Height.
##   3. Gusts: blobs of faster, slower and sideways air, carried along by
##      the main wind and changing as they go, with a little up and down.
##
## Everything comes from Wind Seed and the wind's clock (time_s), and nothing is
## random, so every player in a multiplayer race who has the same seed and
## clock gets exactly the same wind. (The clock just counts up while the game
## runs; a network game would set it from the shared race clock.)
##
## For a still map (a large cavern, say), set Wind Mph to 0 or turn Enabled
## off. For a harder map, raise Wind Mph and Gust Strength.
## ---------------------------------------------------------------------------

const MPH := 1.46667   # feet per second in one mile per hour

@export_group("Main wind")
## No wind at all when off.
@export var enabled: bool = true
## The main wind's speed at Full Wind Height and above (mph).
@export_range(0.0, 80.0, 0.5) var wind_mph: float = 10.0
## Which way it starts out blowing FROM, in degrees around the map: 0 = from
## straight ahead of where he starts, 90 = from his right, and so on.
@export_range(0.0, 360.0, 1.0) var wind_from_deg: float = 270.0
## How far the wind's direction drifts back and forth either side of that
## (degrees).
@export_range(0.0, 180.0, 1.0) var direction_wander_deg: float = 45.0
## Roughly how long one drift back and forth takes (seconds). Higher = slower,
## lazier shifts.
@export_range(5.0, 1200.0, 5.0) var direction_wander_seconds: float = 120.0
## How much the main wind's strength rises and falls over time (a share of
## Wind Mph: 0.3 = between 70% and 130%).
@export_range(0.0, 1.0, 0.05) var strength_wander: float = 0.3

@export_group("Height")
## Height above the ground (feet) where the wind reaches full strength. Below
## it the ground slows the air, down to nothing at the ground.
@export_range(10.0, 2000.0, 10.0) var full_wind_height_ft: float = 150.0
## How the wind builds up with height: lower = it's nearly full strength even
## close to the ground; higher = it stays calm lower down for longer.
@export_range(0.05, 1.0, 0.01) var height_curve: float = 0.25

@export_group("Gusts")
## How strong the gusts are, as a share of the main wind's speed where he is
## (0.35 = up to about a third faster, slower or sideways).
@export_range(0.0, 1.5, 0.05) var gust_strength: float = 0.35
## The gust blobs' size (feet). Bigger = longer, smoother gusts; smaller =
## quick, choppy ones.
@export_range(20.0, 2000.0, 10.0) var gust_size_ft: float = 200.0
## How quickly a gust blob changes shape as it's carried along (seconds for
## it to become a different gust).
@export_range(0.5, 60.0, 0.5) var gust_change_seconds: float = 6.0
## How much of a gust is up and down rather than along the ground (a share
## of its strength).
@export_range(0.0, 1.0, 0.05) var gust_vertical: float = 0.3

@export_group("Shared")
## The wind's seed: the same seed and clock gives the same wind for everyone.
## (A different seed = differently shaped gusts and drifts.)
@export var wind_seed: int = 1234

## The wind's clock (seconds). Counts up by itself; a network game can set it.
var time_s := 0.0
## The land (world_terrain.gd), if any, for the height above the ground.
var terrain = null

var _wander := FastNoiseLite.new()
var _gust_x := FastNoiseLite.new()
var _gust_y := FastNoiseLite.new()
var _gust_z := FastNoiseLite.new()


func _ready() -> void:
	for i in 4:
		var n: FastNoiseLite = [_wander, _gust_x, _gust_y, _gust_z][i]
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = wind_seed + i * 1013
		n.frequency = 1.0


func _process(delta: float) -> void:
	time_s += delta


## The air's movement at this point (feet, in the same space as the flight's
## position_ft): which way and how fast, in feet per second.
func wind_at(pos_ft: Vector3) -> Vector3:
	var main := main_wind_at(pos_ft)
	if main == Vector3.ZERO or gust_strength <= 0.0:
		return main
	# The gust blobs drift with the wind (so a gust you see coming arrives),
	# and slowly change shape as they go. (They drift along the starting
	# direction at Wind Mph, worked out from the clock alone so it's the same
	# for everyone.)
	var drift := -_from_dir(wind_from_deg) * wind_mph * MPH * time_s
	var q := (pos_ft - drift) / gust_size_ft
	var w := time_s / gust_change_seconds
	var g := Vector3(_gust_x.get_noise_3d(q.x, q.y + w, q.z), _gust_y.get_noise_3d(q.x, q.y + w, q.z) * gust_vertical, _gust_z.get_noise_3d(q.x, q.y + w, q.z))
	# (Simplex noise mostly stays within about +-0.7, so it's scaled up to
	# reach the full Gust Strength now and then.)
	return main + g * 1.4 * gust_strength * main.length()


## The main wind only (no gusts) at this point: its drifting direction and
## strength, slowed near the ground.
func main_wind_at(pos_ft: Vector3) -> Vector3:
	if not enabled or wind_mph <= 0.0:
		return Vector3.ZERO
	var dir_deg := wind_from_deg + direction_wander_deg * _wander.get_noise_1d(time_s / direction_wander_seconds) * 1.4
	var strength := 1.0 + strength_wander * _wander.get_noise_1d(1000.0 + time_s / (direction_wander_seconds * 0.5)) * 1.4
	# Blowing FROM dir_deg means moving toward the opposite way.
	return -_from_dir(dir_deg) * wind_mph * MPH * maxf(strength, 0.0) * _height_factor(pos_ft)


## The direction the wind comes FROM, for a compass angle: 0 = from straight
## ahead of where he starts (he starts facing +Z), 90 = from his right.
func _from_dir(deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(-sin(a), 0.0, cos(a))


## 0 at the ground, rising to 1 at Full Wind Height and staying 1 above it
## (so Wind Mph is the wind's real speed up high).
func _height_factor(pos_ft: Vector3) -> float:
	var ground := 0.0
	if terrain != null and terrain.has_terrain():
		ground = terrain.height_ft_at(pos_ft)
	var h := maxf(pos_ft.y - ground, 0.0)
	return clampf(pow(h / full_wind_height_ft, height_curve), 0.0, 1.0)
