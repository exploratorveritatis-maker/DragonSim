extends Node
## The air dust on the plateau trial (a quick tool). Writes
## res://tests/dust_report.txt:
##   1. Random spots in the air round his start (within the dust's reach,
##      up to its top), checked the way the dust checks them: what share is
##      good or bad, and why - to see whether the "from" settings mark only
##      the special air.
##   2. Holding him still at his start, every 2 seconds: specks showing
##      (green and red), zone boxes known, and the dust's time per frame.
## Plus pictures, res://tests/dust.png (from his start) and dust_side.png.

const NAMES := ["faster", "rising", "slower", "sinking", "rough"]
var lines: Array[String] = []


func _ready() -> void:
	var game = load("res://scenes/trial.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	var fl = game.flight
	var dust = game.air_dust
	var hold: Vector3 = fl.position_ft
	var w = game.wind
	lines.append("Wind %.0f mph from %.0f deg; dust reach %.0f ft, top %.0f ft" % [w.wind_mph, w.wind_from_deg, dust.reach_ft, dust.top_ft])
	# 1. The share of random air marked, and why.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var counts := [0, 0, 0, 0, 0]
	var n := 0
	var t0 := Time.get_ticks_usec()
	for k in 3000:
		var a := rng.randf() * TAU
		var r: float = sqrt(rng.randf()) * dust.reach_ft
		var x: float = hold.x + cos(a) * r
		var z: float = hold.z + sin(a) * r
		var ground: float = game.world_terrain.height_ft_at(Vector3(x, 100000.0, z))
		var b: Array = dust._sample(Vector3(x, ground + 2.0 + rng.randf() * dust.top_ft, z))
		n += 1
		if int(b[4]) >= 0:
			counts[int(b[4])] += 1
	var each_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / n
	var row := "Random air (%d spots, %.3f ms each to check): " % [n, each_ms]
	var marked := 0
	for i in 5:
		row += "%s %.0f%%, " % [NAMES[i], 100.0 * counts[i] / n]
		marked += counts[i]
	row += "plain %.0f%%" % (100.0 - 100.0 * marked / n)
	lines.append(row)
	# 2. The dust running.
	var t := 0.0
	var next := 2.0
	var worst := 0.0
	var total := 0.0
	var frames := 0
	while t < 20.0:
		fl.position_ft = hold
		fl.velocity = Vector3.ZERO
		await get_tree().process_frame
		t += get_process_delta_time()
		worst = maxf(worst, dust.spent_ms)
		total += dust.spent_ms
		frames += 1
		if t >= next:
			next += 2.0
			var good := 0
			var bad := 0
			for i in dust._kind.size():
				if dust._kind[i] != 0 and dust._dies[i] > dust._now:
					if dust._kind[i] > 0:
						good += 1
					else:
						bad += 1
			lines.append("%.0f s: specks green %d, red %d; zone boxes %d; boxes checked %d; dust time avg %.2f ms, worst %.2f ms; fps %d" % [t, good, bad, dust.zone_boxes, dust._boxes.size(), total / frames, worst, Engine.get_frames_per_second()])
			worst = 0.0
			total = 0.0
			frames = 0
	get_viewport().get_texture().get_image().save_png("res://tests/dust.png")
	var file := FileAccess.open("res://tests/dust_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()
