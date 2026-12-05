extends Node
## Ground effect and cliff-updraft check (a quick tool), on the plateau
## trial. Writes res://tests/feel_report.txt.
##   A. Hovering in still air at different heights over the plateau top:
##      how hard his wings work to hold height (lower = easier).
##   B. Hovering in still air close beside the west cliff face, and far out.
##   C. Flying at the west cliff at 35 mph with the brake held (wings
##      flared), in a 15 mph west wind (blowing at the cliff) and in still
##      air: his height and climb as he nears the face.

const FT := 0.3048
const MPH := 1.46667
const TL := preload("res://scripts/trial_land.gd")
var lines: Array[String] = []
var game
var fl
var sticks
var wf
var wt
var tl


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	wf = game.wind
	wt = game.world_terrain
	tl = wt.trial
	wf.direction_wander_deg = 0.0
	wf.strength_wander = 0.0
	wf.gust_strength = 0.0
	wf.wind_from_deg = 45.0
	wf.thermals = false
	var C: Vector2 = tl.center / FT
	var R: float = tl.radius / FT
	var rim: float = tl.rim / FT
	# --- A: hovering over the plateau top.
	wf.wind_mph = 0.0
	lines.append("A. Hovering over the flat plateau top, still air:")
	var top: Vector2 = C + TL.NORTH * R * 0.55
	for h in [8.0, 20.0, 40.0, 150.0]:
		await _hover_at("  %d ft up" % int(h), Vector3(top.x, wt.height_ft_at(Vector3(top.x, 0, top.y)) + h + fl.hips_above_ground_ft, top.y))
	# --- B: beside the west cliff face.
	var face := _face_point(C, TL.WEST, R)
	lines.append("B. Hovering beside the west cliff face, still air, %d ft below the rim:" % 250)
	for d in [10.0, 25.0, 300.0]:
		var at_h := _face_at_height(C, TL.WEST, R, rim - 250.0)
		var p: Vector2 = at_h + TL.WEST * d
		await _hover_at("  %d ft from the face" % int(d), Vector3(p.x, rim - 250.0, p.y))
	# --- C: flying at the cliff with the wings flared.
	for wind in [15.0, 0.0]:
		wf.wind_mph = wind
		lines.append("C. Flying at the west cliff at 35 mph, brake held, %d mph wind blowing at the cliff:" % int(wind))
		var start: Vector2 = face + TL.WEST * 1200.0
		await _approach(Vector3(start.x, rim - 150.0, start.y), face, rim)
	var f := FileAccess.open("res://tests/feel_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


## Where the cliff face is, coming in from far out along a direction: the
## first point (from outside) where the ground is within 100 ft of the rim.
func _face_point(c: Vector2, dir: Vector2, r: float) -> Vector2:
	var rim: float = tl.rim / FT
	var d := r + 1500.0
	while d > r - 1500.0:
		var p: Vector2 = c + dir * d
		if wt.height_ft_at(Vector3(p.x, 0, p.y)) > rim - 100.0:
			return p
		d -= 5.0
	return c + dir * r


## Where the cliff face is at a given height: coming in from far out, the
## first point where the ground rises above that height.
func _face_at_height(c: Vector2, dir: Vector2, r: float, y: float) -> Vector2:
	var d := r + 1500.0
	while d > r - 1500.0:
		var p: Vector2 = c + dir * d
		if wt.height_ft_at(Vector3(p.x, 0, p.y)) > y:
			return p
		d -= 2.0
	return c + dir * r


func _place(p: Vector3, facing: Vector2, mph: float) -> void:
	fl.restart()
	# (Teleporting him: clear what the sticks remember about hovering too.)
	sticks._hovering = false
	sticks._hover_sinking = false
	sticks._hover_catch = false
	fl.position_ft = p
	# (He starts facing +z; turn him to face the given way.)
	var ang := atan2(facing.x, facing.y)
	fl.attitude = Basis(Vector3.UP, ang)
	fl.velocity = Vector3(facing.x, 0.0, facing.y) * mph * MPH
	sticks._cruise_mph = mph


func _hover_at(label: String, p: Vector3) -> void:
	_place(p, TL.EAST, 0.0)
	# A tap of the brake to settle into the hover, then let go.
	await _hold(Vector2.ZERO, Vector2(0, -1), 0.3)
	await _hold(Vector2.ZERO, Vector2.ZERO, 3.0)
	var y0: float = fl.position_ft.y
	var effort := 0.0
	var flapping := 0
	var n := 0
	var ge := 0.0
	var t := 0.0
	while t < 3.0:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		effort += fl.rig.flap_pressure
		if fl.rig.flap_pressure >= fl.rig.flap_start_pressure:
			flapping += 1
		ge += fl.ground_effect
		n += 1
	lines.append("%s: flapping %d%% of the time, ground effect %.2f, drifted %+.1f ft, hovering %s, on the ground %s" % [label, int(100.0 * flapping / n), ge / n, fl.position_ft.y - y0, str(sticks._hovering), str(fl.on_ground)])


func _approach(p: Vector3, face: Vector2, rim: float) -> void:
	_place(p, TL.EAST, 35.0)
	var t := 0.0
	var next := 0.0
	while t < 9.0:
		await _hold(Vector2.ZERO, Vector2(0, -1), 0.05)
		t += 0.05
		if t >= next:
			next += 0.75
			var pos := Vector2(fl.position_ft.x, fl.position_ft.z)
			var to_face := (face - pos).dot(TL.EAST)
			if false: lines.append("     (brake asked %.2f, wings L %.2f R %.2f, pen slide %s, pen touching %s, hang %.2f)" % [fl._brake_asked, fl.rig.wing_left, fl.rig.wing_right, str(fl.pen.pen_slide), str(fl.pen.pen_touching), fl.hang_pose])
			lines.append("  t=%.1f s: %d ft from the face, %+d ft from the rim, climbing %+.1f ft/s, airspeed %d mph, ground speed %d mph, air rising %+.1f ft/s%s" % [t, int(to_face), int(fl.position_ft.y - rim), fl.velocity.y, int(fl.air_velocity.length() / MPH), int(Vector2(fl.velocity.x, fl.velocity.z).length() / MPH), fl.wind_ft.y, ", hovering" if sticks._hovering else ""])
			if to_face < 5.0 or fl.on_ground or fl.fallen:
				lines.append("  (stopped: %s)" % ("reached the face" if to_face < 5.0 else "on the ground" if fl.on_ground else "fell"))
				break


func _hold(l: Vector2, r: Vector2, seconds: float) -> void:
	sticks._left.value = l
	sticks._left.finger = 0 if l != Vector2.ZERO else -99
	sticks._right.value = r
	sticks._right.finger = 1 if r != Vector2.ZERO else -99
	await _wait(seconds)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
