extends Node
## Air Solver
## ---------------------------------------------------------------------------
## Works out how the wind flows round the rock - instead of rules written for
## each kind of terrain ("a canyon does this, a spire does that"), the air is
## simply given a direction and speed, meets the rock, and the rock pushes it
## around. Squeezes through gaps, lift over ridges, sheltered air behind
## things, air splitting round an island: none of it is written in; it comes
## out of the solve, for any shape.
##
## HOW IT WORKS (for anyone changing it):
##   - The space round the rock (the land's air_box) is cut into cells,
##     Cell Ft on a side. Every cell starts with the plain wind (slower near
##     the ground, as wind_field.gd's height settings say); cells inside rock
##     start still.
##   - Then the solve runs on the graphics card (SHADER_CODE, at the bottom),
##     Steps times, a few steps each frame (the game shows how far along it
##     is): the air carries itself along, and is evened out so it can't pile
##     up against rock or vanish - it has to go round, over and through.
##   - When it's done, the result is copied back once and kept. The game then
##     just looks it up (sample), blending between the nearest cells.
##
## BOOSTS: real air's speed-ups round rock are gentle for a racing game, so
## the difference the rock makes can be turned up (Boost Gain, for air sped
## up, turned or lifted; Wake Gain, for air slowed down) without changing the
## air's shape.
##
## Set land (sky_test_land.gd or another land with shapes and air_box) and
## wind_field (for the plain wind's speed, direction and height profile).
## ---------------------------------------------------------------------------

signal solved

const FT := 0.3048
const MPH := 1.46667

@export_group("Solve")
## The cells' size (feet). Smaller = sharper detail round the rock (thin
## spires, narrow gaps) but eight times the cells for half the size: slower
## to solve and more memory. A gap needs about 3 cells across to show its
## squeeze.
@export_range(8.0, 60.0, 1.0) var cell_ft: float = 24.0
## How many steps the air takes to settle round the rock. More = more fully
## settled (sheltered air reaching further behind things), slower to solve.
@export_range(10, 1000, 10) var steps: int = 160
## Pressure rounds per step: how strictly the air is kept from piling up.
## More = truer squeezes and lifts, slower. (Measured: past about 10 the air
## doesn't change, because each step carries on from the last.)
@export_range(4, 200, 1) var pressure_rounds: int = 12
## Steps run each frame while solving (more = done sooner, but the game
## stutters more while it solves).
@export_range(1, 50, 1) var steps_per_frame: int = 4

@export_group("Boosts")
## How much the rock's effect on the air is turned up where it SPEEDS the air
## up, turns it or lifts it: 1 = as solved (real air); 2 = twice the
## speed-up, so a squeeze that adds 10 mph adds 20.
@export_range(0.0, 6.0, 0.05) var boost_gain: float = 3.0
## ... and where it SLOWS the air (the shelter behind things): 1 = as solved.
@export_range(0.0, 6.0, 0.05) var wake_gain: float = 1.0

## The land (needs shapes, air_box, to_local_ft, to_world_dir) and the wind.
var land = null
var wind_field = null

## Solve progress: 0 to 1, and done.
var progress := 0.0
var done := false
## How long the solve took (seconds), and the grid's size (cells).
var solve_seconds := 0.0
var dims := Vector3i.ZERO

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _set: RID
var _bufs: Array[RID] = []
var _step := 0
var _t0 := 0
var _origin := Vector3.ZERO     # grid corner (local feet)
var _base := Vector3.ZERO       # plain wind at full height (local, ft/s)
var _profile := PackedFloat32Array()
var _vel := PackedFloat32Array()   # the result: 4 floats a cell (xyz velocity, rock flag)


## Starts solving (over the next frames; listen for "solved", or watch done).
func start() -> void:
	var box: AABB = land.air_box()
	_origin = box.position
	dims = Vector3i(ceili(box.size.x / cell_ft), ceili(box.size.y / cell_ft), ceili(box.size.z / cell_ft))
	# The plain wind, in the land's own frame (x right, z ahead).
	var w: Vector3 = wind_field._main_full()
	var r := Vector3(land.to_world_dir(Vector3.RIGHT))
	var f := Vector3(land.to_world_dir(Vector3.BACK))
	_base = Vector3(w.dot(r), 0.0, w.dot(f))
	_profile.resize(dims.y)
	for y in dims.y:
		_profile[y] = wind_field._height_factor(_origin.y + (y + 0.5) * cell_ft)
	_rd = RenderingServer.create_local_rendering_device()
	if _rd == null:
		push_error("Air Solver: this device has no compute support; the air stays plain.")
		return
	var src := RDShaderSource.new()
	src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	src.source_compute = SHADER_CODE
	var spirv := _rd.shader_compile_spirv_from_source(src)
	if spirv.compile_error_compute != "":
		push_error("Air Solver: the shader didn't compile: " + spirv.compile_error_compute)
		_rd.free()
		_rd = null
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var n := dims.x * dims.y * dims.z
	var shapes := PackedFloat32Array()
	for s in land.shapes:
		match String(s.kind):
			"cone":
				var b: Vector3 = s.base
				shapes.append_array([0.0, b.x, b.y, b.z, float(s.height), float(s.r_bottom), float(s.r_top), 0.0])
			"ellipsoid":
				var c: Vector3 = s.center
				var r3: Vector3 = s.radii
				shapes.append_array([1.0, c.x, c.y, c.z, r3.x, r3.y, r3.z, 0.0])
			"box":
				var c2: Vector3 = s.center
				var h: Vector3 = s.half
				shapes.append_array([2.0, c2.x, c2.y, c2.z, h.x, h.y, h.z, deg_to_rad(float(s.yaw_deg))])
	if shapes.is_empty():
		shapes = PackedFloat32Array([0.0, 0.0, -1000.0, 0.0, 1.0, 0.0, 0.0, 0.0])
	var sizes := [n * 16, n * 16, n * 4, n * 4, n * 4]
	_bufs.clear()
	for sz in sizes:
		var zero := PackedByteArray()
		zero.resize(sz)
		_bufs.append(_rd.storage_buffer_create(sz, zero))
	var shape_bytes := shapes.to_byte_array()
	_bufs.append(_rd.storage_buffer_create(shape_bytes.size(), shape_bytes))
	var prof_bytes := _profile.to_byte_array()
	_bufs.append(_rd.storage_buffer_create(prof_bytes.size(), prof_bytes))
	var uniforms: Array[RDUniform] = []
	for i in _bufs.size():
		var u := RDUniform.new()
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		u.binding = i
		u.add_id(_bufs[i])
		uniforms.append(u)
	_set = _rd.uniform_set_create(uniforms, _shader, 0)
	_t0 = Time.get_ticks_usec()
	_step = 0
	done = false
	progress = 0.0
	# Start: rock, and the plain wind everywhere.
	var cl := _rd.compute_list_begin()
	_dispatch(cl, 0)
	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()


func _process(_delta: float) -> void:
	if _rd == null or done:
		return
	var cl := _rd.compute_list_begin()
	for k in steps_per_frame:
		if _step >= steps:
			break
		_dispatch(cl, 1)   # advect
		_dispatch(cl, 2)   # copy back
		_dispatch(cl, 3)   # divergence
		for j in pressure_rounds:
			_dispatch(cl, 4)
			_dispatch(cl, 5)
		_dispatch(cl, 6)   # subtract
		_step += 1
	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()
	progress = float(_step) / float(steps)
	if _step >= steps:
		_vel = _rd.buffer_get_data(_bufs[0]).to_float32_array()
		solve_seconds = float(Time.get_ticks_usec() - _t0) / 1e6
		for b in _bufs:
			_rd.free_rid(b)
		_rd.free_rid(_pipeline)
		_rd.free_rid(_shader)
		_rd.free()
		_rd = null
		done = true
		print("Air Solver: %d x %d x %d cells (%d ft), %d steps, solved in %.1f s" % [dims.x, dims.y, dims.z, int(cell_ft), steps, solve_seconds])
		solved.emit()


func _dispatch(cl: int, mode: int) -> void:
	var pc := PackedByteArray()
	pc.resize(64)
	pc.encode_s32(0, dims.x)
	pc.encode_s32(4, dims.y)
	pc.encode_s32(8, dims.z)
	pc.encode_s32(12, mode)
	pc.encode_float(16, _origin.x)
	pc.encode_float(20, _origin.y)
	pc.encode_float(24, _origin.z)
	pc.encode_float(28, cell_ft)
	pc.encode_float(32, _base.x)
	pc.encode_float(36, _base.y)
	pc.encode_float(40, _base.z)
	# (A step moves the air at most about half a cell.)
	pc.encode_float(44, 0.5 * cell_ft / maxf(_base.length() * 2.5, 1.0))
	pc.encode_float(48, float(land.shapes.size()))
	_rd.compute_list_bind_compute_pipeline(cl, _pipeline)
	_rd.compute_list_bind_uniform_set(cl, _set, 0)
	_rd.compute_list_set_push_constant(cl, pc, pc.size())
	_rd.compute_list_dispatch(cl, ceili(dims.x / 4.0), ceili(dims.y / 4.0), ceili(dims.z / 4.0))
	_rd.compute_list_add_barrier(cl)


## The solved air at this point (world feet), in world ft/s - with Boost Gain
## and Wake Gain applied. Outside the solved box: the plain wind. (Not ready
## yet: null - use the plain wind.)
func sample(pos_ft: Vector3) -> Variant:
	if not done:
		return null
	var p: Vector3 = land.to_local_ft(pos_ft)
	var g := (p - _origin) / cell_ft - Vector3(0.5, 0.5, 0.5)
	if g.x < 0.0 or g.z < 0.0 or g.x > dims.x - 1 or g.z > dims.z - 1 or g.y > dims.y - 1:
		return null
	g.y = maxf(g.y, 0.0)
	var b := Vector3i(floori(g.x), floori(g.y), floori(g.z))
	b = b.clamp(Vector3i.ZERO, dims - Vector3i(2, 2, 2))
	var f := g - Vector3(b)
	f = f.clamp(Vector3.ZERO, Vector3.ONE)
	var v := Vector3.ZERO
	for k in 8:
		var o := Vector3i(k & 1, (k >> 1) & 1, (k >> 2) & 1)
		var wx := f.x if o.x == 1 else 1.0 - f.x
		var wy := f.y if o.y == 1 else 1.0 - f.y
		var wz := f.z if o.z == 1 else 1.0 - f.z
		var c := b + o
		var i := (c.x + dims.x * (c.y + dims.y * c.z)) * 4
		v += Vector3(_vel[i], _vel[i + 1], _vel[i + 2]) * (wx * wy * wz)
	# Turn the rock's effect up (see Boosts): the difference from the plain
	# wind at this height, split into along the wind (faster or slower) and
	# the rest (turned or lifted).
	var plain: Vector3 = _base * float(wind_field._height_factor(p.y))
	var diff := v - plain
	var along_dir := plain.normalized() if plain.length() > 0.1 else Vector3.ZERO
	var along := diff.dot(along_dir)
	var rest := diff - along_dir * along
	v = plain + along_dir * along * (boost_gain if along > 0.0 else wake_gain) + rest * boost_gain
	return Vector3(land.to_world_dir(v))


## The solve itself, run on the graphics card (GLSL). It's kept here, as
## text compiled when the solve starts, so it always travels with this script.
## DON'T EDIT unless you're changing how the air is solved: a typo here stops
## the solve (the error shows in Godot's output, and the air stays plain).
const SHADER_CODE := """
#version 450

// The air solver's compute shader.
// ---------------------------------------------------------------------------
// Works out how air flows round rock on a 3D grid of cells, on the graphics
// card. Each cell holds the air's velocity at its middle (feet per second)
// and whether it's rock. One "step" of the solve is:
//   ADVECT    - the air carries itself along: each cell takes the velocity
//               found where its air came from a moment ago.
//   DIVERGENCE- how much more air is leaving each cell than arriving.
//   PRESSURE  - (many rounds) the pressure that would even that out.
//   SUBTRACT  - push the air down the pressure slopes, so as much air leaves
//               each cell as arrives: it can't pile up or vanish, so it has
//               to go round, over and through the gaps in the rock.
// The grid's outer faces (except the ground) hold the plain wind, so the
// rock only changes the air near it. Below the ground is rock.
// Which part runs is chosen by "mode" in the push constant.
// ---------------------------------------------------------------------------

layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;

layout(set = 0, binding = 0, std430) buffer Vel { vec4 vel[]; };        // xyz velocity, w = 1 in rock
layout(set = 0, binding = 1, std430) buffer VelTmp { vec4 vtmp[]; };
layout(set = 0, binding = 2, std430) buffer P { float p[]; };
layout(set = 0, binding = 3, std430) buffer P2 { float p2[]; };
layout(set = 0, binding = 4, std430) buffer Div { float dv[]; };
layout(set = 0, binding = 5, std430) readonly buffer Shapes { vec4 shp[]; };   // 2 per shape
layout(set = 0, binding = 6, std430) readonly buffer Profile { float prof[]; }; // plain wind share per layer

layout(push_constant, std430) uniform Params {
	ivec4 dims_mode;     // nx, ny, nz, mode
	vec4 origin_cell;    // grid corner (feet), cell size (feet)
	vec4 base_dt;        // plain wind at full height (ft/s, xyz), time step (s)
	vec4 misc;           // shape count, -, -, -
} pc;

int NX() { return pc.dims_mode.x; }
int NY() { return pc.dims_mode.y; }
int NZ() { return pc.dims_mode.z; }
int idx(ivec3 c) { return c.x + NX() * (c.y + NY() * c.z); }
bool inside(ivec3 c) { return c.x >= 0 && c.y >= 0 && c.z >= 0 && c.x < NX() && c.y < NY() && c.z < NZ(); }
bool edge(ivec3 c) { return c.x == 0 || c.z == 0 || c.x == NX() - 1 || c.z == NZ() - 1 || c.y == NY() - 1; }
vec3 plain(int y) { return pc.base_dt.xyz * prof[clamp(y, 0, NY() - 1)]; }

// Distance from the rock (feet, negative inside), for one shape.
float shape_sdf(int i, vec3 q) {
	vec4 a = shp[i * 2];
	vec4 b = shp[i * 2 + 1];
	int kind = int(a.x + 0.5);
	vec3 c = a.yzw;
	if (kind == 0) {          // cone: base c, height b.x, radius bottom b.y, top b.z
		float t = clamp((q.y - c.y) / b.x, 0.0, 1.0);
		float r = mix(b.y, b.z, t);
		float side = length(q.xz - c.xz) - r;
		float ends = max(c.y - q.y, q.y - (c.y + b.x));
		return max(side, ends);
	} else if (kind == 1) {   // ellipsoid: centre c, radii b.xyz
		vec3 k = (q - c) / b.xyz;
		return (length(k) - 1.0) * min(b.x, min(b.y, b.z));
	} else {                  // box: centre c, half sizes b.xyz, turned b.w radians about up
		vec3 d = q - c;
		float cs = cos(-b.w), sn = sin(-b.w);
		d = vec3(cs * d.x + sn * d.z, d.y, -sn * d.x + cs * d.z);
		vec3 e = abs(d) - b.xyz;
		return length(max(e, 0.0)) + min(max(e.x, max(e.y, e.z)), 0.0);
	}
}

bool rock_at(vec3 q) {
	if (q.y < 0.0) return true;
	int n = int(pc.misc.x + 0.5);
	for (int i = 0; i < n; i++) {
		if (shape_sdf(i, q) <= 0.0) return true;
	}
	return false;
}

bool solid(ivec3 c) { return !inside(c) || vel[idx(c)].w > 0.5; }

// Velocity read for the slopes: rock (and below the ground) is still air.
vec3 vel_or_zero(ivec3 c) {
	if (!inside(c)) return c.y < 0 ? vec3(0.0) : plain(c.y);
	vec4 v = vel[idx(c)];
	return v.w > 0.5 ? vec3(0.0) : v.xyz;
}

vec3 sample_vel(vec3 g) {   // g in cell units (cell middles at whole numbers)
	g = clamp(g, vec3(0.0), vec3(NX() - 1, NY() - 1, NZ() - 1) - 0.001);
	ivec3 b = ivec3(floor(g));
	vec3 f = g - vec3(b);
	// (Only the air cells count, weighted up to make a whole: rock cells
	// would otherwise drag still air into every cell beside the rock, as if
	// the rock were sticky - which slowed the air through gaps and round
	// spires to well below what it should be.)
	vec3 r = vec3(0.0);
	float ws = 0.0;
	for (int k = 0; k < 8; k++) {
		ivec3 o = ivec3(k & 1, (k >> 1) & 1, (k >> 2) & 1);
		vec3 w3 = mix(1.0 - f, f, vec3(o));
		vec4 v = vel[idx(b + o)];
		if (v.w > 0.5) continue;
		float w = w3.x * w3.y * w3.z;
		r += v.xyz * w;
		ws += w;
	}
	return ws > 0.001 ? r / ws : vec3(0.0);
}

float p_or_center(ivec3 c, float centre, bool second) {
	if (!inside(c)) return c.y < 0 ? centre : 0.0;   // ground: no flow through; open faces: plain pressure
	if (vel[idx(c)].w > 0.5) return centre;           // rock: no flow through
	if (edge(c)) return 0.0;
	return second ? p2[idx(c)] : p[idx(c)];
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (!inside(c)) return;
	int i = idx(c);
	int mode = pc.dims_mode.w;
	float h = pc.origin_cell.w;
	if (mode == 0) {            // INIT: rock, and the plain wind everywhere else
		vec3 q = pc.origin_cell.xyz + (vec3(c) + 0.5) * h;
		bool r = rock_at(q);
		vel[i] = vec4(r ? vec3(0.0) : plain(c.y), r ? 1.0 : 0.0);
		p[i] = 0.0;
		p2[i] = 0.0;
	} else if (mode == 1) {     // ADVECT into vtmp
		vec4 v = vel[i];
		if (v.w > 0.5) { vtmp[i] = vec4(0.0, 0.0, 0.0, 1.0); return; }
		if (edge(c)) { vtmp[i] = vec4(plain(c.y), 0.0); return; }
		vec3 from = vec3(c) - v.xyz * pc.base_dt.w / h;
		vtmp[i] = vec4(sample_vel(from), 0.0);
	} else if (mode == 2) {     // COPY vtmp back
		vel[i] = vtmp[i];
	} else if (mode == 3) {     // DIVERGENCE
		if (vel[i].w > 0.5 || edge(c)) { dv[i] = 0.0; return; }
		float d = vel_or_zero(c + ivec3(1, 0, 0)).x - vel_or_zero(c - ivec3(1, 0, 0)).x
			+ vel_or_zero(c + ivec3(0, 1, 0)).y - vel_or_zero(c - ivec3(0, 1, 0)).y
			+ vel_or_zero(c + ivec3(0, 0, 1)).z - vel_or_zero(c - ivec3(0, 0, 1)).z;
		dv[i] = d / (2.0 * h);
	} else if (mode == 4 || mode == 5) {   // PRESSURE round: p -> p2 (4), p2 -> p (5)
		bool from2 = mode == 5;
		if (vel[i].w > 0.5 || edge(c)) {
			if (from2) p[i] = 0.0; else p2[i] = 0.0;
			return;
		}
		float centre = from2 ? p2[i] : p[i];
		float s = p_or_center(c + ivec3(1, 0, 0), centre, from2) + p_or_center(c - ivec3(1, 0, 0), centre, from2)
			+ p_or_center(c + ivec3(0, 1, 0), centre, from2) + p_or_center(c - ivec3(0, 1, 0), centre, from2)
			+ p_or_center(c + ivec3(0, 0, 1), centre, from2) + p_or_center(c - ivec3(0, 0, 1), centre, from2);
		float nv = (s - dv[i] * h * h) / 6.0;
		if (from2) p[i] = nv; else p2[i] = nv;
	} else if (mode == 6) {     // SUBTRACT the pressure slope
		if (vel[i].w > 0.5 || edge(c)) return;
		float centre = p[i];
		vec3 g = vec3(
			p_or_center(c + ivec3(1, 0, 0), centre, false) - p_or_center(c - ivec3(1, 0, 0), centre, false),
			p_or_center(c + ivec3(0, 1, 0), centre, false) - p_or_center(c - ivec3(0, 1, 0), centre, false),
			p_or_center(c + ivec3(0, 0, 1), centre, false) - p_or_center(c - ivec3(0, 0, 1), centre, false)) / (2.0 * h);
		vel[i].xyz -= g;
	}
}
"""
