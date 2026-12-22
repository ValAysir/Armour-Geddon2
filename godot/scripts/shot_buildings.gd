extends SceneTree
## Test: structures' shapes by health (0x180B2). A complex (class 29) worn
## down: its damaged shape below 20, rubble when destroyed; screenshots of
## each. A base's lifts breaking in their random order as it is worn down
## and mended by the repair pass (0x178D6); lifts take no hits; the repair
## bringing a building back; a complex captured takes its captured shapes;
## collisions follow the shape; a save brings the shapes back.

func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/buildings_%s.png" % name)


func _look(w: Node, st: WorldMap.Structure) -> void:
	w._new_vehicle(1, st.x, st.z + 0x2000, 0)
	w.driving = true
	w.vehicle.engine = false
	w.views.select(Views.FLYBY)
	w.views.flyby = Vector3(st.x + 0x800, 0x1400, -(st.z - 0x3800)) * WorldMap.GODOT_SCALE
	w._drive(0.1)


func _type(st: WorldMap.Structure) -> String:
	return "0x%x" % (Game.exe.s16(WorldMap.DAMAGE_SHAPES + st.row + (st.health >> 2) * 2) & 0xFFFF)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var c: Combat = Game.combat
	var m: WorldMap = Game.map
	c.enemy.enabled = false
	# A complex of theirs (class 29) and the first base.
	var cx: WorldMap.Structure = null
	for st in m.structures:
		if st.cls == 29 and st.kind == 46:
			cx = st
			break
	var base: WorldMap.Structure = s.bases[0]
	print("complex kind %d health %d/%d row 0x%x shape type %s; base health %d/%d" % [cx.kind, cx.health, cx.health_max,
		cx.row, _type(cx), base.health, base.health_max])
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.set_process(false)
	# Look at the complex: a test tank parked beyond it, the flyby camera on
	# this side and up, so the building is between them.
	_look(w, cx)
	await _shot("1_intact")
	var stages := []
	while cx.health >= 0:
		c._hurt_structure(cx, 4)
		stages.append("%d:%s" % [cx.health, _type(cx)])
		if cx.health == 16:
			w._drive(0.1)
			await _shot("2_damaged")
	print("complex worn down by 4s: %s; destroyed %s" % [", ".join(stages), cx.dead])
	w._drive(0.1)
	await _shot("3_rubble")
	# Collisions follow the shape: a point inside the complex as it was.
	var tall := cx.y
	print("rubble: y %d (half its height); a tank at its middle collides: %s" % [tall,
		m.collides(cx.x, cx.z, 200, 300)])
	# The base: its lifts by health; the lifts themselves take nothing.
	var lift_order := []
	for h in [40, 23, 15, 7, 23, 40]:
		base.health = h
		s.base_lifts(base)
		lift_order.append("%d:%s" % [h, str(range(3).map(func(n): return 1 if s.lifts[n].dead else 0))])
	print("base health -> lifts broken: %s (order bytes %s)" % [", ".join(lift_order), str(s.lift_breaks.slice(0, 4))])
	var lf: WorldMap.Structure = s.lifts[0]
	var hp0 := lf.health
	c._hurt_structure(lf, 50)
	print("a lift hit for 50: health %d -> %d, dead %s" % [hp0, lf.health, lf.dead])
	# Repair: the base worn to 6, then world passes.
	base.health = 6
	s.base_lifts(base)
	m.reshape(base)
	var cell_entries: int = m.repair_list().size()
	var passes := 0
	while base.health < base.health_max and passes < 200000:
		Game.world_pass()
		passes += 1
	print("repair: %d cell entries; the base from 6 to %d in %d passes (%.1f game minutes at 50 passes a second); lifts %s" % [
		cell_entries, base.health, passes, passes / 50.0 / 60.0, str(range(3).map(func(n): return 1 if s.lifts[n].dead else 0))])
	# Capture: the complex next door (a fresh one) takes its captured row.
	var cx2: WorldMap.Structure = null
	for st in m.structures:
		if st.cls == 29 and st != cx and not st.dead:
			cx2 = st
			break
	var row0 := cx2.row
	var t0 := _type(cx2)
	s.capture_complex(cx2)
	print("captured complex: row 0x%x -> 0x%x, shape type %s -> %s, class now %d" % [row0, cx2.row, t0, _type(cx2), cx2.cls])
	_look(w, cx2)
	await _shot("4_captured")
	# Save and load: the shapes come back.
	var d := s.save_state()
	var shape_cx := cx.shape
	var shape_cx2 := cx2.shape
	Game.load_game(d)
	var m2: WorldMap = Game.map
	var a := m2.structures[cx.index]
	var b := m2.structures[cx2.index]
	print("after a save and load: destroyed complex shape same %s (dead %s), captured complex shape same %s (row 0x%x)" % [
		a.shape == shape_cx, a.dead, b.shape == shape_cx2, b.row])
	quit()
