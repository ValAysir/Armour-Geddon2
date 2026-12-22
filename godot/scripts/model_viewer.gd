extends Node3D
## Milestone 2: 3D model viewer for the original shapes.
## Left/Right = shape (Shift = 10 at a time), Up/Down = palette (time of day),
## Space = pause rotation, Tab = world viewer, Esc = quit.

const PAL_WORLD := 0x3946
const PAL_WORLD_COUNT := 7  # 0 = day ... 6 = night

var exe := AmigaExe.new()
var shapes: Array[Shapes.Shape] = []
var index := 0
var pal := 0
var spin := true
var pivot := Node3D.new()
var model := MeshInstance3D.new()
var camera := Camera3D.new()
var label := Label.new()


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(40, 60, 100)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(pivot)
	pivot.add_child(model)
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	label.add_theme_font_size_override("font_size", 8)
	layer.add_child(label)
	if GameFiles.dir() == "" or not exe.load_file(GameFiles.path("AG2.EXE")):
		label.text = "AG2.EXE not found or unreadable. " + exe.error
		return
	shapes = Shapes.load_all(exe)
	_show()


func _show() -> void:
	var s := shapes[index]
	model.mesh = Shapes.build_mesh(s, exe.palette(PAL_WORLD + pal * 64))
	var r := maxf(s.radius, 1.0)
	camera.near = r * 0.05
	camera.far = r * 20.0
	camera.position = Vector3(0, r * 0.6, r * 1.6)
	camera.look_at(Vector3.ZERO)
	label.text = "shape %d/%d  @%05X  %d faces  palette %d" % [
		index, shapes.size() - 1, s.addr, s.faces.size(), pal]


func _process(delta: float) -> void:
	if spin:
		pivot.rotate_y(delta * 0.8)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed:
		return
	var k := event as InputEventKey
	var step := 10 if k.shift_pressed else 1
	match k.keycode:
		KEY_ESCAPE:
			get_tree().quit()
			return
		KEY_TAB:
			get_tree().change_scene_to_file("res://world_viewer.tscn")
			return
		KEY_SPACE: spin = not spin
		KEY_RIGHT: index = (index + step) % shapes.size()
		KEY_LEFT: index = (index - step + shapes.size()) % shapes.size()
		KEY_DOWN: pal = (pal + 1) % PAL_WORLD_COUNT
		KEY_UP: pal = (pal - 1 + PAL_WORLD_COUNT) % PAL_WORLD_COUNT
		_: return
	if not shapes.is_empty():
		_show()
