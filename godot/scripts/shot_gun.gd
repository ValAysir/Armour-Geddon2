extends SceneTree
## Test (port only): a tank's gun going up and down: its mark in the external
## view 1 for every weapon and height, the modern models' guns (gun_angle of
## modern_model.gdshader), ours and those of the slots we are not driving.
##   godot --headless -s scripts/shot_gun.gd
##   xvfb-run -a godot --rendering-driver opengl3 -s scripts/shot_gun.gd -- pictures
##     (user://selftest/gun_<design>_<gun>.png)

const GUNS := [0, -10, -20, -40, -60, -100, -150, -200, -280]
var w: Node
var fails := 0


func _check(what: String, good: bool) -> void:
	print("%s %s" % [what, "ok" if good else "FAIL"])
	if not good:
		fails += 1


func _set_gun(g: int) -> void:
	w.combat.player.gun = g
	w._gun_was = g  # as if it had been there a game frame ago


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var was: bool = Display.lit
	Display.set_lit(true)
	Game.ensure()
	Game.started = true
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	w.set_process(false)
	var h = w.external_hud
	var pictures := OS.get_cmdline_user_args().has("pictures")
	for d in [0, 1]:
		w.plane = null
		w._new_vehicle(d, 1756823, 2400325 + 6000, 0)
		w.views.select(Views.EXTERNAL_1)
		for i in 5:
			w._drive(w.clock.PERIOD / w.clock.passes)
		var p: Combat.Body = w.combat.player
		_check("tank %d: its model has a gun" % d, w.vehicle_node.mesh.has_meta("gun"))
		for i in range(-1, p.slots.size()):
			p.sel = i
			var kind: int = p.slots[i][1] if i >= 0 else -1
			var ys := []
			var inside := true
			var held := []
			for g in GUNS:
				_set_gun(g)
				w._external_hud_frame()
				if h.gun.is_empty():
					ys.append(null)
					continue
				ys.append(roundi(h.gun[0].y))
				held.append(h.gun[1])
				inside = inside and Rect2(0, 0, 320, 200).has_point(h.gun[0])
			var up := true
			for k in range(1, ys.size()):
				if ys[k] == null or ys[k - 1] == null or (ys[k] >= ys[k - 1] and not held[k]):
					up = false
			var what := "tank %d, %s" % [d, "nothing armed" if i < 0 else w.combat.weapon_name(i)]
			_check("%s: the mark goes up with the gun, always in the picture %s" % [what, ys], up and inside)
			_check("%s: at the top it says there is more" % what, held.size() == GUNS.size() and not held[0] and held[-1])
			_check("%s: %s" % [what, "it is the weapon's own" if kind in [Combat.W.LASER, Combat.W.SHELLS] else "the weapon's cross stays on the nose"],
				h.gun[2] == (kind in [Combat.W.LASER, Combat.W.SHELLS]))
			if kind == Combat.W.SHELLS:
				_set_gun(-10)
				w._external_hud_frame()
				var near: String = h.land_text
				_set_gun(-100)
				w._external_hud_frame()
				_check("%s: how far off they land (%s, %s)" % [what, near, h.land_text], h.aim != null and near.to_int() > 0 and h.land_text.to_int() > near.to_int())
		# The model.
		for g in [0, -140, -280]:
			_set_gun(g)
			w._raise_guns()
			var a: float = w.vehicle_node.get_instance_shader_parameter("gun_angle")
			_check("tank %d: gun %d turns the model's by %.1f degrees" % [d, g, rad_to_deg(a)], is_equal_approx(a, -g * TAU / 2048.0))
			if pictures:
				p.sel = 0
				w._drive(0.0)
				w._raise_guns()
				w._draw_horizon()
				for i in 3:
					await process_frame
				root.get_texture().get_image().save_png("user://selftest/gun_%d_%d.png" % [d, -g])
	# Between two game frames it is on its way.
	w._gun_was = 0
	w.combat.player.gun = -8
	w.clock.advance(w.clock.PERIOD / 2)
	_check("half a game frame on, half the way (%.1f)" % w._gun_now(), absf(w._gun_now() + 4.0) < 0.5)
	# A tank in a slot that somebody else drives, or nobody.
	var s := Game.strategy
	s.items[1].developed = maxi(s.items[1].developed, 0)
	s.place_vehicle(s.slots[2], 1)
	s.launch(s.slots[2], 0)
	s.ride_up_all()
	w._world_frame(false, false)
	w._world_frame(false, false)
	w.combat.players[2].gun = -100
	w._world_frame(false, false)
	w._draw_slots(0.0)
	w._raise_guns()
	var a = w.slot_nodes[2].get_instance_shader_parameter("gun_angle")
	_check("another slot's tank shows its own gun (%s)" % a, a != null and absf(a - 100 * TAU / 2048.0) < 0.01)
	Display.set_lit(was)
	Display._save()
	print("gun: %s" % ("all ok" if fails == 0 else "%d FAILED" % fails))
	quit()
