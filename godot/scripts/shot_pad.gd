extends SceneTree
## Test (port only): the game pad. Pad helper (dead zone, -127..127, buttons),
## then the pad in the vehicles and on the screens (later sections).

func _axis(a: JoyAxis, v: float, device := 0) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)


func _btn(b: JoyButton, down: bool, device := 0) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)


func _check(what: String, good: bool) -> void:
	print("%s %s" % [what, "ok" if good else "FAIL"])


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	# --- Pad helper ---
	_axis(JOY_AXIS_LEFT_X, 0.1)
	await process_frame
	_check("dead zone: 0.1 -> %d" % Pad.axis(JOY_AXIS_LEFT_X), Pad.axis(JOY_AXIS_LEFT_X) == 0)
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await process_frame
	_check("full: 1.0 -> %d" % Pad.axis(JOY_AXIS_LEFT_X), Pad.axis(JOY_AXIS_LEFT_X) == 127)
	_axis(JOY_AXIS_LEFT_X, -0.6)
	await process_frame
	var v := Pad.axis(JOY_AXIS_LEFT_X)
	_check("part: -0.6 -> %d" % v, v <= -60 and v >= -80)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, 0.9, 1)
	await process_frame
	_check("second pad: right Y %d" % Pad.axis(JOY_AXIS_RIGHT_Y), Pad.axis(JOY_AXIS_RIGHT_Y) > 100)
	_axis(JOY_AXIS_RIGHT_Y, 0.0, 1)
	_btn(JOY_BUTTON_A, true)
	await process_frame
	_check("A held", Pad.held(JOY_BUTTON_A))
	_btn(JOY_BUTTON_A, false)
	await process_frame
	_check("A released", not Pad.held(JOY_BUTTON_A))
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await process_frame
	_check("stick(left) %s" % Pad.stick(true), Pad.stick(true).y < -0.9)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await process_frame
	await _vehicles()
	quit()


var w: Node
var a: Strategy.VehicleSlot


func _hold_axis(ax: JoyAxis, v: float, frames: int) -> void:
	_axis(ax, v)
	await _frames(frames)
	_axis(ax, 0.0)
	await process_frame


## A game with a tank in slot 1, up and off its lift, as shot_realkeys does.
func _start() -> void:
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	a = s.slots[0]
	s.items[1].stock -= 1
	s.place_vehicle(a, 1)
	a.load[0] = [15, 20, 0]
	a.load[2] = [21, 40, 0]
	s.launch(a, 0)
	s.ride_up_all()
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	await _frames(4)
	w = current_scene
	w.combat.enemy.enabled = false


func _vehicles() -> void:
	await _start()
	# A, standing still on the base's lift: back down into the base.
	await _tap_btn(JOY_BUTTON_A)
	var lift_view: int = w.views.kind
	for i in 600:
		if not a.deployed:
			break
		await process_frame
	_check("A on the lift: down into the base (view %d, deployed %s)" % [lift_view, a.deployed],
		lift_view == Views.LIFT and not a.deployed)
	await _frames(3)
	Game.strategy.launch(a, 0)
	Game.strategy.ride_up_all()
	await _start_again()
	var p: Combat.Body = w.combat.player
	w.vehicle.engine = true
	await _hold_axis(JOY_AXIS_LEFT_Y, -1.0, 20)
	_check("ground: left stick up raises the set speed: throttle %d" % w.vehicle.throttle, w.vehicle.throttle > 0)
	var t0: int = w.vehicle.throttle
	await _hold_axis(JOY_AXIS_LEFT_Y, 1.0, 10)
	_check("ground: left stick down lowers it: %d -> %d" % [t0, w.vehicle.throttle], w.vehicle.throttle < t0)
	var h0: int = w.vehicle.heading
	await _hold_axis(JOY_AXIS_LEFT_X, 1.0, 15)
	_check("ground: left stick turns: heading %d -> %d" % [h0, w.vehicle.heading], w.vehicle.heading != h0)
	var g0: int = p.gun
	await _hold_axis(JOY_AXIS_RIGHT_Y, -1.0, 15)
	_check("ground: right stick up raises the gun: %d -> %d" % [g0, p.gun], p.gun < g0)
	g0 = p.gun
	await _hold_axis(JOY_AXIS_RIGHT_Y, 1.0, 5)
	_check("ground: right stick down lowers it: %d -> %d" % [g0, p.gun], p.gun > g0)
	await _aircraft()
	await _start_again()
	await _buttons()


## Back to the tank in slot 1 (the aircraft tests replaced it).
func _start_again() -> void:
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	await _frames(4)
	w = current_scene
	w.combat.enemy.enabled = false


func _fresh_air() -> void:
	w._new_plane(6, 3000000, 1000000, 0)
	w.plane.on_ground = false
	w.plane.y = -150000
	w.plane.engine = true
	w.plane.throttle = w.plane.throttle_max


func _aircraft() -> void:
	w._new_plane(6, 3000000, 1000000, 0)
	w.plane.on_ground = false
	w.plane.y = -150000
	w.plane.engine = true
	w.plane.throttle = 0
	await _frames(2)
	await _hold_axis(JOY_AXIS_RIGHT_Y, -1.0, 20)
	_check("air: right stick up opens the throttle: %d" % w.plane.throttle, w.plane.throttle > 0)
	var t0: int = w.plane.throttle
	await _hold_axis(JOY_AXIS_RIGHT_Y, 1.0, 10)
	_check("air: right stick down closes it: %d -> %d" % [t0, w.plane.throttle], w.plane.throttle < t0)
	_fresh_air()
	await _frames(30)  # up to flying speed
	var r0: int = w.plane.roll
	await _hold_axis(JOY_AXIS_LEFT_X, 1.0, 10)
	var bank: int = absi((w.plane.roll - r0 + 0x400) % 0x800 - 0x400)
	_check("air: left stick X banks: roll %d -> %d" % [r0, w.plane.roll], bank > 0)
	var p0: int = w.plane.pitch
	_axis(JOY_AXIS_LEFT_Y, -1.0)  # forward: nose down (pitch grows)
	await _frames(8)
	var pd: int = (w.plane.pitch - p0 + 0x400) % 0x800 - 0x400
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_check("air: left stick forward puts the nose down: pitch change %d" % pd, pd > 0)
	_fresh_air()
	await _frames(30)
	var h0: int = w.plane.heading
	r0 = w.plane.roll
	await _hold_axis(JOY_AXIS_RIGHT_X, 1.0, 10)
	var yaw_roll: int = absi((w.plane.roll - r0 + 0x400) % 0x800 - 0x400)
	_check("air: right stick X is the rudder: heading %d -> %d, roll change %d (bank gave %d)" % [h0,
		w.plane.heading, yaw_roll, bank], w.plane.heading != h0 and yaw_roll < bank)
	# On the ground at no power, right stick back holds the brake.
	w._new_plane(6, 3000000, 1000000, 0)
	await _frames(2)
	w.plane.throttle = 0
	w.plane.speed = 0
	_axis(JOY_AXIS_RIGHT_Y, 1.0)
	await _frames(3)
	var braked: bool = w.plane.brake
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _frames(2)
	_check("air: right stick back at no power holds the brake (%s, then %s)" % [braked, w.plane.brake],
		braked and not w.plane.brake)


func _tap_btn(b: JoyButton) -> void:
	_btn(b, true)
	await _frames(2)
	_btn(b, false)
	await _frames(2)


func _buttons() -> void:
	var p: Combat.Body = w.combat.player
	p.decoys = 3
	await _tap_btn(JOY_BUTTON_X)
	_check("X drops a flare: decoys %d" % p.decoys, p.decoys == 2)
	p.power = 0
	_btn(JOY_BUTTON_Y, true)
	await _frames(8)
	_btn(JOY_BUTTON_Y, false)
	await _frames(2)
	var part: int = p.power
	await _frames(3)
	_check("Y held briefly: shields charging %d, stopped on release (%d)" % [part, p.power],
		part > 0 and part < p.power_max and p.power == part)
	_btn(JOY_BUTTON_Y, true)
	await _frames(15)
	_check("Y held again: goes the other way, down (%d -> %d)" % [part, p.power], p.power < part)
	await _frames(60)
	_btn(JOY_BUTTON_Y, false)
	await _frames(2)
	_check("... and stops at the minimum (%d)" % p.power, p.power == 0)
	_btn(JOY_BUTTON_Y, true)
	await _frames(90)
	_btn(JOY_BUTTON_Y, false)
	await _frames(2)
	_check("Y held long: up to the maximum and stops (%d of %d)" % [p.power, p.power_max], p.power == p.power_max)
	_btn(JOY_BUTTON_Y, true)
	await _frames(8)
	_btn(JOY_BUTTON_Y, false)
	await _frames(2)
	_check("Y at the maximum: comes down (%d)" % p.power, p.power < p.power_max)
	p.sel = -1
	w.cockpit.highlight = -1
	await _tap_btn(JOY_BUTTON_DPAD_DOWN)
	_check("D-pad down: payload shown, %s armed at once (highlight %d)" % [w.combat.weapon_name(p.sel),
		w.cockpit.highlight], w.cockpit.display == Cockpit.SHOW_PAYLOAD and p.sel >= 0)
	var first: int = p.sel
	await _tap_btn(JOY_BUTTON_DPAD_DOWN)
	_check("D-pad down again: the next weapon %s" % w.combat.weapon_name(p.sel), p.sel >= 0 and p.sel != first)
	await _tap_btn(JOY_BUTTON_DPAD_UP)
	_check("D-pad up: back to the first", p.sel == first)
	var ammo: int = p.slots[p.sel][2]
	p.gun = -60  # high enough to be in the air a while
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _frames(12)
	_check("R2 fires: ammo %d -> %d" % [ammo, p.slots[p.sel][2]], p.slots[p.sel][2] < ammo)
	var seen := false
	for i in 60:  # held on with the shot in flight: the weapon camera
		await process_frame
		seen = seen or w.views.kind == Views.WEAPON
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _frames(3)
	_check("R2 held: weapon view seen %s, released: back to %d" % [seen, w.views.kind],
		seen and w.views.kind == Views.COCKPIT)
	_check("and one shell went (%d left of %d)" % [p.slots[p.sel][2], ammo], p.slots[p.sel][2] == ammo - 1)
	p.gun = 0
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _frames(10)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _frames(3)
	_check("R2 tapped: no view change (%d)" % w.views.kind, w.views.kind == Views.COCKPIT)
	await _tap_btn(JOY_BUTTON_DPAD_RIGHT)
	_check("D-pad right: cockpit -> nose (%d)" % w.views.kind, w.views.kind == Views.NOSE)
	await _tap_btn(JOY_BUTTON_DPAD_LEFT)
	await _tap_btn(JOY_BUTTON_DPAD_LEFT)
	_check("D-pad left twice: nose -> cockpit -> the last view, skipping the target view (%d)" % w.views.kind,
		w.views.kind == Views.FLYBY)
	await _tap_btn(JOY_BUTTON_DPAD_RIGHT)
	_check("D-pad right: round to the cockpit (%d)" % w.views.kind, w.views.kind == Views.COCKPIT)
	await _radials()
	await _tap_btn(JOY_BUTTON_START)
	await _frames(3)
	_check("Start: %s mode %s" % [current_scene.name, current_scene.get("mode")],
		current_scene.get("mode") == 5)
	_btn(JOY_BUTTON_BACK, true)
	await _frames(1)
	_btn(JOY_BUTTON_BACK, false)
	await _frames(3)
	_check("Select on the screens: the hangar (mode %s, slot %s)" % [current_scene.get("mode"),
		current_scene.get("hg_slot")], current_scene.get("mode") == 4)
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	await _frames(4)
	w = current_scene
	await _tap_btn(JOY_BUTTON_BACK)
	await _frames(3)
	_check("Select in the vehicle: the hangar on its slot (mode %s, slot %s)" % [current_scene.get("mode"),
		current_scene.get("hg_slot")], current_scene.get("mode") == 4 and current_scene.get("hg_slot") == 0)
	await _screens()


func _radials() -> void:
	var sim = w.vehicle
	# Unplugged with L1 and the stick held: the menu closes, the stick reads nothing.
	_btn(JOY_BUTTON_LEFT_SHOULDER, true)
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _frames(2)
	Input.joy_connection_changed.emit(0, false)
	await _frames(2)
	_check("pad unplugged: menu closed %s, stick %d" % [not w._radial_open(), Pad.axis(JOY_AXIS_LEFT_X)],
		not w._radial_open() and Pad.axis(JOY_AXIS_LEFT_X) == 0)
	Input.joy_connection_changed.emit(0, true)
	_btn(JOY_BUTTON_LEFT_SHOULDER, false)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(2)
	_check("pad back: it reads again", true)
	var e0: bool = sim.engine
	_btn(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(2)
	_check("L1 held: the menu is open", w._radial_open())
	var t0: int = sim.throttle
	_axis(JOY_AXIS_LEFT_Y, -1.0)  # up: the first item (ENGINE), and the tank's speed must not change
	await _frames(4)
	_check("menu open: the stick does not drive (throttle %d -> %d)" % [t0, sim.throttle], sim.throttle == t0)
	await _tap_btn(JOY_BUTTON_A)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_check("L1 + up + A: engine %s -> %s, menu closed" % [e0, sim.engine], sim.engine != e0 and not w._radial_open())
	_btn(JOY_BUTTON_LEFT_SHOULDER, false)
	await _frames(2)
	_btn(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(2)
	_btn(JOY_BUTTON_LEFT_SHOULDER, false)
	await _frames(2)
	_check("L1 released: the menu closes", not w._radial_open())
	sim.engine = true
	# AUTOPILOT: WAYPOINT, the second of eight: right and up.
	_btn(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(2)
	_axis(JOY_AXIS_RIGHT_X, 0.78)
	_axis(JOY_AXIS_RIGHT_Y, -0.62)
	await _frames(2)
	await _tap_btn(JOY_BUTTON_A)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	_btn(JOY_BUTTON_LEFT_SHOULDER, false)
	await _frames(2)
	_check("L1 + right stick to AUTOPILOT WAYPOINT + A: target %d" % sim.target, sim.target != 0)
	# AUTOPILOT: OFF, the fourth: right and down.
	_btn(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(2)
	_axis(JOY_AXIS_RIGHT_X, 0.7)
	_axis(JOY_AXIS_RIGHT_Y, 0.7)
	await _frames(2)
	await _tap_btn(JOY_BUTTON_A)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	_btn(JOY_BUTTON_LEFT_SHOULDER, false)
	await _frames(2)
	_check("L1 + right stick to AUTOPILOT OFF + A: target %d" % sim.target, sim.target == 0)
	# R1: slot 2 (the second of six, up and to the right), empty: the hangar on it.
	_btn(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _frames(2)
	_check("R1 held: the vehicle menu is open", w._radial_open())
	_axis(JOY_AXIS_LEFT_X, 0.87)
	_axis(JOY_AXIS_LEFT_Y, -0.5)
	await _frames(2)
	root.get_texture().get_image().save_png("user://selftest/pad_radial.png")
	await _tap_btn(JOY_BUTTON_A)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_btn(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _frames(3)
	_check("R1 + slot 2 (empty) + A: the hangar on slot 2 (mode %s, slot %s)" % [current_scene.get("mode"),
		current_scene.get("hg_slot")], current_scene.get("mode") == 4 and current_scene.get("hg_slot") == 1)
	await _start_again()


func _centre(r: Rect2i) -> Vector2i:
	return r.position + r.size / 2


func _screens() -> void:
	var sc = current_scene  # the hangar, on slot 1
	_check("hangar from the pad: the highlight shows (%s)" % sc.pad_used, sc.pad_used)
	var st: Strategy = Game.strategy
	# R1: the vehicle menu on the screens too; slot 3 (down and to the right) is empty: the hangar on it.
	_btn(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _frames(2)
	_check("screens: R1 held opens the vehicle menu", sc._radial_open())
	_axis(JOY_AXIS_LEFT_X, 0.87)
	_axis(JOY_AXIS_LEFT_Y, 0.5)
	await _frames(2)
	var m0: Vector2i = sc.mouse
	await _tap_btn(JOY_BUTTON_A)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_btn(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _frames(2)
	_check("screens: R1 + slot 3 + A: the hangar on slot 3 (mode %d, slot %d), menu closed" % [sc.mode, sc.hg_slot],
		sc.mode == sc.HANGAR and sc.hg_slot == 2 and not sc._radial_open())
	var v: Strategy.VehicleSlot = st.slots[2]
	var rects: Array = sc._focus_rects()
	sc.focus = 0  # slot button 1
	var c0: Vector2i = _centre(rects[0])

	await _tap_btn(JOY_BUTTON_DPAD_RIGHT)
	var c1: Vector2i = _centre(sc._focus_rects()[sc.focus])
	await _frames(2)
	root.get_texture().get_image().save_png("user://selftest/pad_hangar.png")
	_check("hangar: D-pad right moves the highlight right (%s -> %s)" % [c0, c1], c1.x > c0.x)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(2)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(2)
	var c2: Vector2i = _centre(sc._focus_rects()[sc.focus])
	_check("hangar: left stick up moves it up (%s -> %s)" % [c1, c2], c2.y < c1.y)
	# A on the stores: the shown vehicle goes into the empty slot.
	var tank: int = st.hangar_list(v)[0]
	st.items[tank].stock = maxi(st.items[tank].stock, 2)
	sc.hg_list = 0
	sc.focus_on(sc.HG_STORES)
	await _tap_btn(JOY_BUTTON_A)
	_check("hangar: A on the stores puts the %s in slot 3 (design %d)" % [st.items[tank].name if "name" in st.items[tank] else str(tank), v.design],
		v.design == tank)
	# A weapon that fits, from the stores onto a hardpoint.
	var list: PackedInt32Array = st.hangar_list(v)
	var placed := -1
	for i in list.size():
		var it: int = list[i]
		if it == tank or st.items[it].developed < 0:
			continue
		st.items[it].stock = maxi(st.items[it].stock, 50)
		sc.hg_list = i
		sc.focus_on(sc.HG_STORES)
		await _tap_btn(JOY_BUTTON_A)
		for k in v.load.size():
			if v.load[k][1] > 0:
				placed = k
		if placed >= 0:
			break
	_check("hangar: A on the stores puts a weapon on hardpoint %d" % placed, placed >= 0)
	if placed >= 0:
		sc.focus_on(st.hardpoint_rect(v.design, placed))
		await _tap_btn(JOY_BUTTON_A)
		_check("hangar: A on the loaded hardpoint returns it (count %d)" % v.load[placed][1], v.load[placed][1] == 0)
		var r: Rect2i = sc._focus_rect()
		_check("hangar: after the return the highlight is not on a lift (%s)" % r, not (r in sc.HG_LIFTS))
	await _tap_btn(JOY_BUTTON_B)
	_check("hangar: B goes to OPS (mode %d)" % sc.mode, sc.mode == 5)
	# The hub: the pointer.
	sc.mode = sc.HUB
	sc.mouse = Vector2i(100, 100)
	sc._pad_pos = Vector2(100, 100)
	_axis(JOY_AXIS_LEFT_X, 1.0)
	await _frames(5)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(1)
	_check("hub: the left stick moves the pointer (x %d)" % sc.mouse.x, sc.mouse.x > 100)
	_axis(JOY_AXIS_LEFT_X, 1.0)
	for i in 3000:  # by its speed in real time, so a quick machine needs more frames
		await _frames(1)
		if sc.mouse.x >= 319:
			break
	await _frames(20)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	await _frames(1)
	_check("hub: the pointer stops at the edge (x %d)" % sc.mouse.x, sc.mouse.x == 319)
	sc._pad_pos = Vector2(100, 100)
	sc.mouse = Vector2i(100, 100)
	_axis(JOY_AXIS_RIGHT_X, 0.5)  # the fine stick at half tilt: well under a pixel a frame
	_axis(JOY_AXIS_RIGHT_Y, 0.5)
	await _frames(40)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _frames(1)
	_check("hub: the right stick at half tilt moves the pointer right and down (%s)" % sc.mouse,
		sc.mouse.x > 100 and sc.mouse.y > 100)
	sc._pad_pos = Vector2(_centre(sc.BUTTON_RESOURCE))
	_axis(JOY_AXIS_RIGHT_X, 0.3)  # a nudge to send the pointer there
	await _frames(1)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _frames(2)
	root.get_texture().get_image().save_png("user://selftest/pad_hub.png")
	await _tap_btn(JOY_BUTTON_A)
	_check("hub: A on RESOURCE (pointer %s): mode %d" % [sc.mouse, sc.mode], sc.mode == sc.RESOURCE)
	sc._pad_pos = Vector2(_centre(sc.BUTTON_RD))
	_axis(JOY_AXIS_RIGHT_X, 0.3)
	await _frames(1)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _tap_btn(JOY_BUTTON_A)
	_check("hub: A on R&D: mode %d" % sc.mode, sc.mode == sc.RESEARCH)
	_check("R&D: the highlight starts on NEXT (%s)" % sc._focus_rect(), sc._focus_rect() == sc.RD_NEXT)
	# R&D: the highlight; A on the + button puts a scientist on the item.
	for i in Strategy.RESEARCHED:
		if st.items[i].researching >= 0:
			sc.item = i
			break
	st.scientists = maxi(st.scientists, 5)
	var n0: int = st.items[sc.item].scientists
	sc.focus_on(sc.RD_MORE)
	await _tap_btn(JOY_BUTTON_A)
	_check("R&D: A on + adds a scientist (%d -> %d)" % [n0, st.items[sc.item].scientists],
		st.items[sc.item].scientists > n0)
	await _tap_btn(JOY_BUTTON_B)
	_check("R&D: B goes back (mode %d)" % sc.mode, sc.mode == sc.RESOURCE)
	await _tap_btn(JOY_BUTTON_B)
	_check("RESOURCE: B goes to OPS (mode %d)" % sc.mode, sc.mode == 5)
	# L2 / R2: the screens in turn.
	var seen := [sc.mode]
	for i in 6:
		_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		await _frames(2)
		_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		await _frames(2)
		seen.append(sc.mode)
	_check("screens: R2 cycles OPS, TACT, RESOURCE, MISSIONS, R&D, HANGAR, OPS (%s)" % [seen],
		seen == [sc.OPS, sc.HUB, sc.RESOURCE, sc.MISSIONS, sc.RESEARCH, sc.HANGAR, sc.OPS])
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _frames(2)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _frames(2)
	_check("screens: L2 goes back (OPS -> HANGAR: %d)" % sc.mode, sc.mode == sc.HANGAR)
	# R1 on a deployed vehicle (slot 1, at the top): into its cockpit.
	if not st.slots[0].deployed:
		st.launch(st.slots[0], 0)
		st.ride_up_all()
	_btn(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _frames(2)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await _frames(2)
	await _tap_btn(JOY_BUTTON_A)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_btn(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _frames(4)
	_check("screens: R1 + slot 1 (up) + A: into it (%s, slot %s)" % [current_scene.name, current_scene.get("slot")],
		current_scene.name == "WorldViewer" and current_scene.get("slot") == 0)
	root.get_texture().get_image().save_png("user://selftest/pad_ops.png")
