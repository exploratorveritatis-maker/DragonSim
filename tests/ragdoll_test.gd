extends Node3D
## Ragdoll test (tests/ragdoll_test.tscn)
## ---------------------------------------------------------------------------
## Runs in real time (the physics engine needs real frames, so this can't live
## in the step-by-step self-test). The dragon stands on a 30 ft high plateau,
## runs off its edge without taking off, falls limp, lies still, and then
## "presses" to get up. Every quarter second it writes what happened to
## res://tests/ragdoll_report.txt, then quits.
## ---------------------------------------------------------------------------

const PenControlsScript := preload("res://scripts/pen_controls.gd")
const FlightScript := preload("res://scripts/flight.gd")

const PLATEAU_FT := 30.0    # height of the plateau he runs off
const EDGE_FT := 80.0       # how far ahead of his start the edge is

var rig: DragonRig
var pen
var flight
var lines: Array[String] = []
var clock := 0.0
var log_timer := 0.0
var phase := "setup"
var fell_at := -1.0
var settled_at := -1.0
var start := Vector3.ZERO
var fwd := Vector3.FORWARD


## Stand-in for the terrain: a plateau PLATEAU_FT high up to the edge, flat
## ground (0 ft) beyond. Same functions flight.gd asks the real terrain.
class Plateau extends RefCounted:
	var start := Vector3.ZERO
	var fwd := Vector3.FORWARD
	func has_terrain() -> bool:
		return true
	func height_ft_at(p: Vector3) -> float:
		return PLATEAU_FT if (Vector3(p.x, 0.0, p.z) - Vector3(start.x, 0.0, start.z)).dot(fwd) < EDGE_FT else 0.0
	func height_m_at(p: Vector3) -> float:
		return height_ft_at(p / 0.3048) * 0.3048
	func normal_at(_p: Vector3) -> Vector3:
		return Vector3.UP


func _ready() -> void:
	rig = DragonRig.new()
	add_child(rig)
	pen = PenControlsScript.new()
	pen.rig = rig
	add_child(pen)
	flight = FlightScript.new()
	flight.rig = rig
	flight.pen = pen
	add_child(flight)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(30, 20, 30)
	await get_tree().process_frame
	await get_tree().process_frame
	pen.begin()
	flight.begin()
	pen.flight_active = true
	fwd = flight._fwd_flat
	start = flight._pivot0 / 0.3048
	var plateau := Plateau.new()
	plateau.start = start
	plateau.fwd = fwd
	flight.terrain = plateau
	# The physics world: the plateau as a box, and the ground below.
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_shape)
	add_child(floor_body)
	var box_body := StaticBody3D.new()
	var box_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1000.0, PLATEAU_FT, 1000.0) * 0.3048
	box_shape.shape = box
	box_body.add_child(box_shape)
	add_child(box_body)
	# Box: its far face is the edge (EDGE_FT ahead of the start).
	var center_ft := Vector3(start.x, PLATEAU_FT * 0.5, start.z) + fwd * (EDGE_FT - 500.0)
	box_body.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), center_ft * 0.3048)
	# Standing on the plateau.
	flight.restart()
	flight.position_ft = Vector3(start.x, PLATEAU_FT + flight.hips_above_ground_ft, start.z)
	flight.velocity = Vector3.ZERO
	flight.attitude = Basis.IDENTITY
	flight.on_ground = true
	flight._ground_face = 0.0
	flight._takeoff_ready = false
	flight._since_launch = 99.0
	lines.append("RAGDOLL TEST: plateau %d ft high, edge %d ft ahead. [time phase speed height-above-plateau-base on_ground fallen settled hips(ft)]" % [int(PLATEAU_FT), int(EDGE_FT)])
	phase = "run"


func _process(delta: float) -> void:
	if phase == "setup":
		return
	clock += delta
	if phase == "run":
		# Run full speed toward the edge, never pressing.
		pen.pen_touching = true
		pen.pen_pressure = 0.001
		pen.pen_slide = Vector2(0, 1)
		pen.pen_tilt = Vector2.ZERO
		if flight.fallen:
			phase = "fallen"
			fell_at = clock
		elif clock > 12.0:
			phase = "done"
			lines.append("  never fell off")
	elif phase == "fallen":
		pen.pen_slide = Vector2.ZERO
		pen.pen_pressure = 0.001
		if rig.ragdoll_settled() and settled_at < 0.0:
			settled_at = clock
		if settled_at > 0.0 and clock > settled_at + 0.5:
			phase = "getting up"
			pen.pen_pressure = 0.3   # press to get up
		elif clock > fell_at + 15.0:
			phase = "done"
			lines.append("  never settled")
	elif phase == "getting up":
		if not flight.fallen and clock > settled_at + 3.0:
			pen.pen_pressure = 0.001
			phase = "done"
	log_timer += delta
	if log_timer >= 0.25 or phase == "done":
		log_timer = 0.0
		var hips: Vector3 = rig.ragdoll_hips_world() / 0.3048 if rig.ragdolling else flight.position_ft
		lines.append("  [%.2f %s %dmph y%.1f %s %s %s hips(%d,%d,%d)]" % [clock, phase, int(flight.velocity.length() / 1.46667), flight.position_ft.y, "G" if flight.on_ground else "-", "FALLEN" if flight.fallen else "-", "SETTLED" if rig.ragdoll_settled() else "-", int(hips.x - start.x), int(hips.y), int(hips.z - start.z)])
	if phase == "done":
		lines.append("fell at %.2f s, settled at %.2f s, up again: %s" % [fell_at, settled_at, not flight.fallen])
		var f := FileAccess.open("res://tests/ragdoll_report.txt", FileAccess.WRITE)
		f.store_string("\n".join(lines))
		f.close()
		get_tree().quit()
