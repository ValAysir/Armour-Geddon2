extends Control
## Milestone 1: asset viewer. Proves the original files load and decode
## correctly inside Godot. Left/Right = screen, Up/Down = palette,
## Tab = 3D model viewer.

const SCREENS: Array[String] = [
	"CPBOT1.SQ3", "CPBOT3.SQ3", "NCP2R6.SQ3", "MANU9c.SQ3", "R&D6.SQ3", "RESRC12.SQ3",
]
## Palette tables inside AG2.EXE (see docs/FORMATS.md).
const PAL_WORLD := 0x3946  # 19 palettes of 32 colours (0-6 fade from day to night)
const PAL_WORLD_COUNT := 19
const PAL_PANEL := 0x25A8A  # management screens

var exe := AmigaExe.new()
var palettes: Array[PackedColorArray] = []
var palette_names: Array[String] = []
var indices: Array[PackedByteArray] = []
var screen := 0
var pal := 0
var view := TextureRect.new()
var label := Label.new()


func _ready() -> void:
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(view)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	if GameFiles.dir() == "":
		label.text = "Original game files not found.\nPut them in an 'original' folder\nnext to the project."
		return
	if not exe.load_file(GameFiles.path("AG2.EXE")):
		label.text = "AG2.EXE: " + exe.error
		return
	palettes.append(exe.palette(PAL_PANEL))
	palette_names.append("panel")
	for i in PAL_WORLD_COUNT:
		palettes.append(exe.palette(PAL_WORLD + i * 64))
		palette_names.append("world %d" % i)
	for s in SCREENS:
		indices.append(Sq3.decode(GameFiles.bytes(s)))
	_show()


func _show() -> void:
	if indices[screen].is_empty():
		label.text = SCREENS[screen] + ": missing or damaged"
		return
	view.texture = ImageTexture.create_from_image(Sq3.to_image(indices[screen], palettes[pal]))
	label.text = "%s  palette: %s" % [SCREENS[screen], palette_names[pal]]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed:
		return
	if indices.is_empty() and (event as InputEventKey).keycode != KEY_TAB:
		return
	match (event as InputEventKey).keycode:
		KEY_RIGHT: screen = (screen + 1) % SCREENS.size()
		KEY_LEFT: screen = (screen - 1 + SCREENS.size()) % SCREENS.size()
		KEY_DOWN: pal = (pal + 1) % palettes.size()
		KEY_UP: pal = (pal - 1 + palettes.size()) % palettes.size()
		KEY_ESCAPE: get_tree().quit()
		KEY_TAB:
			get_tree().change_scene_to_file("res://model_viewer.tscn")
			return
		_: return
	_show()
