class_name WorldSave
extends RefCounted
## The 3D world in a save. The game writes its whole memory (0x232D8), so the
## records 0-53 (our six vehicles, the computer's ten, the shots), the
## directors' counters and every running vehicle come back as they were. The
## port saves the same as values: every script variable of the records, the
## directors (Enemy), the combat's own counters, each slot's running vehicle
## (its sim) and the wrecks of the vehicles nobody drives. Links between them
## are kept as references: a player record by slot, a unit or a shot by its
## index, a structure by its index (or by value, for a rendezvous point that
## is not on the map). Anything else an object holds (the executable, the map,
## the shapes, callbacks) is left out and set up again by the loader.

const VERSION := 1


static func save(c: Combat, s: Strategy) -> Dictionary:
	var ctx := {"c": c}
	var d := {"version": VERSION}
	d["players"] = c.players.map(func(b): return _dump(b, ctx))
	d["units"] = c.units.map(func(b): return _dump(b, ctx))
	d["shots"] = c.shots.map(func(b): return _dump(b, ctx))
	d["combat"] = _dump(c, ctx, ["players", "units", "shots", "player", "idle", "_recs", "events", "enemy",
		"strategy", "on_say", "_rng", "difficulty"])
	d["enemy"] = _dump(c.enemy, ctx)
	var sims := []
	var wrecks := []
	for v in s.slots:
		sims.append(_dump(v.sim, ctx) if v.sim != null else null)
		wrecks.append(_dump(v.wreck, ctx) if v.wreck != null else null)
	d["sims"] = sims
	d["wrecks"] = wrecks
	return d


## Puts the world back into `c` (a new Combat for the loaded strategy `s`).
static func restore(c: Combat, s: Strategy, d) -> bool:
	if typeof(d) != TYPE_DICTIONARY or d.get("version", 0) != VERSION:
		return false
	var ctx := {"c": c}
	# The records first, so that links between them can be made.
	for k in c.players.size():
		c.players[k] = Combat.Body.new()
	for i in c.units.size():
		c.units[i] = Combat.Body.new()
	for i in c.shots.size():
		c.shots[i] = Combat.Shot.new()
	for k in mini(c.players.size(), d["players"].size()):
		_fill(c.players[k], d["players"][k], ctx)
	for i in mini(c.units.size(), d["units"].size()):
		_fill(c.units[i], d["units"][i], ctx)
	for i in mini(c.shots.size(), d["shots"].size()):
		_fill(c.shots[i], d["shots"][i], ctx)
	_fill(c, d["combat"], ctx)
	_fill(c.enemy, d["enemy"], ctx)
	c.release()
	# A turret or a patrol is its structure's unit (+$AC both ways).
	for u in c.units:
		if u.active and u.home != null and u.home.index >= 0 and u.home.index < Game.map.structures.size() \
				and Game.map.structures[u.home.index] == u.home:
			u.home.unit = u
	for k in s.slots.size():
		var v: Strategy.VehicleSlot = s.slots[k]
		var sd = d["sims"][k] if k < d["sims"].size() else null
		if sd != null and v.design >= 0 and v.deployed:
			var sim = s.slot_sim(v, Game.shapes)
			if sim != null:
				_fill(sim, sd, ctx)
		var wd = d["wrecks"][k] if k < d["wrecks"].size() else null
		if wd != null and v.design >= 0 and v.deployed:
			var w := Wreck.new(c)
			_fill(w, wd, ctx)
			v.wreck = w
	return true


## The script variables of `o` as values (see _enc).
static func _dump(o: Object, ctx: Dictionary, skip := []) -> Dictionary:
	var out := {}
	for p in o.get_property_list():
		if (p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or p["name"] in skip:
			continue
		var v = _enc(o.get(p["name"]), ctx)
		if typeof(v) == TYPE_DICTIONARY and v.get("$") == "skip":
			continue
		out[p["name"]] = v
	return out


static func _fill(o: Object, d: Dictionary, ctx: Dictionary) -> void:
	for name in d:
		if not name in o:
			continue
		var v = _dec(d[name], ctx)
		var now = o.get(name)
		if typeof(now) == TYPE_ARRAY and typeof(v) == TYPE_ARRAY:
			now.assign(v)  # keeps a typed array typed
		else:
			o.set(name, v)


## A value as something store_var can keep: plain values as they are, links
## to records and structures as references, other objects left out.
static func _enc(v, ctx: Dictionary):
	match typeof(v):
		TYPE_OBJECT:
			if v == null:
				return null
			var c: Combat = ctx["c"]
			if v is Combat.Body:
				var k := c.players.find(v)
				if k >= 0:
					return {"$": "P", "i": k}
				k = c.units.find(v)
				if k >= 0:
					return {"$": "U", "i": k}
				return null  # the idle record or a test vehicle's
			if v is Combat.Shot:
				return {"$": "H", "i": c.shots.find(v)}
			if v is WorldMap.Structure:
				var m: WorldMap = Game.map
				if v.index >= 0 and v.index < m.structures.size() and m.structures[v.index] == v:
					return {"$": "S", "i": v.index}
				return {"$": "S+", "v": _dump(v, ctx, ["unit"])}  # a rendezvous point
			return {"$": "skip"}
		TYPE_ARRAY:
			var out := []
			for e in v:
				var x = _enc(e, ctx)
				if typeof(x) == TYPE_DICTIONARY and x.get("$") == "skip":
					return x  # an array of things left out is left out whole
				out.append(x)
			return out
		TYPE_DICTIONARY:
			var out := {}
			for key in v:
				var x = _enc(v[key], ctx)
				if typeof(x) == TYPE_DICTIONARY and x.get("$") == "skip":
					return x
				out[key] = x
			return out
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return {"$": "skip"}
	return v


static func _dec(v, ctx: Dictionary):
	match typeof(v):
		TYPE_DICTIONARY:
			var c: Combat = ctx["c"]
			match v.get("$", ""):
				"P":
					return c.players[v["i"]]
				"U":
					return c.units[v["i"]]
				"H":
					return c.shots[v["i"]] if v["i"] >= 0 else null
				"S":
					return Game.map.structures[v["i"]]
				"S+":
					var st := WorldMap.Structure.new()
					_fill(st, v["v"], ctx)
					return st
			var out := {}
			for key in v:
				out[key] = _dec(v[key], ctx)
			return out
		TYPE_ARRAY:
			return v.map(func(e): return _dec(e, ctx))
	return v
