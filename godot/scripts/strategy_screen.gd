extends Control
## The strategy hub (RESRC12, code at 0x1492): the tactical map with our and
## the enemy's sites, and the RESOURCE and MISSIONS views. The world runs one
## pass per vertical blank here (50 a second), as on the original's
## management screens.
##
## Mouse: RESOURCE / MISSIONS / R&D / OPS buttons on the right as in the game.
## RESOURCE: click one of our mines for its status; drag it onto one of our
## factories (no further than 32 pixels) to make it supply that factory; drag
## it anywhere else to take it off. Click a factory for its manufacture screen
## (MANU9c, 0x1EA0). MISSIONS: click the top or bottom half of the map for the
## previous or next mission. R&D opens the research screen (R&D6, 0x10BF4);
## OPS opens the hangar (equipment screen 0x114B0; EQUIP on the game's OPS
## screen, which is not ported yet).
## Keys: S / L = save / load panel (the game's, 0x232D8; reached from OPS in
## the game), H = info line on/off, F = faster (8 passes per blank), Tab = next
## viewer, Esc = quit.

const PANEL_PAL := 0x25A8A
const MARK_FACTORY := 0x2036D8  # 6 rows of 16-bit masks (chip data)
const MARK_MINE := 0x2036CC
const MAP_RECT := Rect2i(16, 4, 192, 192)  # 0x16BA: 16,4 .. 207,195
const HUB := -1  # 0x1A72
const RESOURCE := 0
const MISSIONS := 1
const MANUFACTURE := 2  # port mode numbers for the two other screens
const RESEARCH := 3
const HANGAR := 4
const OPS := 5
## OPS screen (0xC0E2): picture in chip data, menu bar texts per page, click
## lists per page (x >= 1000 = switched off), one handler list (0xC47A).
const OPS_PICTURE := 0x21AC24
const OPS_PAL := 0x25ACA  # set at 0xC20E
const PAGE_MAP := 0  # 0xD3F0
const PAGE_STATS := 1
const PAGE_CONFIG := 2
const PAGE_MESSAGES := -1
const OPS_BAR := {0: 0xC306, 1: 0xC39D, 2: 0xC3D8, -1: 0xC352}
const OPS_CLICKS := {0: 0xC4F4, 1: 0xC6A2, -1: 0xC6D4}
const OPS_CONFIG_GAME := 0xC620  # CONFIG while a game is on
const OPS_CONFIG_MENU := 0xC54E  # CONFIG as the start menu: presets, sliders, 1 / 2 PLAYERS
const OPS_SLOTS := 0xC430  # six slot buttons, bottom right (0xCC8C..)
const OPS_CLOCK := 0xCC78
const OPS_STATS := 0xC960
const OPS_LOG_HEAD := 0xCD4C
const OPS_SLIDERS := 0xC5EE
const OPS_PLAYERS := 0xC60E
const PRESETS := [[100, 5, 0, 0, 10, true], [20, 20, 40, 30, 30, false],
	[65, 50, 60, 70, 60, false], [90, 90, 100, 90, 90, false]]  # 0xE2B2..0xE38A
const ASK_TEXT := 0x242B4  # "End current Game ?" (requester 0x2401A, code 4)
const ASK_HEAD := 0x243FF
const ASK_BUTTONS := 0x24450
const ASK_YES := Rect2i(121, 111, 34, 9)
const ASK_NO := Rect2i(164, 111, 37, 9)
## Hangar (equipment screen 0x114B0): picture in chip data, buttons 0x1C586.
const HG_PICTURE := 0x20FDBC
const HG_PAL := 0x25B8A  # set at 0x115AA
const HG_ICONS := 0x206E42  # 16x16 four-plane icons, 128 bytes each
const SLOT_BUTTONS := 0x1C5C6  # six slot button rectangles, 8 bytes each (x0, y0, x1, y1)
const HG_STORES := Rect2i(11, 123, 84, 58)
const HG_BOX := Rect2i(218, 123, 89, 72)
const HG_PREV := Rect2i(123, 149, 32, 15)
const HG_NEXT := Rect2i(155, 149, 31, 15)
const HG_LIFTS := [Rect2i(137, 25, 32, 17), Rect2i(185, 25, 32, 17), Rect2i(233, 25, 32, 17)]
const HG_OPS := Rect2i(153, 134, 36, 11)
const HG_STOCK := 0x11F7C
const HG_WEIGHT := 0x11F8A
const HG_NO_WEIGHT := 0x11F96
const HG_VEHICLE := 0x1B9F6
const RD_PAL := 0x25B4A  # set at 0x10CB4
const SCIENTIST := 0x203764  # five 16x11 five-plane figures, 0x6E bytes each
## Manufacture screen buttons (0x1F62 / 0x1FCC).
const MF_EXIT := Rect2i(261, 172, 47, 22)
const MF_PREV := Rect2i(225, 91, 39, 15)
const MF_NEXT := Rect2i(268, 91, 38, 15)
const MF_SLOTS := [Rect2i(8, 118, 86, 8), Rect2i(8, 127, 86, 8), Rect2i(8, 136, 86, 9)]
const MF_LESS := [Rect2i(95, 118, 15, 8), Rect2i(95, 127, 15, 8), Rect2i(95, 136, 15, 9)]
const MF_MORE := [Rect2i(110, 118, 18, 8), Rect2i(110, 127, 18, 8), Rect2i(110, 136, 18, 9)]
const MF_RECYCLE := Rect2i(217, 1, 97, 79)
const MF_WINDOW := Rect2i(219, 3, 93, 76)  # view descriptor 0x2494E, centre 265,40, fy 37
## R&D screen buttons (0x1C554 / 0x10D3A).
const RD_PREV := Rect2i(16, 82, 30, 13)
const RD_NEXT := Rect2i(48, 82, 30, 13)
const RD_LESS := Rect2i(255, 41, 11, 10)
const RD_MORE := Rect2i(255, 57, 11, 10)
const RD_EXIT := Rect2i(240, 125, 40, 14)
const RD_RECYCLE := Rect2i(89, 0, 15, 52)
const RD_WINDOW := Rect2i(16, 8, 64, 62)  # view descriptor 0x24932, centre 47,38, fy 30
## Manufacture texts.
const MF_PERCENT := 0x255A
const MF_TOTALS := 0x24C0  # four chain totals, STORES, then the name position
const MF_STAGE := 0x2452
const MF_UNDEVELOPED := 0x245D
const MF_DESC_AT := 0x2524
const MF_EMPTY_ROW := 0x2528
const MF_ROW := 0x2544
const RD_DONE := 0x112F8
const RD_BUSY := 0x11307
const RD_FIGURES := 0x11318
const RD_WEIGHT := 0x11342
const RD_STAGES := [0x11368, 0x1136E, 0x11374]
## Save panel (0x23380): boxes, title, buttons, rows, file name.
const SV_SAVE := 0x237EA
const SV_LOAD := 0x237F9
const SV_BUTTONS := 0x23808
const SV_NAME := 0x2381D
const SV_DO := Rect2i(110, 154, 49, 8)
const SV_CANCEL := Rect2i(166, 154, 65, 8)
const SV_LIST := Rect2i(120, 64, 97, 64)
## Button rectangles (0x15BC, 0x16BA, 0x175E): x1, y1, x2, y2.
const BUTTON_RESOURCE := Rect2i(224, 116, 61, 13)
const BUTTON_MISSIONS := Rect2i(224, 138, 61, 13)
const BUTTON_RD := Rect2i(224, 160, 61, 12)
const BUTTON_OPS := Rect2i(224, 182, 61, 13)
const BUTTON_BACK := Rect2i(217, 0, 103, 105)  # the TACT panel: back to the hub
const LINK_RANGE := 32  # 0x1B18
## TACT / NAV panel of the hub (list 0x15BC): arrows nudge the selected
## waypoint (0x18C8..: up, left, right, down), the button below steps through
## the waypoints (0x1994), six buttons pick a vehicle slot (0x481C..).
const NAV_ARROWS := [Rect2i(240, 25, 17, 17), Rect2i(228, 38, 17, 17), Rect2i(257, 38, 17, 17),
	Rect2i(240, 55, 17, 17)]
const NAV_NEXT := Rect2i(296, 52, 17, 17)
const NAV_SLOTS := [Rect2i(265, 67, 16, 16), Rect2i(283, 67, 16, 16), Rect2i(301, 67, 16, 16),
	Rect2i(265, 85, 16, 16), Rect2i(283, 85, 16, 16), Rect2i(301, 85, 16, 16)]
const MARK_WAYPOINT := 0x2036E4
const VEHICLE_ICONS := 0x205E7E  # five-row map icons; byte offset per state at 0xE0D2
const NAV_COORDS := 0x17FC  # "x" and "z" of the selected waypoint in the TACT panel
const NAV_NO_COORDS := 0x180F
const NAV_DRAG := 0x480A  # the dragged point's position, by the mouse
const MINE_STATUS := 0x1D2C
const MINE_AT := 0x1D6E
const MINE_AMOUNT := 0x1D72
const MINE_NONE := 0x1D82
const MINE_OURS := 0x1D90
const MINE_THEIRS := 0x1DA4

var exe: AmigaExe
var map: WorldMap
var strategy: Strategy
var text: GameText
var base := PackedByteArray()
var buf := PackedByteArray()
var pal := PackedColorArray()
var view := TextureRect.new()
var info := Label.new()
var briefing := MissionPage.new()  # port: the MISSIONS page
var mode := HUB
var page: int:  # 0x4A9E
	get:
		return Game.mission_page
	set(v):
		Game.mission_page = v
var popup: Strategy.Mine = null  # MINE STATUS shown
var drag: Strategy.Mine = null
var drag_far := false  # 0x1DB8
var drag_frames := 0  # 0x1C20
var mouse := Vector2i.ZERO
var nav_slot := -1  # 0x487C
var nav_point := -1  # 0x487E: selected waypoint, 1.. (-1 none)
var nav_speed := 0  # 0x1992
var nav_held := -1  # arrow kept pressed (bit 0-3)
var wp_drag := -1  # route point being dragged (0x4880)
var wp_frames := 0  # 0x47C6
var wp_saved: Array = []
var wp_float := false  # a new point following the mouse until the next click (0x4540)
var show_info := true
var fast := false
var _acc := 0.0
var _blank := 0
var _dirty := true
var pictures := {}  # mode -> [indices, palette]
var item := 0  # 0x11B8A
var factory: Strategy.Factory = null  # 0x2178
var back_mode := HUB
var yaw := 0  # 0x1D678
var item_view: ModelView  # manufacture / R&D / hangar stores window
var box_view: ModelView  # hangar vehicle box
var floor_view: ModelView  # the vehicle standing in the hangar
var shapes: Array[Shapes.Shape] = []
var held := Callable()  # a button kept pressed repeats (0x135A / 0x135C)
var held_rect := Rect2i()
var held_wait := 0
var held_step := 0
var held_min := 2
var hg_slot := -1  # 0x11B82
var hg_list := 0  # position in the stores list (0x12132)
var hg_drag := 0  # 0 none, 1 a pack from the stores, 2 a hardpoint's load, 3 the vehicle
var hg_item := -1
var hg_count := 0
var hg_point := -1
var ops_page := PAGE_CONFIG
var ops_bars := PackedInt32Array([0, 0, 0, 0])  # shown slider values (0xE756..)
var ops_log_end := -1  # last log entry shown (0xD31C); -1 = the newest
var ops_spin := 0  # 0xD4C6: map heading
var ops_spin_rate := -8  # 0xD4CA
var ops_spinning := false  # 0xD4C8
var ops_view := 1  # 0xDA06: 0 grid, 1 relief, 2 both (1 at the start)
var ops_focus := -1  # 0xCCDC: the vehicle slot the map follows
var ops_ask := false
var ops_map: OpsMap
var save_mode := 0  # 0 = none, 1 = save, 2 = load
var save_slot := 0  # 0x23AF4
var save_name := "            "  # 0x23822
var save_pos := 0  # 0x23AF2


func _ready() -> void:
	# Mouse events are read in _unhandled_input: none of the screen's controls
	# may take them first (a Control's default filter stops them).
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(view)
	add_child(briefing)  # under everything else that opens
	info.add_theme_font_size_override("font_size", 8)
	info.add_theme_color_override("font_outline_color", Color.BLACK)
	info.add_theme_constant_override("outline_size", 3)
	info.position = Vector2(2, 0)
	add_child(info)
	if not Game.ensure():
		info.text = Game.error
		return
	exe = Game.exe
	shapes = Game.shapes
	map = Game.map
	strategy = Game.strategy
	text = GameText.new(exe)
	Shapes.patterns = exe  # the models' fill patterns, as in the 3D view
	base = Sq3.decode(GameFiles.bytes("RESRC12.SQ3"))
	pal = exe.palette(PANEL_PAL)
	pictures[MANUFACTURE] = [Sq3.decode(GameFiles.bytes("MANU9c.SQ3")), pal]
	pictures[RESEARCH] = [Sq3.decode(GameFiles.bytes("R&D6.SQ3")), exe.palette(RD_PAL)]
	pictures[OPS] = [Sq3.decode(exe.mem.slice(OPS_PICTURE, OPS_PICTURE + 0x9000)), exe.palette(OPS_PAL)]
	pictures[HANGAR] = [Sq3.decode(exe.mem.slice(HG_PICTURE, HG_PICTURE + 0x9000)), exe.palette(HG_PAL)]
	floor_view = ModelView.new(self)
	item_view = ModelView.new(self)
	box_view = ModelView.new(self)
	ops_map = OpsMap.new(self)
	move_child(info, -1)
	_pad_ready()
	if not Game.started:
		_ops_open(PAGE_CONFIG)  # the start menu
	elif Game.screen == Game.SCREEN_OPS:
		_ops_open(PAGE_MAP)
	elif Game.screen == Game.SCREEN_TACT:
		mode = HUB
	elif Game.screen == Game.SCREEN_HANGAR:  # only the pad comes this way
		hg_slot = Game.hangar_slot
		_hangar_open()
		pad_used = true
		_focus_point()
	Game.screen = Game.SCREEN_NONE
	_redraw()


## The rotating item in the screens' 3D window (0x1D5BE): shape from the
## item's +$08 type offset, at four times its size (+$16) in front, pitched by
## 0xC8 and turned by 16 per frame.
##
## 0x1D5FA, which draws it (and the hangar's vehicle box and floor), builds
## its view (0x1EECE) with 0x1EFBE = 2: the view matrix's z row is asr'd by 2,
## so every depth is a quarter and the shape comes out four times the size:
## the same as four times the window's focal length (DEPTH_ZOOM).
const DEPTH_ZOOM := 4
func _model_update() -> void:
	var win := Rect2i()
	var fy := 0
	var shown := item
	# The descriptors' focal length: fx both ways (0x1EECE scales the view's x
	# and z rows by the x-scale word, which brings fy to fx; see Cockpit.FOCAL).
	if mode == MANUFACTURE:
		win = MF_WINDOW
		fy = 46  # 0x2494E
	elif mode == RESEARCH:
		win = RD_WINDOW
		fy = 31  # 0x24932
	elif mode == HANGAR:
		win = Rect2i(11, 123, 84, 58)  # 0x2496A: centre 52,151, fx 41
		fy = 41
		shown = _hangar_item()
	_hangar_models()
	ops_map.update(mode == OPS and ops_page == PAGE_MAP and save_mode == 0 and not ops_ask, self)
	if win.size.x == 0 or save_mode != 0 or shown < 0:
		item_view.hide_shape()
		return
	var id := _item_shape(shown)
	var d := float(exe.s32(shapes[id].addr + 0x16) * 4) if id >= 0 else 1.0
	item_view.show_shape_game(win, fy * DEPTH_ZOOM, shapes, id, model_palette(pictures[mode][1]), Vector3(0, 0, d),
		Vector3i(0xC8, yaw, 0), exe)


## The screens draw their 3D models with plane 4 set, so a face's colour 0-15
## shows as the screen's colour 16-31 (the hangar: 18 the grey, 23 the brown,
## 25 and 28 the blues, 17 the white), not the picture's own 0-15 (the floor's
## browns). The patterns mix within those 16 the same way.
static func model_palette(screen: PackedColorArray) -> PackedColorArray:
	var p := PackedColorArray()
	for i in 32:
		p.append(screen[16 + (i & 15)] if screen.size() >= 32 else screen[i & (screen.size() - 1)])
	return p


func _item_shape(i: int) -> int:
	return map.shape_for_type(exe.s16(Strategy.ITEMS + i * Strategy.ITEM_SIZE + 8))


func _process(delta: float) -> void:
	if strategy == null:
		return
	_acc += delta
	var n := mini(floori(_acc * 50.0), 10)
	_acc -= n / 50.0
	if n == 10:
		_acc = 0.0
	Net.busy = wp_drag >= 0 or nav_held >= 0
	if Net.paused:
		n = 0
	for i in n:
		_blank += 1
		yaw = (yaw + 16) & 0x7FF
		_hold_tick()
		strategy.vblank()
		# Port, two players: while somebody drives, the world keeps the 3D view's
		# pace, a pass every five vertical blanks.
		for k in ((1 if _blank % 5 == 0 or Net.guest() else 0) if Net.slow() else (8 if fast and not Net.linked() else 1)):
			Game.world_pass()  # 0x1CF50: the vehicles, the computer's forces, the shots, the strategy
		if Game.ended():  # 0xBD66: straight out of the game
			get_tree().change_scene_to_file("res://game_over.tscn")
			return
		if drag != null:
			drag_frames += 1
		_nav_tick()
	_pad_frame(delta)
	if pad_used:
		_pad_overlay.queue_redraw()
	if n > 0:
		_dirty = true
	if _dirty and _blank % 2 == 0:
		_redraw()


# --- Drawing ------------------------------------------------------------------

func _redraw() -> void:
	_dirty = false
	briefing.visible = false
	_model_update()
	if pictures.has(mode):
		buf = pictures[mode][0].duplicate()
		if mode == MANUFACTURE:
			_manufacture_screen()
		elif mode == HANGAR:
			_hangar_screen()
		elif mode == OPS:
			_ops_screen()
		else:
			_research_screen()
		if save_mode != 0:
			_save_panel()
		view.texture = ImageTexture.create_from_image(Sq3.to_image(buf, pictures[mode][1]))
		info.visible = false
		return
	buf = base.duplicate()
	if mode == MISSIONS:
		_fill(16, 4, 191, 191, 1)  # 0x1408
	else:
		_sites()
		if mode == HUB:
			_missions_on_map()
			_routes()
		if drag != null:
			var p := _site_pos(drag.site)
			_line(p, mouse, 0xF045 if drag_far else 0xF054)
		if popup != null:
			_mine_status(popup)
	if save_mode != 0:
		_save_panel()
	view.texture = ImageTexture.create_from_image(Sq3.to_image(buf, pal))
	info.visible = show_info
	if show_info:
		var s := strategy
		var line := "DAY %s  ROCKET %d%% / ENEMY %d%%  RATE %d / %d  SCIENTISTS %d" % [
			s.clock_text(), s.rocket_ours >> 16, s.rocket_enemy >> 16, s.rate_ours, s.rate_enemy,
			s.scientists]
		if not s.messages.is_empty():
			line += "\n" + s.messages[-1]
		info.text = line
	if mode == MISSIONS and save_mode == 0:
		briefing.open(strategy, page, info.get_minimum_size().y if show_info else 0.0)


## 0x26D6: every revealed factory and mine; ours yellow (colour 14 over the
## map's plane 4), the enemy's dark, destroyed ones blue; a factory that ran
## short blinks (0x4453 bit 2). Mines that supply a factory are joined to it.
func _sites() -> void:
	var blink := (_blank >> 4) & 1 == 1
	for f in strategy.factories:
		if not f.site.known:
			continue
		var c := _site_colour(f.site)
		if c == 14 and blink and f.starved:
			c = 1
		var p := _site_pos(f.site)
		_mark(p.x - 3, p.y - 3, MARK_FACTORY, c)
	for m in strategy.mines:
		if not m.site.known:
			continue
		var p := _site_pos(m.site)
		_mark(p.x - 3, p.y - 3, MARK_MINE, _site_colour(m.site))
		if m.factory >= 0:
			var fs := strategy.factories[m.factory].site
			var xh := fs.x >> 16
			var zh := 0x200 - (fs.z >> 16)
			var q := Vector2i((xh >> 2) + (xh >> 3) + 16, (zh >> 2) + (zh >> 3) + 3)  # 0x282C
			_line(p, q, 0xF064)


func _site_colour(st: WorldMap.Structure) -> int:
	if st.dead:
		return 12
	return 14 if st.cls < 16 else 0


## Map pixel of a site (0x275E): x * 3/8 + 16, (0x1FF - z) * 3/8 + 3 in 64K units.
func _site_pos(st: WorldMap.Structure) -> Vector2i:
	var xh := st.x >> 16
	var zh := 0x1FF - (st.z >> 16)
	return Vector2i(((xh * 3) >> 3) + 16, ((zh * 3) >> 3) + 3)


## 0x2A02: a 6-row marker, colour into planes 0-3.
func _mark(x: int, y: int, addr: int, c: int) -> void:
	for row in 6:
		var bits := exe.u16(addr + row * 2)
		for b in 16:
			if bits & (0x8000 >> b):
				_plot(x + b, y + row, c)


## 0x2872: a blitter line; each of planes 0-3 gets its own 16-pixel pattern
## (0x2864: none, solid, 0x3030, solid), picked by the colour word.
func _line(a: Vector2i, b: Vector2i, word: int) -> void:
	var pats := [0, 0xFFFF, 0x3030, 0xFFFF]
	var v := ((word << 1) | (word >> 15)) & 0xFFFF
	var plane := []
	for k in 4:
		plane.append(pats[(v & 6) >> 1])
		v = ((v >> 2) | (v << 14)) & 0xFFFF
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in steps + 1:
		var t := float(i) / maxf(steps, 1)
		var bit := 0x8000 >> (i & 15)
		var c := 0
		for k in 4:
			if plane[k] & bit:
				c |= 1 << k
		_plot(roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t)), c)


func _plot(x: int, y: int, c: int) -> void:
	if x < 0 or x >= 320 or y < 0 or y >= 200:
		return
	var o := y * 320 + x
	buf[o] = (buf[o] & 0x10) | c


## 0xE456: a filled box over all five planes.
func _fill(x: int, y: int, w: int, h: int, c: int) -> void:
	for py in range(y, mini(y + h + 1, 200)):
		for px in range(x, mini(x + w + 1, 320)):
			buf[py * 320 + px] = c


func _print(t: PackedByteArray, big: bool, one_line := false) -> void:
	text.big = big
	if one_line:
		var cut := t.find(0x0C)
		if cut >= 0:
			t = t.slice(0, cut + 1)
	text.draw(buf, t)


## 0x1C22..0x1D2A: the MINE STATUS box.
func _mine_status(m: Strategy.Mine) -> void:
	_fill(32, 32, 111, 61, 1)  # 0x1C90
	_fill(33, 33, 109, 59, 0)
	_print(strategy.text_at(MINE_STATUS), false)
	_print(strategy.text_at(MINE_AT), false)
	_print(strategy.text_at(MINE_OURS if m.site.cls <= 15 else MINE_THEIRS), false)
	_print(strategy.text_at(MINE_AT), false)
	for r in 4:
		# 0x1CF8: one line each (0x4E76 stops after the new-line code).
		var v: int = m.stock[r]
		if v == 0:
			_print(strategy.text_at(MINE_NONE), false, true)
		else:
			var t := strategy.text_at(MINE_AMOUNT)
			Strategy._patch_word(t, 4, v / 10000)  # 0x1D76
			Strategy._patch_word(t, 10, v % 10000)  # 0x1D7C
			_print(t, false, true)


# --- Input --------------------------------------------------------------------

## Port: a left-drag on the OPS map page turns the map (its heading, 0xD4C6),
## MAP_DRAG_RATE units of 0x800 a circle per pixel; SPIN's own turning waits
## while the button is held.
const MAP_DRAG_RATE := 4
var map_drag := false


func _map_drag(event: InputEvent) -> bool:
	var on_map := mode == OPS and ops_page == PAGE_MAP and not ops_ask and save_mode == 0
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# The press and release still go to the page's buttons (tabs, SPIN).
		if event.pressed and on_map and OpsMap.WIN.has_point(Vector2i(event.position)):
			map_drag = true
		elif not event.pressed:
			map_drag = false
		return false
	if event is InputEventMouseMotion and map_drag:
		if not on_map:
			map_drag = false
			return false
		ops_spin = (ops_spin - int(event.relative.x * MAP_DRAG_RATE)) & 0x7FF
		_dirty = true
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		_pad_button(event)
		_dirty = true
		return
	if event is InputEventMouse:
		mouse = Vector2i(event.position)
		if not _pad_synth:  # the pad keeps its fraction of a pixel
			_pad_pos = Vector2(mouse)
		if pad_used and event is InputEventMouseMotion and not _pad_synth:
			pad_used = false  # the real mouse took over
			_pad_overlay.queue_redraw()
	if net_panel.visible:  # port: it has the clicks and the keys
		if event is InputEventMouse:
			net_panel.pointer = Vector2(mouse)
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				net_panel.click(Vector2(mouse))
		elif event is InputEventKey and event.pressed:
			net_panel.key(event)
		return
	if _map_drag(event):
		return
	if event is InputEventMouseMotion and mode == HANGAR:
		_dirty = true
	if event is InputEventMouseMotion and wp_drag >= 0:
		_wp_follow()
		_dirty = true
	if event is InputEventMouseMotion and drag != null:
		var p := _site_pos(drag.site)
		if Vector2(mouse - p).length() > LINK_RANGE:
			drag_far = true
		if not MAP_RECT.has_point(mouse):
			_drop()
		_dirty = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_click()
		else:
			held = Callable()
			if nav_held >= 0:
				_route_sent()
			nav_held = -1
			nav_speed = 0
			if wp_drag >= 0 and not wp_float:
				_wp_release()
				if not wp_float:
					_route_sent()
			if drag != null:
				_drop()
			if hg_drag != 0:
				_hangar_drop()
		_dirty = true
	elif event is InputEventKey and event.pressed:
		_dirty = true
		if save_mode != 0:
			_save_key(event)
			return
		if event.ctrl_pressed and event.keycode in [KEY_S, KEY_L]:  # port: the quick save
			if event.keycode == KEY_S:
				quick_save()
			else:
				quick_load_key()
			return
		match event.keycode:
			KEY_P:  # port, two players: the partner's pause can be ended here too
				if Net.linked():
					Net.toggle_pause()
			KEY_S, KEY_L when Net.guest():
				Net._say("ONLY THE HOST CAN SAVE AND LOAD")
			KEY_S, KEY_L:
				save_mode = 1 if event.keycode == KEY_S else 2
				_save_open()
			KEY_ESCAPE:  # 0x20736: the operations screen
				if Game.started and mode != OPS:
					_ops_open(ops_page)
			KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6:  # 0x20752: a vehicle's cockpit
				var k: int = event.keycode - KEY_F1
				var v: Strategy.VehicleSlot = strategy.slots[k]
				if Game.started and v.design >= 0 and v.deployed:
					_enter(k)
			KEY_TAB:  # back into the vehicle we left in the 3D view
				var k := Game.last_slot
				if Game.started and k >= 0 and strategy.slots[k].design >= 0 and strategy.slots[k].deployed:
					_enter(k)
			KEY_H:
				show_info = not show_info
			KEY_QUOTELEFT:  # 0x206BC (OPS and TACT, in a game): the tower watch (0x136EC)
				if Game.started and (mode == OPS or mode == HUB) and strategy.next_base(3, true):
					Game.watch = true
					get_tree().change_scene_to_file("res://world_viewer.tscn")
			KEY_C:  # 0x20774 -> 0x20920: the next control mode (with Shift the same one)
				if not event.shift_pressed:
					_WV.control = (_WV.control + 1) % 4
		_dirty = true


# --- Port: the game pad (docs/superpowers/specs/2026-12-18-controller-design.md) ---
#
# The hangar and R&D: a highlight jumps between the screen's buttons (D-pad or
# left stick), A presses the highlighted one. Every other screen: a pointer
# (left stick, right stick for fine moves, D-pad a pixel), A is the left
# button. Both go through the mouse's own paths (synthesised mouse events).
# B is Esc (the R&D and manufacture screens: their EXIT; the save panel: cancel).

const PAD_SPEED := 200.0  # pointer, screen pixels a second at full tilt
const PAD_FINE := 50.0  # the right stick
const PAD_REPEAT := 0.22  # the highlight's stick repeat, seconds
var _focus_r := HG_STORES  # the highlighted button in the hangar / R&D
var _focus_mode_was := -1  # the mode the highlight was last placed for
## The highlight as an index into _focus_rects() (kept as the button itself,
## so it stays put when the list changes).
var focus: int:
	get:
		return _focus_rects().find(_focus_rect())
	set(i):
		var rs := _focus_rects()
		_focus_r = rs[clampi(i, 0, rs.size() - 1)]
var pad_used := false  # the pad was the last to move: its pointer / highlight is drawn
var _pad_pos := Vector2(160, 100)
var _pad_repeat := 0.0
var _pad_overlay := Control.new()
var _pad_synth := false  # the mouse event being handled is the pad's


var radial := RadialMenu.new()  # R1 held: the vehicles; L1 held: the quick save
const QUICK_ITEMS: Array[String] = ["QUICK SAVE", "QUICK LOAD"]
const QUICK_ICONS: Array[String] = ["save", "load"]
const YES_NO: Array[String] = ["YES", "NO"]
const YES_NO_ICONS: Array[String] = ["yes", "no"]
var _radial_held := -1  # the shoulder button that opened it
var _radial_confirm := false  # the menu is asking whether to quick load
var _pad_l2 := false
var _pad_r2 := false
const PAD_SCREENS := [HUB, RESOURCE, MISSIONS, RESEARCH, HANGAR, OPS]  # L2 / R2 in turn


var net_panel := NetPanel.new()  # port: 2 PLAYERS (Net)


## Port, two players: into the vehicle of slot `k`, unless the partner has it.
func _enter(k: int) -> void:
	if Net.taken(k):
		Net._say("THE OTHER PLAYER HAS THAT VEHICLE")
		return
	Game.launch_slot = k
	get_tree().change_scene_to_file("res://world_viewer.tscn")


## The selected slot's route as it now is, to the host.
func _route_sent() -> void:
	if Net.guest() and nav_slot >= 0:
		Net.act("route", [nav_slot, _route().duplicate(true)])


func _two_players() -> void:
	net_panel.start_game = func() -> void:
		Game.started = true
		_ops_open(PAGE_MAP)
	net_panel.pointer = Vector2(mouse)
	net_panel.open()


func _pad_ready() -> void:
	add_child(net_panel)
	_pad_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad_overlay.draw.connect(_pad_draw)
	add_child(_pad_overlay)
	add_child(radial)


func _radial_open() -> bool:
	return radial.visible


func _pad_screens_free() -> bool:
	return Game.started and save_mode == 0 and not net_panel.visible and not ops_ask and hg_drag == 0 and drag == null and wp_drag < 0


## R1 opens the vehicle menu (as in the 3D view), L1 the quick save and
## load; while one is open A picks and letting its button go closes it.
## True when the button was the menu's.
func _radial_button(b: int, down: bool) -> bool:
	if _radial_open():
		if b == _radial_held and not down:
			radial.close()
		elif b == JOY_BUTTON_A and down:
			var k := radial.chosen
			radial.close()
			if k >= 0:
				if _radial_held == JOY_BUTTON_LEFT_SHOULDER:
					_quick_radial_do(k)
				else:
					_radial_do(k)
		return true
	if b == JOY_BUTTON_LEFT_SHOULDER and down and save_mode == 0 and not ops_ask and hg_drag == 0 \
			and drag == null and wp_drag < 0:
		radial.open("SAVE", QUICK_ITEMS, QUICK_ICONS)
		_radial_held = b
		_radial_confirm = false
		return true
	if b != JOY_BUTTON_RIGHT_SHOULDER or not down or not _pad_screens_free():
		return false
	_radial_held = b
	radial.open_vehicles(strategy)
	return true


## The L1 menu's pick: quick save; quick load asks again (YES / NO) while
## L1 is still held.
func _quick_radial_do(k: int) -> void:
	if _radial_confirm:
		_radial_confirm = false
		if k == 0:
			_quick_load_now()
		return
	if k == 0:
		quick_save()
	elif not Game.quick_exists():
		strategy.say("NO QUICK SAVE")
	elif Pad.held(JOY_BUTTON_LEFT_SHOULDER):
		radial.open("QUICK LOAD?", YES_NO, YES_NO_ICONS)
		_radial_confirm = true


# --- Port: the quick save (Ctrl+S, Ctrl+L, the pad's L1) ------------------------

var _quick_ask_until := 0  # Time.get_ticks_msec(): a second Ctrl+L before this loads


func quick_save() -> void:
	if Net.guest():
		Net._say("ONLY THE HOST CAN SAVE")
	elif not Game.started or Game.ended():
		strategy.say("NO GAME TO SAVE")
	elif Game.quick_save(-1):
		strategy.say("QUICK SAVED")
	else:
		strategy.say("QUICK SAVE FAILED")


## Ctrl+L: the first asks, a second within Game.QUICK_CONFIRM_MS loads.
func quick_load_key() -> void:
	if Net.guest():
		Net._say("ONLY THE HOST CAN LOAD")
		return
	if not Game.quick_exists():
		strategy.say("NO QUICK SAVE")
		return
	if Time.get_ticks_msec() < _quick_ask_until:
		_quick_ask_until = 0
		_quick_load_now()
		return
	_quick_ask_until = Time.get_ticks_msec() + Game.QUICK_CONFIRM_MS
	strategy.say("CTRL+L AGAIN TO QUICK LOAD")


## Into the vehicle that was being driven, else the operations screen.
func _quick_load_now() -> void:
	if Net.guest():
		Net._say("ONLY THE HOST CAN LOAD")
		return
	var k := Game.quick_load()
	if k == -2:
		strategy.say("THE QUICK SAVE CANNOT BE READ")
		return
	if k >= 0:
		Game.launch_slot = k
		get_tree().change_scene_to_file("res://world_viewer.tscn")
		return
	map = Game.map
	strategy = Game.strategy
	popup = null
	drag = null
	factory = null
	strategy.say("QUICK LOADED")
	_ops_open(PAGE_MAP)


## A vehicle that is up: its cockpit; any other slot: the hangar on it.
func _radial_do(k: int) -> void:
	var v: Strategy.VehicleSlot = strategy.slots[k]
	if v.design >= 0 and v.deployed:
		_enter(k)
		return
	popup = null
	hg_slot = k
	hg_list = 0
	_hangar_open()
	_focus_point()


## L2 / R2: the previous / next screen of TACT, RESOURCE, MISSIONS, R&D,
## HANGAR, OPS (manufacture counts as RESOURCE).
func _pad_cycle(step: int) -> void:
	if not _pad_screens_free():
		return
	var at: int = PAD_SCREENS.find(RESOURCE if mode == MANUFACTURE else mode)
	var to: int = PAD_SCREENS[(maxi(at, 0) + step + PAD_SCREENS.size()) % PAD_SCREENS.size()]
	popup = null
	match to:
		HUB, RESOURCE, MISSIONS:
			mode = to
		RESEARCH:
			back_mode = mode if mode in [HUB, RESOURCE, MISSIONS] else HUB
			item = mini(item, Strategy.RESEARCHED - 1)
			mode = RESEARCH
		HANGAR:
			_hangar_open()
		OPS:
			back_mode = mode
			_ops_open(ops_page)
	if _focus_mode():
		_focus_point()
	_dirty = true


func _focus_mode() -> bool:
	return save_mode == 0 and popup == null and (mode == HANGAR or mode == RESEARCH)


## The highlight's stops: the screen's buttons, in the hangar the loaded
## hardpoints of a vehicle still here too.
func _focus_rects() -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	if mode == RESEARCH:
		out.assign([RD_PREV, RD_NEXT, RD_LESS, RD_MORE, RD_RECYCLE, RD_EXIT])
		return out
	for k in 6:
		out.append(Rect2i(108 + 16 * k, 167, 14, 14))
	out.append(HG_STORES)
	out.append(HG_PREV)
	out.append(HG_NEXT)
	out.append(HG_OPS)
	var v := _slot()
	if v != null and v.design >= 0 and not v.deployed:
		out.append(HG_BOX)
		for k in v.load.size():
			if v.load[k][1] > 0:
				out.append(strategy.hardpoint_rect(v.design, k))
	out.append_array(HG_LIFTS)
	return out


## For the tests and the hangar: highlight the stop `r`, if it is one.
func focus_on(r: Rect2i) -> void:
	if _focus_rects().has(r):
		_focus_r = r
		_focus_point()


## The highlighted button. On entering the hangar or R&D, or when it has gone
## (a returned load's hardpoint), a safe one: the stores (the vehicle box when
## there is a vehicle) or R&D's NEXT, never a lift, RECYCLE or EXIT.
func _focus_rect() -> Rect2i:
	var rs := _focus_rects()
	if _focus_mode_was != mode:
		_focus_mode_was = mode
		_focus_r = RD_NEXT if mode == RESEARCH else HG_STORES
	if not rs.has(_focus_r):
		_focus_r = RD_NEXT if mode == RESEARCH else (HG_BOX if rs.has(HG_BOX) else HG_STORES)
	return _focus_r


## The mouse sits on the highlight (the stores box shows a hardpoint's load).
func _focus_point() -> void:
	mouse = _centre(_focus_rect())
	_dirty = true


static func _centre(r: Rect2i) -> Vector2i:
	return r.position + r.size / 2


## The nearest stop in direction `dir`, favouring the straight line.
func _focus_move(dir: Vector2i) -> void:
	var rs := _focus_rects()
	var c := Vector2(_centre(_focus_rect()))
	var d := Vector2(dir)
	var best := -1
	var best_score := INF
	for i in rs.size():
		var o := Vector2(_centre(rs[i])) - c
		var along := o.dot(d)
		if rs[i] == _focus_r or along <= 0.0:
			continue
		var score := along + 2.0 * absf(o.cross(d))
		if score < best_score:
			best_score = score
			best = i
	if best >= 0:
		_focus_r = rs[best]
	_focus_point()


func _pad_mouse_button(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = Vector2(mouse)
	_pad_synth = true
	_unhandled_input(e)
	_pad_synth = false


func _pad_mouse_to(at: Vector2i) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(at - mouse)
	e.position = Vector2(at)
	_pad_synth = true
	_unhandled_input(e)
	_pad_synth = false


func _pad_button(e: InputEventJoypadButton) -> void:
	if strategy == null:
		return
	var b := e.button_index
	pad_used = true
	_pad_overlay.queue_redraw()
	if _radial_button(b, e.pressed):
		return
	if b == JOY_BUTTON_A:
		if not _focus_mode():
			_pad_mouse_button(e.pressed)
		elif mode == RESEARCH:  # its buttons repeat while held
			_focus_point()
			_pad_mouse_button(e.pressed)
		elif e.pressed:
			_hangar_a()
		return
	if not e.pressed:
		return
	if net_panel.visible:  # port: B or Start leaves it; the D-pad moves the pointer
		if b == JOY_BUTTON_B or b == JOY_BUTTON_START:
			net_panel.close()
		if not b in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			return
	if wp_drag >= 0 and b in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_B]:
		_wp_cancel()
		if b == JOY_BUTTON_B:
			return
	match b:
		JOY_BUTTON_Y:
			_pad_waypoint(true)
		JOY_BUTTON_X:
			_pad_waypoint(false)
		JOY_BUTTON_START:  # the operations screen
			if Game.started and save_mode == 0:
				back_mode = mode
				_ops_open(ops_page)
		JOY_BUTTON_BACK:  # the hangar
			if Game.started and save_mode == 0:
				_hangar_open()
				_focus_point()
		JOY_BUTTON_B:
			if save_mode != 0:
				save_mode = 0
			elif popup != null:
				popup = null
			elif mode == RESEARCH or mode == MANUFACTURE:
				mode = back_mode  # their EXIT
			elif Game.started and mode != OPS:
				back_mode = mode
				_ops_open(ops_page)
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			var d: Vector2i = {JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN,
				JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT}[b]
			pad_used = true
			if _focus_mode():
				_focus_move(d)
			else:
				_pad_pos = (_pad_pos + Vector2(d)).clamp(Vector2.ZERO, Vector2(319, 199))
				_pad_mouse_to(Vector2i(_pad_pos))
			_pad_overlay.queue_redraw()


## TACT, port: Y puts a waypoint where the pointer is at the end of the chosen
## vehicle's route (snapping to a site as a dropped one does), X takes off the
## one by the pointer, else the selected one. With no vehicle chosen on the
## NAV panel: the one last driven, else the first that is up.
func _pad_waypoint(add: bool) -> void:
	if mode != HUB or not Game.started or save_mode != 0 or popup != null or wp_drag >= 0:
		return
	if nav_slot < 0:
		var up := func(k: int) -> bool: return k >= 0 and strategy.slots[k].deployed and not Net.taken(k)
		var k := Game.last_slot
		if not up.call(k):
			k = -1
			for i in strategy.slots.size():
				if up.call(i):
					k = i
					break
		if k < 0:
			strategy.say("NO VEHICLE IS OUT: CHOOSE ONE ON THE NAV PANEL")
			return
		nav_slot = k
	var r := _route()
	if add:
		if not MAP_RECT.has_point(mouse):
			return
		if r.size() - 1 >= 4:
			strategy.say("A ROUTE HAS FOUR WAYPOINTS AT MOST")
			return
		var p := [clampi(mouse.x, 0x13, 0xCC), clampi(mouse.y, 7, 0xC0), 0, 0]
		strategy.snap_point(p, Vector2i(p[0], p[1]))
		var last: Array = r[-1]
		if absi(last[0] - p[0]) <= 3 and absi(last[1] - p[1]) <= 3:  # as one dropped on its neighbour
			return
		r.append(p)
		nav_point = r.size() - 1
	else:
		var best := nav_point if nav_point > 0 and nav_point < r.size() else -1
		var near := 8.0
		for k in range(1, r.size()):
			var d := Vector2(r[k][0], r[k][1]).distance_to(Vector2(mouse))
			if d < near:
				near = d
				best = k
		if best < 0:
			return
		r.remove_at(best)
		nav_point = r.size() - 1 if r.size() > 1 else -1
	_route_sent()


## Port: B, or leaving the screen, while a waypoint is on the pointer: a new
## one is dropped, one being moved goes back.
func _wp_cancel() -> void:
	var r := _route()
	if wp_drag < r.size():
		if wp_float:
			r.remove_at(wp_drag)
			nav_point = -1
		else:
			r[wp_drag] = wp_saved
	wp_drag = -1
	wp_float = false


## A in the hangar, as the drags would do it: the stores' item onto the
## vehicle box (a vehicle into an empty slot, a weapon onto the hardpoint that
## takes it nearest the box's middle); a hardpoint's load or the vehicle back
## onto the stores; any other button pressed and let go.
func _hangar_a() -> void:
	var r := _focus_rect()
	var to := Vector2i(-1, -1)
	if r == HG_STORES:
		to = _centre(HG_BOX)
	elif HG_BOX.encloses(r):  # the box or a hardpoint in it
		to = _centre(HG_STORES)
	mouse = _centre(r)
	_pad_mouse_button(true)
	if to.x >= 0:
		mouse = to
	_pad_mouse_button(false)
	_focus_point()


## Once a display frame: the menu, L2 / R2, the pointer or the highlight from the sticks.
func _pad_frame(delta: float) -> void:
	if strategy == null:
		return
	if _radial_open():
		if not Pad.held(_radial_held):  # the pad unplugged
			radial.close()
		var l := Pad.stick(true)
		var r := Pad.stick(false)
		radial.pick(l if l.length() >= r.length() else r)
		return
	var l2 := Pad.value(JOY_AXIS_TRIGGER_LEFT) > 0.4
	var r2 := Pad.value(JOY_AXIS_TRIGGER_RIGHT) > 0.4
	if l2 and not _pad_l2:
		pad_used = true
		_pad_cycle(-1)
	if r2 and not _pad_r2:
		pad_used = true
		_pad_cycle(1)
	_pad_l2 = l2
	_pad_r2 = r2
	if _focus_mode():
		var st := Pad.stick(true)
		if st.length() < 0.5:
			_pad_repeat = 0.0
			return
		_pad_repeat -= delta
		if _pad_repeat > 0.0:
			return
		_pad_repeat = PAD_REPEAT
		var d := Vector2i(roundi(st.x), 0) if absf(st.x) > absf(st.y) else Vector2i(0, roundi(st.y))
		pad_used = true
		_focus_move(d)
		_pad_overlay.queue_redraw()
		return
	var v := Pad.stick(true) * PAD_SPEED + Pad.stick(false) * PAD_FINE
	if v == Vector2.ZERO:
		return
	pad_used = true
	_pad_pos = (_pad_pos + v * delta).clamp(Vector2.ZERO, Vector2(319, 199))
	_pad_mouse_to(Vector2i(_pad_pos))
	_pad_overlay.queue_redraw()


func _pad_draw() -> void:
	if not pad_used or strategy == null:
		return
	if _focus_mode():
		var r := _focus_rect()
		_pad_overlay.draw_rect(Rect2(r).grow(1.0), Color(1.0, 0.85, 0.2), false, 1.0)
		return
	if mode == HUB and Game.started and save_mode == 0 and popup == null and not net_panel.visible:
		var hint := "Y ADD WAYPOINT    X REMOVE    A MOVE"
		if wp_drag >= 0:
			hint = "A PLACE    B CANCEL" if wp_float else "LET GO TO PLACE    B CANCEL"
		if nav_slot >= 0:
			hint = "VEHICLE %d    " % (nav_slot + 1) + hint
		var wide := HudKit.width(hint, HudKit.SMALL)
		_pad_overlay.draw_rect(Rect2(112 - wide / 2.0 - 3, 187, wide + 6, 8.5), Color(0, 0, 0, 0.7))
		HudKit.text(_pad_overlay, Vector2(112, 187.5), hint, Color.WHITE, HudKit.SMALL, 0.5)
	var p := Vector2(mouse) + Vector2(0.5, 0.5)
	var arrow := PackedVector2Array([p, p + Vector2(0, 9), p + Vector2(2.5, 6.5), p + Vector2(5, 11),
		p + Vector2(6.5, 10), p + Vector2(4.5, 6), p + Vector2(7, 6)])
	_pad_overlay.draw_colored_polygon(arrow, Color.WHITE)
	_pad_overlay.draw_polyline(arrow + PackedVector2Array([p]), Color.BLACK, 1.0)


func _click() -> void:
	if strategy == null:
		return
	if popup != null:
		popup = null
		return
	if save_mode != 0:
		_save_click()
		return
	if mode == MANUFACTURE:
		_manufacture_click()
		return
	if mode == RESEARCH:
		_research_click()
		return
	if mode == HANGAR:
		_hangar_press()
		return
	if mode == OPS:
		_ops_click()
		return
	if mode == HUB and _nav_click():
		return
	if BUTTON_RESOURCE.has_point(mouse):
		mode = RESOURCE
	elif BUTTON_MISSIONS.has_point(mouse):
		mode = MISSIONS
	elif BUTTON_RD.has_point(mouse):
		back_mode = mode
		item = mini(item, Strategy.RESEARCHED - 1)  # 0x10BFA
		mode = RESEARCH
	elif BUTTON_OPS.has_point(mouse):
		back_mode = mode
		_ops_open(ops_page)
	elif mode != HUB and BUTTON_BACK.has_point(mouse):
		mode = HUB
	elif mode == MISSIONS:
		# 0x4AE8 / 0x4AA2: top half back, bottom half on.
		if Rect2i(0, 0, 209, 100).has_point(mouse):
			page = maxi(page - 1, 0)
		elif Rect2i(0, 100, 209, 100).has_point(mouse):
			page = mini(page + 1, strategy.available.size() - 1)
	elif mode == RESOURCE and MAP_RECT.has_point(mouse):
		_map_click()


## 0x1A16: what is under the mouse (within 3 pixels of a marker).
func _site_at(list: Array) -> Variant:
	for s in list:
		if not s.site.known:
			continue
		var p := _site_pos(s.site)
		if absi(p.x - mouse.x) <= 3 and absi(p.y - mouse.y) <= 3:
			return s
	return null


func _map_click() -> void:
	var f = _site_at(strategy.factories)
	if f != null:
		if not f.site.dead:  # 0x1E82: any revealed factory still standing
			factory = f
			back_mode = mode
			mode = MANUFACTURE
		return
	var m = _site_at(strategy.mines)
	if m == null or m.site.cls != 5:  # 0x1AA0: only our own mines
		return
	drag = m
	drag_far = false
	drag_frames = -8  # 0x1AA8


## 0x1B42..0x1C1E: a short click shows the mine's status; a drag ending on one
## of our factories links the mine to it, anywhere else unlinks it. A drag that
## went further than 32 pixels never links.
func _drop() -> void:
	var m := drag
	drag = null
	if drag_frames < 0:
		popup = m
		return
	if drag_far:
		Net.act("unlink_mine", [m.index])
		return
	var f = _site_at(strategy.factories)
	if f == null:
		Net.act("unlink_mine", [m.index])
		return
	Net.act("link_mine", [m.index, f.index])


# --- Manufacture screen (MANU9c, 0x1EA0) --------------------------------------

## 0x21E4: progress, the three orders, the chain totals, the stores, the name,
## stage and description of the item under the cursor.
func _manufacture_screen() -> void:
	var f := factory
	var s := strategy
	var head: int = f.queue[0][0]
	var t := s.text_at(MF_PERCENT)
	Strategy._patch_word(t, 8, s.progress(f))  # 0x2562
	_print(t, false)
	for k in 3:  # 0x246E, rows at y 120, 129, 138
		var y := 0x78 + 9 * k
		var q: Array = f.queue[k]
		if q[0] < 0:
			var e := s.text_at(MF_EMPTY_ROW)
			e[2] = y
			_print(e, false)
		else:
			var r := s.text_at(MF_ROW)
			r[2] = y
			Strategy._patch_word(r, 8, q[1])  # 0x254C
			Strategy._patch_word(r, 14, s.items[q[0]].stock)  # 0x2552
			r[18] = y  # 0x2556
			_print(r, false)
			_print(s.items[q[0]].name.to_ascii_buffer(), false)
	# 0x227A..0x239E: chain totals, blinking (colour 5) when a resource the
	# item needs has run out.
	var need := s.recipe_mask(head)
	var tot := s.text_at(MF_TOTALS)
	var at := [8, 28, 48, 68]  # the four number words in the block (0x24C8, ...)
	var colour := [4, 24, 44, 64]  # their colour bytes (0x24C4, ...)
	for r in 4:
		var v := s.chain_stock(f, r)
		var c := 0x0F
		if v == 0 and need & (1 << r) and (_blank >> 4) & 1:
			c = 0x05
		tot[colour[r]] = c
		Strategy._patch_word(tot, at[r], v / 10000)
		Strategy._patch_word(tot, at[r] + 6, v % 10000)
	var it := s.items[item]
	Strategy._patch_word(tot, tot.size() - 5, it.stock)  # 0x251E
	_fill(8, 178, 232, 13, 0)  # 0x23C0
	_print(tot, false)
	_print(it.name.to_ascii_buffer(), false)
	if it.developed < 0:
		_print(s.text_at(MF_UNDEVELOPED), false)
	else:
		var st := s.text_at(MF_STAGE)
		st[8] = 0x31 + it.developed
		_print(st, false)
	_print(s.text_at(MF_DESC_AT), false)
	var rec := Strategy.ITEMS + item * Strategy.ITEM_SIZE
	_print(s.text_at(rec + exe.s16(rec + 2)), false)  # 0x242C: description, offset from the record


func _manufacture_click() -> void:
	var f := factory
	if MF_EXIT.has_point(mouse):
		mode = back_mode
	elif MF_PREV.has_point(mouse):
		_hold(MF_PREV, func(): item = maxi(item - 1, 0), 10)  # 0x20F0
	elif MF_NEXT.has_point(mouse):
		_hold(MF_NEXT, func(): item = mini(item + 1, Strategy.ITEM_COUNT - 1), 10)  # 0x2132
	elif MF_RECYCLE.has_point(mouse):
		_hold(MF_RECYCLE, func(): Net.act("recycle", [item]), 12)  # 0x10F2A
	else:
		for k in 3:
			if MF_SLOTS[k].has_point(mouse):  # 0x2184
				Net.act("set_order", [f.index, k, item, 1])
			elif MF_MORE[k].has_point(mouse):  # 0x2000: only with an item, at most 99
				_hold(MF_MORE[k], func():
					if f.queue[k][0] >= 0 and f.queue[k][1] < 99:
						Net.act("order_step", [f.index, k, 1]), 10)
			elif MF_LESS[k].has_point(mouse):  # 0x207A
				_hold(MF_LESS[k], func():
					if f.queue[k][1] > 0:
						Net.act("order_step", [f.index, k, -1]), 10)


# --- R&D screen (R&D6, 0x10BF4) -----------------------------------------------

## 0x110F0 (device number, weight, the three stages, the developed one
## highlighted), 0x11212 (scientists), 0x1106A (status, percent, stock, name).
func _research_screen() -> void:
	var s := strategy
	var it := s.items[item]
	var t := s.text_at(RD_FIGURES)
	Strategy._patch_word(t, 8, s.research_percent(it))  # 0x11320
	Strategy._patch_word(t, 14, it.stock)  # 0x11326
	Strategy._patch_word(t, 32, item + 1)  # 0x11338
	t.append((16 - it.name.length()) >> 1)  # 0x1133F: a tab that centres the name
	var w := s.text_at(RD_WEIGHT)
	Strategy._patch_word(w, 30, it.stages[it.developed].weight if it.developed >= 0 else 0)  # 0x11360
	_print(w, false)
	for k in it.stages.size():
		var h := s.text_at(RD_STAGES[k])
		h[1] = 1 if k == it.developed else 0x0C  # 0x11369..
		_print(h, false)
		_print(s.text_at(it.stages[k].addr + it.stages[k].info), false)
	# 0x11212: free scientists five to a row from 272,24; the item's in two
	# columns, one figure per five at 216 and one per one at 240.
	var n := s.scientists
	var fr := 0
	var y := 24
	while n > 0:
		for k in 5:
			if n <= 0:
				break
			_figure(272 + 8 * k, y, fr)
			fr = (fr + 1) % 5
			n -= 1
		fr = (fr + 1) % 5
		y += 12
	for k in it.scientists / 5:
		_figure(216, 24 + 12 * k, k % 5)
	for k in it.scientists % 5:
		_figure(240, 24 + 12 * k, k % 5)
	if it.researching < 0:  # 0x11084
		_print(s.text_at(RD_DONE), false)
	elif it.scientists > 0:
		_print(s.text_at(RD_BUSY), false)
	_print(t, false)
	_print(it.name.to_ascii_buffer(), false)


## 0x1DEF8: a 16x11 figure, five planes one after the other.
func _figure(x: int, y: int, frame: int) -> void:
	var a := SCIENTIST + frame * 0x6E
	for row in 11:
		for b in 16:
			var c := 0
			for p in 5:
				if exe.u16(a + p * 22 + row * 2) & (0x8000 >> b):
					c |= 1 << p
			if c != 0 and x + b < 320 and y + row < 200:
				buf[(y + row) * 320 + x + b] = c


func _research_click() -> void:
	var s := strategy
	if RD_EXIT.has_point(mouse):
		mode = back_mode
	elif RD_PREV.has_point(mouse):
		_hold(RD_PREV, func(): item = maxi(item - 1, 0), 10)  # 0x10D56
	elif RD_NEXT.has_point(mouse):
		_hold(RD_NEXT, func(): item = mini(item + 1, Strategy.RESEARCHED - 1), 10)  # 0x10DB2
	elif RD_MORE.has_point(mouse):  # 0x10E12: at most 30 on one item
		_hold(RD_MORE, func():
			if s.items[item].scientists < 30:
				Net.act("scientists", [item, 1]), 6, 1)
	elif RD_LESS.has_point(mouse):  # 0x10E98
		_hold(RD_LESS, func(): Net.act("scientists", [item, -1]), 6, 1)
	elif RD_RECYCLE.has_point(mouse):
		_hold(RD_RECYCLE, func(): Net.act("recycle", [item]), 12)


## Buttons that repeat while held: the action now, again after `first`
## frames, each wait one frame shorter down to `least` (0x135A).
func _hold(r: Rect2i, action: Callable, first: int, least := 2) -> void:
	action.call()
	held = action
	held_rect = r
	held_step = first
	held_wait = first
	held_min = least


func _hold_tick() -> void:
	if not held.is_valid():
		return
	if not held_rect.has_point(mouse):
		held = Callable()
		return
	held_wait -= 1
	if held_wait > 0:
		return
	held.call()
	held_step = maxi(held_step - 1, held_min)
	held_wait = held_step
	_dirty = true


# --- Save and load panel (0x23380) ----------------------------------------------

func _save_open() -> void:
	save_pos = 0
	_save_pick(save_slot)


## 0x23694: picking a slot copies its name into the edit line.
func _save_pick(slot: int) -> void:
	save_slot = clampi(slot, 0, 7)
	var name := Strategy.slot_names()[save_slot]
	save_name = (name + "            ").substr(0, 12)


func _save_panel() -> void:
	_fill(0x62, 0x28, 0x8C, 0x82, 0x11)
	_fill(0x64, 0x2A, 0x88, 0x7E, 0x13)
	_fill(0x77, 0x3F, 0x61, 0x41, 0x14)
	_fill(0x77, 0x87, 0x61, 9, 0x17)
	text.eight = true
	_print(strategy.text_at(SV_SAVE if save_mode == 1 else SV_LOAD), false)
	_print(strategy.text_at(SV_BUTTONS), false)
	var names := Strategy.slot_names()
	for k in 8:
		var row := PackedByteArray([0x1C, 0x78, 0x38 + 8 * (k + 1), 0x1E, 0x9F if k == save_slot else 0x0A])
		row.append_array((names[k] + "            ").substr(0, 12).to_ascii_buffer())
		_print(row, false)
	var line := strategy.text_at(SV_NAME)
	line = line.slice(0, 5)
	line.append_array(save_name.to_ascii_buffer())
	_print(line, false)
	if save_mode == 1:  # 0x237DC: the cursor
		_print(PackedByteArray([0x1C, 0x78 + 8 * save_pos, 0x88, 0x1E, 0x9F, save_name.unicode_at(save_pos)]), false)
	text.eight = false


func _save_click() -> void:
	if SV_CANCEL.has_point(mouse):
		save_mode = 0
	elif SV_DO.has_point(mouse):
		_save_do()
	elif SV_LIST.has_point(mouse):
		_save_pick((mouse.y - 64) >> 3)
	elif save_mode == 1 and Rect2i(120, 136, 96, 8).has_point(mouse):
		save_pos = clampi((mouse.x - 120) >> 3, 0, 11)


## 0x23454: Return, Backspace, Delete (clear), the cursor keys, and A-Z 0-9
## space - _ . into the name.
func _save_key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_ESCAPE:
			save_mode = 0
		KEY_ENTER, KEY_KP_ENTER:
			_save_do()
		KEY_UP:
			_save_pick(save_slot - 1)
		KEY_DOWN:
			_save_pick(save_slot + 1)
		KEY_LEFT:
			save_pos = maxi(save_pos - 1, 0)
		KEY_RIGHT:
			save_pos = mini(save_pos + 1, 11)
		KEY_DELETE:
			save_name = "            "
			save_pos = 0
		KEY_BACKSPACE:
			if save_mode == 1 and save_pos > 0:
				save_pos -= 1
				save_name[save_pos] = " "
		_:
			var c := char(e.unicode).to_upper() if e.unicode > 0 else ""
			if save_mode == 1 and c.length() == 1 and (c in " -_." or (c >= "0" and c <= "9") or (c >= "A" and c <= "Z")):
				save_name[save_pos] = c
				save_pos = mini(save_pos + 1, 11)


func _save_do() -> void:
	if save_mode == 1:
		if strategy.save_to(save_slot, save_name):
			strategy.say("GAME SAVED")
	else:
		var d = Strategy.read_slot(save_slot)
		if d == null:
			strategy.say("NO GAME IN THAT SLOT")
			return
		_load_game(d)
	save_mode = 0


## A save remembers which launch site the game kept, so the map is rebuilt
## with the same one before the state goes back in.
func _load_game(d: Dictionary) -> void:
	if not Game.load_game(d):
		strategy.say("THAT SAVE CANNOT BE READ")
		return
	map = Game.map
	strategy = Game.strategy
	strategy.say("GAME LOADED")
	popup = null
	drag = null
	factory = null
	if mode == MANUFACTURE:
		mode = RESOURCE


# --- Hangar (equipment screen, 0x114B0) ------------------------------------------

## 0x114CE: the slot kept from last time, else the first empty one.
func _hangar_open() -> void:
	mode = HANGAR
	if hg_slot < 0:
		for k in Strategy.SLOTS:
			if strategy.slots[k].design < 0:
				hg_slot = k
				break
	hg_list = 0


func _slot() -> Strategy.VehicleSlot:
	return strategy.slots[hg_slot] if hg_slot >= 0 else null


## The item the stores box shows: the load of the hardpoint under the mouse,
## else the list's current item (0x11EFC).
func _hangar_item() -> int:
	if hg_drag != 0:
		return hg_item
	var v := _slot()
	if v != null and v.design >= 0:
		for k in v.load.size():
			if v.load[k][1] > 0 and strategy.hardpoint_rect(v.design, k).has_point(mouse):
				return v.load[k][0]
	if v == null:
		return -1
	var list := strategy.hangar_list(v)
	return list[clampi(hg_list, 0, list.size() - 1)] if list.size() > 0 else -1


func _hangar_models() -> void:
	var v := _slot()
	if mode != HANGAR or save_mode != 0 or v == null or v.design < 0:
		box_view.hide_shape()
		floor_view.hide_shape()
		return
	var id := _item_shape(v.design)
	var pal := model_palette(pictures[HANGAR][1])
	# 0x1B890: the vehicle box, descriptor 0x24986 (x 218-306, y 131-186,
	# fy 27), at a distance from the table 0x1B920, angles 0x200, 0x200, 0.
	# The box is drawn in software into the screen as outlines (0x87A0 = 0x20,
	# see _wire_shape), not as a shaded model.
	box_view.hide_shape()
	# 0x11FBA: the vehicle on the hangar floor (full-screen descriptor 0x249A2)
	# until it has gone up a lift.
	if v.deployed:
		floor_view.hide_shape()
	else:
		var h := exe.s32(shapes[id].addr + 0x22) if id >= 0 else 0
		floor_view.show_shape_game(Rect2i(0, 0, 320, 200), 159 * DEPTH_ZOOM, shapes, id, pal,
			Vector3(0x220, -(h >> 1) - 0x100, 0x2800), Vector3i(0x60, 0x580, 0xC), exe)


func _hangar_screen() -> void:
	var s := strategy
	var v := _slot()
	var shown := _hangar_item()
	# 0x11ED6: the stores box.
	_fill(11, 123, 0x53, 0x39, 0x10)
	if shown >= 0:
		var it := s.items[shown]
		var t := s.text_at(HG_STOCK)
		Strategy._patch_word(t, 8, it.stock)  # 0x11F84
		_print(t, false)
		_print(it.name.to_ascii_buffer(), false)
		if it.developed >= 0:
			var w := s.text_at(HG_WEIGHT)
			Strategy._patch_word(w, 6, it.stages[it.developed].weight)  # 0x11F90
			_print(w, false)
		else:
			_print(s.text_at(HG_NO_WEIGHT), false)
	# 0x1B890 / 0x1B92A: the vehicle box with its hardpoints.
	_fill(218, 123, 0x58, 0x47, 0x10)
	if v != null and v.design >= 0:
		var flags := s.items[shown].flags if shown >= 0 else 0
		var hp := s.hardpoints(v.design)
		var t := s.text_at(HG_VEHICLE)
		Strategy._patch_word(t, 8, v.weight)  # 0x1B9FE
		_print(t, false)
		_print(s.items[v.design].name.to_ascii_buffer(), false)
		# 0x1B890: the vehicle's shape at the distance byte 0x1B920 x 128,
		# angles 0x200, 0x200, 0, before the hardpoint icons go on top.
		_wire_shape(_item_shape(v.design), Vector3(0, 0, exe.u8(0x1B920 + v.design) << 7),
			Vector3i(0x200, 0x200, 0))
		for k in v.load.size():
			var icon: int = 24 if v.load[k][1] <= 0 else v.load[k][0]
			if hp[k][3] & flags:
				icon += 30
			var r := s.hardpoint_rect(v.design, k)
			_icon(r.position.x, r.position.y, icon)
	_slot_buttons()
	# The pointer carries what is being dragged (0x2451C).
	if hg_drag != 0 and hg_item >= 0:
		_icon(mouse.x - 8, mouse.y - 8, hg_item)


## The hangar's vehicle box draws its shape with the face routines switched to
## outlines (0x1B8E0 sets 0x87A0 = 0x20, so every face mode jumps to 0x87E0):
## each face, in the order of its draw list, is cleared to the box's colour 16
## (0x88BE) and its edges drawn in colour 31 (0x8018 with all planes set; the
## hangar palette's 31 is green, 0x0D0), so later faces hide earlier ones'
## lines. Descriptor 0x24986: centre (262, 158), window x 218-306, y 131-186,
## focal length 44 with depths quartered (0x1EFBE = 2). The list is picked by
## the octant of the shape's position in its own axes (0x1F652), and a face
## shows the word of its side facing the eye, nothing if that word is 0
## (0x8782). The same switch is on raw key 0x19 (0x10B64) and 0x21032 in the
## 3D view; the port has not got those.
func _wire_shape(id: int, pos: Vector3, angles: Vector3i) -> void:
	if id < 0 or id >= shapes.size():
		return
	var sh: Shapes.Shape = shapes[id]
	var m := Aircraft.matrix_words(exe, angles.x, angles.y, angles.z)
	var win := Rect2i(218, 131, 89, 56)
	var f := 44.0 * DEPTH_ZOOM
	# Shape vertices are kept in Godot axes; the game's are (x, -y, -z).
	var proj := {}
	for o in sh.verts:
		var v: Vector3 = sh.verts[o]
		var g := Vector3(v.x, -v.y, -v.z)
		var p := Vector3(m[0] * g.x + m[1] * g.y + m[2] * g.z,
			m[3] * g.x + m[4] * g.y + m[5] * g.z,
			m[6] * g.x + m[7] * g.y + m[8] * g.z) / 16384.0 + pos
		var z := maxf(p.z, 1.0)
		proj[o] = Vector2(262.0 + p.x * f / z, 158.0 + p.y * f / z)
	# The octant of the shape in its own axes: M^T pos.
	var q := Vector3(m[0] * pos.x + m[3] * pos.y + m[6] * pos.z,
		m[1] * pos.x + m[4] * pos.y + m[7] * pos.z,
		m[2] * pos.x + m[5] * pos.y + m[8] * pos.z)
	var k := (4 if q.x >= 0 else 0) + (2 if q.y >= 0 else 0) + (1 if q.z >= 0 else 0)
	for face in Shapes.for_list(exe, sh, k).faces:
		var pts := PackedVector2Array()
		for o in face.idx:
			pts.append(proj[o])
		if pts.size() == 2:
			if face.front != 0 or face.back != 0:
				_wire_line(pts[0], pts[1], win)
			continue
		if pts.size() < 3:
			continue
		var cross := (pts[1] - pts[0]).cross(pts[2] - pts[1])
		var word := face.front if cross >= 0 else face.back
		if word == 0:
			continue
		_wire_fill(pts, win)
		for i in pts.size():
			_wire_line(pts[i], pts[(i + 1) % pts.size()], win)


## A face cleared to colour 16 inside the window (0x88BE).
func _wire_fill(pts: PackedVector2Array, win: Rect2i) -> void:
	var y0 := maxi(int(floor(Array(pts).map(func(p): return p.y).min())), win.position.y)
	var y1 := mini(int(ceil(Array(pts).map(func(p): return p.y).max())), win.end.y - 1)
	for y in range(y0, y1 + 1):
		var xs: Array[float] = []
		var yc := y + 0.5
		for i in pts.size():
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			if (a.y <= yc) != (b.y <= yc):
				xs.append(a.x + (yc - a.y) * (b.x - a.x) / (b.y - a.y))
		xs.sort()
		for j in range(0, xs.size() - 1, 2):
			for x in range(maxi(int(round(xs[j])), win.position.x), mini(int(round(xs[j + 1])), win.end.x - 1) + 1):
				buf[y * 320 + x] = 16


## An edge in colour 31, clipped to the window.
func _wire_line(a: Vector2, b: Vector2, win: Rect2i) -> void:
	var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y))) + 1
	n = mini(n, 2000)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var x := int(round(p.x))
		var y := int(round(p.y))
		if win.has_point(Vector2i(x, y)):
			buf[y * 320 + x] = 31


## 0x1B71C: the six slot buttons (rectangles 0x1C5C6, (108 + 16k, 167)), an
## icon each from the hangar's icon bank: 25 ("NA") for an empty slot, 26 for
## a vehicle out of action (record state 14 or more; 27 for state 0x1E, which
## only a teleport under way has), else the vehicle's own item icon; the slot
## on show gets the lit one (+30) and the partner's (0xFCFC) the
## overlay 0x207C42 (icon 28) on top. Not on the start menu (0xCCE2).
func _slot_buttons() -> void:
	if not Game.started:
		return
	for k in Strategy.SLOTS:
		var v: Strategy.VehicleSlot = strategy.slots[k]
		var icon := 25
		if v.design >= 0:
			icon = v.design
			if v.deployed and (v.wreck != null or v.dead_in_lift or v.lost_by != ""):
				icon = 26
		if k == hg_slot:
			icon += 30
		var x := exe.s16(SLOT_BUTTONS + k * 8)
		var y := exe.s16(SLOT_BUTTONS + k * 8 + 2)
		_icon(x, y, icon)
		# 0x1B790: the overlay is on the partner's vehicle (0xFCFC); without one
		# the port has always shown it on the vehicle just left.
		if k == (Net.partner_slot if Net.linked() else Game.last_slot):
			_icon(x, y, 28)


## 0x1DDE2: a 16x16 icon, four planes one after the other (32 bytes each);
## colour 0 lets the picture through.
func _icon(x: int, y: int, index: int) -> void:
	var a := HG_ICONS + index * 128
	for row in 16:
		for b in 16:
			var c := 0
			for p in 4:
				if exe.u16(a + p * 32 + row * 2) & (0x8000 >> b):
					c |= 1 << p
			if c != 0:
				_plot(x + b, y + row, c)


func _hangar_press() -> void:
	var s := strategy
	var v := _slot()
	# 0x11630: a loaded hardpoint first.
	if v != null and v.design >= 0 and not v.deployed:
		for k in v.load.size():
			if v.load[k][1] > 0 and s.hardpoint_rect(v.design, k).has_point(mouse):
				hg_drag = 2
				hg_point = k
				hg_item = v.load[k][0]
				return
	if HG_STORES.has_point(mouse):
		# 0x1199E: one pack, only for an empty slot or a vehicle still here.
		var it := _hangar_item()
		if v == null or v.deployed or it < 0:
			return
		var n: int = Net.act("take_pack", [it])
		if n > 0:
			hg_drag = 1
			hg_item = it
			hg_count = n
	elif HG_BOX.has_point(mouse):
		if v != null and v.design >= 0 and not v.deployed:  # 0x1181E
			hg_drag = 3
			hg_item = v.design
	elif HG_PREV.has_point(mouse):
		hg_list = maxi(hg_list - 1, 0)  # 0x11E6A
	elif HG_NEXT.has_point(mouse) and v != null:
		hg_list = mini(hg_list + 1, s.hangar_list(v).size() - 1)  # 0x11E9E
	elif HG_OPS.has_point(mouse):
		_ops_open(ops_page)
	else:
		for k in 6:
			if Rect2i(108 + 16 * k, 167, 14, 14).has_point(mouse) and k != hg_slot:  # 0x1203E
				hg_slot = k
				hg_list = 0
		for k in 3:
			if HG_LIFTS[k].has_point(mouse):
				_lift(k)


## Release after a drag: packs go onto the vehicle box (a vehicle into an
## empty slot), loads and the vehicle go back by dropping them on the stores
## box (0x11942, 0x1186A); anything else puts the pack back.
func _hangar_drop() -> void:
	var s := strategy
	var v := _slot()
	match hg_drag:
		1:
			var placed := false
			if HG_BOX.has_point(mouse):
				if v.design < 0:
					if hg_item < 9:
						Net.act("place_vehicle", [hg_slot, hg_item])
						hg_list = 0
						placed = true
				else:
					placed = Net.act("place_weapon", [hg_slot, hg_item, hg_count, mouse - Vector2i(8, 8)]) >= 0
			if not placed:
				Net.act("put_pack", [hg_item, hg_count])  # 0x11B9C
		2:
			if HG_STORES.has_point(mouse):
				Net.act("remove_weapon", [hg_slot, hg_point])
		3:
			if HG_STORES.has_point(mouse):
				Net.act("remove_vehicle", [hg_slot])
				hg_list = 0
	hg_drag = 0
	hg_item = -1


## 0x11CB4..: lift 1-3 (one per base). A vehicle already up is taken over
## (0x11DD0); one still here goes up if the lift is free.
func _lift(base: int) -> void:
	var v := _slot()
	if v == null or v.design < 0:
		return
	if not v.deployed and not Net.act("launch", [hg_slot, base]):
		strategy.say("LIFT NOT AVAILABLE")
		return
	_enter(hg_slot)


# --- OPS screen (0xC0E2) ------------------------------------------------------

func _ops_open(p: int) -> void:
	mode = OPS
	ops_page = p
	ops_log_end = -1


func _ops_clicks() -> int:
	if ops_page == PAGE_CONFIG:
		return OPS_CONFIG_GAME if Game.started else OPS_CONFIG_MENU
	return OPS_CLICKS[ops_page]


func _rects(a: int) -> Array:
	var out := []
	while exe.s16(a) != -1:
		out.append(Rect2i(exe.s16(a), exe.s16(a + 2), exe.s16(a + 4) - exe.s16(a) + 1,
			exe.s16(a + 6) - exe.s16(a + 2) + 1))
		a += 8
	return out


func _ops_screen() -> void:
	var s := strategy
	if ops_page != PAGE_CONFIG:
		# 0xC74A -> 0x1BBA0: the panel (48,18)-(271,108) cleared in planes 0-3.
		for y in range(18, 109):
			for x in range(48, 272):
				buf[y * 320 + x] &= 0x10
	if ops_page == PAGE_CONFIG:
		_ops_config()
	elif ops_page == PAGE_STATS:
		_ops_stats()
	elif ops_page == PAGE_MESSAGES:
		_ops_messages()
	elif ops_page == PAGE_MAP and not ops_ask and save_mode == 0:
		ops_map.draw(buf, self)
	_print(s.text_at(OPS_BAR[ops_page]), false)
	if ops_ask:
		_fill(0x56, 0x48, 0x94, 0x3C, 2)  # 0x2404E
		_fill(0x58, 0x4A, 0x90, 0x38, 0)
		_print(s.text_at(ASK_HEAD), true)
		_print(s.text_at(ASK_TEXT), true)
		_print(s.text_at(ASK_BUTTONS), true)


## 0xE6C0: a bar: filled to the value, a one-pixel marker, the rest of `width`.
func _bar(x: int, y: int, value: int, h: int, fill: int, mark: int, rest: int, width := 100) -> void:
	x += 1
	y += 1
	if value > 0:
		_fill(x, y, value, h, fill)
	_fill(x + value, y, 0, h, mark)
	if width - (value + 1) >= 0:
		_fill(x + value + 1, y, width - (value + 1), h, rest)


## 0xCA68: CONFIG: the difficulty bars (eased an eighth at a time, 0xE73C)
## and the frame round 1 PLAYER (0x135E).
func _ops_config() -> void:
	for k in 4:
		var want := Game.difficulty[k]
		var d := want - ops_bars[k]
		if d != 0:
			ops_bars[k] += d >> 3 if (d >> 3) != 0 else signi(d)
		_bar(exe.s16(OPS_SLIDERS + 8 * k), exe.s16(OPS_SLIDERS + 8 * k + 2), ops_bars[k], 6, 2, 1, 0)
	_control_icon()
	for k in 2:
		var a := OPS_PLAYERS + 8 * k
		var c := 3 if k == (1 if Net.state != Net.OFF else 0) else 0  # 0x1364
		var r := Rect2i(exe.s16(a), exe.s16(a + 2), exe.s16(a + 4) - exe.s16(a), exe.s16(a + 6) - exe.s16(a + 2))
		for x in range(r.position.x, r.end.x + 1):
			_plot(x, r.position.y, c)
			_plot(x, r.end.y, c)
		for y in range(r.position.y, r.end.y + 1):
			_plot(r.position.x, y, c)
			_plot(r.end.x, y, c)


## 0xC73E: STATS: the clock, rocket and rate bars (blinking when the race is
## going badly), and structures held, the enemy's and destroyed.
func _ops_stats() -> void:
	var s := strategy
	var t := s.text_at(OPS_CLOCK)
	var ck := ("Time %s" % s.clock_text()).to_ascii_buffer()
	t = t.slice(0, 6)
	t.append_array(ck)
	_print(t, true)
	for y in [0x1D, 0x23, 0x29, 0x2F]:
		_fill(0x8B, y, 0x66, 4, 15)
	var blink := 1 if (_blank >> 4) & 1 else 2
	var enemy := s.rocket_enemy >> 16
	var ours := s.rocket_ours >> 16
	_bar(0x8B, 0x1D, enemy, 2, blink if enemy >= 75 else 2, 1, 0)
	_bar(0x8B, 0x23, s.rate_enemy >> 2, 2, 2, 1, 0)
	var bad := ours >= 20 and (not s.is_completed(Strategy.MISSION_LAUNCH)
		or (ours >= 90 and not s.is_completed(Strategy.MISSION_FINAL)))
	_bar(0x8B, 0x29, ours, 2, blink if bad else 2, 1, 0)
	_bar(0x8B, 0x2F, s.rate_ours >> 2, 2, 2, 1, 0)
	var c := s.class_count
	var i := s.class_start
	var st := s.text_at(OPS_STATS)
	for row in [[18, 50, 82, 13, 29], [24, 56, 88, 5, 21], [30, 62, 94, 4, 20]]:
		Strategy._patch_word(st, row[0], c[row[3]])
		Strategy._patch_word(st, row[1], c[row[4]])
		Strategy._patch_word(st, row[2], i[row[3]] + i[row[4]] - c[row[3]] - c[row[4]])
	Strategy._patch_word(st, 160, enemy)  # 0xCA00
	Strategy._patch_word(st, 210, maxi(ours, 0))  # 0xCA32
	_print(st, false)


## 0xCCE4: MESSAGES: up to twelve log lines ending at the scroll position.
func _ops_messages() -> void:
	var s := strategy
	_print(s.text_at(OPS_LOG_HEAD), false)
	var end := s.log_entries.size() - 1 if ops_log_end < 0 else mini(ops_log_end, s.log_entries.size() - 1)
	for k in range(maxi(end - 11, 0), end + 1):
		var e: Array = s.log_entries[k]
		var t := PackedByteArray()
		var a: int = e[0]
		while exe.u8(a) != 0x0C:
			t.append(exe.u8(a))
			a += 1
		t.append(0x0C)
		text.stream = e[1]
		text._stream_i = 0
		_print(t, false)
	text.stream = PackedByteArray()


func _ops_click() -> void:
	if ops_ask:
		if ASK_YES.has_point(mouse):
			ops_ask = false
			Game.end_game()  # 0xE1DE
			map = Game.map
			strategy = Game.strategy
			hg_slot = -1
			_ops_open(PAGE_CONFIG)
			strategy.say("GAME OVER: SURRENDERED")
		elif ASK_NO.has_point(mouse):
			ops_ask = false
		return
	if save_mode != 0:
		return
	if Game.started and ops_page == PAGE_CONFIG and _rects(OPS_PLAYERS)[1].has_point(mouse):
		_two_players()  # port: a game under way can be hosted too
		return
	if Game.started:
		var sl := _rects(OPS_SLOTS)
		for k in sl.size():
			if sl[k].has_point(mouse):  # 0xCCA2: the map follows that vehicle
				ops_focus = k
				return
	var list := _rects(_ops_clicks())
	for k in list.size():
		if list[k].has_point(mouse):
			_ops_action(k, mouse - list[k].position)
			return


## The handlers of the list at 0xC47A, by position.
func _ops_action(k: int, at: Vector2i) -> void:
	var s := strategy
	match k:
		0: _ops_open(PAGE_MAP)  # 0xD3D0
		1: _ops_open(PAGE_CONFIG)  # 0xD3E4
		2: mode = HUB  # 0x148E: TACT
		3: _hangar_open()  # 0x114B0: EQUIP
		4: _ops_open(PAGE_STATS)  # 0xD3DA
		5: _ops_open(PAGE_MESSAGES)  # 0xD3C8
		7:  # 0xD3F4: faster spin / older messages
			if ops_page == PAGE_MESSAGES:
				ops_log_end = maxi((s.log_entries.size() - 1 if ops_log_end < 0 else ops_log_end) - 1, 0)
			elif ops_spinning:
				ops_spin_rate = mini(ops_spin_rate + 1, 16)
			else:
				ops_spin += 4
		8:  # 0xD41C
			if ops_page == PAGE_MESSAGES:
				if ops_log_end >= 0:
					ops_log_end += 1
					if ops_log_end >= s.log_entries.size() - 1:
						ops_log_end = -1
			elif ops_spinning:
				ops_spin_rate = maxi(ops_spin_rate - 1, -16)
			else:
				ops_spin -= 4
		9:  # 0xD4A0: SPIN on / off (MESSAGES: back to the newest)
			if ops_page == PAGE_MESSAGES:
				ops_log_end = -1
			else:
				ops_spinning = not ops_spinning
		10: ops_view = (ops_view + 1) % 3  # 0xCB16
		14:  # 0xE760: the controller icon: the next control mode (0x20934)
			_WV.control = (_WV.control + 1) % 4
		13 when Net.guest():
			Net._say("ONLY THE HOST CAN SAVE AND LOAD")
		13:  # 0x232D6: the save disk
			save_mode = 1 if Game.started else 2
			_save_open()
		15:  # 0xE244: SURRENDER
			if Game.started:
				ops_ask = true
		16, 17, 18, 19:  # 0xE2B2..0xE38A: TRAINING, EASY, DIFFICULT, HARD
			var p: Array = PRESETS[k - 16]
			Game.difficulty = PackedInt32Array([p[0], p[1], p[2], p[3]])
			Game.difficulty_floor = p[4]
			Game.testers = p[5]
			if p[5]:
				s.say("PSYGY GAME TESTERS MODE ON")
		20, 21, 22, 23:  # 0xE3D2: a slider, never below the preset's floor
			var v := mini(at.x, 100)
			var cur := Game.difficulty[k - 20]
			var fl := Game.difficulty_floor
			if v >= cur or v >= fl:
				Game.difficulty[k - 20] = v
			elif cur <= fl:
				Game.difficulty[k - 20] = fl
		24:  # 0xF9C2: 1 PLAYER starts the game, then the map
			Game.started = true
			_ops_open(PAGE_MAP)
		25:
			_two_players()  # 0xFA36: the serial link; port: a network (Net)
		_:
			pass


## 0xE65E (after the sliders, 0xE5A6): the controller icon, the picture of the
## control mode 0x209AC (0 mouse, 1 analogue joystick, 2 keyboard, 3 joystick),
## blitted at (64, 74), 32 x 16, from chip 0x21F5D4 + 0x100 x mode (four
## planes one after the other, 4 bytes a row), over planes 0-3.
const CONTROL_ICONS := 0x21F5D4
const _WV := preload("res://scripts/world_viewer.gd")  # its static `control`


func _control_icon() -> void:
	var src := CONTROL_ICONS + (_WV.control << 8)
	for y in 16:
		for x in 32:
			var c := 0
			for pl in 4:
				var byte := exe.u8(src + pl * 64 + y * 4 + (x >> 3))
				if byte & (0x80 >> (x & 7)):
					c |= 1 << pl
			var i := (74 + y) * 320 + 64 + x
			buf[i] = (buf[i] & 0x10) | c


# OPS MAP page (0xD508 -> 0xDDE2), drawn into the picture as the game does.
#
# The camera (0xD4CC..0xD4D4) and the point it looks at (0xD4D8..0xD4E0) ease an
# eighth of the way a frame (0xDDB4, clamped to -0x1400000..0x3400000) toward:
# the map's middle (0x1000000, 0, 0x1000000) from (0x1000000, 0x420000,
# -0xB00000), or a followed vehicle (0xCCDC / 0xCCDE) from 0x100000 south of
# it. The pitch (0xD4F6) moves 10 a frame toward 0xC0 (0xDD98); SPIN turns the
# heading (0xD4C6) by 0xD4CA a frame. A point goes to view space as
# R(pitch, heading) . ((p - look) >> 11) + ((look - camera) >> 11) (0x7840; the
# matrix 0xEDCE and the offset have their x and z scaled by the descriptor's
# x scale, 0x7D9C), and is projected with descriptor 0x249BE (centre 159,63,
# window 34-285 x 12-114, fx 125, fy 51). Then, by the view setting 0xDA06
# (the button cycles 0, 1, 2; 1 at the start): the relief (not 0: the shape of
# type 0x1F0, a flat map of the land
# (0x8330 takes the shape's vertices as they are, about the map's middle at
# y 0: the position it is given, (0, camera y, 0), only goes to the size check
# 0x1F55E, which the port leaves out), the grid (not 1: 17 lines each way,
# word 0xA802); in a game (0xCCE2 clear;
# it is 0xFFFF until one starts) the line figure (32 points easing from 0xDB6A to 0xDA5A, four fixed
# points of an arrow, the edges at 0xDC6A with words from 0xDA1A); then the
# revealed factories and mines (0xDE0E: destroyed 2, theirs 4, ours 15, 1 for a
# factory short of materials while 0x4453 bit 2 blinks), the smoke puffs as
# dots (0xDA3E, the shared 80 puffs), and records 0-53 (0xDF38): a
# shot as a dot (0xDA56), anything else as a line up from the ground (0xDA4E)
# with a 5-row symbol on top (0x205E7E + table 0xE0D2[state] byte 0, in colour
# byte 1; 0x1E238). A line word (0x7FA6) sets each plane of its low nibble to
# its bit 10-13: the picture's other planes stay.
class OpsMap:
	extends RefCounted
	const WIN := Rect2i(34, 12, 252, 103)
	const CX := 159.0
	const CY := 63.0
	const FX := 125.0
	const FY := 51.0
	const LOGO_FROM := 0xDB6A
	const LOGO_TO := 0xDA5A
	const LOGO_ARROW := 0xDB5A
	const LOGO_EDGES := 0xDC6A
	const LOGO_WORDS := 0xDA1A
	const WORDS := 0xDA2E
	const SYMBOLS := 0x205E7E
	const SYMBOL_TABLE := 0xE0D2
	var cam := Vector3(0x1000000, 0x420000, -0xB00000)
	var look := Vector3(0x1000000, 0, 0x1000000)
	var pitch := 0
	var xs := 1.0  # the descriptor's x scale / 16384
	var logo: Array = []  # 32 points (x, z)
	var rows: Array = []
	var off := Vector3.ZERO
	var _exe: AmigaExe
	var _relief = null

	func _init(_parent: Control) -> void:
		_exe = Game.exe
		cam = Vector3(_exe.s32(0xD4CC), _exe.s32(0xD4D0), _exe.s32(0xD4D4))
		look = Vector3(_exe.s32(0xD4D8), _exe.s32(0xD4DC), _exe.s32(0xD4E0))
		pitch = _exe.s16(0xD4F6)
		xs = _exe.s16(0x249BE + 20) / 16384.0
		for k in 32:
			logo.append(Vector2(_exe.s32(LOGO_FROM + k * 8), _exe.s32(LOGO_FROM + k * 8 + 4)))
		var id := Game.map.shape_for_type(0x1F0)
		if id >= 0:
			_relief = Game.shapes[id]

	## 0xDDB4: an eighth of the way (at least 1), clamped.
	static func _ease(now: float, to: float) -> float:
		if now != to:
			var d := int(to - now) >> 3
			now += d if d != 0 else 1
		return clampf(now, -0x1400000, 0x3400000)

	## One frame of the page (0xD508 up to the drawing).
	func update(on: bool, sc) -> void:
		if not on:
			return
		pitch = mini(pitch + 10, 0xC0) if pitch < 0xC0 else maxi(pitch - 10, 0xC0)  # 0xDD98
		var want_look := Vector3(0x1000000, 0, 0x1000000)
		var want_cam := Vector3(0x1000000, 0x420000, -0xB00000)
		if sc.ops_focus >= 0:
			var v = sc.strategy.slots[sc.ops_focus]
			var b = Game.combat.players[sc.ops_focus] if Game.combat != null else null
			if v.design >= 0 and v.deployed:
				var p := Vector3(v.x, 0, v.z)
				if b != null and b.active:
					p = Vector3(b.x, b.y, b.z)
				want_look = p
				want_cam = p - Vector3(0, 0, 0x100000)
			else:
				sc.ops_focus = -1  # 0xD59A: its vehicle has gone
		for i in 3:
			look[i] = _ease(look[i], want_look[i])
			cam[i] = _ease(cam[i], want_cam[i])
		if sc.ops_spinning and not sc.map_drag:
			sc.ops_spin = (sc.ops_spin + sc.ops_spin_rate) & 0x7FF
		rows = Game.combat._axes(pitch, sc.ops_spin, 0)
		off = Vector3(int(look.x - cam.x) >> 11, int(look.y - cam.y) >> 11, int(look.z - cam.z) >> 11)
		if Game.started:  # 0xD932: 0xCCE2 is set (0xFFFF) until a game starts
			for k in 32:
				var to := Vector2(_exe.s32(LOGO_TO + k * 8), _exe.s32(LOGO_TO + k * 8 + 4))
				logo[k] = Vector2(_ease(logo[k].x, to.x), _ease(logo[k].y, to.y))

	## A world point in (unscaled) view space.
	func view(p: Vector3) -> Vector3:
		var d := Vector3(int(p.x - look.x) >> 11, int(p.y - look.y) >> 11, int(p.z - look.z) >> 11)
		return Vector3(rows[0].dot(d), rows[1].dot(d), rows[2].dot(d)) + off

	func project(v: Vector3) -> Vector2:
		return Vector2(CX + v.x * FX / v.z, CY + v.y * FY / (xs * v.z))

	## In the view's pyramid (0xDE30 etc.: |x| < z, |y| < z in the scaled space).
	func inside(v: Vector3) -> bool:
		var z := v.z * xs
		return z > 0 and absf(v.x * xs) < z and absf(v.y) < z

	## The whole page into the picture `buf` (320 x 200 colour indices).
	func draw(buf: PackedByteArray, sc) -> void:
		if rows.is_empty():
			update(true, sc)
		if sc.ops_view != 0 and _relief != null and _relief_in_range():
			_draw_relief(buf)
		if sc.ops_view != 1:
			var w := _exe.u16(WORDS)
			var n := 0x2000000
			for k in 17:
				var f := n * k / 16.0
				_line3(buf, Vector3(f, 0, 0), Vector3(f, 0, n), w)
				_line3(buf, Vector3(0, 0, f), Vector3(n, 0, f), w)
		if Game.started:
			_draw_logo(buf)
		_draw_sites(buf, sc)
		_draw_smoke(buf)
		_draw_records(buf)
		for p in sc._mission_marks():  # port: the open missions
			var v := view(Vector3(p[0].x << 10, 0, p[0].y << 10))
			if inside(v) and WIN.has_point(Vector2i(project(v))):
				sc._mission_mark(Vector2i(project(v)), p[1], p[2], 9, 1, 16, WIN)

	## 0x1F55E's size check on the relief, given (0, the camera's y (0xD4D0),
	## 0): each against the object's +$28, the draw limit F8's view level sets
	## for every map object ((shape +$1E x the level's range) >> 3, as the 3D
	## view's): from higher up the relief is not drawn.
	func _relief_in_range() -> bool:
		var wv: GDScript = load("res://scripts/world_viewer.gd")  # its F8 level, a static
		var d2 := _exe.u16(int(wv.VIEW_RANGES) + int(wv.view_level) * 2)
		var limit := (_exe.u32(_relief.addr + 0x1E) * d2) >> 3
		return absf(cam.y) <= limit

	## 0xDEAE: the 80 smoke puffs (0x10F750) as dots, those whose colour word
	## is not 0: each turned like the records and, inside the view, one pixel
	## with the word at 0xDA3E (WORDS + 0x10).
	func _draw_smoke(buf: PackedByteArray) -> void:
		var c: Combat = Game.combat
		if c == null:
			return
		var w := _exe.u16(WORDS + 0x10)
		for pf in c.puffs:
			if pf.table == 0 or pf.word == 0:
				continue
			var v := view(Vector3(pf.at))
			if inside(v):
				_plot_word(buf, project(v), w)

	func _draw_relief(buf: PackedByteArray) -> void:
		var s: Shapes.Shape = _relief
		for f in s.faces:
			var poly := []
			for k in f.idx:
				var gv: Vector3 = s.verts[k]  # Godot axes: z is -z
				poly.append(view(Vector3(0x1000000 + gv.x, -gv.y, 0x1000000 - gv.z)))
			poly = _clip_near(poly)
			if poly.size() < 3:
				continue
			var pts := poly.map(func(v): return project(v))
			var area := 0.0
			for i in pts.size():
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[(i + 1) % pts.size()]
				area += a.x * b.y - b.x * a.y
			var word := f.front if area < 0 else f.back
			var c: int = Shapes.fill(word)[0] if word >= 0 else -1
			if c < 0:
				continue
			_fill_poly(buf, pts, c & 0x1F)

	func _draw_logo(buf: PackedByteArray) -> void:
		var pts := []
		for k in 32:
			pts.append(view(Vector3(logo[k].x, 0, logo[k].y)))
		for k in 4:
			var a := Vector3(_exe.s16(LOGO_ARROW + k * 4), 0, _exe.s16(LOGO_ARROW + k * 4 + 2))
			var r := Vector3(rows[0].dot(a), rows[1].dot(a), rows[2].dot(a))
			pts.append(r + Vector3(0x320 / xs, 0x2BC, 0x3E8 / xs))
		var e := LOGO_EDGES
		while _exe.s16(e) >= 0:
			var a: Vector3 = pts[_exe.s16(e) / 6]
			var b: Vector3 = pts[_exe.s16(e + 2) / 6]
			_line_view(buf, a, b, _exe.u16(LOGO_WORDS + _exe.s16(e + 4)))
			e += 6

	func _draw_sites(buf: PackedByteArray, sc) -> void:
		var s = sc.strategy
		var blink: bool = (sc._blank >> 4) & 1 == 1
		for f in s.factories:
			if f.site.known:
				_site(buf, sc, f.site, sc.MARK_FACTORY, blink and f.starved)
		for m in s.mines:
			if m.site.known:
				_site(buf, sc, m.site, sc.MARK_MINE, false)

	func _site(buf: PackedByteArray, sc, st, mark: int, short: bool) -> void:
		var c := 2 if st.dead else (4 if st.cls >= 16 else (1 if short else 15))
		var v := view(Vector3(st.x, st.y, st.z))
		if not inside(v):
			return
		var p := project(v)
		if WIN.has_point(Vector2i(p)):
			sc._mark(int(p.x) - 3, int(p.y) - 3, mark, c)

	func _draw_records(buf: PackedByteArray) -> void:
		var c: Combat = Game.combat
		var recs: Array = []
		recs.append_array(c.records())
		recs.append_array(c.units)
		for b in recs:
			if not b.active or b.destroyed:
				continue
			var st: int = b.state
			if st < 0 or st >= 0x40:
				continue
			var sym := _exe.u8(SYMBOL_TABLE + st * 2)
			var col := _exe.u8(SYMBOL_TABLE + st * 2 + 1)
			var top := view(Vector3(b.x, b.y, b.z))
			if sym >= 0x80:
				if inside(top):
					_plot_word(buf, project(top), _exe.u16(WORDS + 0x28))
				continue
			var ground := view(Vector3(b.x, 0, b.z))
			if not inside(top) and not inside(ground):
				continue
			_line_view(buf, ground, top, _exe.u16(WORDS + 0x20))
			if inside(top):
				var p := project(top)
				var x := int(p.x) - 2
				var y := int(p.y) - 2
				if x >= 0 and x <= 0x110 and y >= 0x10 and y <= 0x6C:
					for row in 5:
						var bits := _exe.u8(SYMBOLS + sym + row * 2)
						for bx in 8:
							if bits & (0x80 >> bx):
								buf[(y + row) * 320 + x + bx] = (buf[(y + row) * 320 + x + bx] & 0x10) | (col & 0xF)
		for s in c.shots:
			if s.state >= 0:
				var v := view(Vector3(s.x, s.y, s.z))
				if inside(v):
					_plot_word(buf, project(v), _exe.u16(WORDS + 0x28))

	# --- drawing helpers ---

	static func _apply(old: int, word: int) -> int:
		var mask := word & 0xF
		var vals := (word >> 10) & 0xF
		return (old & ~mask) | (vals & mask)

	func _plot_word(buf: PackedByteArray, p: Vector2, word: int) -> void:
		var q := Vector2i(p)
		if WIN.has_point(q) and buf[q.y * 320 + q.x] & 0x10 != 0:
			buf[q.y * 320 + q.x] = _apply(buf[q.y * 320 + q.x], word)

	func _line3(buf: PackedByteArray, a: Vector3, b: Vector3, word: int) -> void:
		_line_view(buf, view(a), view(b), word)

	## A line in view space: cut at the near plane, projected, cut to the window.
	func _line_view(buf: PackedByteArray, a: Vector3, b: Vector3, word: int) -> void:
		var near := 4.0
		if a.z < near and b.z < near:
			return
		if a.z < near:
			a = a.lerp(b, (near - a.z) / (b.z - a.z))
		elif b.z < near:
			b = b.lerp(a, (near - b.z) / (a.z - b.z))
		var p := project(a)
		var q := project(b)
		# Liang-Barsky against the window.
		var t0 := 0.0
		var t1 := 1.0
		var d := q - p
		var lo := Vector2(WIN.position)
		var hi := Vector2(WIN.end - Vector2i.ONE)
		for e in [[-d.x, p.x - lo.x], [d.x, hi.x - p.x], [-d.y, p.y - lo.y], [d.y, hi.y - p.y]]:
			var pe: float = e[0]
			var qe: float = e[1]
			if pe == 0:
				if qe < 0:
					return
			else:
				var t := qe / pe
				if pe < 0:
					t0 = maxf(t0, t)
				else:
					t1 = minf(t1, t)
		if t0 > t1:
			return
		var s := Vector2i((p + d * t0).round())
		var f := Vector2i((p + d * t1).round())
		var dx := absi(f.x - s.x)
		var dy := -absi(f.y - s.y)
		var sx := 1 if s.x < f.x else -1
		var sy := 1 if s.y < f.y else -1
		var err := dx + dy
		var guard := 0
		while guard < 2000:
			guard += 1
			if WIN.has_point(s) and buf[s.y * 320 + s.x] & 0x10 != 0:
				buf[s.y * 320 + s.x] = _apply(buf[s.y * 320 + s.x], word)
			if s == f:
				break
			var e2 := 2 * err
			if e2 >= dy:
				err += dy
				s.x += sx
			if e2 <= dx:
				err += dx
				s.y += sy

	static func _clip_near(poly: Array) -> Array:
		var near := 4.0
		var out := []
		for i in poly.size():
			var a: Vector3 = poly[i]
			var b: Vector3 = poly[(i + 1) % poly.size()]
			if a.z >= near:
				out.append(a)
			if (a.z >= near) != (b.z >= near):
				out.append(a.lerp(b, (near - a.z) / (b.z - a.z)))
		return out

	func _fill_poly(buf: PackedByteArray, pts: Array, c: int) -> void:
		var y0 := WIN.end.y
		var y1 := WIN.position.y - 1
		for p in pts:
			y0 = mini(y0, int(floor(p.y)))
			y1 = maxi(y1, int(ceil(p.y)))
		y0 = maxi(y0, WIN.position.y)
		y1 = mini(y1, WIN.end.y - 1)
		for y in range(y0, y1 + 1):
			var yc := y + 0.5
			var xs_: Array = []
			for i in pts.size():
				var a: Vector2 = pts[i]
				var b: Vector2 = pts[(i + 1) % pts.size()]
				if (a.y <= yc) != (b.y <= yc):
					xs_.append(a.x + (yc - a.y) * (b.x - a.x) / (b.y - a.y))
			xs_.sort()
			var k := 0
			while k + 1 < xs_.size():
				var xa := maxi(int(ceil(xs_[k] - 0.5)), WIN.position.x)
				var xb := mini(int(floor(xs_[k + 1] - 0.5)), WIN.end.x - 1)
				for x in range(xa, xb + 1):
					# Port: only the window's own black (colour 16, plane 4
					# set) takes the map; the frame's edges inside the window
					# (plane 4 clear) are left alone, so the map stays inside
					# the frame you see (the game fills them too, in colours
					# 0-15, the pale wedges at the sides).
					if buf[y * 320 + x] & 0x10 != 0:
						buf[y * 320 + x] = 0x10 | (c & 0xF)
				k += 2


# --- TACT / NAV: the vehicle slots' routes (hub, 0x48EA) ------------------------

func _route() -> Array:
	return strategy.slots[nav_slot].route if nav_slot >= 0 else []


## Hub clicks on the NAV panel and on the selected slot's route points.
func _nav_click() -> bool:
	if wp_float:  # 0x4566: the click that ends the new point's ride
		wp_float = false
		wp_frames = 10
		_route_sent()
		return true
	for k in 6:
		if NAV_SLOTS[k].has_point(mouse):  # 0x4832
			nav_slot = k
			nav_point = -1
			return true
	if nav_slot < 0:
		return false
	var r := _route()
	for k in 4:
		if NAV_ARROWS[k].has_point(mouse):
			nav_held = 1 << k
			_nav_nudge()
			_route_sent()
			return true
	if NAV_NEXT.has_point(mouse):
		_hold(NAV_NEXT, _nav_next, 10, 6)
		return true
	if MAP_RECT.has_point(mouse):
		for k in r.size():  # 0x488A: within 4 pixels of a point
			if absi(r[k][0] - mouse.x) <= 4 and absi(r[k][1] - mouse.y) <= 4:
				wp_drag = k
				wp_frames = 0
				wp_saved = r[k].duplicate()
				if k != 0:
					nav_point = k
				return true
	return false


## 0x1994: the next waypoint (1..count), none when there are none.
func _nav_next() -> void:
	var n := _route().size() - 1
	var k := (nav_point if nav_point > 0 else 0) + 1
	if k > n:
		k = 1
	nav_point = k if k <= n else -1


## 0x18D6: the arrows move the selected waypoint by the correction words, a
## pixel each 0xAAA, faster the longer they are held (0x1992: +5 up to 600).
func _nav_nudge() -> void:
	if nav_point < 0 or nav_point >= _route().size():
		return
	if nav_speed < 600:
		nav_speed += 5
	var p: Array = _route()[nav_point]
	var d := nav_speed
	if nav_held & 1 and p[1] > 5:
		p[3] = _w16(p[3] - d)
		if p[3] <= -0xAAA:
			p[3] += 0xAAA
			p[1] -= 1
	if nav_held & 4 and p[0] < 0xCE:
		p[2] = _w16(p[2] - d)
		if p[2] <= -0xAAA:
			p[2] += 0xAAA
			p[0] += 1
	if nav_held & 2 and p[0] > 0x11:
		p[2] = _w16(p[2] + d)
		if p[2] >= 0:
			p[2] -= 0xAAA
			p[0] -= 1
	if nav_held & 8 and p[1] < 0xC2:
		p[3] = _w16(p[3] + d)
		if p[3] >= 0:
			p[3] -= 0xAAA
			p[1] += 1


static func _w16(v: int) -> int:
	v &= 0xFFFF
	return v - 0x10000 if v >= 0x8000 else v


## Per frame: held arrows, and the drag counter.
func _nav_tick() -> void:
	if nav_held >= 0:
		var hit := false
		for k in 4:
			if nav_held == 1 << k and NAV_ARROWS[k].has_point(mouse):
				hit = true
		if hit:
			_nav_nudge()
			if nav_speed % 25 == 0:
				_route_sent()
		else:
			nav_held = -1
			nav_speed = 0
	if wp_drag >= 0 and not wp_float:
		wp_frames += 1


## 0x46FC: the dragged point sits under the mouse (x 19..204, y 7..192),
## its correction words cleared. Point 0 (the base) does not move.
func _wp_follow() -> void:
	if wp_drag <= 0 or wp_drag >= _route().size():
		return
	var p: Array = _route()[wp_drag]
	p[0] = clampi(mouse.x, 0x13, 0xCC)
	p[1] = clampi(mouse.y, 7, 0xC0)
	p[2] = 0
	p[3] = 0


## 0x44DA..0x46F8: a click (under 10 frames) puts the point back and adds a
## new one after it that follows the mouse until the next click (at most four
## waypoints); a drag ends by snapping to a site within 8 pixels, and a point
## dropped within 3 pixels of a neighbour is removed.
func _wp_release() -> void:
	var r := _route()
	var k := wp_drag
	wp_drag = -1
	if k < 0 or k >= r.size():
		return
	# Port: a slow press of the pad's A that moved nothing is a click too.
	if wp_frames < 10 or (_pad_synth and r[k].slice(0, 2) == wp_saved.slice(0, 2)):
		r[k] = wp_saved
		if r.size() - 1 == 4:
			return
		r.insert(k + 1, r[k].duplicate())
		nav_point = k + 1
		wp_drag = k + 1
		wp_float = true
		_wp_follow()
		return
	if k == 0 or r.size() == 1:
		return
	var p: Array = r[k]
	strategy.snap_point(p, Vector2i(p[0], p[1]))
	var prev: Array = r[k - 1]
	var nxt: Array = r[(k + 1) % r.size()]
	for q in [prev, nxt]:
		if absi(q[0] - p[0]) <= 3 and absi(q[1] - p[1]) <= 3:
			r.remove_at(k)
			nav_point = -1
			return


## Port: the open missions on the maps, each a ring round its place with its
## number on the MISSIONS screen; the current one (Strategy.current_mission) flashes.
func _missions_on_map() -> void:
	for p in _mission_marks():
		var x: int = ((((p[0].x >> 6) * 3) >> 3)) + 16
		var y: int = (((0x1FF - (p[0].y >> 6)) * 3) >> 3) + 3
		_mission_mark(Vector2i(x, y), p[1], p[2], 15, 3, 0, MAP_RECT)


## [place (x, z >> 10), number, whether it is the current one's], that one last.
func _mission_marks() -> Array:
	var out := []
	if not Game.started:
		return out
	var now := strategy.current_mission(page)
	for i in strategy.available.size():
		if i != now and not strategy.is_completed(strategy.available[i]):
			for p in strategy.mission_places(i):
				out.append([p, i + 1, false])
	if now >= 0:
		for p in strategy.mission_places(now):
			out.append([p, now + 1, true])
	return out


const MISSION_FONT := 0x27FCA  # the small font by character code, 6 bytes each (0x12B84)
const MISSION_RING := ["0011100", "0100010", "1000001", "1000001", "1000001", "0100010", "0011100"]


## `c`, or by turns `flash` for the current mission, over an edge in `dark`:
## colours of the whole picture's palette, all five planes written.
func _mission_mark(at: Vector2i, number: int, current: bool, c: int, flash: int, dark: int, inside: Rect2i) -> void:
	if current and (_blank >> 4) & 1:
		c = flash
	var dots: Array[Vector2i] = []
	for r in 7:
		for i in 7:
			if MISSION_RING[r][i] == "1":
				dots.append(at + Vector2i(i - 3, r - 3))
	if current:  # a dot in the middle too
		dots.append(at)
	var label := str(number)
	var wide := label.length() * 4
	var from := at + Vector2i(5, -2)
	if from.x + wide > inside.end.x:
		from.x = at.x - 4 - wide
	for k in label.length():
		var g := MISSION_FONT + label.unicode_at(k) * 6
		for r in 5:
			var v := exe.u8(g + r) & 0xF0
			for b in 4:
				if v & (0x80 >> b):
					dots.append(from + Vector2i(k * 4 + b, r))
	for d in dots:
		for e in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			if inside.has_point(d + e):
				buf[(d.y + e.y) * 320 + d.x + e.x] = dark
	for d in dots:
		if inside.has_point(d):
			buf[d.y * 320 + d.x] = c


## 0x48EA..0x49DC: every slot's route (the selected one last, in its own
## colours, numbered, its selected point blinking), then our vehicles that
## are up.
func _routes() -> void:
	var blink := (_blank >> 4) & 1 == 1
	for k in 6:
		if k != nav_slot:
			_route_draw(strategy.slots[k].route, 5, 0xC003, false, -1, blink)
	if nav_slot >= 0:
		_route_draw(_route(), 1, 0xC403, true, nav_point, blink)
	for k in 6:
		var v: Strategy.VehicleSlot = strategy.slots[k]
		if v.design < 0 or not v.deployed:
			continue
		var xh := (v.x >> 16) - 6
		var zh := 0x1F9 - (v.z >> 16)
		if xh < 0 or xh >= 0x1F4 or zh < 0 or zh >= 0x1F4:
			continue
		var icon := exe.u8(0xE0D2 + Strategy.state_of(v.design) * 2)
		var c := 0 if k == nav_slot and blink else 1
		_icon5(((xh * 3) >> 3) + 16, ((zh * 3) >> 3) + 3, VEHICLE_ICONS + icon, c)
		if Net.taken(k):  # port, two players: a bar under the partner's
			_fill(((xh * 3) >> 3) + 15, ((zh * 3) >> 3) + 9, 6, 0, 4)
	# Port only: the game's map shows only the six vehicles (0x4964); the pods
	# are listed on the cockpit's teleport panel (0x61EE). Here teleport pods
	# show as a small cross and fuel pods as a small square, placed the way
	# 0x4974 places the vehicles.
	for p in strategy.pods + strategy.fuel_pods:
		if p.state < 0:
			continue
		var px := (p.x >> 16) - 6
		var pz := 0x1F9 - (p.z >> 16)
		if px < 0 or px >= 0x1F4 or pz < 0 or pz >= 0x1F4:
			continue
		var cx := ((px * 3) >> 3) + 16 + 2
		var cy := ((pz * 3) >> 3) + 3 + 2
		if p.fuel >= 0:
			for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0),
					Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
				_plot(cx + d.x, cy + d.y, 1)
		else:
			for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
				_plot(cx + d.x, cy + d.y, 1)
	# 0x47D0: the selected waypoint's position (world >> 10) in the panel.
	if nav_slot >= 0 and nav_point > 0 and nav_point < _route().size():
		var w := Strategy.route_world(_route()[nav_point])
		var t := strategy.text_at(NAV_COORDS)
		Strategy._patch_word(t, 8, w.x >> 10)
		Strategy._patch_word(t, 16, w.y >> 10)
		_print(t, false)
	else:
		_print(strategy.text_at(NAV_NO_COORDS), false)
	if wp_drag > 0 and wp_drag < _route().size():  # 0x475E: by the dragged point
		var p: Array = _route()[wp_drag]
		var t := strategy.text_at(NAV_DRAG)
		var x: int = p[0] + 8
		if x > 0x70:
			x -= 0x28
		t[1] = x
		t[2] = p[1] - 5 if p[1] > 0x64 else p[1]
		if x >= 0xC8:
			t[0] = 0x13
			t[1] = x - 0xC8
		Strategy._patch_word(t, 8, ((p[0] - 0x10) * 0x1B4E) >> 12)
		Strategy._patch_word(t, 14, ((0xC4 - p[1]) * 0x1B4E) >> 12)
		_print(t, false)


func _route_draw(r: Array, colour: int, line: int, labels: bool, selected: int, blink: bool) -> void:
	var n := r.size()
	if n > 1:
		for k in n:
			var a: Array = r[k]
			var b: Array = r[(k + 1) % n]
			_route_line(Vector2i(a[0], a[1]), Vector2i(b[0], b[1]), line)
	for k in n:
		var c := colour - 1 if k == selected and blink else colour
		var p: Array = r[k]
		_mark(p[0] - 2, p[1] - 2, MARK_WAYPOINT, c)
		if labels:  # 0x4A96: the point's number beside it
			var x: int = p[0] + 4
			if x > 0x68:
				x -= 0x0C
			_print(PackedByteArray([0x1C, x, p[1] - 2, 0x1E, 0xF1, 0x30 + k if k > 0 else 0x48]), false)  # port: from the first one placed; the base H


## 0x8018: a line written into the planes picked by the low bits of the
## word, each set or cleared by the bit ten places up.
func _route_line(a: Vector2i, b: Vector2i, word: int) -> void:
	var mask := word & 0x1F
	var set := (word >> 10) & mask
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in steps + 1:
		var t := float(i) / maxf(steps, 1)
		var x := roundi(lerpf(a.x, b.x, t))
		var y := roundi(lerpf(a.y, b.y, t))
		if x >= 0 and x < 320 and y >= 0 and y < 200:
			var o := y * 320 + x
			buf[o] = (buf[o] & ~mask) | set


## 0x1E238: a five-row map icon (one word wide) in colour c, planes 0-3.
func _icon5(x: int, y: int, addr: int, c: int) -> void:
	for row in 5:
		var bits := exe.u16(addr + row * 2)
		for b in 16:
			if bits & (0x8000 >> b):
				_plot(x + b, y + row, c)
