extends Node
## Air round spires (a quick tool), on the plateau trial with no main wind
## (only the air rivers). For the spire the main river meets most squarely:
##   1. Where it stands in the river.
##   2. The river's speed in front, beside, and behind it (mph), at the
##      river's core height; the air down the front face.
##   3. The wake's sideways wobble over 10 seconds, 4 spire-widths behind.
##   4. Flying 40 mph past it along a flank, and through the wake.
##   5. Cost, and pictures from above and from the side.
## Writes res://tests/spire_report.txt and pictures.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var sticks
var wf


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	wf = game.wind
	wf.wind_mph = 0.0
	wf.thermals = false
	var spires: Array = wf._land_features().get("spires", [])
	# Find the spire with the strongest river round it (at its height).
	var best = null
	var best_k := 0.0
	var best_h := 0.0
	for sp in spires:
		for h in range(0, 1000, 20):
			var c: Vector2 = sp.center
			var y: float = float(sp.top_ft) - h
			for a in 8:
				var q: Vector2 = c + Vector2.from_angle(TAU * a / 8.0) * float(sp.radius_ft) * 2.5
				var info: Array = wf.river_info(Vector3(q.x, y, q.y))
				if info[5] > best_k:
					best_k = info[5]
					best = sp
					best_h = y
	if best == null:
		lines.append("No spire stands in a river.")
		_save()
		return
	var c: Vector2 = best.center
	var R: float = best.radius_ft
	var y := best_h
	# (The undisturbed flow: the river's own flow at the spire, before parting.)
	var raw: Vector3 = wf.rivers_at(Vector3(c.x, y, c.y))
	var e := Vector2(raw.x, raw.z).normalized()
	var n := Vector2(-e.y, e.x)
	lines.append("1. %d spires; testing the one at (%.0f, %.0f): %.0f ft wide, top %.0f ft; river there %.1f mph at %.0f ft up (%.0f ft below the top); river strength round it %.2f" % [spires.size(), c.x, c.y, 2.0 * R, best.top_ft, Vector2(raw.x, raw.z).length() / MPH, y, best.top_ft - y, best_k])
	var row := "2. speed (mph):"
	for spot in [["3 widths in front", -6.0, 0.0], ["1 width in front", -2.0, 0.0], ["just in front", -1.3, 0.0], ["beside, at the edge", 0.0, 1.2], ["beside, 1 width out", 0.0, 2.0], ["beside, 2 widths out", 0.0, 4.0], ["1 width behind", 2.0, 0.0], ["2 behind", 4.0, 0.0], ["4 behind", 8.0, 0.0], ["8 behind", 16.0, 0.0]]:
		var q: Vector2 = c + e * R * spot[1] + n * R * spot[2]
		var v: Vector3 = wf.river_flow_at(Vector3(q.x, y, q.y))
		row += " %s %.1f," % [spot[0], Vector2(v.x, v.z).length() / MPH]
	lines.append(row)
	var qf: Vector2 = c - e * R * 1.3
	lines.append("   down the front face (just in front): %+.1f ft/s" % wf.river_flow_at(Vector3(qf.x, y, qf.y)).y)
	# --- 3. The wobble.
	var q4: Vector2 = c + e * R * 8.0
	row = "3. sideways air 4 widths behind (mph, + = one side), every 0.5 s:"
	for k in 20:
		var v: Vector3 = wf.river_flow_at(Vector3(q4.x, y, q4.y))
		row += " %+.1f" % (Vector2(v.x, v.z).dot(n) / MPH)
		await _wait(0.5)
	lines.append(row)
	# --- 4. Flying past.
	for ride in [["along a flank (1.5 widths out)", 1.5], ["straight through the wake (behind it)", 0.0], ["wide (6 widths out)", 6.0]]:
		var start: Vector2 = c - e * R * 2.0 + n * R * ride[1]
		if ride[1] == 0.0:
			start = c + e * R * 1.5
		_place(Vector3(start.x, y, start.y), e, 40.0)
		await _wait(0.2)
		var ground := 0.0
		var side := 0.0
		var t := 0.0
		while t < 1.5:
			await _wait(0.1)
			t += 0.1
			ground += Vector2(fl.velocity.x, fl.velocity.z).dot(e)
			side = maxf(side, absf(Vector2(fl.velocity.x, fl.velocity.z).dot(n)))
		lines.append("4. Flying 40 mph %s: ground speed along the river %.0f mph, sideways push up to %.0f mph" % [ride[0], ground / 15.0 / MPH, side / MPH])
	# --- 5. Pictures and cost.
	var ar = game.air_rivers
	var cam := Camera3D.new()
	cam.far = 20000.0
	add_child(cam)
	cam.current = true
	cam.position = Vector3(c.x + e.x * R * 3.0, y + 700.0, c.y + e.y * R * 3.0) * FT
	cam.look_at(Vector3(c.x + e.x * R * 4.0, y, c.y + e.y * R * 4.0) * FT, Vector3(e.x, 0, e.y))
	fl.position_ft = Vector3(c.x, y + 3000.0, c.y)
	await _wait(8.0)
	var cost := 0.0
	for k in 10:
		var t0 := Time.get_ticks_usec()
		ar._process(0.016)
		cost += (Time.get_ticks_usec() - t0) / 1000.0
	lines.append("5. %d streaks; one update %.2f ms on average" % [ar._streaks.size(), cost / 10.0])
	_shot("spire_above")
	var eye: Vector2 = c - e * R * 10.0 + n * R * 9.0
	cam.position = Vector3(eye.x, y + 120.0, eye.y) * FT
	cam.look_at(Vector3(c.x, y, c.y) * FT, Vector3.UP)
	await _wait(3.0)
	_shot("spire_side")
	_save()


func _save() -> void:
	var file := FileAccess.open("res://tests/spire_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _shot(file_name: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % file_name))


func _place(p: Vector3, facing: Vector2, mph: float) -> void:
	fl.restart()
	sticks._hovering = false
	sticks._hover_sinking = false
	sticks._hover_catch = false
	fl.position_ft = p
	facing = facing.normalized()
	fl.attitude = Basis(Vector3.UP, atan2(facing.x, facing.y))
	fl.velocity = Vector3(facing.x, 0.0, facing.y) * mph * MPH + wf.wind_at(p)
	sticks._cruise_mph = mph


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
