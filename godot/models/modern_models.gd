class_name ModernModels
extends RefCounted
## Port (Display.lit, the modern look): higher-detail models standing in for
## original shapes, by the shape's address in the executable. Each has the
## original's size, origin and facing, so it takes its place unchanged; the
## original's data still does the flying, the hits and the hardpoints. Built
## once, in code (models/*.gd with ModelKit), so they can be remade exactly.

const BY_SHAPE := {
	205828: "res://models/fighter.gd",  # shape 17: the single seat fighter (design 6)
	177370: "res://models/heavy_tank.gd",  # shape 0: the heavy tank (design 0)
	180840: "res://models/light_tank.gd",  # shape 1: the light tank (design 1)
	195026: "res://models/mdp.gd",  # shape 12: the MDP (design 2)
	188968: "res://models/rtv.gd",  # shape 8: the RTV (design 3)
	183268: "res://models/hovercraft.gd",  # shape 2: the hovercraft (design 4)
	186610: "res://models/bomber.gd",  # shape 6: the bomber (design 5)
	199054: "res://models/helicopter.gd",  # shape 14: the helicopter (design 7)
	192264: "res://models/airship.gd",  # shape 10: the airship (design 8)
	# The computer's (red; what they share is in models/enemy_parts.gd):
	210420: "res://models/enemy_fighter.gd",  # shape 20: the fork-nosed aircraft
	211868: "res://models/enemy_bomber.gd",  # shape 22: the dart-nosed aircraft
	213838: "res://models/enemy_hover.gd",  # shape 24: the hover craft
	208092: "res://models/enemy_tank.gd",  # shape 18: the tank
	209430: "res://models/enemy_patrol.gd",  # shape 19: the patrol craft
	327498: "res://models/enemy_turret.gd",  # shape 202: a live gun turret
	225160: "res://models/enemy_cruise.gd",  # shape 43: the cruise missile
	235824: "res://models/lift.gd",  # shape 72: a lift's platform (its shaft and frame: World viewer)
}
## The weapons, stores and pods (models/weapons.gd), by name.
const WEAPONS := {
	218352: "bolt_ours",  # shape 30: laser and flak (the computer's: "bolt_theirs", World viewer)
	218812: "shell",  # shape 33
	219266: "bomb",  # shape 34
	220024: "slow_bomb",  # shape 35
	224450: "rocket",  # shape 42: mini missiles too
	216338: "missile",  # shape 27
	223628: "mini_rocket",  # shape 40
	218674: "decoy",  # shape 32
	222096: "fuel_tank",  # shape 37
	227242: "teleport",  # shape 45 (working: "teleport_lit", World viewer)
	222404: "fuel_pod",  # shape 38
	217304: "laser",  # shape 29: the gun, in the stores
	223260: "night_sight",  # shape 39
	220796: "cloaker",  # shape 36
	228270: "recycle_pod",  # shape 46
	226122: "materials",  # shape 44
}
static var _made := {}


static func weapon(name: String) -> Mesh:
	if not _made.has(name):
		_made[name] = load("res://models/weapons.gd").build(name)
	return _made[name]


## The stand-in for a shape at `addr`, or null when it has none.
static func mesh_for(addr: int) -> Mesh:
	if WEAPONS.has(addr):
		return weapon(WEAPONS[addr])
	if not BY_SHAPE.has(addr):
		return null
	if not _made.has(addr):
		_made[addr] = load(BY_SHAPE[addr]).build()
	return _made[addr]
