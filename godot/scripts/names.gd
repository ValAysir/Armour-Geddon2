class_name Names
extends RefCounted
## Port: what things are called on the HUD (HudKit.labels) and which kind of
## mark they get on the radar (RadarScope).
##
## The buildings' names are the game's own: a table of 55 words at 0x279A8,
## offsets from itself to names (a length byte, then the letters), by the
## structure's class. (Nothing in this executable reads it.) From class 47 up the
## table is one short: the gun pits of class 50 are at 49, the booby trap, 55, at 54.

const TABLE := 0x279A8
const LAST := 55
const BOOBY_TRAP := 55
const MINEFIELD := 40
const LONG := 24


static func by_class(exe: AmigaExe, cls: int) -> String:
	if exe == null or cls < 0 or cls > LAST or cls in [45, 46]:
		return ""
	var a := TABLE + exe.s16(TABLE + (cls if cls < 47 else cls - 1) * 2)
	var s := ""
	for i in exe.u8(a):
		s += char(exe.u8(a + 1 + i))
	return s


## A structure's; "" for what should not give itself away.
static func structure(exe: AmigaExe, st: WorldMap.Structure) -> String:
	if st.cls == BOOBY_TRAP or st.cls == MINEFIELD:
		return ""
	var s := by_class(exe, st.cls)
	if s.length() > LONG:  # the colour says whose it is
		s = s.trim_prefix("ENEMY ").trim_suffix(" POSITION")
	return s


## A computer vehicle's, or a live turret's by the structure it stands on.
static func unit(exe: AmigaExe, c: Combat, u: Combat.Body) -> String:
	if u.state == Combat.S_TURRET:
		var s := structure(exe, u.home) if u.home != null else ""
		return s if s != "" else "ENEMY TURRET"
	var k := c.enemy._kind_name(u).to_upper()
	return k if k == "CRUISE MISSILE" else "ENEMY " + ("PATROL CRAFT" if k == "PATROL" else k)
