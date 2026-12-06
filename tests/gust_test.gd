extends Node
## Gust orbs check (a quick tool): on the plateau trial in a 15 mph west wind
## with gusts, a camera over the plateau looking downwind; after the orbs have
## had time, how many there are, how far each has travelled and how twisty
## its path is, plus a picture and the frame cost. Writes
## res://tests/gust_report.txt and gust.png.

const FT := 0.3048
const TL := preload("res://scripts/trial_land.gd")
var lines: Array[String] = []
var game


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var wf = game.wind
	var tl = game.world_terrain.trial
	wf.wind_mph = 15.0
	wf.direction_wander_deg = 0.0
	wf.wind_from_deg = 45.0
	var cam := Camera3D.new()
	cam.far = 12000.0
	add_child(cam)
	cam.current = true
	var C: Vector2 = tl.center
	var from: Vector2 = C + TL.WEST * tl.radius * 0.6
	var to: Vector2 = C + TL.EAST * tl.radius * 0.3
	cam.position = Vector3(from.x, tl.rim + 70.0, from.y)
	cam.look_at(Vector3(to.x, tl.rim + 20.0, to.y), Vector3.UP)
	var t := 0.0
	var total := 0.0
	var frames := 0
	while t < 8.0:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		if t > 6.0:
			total += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			frames += 1
	var go = game.gust_orbs
	var run_sum := 0.0
	var twist_sum := 0.0
	for o in go._orbs:
		var pts: PackedVector3Array = o.pts
		var run := 0.0
		for k in range(1, pts.size()):
			run += pts[k].distance_to(pts[k - 1])
		run_sum += run
		var straight := pts[0].distance_to(pts[pts.size() - 1])
		twist_sum += run / maxf(straight, 1.0)
	var n: int = go._orbs.size()
	lines.append("%d gust orbs; tails average %.0f ft along their paths, paths %.2f times longer than a straight line (1 = straight); scripts %.1f ms a frame" % [n, run_sum / maxi(n, 1), twist_sum / maxi(n, 1), total / maxi(frames, 1)])
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/gust.png"))
	var f := FileAccess.open("res://tests/gust_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()
