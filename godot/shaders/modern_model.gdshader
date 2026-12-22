// Port (Display.lit, the modern look): the material of the higher-detail
// models that stand in for the original shapes (ModernModels). The colour
// of each part is the vertex colour; its alpha marks what the part is: 1
// hull and metal, 0.5 glass (dark, but shiny), 0 a part that gives light
// (engine cores, light strips): its colour times glow_energy. Lit like the
// lit shapes (atmosphere.gdshaderinc): the sun through the clouds, the haze
// of the far view, dimmed by night as the game's palette is.
shader_type spatial;
render_mode cull_back;

global uniform float fog_on;
global uniform float fog_start;
global uniform float fog_end;
#include "res://shaders/atmosphere.gdshaderinc"
// The lifts' open mouths (World viewer; x, z, half size, Godot units; 0: shut).
global uniform vec4 lift_mouth_0;
global uniform vec4 lift_mouth_1;
global uniform vec4 lift_mouth_2;
global uniform vec4 lift_mouth_3;
global uniform vec4 lift_mouth_4;
global uniform vec4 lift_mouth_5;
global uniform vec4 lift_mouth_6;
global uniform vec4 lift_mouth_7;
global uniform vec4 lift_mouth_8;

uniform float glow_energy = 1.5;
uniform float panel_size = 120.0;  // model units between panel lines
uniform float panel_width = 2.2;   // half a panel line's width
uniform float panel_dark = 0.78;   // a panel line's shade
uniform float shininess = 48.0;
uniform float spec_strength = 0.55;
uniform float night_level = 0.22;  // the hull's brightness at full night against day
// A rotor's turn (World viewer, per vehicle): the parts flagged in UV2.x turn,
// 1: about the up axis standing at UV (x, z), 2: a propeller, about the
// fore-and-aft axis through UV (x, y); model units.
instance uniform float rotor_angle = 0.0;
// A tank's gun (World viewer._raise_guns): the parts flagged 3 go up by this
// (radians) about the axis across the hull at UV (height y, z).
instance uniform float gun_angle = 0.0;

// A map object's draw distance (World viewer._apply_view_level), as Shapes'
// shader has it: 0 no limit; in the far view the fog's distance instead.
uniform float draw_limit = 0.0;
global uniform vec3 view_camera;

varying vec3 world_at;
varying vec3 local_at;
varying float shine;

void vertex() {
	vec3 made_at = VERTEX;
	if (UV2.x > 2.5) {
		float s = sin(gun_angle);
		float c = cos(gun_angle);
		vec2 p = VERTEX.yz - UV;
		VERTEX.yz = UV + vec2(p.x * c - p.y * s, p.x * s + p.y * c);
		NORMAL.yz = vec2(NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
	} else if (UV2.x > 1.5) {
		float s = sin(rotor_angle);
		float c = cos(rotor_angle);
		vec2 p = VERTEX.xy - UV;
		VERTEX.xy = UV + vec2(p.x * c - p.y * s, p.x * s + p.y * c);
		NORMAL.xy = vec2(NORMAL.x * c - NORMAL.y * s, NORMAL.x * s + NORMAL.y * c);
	} else if (UV2.x > 0.5) {
		float s = sin(rotor_angle);
		float c = cos(rotor_angle);
		vec2 p = VERTEX.xz - UV;
		VERTEX.xz = UV + vec2(p.x * c - p.y * s, p.x * s + p.y * c);
		NORMAL.xz = vec2(NORMAL.x * c - NORMAL.z * s, NORMAL.x * s + NORMAL.z * c);
	}
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_at = UV2.x > 2.5 ? made_at : VERTEX;  // the plating stays on the gun
	if (draw_limit > 0.0) {
		vec3 off = abs(MODEL_MATRIX[3].xyz - view_camera);
		if (fog_on > 0.5 ? length(off) > fog_end * 1.5 : max(max(off.x, off.y), off.z) > draw_limit) {
			VERTEX = vec3(0.0);  // too far: every corner in one place, nothing drawn
		}
	}
}

bool in_mouth(vec2 p, vec4 m) {
	return m.z > 0.0 && abs(p.x - m.x) < m.z && abs(p.y - m.y) < m.z;
}

// (Tested one by one: a local array of the globals is very slow to compile on some drivers.)
bool in_lift_mouth(vec2 p) {
	return in_mouth(p, lift_mouth_0) || in_mouth(p, lift_mouth_1) || in_mouth(p, lift_mouth_2)
		|| in_mouth(p, lift_mouth_3) || in_mouth(p, lift_mouth_4) || in_mouth(p, lift_mouth_5)
		|| in_mouth(p, lift_mouth_6) || in_mouth(p, lift_mouth_7) || in_mouth(p, lift_mouth_8);
}

// The ground (the backdrop) has no depth: a point under ground level is hidden
// unless the camera sees it through an open lift mouth (as Shapes' shader).
bool under_ground_hidden(vec3 p, vec3 cam) {
	if (p.y > -0.06 || cam.y <= 0.0) {
		return false;
	}
	float t = cam.y / max(cam.y - p.y, 1e-4);
	return !in_lift_mouth(cam.xz + (p.xz - cam.xz) * t);
}

float panel_lines(vec3 p, vec3 n) {
	// Lines on the two axes across the face, as plating would run.
	vec3 a = abs(n);
	vec2 uv = a.y > a.x && a.y > a.z ? p.xz : (a.x > a.z ? p.zy : p.xy);
	vec2 g = abs(fract(uv / panel_size + 0.5) - 0.5) * panel_size;
	float w = panel_width;
	float line = 1.0 - min(smoothstep(0.0, w, g.x), smoothstep(0.0, w, g.y));
	return mix(1.0, panel_dark, line);
}

void fragment() {
	if (under_ground_hidden(world_at, CAMERA_POSITION_WORLD)) {
		discard;
	}
	vec3 n_model = normalize((inverse(MODEL_MATRIX) * vec4(normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), 0.0)).xyz);
	bool emissive = COLOR.a < 0.25;
	bool glass = COLOR.a >= 0.25 && COLOR.a < 0.75;
	float dim = haze_on > 0.5 ? mix(night_level, 1.0, clamp(sky_sun.w, 0.0, 1.0)) : 1.0;
	vec3 base = COLOR.rgb;
	if (emissive) {
		ALBEDO = vec3(0.0);
		EMISSION = base * glow_energy;
		shine = 0.0;
	} else {
		// A faint grain so large faces are not flat colour.
		float grain = fract(sin(dot(floor(local_at / (panel_size * 0.075)), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		ALBEDO = base * panel_lines(local_at, n_model) * (0.96 + 0.08 * grain) * dim;
		shine = glass ? 2.2 : (COLOR.r + COLOR.g + COLOR.b) / 3.0;
		if (glass) {
			ALBEDO = base * dim;  // no plating on the canopy
		}
	}
	ROUGHNESS = 0.5;
	if (fog_on > 0.5) {
		vec4 hz = atm_haze(CAMERA_POSITION_WORLD, world_at);
		EMISSION = mix(EMISSION, hz.rgb, hz.a);
		ALBEDO *= 1.0 - hz.a;
	}
}

void light() {
	float through = LIGHT_IS_DIRECTIONAL ? atm_cloud_sun(world_at) : 1.0;
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * through / 3.14159265;
	vec3 hv = normalize(LIGHT + VIEW);
	float s = pow(max(dot(NORMAL, hv), 0.0), shininess) * nl;
	SPECULAR_LIGHT += s * ATTENUATION * LIGHT_COLOR * through * spec_strength * (0.4 + shine);
}
