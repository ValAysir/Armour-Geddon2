extends SceneTree
## Test (port only): the textured vehicles (Display.vehicle_texture,
## Ctrl+F3; Shapes' shader `vehicle`, World viewer._skin_vehicle). Our tank
## (design 0), design 4 (blue windows) and an aircraft with a canopy
## (design 7) in the external view: with the option off the game's fills and
## dither (few colours on the vehicle); on, metal plate, glass and sheen
## (many). An enemy unit shown on the map gets the vehicle materials too,
## and shots do not. Screenshots: vehicle_<design>_on.png / _off.png and
## vehicle_grid.png (all six).

var w: Node


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Distinct colours in the middle of the picture (the vehicle, centred in
## the external view).
func _colours(img: Image) -> int:
	var seen := {}
	var wd := img.get_width()
	var h := img.get_height()
	for y in range(int(h * 0.3), int(h * 0.7), 2):
		for x in range(int(wd * 0.35), int(wd * 0.65), 2):
			seen[img.get_pixel(x, y).to_rgba32()] = true
	return seen.size()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	var saved := Display.vehicle_texture
	var saved_ground := Display.ground_texture
	var saved_sky := Display.sky_texture
	var saved_scale := Display.scale_index
	Display.set_scale(1)
	Display.set_ground_texture(false)  # the count is of the vehicle against the plain ground and sky
	Display.set_sky_texture(false)
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w.combat.enemy.enabled = false
	var shots := []
	var all_ok := true
	for d in [0, 4, 7]:
		if d >= 5:
			w._new_plane(d, 2600000, 1400000, 0)
			w.plane.on_ground = false
			w.plane.y = -30000
			w.plane.engine = true
		else:
			w._new_vehicle(d, 2600000, 1400000, 0)
		w.views.kind = Views.EXTERNAL_2
		w.views.dir = 0x180
		w.views.prev_dir = 0x180
		var n := {}
		for on in [true, false]:
			Display.set_vehicle_texture(on)
			await _frames(6)
			var img := root.get_texture().get_image()
			img.save_png("user://selftest/vehicle_%d_%s.png" % [d, "on" if on else "off"])
			shots.append(img)
			n[on] = _colours(img)
		var skinned: bool = w.vehicle_node.get_surface_override_material(0) != null
		var ok: bool = skinned and n[true] > n[false] * 2 and n[true] > 60
		all_ok = all_ok and ok
		print("design %d: colours textured %d, original %d; own materials %s %s" % [d, n[true], n[false], skinned, "ok" if ok else "FAIL"])
	# An enemy unit (a hover craft's shape, enemy.gd's -0x150) shown on the map.
	Display.set_vehicle_texture(true)
	var u: Combat.Body = w.combat.units[0]
	u.active = true
	u.state = 23
	w.combat.enemy._shape(u, -0x150)
	u.x = 2600000
	u.y = -2000
	u.z = 1420000
	w._draw_combat()
	var un: MeshInstance3D = w.unit_nodes[0]
	var shot_skinned := false
	for sn in w.shot_nodes:
		if sn.mesh != null and sn.get_surface_override_material(0) != null:
			shot_skinned = true
	print("enemy unit: own vehicle materials %s, shots plain %s %s" % [un.get_surface_override_material(0) != null,
		not shot_skinned, "ok" if un.get_surface_override_material(0) != null and not shot_skinned else "FAIL"])
	# A contact sheet: each design on (left) and off (right).
	var wd: int = shots[0].get_width() / 2
	var h: int = shots[0].get_height() / 2
	var sheet := Image.create(wd * 2, h * 3, false, Image.FORMAT_RGB8)
	for i in shots.size():
		var im: Image = shots[i]
		im.convert(Image.FORMAT_RGB8)
		im.resize(wd, h)
		sheet.blit_rect(im, Rect2i(0, 0, wd, h), Vector2i((i % 2) * wd, (i / 2) * h))
	sheet.save_png("user://selftest/vehicle_grid.png")
	print("all designs %s" % ("ok" if all_ok else "FAIL"))
	Display.set_vehicle_texture(saved)
	Display.set_ground_texture(saved_ground)
	Display.set_sky_texture(saved_sky)
	Display.set_scale(saved_scale)
	quit()
