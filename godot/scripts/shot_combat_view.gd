extends SceneTree
## Test helper: a screenshot of a fight (tank against a flak site).

func _init() -> void:
	var scene: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var combat: Combat = scene.combat
	var st: WorldMap.Structure = null
	var n := 0
	for s in scene.map.structures:
		if s.cls == 30 and s.trigger:
			n += 1
			if n == 4:
				st = s
				break
	scene._toggle_drive()
	var in_cell := st.x & 0x7FFFF
	var dx := mini(0xA000, in_cell - 0x100) if in_cell > 0x40000 else -mini(0xA000, 0x7FFFF - in_cell - 0x100)
	scene._new_vehicle(1, st.x - dx, st.z + 0x2000, 0)
	var v: GroundVehicle = scene.vehicle
	v.heading = roundi(atan2(-(st.x - v.x), st.z - v.z) / Aircraft.UNIT) & 0x7FF
	combat.player.power = Combat.POWER_MAX
	combat.player.shields = Combat.SHIELD_MAX
	for i in 34:
		v.tick(0, 0)
		combat.sync_ground(v)
		combat.tick(i > 20, false)
	scene._remember()
	scene.clock.reset()
	scene._drive(0.0)
	if OS.get_cmdline_user_args().size() > 0:
		var t := Vector3(st.x, 600, -st.z) * WorldMap.GODOT_SCALE
		scene.camera.position = t + Vector3(-30, 8, 18)
		scene.camera.look_at(t)
		scene.driving = false
		scene.yaw = scene.camera.rotation.y
		scene.pitch = scene.camera.rotation.x
	for i in 4:
		await process_frame
	DirAccess.make_dir_recursive_absolute("user://selftest")
	root.get_texture().get_image().save_png("user://selftest/combat%s.png" % ("_close" if OS.get_cmdline_user_args().size() > 0 else ""))
	print(scene.label.text)
	quit()
