extends Control
## Targeting
## ---------------------------------------------------------------------------
## Draws the crosshair and handles the automatic lock-on.
##
## CROSSHAIR: shows where his breath is aimed - the point straight out from
## his mouth, "Aim distance" ahead. It moves with his head.
##
## LOCK-ON: every frame, of the targets that are on screen and within
## "Lock range", the one closest to the crosshair (on screen) gets the lock.
## The crosshair is not moved; the locked target gets a lock marker instead,
## and fireballs home in on it. The lock lets go when the target leaves the
## screen or goes out of range.
##
## A target is anything in the "lock_targets" group (add other dragons to it
## when they exist).
## ---------------------------------------------------------------------------

var rig: DragonRig
var breath: DragonBreath

## The target currently locked (or null). Read-only for other scripts.
var locked: Node3D = null

@export_group("Crosshair and lock-on")
## How far ahead of his mouth the crosshair's aim point is, in feet.
@export_range(50.0, 3000.0, 10.0) var aim_distance_ft: float = 400.0
## Targets farther away than this can't be locked, in feet.
@export_range(100.0, 10000.0, 50.0) var lock_range_ft: float = 1500.0
## How far inside the screen's edge a target must be to count as on screen,
## in pixels (so a target half off the edge doesn't keep the lock).
@export_range(0.0, 200.0, 5.0) var screen_edge_margin: float = 10.0

var _aim_screen := Vector2.ZERO
var _aim_visible := false
var _lock_screen := Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if rig == null or cam == null or rig.skeleton == null:
		return
	# Crosshair: the point straight out from his mouth.
	var mouth := rig.get_mouth_transform()
	var aim_point := mouth.origin + (-mouth.basis.z) * aim_distance_ft * 0.3048
	_aim_visible = not cam.is_position_behind(aim_point)
	if _aim_visible:
		_aim_screen = cam.unproject_position(aim_point)
	# Lock-on: the closest on-screen, in-range target to the crosshair.
	var view := Rect2(Vector2.ZERO, get_viewport_rect().size).grow(-screen_edge_margin)
	var best: Node3D = null
	var best_d := INF
	for t in get_tree().get_nodes_in_group("lock_targets"):
		var n := t as Node3D
		if n == null or not n.is_visible_in_tree():
			continue
		if n.global_position.distance_to(mouth.origin) > lock_range_ft * 0.3048:
			continue
		if cam.is_position_behind(n.global_position):
			continue
		var sp := cam.unproject_position(n.global_position)
		if not view.has_point(sp):
			continue
		var d := sp.distance_to(_aim_screen) if _aim_visible else sp.distance_to(view.get_center())
		if d < best_d:
			best_d = d
			best = n
			_lock_screen = sp
	locked = best
	if breath:
		breath.lock_target = locked
	queue_redraw()


func _draw() -> void:
	var col := Color(1, 1, 1, 0.85)
	if _aim_visible:
		var c := _aim_screen
		draw_arc(c, 14.0, 0.0, TAU, 32, col, 2.0)
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(c + d * 18.0, c + d * 30.0, col, 2.0)
	if locked:
		# Lock marker: four red corner brackets around the target.
		var lc := _lock_screen
		var r := 26.0
		var red := Color(1.0, 0.25, 0.2, 0.95)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var corner := lc + Vector2(sx, sy) * r
				draw_line(corner, corner - Vector2(sx, 0) * 10.0, red, 3.0)
				draw_line(corner, corner - Vector2(0, sy) * 10.0, red, 3.0)
		draw_string(get_theme_default_font(), lc + Vector2(-r, r + 16.0), "LOCK", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, red)
