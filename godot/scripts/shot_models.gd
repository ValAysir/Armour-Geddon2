extends SceneTree
## Test helper: renders a few shapes and saves screenshots to user://selftest/.
## Needs a display:  godot --path godot -s scripts/shot_models.gd

func _init() -> void:
	var scene: Node = load("res://model_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.spin = false
	scene.pivot.rotation.y = 0.6
	DirAccess.make_dir_recursive_absolute("user://selftest")
	print("shapes: ", scene.shapes.size())
	for i in [0, 4, 14, 12, 36, 100, 150, 200]:
		scene.index = i
		scene._show()
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png("user://selftest/shape_%03d.png" % i)
	quit()
