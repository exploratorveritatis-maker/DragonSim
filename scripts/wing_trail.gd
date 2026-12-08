extends Node3D
## Wing Trail
## ---------------------------------------------------------------------------
## A wide, flat, see-through ribbon that comes out behind him as he flies,
## the full width of his wingspan, and stays where he left it - it doesn't
## fade. It lies along his wings' line, so it twists as he rolls and shows
## every turn, climb and dive he made.
##
## HOW IT WORKS (for anyone changing it):
##   - Every Spacing Ft he travels, one new cross-piece is added: his middle,
##     plus and minus half his wingspan along his wings' line.
##   - Pieces are joined into strips, in blocks of PIECES_PER_BLOCK. Only
##     the newest block is rebuilt as he flies; finished blocks are never
##     touched again, so a long trail costs no more each frame than a short
##     one.
##   - Max Length Ft keeps memory in check: past it, the oldest block goes.
##   - A jump of more than JUMP_FT between frames (a restart, a teleport)
##     starts a new ribbon instead of drawing a huge sheet across the sky.
##   - So it doesn't cover your view, the ribbon is see-through near the
##     camera (Clear Near Camera Ft). That's distance from the camera, not
##     time: the ribbon itself never fades.
##
## Set flight (the scene does).
## ---------------------------------------------------------------------------

const FT := 0.3048
const PIECES_PER_BLOCK := 200
const JUMP_FT := 300.0

## Show the trail.
@export var show_trail := true
## The ribbon's width (feet). 0 = his wingspan, measured from the model
## (tip to tip, wings spread).
@export_range(0.0, 200.0, 1.0) var width_ft: float = 0.0
## The ribbon's colour, and how see-through it is (its alpha: 0 = invisible,
## 1 = solid).
@export var colour := Color(0.55, 0.85, 1.0, 0.22)
## Its edges are drawn this much brighter than its middle, so its shape
## reads clearly (0 = even all the way across).
@export_range(0.0, 3.0, 0.05) var edge_glow: float = 1.0
## How far he flies between cross-pieces (feet). Smaller = smoother twists
## and turns, more pieces.
@export_range(1.0, 20.0, 0.5) var spacing_ft: float = 4.0
## The most ribbon kept (feet of flight). Past this the oldest part is
## removed. 50,000 ft = about 9 minutes at 60 mph.
@export_range(1000.0, 500000.0, 1000.0) var max_length_ft: float = 50000.0
## Within this distance of the camera (feet) the ribbon is clear, so the
## stretch right behind him doesn't cloud your view.
@export_range(0.0, 100.0, 1.0) var clear_near_camera_ft: float = 20.0
## How far behind his middle the ribbon starts (feet), so it comes out
## from behind his wings rather than through his body.
@export_range(0.0, 40.0, 0.5) var start_behind_ft: float = 6.0

## The flight (flight.gd). Set by the scene.
var flight = null
## His measured wingspan (feet), once known.
var wingspan_ft := 0.0

var _mat := ShaderMaterial.new()
var _blocks: Array[MeshInstance3D] = []
var _left: PackedVector3Array = []    # the current block's left edge (meters)
var _right: PackedVector3Array = []   # ... and right edge
var _last_ft := Vector3.INF           # where the last piece was put (feet)
var _need_block := true               # the next piece starts a new block


func _ready() -> void:
	_mat.shader = _shader()


func _process(_delta: float) -> void:
	visible = show_trail
	if flight == null or not show_trail:
		return
	if wingspan_ft <= 0.0:
		wingspan_ft = _measure_wingspan()
	var width := width_ft if width_ft > 0.0 else wingspan_ft
	if width <= 0.0:
		return
	_mat.set_shader_parameter("tint", colour)
	_mat.set_shader_parameter("edge_glow", edge_glow)
	_mat.set_shader_parameter("clear_near_m", clear_near_camera_ft * FT)
	var fwd: Vector3 = (flight.attitude * flight._fwd_flat).normalized()
	var right: Vector3 = (flight.attitude * flight._fwd_flat.cross(Vector3.UP).normalized()).normalized()
	var at: Vector3 = flight.position_ft - fwd * start_behind_ft
	if _last_ft == Vector3.INF or at.distance_to(_last_ft) > JUMP_FT or flight.on_ground:
		# A fresh start (or on his feet): a new ribbon begins at the next
		# piece.
		if not _left.is_empty():
			_close_block()
		_last_ft = at
		if flight.on_ground:
			_last_ft = Vector3.INF
		return
	if at.distance_to(_last_ft) < spacing_ft:
		return
	_last_ft = at
	_left.append((at - right * width * 0.5) * FT)
	_right.append((at + right * width * 0.5) * FT)
	_rebuild_current()
	if _left.size() >= PIECES_PER_BLOCK:
		# Block full: keep it as it is, and start the next one from its last
		# piece so the ribbon has no gap.
		var l_end := _left[_left.size() - 1]
		var r_end := _right[_right.size() - 1]
		_close_block()
		_left.append(l_end)
		_right.append(r_end)
	# Too long: the oldest block goes.
	var most_blocks := int(ceil(max_length_ft / (spacing_ft * PIECES_PER_BLOCK))) + 1
	while _blocks.size() > most_blocks:
		_blocks[0].queue_free()
		_blocks.remove_at(0)


## Removes the whole trail.
func clear() -> void:
	for b in _blocks:
		b.queue_free()
	_blocks.clear()
	_left.clear()
	_right.clear()
	_last_ft = Vector3.INF
	_need_block = true


## Ends the current block (it stays drawn); the next piece starts a new one.
func _close_block() -> void:
	_left = PackedVector3Array()
	_right = PackedVector3Array()
	_need_block = true


func _new_block() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Redraws the newest block from its pieces: a strip of triangles from edge
## to edge (UV x: 0 at the left edge, 1 at the right).
func _rebuild_current() -> void:
	if _left.size() < 2:
		return
	if _need_block or _blocks.is_empty():
		_blocks.append(_new_block())
		_need_block = false
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in _left.size():
		verts.append(_left[i])
		uvs.append(Vector2(0.0, 0.0))
		verts.append(_right[i])
		uvs.append(Vector2(1.0, 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	mesh.surface_set_material(0, _mat)
	_blocks[_blocks.size() - 1].mesh = mesh


## His wingspan (feet): the distance between his two wingtip bones in the
## model's rest pose (wings spread), or 0 if they can't be found yet.
func _measure_wingspan() -> float:
	var rig = flight.rig
	if rig == null or rig.skeleton == null:
		return 0.0
	var sk: Skeleton3D = rig.skeleton
	var tips: Array[Vector3] = []
	for side: String in ["L", "R"]:
		var s: String = side.to_lower()
		var root: int = rig._bone_named(s + "_shoulder")
		if root < 0:
			return 0.0
		var from := sk.get_bone_global_rest(root).origin
		var tip := Vector3.ZERO
		var far := 0.0
		for b in rig.group_bones.get("wing_" + side, []):
			var p := sk.get_bone_global_rest(b).origin
			if p.distance_to(from) > far:
				far = p.distance_to(from)
				tip = p
		tips.append(sk.global_transform.basis * tip)
	var span := tips[0].distance_to(tips[1]) / FT
	print("Wing Trail: his wingspan measured at %.1f ft" % span)
	return span


## The ribbon's look: see-through, lit by nothing, seen from both sides,
## brighter toward its edges, and clear close to the camera.
func _shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.55, 0.85, 1.0, 0.22);
uniform float edge_glow = 1.0;
uniform float clear_near_m = 6.0;
void fragment() {
	float edge = abs(UV.x - 0.5) * 2.0;
	float a = tint.a * (1.0 + edge_glow * edge * edge);
	float dist = length(VERTEX);
	a *= smoothstep(clear_near_m * 0.5, clear_near_m, dist);
	ALBEDO = tint.rgb;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	return sh
