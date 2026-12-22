extends SceneTree
## Test: the sound. The samples come from AG2.EXE (descriptor sizes); the
## speech lists render; the four loudest objects of a frame get the channels
## (by 0x658C - distance >> 0x6549); a tank's engine pitch follows its speed and
## goes quiet with the engine off; a shell going away drops in pitch (Doppler);
## speech: fuel low, the lock, firing with nothing left.

func _init() -> void:
	Game.ensure()
	Game.started = true
	var exe: AmigaExe = Game.exe
	var snd := Sound.new(exe)
	root.add_child(snd)
	await process_frame
	# Samples and speech.
	var sizes := {}
	for st in [0, 2, 4, 7, 9, 47, 59]:
		var desc := exe.u32(Sound.DESCRIPTORS + st * 4)
		var w := snd._stream(desc)
		sizes[st] = "0x%x: %d bytes, base period %d" % [exe.u32(desc), w.data.size(), exe.u16(desc + 8)]
	print("object samples by state: %s" % str(sizes))
	for code in [-7, -8, -9, -10]:
		var w := snd._speech_stream(code)
		print("speech %d: %.2f s" % [code, (w.data.size() / 2.0) / Sound.SPEECH_RATE if w else -1.0])
	# A frame of objects: our tank at the camera, a computer tank near, one far,
	# two shells, an explosion; four channels.
	var me := Combat.Body.new()
	var near := Combat.Body.new()
	var far := Combat.Body.new()
	var shell1 := Combat.Shot.new()
	var shell2 := Combat.Shot.new()
	var boom := Combat.Shot.new()
	var cam := Vector3i(0, -300, 0)
	var src := [
		[me, 1, 0, -300, 0, 0, 200, true],
		[near, 3, 3000, -300, 0, 50, 50, true],
		[far, 3, 40000, -300, 0, 50, 50, true],
		[shell1, Combat.S_SHELL, 500, -400, 2000, 900, 0, true],
		[shell2, Combat.S_SHELL, 9000, -400, 9000, 900, 0, true],
		[boom, Combat.S_BOOM_ROCKET, 1500, -300, 1500, 0, 0, true],
	]
	snd.frame(src, cam)
	var names := {me: "our tank", near: "their tank near", far: "their tank far", shell1: "shell near",
		shell2: "shell far", boom: "explosion"}
	var on := []
	for c in snd.channels:
		on.append("%s vol %d per %d" % [names.get(c.key, "-"), c.volume, c.period])
	print("channels: %s" % ", ".join(on))
	# Our tank's engine: faster, higher; off, silent.
	var pers := []
	for sp in [0, 200, 400, 600]:
		src[0][6] = sp
		for i in 12:
			snd.frame(src, cam)
		var c0: Sound.Channel = snd.channels.filter(func(c): return c.key == me)[0]
		pers.append("speed %d: period %d" % [sp, c0.period])
	src[0][7] = false
	for i in 12:
		snd.frame(src, cam)
	var c1: Sound.Channel = snd.channels.filter(func(c): return c.key == me)[0]
	print("our engine: %s; engine off: volume %d" % [", ".join(pers), c1.volume])
	src[0][7] = true
	# Doppler: a shell on its own, close, then flying away.
	var one := [[shell1, Combat.S_SHELL, 0, -300, 600, 900, 0, true]]
	for i in 6:
		snd.frame(one, cam)
	var ps := []
	for i in 8:
		one[0][4] += 400
		snd.frame(one, cam)
		var cs := snd.channels.filter(func(c): return c.key == shell1)
		ps.append(cs[0].period if not cs.is_empty() else -1)
	print("a shell going away, period by frame: %s (base %d)" % [str(ps), exe.u16(exe.u32(Sound.DESCRIPTORS + Combat.S_SHELL * 4) + 8)])
	# Speech in the game.
	Game.strategy.items[1].stock = maxi(Game.strategy.items[1].stock, 1)
	Game.strategy.items[1].stock -= 1
	Game.strategy.place_vehicle(Game.strategy.slots[0], 1)
	Game.strategy.slots[0].load[0] = [15, 1, 0]
	Game.strategy.launch(Game.strategy.slots[0], 0)
	Game.strategy.ride_up_all()  # off the lift
	Game.launch_slot = 0
	change_scene_to_file("res://world_viewer.tscn")
	for i in 4:
		await process_frame
	var w: Node = current_scene
	w.set_process(false)
	Game.combat.enemy.enabled = false
	# Nothing left to fire.
	Game.combat.player.sel = 0
	Game.combat.player.slots[0][2] = 0  # the last shell gone
	Game.combat._player_fire()
	var a1: int = w.sound.speech_a
	# Fuel low (the lower code takes the slot).
	w.fuel.fuel = 400
	w.fuel.warn_clock = 0x200
	for i in 3:
		w._drive(0.1)
	var a2: int = w.sound.speech_a
	# The lock coming on.
	w.sound.speech_a = 0
	w.cockpit.locked = true
	w._sound_frame()
	var a3: int = w.sound.speech_a
	print("speech asked for: nothing to fire %d, then fuel low %d, the lock %d" % [a1, a2, a3])
	w._sound_frame()
	print("the speech starts on its own channel: %s" % str(w.sound._speech_players[0].stream != null))
	quit()
