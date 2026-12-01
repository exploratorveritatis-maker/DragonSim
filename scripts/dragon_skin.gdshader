// Dragon Skin
// ---------------------------------------------------------------------------
// The dragon's material, rebuilt in Godot because Blender's glTF exporter
// could not translate the original Blender material (it was made from old
// Diffuse + Glossy + Transparent shader pieces, so only the crease-shadow
// texture came through on export).
//
// It uses the model's four original textures (in models/textures/), wired the
// same way the Blender material wired them:
//   dragon_color.png     - colour; its transparency makes the see-through edges
//   dragon_shine.png     - shine colour; its transparency is glossiness
//                          (Blender used 1 - that as roughness, so does this)
//   dragon_normal.png    - surface bumps
//   dragon_occlusion.png - shadowing in creases (red channel)
//
// Do not edit the numbers here to tune the look: the dragon rig script
// (dragon_rig.gd, "Skin" settings) sets every value below each time it
// changes, so edits here would be overwritten. Tune them there instead.
// ---------------------------------------------------------------------------
shader_type spatial;
// Both sides of each face are drawn, like the Blender material ("double sided").
render_mode cull_disabled;

uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shine_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D occlusion_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

// Set from dragon_rig.gd - see the comments on its "Skin" settings.
uniform vec3 color_tint : source_color = vec3(1.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.5;
uniform float shine_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness_shift : hint_range(-1.0, 1.0) = 0.0;
uniform float normal_strength : hint_range(0.0, 3.0) = 1.0;
uniform float occlusion_strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 c = texture(color_tex, UV);
	ALBEDO = c.rgb * color_tint;
	// See-through edges: anything less opaque than the cutoff is not drawn.
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	vec4 s = texture(shine_tex, UV);
	SPECULAR = clamp(dot(s.rgb, vec3(0.299, 0.587, 0.114)) * shine_strength, 0.0, 1.0);
	ROUGHNESS = clamp(1.0 - s.a + roughness_shift, 0.0, 1.0);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = mix(1.0, texture(occlusion_tex, UV).r, occlusion_strength);
}
