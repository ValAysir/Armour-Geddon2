class_name ModelView
extends Node
## One of the screens' small 3D windows (a view descriptor such as 0x2494E):
## a shape drawn into a transparent viewport shown over the 320x200 picture.

var view := SubViewport.new()
var cam := Camera3D.new()
var node := MeshInstance3D.new()
var rect := TextureRect.new()
var shape := -1
var _pal := PackedColorArray()
var _lit := false
# Port (Display.lit): the screens' windows have no sun, so a lamp lights the
# model from above, left and in front, with a soft fill.
var lamp := DirectionalLight3D.new()
var _env := Environment.new()


func _init(parent: Control) -> void:
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.add_child(cam)
	view.add_child(node)
	lamp.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	lamp.light_energy = 1.05
	lamp.light_color = Color(1.0, 0.97, 0.92)
	lamp.visible = false
	view.add_child(lamp)
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.7, 0.72, 0.8)
	_env.ambient_light_energy = 0.42
	var we := WorldEnvironment.new()
	we.environment = _env
	view.add_child(we)
	add_child(view)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE  # clicks go to the screen
	rect.texture = view.get_texture()
	rect.visible = false
	parent.add_child(self)
	parent.add_child(rect)


## win: the window on screen; fy: the descriptor's focal length in pixels;
## pos: where the shape sits in game axes (x right, y down, z ahead);
## angles: pitch, heading, roll in game units (0x800 a turn).
func show_shape(win: Rect2i, fy: float, shapes: Array[Shapes.Shape], id: int,
		pal: PackedColorArray, pos: Vector3, angles: Vector3i) -> void:
	rect.visible = id >= 0 and id < shapes.size()
	if not rect.visible:
		return
	rect.position = Vector2(win.position)
	rect.size = Vector2(win.size)
	view.size = win.size * 4
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.fov = rad_to_deg(2.0 * atan(win.size.y / 2.0 / fy))
	lamp.visible = Shapes.lit
	if shape != id or pal != _pal or _lit != Shapes.lit:
		shape = id
		_pal = pal
		_lit = Shapes.lit
		node.mesh = Shapes.build_mesh(shapes[id], pal)
	var d := maxf(pos.length(), 1.0)
	cam.near = d * 0.02
	cam.far = d * 4.0
	node.position = Vector3(pos.x, -pos.y, -pos.z)
	var u := TAU / 2048.0
	node.basis = Basis(Vector3.RIGHT, angles.x * u) * Basis(Vector3.UP, angles.y * u) \
		* Basis(Vector3.BACK, angles.z * u)


## The same with the shape's orientation given as a basis in game axes
## (columns: its right, down and forward as seen in the window's axes).
func show_shape_basis(win: Rect2i, fy: float, shapes: Array[Shapes.Shape], id: int,
		pal: PackedColorArray, pos: Vector3, b: Basis) -> void:
	show_shape(win, fy, shapes, id, pal, pos, Vector3i.ZERO)
	if not rect.visible:
		return
	# Game (x right, y down, z ahead) to Godot (x right, y up, z back).
	var f := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1))
	node.basis = f * b * f


## 0x1D5FA's way (the screens' item window, the hangar's vehicle box and
## floor): the view is built from the matrix of (pitch, heading, roll)
## (0x1E604, then 0x1EECE) and the position turned back by it (0x1F026), so
## the shape stands at `pos` in the window turned by that matrix: a point v
## of the shape is at M v.
func show_shape_game(win: Rect2i, fy: float, shapes: Array[Shapes.Shape], id: int,
		pal: PackedColorArray, pos: Vector3, angles: Vector3i, exe: AmigaExe) -> void:
	var m := Aircraft.matrix_words(exe, angles.x, angles.y, angles.z)
	var b := Basis(Vector3(m[0], m[3], m[6]), Vector3(m[1], m[4], m[7]), Vector3(m[2], m[5], m[8])) / 16384.0
	show_shape_basis(win, fy, shapes, id, pal, pos, b)


func hide_shape() -> void:
	rect.visible = false
