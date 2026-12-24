extends SceneTree
## Test (port only): waypoints on the TACT map with the pad: Y adds, X takes
## off, A moves or (held long, without moving) starts a new one, B gives up.
## Picture, when not --headless: padnav.png.

var bad := 0
var sc: Node


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s %s" % [what, "ok" if good else "FAIL"])


func _btn(b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = down
	sc._unhandled_input(e)


func _tap(b: JoyButton, frames := 5) -> void:
	_btn(b, true)
	for i in frames:
		sc._nav_tick()
	_btn(b, false)


func _to(p: Vector2i) -> void:
	sc._pad_pos = Vector2(p)
	sc._pad_mouse_to(p)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1280, 800)
	Game.ensure()
	Game.started = true
	var s := Game.strategy
	sc = load("res://strategy.tscn").instantiate()
	root.add_child(sc)
	current_scene = sc
	await process_frame
	sc.set_process(false)
	sc.mode = sc.HUB
	_to(Vector2i(100, 100))
	_tap(JOY_BUTTON_Y)
	_say("no vehicle out: nothing added, '%s'" % s.messages[-1], sc.nav_slot == -1)
	var v: Strategy.VehicleSlot = s.slots[1]
	s.items[1].stock = 1
	s.place_vehicle(v, 1)
	s.launch(v, 0)
	s.ride_up_all()
	_tap(JOY_BUTTON_Y)
	_say("Y: vehicle 2 chosen, a waypoint at the pointer %s" % [v.route], sc.nav_slot == 1 and v.route.size() == 2 and v.route[1].slice(0, 2) == [100, 100])
	var mine := Strategy.site_pixel(s.mines[0].site)
	_to(mine + Vector2i(2, 1))
	_tap(JOY_BUTTON_Y)
	_say("Y by a known mine: on the mine", v.route.size() == 3 and v.route[2].slice(0, 2) == [mine.x, mine.y])
	for p in [Vector2i(150, 60), Vector2i(170, 90), Vector2i(180, 120)]:
		_to(p)
		_tap(JOY_BUTTON_Y)
	_say("four at most: '%s'" % s.messages[-1], v.route.size() == 5)
	sc._redraw()
	if DisplayServer.get_name() != "headless":
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png("user://selftest/padnav.png")
	_to(Vector2i(152, 62))
	_tap(JOY_BUTTON_X)
	_say("X by the third: that one gone %s" % [v.route], v.route.size() == 4 and v.route[3][0] == 170)
	_to(Vector2i(60, 30))
	for i in 5:
		_tap(JOY_BUTTON_X)
	_say("X away from any: the last each time, never the base", v.route.size() == 1)
	_to(Vector2i(v.route[0][0], v.route[0][1]))
	_tap(JOY_BUTTON_A, 30)
	_say("A held long on the base: a new one on the pointer", v.route.size() == 2 and sc.wp_float)
	_to(Vector2i(120, 80))
	_tap(JOY_BUTTON_B)
	_say("B gives it up, still on TACT", v.route.size() == 1 and sc.wp_drag < 0 and sc.mode == sc.HUB)
	_tap(JOY_BUTTON_A)
	_to(Vector2i(v.route[0][0], v.route[0][1]))
	_tap(JOY_BUTTON_A)
	_to(Vector2i(130, 80))
	_tap(JOY_BUTTON_A)
	_say("A, A: placed %s" % [v.route], v.route.size() == 2 and v.route[1][0] == 130 and sc.wp_drag < 0)
	_btn(JOY_BUTTON_A, true)
	for i in 15:
		sc._nav_tick()
	_to(Vector2i(140, 85))
	_btn(JOY_BUTTON_A, false)
	_say("A held and moved: it moves", v.route.size() == 2 and v.route[1][0] == 140)
	_tap(JOY_BUTTON_B)
	_say("B with nothing on the pointer: OPS", sc.mode == sc.OPS)
	print("pad waypoints: %d failed" % bad)
	quit()
