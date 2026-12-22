extends SceneTree
## Test: a laser shot takes the beam shape (0xFF98, armed at 0x17126), not
## the gun from the stores (0xFD90). Screenshot: laser.png, from behind.

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_plane(6, 3000000, 1000000, 0)
	w.set_process(false)
	var p: Combat.Body = w.combat.player
	w.plane.on_ground = false
	w.plane.y = -20000
	w.combat.sync_air(w.plane)
	p.slots = [[9, Combat.W.LASER, 1, Combat.DESIGNS + 9 * Combat.DESIGN_SIZE + 0x1A, 0]]
	p.sel = 0
	p.reload = -1
	w.combat._player_fire()
	var s: Combat.Shot = null
	for sh in w.combat.shots:
		if sh.state == Combat.S_BOLT:
			s = sh
	print("laser shot: shape offset %x (shape %d; the stores' gun is %d)" % [s.shape_off & 0xFFFF,
		w.map.shape_for_type(s.shape_off), w.map.shape_for_type(-0x270)])
	w.combat.tick(false, false)
	w.combat.tick(false, false)
	w.views.select(Views.EXTERNAL_2)
	w.set_process(true)
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/laser.png")
	quit()
