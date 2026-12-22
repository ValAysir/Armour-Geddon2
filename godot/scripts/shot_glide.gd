extends SceneTree
## Test (port only): the computer's units, our vehicles nobody drives and the
## targeting marks move every display frame, not only every game frame (World
## viewer._between, _marks_frame), stay on each other, and end where the game
## has them. An enemy flies past a fighter at 60 display frames a second.
## Screenshots: glide_cockpit.png, glide_external.png.

const DT := 1.0 / 60.0
var w: Node
var bad := 0


func _say(what: String, good: bool) -> void:
	bad += 0 if good else 1
	print("%s  %s" % ["ok  " if good else "FAIL", what])


## The largest step against the mean one: 1 is perfectly even, 6 all at once.
func _even(steps: Array) -> float:
	var total := 0.0
	for s in steps:
		total += s
	return steps.max() / maxf(total / steps.size(), 1e-6)


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var was: bool = Display.lit
	var scale_was: int = Display.scale_index
	Display.set_scale(1)
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	s.hour = 10
	s._set_daylight()
	for k in 2:
		s.items[1].stock = maxi(s.items[1].stock, 1)
		s.items[1].stock -= 1
		s.place_vehicle(s.slots[k], 1)
		s.launch(s.slots[k], k)
	s.ride_up_all()
	Game.launch_slot = 0
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w.combat.enemy.enabled = false
	w.set_process(false)
	for lit in [false, true]:
		Display.set_lit(lit)
		w._draw_horizon()
		var name := "modern" if lit else "original"
		# Our other vehicle, driving off on its own.
		var other = s.slots[1].sim
		other.engine = true
		other.throttle = 0x400
		for i in 60:
			w._drive(DT)
		var steps := []
		var at: Vector3 = w.slot_nodes[1].position
		for i in 60:
			w._drive(DT)
			steps.append(w.slot_nodes[1].position.distance_to(at))
			at = w.slot_nodes[1].position
		_say("%s: our undriven tank: %.2f a frame, evenness %.2f" % [name, steps.max(), _even(steps)], steps.min() > 0.0 and _even(steps) < 1.5)
	# A fighter and an enemy crossing ahead of it.
	w._leave_slot()
	w.slot = -1
	w._new_plane(6, 1756823, -2400325 + 8000, 0)
	w.plane.on_ground = false
	w.plane.y = -30000
	w.plane.engine = true
	w.plane.throttle = 0x400
	w.plane._v = [0, 0, 1400 << 16] if w.plane._v is Array and w.plane._v.size() == 3 else w.plane._v
	for i in 13:  # (two game frames: the record has the plane by then)
		w._fly(DT)
	var p: Combat.Body = w.combat.player
	var u: Combat.Body = w.combat.units[0]
	u.active = true
	u.state = 23
	u.hp = 1000
	u.life = 5000
	u.ammo = 0
	u.speed = 900
	u.speed_max = 900
	u.home = w.map.structures[0]
	w.combat.enemy._shape(u, -0x120)
	u.heading = 0x600
	w.combat.enemy._set_axes(u)
	for view in [Views.COCKPIT, Views.EXTERNAL_1]:
		u.x = p.x - 6000  # ahead, crossing from the left
		u.y = p.y - 1500
		u.z = p.z + 21000
		u.heading = 0x600
		w.combat.enemy._set_axes(u)
		w.views.select(view)
		p.sel = -1
		for i in p.slots.size():
			if p.slots[i][1] == Combat.W.LASER:
				p.sel = i
		for i in 12:
			w._fly(DT)
			w.cockpit.target = u
		var inside: bool = view == Views.COCKPIT
		var cam: Camera3D = w.window_cam if inside else w.camera
		var vp: SubViewport = w.window_vp if inside else w.main_vp
		var name := "cockpit" if inside else "view 5"
		var moved := []
		var box_steps := []
		var lead_steps := []
		var off := 0.0
		var node: Node3D = w.unit_nodes[0]
		var at := node.position
		var box_at = null
		var lead_at = null
		for i in 48:
			w._fly(DT)
			moved.append(node.position.distance_to(at))
			at = node.position
			var on := cam.unproject_position(at) * 320.0 / vp.size.x
			var boxes: Array = w.marks.boxes if inside else w.external_hud.boxes
			var lead: Array = w.marks.lead if inside else w.external_hud.lead
			if boxes.size() == 1:
				off = maxf(off, boxes[0][0].distance_to(on))
				if box_at != null:
					box_steps.append(boxes[0][0].distance_to(box_at))
				box_at = boxes[0][0]
			if not lead.is_empty():
				if lead_at != null:
					lead_steps.append(lead[0].distance_to(lead_at))
				lead_at = lead[0]
			if i == 30:
				await process_frame
				await process_frame
				root.get_texture().get_image().save_png("user://selftest/glide_%s.png" % ("cockpit" if inside else "external"))
		_say("%s: the enemy: %.2f a frame, evenness %.2f" % [name, moved.max(), _even(moved)], moved.min() > 0.0 and _even(moved) < 1.5)
		_say("%s: its box in %d frames, never more than %.2f pixels off it, largest step %.2f" % [name, box_steps.size() + 1, off, box_steps.max() if box_steps.size() > 0 else -1.0],
			box_steps.size() > 40 and off < 0.6 and box_steps.max() < 2.0 and _even(box_steps) < 2.5)
		_say("%s: the lead mark in %d frames, largest step %.2f pixels" % [name, lead_steps.size() + 1, lead_steps.max() if lead_steps.size() > 0 else -1.0],
			lead_steps.size() > 40 and lead_steps.max() < 2.0)
	# Put somewhere else, it is there at once; at a game frame's end it is where the game has it.
	u.x += 400000
	w._draw_combat()
	_say("moved far away: no gliding there", w.unit_nodes[0].position.distance_to(w._godot_pos(u)) < 0.01)
	print("glide: %d failed" % bad)
	Display.set_lit(was)
	Display.set_scale(scale_was)
	Display._save()
	quit()
