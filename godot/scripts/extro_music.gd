class_name ExtroMusic
extends RefCounted
## The sound sequencer of AG2EXTRO (0x1FB6) and AG2INTRO (0x22BE: the same
## code, its period table at 0x23F2 and samples at 0x292A), a vertical blank each: four channel
## records of 0x22 bytes at 0x2582 (+$00 ticks left, +$02 on, +$03 / +$04 /
## +$05 period slide step, rate, count, +$06 volume, +$07 / +$08 / +$09 volume
## slide step, rate, count, +$0A resting, +$0C repeat count, +$0E / +$10 the
## channel's DMA and interrupt bits, +$12 period, +$14 transpose, +$16 repeat
## point, +$1A the sequence, +$1E the sample). 0x1FA8 starts a sequence.
##
## When a channel's ticks run out the slides and transpose are cleared and its
## bytes are read: 0-0x7F a note (period table 0x20EA + transpose; the sample
## restarts; then two bytes of ticks), 0xFC a rest (ticks), 0xF8 the end, 0xF4
## n the sample 0x260A + n (12 bytes: start, length in words, the repeat part's
## start and length, which the audio interrupt 0x1F30 sets once the start has
## played), 0xF0 s r a volume slide (s every r ticks, 0..0x40), 0xEC s r a
## period slide, 0xE8 v the volume, 0xE4 n repeat from here n times, 0xE0 the
## repeat's end, 0xDC the period again (ticks), 0xD8 / 0xD4 the filter, 0xD0 t
## the transpose. A resting or finished channel is silent (DMA off).
##
## Port: mixed at 22050 Hz by period (PAL clock 3546895 / period), channels 0
## and 3 left, 1 and 2 right, as on the Amiga; the filter is not modelled; a
## note starts at once rather than at the next blank.

const RATE := 22050.0
const CLOCK := 3546895.0
var periods := 0x20EA
var samples := 0x260A

class Chan:
	var on := false
	var ticks := 0
	var seq := 0
	var rest := false
	var vol := 0
	var vstep := 0
	var vrate := 0
	var vcount := 0
	var pstep := 0
	var prate := 0
	var pcount := 0
	var period := 428
	var transpose := 0
	var rep_count := 0
	var rep_at := 0
	var sample := 0
	# Playback.
	var playing := false
	var start := 0
	var length := 0
	var pos := 0.0
	var looped := false

var exe: AmigaExe
var chans: Array[Chan] = []
var player := AudioStreamPlayer.new()
var _pb: AudioStreamGeneratorPlayback


func _init(e: AmigaExe, period_table := 0x20EA, sample_table := 0x260A) -> void:
	exe = e
	periods = period_table
	samples = sample_table
	for k in 4:
		var c := Chan.new()
		c.sample = samples
		chans.append(c)
	var g := AudioStreamGenerator.new()
	g.mix_rate = RATE
	g.buffer_length = 0.25
	player.stream = g


## 0x1FA8: channel k plays the sequence at `a` from the next blank.
func start(k: int, a: int) -> void:
	var c := chans[k]
	c.seq = a
	c.ticks = 0
	c.on = true


func stop_all() -> void:
	for c in chans:
		c.on = false
		c.playing = false


func _sb(a: int) -> int:
	var v := exe.u8(a)
	return v - 256 if v >= 128 else v


## One blank.
func tick() -> void:
	for c in chans:
		if not c.on:
			c.playing = false
			continue
		c.ticks -= 1
		if c.ticks <= 0:
			c.vrate = 0
			c.prate = 0
			c.transpose = 0
			_read(c)
		if not c.on:
			c.playing = false
			continue
		if c.rest:
			c.playing = false
			continue
		if c.vrate != 0:
			c.vcount -= 1
			if c.vcount == 0:
				c.vcount = c.vrate
				c.vol = clampi(c.vol + c.vstep, 0, 0x40)
		if c.prate != 0:
			c.pcount -= 1
			if c.pcount == 0:
				c.pcount = c.prate
				c.period = (c.period + c.pstep) & 0xFFFF


func _read(c: Chan) -> void:
	var a := c.seq
	while true:
		var b := exe.u8(a)
		a += 1
		if b < 0x80:  # a note
			c.period = (exe.u16(periods + b * 2) + c.transpose) & 0xFFFF
			c.rest = false
			_restart(c)
			break
		match 256 - b:
			4:  # rest
				c.rest = true
				break
			8:  # the end
				c.on = false
				c.seq = a
				return
			12:
				c.sample = samples + exe.u8(a)
				a += 1
			16:
				c.vstep = _sb(a)
				c.vrate = exe.u8(a + 1)
				c.vcount = c.vrate
				a += 2
			20:
				c.pstep = _sb(a)
				c.prate = exe.u8(a + 1)
				c.pcount = c.prate
				a += 2
			24:
				c.vol = exe.u8(a)
				a += 1
			28:
				c.rep_count = exe.u16(a)
				a += 2
				c.rep_at = a
			32:
				c.rep_count = (c.rep_count - 1) & 0xFFFF
				if c.rep_count != 0:
					a = c.rep_at
			36:  # the period again (with the transpose), no new start
				c.period = (c.period + c.transpose) & 0xFFFF
				break
			40, 44:
				pass  # the filter (0xBFE001), not modelled
			48:
				c.transpose = _sb(a)
				a += 1
			_:
				c.on = false
				return
	c.ticks = exe.u16(a)
	c.seq = a + 2


func _restart(c: Chan) -> void:
	c.start = exe.u32(c.sample)
	c.length = exe.u16(c.sample + 4) * 2
	c.pos = 0.0
	c.looped = false


## Fills the generator from the channels as they stand.
func fill() -> void:
	if _pb == null:
		if not player.playing:
			return
		_pb = player.get_stream_playback()
	var n := _pb.get_frames_available()
	if n > 0:
		_pb.push_buffer(mix(n))


## n frames of the four channels mixed (left: 0 and 3, right: 1 and 2).
func mix(n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var l := 0.0
		var r := 0.0
		for k in 4:
			var c := chans[k]
			if not c.on or c.rest or c.length <= 0:
				continue
			var s := exe.s8(c.start + int(c.pos)) * c.vol / (128.0 * 64.0)
			c.pos += CLOCK / maxf(c.period, 100.0) / RATE
			if c.pos >= c.length:  # the interrupt's repeat part (0x1F30)
				c.pos -= c.length
				c.start = exe.u32(c.sample + 6)
				c.length = exe.u16(c.sample + 10) * 2
				if c.length <= 0 or c.pos >= c.length:
					c.pos = 0.0
			if k == 0 or k == 3:
				l += s
			else:
				r += s
		out[i] = Vector2(l, r) * 0.5
	return out
