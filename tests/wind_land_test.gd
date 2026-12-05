extends Node
## Terrain wind check (a quick tool): on the plateau trial, with a steady
## 10 mph wind (no drifting, no gusts), measures the wind at chosen spots:
## the windward and sheltered cliffs, inside the main canyon, the crack that
## runs across the wind, the mountain pass, and how rough the air is at the
## impact hub. Also times wind_at. Writes res://tests/wind_land_report.txt.

const FT := 0.3048
const MPH := 1.46667
const TL := preload("res://scripts/trial_land.gd")
var lines: Array[String] = []
var game
var wf
var tl
var wt


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	wf = game.wind
	wt = game.world_terrain
	tl = wt.trial
	wf.wind_mph = 10.0
	wf.direction_wander_deg = 0.0
	wf.strength_wander = 0.0
	wf.gust_strength = 0.0
	wf.wind_from_deg = 45.0   # from the west
	var C: Vector2 = tl.center
	var R: float = tl.radius
	var rim_ft: float = tl.rim / FT
	lines.append("Wind 10 mph from the west. (up = rising air, ft/s; speed in mph; 'along' = how much of it blows along the canyon)")
	lines.append("-- West cliff (facing the wind), 500 ft out from its foot:")
	var west: Vector2 = C + TL.WEST * (R + 150.0)
	for dh in [-300.0, -100.0, 50.0, 300.0, 800.0]:
		_probe("  rim %+d ft" % int(dh), west, rim_ft + dh)
	var west_top: Vector2 = C + TL.WEST * (R - 150.0)
	_probe("  over the plateau top just inside the west rim, 100 ft up", west_top, rim_ft + 100.0)
	lines.append("-- East cliff (sheltered side), 300 ft out from its foot:")
	var east: Vector2 = C + TL.EAST * (R + 90.0)
	for dh in [-300.0, -100.0, 50.0, 300.0]:
		_probe("  rim %+d ft" % int(dh), east, rim_ft + dh)
	lines.append("-- Open plateau top, 100 ft up (for comparison):")
	_probe("  plateau top", C + TL.NORTH * R * 0.55, rim_ft + 100.0)
	lines.append("-- Main canyon (runs northeast to southwest), a third of the way to the hub:")
	var main_pts: PackedVector2Array = tl.cracks[0].pts
	var mp: Vector2 = main_pts[int(main_pts.size() * 0.18)]
	var axis: Vector2 = (main_pts[int(main_pts.size() * 0.18) + 1] - mp).normalized()
	var floor_ft: float = wt.height_ft_at(Vector3(mp.x, 0, mp.y) / FT)
	for dh in [100.0, 400.0, 700.0, 900.0, 1100.0]:
		_probe("  floor %+d ft" % int(dh), mp, floor_ft + dh, axis)
	lines.append("-- The crack running across the wind (north-south), at its middle:")
	var xc: Dictionary = tl.cracks[4]
	var xp: PackedVector2Array = xc.pts
	var xm: Vector2 = xp[xp.size() >> 1]
	var xaxis: Vector2 = (xp[(xp.size() >> 1) + 1] - xm).normalized()
	var xw: float = xc.w[xp.size() >> 1]
	var xfloor: float = wt.height_ft_at(Vector3(xm.x, 0, xm.y) / FT)
	_probe("  middle, floor +100 ft", xm, xfloor + 100.0, xaxis)
	var east_side: Vector2 = xm + xaxis.orthogonal() * xw * 0.8
	var west_side: Vector2 = xm - xaxis.orthogonal() * xw * 0.8
	if (east_side - xm).dot(TL.EAST) < 0.0:
		var tmp := east_side
		east_side = west_side
		west_side = tmp
	_probe("  near its east wall (faces the wind), rim -100 ft", east_side, rim_ft - 100.0)
	_probe("  near its west wall (sheltered), rim -100 ft", west_side, rim_ft - 100.0)
	_probe("-- Impact hub, floor +150 ft", C, wt.height_ft_at(Vector3(C.x, 0, C.y) / FT) + 150.0)
	var h0: float = wf._h(C.x / FT, C.y / FT)
	for r in [400.0, 1200.0, 1800.0, 2400.0]:
		var row := "   hub ring %d ft (ground at middle %d):" % [int(r), int(h0)]
		for k in 16:
			var a := k * TAU / 16.0
			row += " %d" % int(wf._h(C.x / FT + cos(a) * r, C.y / FT + sin(a) * r) - h0)
		lines.append(row)
	lines.append("-- Wind 10 mph from the north, 150 ft above the ground:")
	wf.wind_from_deg = 135.0
	var pass_pt: Vector2 = tl.mountain_mid
	_probe("  in the pass", pass_pt, wt.height_ft_at(Vector3(pass_pt.x, 0, pass_pt.y) / FT) + 150.0)
	var open_pt: Vector2 = C + TL.EAST * (R + 2500.0)
	_probe("  open lowland east of the plateau", open_pt, wt.height_ft_at(Vector3(open_pt.x, 0, open_pt.y) / FT) + 150.0)
	# Roughness: with gusts on, how much the wind varies over 6 s.
	wf.wind_from_deg = 45.0
	wf.gust_strength = 0.35
	lines.append("-- Gusts on (0.35): how much the wind varies (average change from its mean, mph) over 6 s:")
	var hub: Vector2 = C
	_rough("  impact hub, floor +150 ft", hub, wt.height_ft_at(Vector3(hub.x, 0, hub.y) / FT) + 150.0)
	_rough("  open plateau top, 150 ft up", C + TL.NORTH * R * 0.55, rim_ft + 150.0)
	_rough("  behind the east cliff, rim -100 ft", east, rim_ft - 100.0)
	# Speed of wind_at.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var pts: Array[Vector3] = []
	for i in 2000:
		var p2: Vector2 = C + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 1500.0
		pts.append(Vector3(p2.x / FT, rim_ft + rng.randf_range(-600.0, 400.0), p2.y / FT))
	var t0 := Time.get_ticks_usec()
	for p in pts:
		wf.wind_at(p)
	var cold := (Time.get_ticks_usec() - t0) / 2000.0
	t0 = Time.get_ticks_usec()
	for p in pts:
		wf.wind_at(p)
	var warm := (Time.get_ticks_usec() - t0) / 2000.0
	lines.append("wind_at: %.0f microseconds a call reading new ground, %.0f once read (%d patches read)" % [cold, warm, wf._patches.size()])
	var f := FileAccess.open("res://tests/wind_land_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _probe(label: String, p: Vector2, y_ft: float, axis := Vector2.ZERO) -> void:
	var w: Vector3 = wf.wind_at(Vector3(p.x / FT, y_ft, p.y / FT))
	var flat := Vector2(w.x, w.z)
	var row := "%s: speed %.1f mph, up %+.1f ft/s" % [label, flat.length() / MPH, w.y]
	if axis != Vector2.ZERO and flat.length() > 0.01:
		row += ", along %d%%" % int(round(absf(flat.normalized().dot(axis)) * 100.0))
	var gh: float = wt.height_ft_at(Vector3(p.x / FT, 0, p.y / FT))
	row += ", rough %.2f  (%d ft above the ground there)" % [wf.last_rough, int(y_ft - gh)]
	lines.append(row)


func _rough(label: String, p: Vector2, y_ft: float) -> void:
	var samples: Array[Vector3] = []
	var t := 0.0
	var start: float = wf.time_s
	while t < 6.0:
		wf.time_s = start + t
		samples.append(wf.wind_at(Vector3(p.x / FT, y_ft, p.y / FT)))
		t += 0.1
	var mean := Vector3.ZERO
	for s in samples:
		mean += s
	mean /= samples.size()
	var dev := 0.0
	for s in samples:
		dev += (s - mean).length()
	lines.append("%s: %.1f mph (mean speed %.1f mph)" % [label, dev / samples.size() / MPH, Vector2(mean.x, mean.z).length() / MPH])
