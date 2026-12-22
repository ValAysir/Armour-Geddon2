// Port (Display.lit): fire, smoke, sparks and dust (scripts/effects.gd). One
// MultiMesh draws them all; an instance is one particle, and everything it
// does follows from when it was born, so nothing is sent again after that.
// Its transform's columns are not a transform:
//   0 velocity (Godot units a second), 1 (size at birth, size at the end,
//   seed), 2 (time of birth, life, drag); the origin is where it starts.
// COLOR rgb: the smoke's, dust's or light's colour, a: how solid.
// INSTANCE_CUSTOM: x the kind (0 billow, 1 streak of light, 2 glow, 3 ring on
// the ground, 4 mark on the ground, 5 fragment), y the heat (1 white hot, 0
// only smoke), z the pull up or down (units a second squared),
// w the seconds it burns (0: most of its life).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

global uniform float fog_end;
#include "res://shaders/atmosphere.gdshaderinc"
uniform float now = 0.0;
uniform float expose = 1.0;  // lights: less by night, when the picture is opened up
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying flat vec4 how;  // kind, age 0..1, heat, seed
varying flat vec4 tint;
varying flat float burnt;  // 0 just lit .. 1 gone out
varying vec4 haze;
varying float height;
varying float near;
varying flat float size_now;
varying vec2 corner;

void vertex() {
	corner = VERTEX.xy;
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 sz = MODEL_MATRIX[1].xyz;
	vec3 tm = MODEL_MATRIX[2].xyz;
	vec3 at = MODEL_MATRIX[3].xyz;
	float age = now - tm.x;
	if (age < 0.0 || age >= tm.y || tm.y <= 0.0) {
		VERTEX = vec3(0.0, 0.0, 1e6);  // not born, or gone
	} else {
		float k = age / tm.y;
		float kind = floor(INSTANCE_CUSTOM.x + 0.5);
		float run = tm.z > 0.0 ? (1.0 - exp(-tm.z * age)) / tm.z : age;
		vec3 v = vel * (tm.z > 0.0 ? exp(-tm.z * age) : 1.0) + vec3(0.0, INSTANCE_CUSTOM.z * age, 0.0);
		at += vel * run + vec3(0.0, 0.5 * INSTANCE_CUSTOM.z * age * age, 0.0);
		float grown = 1.0 - (1.0 - k) * (1.0 - k);
		float size = mix(sz.x, sz.y, grown);
		vec2 q = VERTEX.xy;
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		vec3 p;
		if (kind == 1.0) {
			vec3 to_eye = normalize(CAMERA_POSITION_WORLD - at);
			vec3 a = v * 0.035;
			vec3 fl = a - to_eye * dot(a, to_eye);
			float l = length(fl);
			vec3 dir = l > 1e-4 ? fl / l : up;
			p = at + dir * q.y * (l + size) + normalize(cross(dir, to_eye)) * q.x * size;
		} else if (kind == 3.0 || kind == 4.0) {
			p = at + vec3(q.x, 0.0, q.y) * size;
		} else {
			float turn = sz.z * 40.0 + (fract(sz.z * 7.0) - 0.5) * (kind == 5.0 ? 14.0 : 1.2) * age;
			float s = sin(turn);
			float c = cos(turn);
			vec2 r = vec2(q.x * c - q.y * s, q.x * s + q.y * c);
			if (kind == 5.0) {
				r.y *= 0.55 + 0.45 * sin(turn * 1.7);
			}
			p = at + (right * r.x + up * r.y) * size;
		}
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		how = vec4(kind, k, INSTANCE_CUSTOM.y, sz.z);
		tint = COLOR;
		burnt = INSTANCE_CUSTOM.w > 0.0 ? age / INSTANCE_CUSTOM.w : k * 1.75;
		haze = atm_haze(CAMERA_POSITION_WORLD, at);
		height = p.y;
		size_now = size;
		near = smoothstep(0.4, 1.0 + size, -(VIEW_MATRIX * vec4(at, 1.0)).z);
	}
}

// How hot, 0..1, to its light: dull red, orange, yellow, near white. (More
// green than a flame's own: the grading pulls orange toward red.)
vec3 fire(float t) {
	t = clamp(t, 0.0, 1.0);
	vec3 c = mix(vec3(0.0), vec3(0.42, 0.075, 0.012), smoothstep(0.02, 0.22, t));
	c = mix(c, vec3(1.35, 0.54, 0.05), smoothstep(0.18, 0.5, t));
	c = mix(c, vec3(2.3, 1.25, 0.28), smoothstep(0.45, 0.78, t));
	return mix(c, vec3(3.2, 2.5, 1.35), smoothstep(0.72, 1.05, t));
}

void fragment() {
	float kind = how.x;
	float k = how.y;
	float d = length(corner);
	if (d > 1.0 && kind != 5.0) {
		discard;
	}
	vec3 col = vec3(0.0);  // already times its alpha
	float a = 0.0;
	float day = mix(0.13, 1.0, clamp(sky_sun.w, 0.0, 1.0));
	if (kind == 0.0) {
		float n = texture(noise_tex, corner * 0.23 + vec2(how.w * 3.7, how.w * 9.1 + k * 0.10)).r;
		float n2 = texture(noise_tex, corner * 0.55 + vec2(how.w * 5.3 - k * 0.12, how.w)).r;
		float body = (n * 0.65 + n2 * 0.35 - 0.5) * 1.5;
		float edge = smoothstep(0.02, 0.6, 1.0 - d + body * 0.75);
		edge *= smoothstep(1.0, 0.8, d);
		float hot = how.z * (1.0 - burnt + body * 0.45 - d * 0.22);
		a = edge * tint.a * smoothstep(0.0, 0.06, k) * pow(1.0 - k, 1.25);
		a *= smoothstep(0.0, 0.3 * size_now, height);
		vec3 smoke = tint.rgb * day * (0.72 + 0.75 * body);
		col = mix(smoke, haze.rgb, haze.a) * a + fire(hot) * expose * edge * smoothstep(0.0, 0.03, k) * (1.0 - haze.a)
			* smoothstep(0.0, 0.2 * size_now, height) * step(0.001, how.z) * step(burnt, 1.6) * min(1.0, 1.6 * (1.0 - k));
	} else if (kind == 1.0) {
		float g = max(1.0 - length(vec2(corner.x, corner.y * 0.96)), 0.0);
		col = tint.rgb * g * 3.0 * (1.0 - k * k) * expose * (1.0 - haze.a);
	} else if (kind == 2.0) {
		float g = max(1.0 - d, 0.0);
		col = tint.rgb * tint.a * g * g * (1.0 - k) * 2.4 * expose * (1.0 - haze.a);
	} else if (kind == 3.0) {
		float g = smoothstep(0.62, 0.92, d) * smoothstep(1.0, 0.92, d);
		a = g * tint.a * (1.0 - k) * (1.0 - k);
		col = mix(tint.rgb * day, haze.rgb, haze.a) * a;
	} else if (kind == 4.0) {
		float n = texture(noise_tex, corner * 0.4 + vec2(how.w * 7.0, how.w * 3.0)).r - 0.5;
		a = smoothstep(0.0, 0.65, 1.0 - d + n * 1.1) * smoothstep(1.0, 0.85, d) * tint.a * smoothstep(1.0, 0.7, k) * (1.0 - haze.a);
		col = tint.rgb * day * a;
	} else {
		vec2 b = abs(corner);
		a = step(max(b.x + b.y * 0.5, b.y), 0.95) * smoothstep(1.0, 0.85, k);
		col = (mix(tint.rgb * day, haze.rgb, haze.a) + fire(how.z * (1.0 - k * 1.6)) * expose) * a;
	}
	if (height < 0.0 || max(a, max(col.r, max(col.g, col.b))) < 0.004) {
		discard;  // (the ground is a backdrop without depth)
	}
	ALBEDO = col * near;
	ALPHA = a * near;
}
