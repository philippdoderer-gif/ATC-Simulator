## Center/approach radar simulation: arrivals from the entry fixes, vectors, ILS clearance, hand-off to Tower;
## departures from Tower climbing out to the exit fixes; separation monitoring (3 NM / 1000 ft).
class_name Center
extends Node

signal changed
signal radio(callsign: String, text: String, ctl: String)
signal scored(points: int)

const NM := 1852.0
const KT := 0.5144
var traffic: Traffic
var world: World
var C: Array = []            # radar flights
var ent := {}
var ex := {}
var fixes := {}              # all named points incl. IF<rwy>
var rng := RandomNumberGenerator.new()
var conflict_pairs := {}
var trail_t := 0.0
var transition := 5000
var remote := false

func setup(t: Traffic, w: World) -> void:
	traffic = t
	world = w
	rng.randomize()
	ent = Cfg.fixes("ent")
	ex = Cfg.fixes("ex")
	fixes = ent.duplicate()
	fixes.merge(ex)
	for rw in Cfg.cfg().arr:
		var r: Dictionary = w.RW[rw]
		fixes["IF" + rw] = Vector2(r.x, r.y) - Vector2(r.ux, r.uy) * 20000.0
	transition = 6000 if Cfg.airport == "LHR" else 5000

static func course(r: Dictionary) -> float:
	return fposmod(rad_to_deg(atan2(r.ux, r.uy)), 360.0)

static func bearing(a: Vector2, b: Vector2) -> float:
	var d := b - a
	return fposmod(rad_to_deg(atan2(d.x, d.y)), 360.0)

static func alt_say(ft: float, ta: int) -> String:
	if ft >= ta + 1000:
		return "flight level " + Traffic.spell(str(int(round(ft / 100.0))))
	return "%d feet" % int(round(ft / 100.0) * 100)

# ------------------------------------------------------------------ spawning
func spawn_arrival(near := false) -> void:
	if traffic.routes.is_empty():
		return
	var names := ent.keys()
	var fx: String = names[rng.randi() % names.size()]
	var p: Vector2 = ent[fx]
	if near:
		var r0: Dictionary = world.RW[Cfg.cfg().arr[0]]
		var u := Vector2(r0.ux, r0.uy)
		p = Vector2(r0.x, r0.y) - u * (24000.0 + C.size() * 9000.0) + Vector2(-u.y, u.x) * 14000.0 * (1.0 if C.size() % 2 == 0 else -1.0)
		fx = ""
	for o in C:
		if o.pos.distance_to(p) < 16000.0:
			return
	var rt: Array = traffic.routes[rng.randi() % traffic.routes.size()]
	var al: Array = Cfg.AIRLINES[rt[1]]
	var wide := rng.randf() < 0.22
	var types: PackedStringArray = String(al[2] if wide else al[1]).split(",")
	var typ: String = types[rng.randi() % types.size()]
	var num := str(rng.randi_range(100, 999))
	var list: Array = Cfg.cfg().arr
	var rw: String = list[rng.randi() % list.size()]
	var f := {cs = rt[1] + num, al = rt[1], tel = al[0], num = num, typ = typ, wide = Cfg.WIDE.has(typ), other = rt[0], dep = false,
		rw = rw, pos = p, alt = float(rng.randi_range(10, 14) * 1000), hdg = 0.0, spd = 280.0, ta = 0.0, th = -1.0, ts = 280.0,
		dct = "IF" + rw, cleared = false, ils = false, twr = false, ctl = "C", st = "in", rc = false, trail = [], orbit = false,
		exit = "", conflict = false, clr = false, called = 0.0, ask = 0.0, passed = false, seq = rng.randi()}
	if near:
		f.alt = 6000.0; f.spd = 220.0; f.ts = 220.0; f.rw = Cfg.cfg().arr[0]; f.dct = "IF" + f.rw
	f.ta = f.alt
	f.hdg = bearing(p, fixes[f.dct])
	C.append(f)
	say(f, "%s Radar, %s, %s, %s" % [Cfg.cfg().name, Traffic.call_say(f), alt_say(f.alt, transition), ("inbound " + fx) if fx != "" else "on downwind"])
	changed.emit()

func add_departure(t: Dictionary) -> void:
	var r: Dictionary = world.RW[t.rw]
	var names := ex.keys()
	var f := {cs = t.cs, al = t.al, tel = t.tel, num = t.num, typ = t.typ, wide = t.wide, other = t.other, dep = true, rw = t.rw,
		pos = t.pos, alt = t.alt * 3.281, hdg = course(r), spd = 170.0, ta = 5000.0, th = course(r), ts = 250.0, dct = "",
		cleared = false, ils = false, twr = false, ctl = "C", st = "dep", rc = false, trail = [], orbit = false,
		exit = names[rng.randi() % names.size()], conflict = false, clr = false, called = 0.0, ask = 0.0, passed = false, seq = 0}
	if t.other != "":
		f.exit = names[abs(t.other.hash()) % names.size()]
	C.append(f)
	say(f, "%s Radar, %s, passing %s climbing %s, departing via %s" % [Cfg.cfg().name, Traffic.call_say(f), alt_say(f.alt, transition), alt_say(5000, transition), f.exit])
	changed.emit()

func add_missed(t: Dictionary) -> void:
	var r: Dictionary = world.RW[t.rw]
	var f := {cs = t.cs, al = t.al, tel = t.tel, num = t.num, typ = t.typ, wide = t.wide, other = t.other, dep = false, rw = t.rw,
		pos = t.pos, alt = t.alt * 3.281, hdg = course(r), spd = 160.0, ta = 3000.0 if Cfg.airport != "LHR" else 4000.0, th = course(r), ts = 200.0, dct = "",
		cleared = false, ils = false, twr = false, ctl = "C", st = "in", rc = true, trail = [], orbit = false, exit = "", conflict = false, clr = false, called = 0.0, ask = 0.0, passed = false, seq = 0}
	C.append(f)
	say(f, "%s Radar, %s, missed approach, climbing %s" % [Cfg.cfg().name, Traffic.call_say(f), alt_say(f.ta, transition)])
	changed.emit()

# ------------------------------------------------------------------ simulation
func step(dt: float) -> void:
	if remote:
		for f in C:
			var h := deg_to_rad(f.hdg)
			f.pos += Vector2(sin(h), cos(h)) * f.spd * KT * dt
		return
	trail_t += dt
	var mark := trail_t > 4.0
	if mark:
		trail_t = 0.0
	for f in C.duplicate():
		_fly(f, dt)
		if mark:
			f.trail.push_front(f.pos)
			if f.trail.size() > 6:
				f.trail.pop_back()
	_separation(dt)

## AI radar controller, used when nobody works Center
func _ai(f: Dictionary) -> void:
	if traffic.mine("C"):
		return
	f.rc = true
	if f.dep:
		if f.alt > 2500.0:
			f.ta = 11000.0; f.ts = 280.0
			if f.dct == "" and not f.passed and ex.has(f.exit): f.dct = f.exit
		if f.alt >= 9500.0 and f.pos.length() > 25000.0:
			_remove(f)
		return
	var fp: Vector2 = fixes["IF" + f.rw]
	var d: float = f.pos.distance_to(fp)
	if not f.cleared:
		if f.dct == "" or not f.dct.begins_with("IF"):
			f.dct = "IF" + f.rw
		f.ta = 7000.0 if d > 35000.0 else (4000.0 if Cfg.airport != "LHR" else 5000.0)
		f.ts = 250.0 if d > 30000.0 else 210.0
		# sequence: nearest uncleared arrival to the IF goes first, once the previous one has moved on
		var first := true
		var gap_ok := true
		for o in C:
			if o == f or o.dep or o.rw != f.rw:
				continue
			if not o.cleared and o.pos.distance_to(fp) < d:
				first = false
			if o.cleared and o.pos.distance_to(f.pos) < 7000.0 and absf(o.alt - f.alt) < 1500.0:
				gap_ok = false
			if o.cleared and not o.ils and o.pos.distance_to(fp) < 4000.0:
				gap_ok = false
		if not first:
			f.ts = 200.0 if d > 20000.0 else 180.0
			if d < 14000.0:
				f.orbit = true
		elif d < 24000.0 and gap_ok:
			f.orbit = false
			f.cleared = true
		elif d < 14000.0:
			f.orbit = true
	if f.ils:
		f.twr = true

func _fly(f: Dictionary, dt: float) -> void:
	f.ask += dt
	_ai(f)
	if not C.has(f):
		return
	var r: Dictionary = world.RW[f.rw]
	var thr := Vector2(r.x, r.y)
	var u := Vector2(r.ux, r.uy)
	var rel: Vector2 = f.pos - thr
	var along := rel.dot(u)
	var cross := rel.dot(Vector2(-u.y, u.x))
	var crs := course(r)
	# lateral
	if f.ils:
		f.th = fposmod(crs + clampf(cross * 0.03, -25.0, 25.0), 360.0)
	elif f.cleared and f.dct.begins_with("IF"):
		if along < -14000.0:
			# intercept the localizer at up to 40 degrees
			f.th = fposmod(crs + clampf(cross * 0.012, -40.0, 40.0), 360.0)
		else:
			# too close in or on the wrong side: go out to the IF first
			f.th = bearing(f.pos, thr - u * 21000.0)
	elif f.dct != "" and fixes.has(f.dct):
		var fp: Vector2 = fixes[f.dct]
		if f.pos.distance_to(fp) < 1500.0:
			if f.dct.begins_with("IF") and not f.cleared:
				f.orbit = true
			f.th = f.hdg
			if not f.dct.begins_with("IF"):
				f.dct = ""
				f.passed = true
		else:
			f.th = bearing(f.pos, fp)
	if f.orbit and not f.cleared:
		f.th = fposmod(f.hdg + 30.0, 360.0)
	if f.th >= 0.0:
		var diff := wrapf(f.th - f.hdg, -180.0, 180.0)
		f.hdg = fposmod(f.hdg + clampf(diff, -3.0 * dt, 3.0 * dt), 360.0)
	# ILS capture
	if f.cleared and not f.ils and along < -2500.0 and along > -40000.0 and absf(cross) < 1200.0 and absf(wrapf(f.hdg - crs, -180.0, 180.0)) < 60.0:
		f.ils = true; f.orbit = false; f.dct = ""
		say(f, "Established localizer runway " + Traffic.rwy_say(f.rw))
		changed.emit()
	# vertical
	if f.ils:
		var gs := (300.0 - along) * Traffic.GS * 3.281 + 50.0
		f.ta = minf(f.ta, gs) if f.alt >= gs - 50.0 else f.ta
		if f.alt >= gs - 50.0:
			f.alt = move_toward(f.alt, gs, 40.0 * dt)
		f.ts = minf(f.ts, 160.0)
	else:
		var rate := 42.0 if f.ta > f.alt else 33.0
		f.alt = move_toward(f.alt, f.ta, rate * dt)
	f.spd = move_toward(f.spd, f.ts, 1.2 * dt)
	var h := deg_to_rad(f.hdg)
	f.pos += Vector2(sin(h), cos(h)) * f.spd * KT * dt
	# hand-off to tower on final
	if f.ils and -along < 9000.0:
		if not f.twr and -along > 6000.0:
			pass
		elif not f.twr:
			scored.emit(-20)
			say(f, "Switching to tower")
			_to_tower(f, along)
			return
		else:
			_to_tower(f, along)
			return
	# departures
	if f.dep:
		var dist: float = f.pos.length()
		if f.ask > 8.0 and not f.rc and f.called < 1.0:
			f.called = 1.0
		if dist > 130000.0:
			scored.emit(-30)
			radio.emit(f.cs, "(left the sector without hand-off)", "C")
			_remove(f)
	elif f.pos.length() > 160000.0:
		_remove(f)

func _to_tower(f: Dictionary, along: float) -> void:
	var at := along
	traffic.spawn_arrival(at, false, f)
	_remove(f)
	scored.emit(10)

func _separation(dt: float) -> void:
	var now := {}
	for f in C:
		f.conflict = false
	for i in C.size():
		for j in range(i + 1, C.size()):
			var a: Dictionary = C[i]; var b: Dictionary = C[j]
			var lim := 4630.0 if a.ils and b.ils and a.rw == b.rw else 5556.0
			if a.pos.distance_to(b.pos) < lim and absf(a.alt - b.alt) < 950.0:
				a.conflict = true; b.conflict = true
				var k: String = a.cs + b.cs
				now[k] = true
				if not conflict_pairs.has(k) and traffic.mine("C"):
					scored.emit(-100)
					radio.emit("STCA", "Separation lost: %s / %s" % [a.cs, b.cs], "C")
	conflict_pairs = now

func _remove(f: Dictionary) -> void:
	C.erase(f)
	changed.emit()

func say(f: Dictionary, msg: String) -> void:
	radio.emit(f.cs, msg, "C")

# ------------------------------------------------------------------ instructions
## e.g. "DLH123 turn left heading 250 descend 5000 speed 210", "direct ROKIL", "cleared ILS", "contact tower"
func parse(raw: String, selected: Dictionary, role := "") -> String:
	var s := " " + raw.to_lower().replace(",", " ").replace(".", " ") + " "
	var f := {}
	for o in C:
		if s.contains(o.cs.to_lower()) or s.contains(" " + o.num.to_lower() + " "):
			f = o
	if f.is_empty() and not selected.is_empty() and C.has(selected):
		f = selected
	if f.is_empty():
		return "?"
	if not Cfg.ROLES[role if role != "" else Cfg.position].has("C"):
		return "(that aircraft is with the radar controller)"
	var parts := []
	var m: RegExMatch
	if s.contains("radar contact") or s.contains("identified"):
		f.rc = true; parts.append("radar contact"); scored.emit(3)
	m = RegEx.create_from_string("(?:direct|proceed)\\s+(?:to\\s+)?([a-z0-9]{2,6})").search(s)
	if m:
		var name := m.get_string(1).to_upper()
		if fixes.has(name):
			f.dct = name; f.orbit = false; f.ils = false; f.th = -1.0
			parts.append("direct " + name)
		else:
			parts.append("unable, unknown point " + name)
	m = RegEx.create_from_string("heading\\s+(\\d{1,3})").search(s)
	if m:
		f.th = fposmod(float(m.get_string(1)), 360.0); f.dct = ""; f.orbit = false; f.ils = false
		var turn := "left" if wrapf(f.th - f.hdg, -180.0, 180.0) < 0.0 else "right"
		if s.contains("left"): turn = "left"
		if s.contains("right"): turn = "right"
		parts.append("%s heading %03d" % [turn, int(f.th)])
	m = RegEx.create_from_string("(?:flight level|fl)\\s*(\\d{2,3})").search(s)
	var alt := -1.0
	if m:
		alt = float(m.get_string(1)) * 100.0
	else:
		m = RegEx.create_from_string("(?:climb|descend|altitude|maintain)(?:\\s+and\\s+maintain)?(?:\\s+to)?\\s+(\\d{3,5})").search(s)
		if m:
			alt = float(m.get_string(1))
	if alt > 0.0:
		if f.ils:
			parts.append("unable, established on the localizer")
		else:
			alt = clampf(round(alt / 100.0) * 100.0, 2000.0, 41000.0)
			parts.append(("climb " if alt > f.alt else "descend ") + alt_say(alt, transition))
			f.ta = alt
	m = RegEx.create_from_string("speed\\s+(\\d{3})").search(s)
	if m:
		f.ts = clampf(float(m.get_string(1)), 140.0, 340.0)
		parts.append("speed %d knots" % int(f.ts))
	if RegEx.create_from_string("cleared\\s+(?:for\\s+)?(?:the\\s+)?ils").search(s) and not f.dep:
		f.cleared = true; f.orbit = false
		parts.append("cleared ILS runway " + Traffic.rwy_say(f.rw))
	if s.contains("contact tower") and not f.dep:
		if f.ils:
			f.twr = true; parts.append("contact tower"); scored.emit(5)
		else:
			parts.append("unable, not established")
	if (s.contains("next sector") or s.contains("contact radar") or s.contains("contact center")) and f.dep:
		if f.alt >= 9500.0 and f.pos.length() > 25000.0:
			parts.append("contact next sector, goodbye")
			say(f, ", ".join(parts))
			scored.emit(40)
			_remove(f)
			return ""
		parts.append("unable, too early for hand-off")
	if parts.is_empty():
		say(f, "Say again")
	else:
		say(f, ", ".join(parts).capitalize() if false else ", ".join(parts))
		scored.emit(1)
	changed.emit()
	return ""

# ------------------------------------------------------------------ multiplayer snapshots
const KEYS := ["cs", "al", "tel", "num", "typ", "wide", "other", "dep", "rw", "alt", "hdg", "spd", "ta", "th", "ts", "dct", "cleared", "ils", "twr", "rc", "orbit", "exit", "conflict"]

func snapshot() -> Array:
	var out := []
	for f in C:
		var a := []
		for k in KEYS:
			a.append(snappedf(f[k], 0.1) if f[k] is float else f[k])
		a.append([snappedf(f.pos.x, 1.0), snappedf(f.pos.y, 1.0)])
		var tr := []
		for p in f.trail:
			tr.append([snappedf(p.x, 10.0), snappedf(p.y, 10.0)])
		a.append(tr)
		out.append(a)
	return out

func apply(arr: Array) -> void:
	var seen := {}
	for a in arr:
		var f: Dictionary = {}
		for o in C:
			if o.cs == a[0]:
				f = o
		if f.is_empty():
			f = {ctl = "C", st = "", clr = false, called = 0.0, ask = 0.0}
			C.append(f)
		for i in KEYS.size():
			f[KEYS[i]] = a[i]
		var pp: Array = a[KEYS.size()]
		f.pos = Vector2(pp[0], pp[1])
		f.trail = []
		for p in a[KEYS.size() + 1]:
			f.trail.append(Vector2(p[0], p[1]))
		seen[f.cs] = true
	for f in C.duplicate():
		if not seen.has(f.cs):
			C.erase(f)
	changed.emit()
