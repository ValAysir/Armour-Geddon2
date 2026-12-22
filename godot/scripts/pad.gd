class_name Pad
## Port only: the game pad. Reads every pad Godot knows (the largest stick
## wins, a button held on any counts), with a dead zone, in the game's stick
## units (-127..127). Xbox names; Godot's SDL mapping covers the other pads.

const DEAD_ZONE := 0.2
const DEVICES := 8  # pads are polled by id, connected or not (parsed test events too)

static var _gone := {}  # devices unplugged since: their last stick and button state is ignored
static var _watching := false


## Unplugged pads may keep their last state in Input: skip them until they come back.
static func _watch() -> void:
	if _watching:
		return
	_watching = true
	Input.joy_connection_changed.connect(Pad._connection)


static func _connection(device: int, connected: bool) -> void:
	if connected:
		_gone.erase(device)
	else:
		_gone[device] = true


## A stick axis or trigger, dead-zoned and rescaled to -1..1 (0 inside the dead zone).
static func value(a: JoyAxis) -> float:
	_watch()
	var best := 0.0
	for d in DEVICES:
		if _gone.has(d):
			continue
		var v := Input.get_joy_axis(d, a)
		if absf(v) > absf(best):
			best = v
	if absf(best) < DEAD_ZONE:
		return 0.0
	return signf(best) * (absf(best) - DEAD_ZONE) / (1.0 - DEAD_ZONE)


## The axis in the game's stick units.
static func axis(a: JoyAxis) -> int:
	return clampi(roundi(value(a) * 127.0), -127, 127)


static func stick(left: bool) -> Vector2:
	if left:
		return Vector2(value(JOY_AXIS_LEFT_X), value(JOY_AXIS_LEFT_Y))
	return Vector2(value(JOY_AXIS_RIGHT_X), value(JOY_AXIS_RIGHT_Y))


static func held(b: JoyButton) -> bool:
	_watch()
	for d in DEVICES:
		if not _gone.has(d) and Input.is_joy_button_pressed(d, b):
			return true
	return false


## R2: the analogue trigger past half way, or a pad that reports it as a button.
static func fire_held() -> bool:
	return value(JOY_AXIS_TRIGGER_RIGHT) > 0.4
