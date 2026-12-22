extends SceneTree
## Test helper: screenshots of the world viewer to user://selftest/.

func _init() -> void:
	var scene: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	print("items: ", scene.map.items.size(), " ", scene.label.text)
	var n := [0, 0, 0]
	for it in scene.map.items:
		n[it.section] += 1
	print("per section: ", n)
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var start: Vector3 = scene.camera.position
	var views := [[start, 0.0, -0.25], [start + Vector3(0, 1500, 3000), 0.0, -0.45],
		[start + Vector3(0, 12000, 9000), 0.0, -0.9], [start + Vector3(300, 30, 0), 1.2, -0.05]]
	for i in views.size():
		scene.camera.position = views[i][0]
		scene.yaw = views[i][1]
		scene.pitch = views[i][2]
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png("user://selftest/world_%d.png" % i)
	quit()
