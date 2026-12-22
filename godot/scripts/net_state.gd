class_name NetState
extends RefCounted
## Port (two players, docs/superpowers/specs/2026-12-22-two-player-design.md):
## the running game as plain values, for the other machine. capture() gives
## {section: {property: value}}; diff() what changed between two captures; apply()
## puts values into the running game's own objects, which stay the same
## objects, so everything that draws or points at them goes on working.
##
## Sections: "s" the strategy's own values, "i" items, "fa" factories, "mi" mines,
## "st" structures, "pod" / "fp" teleport and fuel pods, "lf" lifts; per vehicle
## slot k "v" the slot, "f" its fuel, "m" its running vehicle, "w" its wreck, "p"
## its record; "u" / "h" the computer's units and the shots; "c" / "e" the
## combat's and the directors' counters; "pu" the smoke.
## Links between records are references, as in a save (WorldSave._enc).

## What the player driving a vehicle decides, whatever the host's copy says.
const BODY_MINE := ["x", "y", "z", "vel", "right", "down", "fwd", "pitch", "heading", "roll", "speed", "gun", "sel",
	"power", "cloaked", "lock", "range_step", "drift", "drift_to"]
## The part of them the driver has to send (the rest follows from the vehicle).
const BODY_SENT := ["gun", "sel", "power", "cloaked", "lock", "range_step", "drift", "drift_to"]
const SLOT_MINE := ["x", "z", "heading", "target", "throttle", "speed", "engine", "brake", "beacon"]
const STRATEGY := ["available_mask", "completed_mask", "scientists", "rate_ours", "rate_enemy", "rocket_ours",
	"rocket_enemy", "materials", "outcome", "day", "hour", "minute", "minute_due", "_blank", "_rocket_wait", "_rd", "_mf"]
const PACKED := ["targets", "available", "class_count", "lift_breaks"]
const COMBAT_SKIP := ["players", "units", "shots", "player", "idle", "_recs", "events", "enemy", "strategy", "on_say",
	"on_speech", "on_jettison", "on_note", "_rng", "difficulty", "judder", "fired_at", "lock_flag", "auto_lock",
	"mini_reload", "new_smoke", "_missiles", "_hit_by", "last_lose", "puffs"]
const POD := ["state", "x", "y", "z", "vy", "heading", "count", "fuel"]

static var _names := {}  # script -> its value properties


static func _props(o: Object) -> Array:
	var s = o.get_script()
	if not _names.has(s):
		var out := []
		for p in o.get_property_list():
			if (p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 and not (p["name"] in ["_exe", "_map", "_shapes", "_combat", "k"]):
				out.append(p["name"])
		_names[s] = out
	return _names[s]


static func _enc(v, ctx: Dictionary):
	var t := typeof(v)
	if t < TYPE_OBJECT:
		return v
	return WorldSave._enc(v, ctx)


static func _dump(o: Object, ctx: Dictionary, skip := []) -> Dictionary:
	var out := {}
	for n in _props(o):
		if n in skip:
			continue
		var v = _enc(o.get(n), ctx)
		if typeof(v) == TYPE_DICTIONARY and v.get("$") == "skip":
			continue
		out[n] = v
	return out


static func _pick(o: Object, names: Array, ctx: Dictionary) -> Dictionary:
	var out := {}
	for n in names:
		out[n] = _enc(o.get(n), ctx)
	return out


## The whole game now. `view_wreck` is the wreck of slot `driven` while its
## driver's 3D view plays it (WorldViewer.wreck, not the slot's own).
static func capture(driven := -1, view_wreck: Wreck = null) -> Dictionary:
	var c := Game.combat
	var s := Game.strategy
	var ctx := {"c": c}
	var d := {}
	var g := {}
	for n in STRATEGY:
		g[n] = s.get(n)
	for n in PACKED:
		g[n] = s.get(n).duplicate()
	var m21: Strategy.Mission = s.missions[Strategy.MISSION_LAUNCH]
	g["m21"] = [m21.x, m21.z]
	g["log"] = s.log_entries.duplicate()
	d["s"] = g
	var it := {}
	for k in s.items.size():
		var i := s.items[k]
		it[k] = [i.stock, i.developed, i.researching, i.remaining, i.scientists]
	d["i"] = it
	var fa := {}
	for k in s.factories.size():
		var f := s.factories[k]
		fa[k] = [Array(f.chains), Array(f.needs), f.queue.duplicate(true), f.starved]
	d["fa"] = fa
	var mi := {}
	for k in s.mines.size():
		var m := s.mines[k]
		mi[k] = [Array(m.stock), Array(m.next), m.factory]
	d["mi"] = mi
	var st := {}
	for k in Game.map.structures.size():
		var x := Game.map.structures[k]
		st[k] = [x.cls, x.dead, x.health, x.known, x.mission, x.trigger, x.row]
	d["st"] = st
	for e in [["pod", s.pods], ["fp", s.fuel_pods]]:
		var o := {}
		for k in e[1].size():
			o[k] = POD.map(func(n): return e[1][k].get(n))
		d[e[0]] = o
	var lf := {}
	for k in s.lift_states.size():
		lf[k] = [s.lift_states[k].state, s.lift_states[k].y, s.lift_states[k].rider]
	d["lf"] = lf
	for k in Strategy.SLOTS:
		var v := s.slots[k]
		d["v%d" % k] = _dump(v, ctx, ["sim", "fuel", "wreck"])
		if v.fuel != null:
			d["f%d" % k] = _dump(v.fuel, ctx)
		if v.sim != null and v.design >= 0:
			d["m%d" % k] = _dump(v.sim, ctx)
		var w: Wreck = v.wreck if v.wreck != null else (view_wreck if k == driven else null)
		if w != null:
			d["w%d" % k] = _dump(w, ctx)
		d["p%d" % k] = _dump(c.players[k], ctx)
	for k in c.units.size():
		d["u%d" % k] = _dump(c.units[k], ctx) if c.units[k].active else {"active": false}
	for k in c.shots.size():
		d["h%d" % k] = _dump(c.shots[k], ctx) if c.shots[k].state >= 0 else {"state": -1}
	d["c"] = _dump(c, ctx, COMBAT_SKIP)
	d["e"] = _dump(c.enemy, ctx)
	var pu := {}
	for k in c.puffs.size():
		var p := c.puffs[k]
		pu[k] = [p.at, p.size, p.table, p.word]
	d["pu"] = pu
	return d


## What turns `was` into `now`: the changed properties by section, a section
## that has gone as null.
static func diff(was: Dictionary, now: Dictionary) -> Dictionary:
	var out := {}
	for sec in now:
		var a = was.get(sec)
		var b: Dictionary = now[sec]
		if a == null:
			out[sec] = b
			continue
		var ch := {}
		for n in b:
			if not a.has(n) or typeof(a[n]) != typeof(b[n]) or a[n] != b[n]:
				ch[n] = b[n]
		if not ch.is_empty():
			out[sec] = ch
	for sec in was:
		if not now.has(sec):
			out[sec] = null
	return out


## `d` put into the mirror of the host's last capture.
static func merge(mirror: Dictionary, d: Dictionary) -> void:
	for sec in d:
		if d[sec] == null:
			mirror.erase(sec)
		elif mirror.has(sec):
			mirror[sec].merge(d[sec], true)
		else:
			mirror[sec] = d[sec].duplicate()


## The changes `d` put into the running game; `mirror` is the whole (with `d`
## already in it), used for objects that have to be made. `mine`: the slot
## driven here, whose driver's values are left alone. `skip`: sections (by
## their letters) not to touch now. `exact`: a whole new game, so what is
## known here already does not count.
static func apply(d: Dictionary, mirror: Dictionary, mine := -1, skip := [], exact := false) -> void:
	var c := Game.combat
	var s := Game.strategy
	var ctx := {"c": c}
	var rode: bool = mine >= 0 and s.slots[mine].lift != 0
	for k in Strategy.SLOTS:  # the slots first: the vehicles are made from them
		var sec := "v%d" % k
		if d.has(sec) and not ("v" in skip):
			_fill(s.slots[k], d[sec], ctx, SLOT_MINE if k == mine else [])
	for sec in d:
		var v = d[sec]
		var kind: String = sec.rstrip("0123456789")
		var k := int(sec.substr(kind.length())) if kind != sec else -1
		if kind in skip or kind == "v":
			continue
		if v == null:
			match kind:
				"f":
					if k != mine:
						s.slots[k].fuel = null
				"m":
					s.slots[k].sim = null
				"w":
					s.slots[k].wreck = null
			continue
		match kind:
			"s":
				for n in v:
					if n in PACKED:
						s.set(n, v[n].duplicate())
					elif n in STRATEGY:
						s.set(n, v[n])
				if v.has("m21"):
					s.missions[Strategy.MISSION_LAUNCH].x = v["m21"][0]
					s.missions[Strategy.MISSION_LAUNCH].z = v["m21"][1]
				if v.has("log"):
					s.log_entries = v["log"].duplicate()
				if v.has("hour") or v.has("minute"):
					s._set_daylight()
			"i":
				for n in v:
					var i := s.items[n]
					i.stock = v[n][0]
					i.developed = v[n][1]
					i.researching = v[n][2]
					i.remaining = v[n][3]
					i.scientists = v[n][4]
			"fa":
				for n in v:
					var f := s.factories[n]
					f.chains = PackedInt32Array(v[n][0])
					f.needs = PackedInt32Array(v[n][1])
					f.queue = v[n][2].duplicate(true)
					f.starved = v[n][3]
			"mi":
				for n in v:
					var m := s.mines[n]
					m.stock = PackedInt64Array(v[n][0])
					m.next = PackedInt32Array(v[n][1])
					m.factory = v[n][2]
			"st":
				_structures(v, exact)
			"pod", "fp":
				var list: Array = s.pods if kind == "pod" else s.fuel_pods
				for n in v:
					for j in POD.size():
						list[n].set(POD[j], v[n][j])
			"lf":
				for n in v:
					s.lift_states[n].state = v[n][0]
					s.lift_states[n].y = v[n][1]
					s.lift_states[n].rider = v[n][2]
			"f":
				if k == mine and s.slots[k].fuel != null:
					continue
				if s.slots[k].fuel == null:
					s.slots[k].fuel = Fuel.new(null, 0, 0, 0)
					v = mirror[sec]
				_fill(s.slots[k].fuel, v, ctx)
			"m":
				var slot := s.slots[k]
				if slot.design < 0:
					continue
				if slot.sim == null or slot.sim.design != slot.design:
					s.slot_sim(slot, Game.shapes)
					v = mirror[sec]
				elif k == mine and slot.lift == 0 and not rode:
					continue  # on a lift the lift moves it
				_fill(slot.sim, v, ctx)
			"w":
				if s.slots[k].wreck == null:
					s.slots[k].wreck = Wreck.new(c)
					v = mirror[sec]
				_fill(s.slots[k].wreck, v, ctx)
			"p":
				_fill(c.players[k], v, ctx, BODY_MINE if k == mine else [])
			"u":
				_fill(c.units[k], v, ctx)
			"h":
				_fill(c.shots[k], v, ctx)
			"c":
				_fill(c, v, ctx, COMBAT_SKIP)
			"e":
				_fill(c.enemy, v, ctx)
			"pu":
				for n in v:
					var p := c.puffs[n]
					p.at = v[n][0]
					p.size = v[n][1]
					p.table = v[n][2]
					p.word = v[n][3]
	if rode:
		_riding(mine)


## Our own vehicle on a lift: it is as deep as the host's lift has it.
static func _riding(k: int) -> void:
	if Game.strategy.slots[k].sim != null and Game.strategy.slots[k].design >= 0:
		Game.strategy._ride(Game.strategy.slots[k], 0)


static func _structures(v: Dictionary, exact: bool) -> void:
	var map := Game.map
	for n in v:
		var x := map.structures[n]
		var a: Array = v[n]
		if x.cls != a[0]:
			map.captures += 1
		var same: bool = x.cls == a[0] and x.dead == a[1] and x.health == a[2] and x.row == a[6]
		x.cls = a[0]
		x.dead = a[1]
		x.health = a[2]
		x.known = a[3] or (x.known and not exact)  # seen here, the host has still to hear of it
		x.mission = a[4]
		x.trigger = a[5]
		x.row = a[6]
		if same:
			continue
		if x.dead and (x.cls == 0x0A or x.cls == 0x1A):
			map.take(x)
		else:
			map.reshape(x)


static func _fill(o: Object, d: Dictionary, ctx: Dictionary, skip := []) -> void:
	for n in d:
		if n in skip or not n in o:
			continue
		var v = _dec(d[n], ctx)
		var now = o.get(n)
		if typeof(now) == TYPE_ARRAY and typeof(v) == TYPE_ARRAY:
			now.assign(v.duplicate(true))
		elif typeof(v) == TYPE_DICTIONARY:
			o.set(n, v.duplicate(true))
		else:
			o.set(n, v)


## WorldSave._dec, with the references checked: they come from another machine.
static func _dec(v, ctx: Dictionary):
	if typeof(v) != TYPE_DICTIONARY:
		return v if typeof(v) != TYPE_ARRAY else WorldSave._dec(v, ctx)
	var c: Combat = ctx["c"]
	var n: int = {"P": c.players.size(), "U": c.units.size(), "H": c.shots.size(),
		"S": Game.map.structures.size()}.get(v.get("$", ""), -1)
	if n >= 0 and (typeof(v.get("i")) != TYPE_INT or v["i"] < 0 or v["i"] >= n):
		return null
	return WorldSave._dec(v, ctx)


# --- The guest's own vehicle ------------------------------------------------------

## What the driver of slot k sends the host once a game frame.
static func vehicle(k: int) -> Dictionary:
	var v := Game.strategy.slots[k]
	var ctx := {"c": Game.combat}
	if v.sim == null:
		return {}
	return {"design": v.design, "lift": v.lift, "beacon": v.beacon, "sim": _dump(v.sim, ctx),
		"fuel": _dump(v.fuel, ctx) if v.fuel != null else {},
		"body": _pick(Game.combat.players[k], BODY_SENT, ctx)}


## The same put into the host's copy. Values of another kind than the
## property has are left out: they come from another machine.
static func apply_vehicle(k: int, d: Dictionary) -> void:
	var s := Game.strategy
	var v := s.slots[k]
	if v.design < 0 or not v.deployed or v.wreck != null or v.dead_in_lift or d.get("design") != v.design:
		return
	var ctx := {"c": Game.combat}
	var b := Game.combat.players[k]
	if b.design == v.design and d.get("body") is Dictionary:
		for n in BODY_SENT:
			if d["body"].has(n) and (n == "lock" or typeof(d["body"][n]) == typeof(b.get(n))):
				_fill(b, {n: d["body"][n]}, ctx)
		if not (b.lock == null or b.lock is Combat.Body or b.lock is WorldMap.Structure):
			b.lock = null
	if d.get("beacon") is bool:
		v.beacon = d["beacon"]
	if v.lift != 0 or d.get("lift") != 0:
		return  # the lift has it
	var sim = s.slot_sim(v, Game.shapes)
	_checked(sim, d.get("sim"), ctx, ["design", "shape"])
	if v.fuel != null:
		_checked(v.fuel, d.get("fuel"), ctx, [])
	s.slot_keep(k)


static func _checked(o: Object, d, ctx: Dictionary, skip: Array) -> void:
	if not d is Dictionary:
		return
	for n in _props(o):
		if d.has(n) and not (n in skip) and typeof(d[n]) == typeof(o.get(n)):
			if typeof(d[n]) == TYPE_ARRAY and d[n].size() != o.get(n).size():
				continue
			_fill(o, {n: d[n]}, ctx)
