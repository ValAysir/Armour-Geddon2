extends SceneTree
## Trial (port only): the modern lighting (Display.lit, Ctrl+F2) beside the
## original look. A tank driven out of base ALPHA and a fighter in the air,
## each from the cockpit and an outside view, lighting off then on.
## Screenshots: lit_<view>_off.png / lit_<view>_on.png.

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


var renderer := RenderingServer.get_current_rendering_method()


func _pair(name: String) -> void:
	for on in [false, true]:
		Display.set_lit(on)
		await _frames(4)
		root.get_texture().get_image().save_png("user://selftest/lit_%s_%s_%s.png" % [renderer, name, "on" if on else "off"])


## A bomb's explosion on the ground beside the tank, just started.
func _boom() -> void:
	var c: Combat = w.combat
	for k in range(Combat.PLAYER_POOL - 1, -1, -1):
		var sh: Combat.Shot = c.shots[k]
		if sh.state < 0:
			sh.x = w.vehicle.x + 700
			sh.y = 0
			sh.z = w.vehicle.z - 500
			c._explode(sh, Combat.S_BOOM_BOMB)
			return


## The game clock set to h:m (and its daylight step).
func _time(h: int, m: int) -> void:
	var s: Strategy = Game.strategy
	s.hour = h
	s.minute = m
	s._set_daylight()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var was: bool = Display.lit
	var scale_was: int = Display.scale_index
	if OS.get_cmdline_user_args().has("small"):
		Display.set_scale(1)  # 640 x 400: a software renderer is slow
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var a: Strategy.VehicleSlot = s.slots[0]
	s.items[0].stock += 1
	s.place_vehicle(a, 0)
	s.launch(a, 0)
	s.ride_up_all()
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	await _frames(4)
	w = current_scene
	w.combat.enemy.enabled = false
	w.vehicle.engine = true
	w.vehicle.throttle = 0x300
	var quick := OS.get_cmdline_user_args().has("quick")  # a software renderer: fewer frames
	var hours := [[7, 40], [13, 30], [19, 0], [20, 40], [23, 0]]
	if quick:
		hours = [[8, 30], [19, 0]]
	else:
		await _frames(70)  # off the lift and away
		w.vehicle.throttle = 0
		await _frames(60)  # rolled to a stop
	w.vehicle.throttle = 0
	_time(13, 30)
	w.views.select(Views.COCKPIT)
	await _pair("tank_cockpit")
	w.views.select(Views.EXTERNAL_2)
	for hm in hours:
		_time(hm[0], hm[1])
		await _pair("tank_%02d%02d" % hm)
	# An explosion beside the tank, by day and by night (the original has no light from it).
	for hm in [[13, 30], [22, 40]]:
		_time(hm[0], hm[1])
		for on in [false, true]:
			Display.set_lit(on)
			await _frames(4)
			_boom()
			await _frames(2)
			root.get_texture().get_image().save_png("user://selftest/lit_%s_boom_%02d%02d_%s.png" % [renderer,
				hm[0], hm[1], "on" if on else "off"])
	_time(13, 30)
	w._new_plane(6, w.vehicle.x, w.vehicle.z, 0x2000)
	w.plane.on_ground = false
	w.plane.y = -6000
	w.plane.engine = true
	w.plane.throttle = w.plane.throttle_max
	await _frames(20)
	w.views.select(Views.EXTERNAL_1)
	if not quick:
		await _pair("fighter_outside")
	var d0: Vector2 = w._cloud_drift
	await _frames(10)
	var d1: Vector2 = w._cloud_drift
	w.paused = true
	await _frames(10)
	var d2: Vector2 = w._cloud_drift
	w.paused = false
	print("clouds drift %s, then paused %s %s" % [d1 - d0, d2 - d1,
		"ok" if (d1 - d0).length() > 0.0 and d2 == d1 else "FAIL"])
	# High up, the clouds' shadows lie in patches over the desert.
	w.plane.y = -90000
	w.plane.on_ground = false
	for hm in [[11, 0], [17, 30]]:
		_time(hm[0], hm[1])
		w.views.select(Views.EXTERNAL_1)
		await _pair("high_%02d%02d" % hm)
	# The hangar: its windows' lamp.
	var st: Strategy = Game.strategy
	st.items[2].stock += 1
	st.place_vehicle(st.slots[1], 2)
	Game.hangar_slot = 1
	Game.screen = Game.SCREEN_HANGAR
	change_scene_to_file("res://strategy.tscn")
	await _frames(6)
	await _pair("hangar")
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	print("lit trial screenshots done (%s)" % renderer)
	quit()
