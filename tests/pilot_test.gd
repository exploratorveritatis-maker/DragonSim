extends Node
## Flying the canyon leg with the touch sticks (a quick tool). Writes
## res://tests/pilot_report.txt.
##
## 1. A ROUTE: the canyon below the rim is cut into 15 ft cubes; a way from
##    the start to the dead end is found that stays at least Route Clear Ft
##    from the rock, then each point on it is nudged toward the middle of
##    the open space around it.
## 2. A PILOT that only moves the sticks, the way a player's thumbs would:
##    the left stick to turn and to pitch (aiming at a point a little way
##    ahead on the route), the right stick to hold a speed (accelerator up,
##    brake down). It never touches the flight itself.
## 3. A REPORT: how far up the canyon he got, how close he came to the rock,
##    how often his body parts hit it, and where and why it ended.

const FT := 0.3048
const MPH := 1.46667
const STEP := 15.0

## The pilot's speed (mph).
@export var target_mph := 40.0
## The route stays at least this far from rock (feet).
@export var route_clear_ft := 16.0
## How far ahead on the route the pilot aims, in seconds of flight.
@export var lookahead_s := 0.7
## How hard the sticks are pushed for each degree off (full push at this many
## degrees): turning, and nose up or down.
@export var turn_full_deg := 15.0
@export var pitch_full_deg := 15.0

var lines: Array[String] = []
var game
var fl
var sticks
var leg
var route: Array[Vector3] = []   # world feet
var route_along: PackedFloat32Array = PackedFloat32Array()  # distance along the route at each point


func _ready() -> void:
	game = load("res://scenes/canyon_leg.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	leg = game.world_terrain
	process_mode = Node.PROCESS_MODE_ALWAYS
	while leg._task >= 0:
		await get_tree().process_frame
	fl = game.flight
	sticks = game.sticks
	_plan_route()
	if route.is_empty():
		_note("No route found at %.0f ft from rock." % route_clear_ft)
		get_tree().quit()
		return
	_note("Route: %d points, %.0f ft long." % [route.size(), route_along[route_along.size() - 1]])
	var shape := "Route shape (ft up the canyon: height, room):"
	for n in range(0, route.size(), 4):
		var l: Vector2 = leg._to_leg(route[n].x, route[n].z)
		shape += " %.0f: %.0f, %.0f |" % [l.y, route[n].y, leg.distance_ft(route[n])]
	_note(shape)
	await _calibrate()
	# await _turning()   (measured before)
	# Start at the route's beginning, heading along it.
	var a: Vector3 = route[0]
	var b: Vector3 = route[mini(6, route.size() - 1)]
	if fl.fallen:
		fl.rig.stop_ragdoll()
		fl.fallen = false
	fl.restart()
	fl.position_ft = a
	var flat := Vector2(b.x - a.x, b.z - a.z).normalized()
	fl.attitude = Basis(Vector3.UP, atan2(flat.x, flat.y))
	fl.velocity = Vector3(flat.x, 0.0, flat.y) * target_mph * MPH
	sticks._cruise_mph = target_mph
	sticks._hovering = false
	fl.keep_hit_log = true
	await _fly()
	var row := "Hits (part, ft/s into the rock, how deep, the surface facing up 1 / sideways 0, his speed):"
	for h in fl.hit_log.slice(0, 14):
		var lp: Vector2 = leg._to_leg(h.at.x, h.at.z)
		row += "\n  %s %.0f ft/s, %.2f ft deep, facing %.2f, %.0f mph, rock check there %.1f ft; at %.0f ft up, %.0f ft along, %.0f ft across; %s" % [h.part, h.fps, h.depth, h.facing_up, h.mph, leg.distance_ft(h.at), h.at.y, lp.y, lp.x, h.what]
	_note(row)
	var file := FileAccess.open("res://tests/pilot_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _note(line: String) -> void:
	lines.append(line)
	print(line)
	var file := FileAccess.open("res://tests/pilot_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()


## The route (see the notes at the top).
func _plan_route() -> void:
	var L: float = leg.leg_length_ft
	var y0 := 160.0
	var y1: float = leg.rim_ft - 20.0
	var nz := int(L / STEP) + 1
	var ny := int((y1 - y0) / STEP) + 1
	var nx := 50
	var clear := PackedFloat32Array()
	clear.resize(nx * ny * nz)
	var spots := PackedVector3Array()
	spots.resize(nx * ny * nz)
	for iz in nz:
		var z := iz * STEP
		var ln: PackedFloat32Array = leg._line(z)
		for iy in ny:
			var y := y0 + iy * STEP
			for ix in nx:
				var x: float = ln[0] + (ix - nx / 2.0) * STEP
				var i := (iz * ny + iy) * nx + ix
				spots[i] = Vector3(x, y, z)
				if absf(x - ln[0]) > ln[2] + 30.0 or y < ln[3] + 10.0:
					clear[i] = -1.0
				else:
					clear[i] = leg._sdf(x, y, z)
	# Breadth-first from the start (a few cubes in), keeping where each came from.
	var from := PackedInt32Array()
	from.resize(clear.size())
	from.fill(-2)
	var todo := PackedInt32Array()
	for iy in ny:
		for ix in nx:
			var i := (2 * ny + iy) * nx + ix
			if clear[i] >= route_clear_ft:
				from[i] = -1
				todo.append(i)
	var head := 0
	var goal := -1
	# (Prefer more room: each round, the roomiest neighbours go first.)
	while head < todo.size():
		var i := todo[head]
		head += 1
		var ix := i % nx
		var iy := (i / nx) % ny
		var iz := i / (nx * ny)
		if iz >= nz - 3:
			goal = i
			break
		for d in [[0, 0, 1], [1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, -1]]:
			var jx: int = ix + d[0]
			var jy: int = iy + d[1]
			var jz: int = iz + d[2]
			if jx < 0 or jy < 0 or jz < 0 or jx >= nx or jy >= ny or jz >= nz:
				continue
			var j := (jz * ny + jy) * nx + jx
			if from[j] == -2 and clear[j] >= route_clear_ft:
				from[j] = i
				todo.append(j)
	if goal < 0:
		return
	var back: Array[int] = []
	var k := goal
	while k >= 0:
		back.append(k)
		k = from[k]
	back.reverse()
	# Every few cubes, nudged toward the most open space round it (leg
	# space), then turned into world feet.
	var pts: Array[Vector3] = []
	for n in range(0, back.size(), 3):
		var p: Vector3 = spots[back[n]]
		for _step in 6:
			var e := 3.0
			var g := Vector3(
				leg._sdf(p.x + e, p.y, p.z) - leg._sdf(p.x - e, p.y, p.z),
				leg._sdf(p.x, p.y + e, p.z) - leg._sdf(p.x, p.y - e, p.z),
				0.0)
			if g.length() < 0.001:
				break
			var room: float = leg._sdf(p.x, p.y, p.z)
			if room > 45.0:
				break
			p += g.normalized() * 4.0
		pts.append(p)
	# Smoothed a little (each point averaged with its neighbours).
	for _pass in 2:
		var sm: Array[Vector3] = pts.duplicate()
		for n in range(1, pts.size() - 1):
			sm[n] = pts[n - 1] * 0.25 + pts[n] * 0.5 + pts[n + 1] * 0.25
		pts = sm
	var run := 0.0
	for n in pts.size():
		var p: Vector3 = pts[n]
		var w: Vector2 = leg._to_world(p.x, p.z)
		var pw := Vector3(w.x, p.y, w.y)
		if n > 0:
			run += pw.distance_to(route[n - 1])
		route.append(pw)
		route_along.append(run)


## Which way each stick turns him (found by trying it, high over the
## plateau): +1 if the stick's right / up does what the pilot expects.
var turn_sign := 1.0
var pitch_sign := 1.0


func _calibrate() -> void:
	for which in 2:
		if fl.fallen:
			fl.rig.stop_ragdoll()
			fl.fallen = false
		fl.restart()
		fl.position_ft = Vector3(0.0, leg.rim_ft + 1500.0, 0.0)
		fl.velocity = Vector3(0.0, 0.0, 1.0) * target_mph * MPH
		fl.attitude = Basis.IDENTITY
		sticks._cruise_mph = target_mph
		sticks._hovering = false
		await _wait(0.5)
		var v0: Vector3 = fl.velocity
		var t := 0.0
		while t < 1.2:
			sticks._left.finger = 0
			sticks._left.value = Vector2(0.6, 0.0) if which == 0 else Vector2(0.0, -0.6 if sticks.invert_pitch else 0.6)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
		sticks._left.let_go()
		var v1: Vector3 = fl.velocity
		if which == 0:
			var cross := v0.x * v1.z - v0.z * v1.x   # positive = turned right (see _steer)
			turn_sign = 1.0 if cross > 0.0 else -1.0
			_note("Calibration: left stick right turned him %s (%.0f deg)." % ["right" if cross > 0.0 else "left", rad_to_deg(Vector2(v0.x, v0.z).angle_to(Vector2(v1.x, v1.z)))])
		else:
			pitch_sign = 1.0 if v1.y > v0.y else -1.0
			_note("Calibration: nose-up stick made him %s (%+.0f ft/s)." % ["climb" if v1.y > v0.y else "dive", v1.y - v0.y])


## How tightly he can turn with the controls there are: full left stick
## right (turning), at a few speeds, and with the brake and the right stick
## to the side as well (the flared, sharper turn). Measured once the turn
## has settled: degrees per second, and the circle's radius.
func _turning() -> void:
	for case in [[40.0, false], [25.0, false], [40.0, true], [60.0, false]]:
		if fl.fallen:
			fl.rig.stop_ragdoll()
			fl.fallen = false
		fl.restart()
		fl.position_ft = Vector3(0.0, leg.rim_ft + 1500.0, 0.0)
		fl.velocity = Vector3(0.0, 0.0, 1.0) * float(case[0]) * MPH
		fl.attitude = Basis.IDENTITY
		sticks._cruise_mph = case[0]
		sticks._hovering = false
		var t := 0.0
		var h0 := 0.0
		var t0 := 0.0
		var lost := 0.0
		var y0: float = fl.position_ft.y
		var speeds := 0.0
		var n := 0
		while t < 5.0 and not fl.fallen:
			sticks._left.finger = 0
			sticks._left.value = Vector2(turn_sign, 0.0)
			sticks._right.finger = 1
			sticks._right.value = Vector2(turn_sign, -0.6) if case[1] else Vector2.ZERO
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if t > 2.5 and t0 == 0.0:
				t0 = t
				h0 = atan2(fl.velocity.x, fl.velocity.z)
			if t0 > 0.0:
				speeds += Vector2(fl.velocity.x, fl.velocity.z).length()
				n += 1
		var turned := absf(wrapf(atan2(fl.velocity.x, fl.velocity.z) - h0, -PI, PI))
		var rate := rad_to_deg(turned) / maxf(t - t0, 0.01)
		var v := speeds / maxi(n, 1)
		lost = y0 - fl.position_ft.y
		_note("Turning%s from %.0f mph: %.0f deg/s settled, at %.0f mph = a circle %.0f ft across; lost %.0f ft of height in 5 s." % [" with the brake and the right stick" if case[1] else "", case[0], rate, v / MPH, 2.0 * v / maxf(deg_to_rad(rate), 0.001), lost])
		sticks._left.let_go()
		sticks._right.let_go()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)


## Flies the route with the sticks until he reaches the end, falls, or time
## runs out.
func _fly() -> void:
	var t := 0.0
	var log_t := 0.0
	var hits0: int = fl.hit_count
	var closest := INF
	var closest_at := 0.0
	var best_along := 0.0
	var near_i := 0
	var off_route_most := 0.0
	var last_fps_t := Time.get_ticks_usec()
	var frames := 0
	while t < 240.0:
		await get_tree().process_frame
		frames += 1
		var dt: float = minf(get_process_delta_time(), 0.05)
		t += dt
		if fl.fallen:
			var l: Vector2 = leg._to_leg(fl.position_ft.x, fl.position_ft.z)
			_note("CRASHED after %.1f s, %.0f ft up the canyon (of %.0f): %s at %.0f ft/s into the rock; %d hits before it; closest he came to rock before: %.1f ft (%.0f ft along)." % [t, l.y, leg.leg_length_ft, fl.last_hit_part, fl.last_hit_fps, fl.hit_count - hits0, closest, closest_at])
			_gap_at(fl.position_ft)
			return
		# Where he is on the route: the nearest point, searching ahead of the
		# last one.
		var best := INF
		for n in range(maxi(near_i - 3, 0), mini(near_i + 40, route.size())):
			var d: float = fl.position_ft.distance_to(route[n])
			if d < best:
				best = d
				near_i = n
		if best > 50.0:
			# (Lost track: look along the whole route.)
			for n2 in route.size():
				var d2: float = fl.position_ft.distance_to(route[n2])
				if d2 < best:
					best = d2
					near_i = n2
		off_route_most = maxf(off_route_most, best)
		var along := route_along[near_i]
		best_along = maxf(best_along, along)
		var room: float = leg.distance_ft(fl.position_ft)
		var lz: float = leg._to_leg(fl.position_ft.x, fl.position_ft.z).y
		if room < closest:
			closest = room
			closest_at = lz
		if near_i >= route.size() - 2:
			_note("REACHED THE END in %.1f s (%.0f ft of route; average %.0f mph). Closest to rock: %.1f ft (%.0f ft along); %d body-part hits; furthest off the route: %.0f ft." % [t, along, along / t / MPH, closest, closest_at, fl.hit_count - hits0, off_route_most])
			return
		_steer(along)
		log_t += dt
		if log_t >= 3.0:
			log_t = 0.0
			var secs := (Time.get_ticks_usec() - last_fps_t) / 1e6
			_note("  %.0f s: %.0f ft up the canyon, %.0f mph, %.0f ft off the route, %.0f ft from rock, %d hits so far%s   (%.0f frames per second)" % [t, lz, fl.velocity.length() / MPH, best, room, fl.hit_count - hits0, (" (last: %s)" % fl.last_hit_part) if fl.hit_count > hits0 else "", frames / secs])
			frames = 0
			last_fps_t = Time.get_ticks_usec()
	_note("TIME UP after %.0f s: got %.0f ft along the route." % [t, best_along])


## The thumbs: aim at a point a little ahead on the route.
func _steer(along: float) -> void:
	var speed: float = fl.velocity.length()
	var aim_along := along + maxf(speed * lookahead_s, 40.0)
	var n := 0
	while n < route.size() - 1 and route_along[n] < aim_along:
		n += 1
	var aim: Vector3 = route[n]
	var to: Vector3 = aim - fl.position_ft
	var v: Vector3 = fl.velocity
	# Turning: how far the aim point is to his right (+) or left (-) of
	# where he's going, flat.
	var v2 := Vector2(v.x, v.z)
	var t2 := Vector2(to.x, to.z)
	var turn := 0.0
	if v2.length() > 1.0 and t2.length() > 1.0:
		# (Facing +z, his right is -x; this is positive when the aim point
		# is to his right.)
		var cross := v.x * to.z - v.z * to.x
		turn = rad_to_deg(atan2(cross, v2.dot(t2)))
	# Climbing: the aim point's angle up or down against his path's.
	var want_climb := rad_to_deg(atan2(to.y, maxf(t2.length(), 1.0)))
	var climb := rad_to_deg(asin(clampf(v.y / maxf(speed, 1.0), -1.0, 1.0)))
	var nose_up := clampf((want_climb - climb) / pitch_full_deg, -1.0, 1.0)
	sticks._left.finger = 0
	nose_up *= pitch_sign
	sticks._left.value = Vector2(clampf(turn_sign * turn / turn_full_deg, -1.0, 1.0), -nose_up if sticks.invert_pitch else nose_up)
	# Speed: the accelerator below the pilot's speed, the brake well above it.
	var mph := speed / MPH
	var ry := 0.0
	if mph < target_mph - 3.0:
		ry = clampf((target_mph - mph) / 10.0, 0.15, 1.0)
	elif mph > target_mph + 8.0:
		ry = -clampf((mph - target_mph) / 20.0, 0.2, 0.8)
	sticks._right.finger = 1
	sticks._right.value = Vector2(0.0, ry)


## How much room there is round where he crashed.
func _gap_at(p: Vector3) -> void:
	var l: Vector2 = leg._to_leg(p.x, p.z)
	var ln: PackedFloat32Array = leg._line(l.y)
	_note("  there: the canyon is %.0f ft wide; he was %.0f ft up (floor %.0f, rim %.0f)." % [ln[2] * 2.0, p.y, ln[3], ln[4]])
