extends SceneTree
## Test: the smoke trails (0x1F1AC from the weapons and units, FORMATS
## "Smoke"): a rocket puffs every frame of its flight (size 0x46, list
## 0x1F282), a mini rocket every fourth frame of its boost only (0x28), a
## homing missile every frame (0x64, list 0x1F27A), a cruise missile the same;
## a damaged computer aircraft going home and a damaged hover craft
## travelling every +$78 frames (0xC8, grey 0x1F232). Screenshot:
## trails.png, a rocket and a missile in flight.

var w: Node
var c: Combat


## Puffs added by `n` calls of `step`, as [frame, size, table].
func _count(step: Callable, n: int) -> Array:
	var got := []
	for f in n:
		var before := c._puff_next
		step.call()
		var k := before
		while k != c._puff_next:
			got.append([f, c.puffs[k].size, c.puffs[k].table])
			k = (k + 1) % Combat.PUFFS
	return got


func _shot(state: int, life: int, boost: int) -> Combat.Shot:
	var s := Combat.Shot.new()
	s.state = state
	s.x = 1756823
	s.y = -20000
	s.z = 2400325
	s.fwd = Vector3(0, 0, 1)
	s.speed = 500
	s.top = 1000
	s.life = life
	s.boost = boost
	return s


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("user://selftest")
	await process_frame
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_vehicle(0, 1756823, -2400325 + 8000, 0)
	c = w.combat
	c.enemy.enabled = false
	var r := _shot(Combat.S_ROCKET, 250, 20)
	var got := _count(func(): c._rocket(r, 0), 30)
	var ok := got.size() == 30 and got.all(func(p): return p[1] == 0x46 and p[2] == Combat.TRAIL_ROCKET)
	print("rocket: %d puffs in 30 frames, size %s, list %s %s" % [got.size(), "0x%X" % got[0][1] if got else "-",
		"0x%X" % got[0][2] if got else "-", "ok" if ok else "FAIL"])
	var m := _shot(Combat.S_MINI_ROCKET, 250, 20)
	got = _count(func(): c._mini_rocket(m, 0), 40)
	var frames := got.map(func(p): return p[0])
	# boost 20 counts down: 19..0 are the boost, puffs at 16, 12, 8, 4, 0.
	ok = frames == [3, 7, 11, 15, 19] and got.all(func(p): return p[1] == 0x28 and p[2] == Combat.TRAIL_ROCKET)
	print("mini rocket: puffs on frames %s of 40 (boost only, every fourth) %s" % [frames, "ok" if ok else "FAIL"])
	var t := Combat.Body.new()
	t.active = true
	t.x = 1756823
	t.y = -20000
	t.z = 2400325 + 300000
	var ms := _shot(Combat.S_MISSILE, 250, 10)
	ms.target = t
	got = _count(func(): c._missile(ms, 0), 30)
	ok = got.size() == 30 and got.all(func(p): return p[1] == 0x64 and p[2] == Combat.TRAIL_MISSILE)
	print("homing missile: %d puffs in 30 frames, size 0x%X, list 0x%X %s" % [got.size(),
		got[0][1] if got else 0, got[0][2] if got else 0, "ok" if ok else "FAIL"])
	# A damaged computer aircraft going home (state 23, +$78 = 3: every fourth frame).
	var u: Combat.Body = null
	for b in c.units:
		if not b.active:
			u = b
			break
	u.active = true
	u.destroyed = false
	u.state = 23
	u.x = 1756823
	u.y = -30000
	u.z = 2400325 + 900000
	var home := WorldMap.Structure.new()
	home.x = 1756823 + 4000000
	home.y = -30000
	home.z = 2400325 + 4000000
	u.home = home
	u.life = 2000
	u.hp = 3
	u.c90 = 0
	u.speed = 0x300
	u.speed_max = 0x400
	got = _count(func(): c.enemy._s23(u), 16)
	frames = got.map(func(p): return p[0])
	ok = frames == [0, 4, 8, 12] and got.all(func(p): return p[1] == 0xC8 and p[2] == Combat.SMOKE_GREY)
	print("damaged aircraft going home (+$78 = 3): puffs on frames %s %s" % [frames, "ok" if ok else "FAIL"])
	u.hp = 9  # undamaged: no smoke
	got = _count(func(): c.enemy._s23(u), 16)
	print("undamaged aircraft going home: %d puffs %s" % [got.size(), "ok" if got.is_empty() else "FAIL"])
	u.active = false
	# A picture: a rocket and a missile in flight, seen from the side, after
	# some world passes have moved the puffs.
	var vx: int = w.vehicle.x
	var vz: int = w.vehicle.z
	var s1 := _shot(Combat.S_ROCKET, 250, 20)
	s1.x = vx - 2500
	s1.y = -1800
	s1.z = vz + 3000
	var s2 := _shot(Combat.S_MISSILE, 250, 10)
	s2.x = vx + 2500
	s2.y = -1800
	s2.z = vz + 3000
	t.x = vx + 2500
	t.y = -1800
	t.z = vz + 300000
	s2.target = t
	w.views.kind = Views.EXTERNAL_1
	for f in 12:
		c._rocket(s1, 0)
		c._missile(s2, 0)
		c.puff_pass()
		await process_frame
	root.get_texture().get_image().save_png("user://selftest/trails.png")
	quit()
