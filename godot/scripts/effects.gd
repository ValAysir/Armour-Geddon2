class_name Effects
extends MultiMeshInstance3D
## Port (Display.lit): the modern look's explosions, trails and smoke, in place
## of the original's explosion shapes and smoke discs. Only what is seen: the
## blasts, their reach and their timing stay the game's (Combat).
##
## One MultiMesh of COUNT quads, used in turn, the oldest again first; a
## particle is written once, when it starts, and the shader
## (shaders/effects.gdshader) moves it, colours it and ends it from its age.
## So a frame costs one draw and the few particles that began in it, however
## many are in the air (the Steam Deck's 60 fps).

enum { BILLOW, STREAK, GLOW, RING, MARK, FRAGMENT }
const COUNT := 3072
const NOISE := 256
## Explosions by kind: how far the fire reaches, in Godot units (1/128 game units).
const SMALL := 1.7  # a bolt's hit
const MIDDLE := 5.5  # a rocket, a missile, a shell on its target
const LARGE := 12.0  # a bomb, a shell on the ground, a vehicle

static var _noise: Texture2D

var now := 0.0
var _next := 0
var _mat := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _trail_at := {}  # what trails -> where its last puff went
var started := 0  # particles so far (for the tests)
var booms: Array = []  # [place, size] of late (for the tests)


func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = COUNT
	var none := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in COUNT:
		multimesh.set_instance_transform(i, none)
	multimesh.custom_aabb = AABB(Vector3.ONE * -1e6, Vector3.ONE * 2e6)
	_mat.shader = load("res://shaders/effects.gdshader")
	_mat.render_priority = 125  # over the ground's sheets (World viewer._shadow_catcher)
	if _noise == null:
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.frequency = 0.016
		f.fractal_octaves = 4
		f.seed = 7
		var img := f.get_seamless_image(NOISE, NOISE)
		img.convert(Image.FORMAT_L8)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	_mat.set_shader_parameter("noise_tex", _noise)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rng.seed = 1993


## Once a display frame: the game's time in seconds (it stops with the game)
## and how far lights are held down (by night).
func step(time: float, expose: float) -> void:
	now = time
	_mat.set_shader_parameter("now", now)
	_mat.set_shader_parameter("expose", expose)


func clear() -> void:
	var none := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for i in COUNT:
		multimesh.set_instance_transform(i, none)
	_trail_at.clear()


## One particle. See the shader for what the numbers do.
func add(kind: int, at: Vector3, vel: Vector3, size0: float, size1: float, life: float, drag: float, colour: Color,
		heat := 0.0, pull := 0.0, delay := 0.0, burns := 0.0) -> void:
	multimesh.set_instance_transform(_next, Transform3D(Basis(vel, Vector3(size0, size1, _rng.randf()),
		Vector3(now + delay, life, drag)), at))
	multimesh.set_instance_color(_next, colour)
	multimesh.set_instance_custom_data(_next, Color(kind, heat, pull, burns))
	_next = (_next + 1) % COUNT
	started += 1


func _any() -> Vector3:
	var v := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn())
	return v.normalized() if v.length_squared() > 1e-6 else Vector3.UP


## An explosion at `at` whose fire reaches `r`, `delay` seconds from now. Near
## the ground it goes up and out, throws up the desert and leaves a burnt mark.
## `spark` colours the sparks (a bolt's hit: the bolt's).
func boom(at: Vector3, r: float, delay := 0.0, spark := Color(1.0, 0.62, 0.22)) -> void:
	booms.append([at, r])
	if booms.size() > 32:
		booms.pop_front()
	var ground := at.y < r * 0.6
	if ground:
		at.y = maxf(at.y, r * 0.12)
	add(GLOW, at, Vector3.ZERO, r * 1.7, r * 2.3, 0.14, 0.0, Color(1.0, 0.72, 0.4, 0.9) if r > SMALL else Color(spark, 1.0), 0.0, 0.0, delay)
	add(GLOW, at, Vector3.ZERO, r * 1.4, r * 2.0, 0.45, 0.0, Color(1.0, 0.45, 0.14, 0.4), 0.0, 0.0, delay)
	var small := r <= SMALL
	# The fire: fast out, held by the air, turning to its own smoke.
	for i in 5 if small else 14:
		var d := _any()
		if ground:
			d.y = absf(d.y) * 1.2
		var s := _rng.randf_range(0.35, 1.0)
		add(BILLOW, at + d * r * 0.12, d * r * 3.2 * s, r * 0.28, r * _rng.randf_range(0.5, 0.78), _rng.randf_range(0.45, 0.85) * (0.6 if small else 1.0),
			4.0, Color(0.16, 0.13, 0.11, 0.85), _rng.randf_range(0.85, 1.1), 3.0, delay)
	# The smoke that stays and climbs.
	for i in 2 if small else 9:
		var d := _any()
		d.y = absf(d.y) * 0.8 + 0.2
		var g := _rng.randf_range(0.42, 0.62)
		add(BILLOW, at + d * r * 0.35, d * r * _rng.randf_range(0.8, 1.7), r * 0.4, r * _rng.randf_range(0.95, 1.45),
			_rng.randf_range(0.6, 1.0) if small else _rng.randf_range(1.9, 3.4), 1.7, Color(g, g * 0.92, g * 0.83, 0.66), 0.32, 0.5, delay + 0.08, 0.9)
	# Sparks and burning bits.
	for i in 7 if small else (12 if r <= MIDDLE else 22):
		var d := _any()
		if ground:
			d.y = absf(d.y) + 0.25
		add(STREAK, at, d * r * _rng.randf_range(2.6, 6.0) + Vector3.UP * r * 0.8, r * 0.035 + 0.02, 0.01, _rng.randf_range(0.35, 0.95), 0.9, spark, 0.0,
			-9.8, delay)
	if r >= LARGE:
		for i in 12:
			var d := _any()
			d.y = absf(d.y) + 0.35
			add(FRAGMENT, at, d * r * _rng.randf_range(1.1, 2.6), _rng.randf_range(0.18, 0.5), 0.16, _rng.randf_range(1.2, 2.2), 0.35,
				Color(0.05, 0.045, 0.045, 1.0), _rng.randf_range(0.2, 0.75), -9.8, delay)
	if ground and not small:
		add(RING, Vector3(at.x, 0.06, at.z), Vector3.ZERO, r * 0.4, r * 2.7, 0.55, 0.0, Color(0.66, 0.53, 0.36, 0.5), 0.0, 0.0, delay)
		for i in 10:
			var a := TAU * (i + _rng.randf()) / 10.0
			var d := Vector3(cos(a), 0.12, sin(a))
			add(BILLOW, Vector3(at.x, r * 0.16, at.z) + d * r * 0.4, d * r * _rng.randf_range(1.8, 2.8), r * 0.22, r * _rng.randf_range(0.6, 0.9),
				_rng.randf_range(1.1, 2.0), 2.4, Color(0.5, 0.39, 0.25, 0.5), 0.0, 0.3, delay)
		add(MARK, Vector3(at.x, 0.05, at.z), Vector3.ZERO, r * 0.62, r * 0.62, 40.0, 0.0, Color(0.025, 0.02, 0.017, 0.72), 0.0, 0.0, delay)


## The flash as a shot leaves: fire along its way, and a breath of smoke.
func muzzle(at: Vector3, dir: Vector3, colour: Color, smoke: bool) -> void:
	add(GLOW, at, Vector3.ZERO, 1.6, 0.8, 0.09, 0.0, colour)
	if smoke:
		for i in 3:
			add(BILLOW, at + dir * (0.3 + 0.4 * i), dir * (7.0 - i * 2.0) + _any() * 0.8, 0.25, 1.1, _rng.randf_range(0.5, 0.9), 3.5,
				Color(0.45, 0.43, 0.4, 0.4), 0.8 if i == 0 else 0.0, 0.4, 0.0, 0.08)


enum { ROCKET, FLARE, BURNING }

## `what` is at `at` now and trails `kind` behind it: puffs all the way from
## where the last one went, so that none is missing however fast it goes.
func trail(what: Object, at: Vector3, kind: int) -> void:
	if not _trail_at.has(what):
		_trail_at[what] = at
		return
	var from: Vector3 = _trail_at[what]
	var gap: float = [2.0, 1.1, 1.6][kind]
	var way := at - from
	var n := int(way.length() / gap)
	if n <= 0:
		return
	if n > 60:  # it was put somewhere else
		_trail_at[what] = at
		return
	var dir := way.normalized()
	for i in range(1, n + 1):
		var p := from + dir * gap * i
		match kind:
			ROCKET:
				add(BILLOW, p, _any() * 0.35, 0.16, _rng.randf_range(0.6, 0.95), _rng.randf_range(0.9, 1.6), 1.0, Color(0.85, 0.83, 0.8, 0.3), 0.7, 0.2, 0.0, 0.05)
			FLARE:
				add(BILLOW, p, _any() * 0.3, 0.15, 0.6, _rng.randf_range(0.8, 1.3), 1.0, Color(0.85, 0.83, 0.8, 0.3), 0.7, 0.3, 0.0, 0.06)
			BURNING:
				add(BILLOW, p, _any() * 1.0, 0.8, _rng.randf_range(2.2, 3.4), _rng.randf_range(1.3, 2.2), 1.0, Color(0.07, 0.065, 0.06, 0.7),
					_rng.randf_range(0.75, 1.0), 1.4, 0.0, 0.6)
	_trail_at[what] = from + dir * gap * n


func trail_end(what: Object) -> void:
	_trail_at.erase(what)


## A puff of the game's own smoke (Combat.add_puff): a wreck's or a damaged
## vehicle's, `r` its first radius.
func smoke(at: Vector3, r: float, burning: bool) -> void:
	for i in 2:
		var g := _rng.randf_range(0.16, 0.34)
		add(BILLOW, at + _any() * r * 0.5, Vector3(-0.6, 6.0, -1.5) * _rng.randf_range(0.6, 1.0) + _any() * 0.8, r * 0.7, r * _rng.randf_range(1.9, 2.8),
			_rng.randf_range(1.6, 2.8), 0.7, Color(g, g * 0.92, g * 0.84, 0.6), 0.0, 0.0)
	if burning:
		add(BILLOW, at + _any() * r * 0.3, Vector3(0, 5.0, 0) + _any(), r * 0.6, r * 1.0, _rng.randf_range(0.4, 0.7), 1.0,
			Color(0.07, 0.06, 0.055, 0.6), 1.0, 1.5)
