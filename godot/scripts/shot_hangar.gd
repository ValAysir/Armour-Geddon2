extends SceneTree
## Test: the hangar (equipment screen). Fits a light tank and a fighter,
## takes a load off again, sends the tank up a lift and takes it over in the
## 3D view. Screenshots to user://selftest/.

func _shot(scene: Node, name: String) -> void:
	scene._redraw()
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/hangar_%s.png" % name)


func _drag(scene: Node, from: Vector2i, to: Vector2i) -> void:
	scene.mouse = from
	scene._click()
	scene.mouse = to
	scene._hangar_drop()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var scene: Node = load("res://strategy.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var s: Strategy = Game.strategy
	scene._hangar_open()  # EQUIP on the OPS screen
	# The models on the screens take the upper 16 colours (plane 4 set): the
	# Hovercraft's grey body 2 -> 18, brown fins 7 -> 23, the canopy's blues.
	var hp: PackedColorArray = scene.pictures[scene.HANGAR][1]
	var mp: PackedColorArray = scene.get_script().model_palette(hp)
	print("model palette: 2 -> %s (screen 18 %s), 7 -> %s (screen 23 %s) %s" % [mp[2].to_html(false),
		hp[18].to_html(false), mp[7].to_html(false), hp[23].to_html(false),
		"ok" if mp[2] == hp[18] and mp[7] == hp[23] and mp[18] == hp[18] else "FAIL"])
	print("hangar: mode %d, slot %d, stores list %s" % [scene.mode, scene.hg_slot, str(s.hangar_list(s.slots[0]))])
	await _shot(scene, "empty")
	# Light tank: next once in the stores list, drag it into the box.
	scene.mouse = Vector2i(170, 155)
	scene._click()
	var tanks := s.items[1].stock
	_drag(scene, Vector2i(50, 150), Vector2i(260, 160))
	var v: Strategy.VehicleSlot = s.slots[0]
	print("vehicle: design %d, weight %d, hardpoints %d, light tanks %d -> %d, list %s" % [
		v.design, v.weight, v.load.size(), tanks, s.items[1].stock, str(s.hangar_list(v))])
	scene._redraw()
	var green := 0
	for y in range(131, 187):
		for x in range(218, 307):
			if scene.buf[y * 320 + x] == 31:
				green += 1
	print("vehicle box outline pixels (colour 31): %d %s" % [green, "ok" if green > 100 else "FAIL"])
	for k in v.load.size():
		print("  hardpoint %d at %s mask %x" % [k, str(s.hardpoint_rect(1, k)), s.hardpoints(1)[k][3]])
	# Shells (first in the list) onto the nose, a laser, mini rockets.
	var shells := s.items[15].stock
	_drag(scene, Vector2i(50, 150), Vector2i(s.hardpoint_rect(1, 0).position.x + 8, s.hardpoint_rect(1, 0).position.y + 8))
	scene.hg_list = 1
	_drag(scene, Vector2i(50, 150), Vector2i(250, 150))
	scene.hg_list = 2
	_drag(scene, Vector2i(50, 150), Vector2i(250, 150))
	scene.hg_list = 2
	_drag(scene, Vector2i(50, 150), Vector2i(250, 150))
	print("load %s, weight %d, shells %d -> %d, mini rockets left %d" % [
		str(v.load), v.weight, shells, s.items[15].stock, s.items[21].stock])
	scene.mouse = Vector2i(s.hardpoint_rect(1, 1).position) + Vector2i(4, 4)
	await _shot(scene, "tank")
	# Take the laser off again (drop on the stores box), and a failed drop.
	var lasers := s.items[9].stock
	var r := s.hardpoint_rect(1, 1)
	_drag(scene, r.position + Vector2i(4, 4), Vector2i(150, 60))
	print("dropped elsewhere: load %s" % str(v.load[1]))
	_drag(scene, r.position + Vector2i(4, 4), Vector2i(40, 140))
	print("back to the stores: load %s, lasers %d -> %d, weight %d" % [str(v.load[1]), lasers, s.items[9].stock, v.weight])
	# Slot 2: a fighter.
	scene.mouse = Vector2i(108 + 32 + 4, 172)
	scene._click()
	print("slot after click: %d" % scene.hg_slot)
	scene.hg_list = 6
	_drag(scene, Vector2i(50, 150), Vector2i(260, 160))
	scene.hg_list = 2  # rockets
	_drag(scene, Vector2i(50, 150), Vector2i(250, 150))
	scene.hg_list = 1  # missiles
	_drag(scene, Vector2i(50, 150), Vector2i(250, 150))
	print("fighter: design %d, load %s" % [s.slots[2].design, str(s.slots[2].load)])
	await _shot(scene, "fighter")
	# Launch the tank from base 0 (lift 1).
	scene.mouse = Vector2i(115, 172)
	scene._click()
	print("lift for the tank at base 0: %d, can launch %s" % [s.lift_of(v, 0), s.can_launch(v, 0)])
	scene.mouse = Vector2i(150, 30)
	scene._click()
	await process_frame
	await process_frame
	await process_frame
	var w: Node = root.get_child(root.get_child_count() - 1)
	print("after the lift: deployed %s at %d,%d heading %d; scene %s; driving %s, vehicle at %d,%d, design %d" % [
		v.deployed, v.x, v.z, v.heading, w.name, w.driving, w.vehicle.x, w.vehicle.z, w.vehicle.design])
	var names := []
	for e in w.combat.player.slots:
		names.append("%s x%d" % [s.items[e[0]].name, e[2]])
	print("weapons on board: %s; message %s" % [str(names), s.messages[-1]])
	for i in 30:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/hangar_launch.png")
	quit()
