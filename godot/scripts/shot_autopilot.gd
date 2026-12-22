extends SceneTree
## Test helper: gets each aircraft airborne, then sets a waypoint behind it and
## to the right and lets the steer-to-target mode fly there and circle.

const X0 := 3000000
const Z0 := 1000000


func _init() -> void:
	var scene: Node = load("res://world_viewer.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene._toggle_drive()
	var c := GameClock.new()
	c.advance(0.25)
	print("clock: 0.25 s -> frame ", c.frame, ", blend ", snappedf(c.blend(), 0.01),
		"; 3 s at once -> ", c.advance(3.0), " frames (catch-up cap)")
	for design in [6, 5, 7, 8]:
		scene._new_plane(design, X0, Z0, 0)
		var p: Aircraft = scene.plane
		_take_off(p)
		if p.crashed != "" or p.on_ground:
			print(Aircraft.NAMES[design], ": did not get airborne ", p.crashed)
			continue
		# Waypoint 6 km behind and 4 km to the right (the aircraft faces +z; right is +x).
		var tx := p.x + 520000
		var tz := p.z - 790000
		p.set_target(tx, tz)
		var start := _dist(p, tx, tz)
		var arrived := -1
		var low := p.y
		var high := p.y
		var circle := 0
		for i in 4000:
			p.tick(0, 0, 0, 0)
			if p.crashed != "":
				break
			if arrived < 0 and p.target < 0:
				arrived = i
			elif arrived >= 0:
				circle = maxi(circle, _dist(p, tx, tz))
				low = maxi(low, p.y)
				high = mini(high, p.y)
			if arrived >= 0 and i > arrived + 1500:
				break
		print("%s: start %d m away at %d m; %s; after arrival stayed within %d m, height %d..%d m (cruise %d m)%s" % [
			Aircraft.NAMES[design], GameClock.metres(start), GameClock.metres(-p.cruise_y),
			("arrived after %d frames (%d s)" % [arrived, arrived / GameClock.TICK_HZ]) if arrived >= 0 else "never arrived",
			GameClock.metres(circle), GameClock.metres(-low), GameClock.metres(-high),
			GameClock.metres(-p.cruise_y), (" CRASHED: " + p.crashed) if p.crashed != "" else ""])
	quit()


static func _dist(p: Aircraft, tx: int, tz: int) -> int:
	return maxi(absi(tx - p.x), absi(tz - p.z))


func _take_off(p: Aircraft) -> void:
	match p.design:
		6, 5:
			var rotate := 700 if p.design == 6 else 1000
			for i in 500:
				p.tick(0, 40 if p.forward_speed > rotate and p.on_ground else 0, 0, 127)
		7:
			for i in 60:
				p.tick(0, 0, 0, 127)
			for i in 2:
				p.tick(0, -127, 0, 0)
		8:
			for i in 200:
				p.tick(0, 0, 0, 127)
			for i in 30:
				p.tick(0, 127, 0, 127)
			for i in 100:
				p.tick(0, 0, 0, 127)
