extends Node
## Canyon rivers and the main wind (a quick tool). Writes
## res://tests/valley_report.txt:
##   1. Which way each river runs: the floor's height at its start and end
##      (a daytime valley wind runs uphill, toward the higher end).
##   2. At points along the rivers, the air along the river's way: the river
##      alone, and the whole wind with the main wind blowing along the
##      canyon, against it, and across it.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []


func _ready() -> void:
	var game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	for k in 30:
		await get_tree().process_frame
	var wf = game.wind
	var ar = game.air_rivers
	wf.thermals = false
	wf.direction_wander_deg = 0.0
	wf.strength_wander = 0.0
	ar._read_rivers()
	for ri in ar._rivers.size():
		var r: Dictionary = ar._rivers[ri]
		if r.get("follows_wind", false):
			continue
		var pts: PackedVector2Array = r.pts
		var a := pts[1]
		var b := pts[pts.size() - 2]
		lines.append("1. River %d: floor %.0f ft at its start, %.0f ft at its end (%d points)" % [ri, wf._ground_ft(Vector3(a.x, 0, a.y)), wf._ground_ft(Vector3(b.x, 0, b.y)), pts.size()])
	# (The canyon rivers come first and stay put; the jets that follow the
	# wind are rebuilt as the main wind turns, so take the places first.)
	var places: Array = []
	for ri in ar._rivers.size():
		if ar._rivers[ri].get("follows_wind", false):
			continue
		var total: float = ar._lengths[ri][ar._lengths[ri].size() - 1]
		for share in [0.3, 0.6]:
			places.append([ri, share, ar._frame(ri, total * share)])
	for pl in places:
		var ri: int = pl[0]
		var share: float = pl[1]
		if true:
			var f: Dictionary = pl[2]
			var way: Vector2 = f.way
			var at: Vector3 = ar._place(f, 0.0, 0.0)
			var river: Vector3 = wf.rivers_at(at)
			var row := "2. River %d, %.0f%% along (core %.0f ft over the floor): river alone %.1f mph;" % [ri, share * 100.0, at.y - wf._ground_ft(at), Vector2(river.x, river.z).dot(way) / MPH]
			for case in [["main wind along it", 0.0], ["against it", 180.0], ["across it", 90.0]]:
				# (The compass angle whose wind blows along "way", turned by
				# the case's angle.)
				var to_deg := rad_to_deg(atan2(way.x, -way.y))
				wf.wind_from_deg = fposmod(to_deg + case[1], 360.0)
				await get_tree().process_frame
				var full: Vector3 = wf._main_full()
				var v: Vector4 = wf.steady_at(at)
				row += " %s (main %.0f mph, %.0f%% along) %.1f mph," % [case[0], Vector2(full.x, full.z).length() / MPH, 100.0 * Vector2(full.x, full.z).normalized().dot(way), Vector2(v.x, v.z).dot(way) / MPH]
			lines.append(row)
	var file := FileAccess.open("res://tests/valley_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()
