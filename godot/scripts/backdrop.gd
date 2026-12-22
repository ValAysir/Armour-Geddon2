class_name Backdrop
extends RefCounted
## Port only: the textured ground (Display.ground_texture, Ctrl+F7) and sky
## (Display.sky_texture, Ctrl+F6), drawn on the horizon backdrop.
##
## The game fills its window in two colours either side of the horizon line
## (0x6BE), EORs a lattice of marks into the ground for a sense of motion
## (0xEAA4) and draws its clouds as shapes in the world (0x1C960). The port
## can instead texture the two fills with a shader on the horizon backdrop:
## each pixel sends a ray from the camera.
##
## Ground: where the ray meets the level ground (y 0) a seamless sand texture
## (textures/desert_ground.png, tools/make_desert.py) is sampled at two
## scales, a broad one for colour drifts and a fine one near the camera.
## The texture is a detail map: the game's ground colour is multiplied by it
## over its mean, so the palette (day, dusk, night) still sets the colour.
##
## Sky: the game's sky colour at the horizon deepening toward the zenith,
## and a high deck of wispy cloud (textures/sky_clouds.png,
## tools/make_sky.py; R cover, G shading) where the ray meets a plane
## SKY_HEIGHT up, so it moves past as the camera does. The cloud is the sky
## colour lightened by the sky's own brightness (faint at dusk, almost gone
## at night, where the stars still show) and thins out into the haze
## toward the horizon.
##
## With the far view on, both fade into the fog's colours as the objects
## do. Everything 3D, the game's own clouds included, is drawn over the
## backdrop as before.

const GROUND_TEXTURE := "res://textures/desert_ground.png"
const SKY_TEXTURE := "res://textures/sky_clouds.png"
# Display.lit: the floor sharper (tools/make_desert_hd.py): the ground at 2048
# with rounded stones for the fine layer, and a close-up detail map (R colour,
# G height) a few metres across, near the camera only.
const GROUND_HD_TEXTURE := "res://textures/desert_ground_hd.png"
const MICRO_TEXTURE := "res://textures/desert_micro.png"
const MICRO_TILE := 512.0  # game units across the detail map (4 Godot units; TILE_BROAD over it is whole)
const TILE_FINE := 16384.0  # game units across the ground texture, near the camera
const TILE_BROAD := TILE_FINE * 8.0  # its broad layer (the camera is kept modulo this)
const FINE_FADE := 120000.0  # game units: the fine layer is gone by here
const SKY_HEIGHT := 400000.0  # game units up to the cloud deck
const SKY_TILE := 1600000.0  # game units across the cloud texture
const SKY_FADE := 9000000.0  # game units along the ray: the deck is gone into the haze by here
const ZENITH := 0.72  # the sky colour's brightness straight up, against 1 at the horizon

const CODE := """
shader_type canvas_item;
global uniform float fog_on;
global uniform float fog_start;
global uniform float fog_end;
global uniform vec3 fog_ground;
global uniform vec3 fog_sky;
uniform sampler2D ground_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D sky_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_hd : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D micro_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float micro_tile = 4.0;
uniform vec3 hd_mean = vec3(0.73, 0.62, 0.46);
uniform bool textured = false;
uniform bool sky_textured = false;
uniform vec3 ground_col;
uniform vec3 sky_col;
uniform vec3 tex_mean = vec3(0.73, 0.62, 0.46);
uniform mat3 cam_basis;
uniform vec3 cam_rel;  // x, z modulo the broad tile; y the height (Godot units)
uniform vec2 sky_rel;  // x, z modulo the cloud tile
uniform vec2 centre;
uniform vec2 size;
uniform float focal;
uniform float tile_fine;
uniform float tile_broad;
uniform float fine_fade;
uniform float sky_height;
uniform float sky_tile;
uniform float sky_fade;
uniform float zenith;
#include "res://shaders/atmosphere.gdshaderinc"
// Display.lit: the physical sky above the horizon; below it the ground
// (textured or plain), lit as the shapes are (ground_light) and in the haze.
uniform bool modern_light = false;
uniform vec3 ground_light = vec3(1.0);

// Display.lit: the cloud deck (its cover: atm_cloud, shared with the cloud
// shadows and the stars, World viewer). It is lit from itself: the cover a little way toward the sun says how much cloud
// the light passes through first, so tops toward the sun are bright, the
// rest in the sky's light, edges against the sun shine, and a low sun colours
// it. Toward the horizon it thins into the haze.
uniform vec3 cam_world;  // the camera, Godot units (the clouds and their shadows by the world)
uniform vec3 ground_sun = vec3(0.0);  // the sun's part of ground_light, which the clouds take away

// Display.lit: the desert floor's relief, a height (Godot units, about
// metres) over the world: wind ripples (asymmetric, wandering a little),
// low dunes and rough patches from the ground texture at two scales. The sun
// lights it by its slope (ground_relief); flat ground keeps its light.
const vec2 RIPPLE_DIR = vec2(0.94, 0.34);
const float RIPPLE_LEN = 1.5;
const float RIPPLE_HIGH = 0.045;
const float DUNE_HIGH = 1.6;
// The close-up detail map: full strength to MICRO_NEAR, gone by MICRO_FAR
// (Godot units from the camera), its height MICRO_HIGH at the most.
const float MICRO_NEAR = 4.0;
const float MICRO_FAR = 28.0;
const float MICRO_HIGH = 0.025;
const float MICRO_RELIEF_NEAR = 2.0;
const float MICRO_RELIEF_FAR = 9.0;

float ripple_set(vec2 p, vec2 dir, float len, float warp) {
	float s = fract(dot(p, dir) / len + warp);
	return smoothstep(0.0, 0.72, s) * (1.0 - smoothstep(0.72, 1.0, s));
}

float ground_height(vec2 p, float ripples) {
	float warp = (texture(ground_tex, p / (tile_fine * 0.7)).g - 0.5) * 4.0;
	// Two sets a little apart, mixed by patches, and smooth stretches between.
	float mixer = texture(ground_tex, p / (tile_fine * 1.9) + vec2(0.4, 0.9)).r;
	float a = ripple_set(p, RIPPLE_DIR, RIPPLE_LEN, warp);
	float b = ripple_set(p, normalize(RIPPLE_DIR + vec2(-0.3, 0.45)), RIPPLE_LEN * 0.8, warp * 1.3);
	float patch = smoothstep(0.38, 0.72, texture(ground_tex, p / (tile_fine * 1.3) + vec2(0.7, 0.2)).b);
	float ripple = mix(a, b, smoothstep(0.35, 0.65, mixer)) * patch;
	float dune = texture(ground_tex, p / (tile_broad * 0.45) + vec2(0.13, 0.71)).r;
	float rough = texture(ground_tex, p / (tile_fine * 0.3) + vec2(0.57, 0.21)).b;
	return ripple * RIPPLE_HIGH * ripples + dune * DUNE_HIGH + rough * 0.12;
}

// The sun on the relief against flat ground (1 on the flat), fading to 1 far off.
float ground_relief(vec2 p, float dist) {
	vec3 sun = normalize(sky_sun.xyz);
	if (sun.y <= 0.0 || dist > 900.0) {
		return 1.0;
	}
	float ripples = 1.0 - smoothstep(8.0, 40.0, dist);
	float e = mix(0.12, 3.0, smoothstep(0.0, 200.0, dist));
	float dx = ground_height(p + vec2(e, 0.0), ripples) - ground_height(p - vec2(e, 0.0), ripples);
	float dz = ground_height(p + vec2(0.0, e), ripples) - ground_height(p - vec2(0.0, e), ripples);
	vec3 n = normalize(vec3(-dx / (2.0 * e), 1.0, -dz / (2.0 * e)));
	float flat_l = max(sun.y, 0.06);
	float r = clamp(max(dot(n, sun), 0.0) / flat_l, 0.0, 2.2);
	return mix(r, 1.0, smoothstep(300.0, 900.0, dist));
}

float cloud_density(vec2 p) {
	return atm_cloud(p);
}

vec3 cloud_sky(vec3 d, vec3 sky) {
	float above = sky_height - cam_rel.y;
	if (d.y <= 1e-5 || above <= 0.0) {
		return sky;
	}
	float t = above / d.y;
	float dist = t * length(d);
	vec2 p = cam_world.xz + d.xz * t;
	float dens = cloud_density(p);
	if (dens <= 0.001) {
		return sky;
	}
	vec3 sun = normalize(sky_sun.xyz);
	vec2 toward = length(sun.xz) > 1e-4 ? normalize(sun.xz) : vec2(0.0);
	float step_len = sky_tile * 0.018;
	float occ = cloud_density(p + toward * step_len) * 0.6 + cloud_density(p + toward * step_len * 2.5) * 0.4;
	float through = exp(-occ * 2.4) * (0.55 + 0.45 * (1.0 - dens));
	float day = smoothstep(-0.08, 0.06, sun.y);
	vec3 sun_col = mix(vec3(1.0, 0.42, 0.2), vec3(1.0, 0.97, 0.92), smoothstep(0.0, 0.32, sun.y));
	vec3 amb = atm_sky(vec3(0.0, 1.0, 0.0)) * 1.05 + atm_sky(normalize(vec3(d.x, 0.1, d.z))) * 0.35;
	float lining = pow(max(dot(normalize(d), sun), 0.0), 10.0) * (1.0 - dens) * 3.0;
	vec3 col = amb * (0.55 + 0.45 * (1.0 - dens)) + sun_col * day * (1.9 * through + 0.25 + lining);
	// Far away it takes the sky's colour, and at the horizon it is gone.
	col = mix(col, sky, smoothstep(0.05 * sky_fade, sky_fade, dist) * 0.85);
	float a = dens * (1.0 - smoothstep(0.35 * sky_fade, sky_fade, dist));
	return mix(sky, col, a);
}

void fragment() {
	vec4 h = texture(TEXTURE, UV);
	COLOR = h;
	vec2 px = UV * size;
	vec3 d = cam_basis * vec3((px.x - centre.x) / focal, -(px.y - centre.y) / focal, -1.0);
#ifdef MODERN_LIGHT
	if (modern_light) {
		if (d.y >= 0.0 || cam_rel.y <= 0.0) {
			COLOR.rgb = cloud_sky(d, atm_sky(normalize(d)));
		} else {
			float t = cam_rel.y / -d.y;
			vec2 hit = cam_rel.xz + d.xz * t;
			float dist = t * length(d);
			vec3 g = ground_col;
			float micro_k = 0.0;
			float micro_r = 0.0;  // the detail map's relief: 1 close by, 0 from MICRO_RELIEF_FAR
			if (textured) {
				vec3 broad = texture(ground_tex, hit / tile_broad).rgb / tex_mean;
				vec3 fine = texture(ground_hd, hit / tile_fine + vec2(0.37, 0.61)).rgb / hd_mean;
				vec3 detail = mix(broad, broad * fine, 1.0 - smoothstep(0.0, fine_fade, dist));
				// Close by, the detail map: grain, pebbles and crust over the sand.
				micro_k = 1.0 - smoothstep(MICRO_NEAR, MICRO_FAR, dist);
				detail *= 1.0 + (texture(micro_tex, hit / micro_tile).r - 0.5) * 1.5 * micro_k;
				// (only where the screen resolves it: further out it aliases into stripes)
				micro_r = 1.0 - smoothstep(MICRO_RELIEF_NEAR, MICRO_RELIEF_FAR, dist);
				g = ground_col * mix(vec3(1.0), detail, 0.85);
			}
			// The ground's light, less the sun's part where a cloud's shadow falls.
			vec2 at = cam_world.xz + d.xz * t;
			float relief = ground_relief(at, dist);
			vec3 sun_d = normalize(sky_sun.xyz);
			if (micro_r > 0.0 && sun_d.y > 0.0) {
				// The detail map's height (G) across two texels each way: its slope, the sun on it.
				float e = micro_tile * (1.5 / 2048.0);
				vec2 uv = hit / micro_tile;
				float eu = e / micro_tile;
				float hx = texture(micro_tex, uv + vec2(eu, 0.0)).g - texture(micro_tex, uv - vec2(eu, 0.0)).g;
				float hz = texture(micro_tex, uv + vec2(0.0, eu)).g - texture(micro_tex, uv - vec2(0.0, eu)).g;
				vec2 slope = vec2(hx, hz) * (2.0 * MICRO_HIGH * micro_r / (2.0 * e));
				vec3 mn = normalize(vec3(-slope.x, 1.0, -slope.y));
				relief *= clamp(max(dot(mn, sun_d), 0.0) / max(sun_d.y, 0.06), 0.0, 2.2);
			}
			float sunlit = atm_cloud_sun(vec3(at.x, 0.0, at.y)) * relief;
			g *= ground_light - ground_sun * (1.0 - sunlit);
			if (fog_on > 0.5) {
				vec4 hz = atm_haze(vec3(0.0, cam_rel.y, 0.0), vec3(d.x * t, 0.0, d.z * t));
				g = mix(g, hz.rgb, hz.a);
			}
			COLOR.rgb = g;
		}
	} else
#endif
	if (textured && distance(h.rgb, ground_col) < 0.02) {
		vec3 c = fog_on > 0.5 ? fog_ground : ground_col;
		if (d.y < -1e-5 && cam_rel.y > 0.0) {
			float t = cam_rel.y / -d.y;
			vec2 hit = cam_rel.xz + d.xz * t;
			float dist = t * length(d);
			vec3 broad = texture(ground_tex, hit / tile_broad).rgb / tex_mean;
			vec3 fine = texture(ground_tex, hit / tile_fine + vec2(0.37, 0.61)).rgb / tex_mean;
			vec3 detail = mix(broad, broad * fine, 1.0 - smoothstep(0.0, fine_fade, dist));
			vec3 g = ground_col * mix(vec3(1.0), detail, 0.85);
			if (fog_on > 0.5) {
				g = mix(g, fog_ground, smoothstep(fog_start, fog_end, dist));
			}
			c = g;
		}
		COLOR.rgb = c;
	} else if (sky_textured && distance(h.rgb, sky_col) < 0.02) {
		vec3 base = fog_on > 0.5 ? fog_sky : sky_col;
		float up = clamp(d.y / length(d), 0.0, 1.0);
		vec3 c = base * mix(1.0, zenith, pow(up, 0.7));
		float above = sky_height - cam_rel.y;
		if (d.y > 1e-5 && above > 0.0) {
			float t = above / d.y;
			float dist = t * length(d);
			vec2 hit = sky_rel + d.xz * t;
			vec2 cl = texture(sky_tex, hit / sky_tile).rg;
			float cover = cl.r * (1.0 - smoothstep(0.15 * sky_fade, sky_fade, dist));
			float lum = dot(base, vec3(0.3, 0.5, 0.2));
			float lit = clamp(lum / 0.6, 0.0, 1.0);
			vec3 cloud = mix(c, vec3(lum * 1.12 + 0.12), lit * (0.5 + 0.5 * cl.g));
			c = mix(c, cloud, cover * lit);
		}
		COLOR.rgb = c;
	}
}
"""

static var _shader: Shader
## Display.lit: the same with the modern ground and sky compiled in (the
## original's form leaves them out: they are slow to compile on some drivers).
static var _shader_lit: Shader
static var _ground: Texture2D
static var _sky: Texture2D
static var _mean := Vector3(0.73, 0.62, 0.46)
static var _ground_hd: Texture2D  # Display.lit
static var _hd_mean := Vector3(0.73, 0.62, 0.46)
static var _micro: Texture2D


## The texture at `path` with mipmaps made (the import leaves them out), and
## its mean colour.
static func load_mipmapped(path: String) -> Array:
	var t: Texture2D = load(path)
	if t == null:
		return [null, Color.GRAY]
	var img := t.get_image()
	img.decompress()
	var small: Image = img.duplicate()
	small.resize(1, 1, Image.INTERPOLATE_BILINEAR)
	var m: Color = small.get_pixel(0, 0)
	img.generate_mipmaps()
	return [ImageTexture.create_from_image(img), m]


## A material for one horizon backdrop.
static func material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
		_shader_lit = Shader.new()
		_shader_lit.code = CODE.replace("shader_type canvas_item;", "shader_type canvas_item;\n#define MODERN_LIGHT")
	if _ground == null:
		var g := load_mipmapped(GROUND_TEXTURE)
		_ground = g[0]
		var m: Color = g[1]
		_mean = Vector3(m.r, m.g, m.b)
	if _sky == null:
		_sky = load_mipmapped(SKY_TEXTURE)[0]
	if _ground_hd == null:
		var gh := load_mipmapped(GROUND_HD_TEXTURE)
		_ground_hd = gh[0]
		var mh: Color = gh[1]
		_hd_mean = Vector3(mh.r, mh.g, mh.b)
		_micro = load_mipmapped(MICRO_TEXTURE)[0]
	var mat := ShaderMaterial.new()
	mat.shader = _shader_lit if Display.lit else _shader
	var sc := WorldMap.GODOT_SCALE
	mat.set_shader_parameter("ground_tex", _ground)
	mat.set_shader_parameter("sky_tex", _sky)
	mat.set_shader_parameter("tex_mean", _mean)
	mat.set_shader_parameter("ground_hd", _ground_hd if _ground_hd != null else _ground)
	mat.set_shader_parameter("hd_mean", _hd_mean if _ground_hd != null else _mean)
	mat.set_shader_parameter("micro_tex", _micro)
	mat.set_shader_parameter("micro_tile", MICRO_TILE * sc)
	mat.set_shader_parameter("tile_fine", TILE_FINE * sc)
	mat.set_shader_parameter("tile_broad", TILE_BROAD * sc)
	mat.set_shader_parameter("fine_fade", FINE_FADE * sc)
	mat.set_shader_parameter("sky_height", SKY_HEIGHT * sc)
	mat.set_shader_parameter("sky_tile", SKY_TILE * sc)
	mat.set_shader_parameter("sky_fade", SKY_FADE * sc)
	mat.set_shader_parameter("zenith", ZENITH)
	return mat


## Each frame, for the camera on show: `centre` and `focal` in the backdrop's
## pixels (the horizon's own); `ground` and `sky` the colours the horizon
## filled with.
## Display.lit: the sun's and the sky's light on the ground (World viewer._sun_frame).
static var ground_light := Vector3.ONE
static var ground_sun := Vector3.ZERO  # the sun's part of it
static var _cover: Image  # the cloud texture, for the stars (cloud_cover_at)


## The cloud texture (mipmapped) for the global cloud_tex.
static func cloud_texture() -> Texture2D:
	if _sky == null:
		_sky = load_mipmapped(SKY_TEXTURE)[0]
	return _sky


static func _red(x: float, y: float) -> float:
	var w := _cover.get_width()
	var h := _cover.get_height()
	return _cover.get_pixel(posmod(int(floor(x * w)), w), posmod(int(floor(y * h)), h)).r


## atmosphere.gdshaderinc's atm_cloud on the CPU (nearest texel): the cover
## over world point p (Godot units) with the deck as `deck` (height, size,
## the wind's offset) and the sky's `cover`.
static func cloud_cover_at(p: Vector2, deck: Vector4, cover: float) -> float:
	if _cover == null:
		_cover = cloud_texture().get_image()
		_cover.decompress()
	var w := p + Vector2(deck.z, deck.w)
	var a := _red(w.x / deck.y, w.y / deck.y)
	var s := p + Vector2(deck.z, deck.w) * 0.6
	var q := Vector2(0.8 * s.x - 0.6 * s.y, 0.6 * s.x + 0.8 * s.y)
	var b := _red(q.x / (deck.y * 0.31) + 0.31, q.y / (deck.y * 0.31) + 0.17)
	return smoothstep(1.0 - cover - 0.12, 1.0 - cover + 0.32, a * 0.78 + b * 0.42)


static func update(mat: ShaderMaterial, cam: Camera3D, size: Vector2, centre: Vector2, focal: float,
		ground: Color, sky: Color) -> void:
	var g_on: bool = Display.ground_texture and _ground != null
	var s_on: bool = Display.sky_texture and _sky != null
	mat.set_shader_parameter("textured", g_on)
	mat.set_shader_parameter("sky_textured", s_on)
	mat.set_shader_parameter("modern_light", Display.lit)
	var want := _shader_lit if Display.lit else _shader
	if mat.shader != want:
		mat.shader = want  # its parameters stay with the material
	if not g_on and not s_on and not Display.lit:
		return
	var t := cam.global_transform
	var sc := WorldMap.GODOT_SCALE
	var broad := TILE_BROAD * sc
	var deck := SKY_TILE * sc
	mat.set_shader_parameter("cam_basis", t.basis)
	mat.set_shader_parameter("cam_rel", Vector3(fposmod(t.origin.x, broad), t.origin.y, fposmod(t.origin.z, broad)))
	mat.set_shader_parameter("sky_rel", Vector2(fposmod(t.origin.x, deck), fposmod(t.origin.z, deck)))
	mat.set_shader_parameter("centre", centre)
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("focal", focal)
	mat.set_shader_parameter("ground_col", Vector3(ground.r, ground.g, ground.b))
	mat.set_shader_parameter("sky_col", Vector3(sky.r, sky.g, sky.b))
	mat.set_shader_parameter("ground_light", ground_light)
	mat.set_shader_parameter("ground_sun", ground_sun)
	mat.set_shader_parameter("cam_world", t.origin)
