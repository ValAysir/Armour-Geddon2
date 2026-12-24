class_name RadialMenu
extends Control
## Port only: the pad's radial menu (L1: engine and autopilot, R1: the vehicle
## slots), drawn over the 3D view in the 320 x 200 layout. Items sit round a
## ring clockwise from the top; a stick pushed past half way picks the nearest.
## Each item is an icon (its text where it has none), and the middle names the
## one picked. tools/make_icons.py makes the icons.

const CENTRE := Vector2(160, 92)
const RING := 52.0
const PICK := 0.5  # stick length that picks an item
const BG := Color(0, 0, 0, 0.62)
const FG := Color(0.85, 0.85, 0.85)
const HI := Color(1.0, 0.85, 0.2)
const DIM := Color(0.5, 0.53, 0.58)  # a vehicle in the hangar, an empty slot

const ICON_SHEET := "res://textures/radial_icons.png"
const ICON_CELL := 128.0
const ICON_ACROSS := 6
const ICON_SIZE := 27.0
const ICON_SIZE_HI := 32.0
const ICONS := ["heavy_tank", "light_tank", "mdp", "rtv", "hovercraft", "bomber", "fighter", "helicopter",
	"airship", "engine_on", "engine_off", "waypoint", "beacon", "save", "load", "yes", "no", "empty", "hangar",
	"look_modern", "look_original", "names_on", "names_off", "autopilot_off"]
## The first nine are the vehicles, by design number.

static var _sheet: Texture2D

var title := ""
var items: Array[String] = []
var icons: Array[String] = []  # a name of ICONS per item, or none
var chosen := -1
var _slots := false  # the vehicle menu: each icon has its slot's number
var _hangar: Array[bool] = []  # the vehicle menu: that vehicle is not up


func _init() -> void:
	size = Vector2(320, 200)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visible = false


func open(head: String, list: Array[String], pictures: Array[String] = []) -> void:
	title = head
	items = list
	icons = pictures
	_slots = false
	_hangar = []
	chosen = -1
	visible = true
	if _sheet == null:
		_sheet = Backdrop.load_mipmapped(ICON_SHEET)[0]
	queue_redraw()


## The vehicle slots (R1), in the 3D view and on the screens.
func open_vehicles(strategy: Strategy) -> void:
	var list: Array[String] = []
	var pictures: Array[String] = []
	var stored: Array[bool] = []
	for k in strategy.slots.size():
		var v: Strategy.VehicleSlot = strategy.slots[k]
		var there := v.design >= 0
		stored.append(there and not v.deployed)
		list.append("%d %s%s" % [k + 1, strategy.items[v.design].name.to_upper() if there else "EMPTY",
			" (HANGAR)" if stored[k] else ""])
		pictures.append(ICONS[v.design] if there else "empty")
	open("VEHICLES", list, pictures)
	_slots = true
	_hangar = stored


func close() -> void:
	visible = false
	chosen = -1


## Point at an item with a stick (-1..1, y down); a small push keeps the choice.
func pick(dir: Vector2) -> void:
	if items.is_empty() or dir.length() < PICK:
		return
	var a := fposmod(atan2(dir.x, -dir.y), TAU)  # clockwise from the top
	var k := int(round(a / (TAU / items.size()))) % items.size()
	if k != chosen:
		chosen = k
		queue_redraw()


func item_position(k: int) -> Vector2:
	var a := TAU * k / items.size()
	return CENTRE + Vector2(sin(a), -cos(a)) * RING


func _draw() -> void:
	var font := get_theme_default_font()
	draw_circle(CENTRE, RING + 22.0, BG, true, -1.0, true)
	draw_arc(CENTRE, RING + 22.0, 0.0, TAU, 96, FG, 0.75, true)
	_caption(font)
	for k in items.size():
		var p := item_position(k)
		if k >= icons.size() or _sheet == null or not icons[k] in ICONS:
			if k == chosen:
				draw_rect(Rect2(p - Vector2(30, 6), Vector2(60, 12)), Color(0.3, 0.25, 0.0, 0.8))
			_text(font, p + Vector2(0, 3), items[k], HI if k == chosen else FG)
			continue
		var stored := k < _hangar.size() and _hangar[k]
		var c := HI if k == chosen else (DIM if stored or icons[k] == "empty" else Color.WHITE)
		if k == chosen:
			draw_circle(p, 20.0, Color(0.3, 0.25, 0.0, 0.85), true, -1.0, true)
			draw_arc(p, 20.0, 0.0, TAU, 48, HI, 1.0, true)
		_icon(icons[k], p, ICON_SIZE_HI if k == chosen else ICON_SIZE, c)
		if _slots:
			_text(font, p + Vector2(-15, -9), str(k + 1), HI if k == chosen else FG)
		if stored:
			_icon("hangar", p + Vector2(13, 10), 9.0, HI if k == chosen else FG)


## The middle: the item picked, in one line or two; before that, the menu's name.
func _caption(font: Font) -> void:
	if chosen < 0:
		_text(font, CENTRE + Vector2(0, 3), title, FG)
		return
	var lines := items[chosen].replace(": ", "\n").replace(" (", "\n").replace(")", "").split("\n")
	for i in lines.size():
		_text(font, CENTRE + Vector2(0, 3 + 10 * i - 5 * (lines.size() - 1)), lines[i], HI if i == 0 else FG)


func _icon(which: String, at: Vector2, across: float, c: Color) -> void:
	var i := ICONS.find(which)
	var from := Vector2(i % ICON_ACROSS, i / ICON_ACROSS) * ICON_CELL
	draw_texture_rect_region(_sheet, Rect2(at - Vector2.ONE * across / 2.0, Vector2.ONE * across),
		Rect2(from, Vector2.ONE * ICON_CELL), c)


func _text(font: Font, at: Vector2, s: String, c: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	draw_string_outline(font, at - Vector2(w / 2.0, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 2, Color.BLACK)
	draw_string(font, at - Vector2(w / 2.0, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, c)
