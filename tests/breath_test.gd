extends Node
## Breath, glide and wingbeat-speed check (a quick tool, not part of the game),
## with the touch sticks: the breath button works however he's flying (tap =
## fireball, hold = flame while held), the glide button stops his flapping,
## and his beat speeds up with his speed. Times are game time. Writes
## res://tests/breath_report.txt, then closes.

const MPH := 1.46667
const STATES := ["Ready", "Inhaling", "Fireball", "Flame", "Cooldown"]

var lines: Array[String] = []
var game
var fl
var sticks
var breath


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/mobile.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	sticks.invert_pitch = false
	breath = game.breath
	# --- Breath, in several kinds of flying.
	var cases := [["flying level, no sticks", Vector2.ZERO, Vector2.ZERO], ["accelerating", Vector2.ZERO, Vector2(0, 1)], ["banking hard", Vector2(1, 0), Vector2.ZERO], ["braking", Vector2.ZERO, Vector2(0, -1)], ["climbing", Vector2(0, 1), Vector2.ZERO]]
	for c in cases:
		await _restart()
		await _hold(c[1], c[2], 0.5)
		var balls_before: int = _count_fireballs()
		sticks._breath.held = true
		await _hold(c[1], c[2], 0.1)
		sticks._breath.held = false
		await _hold(c[1], c[2], 0.1)
		var tap := "tap: %s, fireballs +%d" % [STATES[breath.state], _count_fireballs() - balls_before]
		await _hold(c[1], c[2], 1.0)
		sticks._breath.held = true
		var flame_at := -1.0
		var t := 0.0
		var flame_all_hold := true
		while t < 1.5:
			await _hold(c[1], c[2], 0.05)
			t += 0.05
			if breath.state == 3 and flame_at < 0.0:
				flame_at = t
			if t > 0.4 and breath.state != 3:
				flame_all_hold = false
		var during: String = STATES[breath.state]
		sticks._breath.held = false
		await _hold(c[1], c[2], 0.1)
		lines.append("BREATH while %s: %s; hold 1.5 s: flame from %.2f s, still flaming at 1.5 s: %s (%s), let go -> %s" % [c[0], tap, flame_at, str(flame_all_hold), during, STATES[breath.state]])
	# A long hold: the flame runs out at his lungs' worth.
	await _restart()
	await _wait(3.0)
	sticks._breath.held = true
	var t2 := 0.0
	while breath.state != 4 and t2 < 8.0:
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.05)
		t2 += 0.05
	sticks._breath.held = false
	lines.append("BREATH held 8 s: flame ran out after %.2f s (lungs: %.1f s x %.1f)" % [t2, breath.lung_capacity, breath.stream_per_inhale])
	# In a corkscrew.
	await _restart()
	await _wait(3.0)
	await _hold(Vector2(1, 0), Vector2(1, 0), 0.12)
	sticks._breath.held = true
	await _hold(Vector2.ZERO, Vector2.ZERO, 0.6)
	lines.append("BREATH held in a corkscrew (corkscrewing: %s): %s" % [str(fl.corkscrew_side != 0), STATES[breath.state]])
	sticks._breath.held = false
	await _wait(3.0)
	# --- Wingbeat speed: holding several speeds.
	for target in [50.0, 70.0, 90.0]:
		await _restart()
		var tt := 0.0
		while fl.velocity.length() / MPH < target and tt < 10.0:
			await _hold(Vector2.ZERO, Vector2(0, 1), 0.05)
			tt += 0.05
		await _hold(Vector2.ZERO, Vector2.ZERO, 3.0)
		var lo := 999.0
		var hi := 0.0
		var beat_sum := 0.0
		var push_sum := 0.0
		var n := 0
		var paused := 0
		for i in 80:
			await _hold(Vector2.ZERO, Vector2.ZERO, 0.05)
			var v: float = fl.velocity.length() / MPH
			lo = minf(lo, v)
			hi = maxf(hi, v)
			beat_sum += game.rig.flap_pressure
			push_sum += game.pen.pen_pressure
			n += 1
			if game.rig._stroke < 0.5:
				paused += 1
		lines.append("HOLDING ~%.0f mph for 4 s: %.1f to %.1f mph; beat (rig pressure) %.2f, push (accelerator) %.2f; wings stopped %d of %d checks" % [target, lo, hi, beat_sum / n, push_sum / n, paused, n])
	# --- The glide button.
	await _restart()
	var t3 := 0.0
	while fl.velocity.length() / MPH < 70.0 and t3 < 10.0:
		await _hold(Vector2.ZERO, Vector2(0, 1), 0.05)
		t3 += 0.05
	await _hold(Vector2.ZERO, Vector2.ZERO, 1.0)
	var v0: float = fl.velocity.length() / MPH
	var y0: float = fl.position_ft.y
	sticks._glide.held = true
	var stroke_lo := 1.0
	for i in 60:
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.05)
		stroke_lo = minf(stroke_lo, game.rig._stroke)
	var v1: float = fl.velocity.length() / MPH
	var line := "GLIDE held 3 s from %.1f mph: %.1f mph, height %+.0f ft, wings' beat down to %.2f (0 = stopped), rig pressure %.2f" % [v0, v1, fl.position_ft.y - y0, stroke_lo, game.rig.flap_pressure]
	sticks._glide.held = false
	await _hold(Vector2.ZERO, Vector2.ZERO, 0.2)
	var kept: float = fl.velocity.length() / MPH
	await _hold(Vector2.ZERO, Vector2.ZERO, 4.0)
	line += "; let go: kept %.1f, 4 s later %.1f mph" % [kept, fl.velocity.length() / MPH]
	lines.append(line)
	var f := FileAccess.open("res://tests/breath_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _count_fireballs() -> int:
	var n := 0
	for c in get_tree().current_scene.get_children():
		if c is DragonBreath.Fireball:
			n += 1
	for c in get_tree().root.get_children():
		if c is DragonBreath.Fireball:
			n += 1
	return n


func _hold(l: Vector2, r: Vector2, seconds: float) -> void:
	_set_sticks(l, r)
	await _wait(seconds)


func _restart() -> void:
	_set_sticks(Vector2.ZERO, Vector2.ZERO)
	# (Let the breath's cooldown from the last test finish first.)
	sticks._breath.held = false
	var w := 0.0
	while breath.state != 0 and w < 10.0:
		await _wait(0.1)
		w += 0.1
	sticks._roll_dir = 0
	sticks._cruise_mph = -1.0
	sticks._accel_was = 0
	sticks._mph_avg = -1.0
	sticks._cruise_trim = 0.0
	sticks._hovering = false
	sticks._hover_catch = false
	sticks._hover_sinking = false
	sticks._roll_armed = true
	sticks._level_left = 0.0
	sticks._breath.held = false
	sticks._glide.held = false
	fl.restart()
	await _wait(0.3)


func _set_sticks(l: Vector2, r: Vector2) -> void:
	sticks._left.value = l
	sticks._left.finger = 0 if l != Vector2.ZERO else -99
	sticks._right.value = r
	sticks._right.finger = 1 if r != Vector2.ZERO else -99


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
