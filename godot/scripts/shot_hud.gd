extends SceneTree
## Test: the cockpit HUD (0x13072): the speed figure, the aircraft's height
## figure, the selected weapon's name and its sight picture (the laser's
## circle; the cross with nothing selected), the aircraft's height ladder
## and the nose camera's sight. Screenshots: hud_hovajet.png,
## hud_hovajet_none.png, hud_fighter.png, hud_nose.png.

func _shot(w: Node, name: String) -> void:
	w.set_process(true)
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/hud_%s.png" % name)


func _lit(img: Image, r: Rect2i, c: Color) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if img.get_pixel(x, y).is_equal_approx(c):
				n += 1
	return n


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	var w: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_vehicle(4, 1756823, -2400325 + 8000, 0)
	w.combat.enemy.enabled = false
	var p: Combat.Body = w.combat.player
	p.slots = [[9, Combat.W.LASER, 1, Combat.DESIGNS + 9 * Combat.DESIGN_SIZE + 0x1A, 1]]
	p.sel = -1
	p.speed = 0
	await _shot(w, "hovajet_none")
	var c: Cockpit = w.cockpit
	var hud := Color(1, 0, 0)
	c.hud_colour = hud
	await _shot(w, "hovajet_none")
	var img: Image = c.sight_image(w._world_pal(), w.text_printer, true)
	print("nothing selected: speed at %d, name at %s; cross pixels %d (want > 0) %s" % [c.speed_at, str(c.name_at),
		_lit(img, Rect2i(144, 38, 32, 32), hud), "ok" if _lit(img, Rect2i(144, 38, 32, 32), hud) > 0 else "FAIL"])
	p.sel = 0
	p.speed = 600
	await _shot(w, "hovajet")
	img = c.sight_image(w._world_pal(), w.text_printer, true)
	var circle := _lit(img, Rect2i(144, 38, 32, 32), hud)
	var name := _lit(img, Rect2i(c.name_at.x, c.name_at.y, 40, 8), hud)
	var digits := _lit(img, Rect2i((c.speed_at % 40) * 8, c.speed_at / 40, 16, 5), hud)
	print("laser: circle pixels %d, name pixels %d, speed %d -> shown %d, digit pixels %d %s" % [circle, name,
		p.speed, (p.speed * 0x2BF2) >> 16, digits, "ok" if circle > 40 and name > 10 and digits > 10 else "FAIL"])
	w._new_plane(6, 3000000, 1000000, 0)
	w.plane.on_ground = false
	w.plane.y = -33000
	w.combat.sync_air(w.plane)
	p = w.combat.player
	p.slots = []
	p.sel = -1
	await _shot(w, "fighter")
	c = w.cockpit
	c.hud_colour = hud
	img = c.sight_image(w._world_pal(), w.text_printer, true)
	print("fighter: ladder %d, height at %d, speed at %d; height y %d -> %d; height digit pixels %d %s" % [
		c.ladder_at, c.height_at, c.speed_at, p.y, maxi(-p.y, 0) / 33,
		_lit(img, Rect2i((c.height_at % 40) * 8, c.height_at / 40, 24, 5), hud),
		"ok" if _lit(img, Rect2i((c.height_at % 40) * 8, c.height_at / 40, 24, 5), hud) > 10 else "FAIL"])
	var lx: int = (c.ladder_at % 40) * 8
	var ly: int = c.ladder_at / 40
	var ladder := _lit(img, Rect2i(lx, ly - 2, 32, 56), hud)
	print("fighter ladder at (%d, %d): %d pixels %s" % [lx, ly, ladder, "ok" if ladder > 60 else "FAIL"])
	w.views.kind = Views.NOSE
	await _shot(w, "nose")
	img = c.sight_image(w._world_pal(), w.text_printer, false)
	var white := _lit(img, Rect2i(144, 0x53, 32, 32), Color(1, 1, 1))
	print("nose camera sight (the cross, nothing selected): %d white pixels %s" % [white, "ok" if white > 20 else "FAIL"])
	print("ground marks this frame: %d" % c.ground_dots.size())
	quit()
