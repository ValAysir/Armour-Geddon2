extends SceneTree
## Test: real mouse clicks through the window (Viewport.push_input), so the
## screens' controls cannot swallow them: 1 PLAYER on the OPS start menu, TACT
## to the hub, RESOURCE, then OPS and EQUIP.

func _click(scene: Node, p: Vector2i) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = Vector2(p) * (Vector2(root.size) / Vector2(320, 200))
		e.global_position = e.position
		root.push_input(e)
		await process_frame


func _init() -> void:
	Game.ensure()
	Game.started = false
	var scene: Node = load("res://strategy.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 3:
		await process_frame
	var steps := [["1 PLAYER", Vector2i(80, 102)], ["TACT", Vector2i(75, 21)],
		["RESOURCE", Vector2i(250, 122)], ["OPS", Vector2i(250, 188)], ["EQUIP", Vector2i(104, 21)]]
	for st in steps:
		await _click(scene, st[1])
		print("%s: mode %d, OPS page %d, started %s" % [st[0], scene.mode, scene.ops_page, Game.started])
	quit()
