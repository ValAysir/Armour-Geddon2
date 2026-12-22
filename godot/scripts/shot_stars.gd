extends SceneTree
## Test: the night sky's stars (0xEA20, count 0xEAA2 set by 0x3600 from the
## clock): 40 before 06:00, (9 - tens of minutes since 06:00) x 4 + 1 from
## 06:00 (none from 07:40 to 19:59), from 20:00 one more every ten minutes x 4
## up to 40; the ground marks stop at 31 or more. Screenshot: stars_night.png.

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	Game.ensure()
	Game.started = true
	var s: Strategy = Game.strategy
	var v: Strategy.VehicleSlot = s.slots[0]
	s.items[4].stock = 1
	s.place_vehicle(v, 4)
	s.launch(v, 0)
	s.ride_up_all()
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.combat.enemy.enabled = false
	var want := {[2, 0]: 0x27, [6, 0]: 36, [6, 30]: 24, [7, 30]: 0, [7, 40]: -4, [12, 0]: -1, [19, 50]: -1,
		[20, 0]: 0, [20, 50]: 20, [21, 40]: 0x27, [23, 0]: 0x27}
	var bad := []
	for k in want:
		s.hour = k[0]
		s.minute = k[1]
		var n: int = w.star_count()
		var expect: int = want[k]
		if (n < 0) != (expect < 0) or (n >= 0 and n != expect):
			bad.append("%02d:%02d %d (want %d)" % [k[0], k[1], n, expect])
	print("star counts by the clock: %s %s" % [bad if bad else "as 0x3600", "ok" if bad.is_empty() else "FAIL"])
	s.hour = 2
	s.minute = 0
	s.daylight = 11  # the night palette (0x3600 sets it with the stars every ten minutes)
	w.views.kind = Views.EXTERNAL_1
	for i in 4:
		await process_frame
	var c: Cockpit = w.cockpit
	print("02:00: %d stars on screen, %d ground marks %s" % [c.stars.size(), c.ground_dots.size(),
		"ok" if c.stars.size() > 5 and c.ground_dots.is_empty() else "FAIL"])
	root.get_texture().get_image().save_png("user://selftest/stars_night.png")
	s.hour = 12
	for i in 3:
		await process_frame
	print("12:00: %d stars %s" % [c.stars.size(), "ok" if c.stars.is_empty() else "FAIL"])
	quit()
