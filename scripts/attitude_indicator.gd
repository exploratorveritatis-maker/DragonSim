extends Control
## Attitude Indicator
## ---------------------------------------------------------------------------
## A pilot's "artificial horizon" for the dragon, drawn at the top of the game
## view (under the flight readout line):
##
##   - The round dial shows SKY (blue) and GROUND (brown). The line between them
##     is the real horizon as he sees it: it tilts when he banks and slides
##     down when his nose comes up (up when his nose goes down).
##   - The yellow wings-and-dot in the middle is HIM. It never moves; the
##     horizon moves around it. Wings on the line = level.
##   - The ladder lines are every 10 degrees of nose up (above the horizon)
##     or down (below), numbered every 20.
##   - The marks around the top are bank angles (10, 20, 30, 45, 60, 90); the
##     white triangle on the sky shows which way is straight up, so how far it
##     sits from the top mark is how far he's banked.
##   - Beside it, the same in numbers: NOSE (up / down) and BANK (left /
##     right), green when close to level.
##   - To its left, the WIND: an arrow showing which way the wind blows as
##     seen from above, turned to his heading (arrow pointing up = blowing the
##     way he faces, a tailwind; pointing down = into his face, a headwind),
##     with its speed under it. Coloured by strength: blue (calm), green,
##     yellow, red (strong). No arrow in still air.
##
## It only reads the flight (flight.gd); nothing here changes how he flies.
## ---------------------------------------------------------------------------

## The flight physics to read (set by the scene).
var flight = null

## Width of the dial, in pixels.
@export_range(40.0, 400.0, 5.0) var dial_size: float = 80.0
## How many pixels the horizon moves per degree of nose up / down. Bigger =
## more precise near level, but steep angles run off the dial sooner.
@export_range(0.3, 6.0, 0.1) var pixels_per_degree: float = 0.9
## Gap from the top of the screen, in pixels (enough to clear the flight
## readout line).
@export_range(0.0, 400.0, 2.0) var top_gap: float = 36.0
## Within this many degrees of level, the numbers turn green.
@export_range(0.0, 20.0, 0.5) var level_band_degrees: float = 3.0
## How see-through the dial is (1 = solid).
@export_range(0.1, 1.0, 0.05) var opacity: float = 0.85
## The wind arrow's ring size, as a share of the dial's size.
@export_range(0.3, 1.5, 0.05) var wind_size: float = 0.7
## Wind slower than this (mph) shows as calm: no arrow.
@export_range(0.0, 10.0, 0.5) var wind_calm_mph: float = 1.0
## The wind arrow's colours: green at this speed (mph) ...
@export_range(0.0, 100.0, 1.0) var wind_breeze_mph: float = 8.0
## ... yellow at this speed ...
@export_range(0.0, 100.0, 1.0) var wind_strong_mph: float = 18.0
## ... and red at this speed and faster.
@export_range(0.0, 150.0, 1.0) var wind_gale_mph: float = 30.0

const SKY := Color(0.27, 0.52, 0.86)
const GROUND := Color(0.52, 0.34, 0.18)
const MARK := Color(1, 1, 1)
const ME := Color(1.0, 0.85, 0.1)
const LEVEL_GREEN := Color(0.4, 1.0, 0.45)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place()


func _place() -> void:
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 0.0
	# The wind arrow on the left, the dial, then the numbers; centered as a
	# group.
	var w := _wind_w() + dial_size + 8.0 + _text_width()
	offset_left = -w * 0.5
	offset_right = w * 0.5
	offset_top = top_gap
	offset_bottom = top_gap + dial_size


func _process(_delta: float) -> void:
	_place()
	queue_redraw()


func _draw() -> void:
	if flight == null:
		return
	var pitch: float = flight.pitch_deg
	var lean: float = flight.lean_deg
	_draw_wind()
	var r := dial_size * 0.5
	var c := Vector2(_wind_w() + r, r)
	var a := opacity
	# "Up" on the dial (toward the sky), turned by his bank. Banking right,
	# the world seems to roll left, so the horizon turns the other way.
	var n := Vector2(0, -1).rotated(-deg_to_rad(lean))
	var along := n.rotated(PI * 0.5)
	# A point on the horizon line: below the middle when his nose is up.
	var h0 := c - n * pitch * pixels_per_degree
	# Sky (the whole dial), then the ground half on top of it.
	var circle := PackedVector2Array()
	for i in 64:
		circle.append(c + Vector2(r, 0).rotated(TAU * i / 64.0))
	draw_colored_polygon(circle, Color(SKY, a))
	var ground := _clip_below(circle, h0, n)
	if ground.size() >= 3:
		draw_colored_polygon(ground, Color(GROUND, a))
	# The horizon line and the pitch ladder (only the parts inside the dial).
	_draw_line_in_circle(h0 - along * r * 2.0, h0 + along * r * 2.0, c, r, Color(MARK, a), 2.0)
	var font := ThemeDB.fallback_font
	for deg in range(-90, 91, 10):
		if deg == 0:
			continue
		var p := c - n * (pitch - deg) * pixels_per_degree
		if p.distance_to(c) > r * 0.8:
			continue
		var half := (r * 0.28) if deg % 20 == 0 else (r * 0.15)
		_draw_line_in_circle(p - along * half, p + along * half, c, r, Color(MARK, a * 0.9), 1.5)
		if deg % 20 == 0:
			var txt := str(absi(deg))
			draw_string(font, p + along * (half + 3.0) + Vector2(0, 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(int(dial_size * 0.075), 8), Color(MARK, a))
	# Bank marks around the top (fixed), and the sky pointer (moves with bank).
	for m in [-90, -60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60, 90]:
		var dir := Vector2(0, -1).rotated(deg_to_rad(m))
		var inner := r * (0.86 if (m % 30 == 0 or m == 0) else 0.91)
		draw_line(c + dir * inner, c + dir * r, Color(MARK, a), 2.0 if m == 0 else 1.5)
	var tip := c + n * r * 0.84
	var base := c + n * r * 0.74
	draw_colored_polygon(PackedVector2Array([tip, base + along * 7.0, base - along * 7.0]), Color(MARK, a))
	# Him: fixed wings and a dot in the middle.
	draw_line(c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.12, 0), Color.BLACK, 6.0)
	draw_line(c + Vector2(r * 0.12, 0), c + Vector2(r * 0.45, 0), Color.BLACK, 6.0)
	draw_line(c + Vector2(-r * 0.45, 0), c + Vector2(-r * 0.12, 0), ME, 4.0)
	draw_line(c + Vector2(r * 0.12, 0), c + Vector2(r * 0.45, 0), ME, 4.0)
	draw_circle(c, 4.0, ME)
	draw_arc(c, r, 0, TAU, 64, Color(MARK, a), 2.0)
	# The numbers.
	var nose_txt := "NOSE  %s %d°" % [("UP" if pitch > 0.5 else ("DOWN" if pitch < -0.5 else "LEVEL")), int(round(absf(pitch)))]
	var bank := lean
	var upside_down := absf(bank) > 90.0
	var bank_txt := "BANK  %s %d°" % [("RIGHT" if bank > 0.5 else ("LEFT" if bank < -0.5 else "LEVEL")), int(round(absf(bank)))]
	if upside_down:
		bank_txt += "  UPSIDE DOWN"
	var nose_col := LEVEL_GREEN if absf(pitch) <= level_band_degrees else Color.WHITE
	var bank_col := LEVEL_GREEN if absf(bank) <= level_band_degrees else (Color(1, 0.45, 0.35) if upside_down else Color.WHITE)
	var ts := _text_size()
	var x := _wind_w() + dial_size + 8.0
	_outlined(font, Vector2(x, r - ts * 0.25), nose_txt, ts, nose_col)
	_outlined(font, Vector2(x, r + ts * 1.05), bank_txt, ts, bank_col)


## Room for the wind arrow (its ring plus a gap).
func _wind_w() -> float:
	return dial_size * wind_size + 10.0


## The wind arrow, left of the dial.
func _draw_wind() -> void:
	var rr := dial_size * wind_size * 0.5
	var c := Vector2(rr, dial_size * 0.5 - 6.0)
	var font := ThemeDB.fallback_font
	draw_circle(c, rr, Color(0, 0, 0, 0.35 * opacity))
	draw_arc(c, rr, 0, TAU, 40, Color(MARK, 0.6 * opacity), 1.5)
	var w: Vector3 = flight.wind_ft
	var flat := Vector2(w.x, w.z)
	var mph := flat.length() / 1.46667
	var ts := maxi(int(_text_size() * 0.8), 10)
	var label_at := Vector2(0, c.y + rr + ts + 2.0)
	if mph < wind_calm_mph:
		_outlined(font, label_at, "CALM", ts, Color.WHITE)
		return
	# Which way it blows, turned to his heading: up = the way he faces.
	var fwd: Vector3 = flight.attitude * flight._fwd_flat
	var ahead := Vector2(fwd.x, fwd.z)
	if ahead.length() < 0.05:
		ahead = Vector2(flight._fwd_flat.x, flight._fwd_flat.z)
	# (Looking down with x and z as the 2D axes, his right-hand side is a
	# positive turn from his nose; on screen, a positive turn is clockwise -
	# toward the right when pointing up. So the angle carries straight over.)
	var a := ahead.normalized().angle_to(flat.normalized())
	var d := Vector2(0, -1).rotated(a)
	var side := d.rotated(PI * 0.5)
	var col := _wind_colour(mph)
	var tip := c + d * rr * 0.8
	var tail := c - d * rr * 0.75
	draw_line(tail, tip - d * rr * 0.25, Color.BLACK, 6.0)
	draw_line(tail, tip - d * rr * 0.25, col, 4.0)
	var head := PackedVector2Array([tip, tip - d * rr * 0.42 + side * rr * 0.3, tip - d * rr * 0.42 - side * rr * 0.3])
	draw_colored_polygon(head, col)
	draw_polyline(PackedVector2Array([head[0], head[1], head[2], head[0]]), Color.BLACK, 1.5)
	_outlined(font, label_at, "%d mph" % int(round(mph)), ts, col)


## Blue (calm) -> green -> yellow -> red (strong), by wind speed.
func _wind_colour(mph: float) -> Color:
	var blue := Color(0.45, 0.7, 1.0)
	var green := Color(0.35, 1.0, 0.5)
	var yellow := Color(1.0, 0.92, 0.3)
	var red := Color(1.0, 0.35, 0.3)
	if mph < wind_breeze_mph:
		return blue.lerp(green, clampf((mph - wind_calm_mph) / maxf(wind_breeze_mph - wind_calm_mph, 0.1), 0.0, 1.0))
	if mph < wind_strong_mph:
		return green.lerp(yellow, (mph - wind_breeze_mph) / maxf(wind_strong_mph - wind_breeze_mph, 0.1))
	if mph < wind_gale_mph:
		return yellow.lerp(red, (mph - wind_strong_mph) / maxf(wind_gale_mph - wind_strong_mph, 0.1))
	return red


## The numbers' text size, in pixels: it grows with the dial.
func _text_size() -> int:
	return maxi(int(dial_size * 0.17), 12)


## Room for the longest line of numbers.
func _text_width() -> float:
	return _text_size() * 15.0


## Text with a dark outline, readable over anything behind it.
func _outlined(font: Font, at: Vector2, txt: String, sz: int, col: Color) -> void:
	draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, Color.BLACK)
	draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


## The part of a shape on the ground side of the horizon line (a line through
## h0, with n pointing to the sky).
func _clip_below(poly: PackedVector2Array, h0: Vector2, n: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := poly.size()
	for i in count:
		var p := poly[i]
		var q := poly[(i + 1) % count]
		var dp := (p - h0).dot(n)
		var dq := (q - h0).dot(n)
		if dp <= 0.0:
			out.append(p)
		if (dp <= 0.0) != (dq <= 0.0):
			out.append(p + (q - p) * (dp / (dp - dq)))
	return out


## Draws only the part of a line that lies inside the dial.
func _draw_line_in_circle(a: Vector2, b: Vector2, c: Vector2, r: float, col: Color, w: float) -> void:
	var d := b - a
	var f := a - c
	var qa := d.dot(d)
	var qb := 2.0 * f.dot(d)
	var qc := f.dot(f) - r * r
	var disc := qb * qb - 4.0 * qa * qc
	if disc <= 0.0 or qa < 0.0001:
		return
	var s := sqrt(disc)
	var t0 := clampf((-qb - s) / (2.0 * qa), 0.0, 1.0)
	var t1 := clampf((-qb + s) / (2.0 * qa), 0.0, 1.0)
	if t1 > t0:
		draw_line(a + d * t0, a + d * t1, col, w)
