extends "res://scripts/sky_test_land.gd"
## Track 1 (a one-minute race, one lane)
## ---------------------------------------------------------------------------
## A race course in open sky over flat ground, built the same way as the Sky
## Test (simple rock shapes, with the air worked out from the rock by the air
## solver; see sky_test_land.gd and air_solver.gd), plus the race: a start,
## numbered checkpoint rings and a finish (race.gd runs the clock).
##
## THE COURSE, in order (distances in feet from the start: "ahead" along the
## way he starts out facing, which is also the way the wind blows; "right"
## across):
##
##   START       - standing on top of a 600 ft mesa (flat-topped cliff).
##                 Run off its front edge (or take off) and dive.
##   1  DIVE     - ring 1 is low, near the ground, 950 ft out: dive hard.
##   2  SLALOM   - three spires, left, right, left, each with a boost gate
##                 beside it: weave through them to ring 2.
##   3  THE WALL - a 450 ft wall across the course. Ring 3 is behind it.
##                 Through the narrow notch (a dare, with a boost in it) or
##                 round its right end (wide and safe, with its own boost).
##   4  ISLAND   - two lift arrows carry you up to ring 4, just over the top
##                 of a floating island. Dive off its far side.
##   5  MOUNTAIN - a boost gate on the way down, then ring 5 round the
##                 mountain's left side.
##   FINISH      - weave through a short spire corridor (two boosts) to the
##                 finish ring.
##
## About 7,700 ft of flying in all: a minute at about 90 mph over the ground.
##
## TO CHANGE THE COURSE, edit the three lists in _plan() below: "shapes" (the
## rock), "pads" (boost gates and lift arrows) and "checkpoints" (the rings,
## in the order they're flown; the last one is the finish). Points are local
## feet: Vector3(right, up, ahead). If you move things past the edges of
## air_box(), make the box bigger too, or the air there won't be solved.
## ---------------------------------------------------------------------------

## The race's rings, in order (the last is the finish). Each:
##   {at: the ring's middle (local feet), radius: feet, name: shown on it}
## Each ring faces along the course (from the ring before it toward the one
## after it), unless it has its own "yaw_deg".
var checkpoints: Array = []

## Where he stands at the start (local feet; the top of the start mesa).
## (He always starts at the scene's origin, so the course is laid out round
## that: the start is 0, 0.)
var start_ft := Vector3(0, 600, 0)


func _plan() -> void:
	shapes = [
		# START MESA: flat top 600 ft up, front edge 50 ft ahead of him.
		{"kind": "box", "center": Vector3(0, 300, -200), "half": Vector3(220, 300, 250), "yaw_deg": 0.0},
		# SLALOM: three spires, left, right, left.
		{"kind": "cone", "base": Vector3(-110, 0, 1350), "height": 460.0, "r_bottom": 60.0, "r_top": 40.0},
		{"kind": "cone", "base": Vector3(130, 0, 1750), "height": 460.0, "r_bottom": 60.0, "r_top": 40.0},
		{"kind": "cone", "base": Vector3(-110, 0, 2150), "height": 460.0, "r_bottom": 60.0, "r_top": 40.0},
		# THE WALL: 450 ft tall, from 1,200 ft left to 200 ft right, with a
		# 70 ft notch through it 345 ft left (two walls with a gap).
		{"kind": "box", "center": Vector3(-790, 225, 3050), "half": Vector3(410, 225, 50), "yaw_deg": 0.0},
		{"kind": "box", "center": Vector3(-55, 225, 3050), "half": Vector3(255, 225, 50), "yaw_deg": 0.0},
		# FLOATING ISLAND: top 530 ft up, bottom 410 ft.
		{"kind": "ellipsoid", "center": Vector3(-250, 470, 4500), "radii": Vector3(320, 60, 260)},
		# MOUNTAIN, right of the course.
		{"kind": "cone", "base": Vector3(350, 0, 5700), "height": 820.0, "r_bottom": 600.0, "r_top": 60.0},
		# FINISH CORRIDOR: four spires, two each side.
		{"kind": "cone", "base": Vector3(-600, 0, 6300), "height": 400.0, "r_bottom": 50.0, "r_top": 32.0},
		{"kind": "cone", "base": Vector3(-250, 0, 6450), "height": 400.0, "r_bottom": 50.0, "r_top": 32.0},
		{"kind": "cone", "base": Vector3(-550, 0, 6750), "height": 400.0, "r_bottom": 50.0, "r_top": 32.0},
		{"kind": "cone", "base": Vector3(-200, 0, 6900), "height": 400.0, "r_bottom": 50.0, "r_top": 32.0},
	]
	pads = [
		# Slalom: a gate beside each spire, on the open side.
		{"kind": "boost", "at": Vector3(80, 120, 1350), "size": Vector2(90, 140), "yaw_deg": 0.0},
		{"kind": "boost", "at": Vector3(-15, 120, 1750), "size": Vector2(90, 140), "yaw_deg": 0.0},
		{"kind": "boost", "at": Vector3(80, 120, 2150), "size": Vector2(90, 140), "yaw_deg": 0.0},
		# The wall: in the notch (the dare) ...
		{"kind": "boost", "at": Vector3(-345, 150, 3050), "size": Vector2(60, 180), "yaw_deg": 0.0},
		# ... and round the right end (the safe way).
		{"kind": "boost", "at": Vector3(330, 170, 3050), "size": Vector2(200, 160), "yaw_deg": 0.0},
		# Up to the island: two lifts, one after the other.
		{"kind": "lift", "at": Vector3(-250, 230, 3800)},
		{"kind": "lift", "at": Vector3(-250, 360, 4000)},
		# Down past the mountain.
		{"kind": "boost", "at": Vector3(-380, 300, 5100), "size": Vector2(140, 140), "yaw_deg": -9.0},
		# The finish corridor.
		{"kind": "boost", "at": Vector3(-425, 140, 6375), "size": Vector2(150, 140), "yaw_deg": 3.0},
		{"kind": "boost", "at": Vector3(-375, 140, 6825), "size": Vector2(150, 140), "yaw_deg": 3.0},
	]
	checkpoints = [
		{"at": Vector3(0, 110, 950), "radius": 70.0, "name": "1"},
		{"at": Vector3(0, 140, 2550), "radius": 70.0, "name": "2"},
		{"at": Vector3(-250, 200, 3550), "radius": 70.0, "name": "3"},
		{"at": Vector3(-250, 610, 4500), "radius": 60.0, "name": "4"},
		{"at": Vector3(-450, 220, 5800), "radius": 70.0, "name": "5"},
		{"at": Vector3(-350, 150, 7250), "radius": 90.0, "name": "FINISH"},
	]


## The box (local feet) the air solver covers: the whole course with room
## round it.
func air_box() -> AABB:
	return AABB(Vector3(-1500, 0, -700), Vector3(2700, 1300, 8300))


## Which way a ring faces (local, level): along the course through it.
func checkpoint_facing(i: int) -> Vector3:
	var c: Dictionary = checkpoints[i]
	if c.has("yaw_deg"):
		return Basis(Vector3.UP, deg_to_rad(float(c.yaw_deg))) * Vector3(0, 0, 1)
	var before: Vector3 = start_ft if i == 0 else checkpoints[i - 1].at
	var after: Vector3 = checkpoints[i + 1].at if i + 1 < checkpoints.size() else Vector3(c.at)
	var d := after - before
	d.y = 0.0
	return d.normalized() if d.length() > 1.0 else Vector3(0, 0, 1)


## How long the course is (feet), start to finish through every ring.
func course_length_ft() -> float:
	var total := 0.0
	var at := start_ft
	for c in checkpoints:
		total += at.distance_to(c.at)
		at = c.at
	return total
