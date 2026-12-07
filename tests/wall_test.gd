extends Node
## Skimming a canyon wall rolled on his side (a quick tool). Writes
## res://tests/wall_report.txt.
## He's held rolled 80 degrees toward the wall (belly to it), flying along
## the canyon at 40 mph for 2 seconds, with his middle a set distance from
## the rock. Does he land on the wall, fall, or get hit - and by what?

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []


func _ready() -> void:
	var game = load("res://scenes/canyon_leg.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	var leg = game.world_terrain
	process_mode = Node.PROCESS_MODE_ALWAYS
	while leg._task >= 0:
		await get_tree().process_frame
	var fl = game.flight
	fl.keep_hit_log = true
	for gap in [4.0, 8.0, 14.0, 22.0]:
		for z0 in [320.0, 1400.0, 2700.0]:
			var ln: PackedFloat32Array = leg._line(z0)
			var y: float = ln[3] + 220.0
			# Out from the middle toward the wall on the leg's +x side (his
			# left, facing up the canyon) until his middle is "gap" from rock.
			var x: float = ln[0]
			while x < ln[0] + ln[2] + 60.0:
				var w: Vector2 = leg._to_world(x, z0)
				if leg.distance_ft(Vector3(w.x, y, w.y)) <= gap:
					break
				x += 1.0
			var start: Vector2 = leg._to_world(x, z0)
			var dir: Vector2 = leg._to_world(0.0, 1.0)
			if fl.fallen:
				fl.rig.stop_ragdoll()
				fl.fallen = false
			fl.restart()
			fl.hit_log.clear()
			var yaw := Basis(Vector3.UP, atan2(dir.x, dir.y))
			# (Lean left 80 degrees: his left wing down, his belly to the wall.)
			var roll := Basis(Vector3(0, 0, 1), deg_to_rad(80.0))
			fl.position_ft = Vector3(start.x, y, start.y)
			var landed := false
			var t := 0.0
			while t < 2.0 and not fl.fallen:
				fl.attitude = yaw * roll
				fl.velocity = Vector3(dir.x, 0.0, dir.y) * 40.0 * MPH
				await get_tree().process_frame
				t += minf(get_process_delta_time(), 0.05)
				landed = landed or fl.on_ground
			var parts := {}
			for h in fl.hit_log:
				parts[h.part] = int(parts.get(h.part, 0)) + 1
			lines.append("%.0f ft from the rock, %.0f ft along (lean %.0f): %s%s; hits %s" % [gap, z0, fl.lean_deg, "FELL (%s)" % fl.fall_cause if fl.fallen else "still flying", ", LANDED on the wall" if landed else "", str(parts) if not parts.is_empty() else "none"])
	var file := FileAccess.open("res://tests/wall_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()
