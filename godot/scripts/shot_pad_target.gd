extends SceneTree
## Test (port only): the pad's L2 in the cockpit: the next enemy on screen and
## within weapon reach, nearest first, wrapping; nothing with only one; the
## pick stays picked. Set up as shot_lock.gd: a fighter with missiles and
## enemy aircraft held ahead (one past the missiles' reach).

var w: Node
var period := 0.0
var held := {}


func _step(n: int) -> void:
	for i in n:
		var a: Aircraft = w.plane
		var p: Combat.Body = w.combat.player
		for u in held:
			var o: Vector3i = held[u]
			var at := Vector3(a.x, a.y, a.z) + p.right * o.x + p.down * o.y + p.fwd * o.z
			u.x = int(at.x)
			u.y = int(at.y)
			u.z = int(at.z)
			u.life = 1000
		w._update_panel(0)
		w._fly(period)


func _check(what: String, good: bool) -> void:
	print("%s %s" % [what, "ok" if good else "FAIL"])


func _init() -> void:
	await process_frame
	w = load("res://world_viewer.tscn").instantiate()
	root.add_child(w)
	await process_frame
	w._toggle_drive()
	w._new_plane(6, 3000000, 1000000, 0)
	w.combat.enemy.enabled = false
	var a: Aircraft = w.plane
	a.on_ground = false
	a.y = -40000
	a.engine = true
	a.throttle = a.throttle_max
	var p: Combat.Body = w.combat.player
	p.slots = [[12, Combat.W.MISSILE, 4, Combat.DESIGNS + 12 * Combat.DESIGN_SIZE + 0x1A, 0]]
	p.sel = 0
	w.views.kind = Views.COCKPIT
	period = w.clock.PERIOD / w.clock.passes
	w.set_process(false)
	w.clock.reset()
	_step(2)
	var units: Array = []
	for b in w.combat.units:
		if not b.active and units.size() < 3:
			units.append(b)
	# Near the centre but further, off the centre but nearer, and one past reach.
	var offs := [Vector3i(500, 0, 26000), Vector3i(9000, -1000, 21000), Vector3i(-15000, 2000, 100000)]
	for i in 3:
		var u: Combat.Body = units[i]
		u.active = true
		u.destroyed = false
		u.state = 23
		u.ammo = 0
		u.hp = 1000
		u.size = 0x800
		u.home = w.map.structures[0]
		held[u] = offs[i]
	_step(1)
	var c: Cockpit = w.cockpit
	_check("start: the auto pick is the centre one", c.target == units[0])
	w._pad_next_target()
	_step(1)
	_check("L2: the other one in reach (nearer)", c.target == units[1])
	_step(5)
	_check("... and it stays picked", c.target == units[1])
	w._pad_next_target()
	_step(1)
	_check("L2 again: wraps round, skipping the one past reach", c.target == units[0])
	held[units[1]] = Vector3i(0, 0, -80000)  # behind us: one left in reach
	_step(2)
	var t = c.target
	w._pad_next_target()
	_step(1)
	_check("L2 with one in reach: no change", c.target == t and t == units[0])
	quit()
