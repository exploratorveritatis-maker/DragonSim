extends Node3D
## Boost Gates and Lift Arrows
## ---------------------------------------------------------------------------
## Placed boosts, on top of the wind (the wind stays as it is - the chaos
## that makes flying a challenge):
##
##   BOOST GATE - a see-through green panel. Fly through it: an instant push
##                of Boost Mph, the way you're flying.
##   LIFT ARROW - a green arrow pointing up. Touch it: you're carried Lift
##                Height Ft straight up in Lift Seconds (your speed and
##                heading are kept).
##
## Where they go comes from the land's "pads" list (see sky_test_land.gd and
## track_land.gd). A gate can be turned with "yaw_deg" (degrees, turning
## right from facing ahead), so it faces along a course that bends.
## Each fires once as you pass it, and can fire again after Rearm Seconds.
##
## Set land and flight (the scene does).
## ---------------------------------------------------------------------------

const FT := 0.3048

## How much a boost gate adds at once (mph).
@export_range(0.0, 150.0, 1.0) var boost_mph: float = 40.0
## How high a lift arrow carries you (feet) ...
@export_range(0.0, 500.0, 5.0) var lift_height_ft: float = 100.0
## ... and how quickly (seconds).
@export_range(0.05, 3.0, 0.05) var lift_seconds: float = 0.5
## How long before the same gate or arrow can fire again (seconds).
@export_range(0.0, 10.0, 0.1) var rearm_seconds: float = 1.5
## How far from an arrow's middle counts as touching it (feet).
@export_range(5.0, 100.0, 1.0) var arrow_touch_ft: float = 22.0
## Their colour (alpha = how see-through).
@export var pad_colour := Color(0.2, 1.0, 0.35, 0.35)

var land = null
var flight = null

## How many have fired (for tests).
var boosts_fired := 0
var lifts_fired := 0

var _last_ft := Vector3.INF
var _cool: PackedFloat32Array = []


func _ready() -> void:
	if land == null or not ("pads" in land):
		return
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = pad_colour
	var edge := mat.duplicate() as StandardMaterial3D
	edge.albedo_color = Color(pad_colour.r, pad_colour.g, pad_colour.b, 0.85)
	_cool.resize(land.pads.size())
	for pad in land.pads:
		var holder := Node3D.new()
		holder.position = Vector3(pad.at) * FT
		holder.rotation.y = deg_to_rad(float(pad.get("yaw_deg", 0.0)))
		land.add_child(holder)   # (in the land's own frame: x right, z ahead)
		if pad.kind == "boost":
			# The panel, facing along the wind (ahead), and a frame round it.
			var size: Vector2 = pad.size
			var panel := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = size * FT
			q.material = mat
			panel.mesh = q
			holder.add_child(panel)
			for side in 4:
				var bar := MeshInstance3D.new()
				var b := BoxMesh.new()
				var horizontal := side < 2
				b.size = (Vector3(size.x, 3.0, 3.0) if horizontal else Vector3(3.0, size.y, 3.0)) * FT
				b.material = edge
				bar.mesh = b
				var off := Vector3(0, (size.y * 0.5) * (1 if side == 0 else -1), 0) if horizontal else Vector3((size.x * 0.5) * (1 if side == 2 else -1), 0, 0)
				bar.position = off * FT
				holder.add_child(bar)
		else:
			# An arrow pointing up: a shaft and a head.
			var shaft := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 5.0 * FT
			c.bottom_radius = 5.0 * FT
			c.height = 30.0 * FT
			c.material = edge
			shaft.mesh = c
			shaft.position = Vector3(0, -8.0, 0) * FT
			holder.add_child(shaft)
			var head := MeshInstance3D.new()
			var h := CylinderMesh.new()
			h.top_radius = 0.0
			h.bottom_radius = 14.0 * FT
			h.height = 18.0 * FT
			h.material = edge
			head.mesh = h
			head.position = Vector3(0, 16.0, 0) * FT
			holder.add_child(head)
			var glow := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = arrow_touch_ft * FT
			sp.height = arrow_touch_ft * 2.0 * FT
			sp.material = mat
			glow.mesh = sp
			holder.add_child(glow)


func _process(delta: float) -> void:
	if land == null or flight == null or not ("pads" in land):
		return
	for i in _cool.size():
		_cool[i] = maxf(_cool[i] - delta, 0.0)
	var now: Vector3 = land.to_local_ft(flight.position_ft)
	if _last_ft == Vector3.INF or now.distance_to(_last_ft) > 300.0:
		_last_ft = now
		return
	var from := _last_ft
	_last_ft = now
	for i in land.pads.size():
		if _cool[i] > 0.0:
			continue
		var pad: Dictionary = land.pads[i]
		var at: Vector3 = pad.at
		if pad.kind == "boost":
			# Through the panel: crossed its plane this frame, inside its
			# rectangle. (Worked out in the gate's own frame, turned by its
			# yaw: z = the way it faces.)
			var turn := Basis(Vector3.UP, -deg_to_rad(float(pad.get("yaw_deg", 0.0))))
			var f0 := turn * (from - at)
			var f1 := turn * (now - at)
			var a := f0.z
			var b := f1.z
			if (a < 0.0) == (b < 0.0) or absf(b - a) < 0.0001:
				continue
			var t := a / (a - b)
			var hit := f0.lerp(f1, t)
			var size: Vector2 = pad.size
			if absf(hit.x) <= size.x * 0.5 and absf(hit.y) <= size.y * 0.5:
				flight.boost_speed(boost_mph)
				boosts_fired += 1
				_cool[i] = rearm_seconds
		else:
			# Touching the arrow: his path this frame came within reach.
			var seg := now - from
			var t2 := clampf((at - from).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
			if (from + seg * t2).distance_to(at) <= arrow_touch_ft:
				flight.lift_up(lift_height_ft, lift_seconds)
				lifts_fired += 1
				_cool[i] = rearm_seconds
