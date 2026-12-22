// Port (Display.lit): soft glows on the weapons' models (models/weapons.gd):
// flames, bolts, lamps. Each is a quad turned to the camera round VERTEX,
// its corner in UV, its radius and half length (along the model's z; 0: a
// round one) in UV2, model units. Added to the picture; not drawn in the
// screens' model windows (haze_on 0).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

global uniform float fog_end;
global uniform float haze_on;
uniform float strength = 1.0;  // World viewer: less by night, when the picture is opened up

varying vec2 across;  // in radii: across the glow, along it
varying float half_len;  // in radii
varying float fade;

void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float unit = length(MODELVIEW_MATRIX[0].xyz);
	float r = UV2.x * unit;
	// Never less than about a pixel and a half: far off it stays a spark.
	r = max(r, -c.z * 0.0035);
	vec3 axis = normalize(MODELVIEW_MATRIX[2].xyz) * UV2.y * unit;
	vec3 to_eye = normalize(-c);
	vec3 flat_axis = axis - to_eye * dot(axis, to_eye);
	float l = length(flat_axis);
	vec3 along = l > 1e-4 ? flat_axis / l : normalize(cross(to_eye, vec3(1.0, 0.0, 0.0)));
	vec3 side = normalize(cross(along, to_eye));
	half_len = l / r;
	across = vec2(UV.x, UV.y * (half_len + 1.0));
	VERTEX = c + side * across.x * r + along * across.y * r;
	fade = haze_on * exp(-2.0 * length(c) / max(fog_end, 1.0));
	if (haze_on < 0.5) {
		VERTEX = vec3(0.0, 0.0, 1e6);
	}
}

void fragment() {
	float d = length(vec2(across.x, max(abs(across.y) - half_len, 0.0)));
	float g = max(1.0 - d, 0.0);
	g = g * g * (0.35 + 0.65 * g * g);
	ALBEDO = COLOR.rgb * COLOR.a * g * 2.2 * fade * strength;
	ALPHA = 1.0;
}
