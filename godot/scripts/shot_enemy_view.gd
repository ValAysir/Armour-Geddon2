extends SceneTree
## Test helper: a screenshot of an enemy hover craft attacking a parked tank.

func _init() -> void:
	var scene: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var combat: Combat = scene.combat
	var enemy: Enemy = combat.enemy
	scene._toggle_drive()
	scene._new_vehicle(1, 0x900000, 0x900000, 0)
	var v: GroundVehicle = scene.vehicle
	enemy.enabled = false
	v.tick(0, 0)
	combat.sync_ground(v)
	enemy.wave_slot = 0
	enemy.wave_left = 1
	enemy.wave_kind = 4
	enemy.wave_timer = 0
	enemy._wave_director()
	var u: Combat.Body = combat.units[0]
	var best := 1 << 40
	for i in 3000:
		v.tick(0, 0)
		combat.sync_ground(v)
		combat.tick(false, false)
		var d := Combat._maxabs(Vector3i(u.x - v.x, 0, u.z - v.z))
		if u.state != 15 and u.state != 14:
			break
		if d < best:
			best = d
		elif d < 0x40000:
			break  # just past the closest point
	# Face the craft so it is in the chase view.
	v.heading = roundi(atan2(-(u.x - v.x), u.z - v.z) / Aircraft.UNIT) & 0x7FF
	scene._remember()
	scene.clock.reset()
	scene._drive(0.0)
	for i in 4:
		await process_frame
	DirAccess.make_dir_recursive_absolute("user://selftest")
	root.get_texture().get_image().save_png("user://selftest/enemy.png")
	# Close-up from the free camera.
	var t := Vector3(u.x, -u.y, -u.z) * WorldMap.GODOT_SCALE
	scene.driving = false
	scene.camera.position = t + Vector3(40, 15, 30)
	scene.camera.look_at(t)
	scene.yaw = scene.camera.rotation.y
	scene.pitch = scene.camera.rotation.x
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/enemy_close.png")
	print(scene.label.text, "\nunit state %d at %d m, height %d m" % [u.state,
		GameClock.metres(Combat._maxabs(Vector3i(u.x - v.x, 0, u.z - v.z))), GameClock.metres(-u.y)])
	quit()
