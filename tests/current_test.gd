extends Node
## Current lines check (a quick tool): on the plateau trial in a 10 mph west
## wind, a stand-in dragon flying 40 mph:
##   A. along the windward (west) cliff, just over the rim, angled 25 degrees
##      away from it - the guide path should turn back and hold the lift band;
##   B. 450 ft beside the strongest thermal's middle, 500 ft up, flying past
##      it - the guide path should curve in toward the core.
## For each, the lift along the guide path against the lift straight ahead,
## how long working out a path takes, and a picture from behind him.
## Writes res://tests/current_report.txt and current_a.png / current_b.png.

const FT := 0.3048
const TL := preload("res://scripts/trial_land.gd")


## Stands in for flight.gd: just where he is and how he's moving.
class FakeFlight:
	var position_ft := Vector3.ZERO
	var air_velocity := Vector3.ZERO
	var nose_dir := Vector3.BACK


var lines: Array[String] = []
var game
var wf
var cl
var fake := FakeFlight.new()
var cam: Camera3D


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	wf = game.wind
	var tl = game.world_terrain.trial
	wf.wind_mph = 10.0
	wf.direction_wander_deg = 0.0
	wf.strength_wander = 0.0
	wf.gust_strength = 0.0
	wf.wind_from_deg = 45.0
	cl = game.current_lines
	cl.flight = fake
	game.speed_lines.visible = false
	cam = Camera3D.new()
	cam.far = 12000.0
	add_child(cam)
	cam.current = true
	var speed := 40.0 * 1.46667
	# --- A. Along the west cliff.
	var C: Vector2 = tl.center / FT
	var R: float = tl.radius / FT
	var rim_ft: float = tl.rim / FT
	var w_dir := Vector2(TL.WEST.x, TL.WEST.y)
	var along := Vector2(TL.NORTH.x, TL.NORTH.y)
	var start: Vector2 = C + w_dir * (R + 250.0)
	var fly: Vector2 = along.rotated(deg_to_rad(25.0) * signf(along.cross(w_dir)))
	fake.position_ft = Vector3(start.x, rim_ft + 80.0, start.y)
	lines.append("A. West cliff, rim %+d ft, 250 ft out from the cliff top, flying 25 deg away from it:" % 80)
	await _run_case(Vector3(fly.x, 0, fly.y) * speed, "a", func(p: Vector3) -> String:
		return "%4d ft out from the cliff top" % int(Vector2(p.x, p.z).distance_to(C) - R))
	# --- B. Beside a thermal.
	var best := -INF
	var core := Vector3.ZERO
	for j in range(-6, 9):
		for i in range(-7, 7):
			var s: PackedFloat32Array = wf._thermal_spot(i, j)
			var p := Vector3(s[0], s[2] + 500.0, s[1])
			# (Searching for its middle at 500 ft, since it leans.)
			for dz in range(-6, 7):
				for dx in range(-6, 7):
					var q: Vector3 = p + Vector3(dx * 150.0, 0, dz * 150.0)
					var w: Vector4 = wf.steady_at(q)
					if w.y > best:
						best = w.y
						core = q
	var by := core + Vector3(-450.0, 0, 0)
	fake.position_ft = by
	lines.append("B. Thermal (middle rising %.1f ft/s), starting 450 ft to one side at 500 ft up, flying past it:" % best)
	await _run_case(Vector3(0, 0, 1) * speed, "b", func(p: Vector3) -> String:
		return "%4d ft from its middle" % int(Vector2(p.x - core.x, p.z - core.z).length()))
	var f := FileAccess.open("res://tests/current_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _run_case(air: Vector3, tag: String, where: Callable) -> void:
	fake.air_velocity = air
	fake.nose_dir = air.normalized()
	cl.caught = 0.0
	# Let it catch and work out the path.
	for k in 40:
		await get_tree().process_frame
	var here: Vector4 = wf.steady_at(fake.position_ft)
	lines.append("  air where he is: %+.1f ft/s; caught %.2f; %s" % [here.y, cl.caught, "rising" if cl.rising > 0 else "sinking"])
	var t0 := Time.get_ticks_usec()
	cl._plan(fake.position_ft, air)
	var t1 := Time.get_ticks_usec()
	cl._plan(fake.position_ft, air)
	lines.append("  working out the path took %.2f ms the first time here, %.2f ms again (land already read) - spread over the frames in the game" % [(t1 - t0) / 1000.0, (Time.get_ticks_usec() - t1) / 1000.0])
	var path: PackedVector3Array = cl.path
	var guide_sum := 0.0
	var straight_sum := 0.0
	var dir := Vector3(air.x, 0, air.z).normalized()
	for k in path.size():
		var p: Vector3 = path[k]
		var g: Vector4 = wf.steady_at(p)
		var s: Vector4 = wf.steady_at(fake.position_ft + dir * cl.step_ft * k)
		if k > 0:
			guide_sum += g.y
			straight_sum += s.y
		var turn := 0.0
		if k > 0 and k < path.size() - 1:
			var a := Vector2(path[k].x - path[k - 1].x, path[k].z - path[k - 1].z)
			var b := Vector2(path[k + 1].x - path[k].x, path[k + 1].z - path[k].z)
			turn = rad_to_deg(a.angle_to(b))
		lines.append("  %3d ft ahead: guide %s, climb %+4d ft, lift %+.1f ft/s, turning %+.0f deg | straight on: lift %+.1f" % [int(cl.step_ft * k), where.call(p), int(p.y - fake.position_ft.y), g.y, turn, s.y])
	var n: float = maxf(path.size() - 1, 1)
	lines.append("  average lift: guide path %+.1f ft/s, straight on %+.1f ft/s" % [guide_sum / n, straight_sum / n])
	# A picture from where his head would be, looking along his way (as the
	# game's head camera does).
	var me: Vector3 = fake.position_ft * FT
	cam.position = me - dir * 3.0 + Vector3.UP * 1.5
	cam.look_at(me + dir * 120.0, Vector3.UP)
	var costs: Array[float] = []
	for k in 80:
		await get_tree().process_frame
		if k >= 20:
			costs.append(cl.last_ms)
	costs.sort()
	lines.append("  current lines cost a frame: middle %.2f ms, worst %.2f ms" % [costs[costs.size() >> 1], costs[-1]])
	var shown := 0
	var nearest := INF
	for k in cl._mm.instance_count:
		if cl._mm.get_instance_color(k).a > 0.01:
			shown += 1
			nearest = minf(nearest, cl._mm.get_instance_transform(k).origin.distance_to(cam.position) / FT)
	lines.append("  line pieces showing: %d of %d, nearest %.0f ft from the camera" % [shown, cl._mm.instance_count, nearest])
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/current_%s.png" % tag))
