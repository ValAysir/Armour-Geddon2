extends SceneTree
## Test: the horizon (0x6BE, FORMATS "The horizon"): the fill table, the
## projected line and the rows for a fighter on the runway, banked, climbing,
## high up, rolled over, and looking straight down; screenshots of each in
## the cockpit view and one outside.

func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/horizon_%s.png" % name)


func _report(w: Node, name: String) -> void:
	var hz: Horizon = w.window_horizon if w.window_rect.visible else w.horizon
	print("%-12s table %x points %s rows [bottom, band, top] %s" % [name, hz.table, hz.points, hz.rows])


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_plane(6, 3000000, 1000000, 0)
	var p: Aircraft = w.plane
	w.set_process(false)
	var cases := [["runway", 0, 0, 0, 0], ["banked", 0x60, 0, 0x7A0, -3000],
		["climbing", 0, 0x7C0, 0, -20000], ["high", 0, 0x20, 0, -600000],
		["rolled", 0, 0, 0x400, -20000], ["down", 0, 0x200, 0, -40000]]
	for c in cases:
		p.heading = c[1]
		p.pitch = c[2]
		p.roll = c[3]
		p._build_matrix()
		p.on_ground = c[4] == 0
		p.y = c[4] - p.half_height
		w._camera(w._godot_pos(p), p.godot_basis())
		await _shot(c[0])
		_report(w, c[0])
	w.views.select(Views.EXTERNAL_2)
	p.pitch = 0
	p.roll = 0x7C0
	p._build_matrix()
	p.y = -5000
	w.set_process(true)
	await _shot("outside")
	_report(w, "outside")
	quit()
