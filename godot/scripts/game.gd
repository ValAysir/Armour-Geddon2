class_name Game
extends RefCounted
## The running game, shared by the screens (static, so it survives scene
## changes and works in test scripts): the program
## image, shapes, map and strategy state, and a vehicle waiting to be launched
## or taken over in the 3D view.

static var exe: AmigaExe
static var shapes: Array[Shapes.Shape] = []
static var map: WorldMap
static var strategy: Strategy
## The 3D world's records 0-53 (the vehicles, the computer's units, the
## shots): they live on across the screens, as the game's do.
static var combat: Combat
static var error := ""
## Set by the hangar: the vehicle slot to take into the 3D view (-1 = none).
static var launch_slot := -1
## Which screen the 3D view's Esc (OPS) or M (tactical map) asks for.
const SCREEN_NONE := 0
const SCREEN_OPS := 1
const SCREEN_TACT := 2
const SCREEN_HANGAR := 3  # port: the pad's Select
static var screen := SCREEN_NONE
## Port: the slot the hangar opens on for SCREEN_HANGAR (-1: its own choice).
static var hangar_slot := -1
## The slot the 3D view was driving when it went to the screens (-1 = none,
## or a test vehicle): Tab on the screens goes back into it.
static var last_slot := -1
## The game has been started from the OPS screen (1 PLAYER); before that OPS
## is the start menu (0xCCE2 set in the game).
static var started := false
## 0x4A9E: the page of the MISSIONS screen, kept between the screens (port):
## its mission is the one the maps and the HUD point out (Strategy.current_mission).
static var mission_page := 0
## The tower watch (0x136EC) is asked for: the 3D view opens on the current
## base's control tower with nobody driven.
static var watch := false
## The cockpit's two message channels (0x4C44 / 0x4C42 the vehicle's, 0x4D28 /
## 0x4D26 the game's): `on_message(channel, bytes, frames)` is set by the 3D
## view; the texts are the game's own (0x4C4F..0x4E49), with their indents.
static var on_message := Callable()


## A game text at `addr` (to its 0; number codes keep their argument bytes)
## for channel `ch` for `frames` game frames, with bytes patched in
## (offset -> byte), as the game patches its texts before showing them.
static func message(ch: int, addr: int, frames: int, patch := {}) -> void:
	if exe == null:
		return
	var b := PackedByteArray()
	var a := addr
	while true:
		var c := exe.u8(a)
		if c == 0:
			break
		var n := 5 if c == 0x1B or c == 0x1D else (3 if c == 0x1C else (2 if c == 0x0D or c == 0x1E else 1))
		for i in n:
			b.append(exe.u8(a + i))
		a += n
	for k in patch:
		if k < b.size():
			b[k] = patch[k]
	message_bytes(ch, b, frames)


static func message_bytes(ch: int, b: PackedByteArray, frames: int) -> void:
	if not Net.event("msg", [ch, b, frames]):
		return  # port, two players: it was for the partner
	if on_message.is_valid():
		on_message.call(ch, b, frames)
## Difficulty words 0xE74C..0xE752 (launch, fire, charge rates, damage level),
## the lowest the sliders may go (0xE754) and the testers' mode (0xE75E).
static var difficulty := PackedInt32Array([20, 20, 40, 30])
static var difficulty_floor := 30
static var testers := false


## Loads everything once; false (and `error`) when the original files are missing.
static func ensure() -> bool:
	if strategy != null:
		return true
	if GameFiles.dir() == "":
		error = "original game files not found"
		return false
	exe = AmigaExe.new()
	if not exe.load_file(GameFiles.path("AG2.EXE")):
		error = "AG2.EXE: " + exe.error
		return false
	shapes = Shapes.load_all(exe)
	new_map(randi() % 4)  # 0x21FC8 picks one of the four launch sites at random
	if map.error != "":
		error = "themap.68k: " + map.error
		return false
	strategy = Strategy.new(exe, map)
	_new_combat()
	return true


static func _new_combat() -> void:
	combat = Combat.new(exe, map, shapes)
	combat.auto_lock = false  # the cockpit's T picks the target
	combat.use_strategy(strategy)
	combat.set_difficulty(difficulty)


## One world pass (0x1CF50), wherever the game is: the vehicles nobody drives
## move (0x1CF88; `driven` has been moved by the 3D view), the records follow
## them, the directors, units, shots, fire button, triggers and hits (Combat),
## the strategy part, and the wrecks of the vehicles nobody drives. The
## caller counts the clock (Strategy.vblank).
## Port, two players (Net): the guest takes the host's pass instead of
## running one; the host puts the partner's vehicle in before it.
static func world_pass(driven := -1, fire := false, decoy := false, press := false) -> void:
	if Net.guest():
		Net.guest_pass(driven, fire, decoy, press)
		return
	Net.before_pass()
	if driven < 0 and combat.players.has(combat.player):
		combat.release()
	strategy.slot_pass(shapes, driven)
	combat.sync_slots(driven)
	combat.tick(fire, decoy, press)
	combat.repair_pass()  # 0x1CF76 -> 0x178D6
	strategy.world_pass()
	combat.slot_wrecks(driven)
	combat.puff_pass()  # 0x1D070 -> 0x1D212, after the records
	Net.after_pass()


## A rocket has reached 100 %: the game is over (0x4450 handed to the
## loader); the screens go to the card (game_over.tscn).
static func ended() -> bool:
	return strategy != null and strategy.outcome != 0


static func new_map(launch_pick: int) -> void:
	map = WorldMap.new()
	map.launch_pick = launch_pick
	map.load_map(exe, shapes, GameFiles.bytes("themap.68k"))


## Port: the quick save (Ctrl+S / Ctrl+L, the pad's L1 menu), a file of its
## own beside the eight slots: the game as Strategy.save_state has it, and the
## slot being driven when it was made (-1: none), so a quick load puts you
## back in that vehicle.
const QUICK_FILE := "user://saves/QUICK"  # beside Strategy.SAVE_DIR's slots
const QUICK_CONFIRM_MS := 3000  # a quick load is asked twice within this


static func quick_save(driving: int) -> bool:
	if strategy == null or not started or ended():
		return false
	DirAccess.make_dir_recursive_absolute(Strategy.SAVE_DIR)
	if Net.partner_slot >= 0:
		combat.sync_load(Net.partner_slot)
	var d := strategy.save_state()
	d["driving"] = driving
	var f := FileAccess.open(QUICK_FILE, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(d)
	f.close()
	return true


static func quick_exists() -> bool:
	return FileAccess.file_exists(QUICK_FILE)


## The quick save loaded into the game: the slot to drive (-1: none, go to
## the screens), or -2 when there is none or it cannot be read.
static func quick_load() -> int:
	var f := FileAccess.open(QUICK_FILE, FileAccess.READ)
	if f == null:
		return -2
	var d = f.get_var()
	if not d is Dictionary or not load_game(d):
		return -2
	started = true
	var k: int = d.get("driving", -1)
	if k >= 0 and (k >= strategy.slots.size() or strategy.slots[k].design < 0 or not strategy.slots[k].deployed):
		k = -1
	return k


## Starts over from a save (see Strategy.save_state).
static func load_game(d: Dictionary) -> bool:
	if d.get("launch_pick", 0) != map.launch_pick:
		new_map(d["launch_pick"])
	var s := Strategy.new(exe, map)
	if not s.load_state(d):
		return false
	strategy = s
	_new_combat()
	if d.get("world") != null:
		WorldSave.restore(combat, strategy, d["world"])
	Net.send_game()  # port: the partner goes along
	return true


## SURRENDER (0xE244 -> 0xE1DE): the game is over; a new one waits on OPS.
static func end_game() -> void:
	Net.leave("THE GAME IS OVER" if Net.is_host else "")
	started = false
	mission_page = 0
	new_map(randi() % 4)
	strategy = Strategy.new(exe, map)
	_new_combat()
