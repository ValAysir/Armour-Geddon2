class_name GameClock
extends RefCounted
## The one game clock: turns real time into whole game frames, and says how far
## the display is between the last two frames so drawing can blend.
##
## What the original does (main loop 0xFB8): one update pass (0x1542C) per drawn
## frame, and the 3D view swaps screens through 0x1D7B2, the entry *after* the
## wait for the vertical-blank counter (0x1C65E, counted at 0x21846). So the game
## ran as fast as the Amiga could draw, and TICK_HZ is a choice, not a value
## from the game. 10 Hz is the choice because gravity (0xC0000 per frame
## squared) then comes out at 9.1 m/s2 with the map scale below.
##
## Related code, for reference:
## - menus and map screens run the world one pass per call (0x1539E) and swap
##   through 0x1D80E, which waits for the vertical blank;
## - the loop at 0x12F4A runs 0x153F0, which repeats the update pass N times
##   per drawn frame, N = word at 0x136E8 (set to 1 at 0x10658; possibly time
##   acceleration). `passes` mirrors it;
## - the vertical-blank counter 0xBF3E is real time, used only to space the
##   low-fuel warnings (0xBFC6: every 0x100 or 0x200 blanks).

const TICK_HZ := 10.0
const PERIOD := 1.0 / TICK_HZ
const UNIT_METRES := 0.0076  # one map unit (64 cells of 0x80000 units = 256 km)
const MAX_CATCH_UP := 5  # frames run in one display frame before time is dropped

var frame := 0  # game frames run so far
var passes := 1  # update passes per game frame (0x136E8)
var _acc := 0.0


## Restart the blend (after a teleport or a new vehicle).
func reset() -> void:
	_acc = 0.0


## Add real time; returns how many game frames to run now.
func advance(delta: float) -> int:
	_acc += delta
	var n := floori(_acc / PERIOD)
	if n > MAX_CATCH_UP:
		n = MAX_CATCH_UP
		_acc = 0.0
	else:
		_acc -= n * PERIOD
	frame += n * passes
	return n * passes


## 0..1: how far the display is from the previous game frame to the latest.
func blend() -> float:
	return clampf(_acc / PERIOD, 0.0, 1.0)


static func kmh(units_per_frame: float) -> float:
	return absf(units_per_frame) * TICK_HZ * UNIT_METRES * 3.6


static func metres(units: float) -> float:
	return units * UNIT_METRES
