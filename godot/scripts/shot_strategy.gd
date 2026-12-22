extends SceneTree
## Test: the strategy model (sites, manufacturing, research, missions, clock,
## rocket race). Prints its checks; no screenshots.

var exe := AmigaExe.new()
var map := WorldMap.new()


func _init() -> void:
	if not exe.load_file(GameFiles.path("AG2.EXE")):
		print("no AG2.EXE")
		quit()
		return
	var shapes := Shapes.load_all(exe)
	map.launch_pick = 3
	map.load_map(exe, shapes, GameFiles.bytes("themap.68k"))
	var s := Strategy.new(exe, map)
	print("structures ", map.structures.size(), "  factories ", s.factories.size(), "  mines ", s.mines.size())
	var ls := map.launch_site
	print("launch site kind ", ls.kind, " cls ", ls.cls, " at ", ls.x >> 10, ",", ls.z >> 10,
		"  mission 21 target count ", s.targets[21], "  coords ", s.missions[21].x, ",", s.missions[21].z)
	var known_f := 0
	var known_m := 0
	for f in s.factories:
		known_f += 1 if f.site.known else 0
	for m in s.mines:
		known_m += 1 if m.site.known else 0
	print("known factories ", known_f, "  known mines ", known_m)
	print("enemy rate ", s.rate_enemy, "  ours ", s.rate_ours, "  rocket ", s.rocket_ours >> 16, "%")
	var t := ""
	for n in Strategy.MISSION_COUNT:
		if s.targets[n] > 0 and n > 0:
			t += "%d:%d " % [n, s.targets[n]]
	print("targets per mission ", t)
	print("available ", s.available, "  clock ", s.clock_text(), "  daylight ", s.daylight)
	for it in s.items:
		var st: Strategy.Stage = it.stages[0]
		print("  %2d %-13s stock %3d dev %2d res %2d left %5d  stage1 mult %d recipe %s pack %d" % [
			it.index, it.name, it.stock, it.developed, it.researching, it.remaining, st.mult,
			str(st.recipe), st.pack])
	# Our factory 0 and our mine 0.
	var f := s.factories[0]
	var m := s.mines[0]
	print("factory 0 cls ", f.site.cls, "  mine 0 cls ", m.site.cls, "  stocks ", m.stock)
	print("link: ", s.link_mine(m, f), "  chains ", f.chains, "  structonium on chain ", s.chain_stock(f, 3))
	s.set_order(f, 0, 0, 2)  # two heavy tanks
	var stock0 := s.items[0].stock
	var passes := 0
	var first := -1
	while s.items[0].stock < stock0 + 2 and passes < 200000:
		s.world_pass()
		passes += 1
		if first < 0 and s.items[0].stock > stock0:
			first = passes
	print("heavy tanks: first after %d passes, second after %d; stock %d, queue %s, mine %s, starved %s" % [
		first, passes, s.items[0].stock, str(f.queue), str(m.stock), f.starved])
	# A material the mine lacks: the bomber needs 2 x 20 x 50 = ... electinium.
	s.set_order(f, 0, 5, 1)
	for i in 32 * 60:
		s.world_pass()
	print("bomber order after 60 visits: progress %d%%, needs %s, starved %s, petrox chain %d" % [
		s.progress(f), str(f.needs), f.starved, s.chain_stock(f, 1)])
	# Research: light tank stage 2 with all 10 scientists.
	var lt := s.items[1]
	s.assign_scientists(1, 99)
	print("scientists on light tank ", lt.scientists, "  free ", s.scientists, "  left ", lt.remaining)
	passes = 0
	var dev := lt.developed
	while lt.developed == dev and passes < 100000:
		s.world_pass()
		passes += 1
	print("light tank stage %d developed after %d passes (expected %d); now researching %d, left %d" % [
		lt.developed + 1, passes, ceili(2160 / 10.0) * 23, lt.researching + 1, lt.remaining])
	# Recycling.
	var before := s.recycle_mine.stock.duplicate()
	print("recycle a heavy tank: ", s.recycle(0), "  mine ", before, " -> ", s.recycle_mine.stock)
	# Missions: the first one is 16, capture the complex north of base Alpha.
	var page := s.mission_page(0)
	print("mission page texts ", page.size(), "  header ", page[0].get_string_from_ascii().c_escape())
	var target: WorldMap.Structure = null
	for st in map.structures:
		if st.mission == 16:
			target = st
	print("mission 16 target kind ", target.kind, " cls ", target.cls, " cell ", target.cell)
	var enemy_in_cell := 0
	for st in map.structures:
		if st.cell == target.cell and st.cls >= 16 and st.cls <= 31:
			enemy_in_cell += 1
	s.capture_complex(target)
	known_f = 0
	known_m = 0
	for ff in s.factories:
		known_f += 1 if ff.site.known else 0
	for mm in s.mines:
		known_m += 1 if mm.site.known else 0
	print("captured %d enemy structures; completed 16: %s; available %s; known factories %d mines %d; rates %d / %d; messages %s" % [
		enemy_in_cell, s.is_completed(16), str(s.available), known_f, known_m, s.rate_ours,
		s.rate_enemy, str(s.messages)])
	# A destroy mission: 11 has 22 targets.
	var n := 0
	for st in map.structures:
		if st.mission == 11 and n < 21:
			st.dead = true
			s.structure_destroyed(st)
			n += 1
	print("mission 11 after 21 kills: left ", s.targets[11], " last message ", s.messages[-1])
	# Clock: one hour of vertical blanks, then the dusk.
	for i in 60:
		s.vblank(75)
		s.world_pass()
	print("clock after 60 x 75 blanks: ", s.clock_text(), "  daylight ", s.daylight)
	s.hour = 20
	s.minute = 59
	s.minute_due = true
	s.world_pass()
	print("21:00 -> daylight ", s.daylight)
	# Rocket race: passes until the enemy wins.
	passes = 0
	while s.outcome == 0 and passes < 3000000:
		s._rocket()
		passes += 1
	print("enemy rocket at 100%% after %d passes (rate %d); outcome %d" % [passes, s.rate_enemy, s.outcome])
	_in_world(shapes)
	quit()


## Capturing in the 3D world: a Seeker parked inside the mission 16 complex
## (class 29 trigger), then inside an enemy mine's area (class 21), then
## destroying our own factory.
func _in_world(shapes: Array[Shapes.Shape]) -> void:
	var m2 := WorldMap.new()
	m2.load_map(exe, shapes, GameFiles.bytes("themap.68k"))
	var s := Strategy.new(exe, m2)
	var c := Combat.new(exe, m2, shapes)
	c.use_strategy(s)
	c.enemy.enabled = false
	c.new_player(1)
	var complex: WorldMap.Structure = m2.structures.filter(func(st): return st.mission == 16)[0]
	var frames := _park(c, complex, 0)
	print("in world: complex captured after %d frames: cls %d, mission 16 done %s, events %s" % [
		frames, complex.cls, s.is_completed(16), str(c.events)])
	var mine := s.mines[2].site
	frames = _park(c, mine, -0x600)
	print("mine 2 from 0x600 up after %d frames: cls %d" % [frames, mine.cls])
	frames = _park(c, mine, -0x400)
	print("mine 2 from 0x400 up after %d frames: cls %d, class counts mines %d/%d" % [
		frames, mine.cls, s.class_count[5], s.class_count[21]])
	var f := s.factories[0]
	s.link_mine(s.mines[0], f)
	c._hurt_structure(f.site, 1000)
	print("our factory destroyed: dead %s, chains %s, mine 0 factory %d, class 4 count %d" % [
		f.site.dead, f.chains, s.mines[0].factory, s.class_count[4]])
	var t0 := s.minute
	for i in 10 * 60:
		c.tick(false, false)
	print("60 s of 10 Hz frames (40 game minutes): clock %s, was minute %d" % [s.clock_text(), t0])


func _park(c: Combat, st: WorldMap.Structure, y: int) -> int:
	c.player.x = (st.box[0] + st.box[1]) / 2
	c.player.z = (st.box[2] + st.box[3]) / 2
	c.player.y = y
	var cls := st.cls
	for i in 300:
		c.tick(false, false)
		if st.cls != cls:
			return i + 1
	return -1
