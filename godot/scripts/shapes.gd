class_name Shapes
extends RefCounted
## The game's 3D shape table (208 shapes) inside AG2.EXE. See docs/FORMATS.md.
##
## Shape record (all offsets relative to the record start):
##   +0x00  8 words   offsets of 8 draw lists (same faces, different draw order)
##   +0x10  word      offset of the vertex table
##   +0x14  word      negative: vertices are 3 x int16; otherwise 3 x int32
##   draw list: vertex offsets (>= 0) to transform, then face offsets (< 0,
##              relative to the address after the word), then one word >= 0
##   face:      word n, word front colour, word back colour, n+1 vertex offsets
## Vertex offsets are in steps of 6 (doubled for the int32 tables).
## Colour word: bits 10-13 palette index, bits 2-4 fill mode, 0 = not drawn.
## Game axes are x right, y down, z forward; Godot gets (x, -y, -z).

const TABLE := 0x2B4DA


class Face:
	var front := 0
	var back := 0
	var idx := PackedInt32Array()


class Shape:
	var addr := 0
	var wide := false
	var verts := {}  # vertex offset -> Vector3 (Godot axes)
	var faces: Array[Face] = []
	var radius := 0.0


static func load_all(exe: AmigaExe) -> Array[Shape]:
	var out: Array[Shape] = []
	var a := TABLE
	while exe.s16(a) >= 0 and a < 0x53000:
		out.append(_parse(exe, a))
		var p := a + exe.s16(a + 0xE)
		while exe.s16(p) >= 0:
			p += 2
		while exe.s16(p) < 0:
			p += 2
		a = p + 2
	return out


static func _parse(exe: AmigaExe, a: int) -> Shape:
	var s := Shape.new()
	s.addr = a
	s.wide = exe.s16(a + 0x14) >= 0
	var vt := a + exe.s16(a + 0x10)
	var seen := {}
	for k in 8:
		var p := a + exe.s16(a + 2 * k)
		while exe.s16(p) >= 0:
			p += 2
		while exe.s16(p) < 0:
			var f := p + 2 + exe.s16(p)
			p += 2
			if seen.has(f):
				continue
			seen[f] = true
			var face := Face.new()
			face.front = exe.u16(f + 2)
			face.back = exe.u16(f + 4)
			for i in exe.s16(f) + 1:
				var o := exe.s16(f + 6 + 2 * i)
				face.idx.append(o)
				if not s.verts.has(o):
					var v: Vector3
					if s.wide:
						v = Vector3(exe.s32(vt + o * 2), -exe.s32(vt + o * 2 + 4), -exe.s32(vt + o * 2 + 8))
					else:
						v = Vector3(exe.s16(vt + o), -exe.s16(vt + o + 2), -exe.s16(vt + o + 4))
					s.verts[o] = v
					s.radius = maxf(s.radius, v.length())
			s.faces.append(face)
	return s


## The shape with only the faces of draw list k (0-7). The game draws one
## list per object; for the objects drawn without a matrix (a6 = -1, 0x1F636)
## it picks it by the camera's octant: k = 4 (x >= 0) + 2 (y >= 0) + (z >= 0)
## of the object's position less the camera's (game axes). The port merges
## all eight lists except where this is used (the lift shafts).
static func for_list(exe: AmigaExe, s: Shape, k: int) -> Shape:
	var out := Shape.new()
	out.addr = s.addr
	out.wide = s.wide
	out.verts = s.verts
	out.radius = s.radius
	var wanted := {}
	var p := s.addr + exe.s16(s.addr + 2 * k)
	while exe.s16(p) >= 0:
		p += 2
	while exe.s16(p) < 0:
		wanted[p + 2 + exe.s16(p)] = true
		p += 2
	# _parse appends faces in first-seen order over the lists: walk them again.
	var seen := {}
	var i := 0
	for kk in 8:
		var q := s.addr + exe.s16(s.addr + 2 * kk)
		while exe.s16(q) >= 0:
			q += 2
		while exe.s16(q) < 0:
			var f := q + 2 + exe.s16(q)
			q += 2
			if seen.has(f):
				continue
			seen[f] = true
			if wanted.has(f):
				out.faces.append(s.faces[i])
			i += 1
	return out


static func colour_index(word: int) -> int:
	return (word >> 10) & 15


## The fill routine (bits 2-4, jump table 0x87A4) of a colour word. Routines
## 1, 4, 5 and 7 write planes 0-3 only, each chosen by a bit of the word
## (plane 0 bit 0, 1 bit 1, 2 bit 14, 3 bit 15); planes not chosen, and plane
## 4, keep what was on the screen. d5 is the face's lowest screen row.
##   0  solid: the colour (bits 10-13)
##   1  two-row dither (0x8BE8): each chosen plane takes, on the rows of d5's
##      parity, the word at a5 + 8p - 2, on the others a5 + 8p - 4, with a5 =
##      0x2941E + (word & 0x3FE0) + 2 (d5 & 1).
##   4  pattern (0x99B2): each chosen plane takes a word a row, going up from
##      d5: a5 + 0x40p - 2 - 2j for the row j above d5, a5 = 0x2883A +
##      (word & 0x3FE0) + 2 (d5 & 15) (so a face reaching above its own band
##      of 16 rows reads on into the words before).
##   5  two-row stipple (0x9E56, the clouds): a mask word as routine 1 rows it,
##      from 0x2820E + ((word & 0x3E0) >> 2) + 2 (d5 & 1); where set the chosen
##      planes are set or cleared by bits 10-13, elsewhere the screen is left.
##   7  stipple (0xA7E8, the smoke too): as 5 with a mask word a row as
##      routine 4 rows it, from 0x2837A + (word & 0x3E0) + 2 (d5 & 15).
## The words line up with the screen's 16-pixel words. The shader below does
## all of this from the game's memory (`pattern_words`); planes the face does
## not write are taken as 0, except for the clouds (routine 5), which are taken
## from the sky (colour 9) that is behind them: their faces (0xC417 above,
## 0x8414 below, which clears plane 3 only) both come out colour 1, white by
## day. `fill` gives each word's commonest colour, for the vertex colour.
static var patterns: AmigaExe = null
const PLANE_SELECT := [0x0001, 0x0002, 0x4000, 0x8000]  # which planes routines 4, 5 and 7 write
const SKY := 9
static var _fills := {}


static func fill(word: int) -> Array:
	if _fills.has(word):
		return _fills[word]
	var r := [colour_index(word), colour_index(word), 0.0]
	var e := patterns
	var kind := (word >> 2) & 7
	if e != null and kind == 1:
		# As the shader reads 0x8BE8 (d5 even): planes 0-3 as PLANE_SELECT
		# chooses them, the word at a5 + 8p - 2 on one row, a5 + 8p - 4 on the
		# other. (Before milestone 67 this took word bits 0-4 as the planes,
		# bits 2-4 being the routine: right for the commonest colour of most
		# faces, wrong for the second.)
		var base := 0x2941E + (word & 0x3FE0)
		var count := {}
		for off in [-2, -4]:
			for x in 16:
				var c := 0
				for p in 4:
					if word & PLANE_SELECT[p] and e.u16(base + 8 * p + off) & (0x8000 >> x):
						c |= 1 << p
				count[c] = count.get(c, 0) + 1
		var ks := count.keys()
		ks.sort_custom(func(x, y): return count[x] > count[y])
		if ks.size() == 1:
			r = [ks[0], ks[0], 0.0]
		else:
			r = [ks[0], ks[1], float(count[ks[1]]) / float(count[ks[0]] + count[ks[1]])]
	elif e != null and kind == 4:
		var base := 0x2883A + (word & 0x3FE0)
		var count := {}
		for row in 16:
			for x in 16:
				var c := 0
				for p in 4:
					if word & PLANE_SELECT[p] and e.u16(base + 0x40 * p + row * 2) & (0x8000 >> x):
						c |= 1 << p
				count[c] = count.get(c, 0) + 1
		var ks := count.keys()
		ks.sort_custom(func(x, y): return count[x] > count[y])
		if ks.size() == 1:
			r = [ks[0], ks[0], 0.0]
		else:
			r = [ks[0], ks[1], float(count[ks[1]]) / float(count[ks[0]] + count[ks[1]])]
	elif e != null and kind == 5:
		var off := 0x2820E + ((word & 0x3E0) >> 2)
		var bits := 0
		for row in 2:
			var w := e.u16(off + row * 2)
			for x in 16:
				if w & (0x8000 >> x):
					bits += 1
		var c := SKY  # the planes it does not write keep what is behind: the sky
		for p in 4:
			if word & PLANE_SELECT[p]:
				c = (c & ~(1 << p)) | ((1 << p) if word & (0x400 << p) else 0)
		if bits > 0 and bits < 32:
			r = [c, c, -float(bits) / 32.0]
		elif bits >= 32:
			r = [c, c, 0.0]
	elif e != null and kind == 7:
		var off := 0x2837A + (word & 0x3E0)
		var bits := 0
		for row in 16:
			var w := e.u16(off + row * 2)
			for x in 16:
				if w & (0x8000 >> x):
					bits += 1
		var c := 0
		for p in 4:
			if word & PLANE_SELECT[p] and word & (0x400 << p):
				c |= 1 << p
		if bits > 0 and bits < 256:
			r = [c, c, -float(bits) / 256.0]
		elif bits >= 256:
			r = [c, c, 0.0]
	_fills[word] = r
	return r


## The world's shapes are drawn with this: flat colour, or the game's own fill
## patterns read from its memory (see `fill`), lined up as the blitter lines
## them up: x by the screen's 16-pixel words, y by the face's lowest screen
## row d5, which the vertex shader works out from the face's corners (the
## first four; faces of five or six corners use those). Surfaces (roads,
## fields) go in a later pass without writing depth, in the order given, so
## overlapping ones cannot flicker.
const PATTERN_BASE := 0x27E00  # the words from here are the texture `pattern_words`
const PATTERN_END := 0x2D400
const _SHADER := """
shader_type spatial;
render_mode unshaded, cull_back%s;
varying flat vec2 fill_mode;
varying flat float bottom_row;
varying vec3 view_at;  // the fragment's place in the view, for its screen row and column
varying flat vec2 focal;  // the projection's x and y scale (the renderer may flip y: taken unsigned)
// F8's view level: past draw_limit from the camera the object is not drawn
// (the shape's +$28, set at 0xBA44); 0 (not a map object) has no limit. It is a
// uniform of each map shape's own material (World viewer._apply_view_level):
// per-instance custom data turned the vertex colours black in the
// compatibility renderer.
uniform float draw_limit = 0.0;
// F8's cells (0x1C756): map objects are drawn only in the first near_n cells
// of the spiral 0x1C688 round the camera's cell; ground surfaces and clouds
// also in the next far_n (0x1C888 set: 0x1C9C6 skips the rest). map_kind: 0
// not a map object, 1 scenery or structure, 2 surface, 3 cloud.
uniform int map_kind = 0;
// Port (Display.lit): explosions and bolts shine (World viewer._glow_material).
uniform float glow = 0.0;
uniform int near_n = 37;
uniform int far_n = 0;
// The game's memory from 0x27E00 as words (R high byte, G low), 256 a row,
// and the world palette (32 colours).
uniform sampler2D pattern_words : filter_nearest;
uniform sampler2D palette_colours : source_color, filter_nearest;
varying float far_away;
// Port (Display.rock_texture): the hills textured in place of their dither.
// The face's colour is its fill's two colours mixed in their share (CUSTOM0.z:
// first + 32 second, w: the share), from the palette as it is now; on it a
// detail texture projected from three sides in world space (R sandstone
// beds, G cracked rock, B scree), each hill mixing them its own way from
// where it stands, with scree gathering toward its foot.
uniform float terrain = 0.0;
uniform sampler2D rock_tex : filter_linear_mipmap, repeat_enable;
uniform float rock_tile = 90.0;  // Godot units across the texture
uniform float scree_top = 30.0;  // Godot units up: scree below
// Port (the modern look, Display.lit): the hills' detail at 2048 (tools/
// make_rock_hd.py, the same channels), a finer layer of it near the camera,
// and the face's light bent by it (a bump from the texture's slope).
uniform sampler2D rock_hd : filter_linear_mipmap_anisotropic, repeat_enable;
#define ROCK_BUMP 1.6
varying flat vec2 mix_info;
varying flat vec3 obj_at;
// Port (Display.ground_texture): the ground surfaces textured in place of
// their dither and plain colours (surface_tex: R tarmac, G water ripples,
// B blotches). surface_kind 1 roads and runways (the markings, colour 1,
// barely touched), 2 water (two ripple samples drifting against each other),
// 3 ground patches and 4 pads (the fill's two colours meet in blotches in
// the dither's share, so a 50/50 dither becomes half and half in patches;
// two far apart give their mixed tone instead).
uniform int surface_kind = 0;
uniform sampler2D surface_tex : filter_linear_mipmap, repeat_enable;
uniform float surface_tile = 120.0;  // Godot units across the texture
// Port (Display.structure_texture): the structures textured in place of
// their dither (structure_tex: R concrete panels, G metal plate, B
// corrugated sheet), projected from three sides in world space. Each face
// by what it looks like: grey walls and floors concrete, grey roofs
// (facing up, above the ground) corrugated sheet, coloured faces painted plate, near-black ones (doors, windows,
// vents) dark metal; structure 2 (the small ones) all metal. A dithered
// face takes its mixed tone.
uniform int structure = 0;
uniform sampler2D structure_tex : filter_linear_mipmap, repeat_enable;
uniform float structure_tile = 18.0;  // Godot units across the texture
// Port (Display.vehicle_texture): the vehicles (ours and the enemy's)
// textured in place of their dither, in the model's own space so the detail
// rides with it. Blue faces (colours 9 and 12: canopies, windows) are glass:
// darkened, reflecting a sky-to-ground gradient by the view, with a
// highlight; near-black faces (tracks, tyres, vents, barrels) dark rubber
// and metal; the rest metal plate (structure_tex G, smaller) with a soft
// sheen. A dithered face takes its mixed tone.
uniform int vehicle = 0;
uniform float vehicle_tile = 650.0;  // game units (the model's own) across the texture
varying vec3 local_at;
// A lift shaft is seen only through its mouth (a square on the ground, centre
// and half side in Godot units, 0 = no mouth): the game's painter covers the
// rest with ground-coloured faces (World viewer.PIT_TYPES).
uniform vec3 mouth = vec3(0.0);
varying vec3 world_at;
// The lifts below the ground (x, z, half side; 0 when up): the game draws a
// lift after the ground surfaces, so a road or runway does not cover the
// shaft. Map faces lying on the ground leave those squares alone.
%s
const float CELL = 4096.0;  // 0x80000 game units
const int RANK[49] = int[49](99, 99, 34, 35, 36, 99, 99, 99, 23, 17, 18, 19, 24, 99, 33, 16, 6, 7, 8, 20, 25, 32, 15, 5, 0, 1, 9, 26, 31, 14, 4, 3, 2, 10, 27, 99, 22, 13, 12, 11, 21, 99, 99, 99, 30, 29, 28, 99, 99);
const int SKY = 9;
// The screen row of a point in view space (y up, looking along -z), row 0 at the top.
float row_of(vec3 v, float fy, float h) {
	if (v.z >= 0.0) {
		return h - 1.0;
	}
	return floor((1.0 - fy * v.y / -v.z) * 0.5 * h);
}
void vertex() {
	fill_mode = CUSTOM0.xy;
	mix_info = CUSTOM0.zw;
	bottom_row = 0.0;
	view_at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	focal = vec2(abs(PROJECTION_MATRIX[0][0]), abs(PROJECTION_MATRIX[1][1]));
	if (CUSTOM0.x > 0.5) {
		// d5 (0x8818): the face's lowest row on the screen, clipped to the window.
		// In original pixels: a render target finer than the Amiga's keeps the
		// patterns at the size of its pixels (Display, pixel_scale).
		float h = VIEWPORT_SIZE.y / pixel_scale;
		float fy = focal.y;
		mat4 mv = MODELVIEW_MATRIX;
		float r = max(max(row_of((mv * vec4(CUSTOM1.xyz, 1.0)).xyz, fy, h),
				row_of((mv * vec4(CUSTOM1.w, CUSTOM2.xy, 1.0)).xyz, fy, h)),
			max(row_of((mv * vec4(CUSTOM2.zw, CUSTOM3.x, 1.0)).xyz, fy, h),
				row_of((mv * vec4(CUSTOM3.yzw, 1.0)).xyz, fy, h)));
		bottom_row = clamp(r, 0.0, h - 1.0);
	}
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_at = VERTEX;
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	obj_at = o;
#ifdef LIT
	// Lit (Display.lit): the view's camera, not the pass's (the sun's shadow
	// pass has its own).
	vec3 cam_at = view_camera;
#else
	vec3 cam_at = CAMERA_POSITION_WORLD;
#endif
	// 0x1F566: the object's offset from the camera, each axis against +$28.
	vec3 a = abs(o - cam_at);
	far_away = draw_limit > 0.0 && max(max(a.x, a.y), a.z) > draw_limit ? 1.0 : 0.0;
	if (map_kind > 0) {
		int dx = int(floor(o.x / CELL)) - int(floor(cam_at.x / CELL));
		int dz = int(floor(-o.z / CELL)) - int(floor(-cam_at.z / CELL));
		int r = 99;
		if (abs(dx) <= 3 && abs(dz) <= 3) {
			r = RANK[(dx + 3) * 7 + dz + 3];
		}
		if (!(r < near_n || (map_kind >= 2 && r < near_n + far_n))) {
			far_away = 1.0;
		}
	}
	// Port: in the far view the game's limits give way to one distance; past
	// it the fog has hidden the object anyway.
	if (fog_on > 0.5) {
		far_away = length(o - cam_at) > fog_end * 1.5 ? 1.0 : 0.0;
	}
}
bool in_lift_mouth(vec2 p) {
	vec4 m[%d] = vec4[%d](%s);
	for (int i = 0; i < %d; i++) {
		if (m[i].z > 0.0 && abs(p.x - m[i].x) < m[i].z && abs(p.y - m[i].y) < m[i].z) {
			return true;
		}
	}
	return false;
}
int word_at(int addr) {
	int i = (addr - %d) >> 1;
	if (i < 0) {
		return 0;
	}
	vec2 t = texelFetch(pattern_words, ivec2(i & 255, i >> 8), 0).rg;
	return int(t.r * 255.0 + 0.5) * 256 + int(t.g * 255.0 + 0.5);
}
int pixel(int w, int x) {
	return (w >> (15 - (x & 15))) & 1;
}
bool chosen(int w, int p) {
	int b = p == 0 ? 1 : (p == 1 ? 2 : (p == 2 ? 0x4000 : 0x8000));
	return (w & b) != 0;
}
void fragment() {
	float rock_bump = 0.0;  // lit: the hills' relief (Godot units)
	if (far_away > 0.5) {
		discard;
	}
	// The ground's surfaces inside an open lift mouth are cut away. And as the
	// ground (the backdrop) has no depth, what is under ground level (by more
	// than 0.06: the lifts' platforms sit just under it) shows only through an
	// open mouth: the platform on its way down, the vehicle on it. One test of
	// the mouths serves both.
	{
		vec3 cam = CAMERA_POSITION_WORLD;
		bool on_ground = map_kind > 0 && abs(world_at.y) < 0.05;
		bool under = mouth.z <= 0.0 && world_at.y < -0.06 && cam.y > 0.0;
		if (on_ground || under) {
			vec2 p = world_at.xz;
			if (under) {
				p = cam.xz + (world_at.xz - cam.xz) * (cam.y / max(cam.y - world_at.y, 1e-4));
			}
			if (in_lift_mouth(p) == on_ground) {
				discard;
			}
		}
	}
	if (mouth.z > 0.0) {
		vec3 cam = CAMERA_POSITION_WORLD;
		float t = cam.y / max(cam.y - world_at.y, 1e-4);
		vec2 q = cam.xz + (world_at.xz - cam.xz) * t;
		if (cam.y <= 0.0 || abs(q.x - mouth.x) > mouth.z || abs(q.y - mouth.y) > mouth.z) {
			discard;
		}
	}
	vec3 c = COLOR.rgb;
	int mode = int(fill_mode.x + 0.5);
	// (Faces only: a line has no fill word, which is never 0 on a face.)
	bool face = fill_mode.y > 0.5;
	if (vehicle > 0 && face && mode != 5 && mode != 7) {
		int pk = int(mix_info.x + 0.5);
		int ia = pk & 31;
		int ib = (pk >> 5) & 31;
		vec3 ca = texelFetch(palette_colours, ivec2(ia, 0), 0).rgb;
		vec3 cb = texelFetch(palette_colours, ivec2(ib, 0), 0).rgb;
		float share = clamp(mix_info.y, 0.0, 1.0);
		vec3 base = mix(ca, cb, share);
		vec3 ln = normalize(cross(dFdx(local_at), dFdy(local_at)));
		vec3 an = abs(ln);
		vec3 tw = pow(an, vec3(4.0));
		tw /= tw.x + tw.y + tw.z;
		vec3 q = local_at / vehicle_tile;
		vec3 g = texture(structure_tex, q.zy).rgb * tw.x + texture(structure_tex, q.xz).rgb * tw.y
			+ texture(structure_tex, q.xy).rgb * tw.z;
		// the world normal and the view, for the glass and the sheen
		vec3 wn = normalize(cross(dFdx(world_at), dFdy(world_at)));
		vec3 v = normalize(-VERTEX);  // to the eye, in view space
		vec3 vn = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		if (dot(vn, v) < 0.0) vn = -vn;
		float facing = clamp(dot(vn, v), 0.0, 1.0);
		vec3 up_v = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		float glass_share = (ia == 9 || ia == 12 ? 1.0 - share : 0.0) + (ib == 9 || ib == 12 ? share : 0.0);
		float lum = dot(base, vec3(0.3, 0.5, 0.2));
		if (glass_share > 0.45) {
			vec3 r = reflect(-v, vn);
			float sky = clamp(dot(r, up_v) * 0.5 + 0.5, 0.0, 1.0);
			vec3 env = mix(base * 0.3, base * 1.15 + vec3(0.1), smoothstep(0.35, 0.75, sky));
			float fres = 0.3 + 0.7 * pow(1.0 - facing, 3.0);
			c = mix(base * 0.38, env, fres);
			// a highlight sweeping across the pane
			float band = smoothstep(0.92, 1.0, sin((q.x + q.y * 0.6 + q.z) * 9.0) * 0.5 + 0.5);
			c += vec3(0.18) * band * (0.4 + 0.6 * fres);
		} else if (lum < 0.09) {
			c = base + vec3(0.04 + (g.r - 0.5) * 0.08);
		} else {
			c = base * (1.0 + (g.g - 0.5) * 0.75);
			// a soft sheen from a light up and over the shoulder
			vec3 l = normalize((VIEW_MATRIX * vec4(0.4, 0.8, 0.3, 0.0)).xyz);
			float spec = pow(clamp(dot(reflect(-l, vn), v), 0.0, 1.0), 10.0);
			c += vec3(spec * 0.2);
		}
	} else if (structure > 0 && face && mode != 5 && mode != 7) {
		int pk = int(mix_info.x + 0.5);
		vec3 ca = texelFetch(palette_colours, ivec2(pk & 31, 0), 0).rgb;
		vec3 cb = texelFetch(palette_colours, ivec2((pk >> 5) & 31, 0), 0).rgb;
		vec3 base = mix(ca, cb, clamp(mix_info.y, 0.0, 1.0));
		vec3 n = abs(normalize(cross(dFdx(world_at), dFdy(world_at))));
		vec3 tw = pow(n, vec3(4.0));
		tw /= tw.x + tw.y + tw.z;
		vec3 q = world_at / structure_tile;
		// sides: u along the wall, v down it (so the stains and ribs run down)
		vec3 g = texture(structure_tex, vec2(q.z, -q.y)).rgb * tw.x + texture(structure_tex, q.xz).rgb * tw.y
			+ texture(structure_tex, vec2(q.x, -q.y)).rgb * tw.z;
		float sat = max(base.r, max(base.g, base.b)) - min(base.r, min(base.g, base.b));
		float lum = dot(base, vec3(0.3, 0.5, 0.2));
		bool roof = n.y > 0.7 && world_at.y > structure_tile * 0.12;  // (a floor on the ground is concrete)
		if (lum < 0.09) {
			// doors, windows, vents: dark metal with a little sheen
			c = base + vec3(0.05 + (g.g - 0.5) * 0.1);
		} else if (structure == 2 || sat > 0.15) {
			float d = roof ? g.b : g.g;
			c = base * (1.0 + (d - 0.5) * 0.55) + vec3(max(d - 0.75, 0.0) * 0.25);
		} else if (roof) {
			c = base * (1.0 + (g.b - 0.5) * 0.6);
		} else {
			c = base * (1.0 + (g.r - 0.5) * 0.6);
		}
	} else if (surface_kind > 0 && face && mode != 5 && mode != 7) {
		int pk = int(mix_info.x + 0.5);
		int ia = pk & 31;
		vec3 ca = texelFetch(palette_colours, ivec2(ia, 0), 0).rgb;
		vec3 cb = texelFetch(palette_colours, ivec2((pk >> 5) & 31, 0), 0).rgb;
		float share = clamp(mix_info.y, 0.0, 1.0);
		vec2 q = world_at.xz / surface_tile;
		vec3 g = texture(surface_tex, q).rgb;
		vec3 g2 = texture(surface_tex, q * 4.3 + vec2(0.31, 0.77)).rgb;
		if (surface_kind == 1) {
			vec3 base = mix(ca, cb, share);
			float d = g.r * 0.6 + g2.r * 0.4;
			float k = ia == 1 ? 0.25 : 1.0;  // the markings: worn paint
			c = base * (1.0 + (d - 0.5) * 0.6 * k) + vec3(0.11 + (d - 0.5) * 0.14) * k;
		} else if (surface_kind == 2) {
			vec3 base = mix(ca, cb, share);
			float r1 = texture(surface_tex, q * 1.7 + vec2(TIME * 0.011, TIME * 0.004)).g;
			float r2 = texture(surface_tex, q * 2.3 + vec2(-TIME * 0.006, TIME * 0.009)).g;
			float r = (r1 + r2) * 0.5;
			c = base * (0.82 + 0.4 * r) + vec3(pow(clamp(r * 1.25 - 0.3, 0.0, 1.0), 6.0) * 0.35);
		} else {
			float b = g.b * 0.7 + g2.b * 0.3;
			float edge = surface_kind == 3 ? 0.06 : 0.03;
			float t = share <= 0.0 ? 0.0 : smoothstep(0.5 - edge, 0.5 + edge, b + share - 0.5);
			// Two colours far apart (black and white, say) were a dither for the
			// tone between: that tone, with grain; close ones meet in blotches.
			float blotch = 1.0 - smoothstep(0.14, 0.24, distance(ca, cb));
			c = mix(mix(ca, cb, share), mix(ca, cb, t), blotch);
			if (surface_kind == 3) {
				// a broad wash and a finer grain, stronger on a single colour
				float solid = share <= 0.0 ? 1.0 : 0.4;
				c *= 1.0 + ((g.b - 0.5) * 0.3 + (g2.r - 0.5) * 0.35) * (0.6 + solid);
			} else {
				c *= 1.0 + (g.r - 0.5) * 0.45 + (g2.r - 0.5) * 0.2;
			}
		}
	} else if (terrain > 0.5 && face && mode != 5 && mode != 7) {
		int pk = int(mix_info.x + 0.5);
		vec3 ca = texelFetch(palette_colours, ivec2(pk & 31, 0), 0).rgb;
		vec3 cb = texelFetch(palette_colours, ivec2((pk >> 5) & 31, 0), 0).rgb;
		vec3 base = mix(ca, cb, clamp(mix_info.y, 0.0, 1.0));
		vec3 n = abs(normalize(cross(dFdx(world_at), dFdy(world_at))));
		vec3 tw = pow(n, vec3(4.0));
		tw /= tw.x + tw.y + tw.z;
		vec3 q = world_at / rock_tile;
#ifdef LIT
		vec3 g = texture(rock_hd, q.zy).rgb * tw.x + texture(rock_hd, q.xz).rgb * tw.y
			+ texture(rock_hd, q.xy).rgb * tw.z;
		// The finer layer: the texture again at 1/7 the size (turned, so
		// the two don't line up), fading out from 25 to 120 units away.
		float near_k = 1.0 - smoothstep(25.0, 120.0, length(world_at - view_camera));
		if (near_k > 0.0) {
			vec3 q2 = world_at * (7.0 / rock_tile);
			vec3 g2 = texture(rock_hd, q2.yz + 0.37).rgb * tw.x + texture(rock_hd, q2.zx + 0.61).rgb * tw.y
				+ texture(rock_hd, q2.yx + 0.13).rgb * tw.z;
			g = mix(g, g + (g2 - 0.5) * 0.4, near_k);
		}
#else
		vec3 g = texture(rock_tex, q.zy).rgb * tw.x + texture(rock_tex, q.xz).rgb * tw.y
			+ texture(rock_tex, q.xy).rgb * tw.z;
#endif
		// Each hill its own mix (from where it stands), scree toward the foot.
		vec2 h = fract(sin(vec2(dot(obj_at.xz, vec2(12.9898, 78.233)), dot(obj_at.xz, vec2(39.346, 11.135)))) * 43758.5453);
		vec3 k = vec3(0.25 + 1.2 * h.x, 0.25 + 1.0 * h.y, 0.3);
		k.z += 1.6 * (1.0 - smoothstep(0.0, scree_top, world_at.y)) + 0.8 * tw.y;
		k /= k.x + k.y + k.z;
		float d = dot(k, g);
#ifdef LIT
		// (the scree's grit gives less relief than the beds and cracks)
		vec3 kb = k * vec3(1.0, 1.0, 0.3);
		rock_bump = (dot(kb, g) - 0.5 * (kb.x + kb.y + kb.z)) * ROCK_BUMP;
#endif
		c = base * (1.0 + (d - 0.5) * 1.1);
		// the sandstone beds a little warmer, the scree a little paler
		c *= mix(vec3(1.0), vec3(1.05, 0.99, 0.93), k.x * (g.r - 0.3));
		c = mix(c, c * vec3(1.03, 1.02, 1.0), k.z * 0.5);
	} else if (mode > 0) {
		int w = int(fill_mode.y + 0.5);
		vec2 ndc = focal * view_at.xy / -view_at.z;
		int x = int(floor((ndc.x + 1.0) * 0.5 * VIEWPORT_SIZE.x / pixel_scale));
		int y = int(floor((1.0 - ndc.y) * 0.5 * VIEWPORT_SIZE.y / pixel_scale));
		int d5 = int(bottom_row + 0.5);
		int j = d5 - y;
		int idx = 0;
		if (mode == 1) {
			// 0x8BE8: two blits a plane, every other row: rows of d5's parity get
			// the word at a5 + 8p - 2, the others a5 + 8p - 4.
			int a5 = 0x2941E + (w & 0x3FE0) + 2 * (d5 & 1);
			int off = ((y & 1) == (d5 & 1)) ? -2 : -4;
			for (int p = 0; p < 4; p++) {
				if (chosen(w, p)) {
					idx |= pixel(word_at(a5 + 8 * p + off), x) << p;
				}
			}
		} else if (mode == 4) {
			// 0x99B2: a word a row, going up from d5: a5 + 0x40p - 2 - 2j.
			int a5 = 0x2883A + (w & 0x3FE0) + 2 * (d5 & 15);
			for (int p = 0; p < 4; p++) {
				if (chosen(w, p)) {
					idx |= pixel(word_at(a5 + 0x40 * p - 2 - 2 * j), x) << p;
				}
			}
		} else {
			// 0xA7E8 (7): a mask word a row as above; 0x9E56 (5): two, as 0x8BE8.
			// Where it is set the chosen planes are set or cleared by bits 10-13.
			int m;
			if (mode == 7) {
				m = word_at(0x2837A + (w & 0x3E0) + 2 * (d5 & 15) - 2 - 2 * j);
			} else {
				int a5 = 0x2820E + ((w & 0x3E0) >> 2) + 2 * (d5 & 1);
				m = word_at(a5 + (((y & 1) == (d5 & 1)) ? -2 : -4));
			}
			if (pixel(m, x) == 0) {
				discard;
			}
			int keep = mode == 5 ? SKY : 0;
			int sel = 0;
			for (int p = 0; p < 4; p++) {
				if (chosen(w, p)) {
					sel += 1 << p;
				}
			}
			idx = (keep - (keep & sel)) + (((w >> 10) & 15) & sel);
		}
		c = texelFetch(palette_colours, ivec2(idx, 0), 0).rgb;
	}
	if (fog_on > 0.5) {
		// Port: the far view's fog. With distance the colour goes over to the
		// backdrop behind it (the horizon, 0x6BE): the ground's colour below
		// the game's horizon line, the sky's above, so far things fade into
		// the scenery instead of appearing at a limit.
#ifdef LIT
		// Lit: height fog in the sky's colour (atmosphere.gdshaderinc), laid
		// over the light.
		vec4 hz = atm_haze(CAMERA_POSITION_WORLD, world_at);
		EMISSION = hz.rgb * hz.a;
		c *= 1.0 - hz.a;
#else
		vec3 d = world_at - CAMERA_POSITION_WORLD;
		float f = smoothstep(fog_start, fog_end, length(d));
		vec3 back = d.y < -horizon_slope * length(d.xz) ? fog_ground : fog_sky;
		c = mix(c, back, f);
#endif
	}
	ALBEDO = c;
#ifdef LIT
	// Port (Display.lit, trial): flat faces lit by the sun, the face's
	// direction from the screen-space slopes, turned toward the camera.
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	n = dot(n, -VERTEX) < 0.0 ? -n : n;
	if (rock_bump != 0.0) {
		// The hills' detail as relief (a height in Godot units): the face's
		// direction bent by its slope across the screen (surface gradient).
		vec3 dpx = dFdx(VERTEX);
		vec3 dpy = dFdy(VERTEX);
		vec3 r1 = cross(dpy, n);
		vec3 r2 = cross(n, dpx);
		float det = dot(dpx, r1);
		vec3 grad = sign(det) * (dFdx(rock_bump) * r1 + dFdy(rock_bump) * r2);
		n = normalize(abs(det) * n - grad);
	}
	NORMAL = n;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	if (map_kind == 3 || glow > 0.0) {
		// Clouds are not lit: their colour as it is. Explosions and bolts
		// (glow) give light: brighter than white, for the renderer's glow.
		EMISSION += ALBEDO * max(glow, 1.0);
		ALBEDO = vec3(0.0);
	}
#endif%s
}
"""
const LIFT_MOUTHS := 9  # global shader parameters lift_mouth_0.. (project.godot [shader_globals])
static var _pattern_tex: ImageTexture


## Port (Display.lit, a trial of a modern look): meshes built while this is
## set get the lit form of the shader (the original's flat colours are the
## other form, unchanged); the 3D view rebuilds its meshes when it changes.
static var lit := false
const LIGHT_SCALE := "1.0 / 3.14159265"  # the lit form's own light(): Godot's Lambert
static var _lit_solid: ShaderMaterial
static var _lit_surface_shader: Shader


static func _shader_code(render: String, alpha: String, with_light := false) -> String:
	var decl := "global uniform float pixel_scale;\nglobal uniform vec3 view_camera;\n"
	# Port: the far view's fog (World viewer._apply_view_level, _fog_frame).
	decl += "global uniform float fog_on;\nglobal uniform float fog_start;\nglobal uniform float fog_end;\n"
	decl += "global uniform vec3 fog_sky;\nglobal uniform vec3 fog_ground;\nglobal uniform float horizon_slope;\n"
	var names := []
	for i in LIFT_MOUTHS:
		decl += "global uniform vec4 lift_mouth_%d;\n" % i
		names.append("lift_mouth_%d" % i)
	var code: String = _SHADER % [render, decl, LIFT_MOUTHS, LIFT_MOUTHS, ", ".join(names), LIFT_MOUTHS, PATTERN_BASE, alpha]
	if with_light:
		code = code.replace("render_mode unshaded, cull_back", "render_mode cull_back").replace(
			"shader_type spatial;\n", "shader_type spatial;\n#define LIT\n").replace(
			"global uniform float horizon_slope;\n",
			"global uniform float horizon_slope;\n#include \"res://shaders/atmosphere.gdshaderinc\"\n")
		# The sun through the clouds (atm_cloud_sun); other lights as they are.
		code += """
void light() {
	float through = LIGHT_IS_DIRECTIONAL ? atm_cloud_sun(world_at) : 1.0;
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * through * LIGHT_SCALE;
}
"""
		code = code.replace("#define LIT\n", "#define LIT\nconst float LIGHT_SCALE = %s;\n" % LIGHT_SCALE)
	return code
static var _palette_img := Image.create(32, 1, false, Image.FORMAT_RGB8)
static var _palette_tex: ImageTexture


## The game's pattern memory as a texture (once), for the fill shader.
static func _pattern_texture() -> ImageTexture:
	if _pattern_tex == null and patterns != null:
		var n := (PATTERN_END - PATTERN_BASE) >> 1
		var img := Image.create(256, (n + 255) / 256, false, Image.FORMAT_RG8)
		for i in n:
			var wd := patterns.u16(PATTERN_BASE + i * 2)
			img.set_pixel(i & 255, i >> 8, Color8(wd >> 8, wd & 0xFF, 0))
		_pattern_tex = ImageTexture.create_from_image(img)
	return _pattern_tex


## The world palette for the patterned faces (kept as the meshes are built).
static func set_palette(pal: PackedColorArray) -> void:
	for i in mini(pal.size(), 32):
		_palette_img.set_pixel(i, 0, pal[i])
	if _palette_tex == null:
		_palette_tex = ImageTexture.create_from_image(_palette_img)
	else:
		_palette_tex.update(_palette_img)


static func _set_textures(m: ShaderMaterial) -> void:
	if _palette_tex == null:
		set_palette(PackedColorArray())
	m.set_shader_parameter("pattern_words", _pattern_texture())
	m.set_shader_parameter("palette_colours", _palette_tex)


## The custom channels of one corner of a face: [mode, word] and the face's
## first four corners (repeated when it has fewer).
static func _face_custom(word: int, corners: Array) -> PackedFloat32Array:
	var kind := (word >> 2) & 7
	var mode := kind if kind in [1, 4, 5, 7] and patterns != null else 0
	var fl := fill(word)  # port: the fill's colours and share, for the textured hills
	var out := PackedFloat32Array([mode, word, (fl[0] & 31) + 32 * (fl[1] & 31), maxf(fl[2], 0.0)])
	var c := corners.duplicate()
	while c.size() < 4:
		c.append(c[-1])
	for k in 4:
		var v: Vector3 = c[k]
		out.append_array([v.x, v.y, v.z])
	return out


static var _solid: ShaderMaterial
static var _surface_shader: Shader


## A flat disc of radius 1 facing +Z in a colour word's fill (smoke puffs,
## drawn by the game as filled circles, 0x7E1E).
static func disc(word: int, pal: PackedColorArray) -> ArrayMesh:
	set_palette(pal)
	var fl := fill(word)
	var a: Color = pal[fl[0] & 31]
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var cust := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var fc := _face_custom(word, [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(-1, 0, 0)])
	var n := 16
	for i in n:
		var t0 := TAU * i / n
		var t1 := TAU * (i + 1) / n
		for p in [Vector3.ZERO, Vector3(cos(t1), sin(t1), 0), Vector3(cos(t0), sin(t0), 0)]:
			v.append(p)
			c.append(a)
			_append_custom(cust, fc)
	var mesh := ArrayMesh.new()
	_add_triangles(mesh, v, c, cust)
	mesh.surface_set_material(0, _material(false, 0))
	return mesh


## CUSTOM0..3 of one vertex from a face's 16 floats.
static func _append_custom(cust: Array, fc: PackedFloat32Array) -> void:
	for k in 4:
		cust[k].append_array(fc.slice(k * 4, k * 4 + 4))


static func _add_triangles(mesh: ArrayMesh, v: PackedVector3Array, c: PackedColorArray, cust: Array) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_CUSTOM0] = cust[0]
	arr[Mesh.ARRAY_CUSTOM1] = cust[1]
	arr[Mesh.ARRAY_CUSTOM2] = cust[2]
	arr[Mesh.ARRAY_CUSTOM3] = cust[3]
	var flags := 0
	for k in 4:
		flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + k * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)


static func _material(surface: bool, order: int) -> Material:
	if lit:
		return _lit_material(surface, order)
	if not surface:
		if _solid == null:
			_solid = ShaderMaterial.new()
			var sh := Shader.new()
			sh.code = _shader_code("", "")
			_solid.shader = sh
		_set_textures(_solid)
		return _solid
	if _surface_shader == null:
		_surface_shader = Shader.new()
		_surface_shader.code = _shader_code(", depth_draw_never", "\n\tALPHA = 1.0;")
	var m := ShaderMaterial.new()
	m.shader = _surface_shader
	_set_textures(m)
	m.render_priority = clampi(order, -128, 127)
	return m


static func _lit_material(surface: bool, order: int) -> Material:
	if not surface:
		if _lit_solid == null:
			var sh := Shader.new()
			sh.code = _shader_code("", "", true)
			_lit_solid = ShaderMaterial.new()
			_lit_solid.shader = sh
		_set_textures(_lit_solid)
		return _lit_solid
	if _lit_surface_shader == null:
		_lit_surface_shader = Shader.new()
		_lit_surface_shader.code = _shader_code(", depth_draw_never", "\n\tALPHA = 1.0;", true)
	var m := ShaderMaterial.new()
	m.shader = _lit_surface_shader
	_set_textures(m)
	m.render_priority = clampi(order, -128, 127)
	return m


## Builds the mesh. Surface 0 = polygons, surface 1 = lines (if any).
## `surface`: a ground surface, drawn in `order` among the surfaces.
## `sculpt` false: a hill in the modern look keeps its original faces (the
## far hills, World viewer's _hill_lod).
static func build_mesh(s: Shape, pal: PackedColorArray, surface := false, order := 0, sculpt := true) -> ArrayMesh:
	if lit and not surface:
		var stand_in := ModernModels.mesh_for(s.addr)  # the modern look's higher-detail model
		if stand_in != null:
			return stand_in
		var sculpted := SculptedHills.shape_for(s) if sculpt else null  # the modern look's hills, worked into rock
		if sculpted != null:
			return build_mesh(sculpted, pal, surface, order)
	set_palette(pal)
	var tv := PackedVector3Array()
	var tc := PackedColorArray()
	var cust := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var lv := PackedVector3Array()
	var lc := PackedColorArray()
	for f in s.faces:
		var n := f.idx.size()
		if n == 2:
			var c := pal[colour_index(f.front if f.front != 0 else f.back)]
			lv.append(s.verts[f.idx[0]])
			lv.append(s.verts[f.idx[1]])
			lc.append(c)
			lc.append(c)
		elif n >= 3:
			var corners := []
			for k in mini(n, 4):
				corners.append(s.verts[f.idx[k]])
			for side in 2:
				var word := f.front if side == 0 else f.back
				if word == 0:
					continue
				var fl := fill(word)
				var a: Color = pal[fl[0] & 31]
				var fc := _face_custom(word, corners)
				for i in range(1, n - 1):
					for j in ([0, i, i + 1] if side == 0 else [0, i + 1, i]):
						tv.append(s.verts[f.idx[j]])
						tc.append(a)
						_append_custom(cust, fc)
	var mesh := ArrayMesh.new()
	if not tv.is_empty():
		_add_triangles(mesh, tv, tc, cust)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(surface, order))
	if not lv.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = lv
		arr[Mesh.ARRAY_COLOR] = lc
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
		var lm := StandardMaterial3D.new()
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lm.vertex_color_use_as_albedo = true
		if surface:
			lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			lm.render_priority = clampi(order, -128, 127)
		mesh.surface_set_material(mesh.get_surface_count() - 1, lm)
	return mesh
