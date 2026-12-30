## Ground + tower traffic: arrivals and departures with physical flight/ground dynamics, A* taxi routing over the
## real taxiway network, clearances for Ground and Tower, AI controllers for the position you are not working.
class_name Traffic
extends Node3D

signal changed
signal radio(callsign: String, text: String, ctl: String)
signal scored(points: int)

const GS := 0.0524           # tan(3 deg)
const TOWER_CMDS := ["land", "lineup", "takeoff", "go"]
const GROUND_CMDS := ["push", "taxi", "stand", "hold", "cont"]

var world: World
var astar := AStar2D.new()
var stands: Array = []       # [{p: Vector2, hdg: float, name: String, busy: bool}]
var P: Array = []            # active flights (Dictionary)
var score := 0
var night := 0.0
var wet := false
var rng := RandomNumberGenerator.new()
var routes: Array = []       # [[dest, airline]]
var humans := {}             # controller letters worked by people: "G", "T", "C"
var remote := false          # multiplayer client: no simulation, only snapshots
var center: Node = null      # Center simulation (radar), set by main

func setup(w: World) -> void:
	world = w
	for l in Cfg.ROLES[Cfg.position]:
		humans[l] = true
	rng.randomize()
	for r in String(Cfg.cfg().routes).split(","):
		var kv := r.split(":")
		if Cfg.AIRLINES.has(kv[1]):
			routes.append([kv[0], kv[1]])
	_graph()
	for s in w.D.st:
		stands.append({p = Vector2(s[0], s[1]), hdg = float(s[3]), name = str(s[2]), busy = false})
	_parked()

## worked by a person (not the AI)?
func mine(ctl: String) -> bool:
	return humans.has(ctl)

## is this controller letter on the local player's frequency?
static func local(ctl: String) -> bool:
	return Cfg.ROLES[Cfg.position].has(ctl)

# ------------------------------------------------------------------ taxi network (OSM taxiway centrelines)
func _graph() -> void:
	var ids := {}
	var nxt := 0
	var adj := {}
	for t in world.D.tp:
		var a := Vector2i(roundi(t[0]), roundi(t[1])); var b := Vector2i(roundi(t[2]), roundi(t[3]))
		if a == b:
			continue
		for k in [a, b]:
			if not ids.has(k):
				ids[k] = nxt; nxt += 1
				adj[k] = []
		adj[a].append(b); adj[b].append(a)
	var seen := {}
	var best := []
	for start in adj:
		if seen.has(start):
			continue
		var comp := [start]; seen[start] = true
		var i := 0
		while i < comp.size():
			for nb in adj[comp[i]]:
				if not seen.has(nb):
					seen[nb] = true; comp.append(nb)
			i += 1
		if comp.size() > best.size():
			best = comp
	for k in best:
		astar.add_point(ids[k], Vector2(k))
	for k in best:
		for nb in adj[k]:
			if not astar.are_points_connected(ids[k], ids[nb]):
				astar.connect_points(ids[k], ids[nb])

func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var path := astar.get_point_path(astar.get_closest_point(from), astar.get_closest_point(to))
	var out := PackedVector2Array([from])
	out.append_array(path)
	out.append(to)
	return out

# ------------------------------------------------------------------ parked aircraft at gates
func _parked() -> void:
	var i := 0
	for s in stands:
		i += 1
		if i % 3 != 0 or routes.is_empty():
			continue
		var al: Array = Cfg.AIRLINES[routes[i % routes.size()][1]]
		var ac := Aircraft.new()
		add_child(ac)
		ac.setup(al[3], al[4], i % 6 == 0)
		ac.position = Kit.P(s.p.x, s.p.y)
		ac.rotation.y = deg_to_rad(90.0 - s.hdg)
		for b in ac.beacon:
			b.visible = false
		s.busy = true
		world.parked.append(ac)

# ------------------------------------------------------------------ spawning
func _new(dep: bool, from: Dictionary = {}) -> Dictionary:
	if not from.is_empty():
		var al0: Array = Cfg.AIRLINES[from.al]
		var ac0 := Aircraft.new()
		add_child(ac0)
		ac0.setup(al0[3], al0[4], from.wide)
		var f0 := {ac = ac0, cs = from.cs, al = from.al, tel = from.tel, num = from.num, dep = false, rw = from.rw, typ = from.typ, other = from.other,
			st = "", ctl = "T", clr = false, v = 0.0, d = 0.0, alt = 0.0, vs = 0.0, pitch = 0.0, path = PackedVector2Array(), s = 0.0,
			pos = Vector2.ZERO, hdg = 0.0, wait = 0.0, timer = 0.0, airborne = 0.0, wide = from.wide, stand = null, held = false, ask = 0.0, nagged = false}
		P.append(f0)
		return f0
	var rt: Array = routes[rng.randi() % routes.size()]
	var al: Array = Cfg.AIRLINES[rt[1]]
	var wide := rng.randf() < 0.22
	var types: PackedStringArray = String(al[2] if wide else al[1]).split(",")
	var typ: String = types[rng.randi() % types.size()]
	wide = Cfg.WIDE.has(typ)
	var num := ""
	while true:
		num = str(rng.randi_range(100, 999)) if rng.randf() < 0.7 else str(rng.randi_range(10, 99)) + "ABCDEFGHJKLMNPQRTUVWXYZ"[rng.randi() % 23]
		if not P.any(func(o): return o.num == num):
			break
	var ac := Aircraft.new()
	add_child(ac)
	ac.setup(al[3], al[4], wide)
	var list: Array = Cfg.cfg().dep if dep else Cfg.cfg().arr
	var f := {ac = ac, cs = rt[1] + num, al = rt[1], tel = al[0], num = num, dep = dep, rw = list[rng.randi() % list.size()],
		typ = typ, other = rt[0], st = "", ctl = "T", clr = false, v = 0.0, d = 0.0, alt = 0.0, vs = 0.0, pitch = 0.0,
		path = PackedVector2Array(), s = 0.0, pos = Vector2.ZERO, hdg = 0.0, wait = 0.0, timer = 0.0, airborne = 0.0,
		wide = wide, stand = null, held = false, ask = 0.0, nagged = false}
	P.append(f)
	return f

func spawn_arrival(at_d := -9000.0, cleared := false, from: Dictionary = {}) -> void:
	if from.is_empty() and P.filter(func(o): return o.st == "final").size() >= 3:
		return
	var f := _new(false, from)
	if from.is_empty() and P.any(func(o): return o != f and o.st == "final" and o.rw == f.rw and o.d < at_d + 3500.0):
		_remove(f); return
	f.st = "final"; f.d = at_d; f.v = 74.0; f.clr = cleared; f.ctl = "T"
	f.alt = (400.0 - at_d) * GS
	f.ac.set_landing_lights(true)
	_place_rwy(f)
	say(f, "%s Tower, %s, established ILS runway %s" % [Cfg.cfg().name, call_say(f), rwy_say(f.rw)], "T")
	changed.emit()

func spawn_departure(at_hold := false) -> void:
	var free := stands.filter(func(s): return not s.busy)
	if free.is_empty():
		return
	var s: Dictionary = free[rng.randi() % free.size()]
	var f := _new(true)
	f.stand = s; s.busy = true
	f.pos = s.p; f.hdg = deg_to_rad(90.0 - s.hdg)
	f.ctl = "G"
	if at_hold:
		s.busy = false
		f.pos = _hold_point(f.rw)
		var r: Dictionary = world.RW[f.rw]
		f.hdg = atan2(-r.ux * r.tside, r.uy * r.tside)
		f.st = "hold"; f.ctl = "T"
		say(f, "%s Tower, %s, holding short runway %s, ready for departure" % [Cfg.cfg().name, call_say(f), rwy_say(f.rw)], "T")
	else:
		f.st = "ready_push"
		say(f, "%s Ground, %s, stand %s, request pushback" % [Cfg.cfg().name, call_say(f), s.name], "G")
	_place_ground(f)
	changed.emit()

func _hold_point(rw: String) -> Vector2:
	var r: Dictionary = world.RW[rw]
	var side: float = 95.0 * r.tside
	return Vector2(r.x + r.ux * 60.0 - r.uy * side, r.y + r.uy * 60.0 + r.ux * side)

# ------------------------------------------------------------------ commands
func command(f: Dictionary, c: String, role := "") -> String:
	var need := "T" if c in TOWER_CMDS else "G"
	if not Cfg.ROLES[role if role != "" else Cfg.position].has(need):
		return "(that instruction is for %s – not your position)" % ("Tower" if need == "T" else "Ground")
	match c:
		"land":
			if f.st != "final":
				say(f, "Unable, we are not on final"); return ""
			f.clr = true
			say(f, "Cleared to land runway " + rwy_say(f.rw))
		"lineup":
			if f.st != "hold":
				say(f, "Unable, not at the holding point"); return ""
			if runway_busy(f.rw, f):
				scored.emit(-50)
			_begin_lineup(f)
			say(f, "Lining up and waiting runway " + rwy_say(f.rw))
		"takeoff":
			if not f.st in ["hold", "lineup", "lined"]:
				say(f, "Unable"); return ""
			if runway_busy(f.rw, f) or _arrival_close(f.rw):
				scored.emit(-50)
				say(f, "Negative, runway is not clear"); return ""
			f.clr = true
			if f.st == "hold":
				_begin_lineup(f)
			say(f, "Cleared for takeoff runway " + rwy_say(f.rw))
		"go":
			if f.st != "final":
				say(f, "Unable"); return ""
			f.st = "goaround"; f.timer = 0.0
			say(f, "Going around")
		"push":
			if f.st != "ready_push":
				say(f, "Unable"); return ""
			f.st = "pushback"; f.timer = 0.0; f.ask = 0.0
			_ground_points(f)
			say(f, "Pushback approved")
		"taxi":
			if f.st != "ready_taxi":
				say(f, "Unable, we are not ready to taxi" if f.st != "ready_push" else "We need pushback first"); return ""
			_start_taxi_out(f)
			_ground_points(f)
			say(f, "Taxi to holding point runway %s" % rwy_say(f.rw))
		"stand":
			if f.st != "vacated":
				say(f, "Unable"); return ""
			_start_taxi_in(f)
			_ground_points(f)
			say(f, "Taxi to stand " + f.stand.name)
		"hold":
			if not f.st in ["taxi_in", "taxi_out", "vacate"]:
				say(f, "Unable"); return ""
			f.held = true
			say(f, "Holding position")
		"cont":
			if not f.held:
				say(f, "Unable"); return ""
			f.held = false
			say(f, "Continuing taxi")
	changed.emit()
	return ""

func _ground_points(f: Dictionary) -> void:
	scored.emit(20 if f.ask < 30.0 else 5)

func runway_busy(rw: String, me_f: Dictionary) -> bool:
	return P.any(func(o): return o != me_f and o.rw == rw and o.st in ["lineup", "lined", "takeoff", "rollout"])

func _arrival_close(rw: String) -> bool:
	return P.any(func(o): return o.st == "final" and o.rw == rw and o.d > -2200.0)

func _begin_lineup(f: Dictionary) -> void:
	var r: Dictionary = world.RW[f.rw]
	var p0: Vector2 = f.pos
	var c := Vector2(r.x + r.ux * 60.0, r.y + r.uy * 60.0)
	var e := Vector2(r.x + r.ux * 140.0, r.y + r.uy * 140.0)
	var pts := PackedVector2Array()
	for i in 21:
		var t := i / 20.0
		pts.append(p0.lerp(c, t).lerp(c.lerp(e, t), t))
	f.path = pts; f.s = 0.0; f.st = "lineup"

func _start_taxi_out(f: Dictionary) -> void:
	f.st = "taxi_out"
	f.path = route(f.pos, _hold_point(f.rw))
	f.s = 0.0
	f.ask = 0.0
	if f.stand:
		f.stand.busy = false
		f.stand = null

func _start_taxi_in(f: Dictionary) -> void:
	var s: Dictionary = f.stand
	var hd := deg_to_rad(90.0 - s.hdg)
	var behind: Vector2 = s.p - Vector2(cos(hd), sin(hd)) * 45.0
	f.path = route(f.pos, behind); f.path.append(s.p); f.s = 0.0
	f.st = "taxi_in"; f.ask = 0.0

# ------------------------------------------------------------------ AI controllers (for the position you are not working)
func _ai(f: Dictionary, dt: float) -> void:
	f.ask += dt
	if f.ask > 60.0 and not f.nagged and mine(f.ctl) and f.st in ["ready_push", "ready_taxi", "vacated", "hold"]:
		f.nagged = true
		scored.emit(-25)
		say(f, "%s, still waiting for your instructions" % f.cs)
	if mine(f.ctl):
		return
	match f.st:
		"ready_push":
			if f.ask > 4.0: f.st = "pushback"; f.timer = 0.0; f.ask = 0.0; changed.emit()
		"ready_taxi":
			if f.ask > 3.0: _start_taxi_out(f); changed.emit()
		"vacated":
			if f.ask > 3.0: _start_taxi_in(f); changed.emit()
		"final":
			if not f.clr and f.d > -6500.0 and not runway_busy(f.rw, f):
				f.clr = true; changed.emit()
		"hold":
			if f.ask > 5.0 and not runway_busy(f.rw, f) and not _arrival_close(f.rw) and not P.any(func(o): return o != f and o.rw == f.rw and o.st == "final" and o.d > -3200.0):
				f.clr = true; _begin_lineup(f); changed.emit()

# ------------------------------------------------------------------ simulation
func step(dt: float) -> void:
	if remote:
		for f in P:
			var k := clampf(dt * 3.0, 0.0, 1.0)
			f.pos = f.pos.lerp(f.tp, k) if f.pos.distance_to(f.tp) < 400.0 else f.tp
			f.alt = lerpf(f.alt, f.talt, k)
			f.hdg = lerp_angle(f.hdg, f.thdg, k)
			f.pitch = lerpf(f.pitch, f.tpitch, k)
			f.ac.position = Kit.P(f.pos.x, f.pos.y, f.alt)
			f.ac.rotation.y = f.hdg
			f.ac.pitch = f.pitch
			f.ac.tick(dt, night, wet, f.v, f.alt <= 0.05)
		return
	for f in P.duplicate():
		_ai(f, dt)
		if P.has(f):
			_step(f, dt)
			f.ac.tick(dt, night, wet, f.v, f.alt <= 0.05)

func _step(f: Dictionary, dt: float) -> void:
	var r: Dictionary = world.RW[f.rw]
	match f.st:
		"final":
			var target_v := 72.0 if f.d < -2500.0 else 68.0
			f.v = move_toward(f.v, target_v, 0.6 * dt)
			f.d += f.v * dt
			if not f.clr and f.d > -1200.0:
				f.st = "goaround"; f.timer = 0.0; say(f, "No landing clearance, going around"); scored.emit(-25); return
			if f.d > -900.0 and runway_busy(f.rw, f):
				f.st = "goaround"; f.timer = 0.0; say(f, "Runway occupied, going around"); scored.emit(-50); return
			var gs_alt: float = (400.0 - f.d) * GS
			var vs: float
			if f.alt > 14.0:
				vs = -f.v * GS + clampf(gs_alt - f.alt, -5.0, 5.0) * 0.3
				f.pitch = move_toward(f.pitch, 2.5, 2.0 * dt)
			else:
				vs = -lerpf(0.7, f.v * GS, f.alt / 14.0)   # flare
				f.pitch = move_toward(f.pitch, 5.5, 1.5 * dt)
				f.v = move_toward(f.v, 64.0, 1.0 * dt)
			f.alt = maxf(f.alt + vs * dt, 0.0)
			if f.alt <= 0.0:
				f.st = "rollout"; f.ac.touchdown(); scored.emit(100); changed.emit()
			_place_rwy(f)
		"rollout":
			f.pitch = move_toward(f.pitch, 0.0, 1.4 * dt)
			var decel := 2.6 if f.v > 30.0 else 1.4
			f.v = maxf(f.v - decel * dt, 14.0)
			f.d += f.v * dt
			_place_rwy(f)
			if f.v <= 14.0:
				_vacate(f)
		"vacate", "taxi_in", "taxi_out", "lineup":
			var spd := 14.0 if f.st == "vacate" else (6.0 if f.st == "lineup" else 11.0)
			if f.held or (f.st != "lineup" and _blocked(f)):
				f.v = move_toward(f.v, 0.0, 3.0 * dt)
				_place_ground(f)
				return
			f.v = move_toward(f.v, spd * lerpf(1.0, 0.45, _turniness(f)), 2.0 * dt)
			if _advance(f, f.v * dt):
				match f.st:
					"vacate":
						f.v = 0.0
						var free := stands.filter(func(s): return not s.busy)
						if free.is_empty():
							_remove(f); return
						var s: Dictionary = free[rng.randi() % free.size()]
						s.busy = true; f.stand = s
						f.st = "vacated"; f.ctl = "G"; f.ask = 0.0; f.nagged = false
						f.ac.set_landing_lights(false)
						say(f, "%s Ground, %s, runway %s vacated, request taxi to stand" % [Cfg.cfg().name, call_say(f), rwy_say(f.rw)], "G")
					"taxi_in":
						f.st = "parked"; f.timer = 0.0; f.v = 0.0
						scored.emit(30)
					"taxi_out":
						f.st = "hold"; f.v = 0.0; f.ctl = "T"; f.ask = 0.0; f.nagged = false
						say(f, "%s Tower, %s, holding short runway %s, ready for departure" % [Cfg.cfg().name, call_say(f), rwy_say(f.rw)], "T")
					"lineup":
						f.st = "takeoff" if f.clr else "lined"
						f.d = Vector2(f.pos.x - r.x, f.pos.y - r.y).dot(Vector2(r.ux, r.uy))
				changed.emit()
			_place_ground(f)
		"lined":
			if f.clr:
				f.st = "takeoff"; changed.emit()
		"takeoff":
			f.ac.set_landing_lights(true)
			f.v += (2.3 - f.v * 0.009) * dt
			f.d += f.v * dt
			if f.v > 70.0:
				f.pitch = move_toward(f.pitch, 15.0, 3.0 * dt)
			if f.pitch > 8.0 and f.v > 74.0:
				f.airborne += dt
				f.vs = move_toward(f.vs, 11.0, 4.0 * dt)
				f.alt += f.vs * dt
				if f.airborne > 4.0:
					f.ac.set_gear(false)
			if f.alt > 300.0:
				f.ac.set_landing_lights(false)
			_place_rwy(f)
			if center and f.alt > 250.0:
				scored.emit(100); center.add_departure(f); _remove(f)
			elif f.d > r.len + 7000.0:
				scored.emit(100); _remove(f)
		"goaround":
			f.timer += dt
			f.pitch = move_toward(f.pitch, 14.0, 3.0 * dt)
			f.v = move_toward(f.v, 82.0, 1.5 * dt)
			f.vs = move_toward(f.vs, 12.0, 4.0 * dt)
			f.alt += f.vs * dt
			f.d += f.v * dt
			if f.timer > 5.0:
				f.ac.set_gear(false)
			_place_rwy(f)
			if center and f.alt > 400.0:
				center.add_missed(f); _remove(f)
			elif f.d > r.len + 6000.0:
				_remove(f)
		"pushback":
			f.timer += dt
			if f.timer > 5.0:
				f.v = -1.4
				f.pos += Vector2(cos(f.hdg), sin(f.hdg)) * f.v * dt
				f.hdg += dt * 0.035 * (1.0 if f.cs.hash() % 2 == 0 else -1.0)
				if f.timer > 38.0:
					f.v = 0.0
					f.st = "ready_taxi"; f.ask = 0.0; f.nagged = false
					say(f, "Pushback complete, request taxi", "G")
					changed.emit()
			_place_ground(f)
		"parked":
			f.timer += dt
			if f.timer > 90.0:
				if f.stand:
					f.stand.busy = false
				_remove(f)
		"hold", "ready_push", "ready_taxi", "vacated":
			_place_ground(f)

func _vacate(f: Dictionary) -> void:
	var r: Dictionary = world.RW[f.rw]
	var side: float = r.tside
	var p0 := Vector2(r.x + r.ux * f.d, r.y + r.uy * f.d)
	var c := Vector2(r.x + r.ux * (f.d + 110.0), r.y + r.uy * (f.d + 110.0))
	var goal := astar.get_point_position(astar.get_closest_point(c + Vector2(-r.uy, r.ux) * side * 140.0))
	var pts := PackedVector2Array()
	for i in 17:
		var t := i / 16.0
		pts.append(p0.lerp(c, t).lerp(c.lerp(goal, t), t))
	f.path = pts; f.s = 0.0; f.pos = p0
	f.hdg = atan2(r.uy, r.ux)
	f.st = "vacate"
	changed.emit()

## move along the polyline by ds; returns true at the end
func _advance(f: Dictionary, ds: float) -> bool:
	var path: PackedVector2Array = f.path
	if path.size() < 2:
		return true
	f.s += ds
	var acc := 0.0
	for i in path.size() - 1:
		var l := path[i].distance_to(path[i + 1])
		if acc + l >= f.s:
			var t: float = (f.s - acc) / maxf(l, 0.001)
			f.pos = path[i].lerp(path[i + 1], t)
			var look := _point_at(path, f.s + 14.0)
			var want: float = (look - f.pos).angle() if look.distance_to(f.pos) > 1.0 else f.hdg
			f.hdg = lerp_angle(f.hdg, want, clampf(ds * 0.12, 0.0, 1.0))
			return false
		acc += l
	f.pos = path[path.size() - 1]
	return true

func _point_at(path: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for i in path.size() - 1:
		var l := path[i].distance_to(path[i + 1])
		if acc + l >= s:
			return path[i].lerp(path[i + 1], (s - acc) / maxf(l, 0.001))
		acc += l
	return path[path.size() - 1]

func _turniness(f: Dictionary) -> float:
	var a: Vector2 = _point_at(f.path, f.s + 25.0) - f.pos
	if a.length() < 1.0:
		return 0.0
	return clampf(absf(angle_difference(f.hdg, a.angle())) / 1.2, 0.0, 1.0)

func _ahead(f: Dictionary, o: Dictionary) -> bool:
	var d: Vector2 = o.pos - f.pos
	var l := d.length()
	return l < 75.0 and l > 0.1 and d.normalized().dot(Vector2(cos(f.hdg), sin(f.hdg))) > 0.75

## true if another aircraft is close ahead; head-on/mutual cases are resolved so one of them keeps moving
func _blocked(f: Dictionary) -> bool:
	for o in P:
		if o == f or o.alt > 1.0 or o.st in ["final", "goaround", "parked", "takeoff", "rollout"]:
			continue
		if _ahead(f, o):
			if _ahead(o, f) and o.st in ["taxi_in", "taxi_out", "vacate"] and f.cs < o.cs:
				continue
			return true
	return false

func _place_rwy(f: Dictionary) -> void:
	var r: Dictionary = world.RW[f.rw]
	f.pos = Vector2(r.x + r.ux * f.d, r.y + r.uy * f.d)
	f.hdg = atan2(r.uy, r.ux)
	f.ac.position = Kit.P(f.pos.x, f.pos.y, f.alt)
	f.ac.rotation.y = f.hdg
	f.ac.pitch = f.pitch

func _place_ground(f: Dictionary) -> void:
	f.alt = 0.0
	f.ac.position = Kit.P(f.pos.x, f.pos.y, 0.0)
	f.ac.rotation.y = f.hdg
	f.ac.pitch = f.pitch

func _remove(f: Dictionary) -> void:
	if f.stand and f.st != "parked":
		f.stand.busy = false
	f.ac.queue_free()
	P.erase(f)
	changed.emit()

# ------------------------------------------------------------------ radio
const DIG := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner"]
const ALPHA := {"A": "alfa", "B": "bravo", "C": "charlie", "D": "delta", "E": "echo", "F": "foxtrot", "G": "golf", "H": "hotel",
	"J": "juliett", "K": "kilo", "L": "lima", "M": "mike", "N": "november", "P": "papa", "Q": "quebec", "R": "romeo",
	"T": "tango", "U": "uniform", "V": "victor", "W": "whiskey", "X": "x-ray", "Y": "yankee", "Z": "zulu"}

static func spell(s: String) -> String:
	var out := []
	for ch in s:
		out.append(DIG[ch.to_int()] if ch >= "0" and ch <= "9" else ALPHA.get(ch, ch))
	return " ".join(out)

static func rwy_say(n: String) -> String:
	var tail := ""
	if n.ends_with("R"): tail = " right"
	elif n.ends_with("L"): tail = " left"
	elif n.ends_with("C"): tail = " center"
	return spell(n.substr(0, 2)) + tail

static func call_say(f: Dictionary) -> String:
	return "%s %s" % [f.tel, spell(f.num)]

## only messages on your frequency are spoken; the rest is shown dimmed
func say(f: Dictionary, msg: String, ctl := "") -> void:
	var c: String = ctl if ctl != "" else f.ctl
	radio.emit(f.cs, msg, c)

## log label: plain callsign on your frequency, dimmed "(TWR) DLH123" otherwise
static func who(cs: String, ctl: String) -> String:
	return cs if local(ctl) else "(%s) %s" % [{"T": "TWR", "G": "GND", "C": "RDR"}.get(ctl, ctl), cs]

## Parse a typed transmission such as "Lufthansa 456 cleared to land runway 26 right".
func parse(raw: String, selected: Dictionary, role := "") -> String:
	var s := " " + raw.to_lower().replace(".", " ").replace(",", " ").replace("-", " ") + " "
	var words := {"zero": "0", "one": "1", "two": "2", "three": "3", "tree": "3", "four": "4", "five": "5", "fife": "5",
		"six": "6", "seven": "7", "eight": "8", "nine": "9", "niner": "9"}
	for w in words:
		s = s.replace(" " + w + " ", " " + words[w] + " ")
	s = RegEx.create_from_string("(\\d)\\s+(?=\\d)").sub(s, "$1", true)
	var f := {}
	for o in P:
		if s.contains(" " + o.num.to_lower() + " ") or s.contains(o.cs.to_lower()) or s.contains(o.num.to_lower()):
			f = o
	if f.is_empty() and not selected.is_empty() and P.has(selected):
		f = selected
	if f.is_empty():
		return "(no aircraft with that callsign)"
	var c := ""
	if RegEx.create_from_string("go\\s*around").search(s): c = "go"
	elif RegEx.create_from_string("push\\s*back").search(s): c = "push"
	elif s.contains("hold position") or s.contains("stop"): c = "hold"
	elif s.contains("continue"): c = "cont"
	elif RegEx.create_from_string("line\\s*up").search(s): c = "lineup"
	elif RegEx.create_from_string("take\\s*off").search(s): c = "takeoff"
	elif s.contains("taxi") and (s.contains("stand") or s.contains("gate") or s.contains("parking")): c = "stand"
	elif s.contains("taxi"): c = "taxi"
	elif s.contains("land"): c = "land"
	if c == "":
		say(f, "Say again")
		return ""
	var rm := RegEx.create_from_string("\\b(\\d\\d)\\s*(right|left|center|centre|r|l|c)?\\b").search(s.replace(f.num.to_lower(), " "))
	if rm and c in ["land", "lineup", "takeoff", "taxi"]:
		var rw := rm.get_string(1) + (rm.get_string(2).substr(0, 1).to_upper() if rm.get_string(2) != "" else "")
		if rw.length() >= 2 and world.RW.has(rw) and rw != f.rw:
			say(f, "Confirm runway? We are for runway " + rwy_say(f.rw))
			return ""
	return command(f, c, role)

# ------------------------------------------------------------------ multiplayer snapshots
func snapshot() -> Array:
	var out := []
	for f in P:
		out.append([f.cs, f.al, f.wide, f.typ, f.other, f.rw, f.st, f.ctl, f.clr, f.dep, snappedf(f.pos.x, 0.1), snappedf(f.pos.y, 0.1),
			snappedf(f.alt, 0.01), snappedf(f.hdg, 0.001), snappedf(f.pitch, 0.01), snappedf(f.v, 0.1), f.ac.gear_down, f.ac.landing_lights, f.tel, f.num, f.held])
	return out

func apply(arr: Array) -> void:
	var seen := {}
	for a in arr:
		var cs: String = a[0]
		seen[cs] = true
		var f: Dictionary = {}
		for o in P:
			if o.cs == cs:
				f = o
		if f.is_empty():
			var al: Array = Cfg.AIRLINES.get(a[1], Cfg.AIRLINES.values()[0])
			var ac := Aircraft.new()
			add_child(ac)
			ac.setup(al[3], al[4], a[2])
			f = {ac = ac, cs = cs, al = a[1], wide = a[2], tel = a[18], num = a[19], pos = Vector2(a[10], a[11]), alt = float(a[12]), hdg = float(a[13]), pitch = 0.0, stand = null}
			P.append(f)
		f.typ = a[3]; f.other = a[4]; f.rw = a[5]; f.st = a[6]; f.ctl = a[7]; f.clr = a[8]; f.dep = a[9]
		f.tp = Vector2(a[10], a[11]); f.talt = float(a[12]); f.thdg = float(a[13]); f.tpitch = float(a[14]); f.v = float(a[15]); f.held = a[20]
		if f.ac.gear_down != bool(a[16]):
			f.ac.set_gear(a[16])
		if f.ac.landing_lights != bool(a[17]):
			f.ac.set_landing_lights(a[17])
		if f.st == "rollout" and not f.get("td", false):
			f.td = true; f.ac.touchdown()
	for f in P.duplicate():
		if not seen.has(f.cs):
			f.ac.queue_free(); P.erase(f)
	changed.emit()
