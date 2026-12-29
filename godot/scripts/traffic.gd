## Tower traffic: arrivals and departures with simple but physical flight/ground dynamics,
## A* taxi routing over the real taxiway network, tower commands and radio.
class_name Traffic
extends Node3D

signal changed
signal radio(callsign: String, text: String)
signal scored(points: int)

const AIRLINES := [
	["DLH", "Lufthansa", Color(0.04, 0.10, 0.30), {engine = Color(0.04, 0.10, 0.30)}],
	["EWG", "Eurowings", Color(0.50, 0.07, 0.30), {}],
	["BAW", "Speedbird", Color(0.10, 0.17, 0.42), {belly = 1.0}],
	["AUA", "Austrian", Color(0.78, 0.06, 0.13), {}],
	["SWR", "Swiss", Color(0.83, 0.10, 0.10), {}],
	["KLM", "KLM", Color(0.0, 0.55, 0.85), {top = 1.0, engine = Color(0.0, 0.55, 0.85)}],
	["DLH", "Lufthansa", Color(0.04, 0.10, 0.30), {engine = Color(0.04, 0.10, 0.30)}],
	["CFG", "Condor", Color(0.95, 0.70, 0.10), {}],
]
const ARR_RWY := "26R"
const DEP_RWY := "26L"
const GS := 0.0524           # tan(3 deg)

var world: World
var astar := AStar2D.new()
var node_pos := {}           # id -> Vector2
var stands: Array = []       # [{p: Vector2, hdg: float, name: String, busy: bool}]
var P: Array = []            # active flights (Dictionary)
var score := 0
var night := 0.0
var wet := false
var rng := RandomNumberGenerator.new()

func setup(w: World) -> void:
	world = w
	rng.randomize()
	_graph()
	for s in w.D.st:
		stands.append({p = Vector2(s[0], s[1]), hdg = float(s[3]), name = str(s[2]), busy = false})
	_parked()

# ------------------------------------------------------------------ taxi network (OSM taxiway centrelines)
func _graph() -> void:
	var ids := {}
	var nxt := 0
	var key := func(x: float, y: float) -> Vector2i: return Vector2i(roundi(x), roundi(y))
	var adj := {}
	for t in world.D.tp:
		var a: Vector2i = key.call(t[0], t[1]); var b: Vector2i = key.call(t[2], t[3])
		if a == b:
			continue
		for k in [a, b]:
			if not ids.has(k):
				ids[k] = nxt; nxt += 1
				adj[k] = []
		adj[a].append(b); adj[b].append(a)
	# keep the largest connected component only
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
		node_pos[ids[k]] = Vector2(k)
	for k in best:
		for nb in adj[k]:
			if not astar.are_points_connected(ids[k], ids[nb]):
				astar.connect_points(ids[k], ids[nb])

func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := astar.get_closest_point(from)
	var b := astar.get_closest_point(to)
	var path := astar.get_point_path(a, b)
	var out := PackedVector2Array([from])
	out.append_array(path)
	out.append(to)
	return out

# ------------------------------------------------------------------ parked aircraft at gates
func _parked() -> void:
	var i := 0
	for s in stands:
		i += 1
		if i % 3 != 0:
			continue
		var a: Array = AIRLINES[i % AIRLINES.size()]
		var ac := Aircraft.new()
		add_child(ac)
		ac.setup(a[2], a[3], i % 7 == 0)
		ac.position = Kit.P(s.p.x, s.p.y)
		ac.rotation.y = deg_to_rad(90.0 - s.hdg)
		for b in ac.beacon:
			b.visible = false
		ac.set_process(false)
		s.busy = true
		world.parked.append(ac)

# ------------------------------------------------------------------ spawning
func _new(dep: bool) -> Dictionary:
	var a: Array = AIRLINES[rng.randi() % AIRLINES.size()]
	var num := ""
	while true:
		num = str(rng.randi_range(100, 999))
		if not P.any(func(o): return o.num == num):
			break
	var wide := rng.randf() < 0.2
	var ac := Aircraft.new()
	add_child(ac)
	ac.setup(a[2], a[3], wide)
	var f := {ac = ac, cs = a[0] + num, tel = a[1], num = num, dep = dep, rw = DEP_RWY if dep else ARR_RWY,
		st = "", clr = false, v = 0.0, d = 0.0, alt = 0.0, vs = 0.0, pitch = 0.0, path = PackedVector2Array(), s = 0.0,
		pos = Vector2.ZERO, hdg = 0.0, wait = 0.0, timer = 0.0, airborne = 0.0, wide = wide, stand = null, called = false}
	P.append(f)
	return f

func spawn_arrival(at_d := -9000.0, cleared := false) -> void:
	if P.filter(func(o): return o.st == "final").size() >= 2:
		return
	var f := _new(false)
	f.st = "final"; f.d = at_d; f.v = 74.0; f.clr = cleared
	f.alt = (400.0 - at_d) * GS
	f.ac.set_landing_lights(true)
	_place_rwy(f, 0.0)
	say(f, "Munich Tower, %s, established ILS runway %s" % [f.tel + " " + spell(f.num), rwy_say(f.rw)])
	changed.emit()

func spawn_departure(start_taxiing := false) -> void:
	var free := stands.filter(func(s): return not s.busy)
	if free.is_empty():
		return
	var s: Dictionary = free[rng.randi() % free.size()]
	var f := _new(true)
	f.stand = s; s.busy = true
	f.pos = s.p; f.hdg = deg_to_rad(90.0 - s.hdg)
	f.st = "pushback"; f.timer = 0.0
	if start_taxiing:
		_start_taxi_out(f)
	_place_ground(f)
	changed.emit()

func _hold_point(rw: String) -> Vector2:
	var r: Dictionary = world.RW[rw]
	var side := -95.0 if rw == "26L" else 95.0
	return Vector2(r.x + r.ux * 60.0 - r.uy * side, r.y + r.uy * 60.0 + r.ux * side)

func _start_taxi_out(f: Dictionary) -> void:
	f.st = "taxi_out"
	f.path = route(f.pos, _hold_point(f.rw))
	f.s = 0.0
	if f.stand:
		f.stand.busy = false

# ------------------------------------------------------------------ commands
func command(f: Dictionary, c: String) -> void:
	match c:
		"land":
			if f.st != "final":
				return say(f, "Unable, we are not on final")
			f.clr = true
			say(f, "Cleared to land runway " + rwy_say(f.rw))
		"lineup":
			if f.st != "hold":
				return say(f, "Unable, not at the holding point" if f.st == "taxi_out" else "Unable")
			if runway_busy(f.rw, f):
				scored.emit(-50)
			_begin_lineup(f)
			say(f, "Lining up and waiting runway " + rwy_say(f.rw))
		"takeoff":
			if not f.st in ["hold", "lineup", "lined"]:
				return say(f, "Unable")
			var arr := P.any(func(o): return o.st == "final" and o.rw == f.rw and o.d > -1500.0)
			if runway_busy(f.rw, f) or arr:
				scored.emit(-50)
				return say(f, "Negative, runway is not clear")
			f.clr = true
			if f.st == "hold":
				_begin_lineup(f)
			say(f, "Cleared for takeoff runway " + rwy_say(f.rw))
		"go":
			if f.st != "final":
				return say(f, "Unable")
			_go_around(f)
			say(f, "Going around")
	changed.emit()

func runway_busy(rw: String, me: Dictionary) -> bool:
	return P.any(func(o): return o != me and o.rw == rw and o.st in ["lineup", "lined", "takeoff", "rollout"])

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

func _go_around(f: Dictionary) -> void:
	f.st = "goaround"; f.timer = 0.0

# ------------------------------------------------------------------ simulation
func step(dt: float) -> void:
	for f in P.duplicate():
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
				_go_around(f); say(f, "No landing clearance, going around"); scored.emit(-25); return
			if f.d > -900.0 and runway_busy(f.rw, f):
				_go_around(f); say(f, "Runway occupied, going around"); scored.emit(-50); return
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
			_place_rwy(f, 0.0)
		"rollout":
			f.pitch = move_toward(f.pitch, 0.0, 1.4 * dt)       # derotation, nose gear down
			var decel := 2.6 if f.v > 30.0 else 1.4
			f.v = maxf(f.v - decel * dt, 14.0)
			f.d += f.v * dt
			_place_rwy(f, 0.0)
			if f.v <= 14.0:
				_vacate(f)
		"vacate", "taxi_in", "taxi_out", "lineup":
			var spd := 14.0 if f.st == "vacate" else (6.0 if f.st == "lineup" else 11.0)
			if f.st != "lineup" and _blocked(f):
				f.wait += dt
				if f.wait < 15.0:
					f.v = move_toward(f.v, 0.0, 3.0 * dt)
					_place_ground(f)
					return
			else:
				f.wait = 0.0
			var turn := _turniness(f)
			f.v = move_toward(f.v, spd * lerpf(1.0, 0.45, turn), 2.0 * dt)
			if _advance(f, f.v * dt):
				match f.st:
					"vacate":
						var free := stands.filter(func(s): return not s.busy)
						if free.is_empty():
							_remove(f); return
						var s: Dictionary = free[rng.randi() % free.size()]
						s.busy = true; f.stand = s
						var behind: Vector2 = s.p - Vector2(cos(deg_to_rad(90.0 - s.hdg)), sin(deg_to_rad(90.0 - s.hdg))) * 45.0
						f.path = route(f.pos, behind); f.path.append(s.p); f.s = 0.0
						f.st = "taxi_in"; f.ac.set_landing_lights(false)
						say(f, "Runway vacated, taxiing to stand " + s.name)
					"taxi_in":
						f.st = "parked"; f.timer = 0.0; f.v = 0.0
					"taxi_out":
						f.st = "hold"; f.v = 0.0
						say(f, "Tower, %s, holding short runway %s, ready for departure" % [f.tel + " " + spell(f.num), rwy_say(f.rw)])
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
			var a: float = 2.3 - f.v * 0.009
			f.v += a * dt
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
			_place_rwy(f, 0.0)
			if f.d > r.len + 7000.0:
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
			_place_rwy(f, 0.0)
			if f.d > r.len + 6000.0:
				_remove(f)
		"pushback":
			f.timer += dt
			if f.timer > 6.0:
				var back: float = minf(f.timer - 6.0, 40.0) * 0.0
				f.v = -1.4
				var dir := Vector2(cos(f.hdg), sin(f.hdg))
				f.pos += dir * f.v * dt
				f.hdg += dt * 0.035 * (1.0 if f.num.to_int() % 2 == 0 else -1.0)
				if f.timer > 40.0:
					_start_taxi_out(f)
					say(f, "Pushback complete, taxiing to holding point runway " + rwy_say(f.rw))
			_place_ground(f)
		"parked":
			f.timer += dt
			if f.timer > 90.0:
				if f.stand:
					f.stand.busy = false
				_remove(f)
		"hold":
			_place_ground(f)

func _vacate(f: Dictionary) -> void:
	var r: Dictionary = world.RW[f.rw]
	var side := 1.0 if f.rw == "26R" else -1.0   # toward the terminals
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

func _blocked(f: Dictionary) -> bool:
	var dir := Vector2(cos(f.hdg), sin(f.hdg))
	for o in P:
		if o == f or o.alt > 1.0 or o.st in ["final", "goaround", "parked"]:
			continue
		var d: Vector2 = o.pos - f.pos
		var l := d.length()
		if l < 75.0 and l > 0.1 and d.normalized().dot(dir) > 0.75:
			return true
	return false

func _place_rwy(f: Dictionary, side: float) -> void:
	var r: Dictionary = world.RW[f.rw]
	f.pos = Vector2(r.x + r.ux * f.d - r.uy * side, r.y + r.uy * f.d + r.ux * side)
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
	f.ac.queue_free()
	P.erase(f)
	changed.emit()

# ------------------------------------------------------------------ radio
const DIG := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner"]
static func spell(s: String) -> String:
	var out := []
	for ch in s:
		out.append(DIG[ch.to_int()] if ch >= "0" and ch <= "9" else ch)
	return " ".join(out)

static func rwy_say(n: String) -> String:
	return spell(n.substr(0, 2)) + (" right" if n.ends_with("R") else " left")

func say(f: Dictionary, msg: String) -> void:
	radio.emit(f.cs, msg)

func find(text: String) -> Dictionary:
	var s := " " + text.to_lower() + " "
	for f in P:
		if s.contains(f.num) or s.contains(f.cs.to_lower()):
			return f
	return {}

## Parse a typed transmission such as "Lufthansa 456 cleared to land runway 26 right".
func parse(raw: String, selected: Dictionary) -> String:
	var s := " " + raw.to_lower().replace(".", " ").replace(",", " ").replace("-", " ") + " "
	var words := {"zero": "0", "one": "1", "two": "2", "three": "3", "tree": "3", "four": "4", "five": "5", "fife": "5",
		"six": "6", "seven": "7", "eight": "8", "nine": "9", "niner": "9"}
	for w in words:
		s = s.replace(" " + w + " ", " " + words[w] + " ")
	var re := RegEx.create_from_string("(\\d)\\s+(?=\\d)")
	s = re.sub(s, "$1", true)
	var f := {}
	var nums := RegEx.create_from_string("\\d+").search_all(s)
	for m in nums:
		for o in P:
			if m.get_string().ends_with(o.num):
				f = o
	if f.is_empty() and not selected.is_empty() and P.has(selected):
		f = selected
	if f.is_empty():
		return "(no aircraft with that callsign)"
	var c := ""
	if RegEx.create_from_string("go\\s*around").search(s): c = "go"
	elif RegEx.create_from_string("line\\s*up").search(s): c = "lineup"
	elif RegEx.create_from_string("take\\s*off").search(s): c = "takeoff"
	elif s.contains("land"): c = "land"
	if c == "":
		say(f, "Say again")
		return ""
	var rm := RegEx.create_from_string("(08|26)\\s*(right|left|r|l)\\b").search(s)
	if rm and c != "go":
		var rw := rm.get_string(1) + rm.get_string(2).substr(0, 1).to_upper()
		if rw != f.rw:
			say(f, "Confirm runway? We are for runway " + rwy_say(f.rw))
			return ""
	command(f, c)
	return ""
