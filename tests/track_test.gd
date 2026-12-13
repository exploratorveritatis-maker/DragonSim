extends Node
## Track 1 check (a quick tool): loads the track scene and checks the start
## (standing on the mesa, running off the edge launches him), every ring and
## gate is clear of the rock, each ring counts when flown through, the
## finish stops the clock and saves a best, and a crash puts him back at his
## last ring. Writes res://tests/track_report.txt.

const MPH := 1.46667
var lines: Array[String] = []


func _say(t: String) -> void:
	lines.append(t)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


func _ready() -> void:
	var clock0 := Time.get_ticks_msec()
	var game = load("res://scenes/track_1.tscn").instantiate()
	add_child(game)
	var solver = game.air_solver
	while not solver.done:
		await get_tree().process_frame
	_say("air solved in %.1f s" % ((Time.get_ticks_msec() - clock0) / 1000.0))
	while game.race == null:
		await get_tree().process_frame
	var land = game.world_terrain
	var fl = game.flight
	var race = game.race
	await _wait(0.5)
	_say("course length %.0f ft (a minute at %.0f mph)" % [land.course_length_ft(), land.course_length_ft() / 60.0 / MPH])
	# Clear of the rock?
	for i in land.checkpoints.size():
		var c: Dictionary = land.checkpoints[i]
		var w: Vector3 = land.to_world_dir(Vector3(c.at.x, 0, c.at.z)) + Vector3(0, c.at.y, 0)
		_say("ring %s: %.0f ft from rock (radius %.0f), facing %s" % [c.name, land.distance_ft(w), c.radius, str(land.checkpoint_facing(i))])
	for p in land.pads:
		var w2: Vector3 = land.to_world_dir(Vector3(p.at.x, 0, p.at.z)) + Vector3(0, p.at.y, 0)
		_say("%s at %s: %.0f ft from rock" % [p.kind, str(p.at), land.distance_ft(w2)])
	# The start.
	var local: Vector3 = land.to_local_ft(fl.position_ft)
	_say("start: on ground %s, feet at %.0f ft (ground %.0f), ahead %.0f, state %d, clock %.2f" % [fl.on_ground, fl.position_ft.y - fl.hips_above_ground_ft, fl.ground_here_ft, local.z, race.state, race.time])
	# Run off the edge: hold the right stick up (run), as a thumb would,
	# from where he stands, and watch every frame.
	var stick = game.sticks._right
	stick.finger = 5
	stick.value = Vector2(0, 1)
	var row := "run off the edge (every frame):"
	var t0 := 0.0
	while t0 < 9.0:
		await get_tree().process_frame
		t0 += get_process_delta_time()
		local = land.to_local_ft(fl.position_ft)
		if local.z > 30.0 or int(t0 * 10) % 10 == 0:
			row += "\n  %.2fs ahead %.1f h %.1f ground %.0f on_ground %s fallen %s %.0f mph since_launch %.2f" % [t0, local.z, fl.position_ft.y, fl.ground_here_ft, fl.on_ground, fl.fallen, fl.velocity.length() / MPH, fl._since_launch]
		if local.z > 50.0 and fl.position_ft.y < 560.0:
			break
	stick.let_go()
	_say(row)
	_say("state after moving %d, clock %.2f" % [race.state, race.time])
	# Each ring: put him 200 ft before it, flying through it.
	for i in land.checkpoints.size():
		var c: Dictionary = land.checkpoints[i]
		var f: Vector3 = land.checkpoint_facing(i)
		var before: Vector3 = Vector3(c.at) - f * 200.0
		var w3: Vector3 = land.to_world_dir(Vector3(before.x, 0, before.z)) + Vector3(0, before.y, 0)
		var n0: int = race.next_ring
		fl.fly_from(w3, land.to_world_dir(f), 100.0)
		var t := 0.0
		while t < 5.0 and race.next_ring == n0:
			await get_tree().process_frame
			t += get_process_delta_time()
			# (Held level and on line, as a pilot would steer.)
			fl.attitude = Basis(Vector3.UP, fl.attitude.get_euler().y)
		_say("ring %s: passed %s after %.1f s, next %d, clock %.2f, note '%s'" % [c.name, race.next_ring > n0, t, race.next_ring, race.time, race._note_label.text.replace("\n", " / ")])
		if i == 1:
			# A crash after ring 2: back to ring 2?
			fl._fall()
			await _wait(race.respawn_seconds + 0.5)
			var l2: Vector3 = land.to_local_ft(fl.position_ft)
			_say("crash after ring 2: fallen %s, now at %s, %.0f mph, note '%s'" % [fl.fallen, str(l2.round()), fl.velocity.length() / MPH, race._note_label.text])
	_say("state %d (2 = finished), best %.2f, splits %s" % [race.state, race.best_time, str(race.best_splits)])
	# Restart.
	game.restart_run()
	await _wait(0.5)
	_say("after restart: state %d, clock %.2f, next %d, on ground %s, height %.0f" % [race.state, race.time, race.next_ring, fl.on_ground, fl.position_ft.y])
	# (Don't leave this test's made-up best time behind.)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(race._save_path))
	var file := FileAccess.open("res://tests/track_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()
