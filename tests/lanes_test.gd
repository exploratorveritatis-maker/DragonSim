extends Node
## Do the lift lanes hold still? (a quick tool) On the plateau trial in a
## 15 mph wind with its usual wandering, the dragon flying along a rising
## lane for 60 s: every 5 s, where the nearest rising lane's middle is
## (found from the air itself, 1100 ft up) relative to where it was at the
## start, and where the drawn tunnel's middle is relative to the air's.
## Writes res://tests/lanes_report.txt.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var wf
var ar


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	wf = game.wind
	ar = game.air_rivers
	wf.wind_mph = 15.0
	wf.roll_angle = NAN
	wf.roll_power = NAN
	await _wait(0.5)
	var lanes: Dictionary = wf.roll_lanes()
	var anchor: Vector2 = lanes.anchor
	var pl: Dictionary = wf._land_features().plateau
	var start: Vector2 = pl.center + lanes.across * (float(lanes.first) + 2.0 * float(lanes.spacing)) - lanes.way * 9000.0
	start = anchor + (start - anchor)
	var first_y := NAN
	var t := 0.0
	while t <= 60.0:
		# Keep him gliding along at 40 mph, 1100 ft up, along the lane.
		var w: Vector2 = wf.roll_lanes().way
		var g: float = wf._ground_near(start.x, start.y)
		start += w * 40.0 * MPH * 5.0 if t > 0.0 else Vector2.ZERO
		g = wf._ground_near(start.x, start.y)
		fl.restart()
		fl.position_ft = Vector3(start.x, g + 1100.0, start.y)
		await _wait(0.2)
		var L: Dictionary = wf.roll_lanes()
		# The rising lane's middle near him, from the air: the strongest rise
		# across a lane's width.
		var best := -INF
		var best_y := 0.0
		var y0: float = (start - anchor).dot(L.across)
		for k in range(-40, 41):
			var y := y0 + k * 50.0
			var p: Vector2 = anchor + L.across * y + L.way * (start - anchor).dot(L.way)
			var gg: float = wf._ground_near(p.x, p.y)
			var r: float = wf._rolls_at(Vector3(p.x, gg + 1100.0, p.y), gg, wf._main_full()).y
			if r > best:
				best = r
				best_y = (p - start).dot(L.across)
		var lane_world: Vector2 = start + L.across * best_y
		if is_nan(first_y):
			first_y = (lane_world - anchor).dot(L.across)
		lines.append("%2.0f s: wind toward %.1f deg, rolls lie along %.1f deg; lane middle %+.0f ft across from where it started (rise %.1f ft/s); drawn lanes: %d" % [t, rad_to_deg(atan2(wf.wind_direction().z, wf.wind_direction().x)), rad_to_deg(L.angle), (lane_world - anchor).dot(L.across) - first_y, best, ar._lane_nodes.size()])
		await _wait(4.8)
		t += 5.0
	# --- Part 2: the trial's usual 10 mph wind (rising and falling between
	# about 7 and 13 mph): do the lanes come and go?
	wf.wind_mph = 10.0
	lines.append("Part 2: 10 mph wind, wandering, every 10 s for 3 minutes:")
	var tt := 0.0
	while tt <= 180.0:
		var full: Vector3 = wf._main_full()
		var mat: ShaderMaterial = ar._lane_mat
		lines.append("  %3.0f s: wind %.1f mph; rolls would be %.2f, are %.2f; drawn lanes %d, shown at %.2f" % [tt, Vector2(full.x, full.z).length() / MPH, wf._roll_strength_for(full), wf._roll_strength(full), ar._lane_nodes.size(), mat.get_shader_parameter("dim") if mat != null else 0.0])
		await _wait(10.0)
		tt += 10.0
	var file := FileAccess.open("res://tests/lanes_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
