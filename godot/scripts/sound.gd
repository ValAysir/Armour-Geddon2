class_name Sound
extends Node
## The game's sound (0x668A, once a drawn frame, and the requests made while
## the objects are drawn, 0x64C8 / 0x64DE -> 0x64EA). The samples are read
## from the user's AG2.EXE (its chip data) at run time.
##
## Objects: as each object is drawn it asks for its sound when it is within
## reach (0x64EA): volume = 0x658C[state] - (the largest of |dx|, |dy|, |dz| to
## the camera >> 0x6549[state]) (a shift of -1: silent); the four loudest of a
## frame are kept, sorted (0x65CE). The four channels (records at 0x70A4,
## 0x28 bytes) keep an object that is still asking, give a free one to a new
## one and fall silent otherwise (0x6714..0x67A4). A state's sample is its
## descriptor (0x6BB2[state]: the address, a Doppler shift (-1: none), the
## length in words, the period, then the loop: the whole sample again), and
## its handler (0x688C[state]) sets the wanted period each frame: ground
## vehicles (0x71FC) and rotorcraft (0x71E0) base - |+$C2| / 4 with the engine
## on, silent with it off; jets (0x719E) base + (-|+$28| / 8 - +$C2) / 2 with
## the engine on, base - |+$28| / 16 gliding, silent standing; everything
## else (0x7144) the base. Then (0x7144) the change in distance << the
## Doppler shift is added, the period moves a quarter of the way there (at
## least 1) and the volume half of the way (at least 1). A new channel starts
## at its wanted period and volume (0x718A).
##
## Speech (0x6EB4..0x6EEA): codes -6..-10 go to slot A (0x666A), -11..-13 to
## slot B (0x667A), the lower code winning (-7 only when the slot is free);
## a pending one takes a channel of its own (0x66A8). Its list (0x69D6[-code])
## is played by the audio interrupt (0x6EFA): [repeats, address, length] for a
## block, then for each pass of it [period, volume], and a new block when the
## repeats run out; a negative period ends it, 0 stops it. The port renders
## each list once into a sound. Codes in use: -7 the missile lock (0x1CE82),
## -8 fire with nothing left (0x1AAEA / 0x1AB4C), -9 fuel low (0xBFE2), -10 out
## of fuel (0xC01A); -6 and -11..-13 have no caller.
##
## The Amiga's channels 0 and 3 are on the left, 1 and 2 on the right.

const CLOCK := 3546895.0  # PAL Paula clock
const SHIFTS := 0x6549
const VOLUMES := 0x658C
const DESCRIPTORS := 0x6BB2
const SPEECH := 0x69D6
const REF_PERIOD := 500.0  # the streams' rate is CLOCK / REF_PERIOD
const SPEECH_RATE := 22050
const PAN := [-1.0, 1.0, 1.0, -1.0]

class Channel:
	var player: AudioStreamPlayer
	var key = null  # the object it plays for (0x70A4 +$00)
	var desc := 0  # its descriptor
	var period := 0  # +$0E as it is
	var volume := 0  # +$0B as it is
	var last_dist := 0  # +$04
	var busy := false

var channels: Array[Channel] = []
var speech_a := 0  # 0x666A: pending code, 0 none
var speech_b := 0  # 0x667A
var enabled := true  # 0x662C
var _exe: AmigaExe
var _streams := {}  # sample address -> AudioStreamWAV
var _speech := {}  # code -> rendered AudioStreamWAV
var _speech_players: Array[AudioStreamPlayer] = []


func _init(exe: AmigaExe) -> void:
	_exe = exe


func _ready() -> void:
	var buses := []
	for side in ["PaulaLeft", "PaulaRight"]:
		var i := AudioServer.get_bus_index(side)
		if i < 0:
			AudioServer.add_bus()
			i = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, side)
			AudioServer.set_bus_send(i, "Master")
			var pan := AudioEffectPanner.new()
			pan.pan = -1.0 if side == "PaulaLeft" else 1.0
			AudioServer.add_bus_effect(i, pan)
		buses.append(side)
	for k in 4:
		var c := Channel.new()
		c.player = AudioStreamPlayer.new()
		c.player.bus = buses[0] if PAN[k] < 0 else buses[1]
		add_child(c.player)
		channels.append(c)
	for k in 2:
		var p := AudioStreamPlayer.new()
		p.bus = buses[0] if PAN[3 - k] < 0 else buses[1]  # slot A on channel 3, B on channel 2
		add_child(p)
		_speech_players.append(p)


## A speech code (0x6EB4..0x6EEA) asks for its slot.
func say(code: int) -> void:
	if code >= -10:
		if code == -7:
			if speech_a == 0:  # 0x6EBA: only into a free slot
				speech_a = code
		elif speech_a == 0 or code < speech_a:
			speech_a = code
	elif speech_b == 0 or code < speech_b:
		speech_b = code


## One drawn frame (0x668A). `sources`: [key, state, x, y, z, speed +$28,
## engine output +$C2, engine on] for every object drawn; `cam` the camera's
## position (game units).
func frame(sources: Array, cam: Vector3i) -> void:
	# Speech first: a pending code takes a channel of its own.
	var free_channels := 4
	for k in 2:
		var code := speech_a if k == 0 else speech_b
		if code == 0:
			continue
		if k == 0:
			speech_a = 0
		else:
			speech_b = 0
		var p := _speech_players[k]
		p.stream = _speech_stream(code)
		if p.stream != null and enabled:
			p.play()
	for p in _speech_players:
		if p.playing:
			free_channels -= 1
	# The loudest requests of the frame.
	var req := []
	if enabled:
		for s in sources:
			var st: int = s[1]
			if st < 0 or st >= 0x40:
				continue
			var shift := _exe.u8(SHIFTS + st)
			if shift >= 0x80:
				continue
			var d: int = maxi(absi(s[2] - cam.x), maxi(absi(s[3] - cam.y), absi(s[4] - cam.z)))
			var dist := d >> shift
			var vol := _exe.u8(VOLUMES + st) - dist
			if vol > 0:
				req.append([vol, s, dist])
	req.sort_custom(func(a, b): return a[0] > b[0])
	req = req.slice(0, free_channels)
	# Channels still playing for an object that asks again keep it.
	for c in channels:
		c.busy = false
	var waiting := []
	for r in req:
		var kept := false
		for c in channels:
			if c.key != null and c.key == r[1][0] and not c.busy:
				c.busy = true
				_update(c, r, false)
				kept = true
				break
		if not kept:
			waiting.append(r)
	for r in waiting:
		for c in channels:
			if not c.busy:
				c.busy = true
				_update(c, r, true)
				break
	for c in channels:
		if not c.busy and c.key != null:
			c.key = null
			c.player.stop()


## 0x6838 (a new one) / 0x67C0 (the same one), then the state's handler.
func _update(c: Channel, r: Array, new: bool) -> void:
	var s: Array = r[1]
	var st: int = s[1]
	var desc := _exe.u32(DESCRIPTORS + st * 4)
	var base := _exe.u16(desc + 8)
	var doppler := _exe.s16(desc + 4)
	var want_vol: int = mini(r[0], 64)
	var want := base
	var speed_28: int = s[5]
	var speed_c2: int = s[6]
	var engine: bool = s[7]
	if st <= 4 or st == 9 or st == 10:  # 0x71FC, 0x71E0
		if engine:
			want = base + (-absi(speed_c2) >> 2)
		else:
			want_vol = 0
	elif st == 7 or st == 8:  # 0x719E
		if engine:
			want = base + (((-absi(speed_28)) >> 3) - speed_c2 >> 1)
		elif speed_28 != 0:
			want = base + (-absi(speed_28) >> 4)
		else:
			want_vol = 0
	if new or c.key != s[0] or c.desc != desc:
		c.key = s[0]
		c.desc = desc
		c.period = want
		c.volume = want_vol
		c.last_dist = r[2]
		c.player.stream = _stream(desc)
		c.player.play()
	else:
		if doppler >= 0:
			want += (r[2] - c.last_dist) << doppler
			c.last_dist = r[2]
		var dp := want - c.period
		if dp != 0:
			var step := dp >> 2
			c.period += step if step != 0 else 1
		var dv := want_vol - c.volume
		if dv != 0:
			var stepv := dv >> 1
			c.volume += stepv if stepv != 0 else 1
	c.player.pitch_scale = clampf(REF_PERIOD / maxf(c.period, 60.0), 0.05, 16.0)
	c.player.volume_db = linear_to_db(clampf(c.volume / 64.0, 0.0, 1.0)) if c.volume > 0 else -80.0


## The looping sample of a descriptor, at CLOCK / REF_PERIOD.
func _stream(desc: int) -> AudioStreamWAV:
	var addr := _exe.u32(desc)
	if _streams.has(addr):
		return _streams[addr]
	var n := _exe.u16(desc + 6) * 2
	var data := PackedByteArray()
	data.resize(n)
	for i in n:
		data[i] = _exe.u8(addr + i)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_8_BITS
	w.data = data
	w.mix_rate = int(CLOCK / REF_PERIOD)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	_streams[addr] = w
	return w


## A speech list played through as the audio interrupt (0x6EFA) would.
func _speech_stream(code: int) -> AudioStreamWAV:
	if _speech.has(code):
		return _speech[code]
	var a := _exe.u32(SPEECH + (-code) * 4)
	if a <= 0 or a >= 0x300000:
		return null
	var out := PackedFloat32Array()
	var repeats := _exe.u16(a)
	var lc := _exe.u32(a + 2)
	var ln := _exe.u16(a + 6)
	a += 8
	var guard := 0
	while guard < 4000:
		guard += 1
		var per := _exe.s16(a)
		if per <= 0:
			break
		var vol := _exe.u16(a + 2)
		a += 4
		# This pass of the block at this period and volume.
		var rate := CLOCK / per
		var step := rate / SPEECH_RATE
		var pos := 0.0
		var n := ln * 2
		while pos < n:
			var v := float(_exe.s8(lc + int(pos))) / 128.0
			out.append(v * minf(vol, 64) / 64.0)
			pos += step
		repeats -= 1
		if repeats <= 0:
			repeats = _exe.u16(a)
			lc = _exe.u32(a + 2)
			ln = _exe.u16(a + 6)
			a += 8
	var data := PackedByteArray()
	data.resize(out.size() * 2)
	for i in out.size():
		data.encode_s16(i * 2, int(clampf(out[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SPEECH_RATE
	w.data = data
	_speech[code] = w
	return w
