extends Node
## Can the canyon leg be flown through, below the rim? (A quick tool.)
## Writes res://tests/passage_report.txt.
## The canyon (below the rim) is cut into a grid of 15 ft cubes. For each
## clearance - how far every cube on the way must be from the rock - it
## finds whether any connected way leads from the start to the dead end.
## 13 ft: room for his wings level (they reach about 12.7 ft out gliding).
## 5 ft: room only rolled onto his side (his body, wings straight up).
## It also notes where the way gets tightest for the widest clearance that
## still gets through.

const STEP := 15.0
var leg


func _ready() -> void:
	var game = load("res://scenes/canyon_leg.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	leg = game.world_terrain
	process_mode = Node.PROCESS_MODE_ALWAYS
	while leg._task >= 0:
		await get_tree().process_frame
	var lines: Array[String] = []
	# The canyon at its old width and its new one (re-planned, not re-drawn).
	for widths in [[65.0, 170.0], [78.0, 204.0]]:
		leg.slot_half_width_ft = widths[0]
		leg.basin_half_width_ft = widths[1]
		leg._feat_cells = {}
		leg._plan_canyon()
		leg._plan_features()
		lines.append("--- Slots %.0f ft, basins %.0f ft across:" % [widths[0] * 2.0, widths[1] * 2.0])
		lines.append_array(_measure())
	var file := FileAccess.open("res://tests/passage_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


## How far along (cells) a way can get from the start with at least this
## much room, moving cell to cell (sideways, up, down, forward, back).
func _reach(clear: PackedFloat32Array, nx: int, ny: int, nz: int, need: float) -> int:
	var seen := PackedByteArray()
	seen.resize(clear.size())
	var todo := PackedInt32Array()
	for iy in ny:
		for ix in nx:
			var i := (2 * ny + iy) * nx + ix
			if clear[i] >= need:
				seen[i] = 1
				todo.append(i)
	var far := 0
	var head := 0
	while head < todo.size():
		var i := todo[head]
		head += 1
		var ix := i % nx
		var iy := (i / nx) % ny
		var iz := i / (nx * ny)
		far = maxi(far, iz)
		for d in [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]:
			var jx: int = ix + d[0]
			var jy: int = iy + d[1]
			var jz: int = iz + d[2]
			if jx < 0 or jy < 0 or jz < 0 or jx >= nx or jy >= ny or jz >= nz:
				continue
			var j := (jz * ny + jy) * nx + jx
			if seen[j] == 0 and clear[j] >= need:
				seen[j] = 1
				todo.append(j)
	return far

func _measure() -> Array[String]:
	var L: float = leg.leg_length_ft
	var y0 := 160.0
	var y1: float = leg.rim_ft - 20.0
	var nz := int(L / STEP) + 1
	var ny := int((y1 - y0) / STEP) + 1
	var nx := 50   # across: 50 cells of 15 ft = 750 ft, centred on the canyon's middle line
	# Clearance at every cell (feet from rock; -1 outside the canyon).
	var clear := PackedFloat32Array()
	clear.resize(nx * ny * nz)
	for iz in nz:
		var z := iz * STEP
		var ln: PackedFloat32Array = leg._line(z)
		for iy in ny:
			var y := y0 + iy * STEP
			for ix in nx:
				var x: float = ln[0] + (ix - nx / 2.0) * STEP
				var i := (iz * ny + iy) * nx + ix
				if absf(x - ln[0]) > ln[2] + 30.0 or y < ln[3] + 10.0:
					clear[i] = -1.0
				else:
					clear[i] = leg._sdf(x, y, z)
	var lines: Array[String] = []
	var best_through := 0.0
	for need in [30.0, 20.0, 13.0, 8.0, 5.0]:
		var reach := _reach(clear, nx, ny, nz, need)
		var through := reach >= nz - 1
		lines.append("At least %.0f ft from rock all the way: %s (gets %.0f ft along of %.0f)" % [need, "THROUGH" if through else "blocked", reach * STEP, L])
		if through and best_through == 0.0:
			best_through = need
	# Where it's tightest: for each stretch, the most room any cell there has.
	var tight := []
	for iz in nz:
		var most := 0.0
		for iy in ny:
			for ix in nx:
				most = maxf(most, clear[(iz * ny + iy) * nx + ix])
		tight.append([most, iz * STEP])
	tight.sort_custom(func(a, b): return a[0] < b[0])
	var row := "Tightest places (the most room anywhere across the canyon there):"
	for k in 8:
		row += " %.0f ft along: %.0f ft," % [tight[k][1], tight[k][0]]
	lines.append(row)
	var narrow := INF
	var wide := 0.0
	var zz := 0.0
	while zz <= L:
		var ln2: PackedFloat32Array = leg._line(zz)
		narrow = minf(narrow, ln2[2] * 2.0)
		wide = maxf(wide, ln2[2] * 2.0)
		zz += 10.0
	lines.append("Canyon width (wall to wall, before the rough walls): %.0f to %.0f ft; %d spires and fins" % [narrow, wide, leg._feats.size()])
	return lines
