extends Node
## Body parts hitting things (a quick tool), on the plateau trial with no
## wind. Writes res://tests/hits_report.txt:
##   1. The markers: which bones, and how far out his wingtips reach.
##   2. Head-on into a floating island's side, slowly and fast.
##   3. A wingtip clipping an island's side as he flies past at 60 mph
##      (just the tip overlapping): crash or not, how much he turns and
##      slows, how far the wing is knocked.
##   4. The same pass 15 ft further out: no hit.
##   5. Head-on into a canyon wall at 60 mph.
##   6. Dropping onto an island's top: a landing, not a hit.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []
## Just measure the markers (part 1) and stop.
@export var only_sizes := false
var game
var fl
var sticks
var wf
var wt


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
	wf.enabled = false
	# --- 1. The markers (measured gliding, high in open air).
	var isl: Dictionary = {}
	for o in wt.obstacles:
		if o.kind == "island" and float(o.radius) > 60.0:
			isl = o
			break
	var ic: Vector2 = isl.center
	_place(Vector3(ic.x, float(isl.top) + 800.0, ic.y), Vector2(1, 0), 40.0)
	await _wait(0.5)
	if fl._parts.is_empty():
		fl._find_parts()
	var half_span := 0.0
	var names := ""
	for part in fl._parts:
		var p := _part_pos(part)
		var right: Vector3 = fl.attitude * fl._fwd_flat.cross(Vector3.UP)
		if part.kind == "wingtip":
			half_span = maxf(half_span, absf((p - fl.position_ft).dot(right.normalized())))
		var gaps := ""
		for e in part.get("skin", []):
			gaps += "%.1f " % fl._skin_point(e).distance_to(p)
		names += " %s %s (%s; skin points this far from the bone: %s)," % [part.side, part.kind, fl.rig.skeleton.get_bone_name(part.bone), gaps]
	_note("1. Markers:%s wingtips reach %.1f ft out to each side gliding" % [names, half_span])
	_note("   (frames per second: %d)" % Engine.get_frames_per_second())
	if only_sizes:
		get_tree().quit()
		return
	# --- 2. Head-on into the island's side.
	var iy: float = float(isl.top) - (float(isl.top) - float(isl.bottom)) * 0.3
	var r_here: float = float(isl.radius) * lerpf(0.15, 1.0, (iy - float(isl.bottom)) / (float(isl.top) - float(isl.bottom)))
	for mph in [12.0, 60.0]:
		_place(Vector3(ic.x - r_here - (40.0 if mph < 20.0 else 150.0), iy, ic.y), Vector2(1, 0), mph)
		var hits0: int = fl.hit_count
		var speed_at_hit := 0.0
		var t2 := 0.0
		while t2 < 4.0 and not fl.fallen:
			var before: float = fl.velocity.length()
			await _wait(0.05)
			t2 += 0.05
			if fl.hit_count > hits0 or fl.fallen:
				speed_at_hit = before / MPH
				break
		await _fly(1.0)
		_note("2. Head-on into an island's side at %.0f mph: %s; first part to hit: %s at %.0f ft/s (he was going %.0f mph)" % [mph, "CRASHED" if fl.fallen else "bumped, still flying (%d hits)" % (fl.hit_count - hits0), fl.last_hit_part, fl.last_hit_fps, speed_at_hit])
	# --- 3 and 4. Past it with a wingtip overlapping, then clear of it.
	for extra in [-5.0, 15.0]:
		_place(Vector3(ic.x - r_here - 400.0, iy, ic.y - (r_here + half_span + extra)), Vector2(1, 0), 60.0)
		var placed: Vector3 = fl.position_ft
		await _wait(0.05)
		_note("   (placed at %s, a moment later at %s, going %s; island middle %s, its radius there %.0f ft)" % [placed, fl.position_ft, fl.velocity, ic, r_here])
		var hits0: int = fl.hit_count
		var heading0: float = fl.heading_deg
		var t := 0.0
		var knock := 0.0
		var most_yaw := 0.0
		var first := ""
		var closest := INF
		while t < 7.0 and not fl.fallen:
			await _wait(0.05)
			t += 0.05
			# (How close the wingtip markers come to the island's side.)
			for part in fl._parts:
				if part.kind != "wingtip":
					continue
				var wp := _part_pos(part)
				var share := clampf((wp.y - float(isl.bottom)) / (float(isl.top) - float(isl.bottom)), 0.0, 1.0)
				closest = minf(closest, Vector2(wp.x, wp.z).distance_to(ic) - float(isl.radius) * lerpf(0.15, 1.0, share))
			knock = maxf(knock, maxf(fl.rig._knock_l, fl.rig._knock_r))
			most_yaw = maxf(most_yaw, absf(rad_to_deg(fl.spin.y)))
			if first == "" and fl.hit_count > hits0:
				first = "%s at %.0f ft/s" % [fl.last_hit_part, fl.last_hit_fps]
		var what := "wingtip overlapping the side by 5 ft" if extra < 0.0 else "15 ft clear of the side"
		_note("%s. Past the island at 60 mph, %s: %s; hits %d (first: %s); fastest yaw %.0f deg/s; heading changed %.0f deg; speed now %.0f mph; wing knocked up to %.2f; closest a wingtip came to the side %.1f ft (height %.0f ft, island %.0f-%.0f)" % ["3" if extra < 0.0 else "4", what, "CRASHED" if fl.fallen else "still flying", fl.hit_count - hits0, first if first != "" else "none", most_yaw, fl.heading_deg - heading0, fl.velocity.length() / MPH, knock, closest, fl.position_ft.y, isl.bottom, isl.top])
	# --- 5. A canyon wall: from the main crack's middle, sideways to the wall.
	var tl = wt.trial
	var crack: Dictionary = tl.cracks[0]
	var pts: PackedVector2Array = crack.pts
	var k: int = int(pts.size() / 2.0)
	var mid: Vector2 = pts[k] / FT
	var along: Vector2 = (pts[k + 1] - pts[k - 1]).normalized()
	var across := Vector2(-along.y, along.x)
	var floor_h: float = wt.height_ft_quick(mid.x, mid.y)
	var wall_d := 0.0
	for d in range(20, 3000, 20):
		var q: Vector2 = mid + across * float(d)
		if wt.height_ft_quick(q.x, q.y) > floor_h + 300.0:
			wall_d = float(d)
			break
	if wall_d > 0.0:
		var start: Vector2 = mid + across * maxf(wall_d - 250.0, 0.0)
		_place(Vector3(start.x, floor_h + 120.0, start.y), across, 60.0)
		await _fly(5.0)
		_note("5. Head-on into a canyon wall at 60 mph (from %.0f ft away): %s; part: %s at %.0f ft/s" % [minf(wall_d, 250.0), "CRASHED" if fl.fallen else "still flying", fl.last_hit_part, fl.last_hit_fps])
	# (Cost: one check of all the markers, gliding in open air.)
	_place(Vector3(ic.x, float(isl.top) + 800.0, ic.y), Vector2(1, 0), 40.0)
	await _wait(0.5)
	var t0 := Time.get_ticks_usec()
	for k2 in 200:
		fl._hit_parts(fl._f)
	_note("   checking all the markers: %.1f microseconds; frames per second now %d" % [(Time.get_ticks_usec() - t0) / 200.0, Engine.get_frames_per_second()])
	# --- 6. Dropping onto the island's top.
	_place(Vector3(ic.x, float(isl.top) + 60.0, ic.y), Vector2(1, 0), 5.0)
	var hits6: int = fl.hit_count
	fl.last_landing = ""
	var t6 := 0.0
	var trace := ""
	while t6 < 6.0 and not fl.on_ground and not fl.fallen:
		await _wait(0.05)
		t6 += 0.05
		if int(round(t6 * 20.0)) % 10 == 0:
			trace += " %.1fs: feet %.0f ft over the top, %d hits (%s)," % [t6, fl.position_ft.y - fl.hips_above_ground_ft - float(isl.top), fl.hit_count - hits6, fl.last_hit_part]
	_note("   (drop:%s)" % trace)
	await _wait(1.0)
	_note("6. Dropped onto an island's top from 60 ft: %s (landing: %s), hits %d" % ["standing on it" if fl.on_ground else ("CRASHED" if fl.fallen else "not landed"), fl.last_landing, fl.hit_count - hits6])
	var file := FileAccess.open("res://tests/hits_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


## Adds a line to the report and writes it out at once (so a test that
## gets stuck still leaves what it found).
func _note(line: String) -> void:
	lines.append(line)
	print(line)
	var file := FileAccess.open("res://tests/hits_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()


func _part_pos(part: Dictionary) -> Vector3:
	var sk: Skeleton3D = fl.rig.skeleton
	return (sk.global_transform * sk.get_bone_global_pose(part.bone).origin) / FT


func _fly(seconds: float) -> void:
	var t := 0.0
	while t < seconds and not fl.fallen:
		await _wait(0.05)
		t += 0.05


func _place(p: Vector3, facing: Vector2, mph: float) -> void:
	if fl.fallen:
		fl.rig.stop_ragdoll()
		fl.fallen = false
	fl.restart()
	sticks._hovering = false
	sticks._hover_sinking = false
	sticks._hover_catch = false
	fl.position_ft = p
	facing = facing.normalized()
	fl.attitude = Basis(Vector3.UP, atan2(facing.x, facing.y))
	fl.velocity = Vector3(facing.x, 0.0, facing.y) * mph * MPH
	sticks._cruise_mph = mph


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
