// Port (Display.lit, the trial of a modern look): the sky and the haze,
// shared by the horizon backdrop (Backdrop) and the shapes (Shapes, lit form).
// The host shader declares the global fog_end (Godot units).
//
// The sky is single scattering after the Preetham model, as in three.js's
// Sky shader (MIT licence; also the base of Godot's PhysicalSkyMaterial):
// Rayleigh by wavelength, Mie by turbidity, the sun's disc. Its output is
// linear and bright (about 2 at noon), meant for the scene's tone mapping.

global uniform vec4 sky_sun;  // xyz: toward the sun (below the horizon at night); w: its light 0..1
global uniform float haze_on;  // 1 in the 3D world only (not the screens' model windows)
// The cloud deck (World viewer._sun_frame): its cover texture (red), x: its
// height, y: the texture's size across, zw: how far the wind has carried it
// (all Godot units); and how much of the sky it covers, 0..1.
global uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;
global uniform vec4 cloud_deck;
global uniform float cloud_cover;

const float ATM_PI = 3.14159265358979;
const float ATM_EXPOSURE = 0.34;  // the sky against the scene's light
const float ATM_RAYLEIGH = 2.0;
const float ATM_TURBIDITY = 6.0;
const float ATM_MIE = 0.005;
const float ATM_MIE_G = 0.8;
const float HAZE_HEIGHT = 260.0;  // Godot units: the haze thins by e up each of these
const float HAZE_DEPTH = 3.0;  // optical depth along the ground at the far view's end

vec3 atm_sky(vec3 eye) {
	const vec3 total_rayleigh = vec3(5.804542996261093e-6, 1.3562911419845635e-5, 3.0265902468824876e-5);
	const vec3 mie_const = vec3(1.8399918514433978e14, 2.7798023919660528e14, 4.0790479543861094e14);
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 sun = normalize(sky_sun.xyz);
	float za = dot(up, sun);
	float sun_e = 1000.0 * max(0.0, 1.0 - exp(-((1.6110731556870734 - acos(clamp(za, -1.0, 1.0))) / 1.5)));
	float fade = 1.0 - clamp(1.0 - exp(sun.y), 0.0, 1.0);
	vec3 br = total_rayleigh * (ATM_RAYLEIGH - (1.0 - fade));
	vec3 bm = 0.434 * (0.2 * ATM_TURBIDITY) * 10e-18 * mie_const * ATM_MIE;
	vec3 e = normalize(vec3(eye.x, max(eye.y, 0.0), eye.z));
	float zen = acos(max(0.0, dot(up, e)));
	float inv = 1.0 / (cos(zen) + 0.15 * pow(93.885 - degrees(zen), -1.253));
	vec3 fex = exp(-(br * 8.4e3 * inv + bm * 1.25e3 * inv));
	float ct = dot(e, sun);
	float rp = (3.0 / (16.0 * ATM_PI)) * (1.0 + pow(ct * 0.5 + 0.5, 2.0));
	float g = ATM_MIE_G;
	float hg = (1.0 / (4.0 * ATM_PI)) * ((1.0 - g * g) / pow(1.0 - 2.0 * g * ct + g * g, 1.5));
	vec3 ratio = (br * rp + bm * hg) / (br + bm);
	vec3 lin = pow(sun_e * ratio * (1.0 - fex), vec3(1.5));
	lin *= mix(vec3(1.0), pow(sun_e * ratio * fex, vec3(0.5)), clamp(pow(1.0 - za, 5.0), 0.0, 1.0));
	float disc = smoothstep(cos(0.0125), cos(0.0095), ct) * step(0.0, eye.y);
	vec3 l0 = 0.1 * fex * disc * sun_e;
	vec3 col = (lin + l0) * 0.04 + vec3(0.0, 0.0003, 0.00075);
	col = pow(col, vec3(1.0 / (1.2 + 1.2 * fade)));
	return max(col * ATM_EXPOSURE, vec3(0.012, 0.016, 0.034));  // a little night glow
}

// The deck's cover over a point of the world (x, z): the texture at two
// scales, the second turned and drifting at its own pace, so the clouds
// change shape as they go.
float atm_cloud(vec2 p) {
	vec2 w = p + cloud_deck.zw;
	float a = texture(cloud_tex, w / cloud_deck.y).r;
	vec2 q = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * (p + cloud_deck.zw * 0.6);
	float b = texture(cloud_tex, q / (cloud_deck.y * 0.31) + vec2(0.31, 0.17)).r;
	float c = a * 0.78 + b * 0.42;
	return smoothstep(1.0 - cloud_cover - 0.12, 1.0 - cloud_cover + 0.32, c);
}

// How much of the sun gets through the deck to a point of the world.
float atm_cloud_sun(vec3 at) {
	vec3 sun = normalize(sky_sun.xyz);
	if (sun.y < 0.03 || at.y >= cloud_deck.x) {
		return 1.0;
	}
	vec2 p = at.xz + sun.xz / sun.y * (cloud_deck.x - at.y);
	return 1.0 - 0.72 * atm_cloud(p);
}

// Height fog between two points (Godot units): its colour (the sky low down
// that way, so it is warm toward a low sun) and how much of it there is.
vec4 atm_haze(vec3 from, vec3 to) {
	vec3 d = to - from;
	float len = length(d);
	if (len <= 0.0 || haze_on < 0.5) {
		return vec4(0.0);
	}
	vec3 dir = d / len;
	float y0 = max(from.y, 0.0);
	float k = dir.y * len / HAZE_HEIGHT;
	float depth = abs(k) < 1e-3 ? len : HAZE_HEIGHT * (1.0 - exp(-k)) / dir.y;
	depth *= exp(-y0 / HAZE_HEIGHT);
	float a = 1.0 - exp(-HAZE_DEPTH * depth / max(fog_end, 1.0));
	vec3 col = atm_sky(normalize(vec3(dir.x, 0.04, dir.z)));
	return vec4(col, clamp(a, 0.0, 1.0));
}
