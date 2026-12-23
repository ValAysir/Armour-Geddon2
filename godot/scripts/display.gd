class_name Display
extends Node
## Port only: the window and the 3D view's resolution.
##
## The screens are laid out at the Amiga's 320 x 200 and scaled to the window
## (stretch mode canvas_items, aspect kept, nearest-neighbour for the game's
## own pictures). The 3D views (the full screen and the cockpit's window) are
## drawn into render targets of 320 x 200 (or 320 x 109) times `factor()`:
## 1 is the original's own resolution, 2-4 that many times as fine, and
## "window" as fine as the window shows it. The polygons' fill patterns keep
## the size of an original pixel (the shader's global `pixel_scale`), so only
## the edges get sharper.
##
## The far view (`far_view`, on by default): the 3D views draw out to a long
## distance instead of the game's own limits (F8's view level and cells), with
## fog that fades things into the backdrop from FOG_START to FOG_END (game
## units), so they appear gradually and the far world stays hidden.
##
## Keys, on every screen (the autoload "DisplayKeys", this script): F11 the
## next resolution, Ctrl+F8 the far view on or off, Ctrl+F7 the textured ground, Ctrl+F6 the textured sky, Ctrl+F5 the textured hills, Ctrl+F4 the textured structures, Ctrl+F3 the textured vehicles, Alt+Enter full screen. The choice is kept in
## user://display.cfg. The settings are static so that any script, the tests
## too, can read them; `version` goes up at each change for the views to
## notice.

const SCALES := [1, 2, 3, 4, 0]  # 0: as fine as the window
const NAMES := ["Original (320 x 200)", "2x (640 x 400)", "3x (960 x 600)", "4x (1280 x 800)", "Window"]
const CONFIG := "user://display.cfg"
const BASE := Vector2(320, 200)

static var scale_index := 4
static var far_view := true
static var compass := true  # the compass strip (Compass), N in the 3D views
static var names := true  # what is near the sight has its name (HudKit.labels), Shift+N in the 3D views
static var ground_texture := true  # the textured desert ground (Ctrl+F7), no ground marks
static var sky_texture := true  # the textured sky: deepening blue, a high cloud deck (Ctrl+F6)
static var rock_texture := true  # the hills textured in place of their dither (Ctrl+F5)
static var structure_texture := true  # the structures: concrete and metal (Ctrl+F4)
static var vehicle_texture := true  # the vehicles: metal and glass (Ctrl+F3)
static var lit := false  # trial of a modern look: the shapes lit by a sun, shadows, grading (Ctrl+F2)
const FOG_START := 1200000.0  # game units: the fog begins (the game draws to about 1.8 million at most)
const FOG_END := 3000000.0  # all fog: the backdrop's colour
static var version := 0
static var _loaded := false
static var _node: Display  # the autoload, for its notice

var _toast: Label
var _toast_left := 0.0


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG) == OK:
		scale_index = clampi(int(cfg.get_value("display", "scale", scale_index)), 0, SCALES.size() - 1)
		far_view = bool(cfg.get_value("display", "far_view", far_view))
		compass = bool(cfg.get_value("display", "compass", compass))
		names = bool(cfg.get_value("display", "names", names))
		ground_texture = bool(cfg.get_value("display", "ground_texture", ground_texture))
		sky_texture = bool(cfg.get_value("display", "sky_texture", sky_texture))
		rock_texture = bool(cfg.get_value("display", "rock_texture", rock_texture))
		structure_texture = bool(cfg.get_value("display", "structure_texture", structure_texture))
		vehicle_texture = bool(cfg.get_value("display", "vehicle_texture", vehicle_texture))
		lit = bool(cfg.get_value("display", "lit", lit))
	Shapes.lit = lit


static func _root() -> Window:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root if tree != null else null


## How many render pixels to an original pixel.
static func factor() -> float:
	_load()
	var s: int = SCALES[scale_index]
	if s > 0:
		return float(s)
	var r := _root()
	if r == null:
		return 1.0
	var win := Vector2(r.size)
	return maxf(1.0, minf(win.x / BASE.x, win.y / BASE.y))


## The render target's size for an original area of `size` pixels.
static func render_size(size: Vector2i) -> Vector2i:
	var f := factor()
	return Vector2i(maxi(1, roundi(size.x * f)), maxi(1, roundi(size.y * f)))


static func apply_globals() -> void:
	RenderingServer.global_shader_parameter_set("pixel_scale", factor())


static func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "scale", scale_index)
	cfg.set_value("display", "far_view", far_view)
	cfg.set_value("display", "compass", compass)
	cfg.set_value("display", "names", names)
	cfg.set_value("display", "ground_texture", ground_texture)
	cfg.set_value("display", "sky_texture", sky_texture)
	cfg.set_value("display", "rock_texture", rock_texture)
	cfg.set_value("display", "structure_texture", structure_texture)
	cfg.set_value("display", "vehicle_texture", vehicle_texture)
	cfg.set_value("display", "lit", lit)
	cfg.set_value("display", "fullscreen",
		DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	cfg.save(CONFIG)


static func set_scale(i: int) -> void:
	_load()
	scale_index = clampi(i, 0, SCALES.size() - 1)
	apply_globals()
	version += 1


static func set_far_view(on: bool) -> void:
	_load()
	far_view = on
	version += 1


static func set_lit(on: bool) -> void:
	_load()
	lit = on
	Shapes.lit = on
	version += 1


## Ctrl+F2, and the pad's L1 menu: the modern look on or off, kept, with its notice.
static func toggle_lit() -> void:
	set_lit(not lit)
	_save()
	_notice("Look: modern" if lit else "Look: the original's flat colours")


## Shift+N, and the pad's L1 menu: the names by the sight on or off, kept, with its notice.
static func toggle_names() -> void:
	_load()
	names = not names
	_save()
	_notice("Names: on" if names else "Names: off")


static func _notice(what: String) -> void:
	if _node != null:
		_node._toast.text = what
		_node._toast.visible = true
		_node._toast_left = 2.0


static func set_vehicle_texture(on: bool) -> void:
	_load()
	vehicle_texture = on
	version += 1


static func set_structure_texture(on: bool) -> void:
	_load()
	structure_texture = on
	version += 1


static func set_rock_texture(on: bool) -> void:
	_load()
	rock_texture = on
	version += 1


static func set_sky_texture(on: bool) -> void:
	_load()
	sky_texture = on
	version += 1


static func set_ground_texture(on: bool) -> void:
	_load()
	ground_texture = on
	version += 1


static func toggle_compass() -> void:
	_load()
	compass = not compass
	_save()


static func next_scale() -> void:
	set_scale((scale_index + 1) % SCALES.size())
	_save()


static func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_save()


# --- The autoload node: keys, the notice, the window's size -------------------

func _ready() -> void:
	_node = self
	_load()
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG) == OK and bool(cfg.get_value("display", "fullscreen", false)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", 8)
	_toast.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast.add_theme_constant_override("outline_size", 3)
	_toast.position = Vector2(4, 4)
	_toast.visible = false
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_toast)
	get_tree().root.size_changed.connect(_on_resized)
	apply_globals()


func _on_resized() -> void:
	if SCALES[scale_index] == 0:
		apply_globals()
		version += 1


func _process(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.visible = false


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: InputEventKey = event
	if k.keycode == KEY_F11:
		next_scale()
		var r := render_size(Vector2i(BASE))
		_toast.text = "Resolution: %s, %d x %d" % [NAMES[scale_index], r.x, r.y]
		_toast.visible = true
		_toast_left = 2.0
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F8 and k.ctrl_pressed:
		set_far_view(not far_view)
		_save()
		_toast.text = "View: far, with fog" if far_view else "View: the original's distance (F8 levels)"
		_toast.visible = true
		_toast_left = 2.0
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F2 and k.ctrl_pressed:
		toggle_lit()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F3 and k.ctrl_pressed:
		set_vehicle_texture(not vehicle_texture)
		_save()
		_toast.text = "Vehicles: metal and glass" if vehicle_texture else "Vehicles: the original's fills"
		_toast.visible = true
		_toast_left = 2.0
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F4 and k.ctrl_pressed:
		set_structure_texture(not structure_texture)
		_save()
		_toast.text = "Structures: concrete and metal" if structure_texture else "Structures: the original's fills"
		_toast.visible = true
		_toast_left = 2.0
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F5 and k.ctrl_pressed:
		set_rock_texture(not rock_texture)
		_save()
		_toast.text = "Hills: textured rock" if rock_texture else "Hills: the original's dither"
		_toast.visible = true
		_toast_left = 2.0
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F6 and k.ctrl_pressed:
		set_sky_texture(not sky_texture)
		_save()
		_toast.text = "Sky: textured" if sky_texture else "Sky: the original's plain colour"
		_toast.visible = true
		_toast_left = 2.0
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F7 and k.ctrl_pressed:
		set_ground_texture(not ground_texture)
		_save()
		_toast.text = "Ground: textured desert" if ground_texture else "Ground: the original's plain colour and marks"
		_toast.visible = true
		_toast_left = 2.0
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ENTER and k.alt_pressed:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
