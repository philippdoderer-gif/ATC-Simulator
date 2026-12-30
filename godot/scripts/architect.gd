## Builds the airport's real buildings from OpenStreetMap data (data/<ap>_bld.json, see tools/osm_buildings.py):
## footprints, heights, storeys and roof shapes, turned into architecture per building type —
## glass terminals with roof overhangs and jet bridges, hangars with barrel roofs and door leaves, open-deck car parks
## with cars, industrial sheds with roller doors, offices with ribbon windows, houses with pitched tiled roofs,
## canopies on columns, tanks, parapets and rooftop plant.
class_name Architect
extends Node3D

var world: World
var walls := Kit.new()
var roofs := Kit.new()
var detail := Kit.new()
var glass := Kit.new()
var rng := RandomNumberGenerator.new()
var cars: Array = []            # [Transform3D, Color]
var terminals: Array = []       # PackedVector2Array outlines for jet bridges
var tower_xy := Vector2.ZERO
var uk := false
var mats: Array = []

const PAL := {
	"office": ["#d9d4c8", "#c4c7c9", "#e6e2d8", "#a9a39a", "#8e9499", "#b9b2a4"],
	"residential": ["#ece6d8", "#e2d6c0", "#d8d2c8", "#f0ece2", "#e9dfcf"],
	"house": ["#f2ede2", "#e8dcc6", "#f4efe6", "#efe4d0"],
	"brick": ["#8a5a44", "#9a6a50", "#7a4c3a", "#a37458"],
	"industrial": ["#c6cbcf", "#aeb6bd", "#d8dadb", "#8f9ba6", "#b8c0b0", "#9fa8b2"],
	"hangar": ["#dfe3e6", "#c9d0d6", "#e8eaeb"],
	"flat": ["#7e8081", "#8d8f8f", "#6f7275", "#93918b"],
	"tiles": ["#9b4a33", "#a5553a", "#7d3e2c", "#8a4430", "#4a4b4e"],
	"tiles_uk": ["#5a5550", "#4a4d52", "#6b4a3a", "#56514c"],
}

func build(w: World, data: Dictionary) -> void:
	world = w
	uk = Cfg.airport == "LHR"
	rng.seed = 7
	var c: Dictionary = Cfg.cfg()
	tower_xy = c.tower
	for k: Kit in [walls, roofs, detail, glass]:
		k.with_color = true
	walls.with_uv2 = true
	roofs.with_uv2 = true
	for b in data.b:
		if b.c == "terminal":
			terminals.append(_pts(b.p))
	for b in data.b:
		_building(b)
	_jet_bridges(data.get("jb", []))
	var fm := Kit.shader_mat("res://shaders/facade.gdshader")
	var rm := Kit.shader_mat("res://shaders/roof.gdshader")
	world.mats_night.append(fm); world.mats_wet.append(fm); world.mats_wet.append(rm)
	for pair in [["plaster", "white_plaster_rough_02"], ["brick", "brick_wall_02"], ["metal", "corrugated_iron_02"], ["conc", "precast_concrete_wall"]]:
		fm.set_shader_parameter(pair[0] + "_d", World.tex(pair[1], "diff"))
		fm.set_shader_parameter(pair[0] + "_n", World.tex(pair[1], "nor"))
	fm.set_shader_parameter("use_tex", 1.0)
	for pair in [["tiles", "clay_roof_tiles_02"], ["slate", "roof_slates_02"], ["gravel", "tarred_gravel"]]:
		rm.set_shader_parameter(pair[0] + "_d", World.tex(pair[1], "diff"))
		rm.set_shader_parameter(pair[0] + "_n", World.tex(pair[1], "nor"))
	rm.set_shader_parameter("use_tex", 1.0)
	Kit.mi(self, walls.mesh(), fm)
	Kit.mi(self, roofs.mesh(), rm)
	var dm := StandardMaterial3D.new()
	dm.vertex_color_use_as_albedo = true
	dm.roughness = 0.55
	dm.metallic = 0.15
	Kit.mi(self, detail.mesh(), dm)
	if not glass.v.is_empty():
		var gm := StandardMaterial3D.new()
		gm.vertex_color_use_as_albedo = true
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.roughness = 0.05
		gm.metallic = 0.6
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		Kit.mi(self, glass.mesh(), gm, false)
	_cars()

# ------------------------------------------------------------------ helpers
static func _pts(flat: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in range(0, flat.size() - 1, 2):
		p.append(Vector2(flat[i], flat[i + 1]))
	if _area(p) < 0.0:
		p.reverse()
	return p

static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return a * 0.5

func _col(hex: String) -> Color:
	return Color.html(hex)

func _pick(key: String, seed: float) -> Color:
	var arr: Array = PAL[key]
	return Color.html(arr[int(seed * 997.0) % arr.size()])

## walls of one ring (CCW = outer, CW = hole) from z0 to z1
func _ring(p: PackedVector2Array, z0: float, z1: float, kit: Kit, uvz := true) -> void:
	var run := 0.0
	for i in p.size():
		var a := p[i]; var b := p[(i + 1) % p.size()]
		var d := b - a
		var l := d.length()
		if l < 0.05:
			continue
		var out := Vector3(d.y, 0.0, d.x).normalized()     # map (d.y, -d.x) -> godot (x, 0, -y)
		var v0 := z0 if uvz else 0.0
		var v1 := z1 if uvz else z1 - z0
		kit.quad(Kit.P(a.x, a.y, z0), Kit.P(b.x, b.y, z0), Kit.P(b.x, b.y, z1), Kit.P(a.x, a.y, z1), out,
			Vector2(run, v0), Vector2(run + l, v0), Vector2(run + l, v1), Vector2(run, v1))
		run += l

## filled polygon (with holes) at height z
func _fill(p: PackedVector2Array, holes: Array, z: float, kit: Kit, down := false) -> void:
	var poly := p
	for h in holes:
		poly = _keyhole(poly, h)
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		poly = p
		idx = Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		return
	var nrm := Vector3.DOWN if down else Vector3.UP
	for i in range(0, idx.size(), 3):
		var a := poly[idx[i]]; var b := poly[idx[i + 1]]; var c := poly[idx[i + 2]]
		kit.tri(Kit.P(a.x, a.y, z), Kit.P(b.x, b.y, z), Kit.P(c.x, c.y, z), nrm, nrm, nrm, a, b, c)

static func _keyhole(outer: PackedVector2Array, hole: PackedVector2Array) -> PackedVector2Array:
	if hole.size() < 3:
		return outer
	var h := hole.duplicate()
	if _area(h) > 0.0:
		h.reverse()
	var hi := 0
	for i in h.size():
		if h[i].x > h[hi].x:
			hi = i
	var ri := 0
	var best := INF
	for i in outer.size():
		var d := outer[i].distance_squared_to(h[hi])
		if d < best:
			best = d; ri = i
	var out := PackedVector2Array()
	for i in ri + 1:
		out.append(outer[i])
	for k in h.size() + 1:
		out.append(h[(hi + k) % h.size()])
	for i in range(ri, outer.size()):
		out.append(outer[i])
	return out

## minimum-area oriented rectangle: centre, long axis, length, width, fill ratio
static func _obb(p: PackedVector2Array) -> Dictionary:
	var hull := Geometry2D.convex_hull(p)
	var best := {}
	var ba := INF
	for i in hull.size() - 1:
		var e := (hull[i + 1] - hull[i])
		if e.length() < 0.01:
			continue
		var ax := e.normalized()
		var pr := Vector2(-ax.y, ax.x)
		var mn := Vector2(INF, INF); var mx := Vector2(-INF, -INF)
		for q in hull:
			var t := Vector2(q.dot(ax), q.dot(pr))
			mn = mn.min(t); mx = mx.max(t)
		var a := (mx.x - mn.x) * (mx.y - mn.y)
		if a < ba:
			ba = a
			var cc := (mn + mx) * 0.5
			best = {c = ax * cc.x + pr * cc.y, ax = ax, L = mx.x - mn.x, W = mx.y - mn.y}
	if best.is_empty():
		return {}
	if best.W > best.L:
		var t: float = best.L; best.L = best.W; best.W = t
		best.ax = Vector2(-best.ax.y, best.ax.x)
	best.fill = absf(_area(p)) / maxf(ba, 0.01)
	return best

func _inside(p: PackedVector2Array, q: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(q, p)

func _inner(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var r := Geometry2D.offset_polygon(p, -d, Geometry2D.JOIN_MITER)
	var best := PackedVector2Array()
	for q in r:
		if absf(_area(q)) > absf(_area(best)):
			best = q
	if not best.is_empty() and _area(best) < 0.0:
		best.reverse()
	return best

func _outer(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var r := Geometry2D.offset_polygon(p, d, Geometry2D.JOIN_MITER)
	if r.is_empty():
		return p
	var best: PackedVector2Array = r[0]
	for q in r:
		if absf(_area(q)) > absf(_area(best)):
			best = q
	if _area(best) < 0.0:
		best.reverse()
	return best

## a box in map space: centre (x, y), base z, size (along, across, height), heading angle of "along"
func _mbox(kit: Kit, c: Vector2, z: float, s: Vector3, ang: float) -> void:
	kit.box(Kit.P(c.x, c.y, z + s.z * 0.5), Vector3(s.x, s.z, s.y), ang)

# ------------------------------------------------------------------ one building
func _building(b: Dictionary) -> void:
	var p := _pts(b.p)
	if p.size() < 3:
		return
	var holes := []
	for h in b.get("h", []):
		var hp := _pts(h)
		hp.reverse()
		holes.append(hp)
	var cls: String = b.c
	var z0: float = b.z0
	var z1: float = b.z1
	var area := absf(_area(p))
	# our own hand-built control tower replaces the OSM one
	if _inside(p, tower_xy) or (cls == "tower" and p[0].distance_to(tower_xy) < 120.0):
		return
	var seed := fmod(absf(p[0].x * 0.137 + p[0].y * 0.071), 1.0)
	var lv: float = b.get("lv", 0.0)
	var roof: String = b.r
	var rh: float = b.rh
	match cls:
		"parking":
			_parking(p, holes, z0, z1, lv, b, seed); return
		"canopy":
			_canopy(p, holes, z0, z1, area, b, seed); return
		"tank":
			_tank(p, z0, z1, roof, rh, b, seed); return
	var style := 0
	var lh := 3.0
	var wc: Color
	var flat_kind := 0
	var pitched_kind := 1
	var rc: Color = _pick("flat", seed)
	match cls:
		"terminal":
			style = 2; lh = 5.0 if lv <= 0.0 else clampf((z1 - z0) / lv, 3.5, 7.0)
			wc = Color(0.80, 0.82, 0.84); flat_kind = 2; rc = Color(0.72, 0.74, 0.76)
		"office":
			style = 1; lh = 3.6 if lv <= 0.0 else clampf((z1 - z0) / lv, 3.0, 4.5)
			wc = _pick("office", seed)
		"residential":
			style = 6 if uk else 0; lh = 3.0
			wc = _pick("brick" if uk else "residential", seed)
		"house":
			style = 6 if uk else 0; lh = 2.8
			wc = _pick("brick" if uk else "house", seed)
			rc = _pick("tiles_uk" if uk else "tiles", seed); pitched_kind = 3 if uk and seed > 0.5 else 1
		"shed":
			style = 0 if area < 60.0 else 3; lh = 3.0
			wc = _pick("house", seed) if style == 0 else _pick("industrial", seed)
			rc = _pick("tiles_uk" if uk else "tiles", seed) if area < 60.0 else _pick("flat", seed); pitched_kind = 1 if area < 60.0 else 2
		"industrial":
			style = 3; wc = _pick("industrial", seed); pitched_kind = 2
		"hangar":
			style = 3; wc = _pick("hangar", seed); pitched_kind = 2; rc = Color(0.62, 0.65, 0.68)
		"tower":
			style = 4; wc = Color(0.82, 0.82, 0.80)
		_:
			if area > 500.0 or z1 - z0 > 10.0:
				style = 3 if z1 - z0 < 14.0 else 1
				wc = _pick("industrial" if style == 3 else "office", seed)
				pitched_kind = 2
			else:
				style = 6 if uk else 0
				wc = _pick("brick" if uk else "house", seed)
				rc = _pick("tiles_uk" if uk else "tiles", seed)
	if b.has("wc"):
		wc = _col(b.wc)
	if b.has("rc"):
		rc = _col(b.rc)
	walls.color = Color(wc.r, wc.g, wc.b, seed)
	walls.u2 = Vector2(style, lh)
	var pitched := roof in ["gabled", "hipped", "pyramidal", "round", "skillion", "gambrel", "half-hipped", "mansard", "half_hipped"]
	var ob := _obb(p) if pitched else {}
	if pitched and (ob.is_empty() or ob.fill < 0.8 or rh <= 0.1):
		pitched = false
	var zw := z1 - rh if pitched else z1
	# walls (outer + courtyards)
	_ring(p, z0, zw, walls)
	for h in holes:
		_ring(h, z0, zw, walls)
	if cls == "hangar":
		_hangar_door(p, z0, zw, wc)
	if z0 > 0.5:
		detail.color = wc.darkened(0.3)
		_fill(p, holes, z0, detail, true)
	if pitched:
		roofs.color = Color(rc.r, rc.g, rc.b, seed)
		roofs.u2 = Vector2(pitched_kind, 0)
		_pitched(ob, roof, zw, z1, cls in ["house", "shed", "residential"], b.get("ro", ""))
		return
	# flat roof with parapet
	roofs.color = Color(rc.r, rc.g, rc.b, seed)
	roofs.u2 = Vector2(flat_kind, 0)
	var para := 0.0
	if area > 120.0 and cls not in ["shed", "house"]:
		para = 0.9 if cls != "terminal" else 1.4
	if cls == "terminal":
		_terminal_roof(p, holes, z1, area)
	elif para > 0.0:
		var inner := _inner(p, 0.35)
		detail.color = wc.darkened(0.08) if style != 2 else Color(0.74, 0.76, 0.78)
		_ring(p, zw, zw + para, detail, false)
		if inner.size() >= 3:
			var rev := inner.duplicate(); rev.reverse()
			_ring(rev, zw, zw + para, detail, false)
			_cap(p, inner, zw + para, detail)
			_fill(inner, holes, zw, roofs)
		else:
			_fill(p, holes, zw, roofs)
		if area > 700.0 and cls in ["office", "industrial", "generic", "hangar", "residential"]:
			_plant(inner if inner.size() >= 3 else p, zw, area, seed)
	else:
		_fill(p, holes, zw, roofs)

## top cap of a parapet between outer and inner ring
func _cap(outer: PackedVector2Array, inner: PackedVector2Array, z: float, kit: Kit) -> void:
	var poly := _keyhole(outer, inner)
	var idx := Geometry2D.triangulate_polygon(poly)
	for i in range(0, idx.size(), 3):
		var a := poly[idx[i]]; var bb := poly[idx[i + 1]]; var c := poly[idx[i + 2]]
		kit.tri(Kit.P(a.x, a.y, z), Kit.P(bb.x, bb.y, z), Kit.P(c.x, c.y, z), Vector3.UP, Vector3.UP, Vector3.UP)

## rooftop plant: air handling units, fans, lift overruns
func _plant(p: PackedVector2Array, z: float, area: float, seed: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(seed * 100000.0)
	var ob := _obb(p)
	if ob.is_empty():
		return
	var n := clampi(int(area / 1400.0), 1, 14)
	var ax: Vector2 = ob.ax
	var ang := atan2(-ax.y, ax.x)    # godot yaw for a box aligned with ax
	for i in n:
		var q: Vector2 = ob.c + ax * r.randf_range(-0.42, 0.42) * ob.L + Vector2(-ax.y, ax.x) * r.randf_range(-0.38, 0.38) * ob.W
		if not _inside(p, q):
			continue
		var s := Vector3(r.randf_range(2.5, 8.0), r.randf_range(1.8, 4.0), r.randf_range(1.2, 2.6))
		detail.color = Color(0.78, 0.79, 0.80) * r.randf_range(0.85, 1.05)
		_mbox(detail, q, z, s, ang)
		if r.randf() < 0.5:
			detail.color = Color(0.35, 0.36, 0.37)
			detail.cyl(Kit.P(q.x, q.y, z + s.z), Kit.P(q.x, q.y, z + s.z + 0.35), minf(s.x, s.y) * 0.32, 10)

## terminal: metal roof with a deep overhang and dark fascia, skylight strips
func _terminal_roof(p: PackedVector2Array, holes: Array, z: float, area: float) -> void:
	var ov := _outer(p, 3.0)
	detail.color = Color(0.86, 0.87, 0.88)
	_ring(ov, z, z + 1.3, detail, false)        # fascia
	_fill(ov, [], z, detail, true)               # soffit
	roofs.color = Color(0.70, 0.72, 0.74, 0.3)
	roofs.u2 = Vector2(2, 0)
	_fill(ov, holes, z + 1.3, roofs)
	# skylights along the long axis
	var ob := _obb(p)
	if ob.is_empty() or area < 3000.0:
		return
	var ax: Vector2 = ob.ax
	var pr := Vector2(-ax.y, ax.x)
	var ang := atan2(-ax.y, ax.x)
	var rows := clampi(int(ob.W / 40.0), 1, 4)
	for k in rows:
		var off: float = (float(k) + 0.5) / rows - 0.5
		var t := -0.45
		while t < 0.45:
			var q: Vector2 = ob.c + ax * t * ob.L + pr * off * ob.W
			if _inside(p, q):
				glass.color = Color(0.55, 0.70, 0.80, 0.55)
				_mbox(glass, q, z + 1.3, Vector3(minf(18.0, ob.L * 0.04), 4.0, 1.1), ang)
			t += 0.06

## hangar door on the long wall that faces the airfield
func _hangar_door(p: PackedVector2Array, z0: float, zw: float, wc: Color) -> void:
	var best := -1
	var score := -INF
	var c := Vector2.ZERO
	for q in p:
		c += q
	c /= p.size()
	var to_field := (world.center - c).normalized()
	for i in p.size():
		var a := p[i]; var b := p[(i + 1) % p.size()]
		var d := b - a
		if d.length() < 20.0:
			continue
		var out := Vector2(d.y, -d.x).normalized()
		var s := out.dot(to_field) * 0.5 + d.length() / 200.0
		if s > score:
			score = s; best = i
	if best < 0:
		return
	var a := p[best]; var b := p[(best + 1) % p.size()]
	var d := b - a
	var out := Vector2(d.y, -d.x).normalized()
	var dh := (zw - z0) * 0.82
	var m := 3.0
	var a2 := a + d.normalized() * m + out * 0.15
	var b2 := b - d.normalized() * m + out * 0.15
	walls.color = Color(wc.r * 0.92, wc.g * 0.92, wc.b * 0.95, 0.5)
	walls.u2 = Vector2(5, dh)
	var on := Vector3(out.x, 0, -out.y)
	var l := a2.distance_to(b2)
	walls.quad(Kit.P(a2.x, a2.y, z0), Kit.P(b2.x, b2.y, z0), Kit.P(b2.x, b2.y, z0 + dh), Kit.P(a2.x, a2.y, z0 + dh), on,
		Vector2(0, 0), Vector2(l, 0), Vector2(l, dh), Vector2(0, dh))
	# door header beam
	detail.color = Color(0.32, 0.34, 0.36)
	var mid := (a2 + b2) * 0.5 + out * 0.4
	_mbox(detail, mid, z0 + dh, Vector3(l + 2.0, 0.8, 1.2), atan2(-d.y, d.x))

## pitched roofs on (near-)rectangular footprints
func _pitched(ob: Dictionary, roof: String, zw: float, z1: float, overhang: bool, ro: String) -> void:
	var ax: Vector2 = ob.ax
	var L: float = ob.L
	var W: float = ob.W
	if ro == "across":
		ax = Vector2(-ax.y, ax.x); var t := L; L = W; W = t
	var pr := Vector2(-ax.y, ax.x)
	var c: Vector2 = ob.c
	var rh := z1 - zw
	var o := 0.45 if overhang else 0.0
	var slope := rh / maxf(W * 0.5, 0.1)
	var ze := zw - o * slope
	var hl := L * 0.5 + o
	var hw := W * 0.5 + o
	var M := func(a: float, b: float, z: float) -> Vector3:
		var q: Vector2 = c + ax * a + pr * b
		return Kit.P(q.x, q.y, z)
	var sl := sqrt(hw * hw + (z1 - ze) * (z1 - ze))
	match roof:
		"hipped", "half-hipped", "half_hipped", "mansard":
			var r := maxf(L * 0.5 - W * 0.5, 0.0)
			roofs.quad(M.call(-hl, -hw, ze), M.call(hl, -hw, ze), M.call(r, 0.0, z1), M.call(-r, 0.0, z1), _up(M, -hl, -hw, ze, hl, -hw, ze, r, 0.0, z1),
				Vector2(0, 0), Vector2(2 * hl, 0), Vector2(hl + r, sl), Vector2(hl - r, sl))
			roofs.quad(M.call(hl, hw, ze), M.call(-hl, hw, ze), M.call(-r, 0.0, z1), M.call(r, 0.0, z1), _up(M, hl, hw, ze, -hl, hw, ze, -r, 0.0, z1),
				Vector2(0, 0), Vector2(2 * hl, 0), Vector2(hl + r, sl), Vector2(hl - r, sl))
			roofs.ftri(M.call(-hl, hw, ze), M.call(-hl, -hw, ze), M.call(-r, 0.0, z1), Vector3.UP, Vector2(0, 0), Vector2(2 * hw, 0), Vector2(hw, sl))
			roofs.ftri(M.call(hl, -hw, ze), M.call(hl, hw, ze), M.call(r, 0.0, z1), Vector3.UP, Vector2(0, 0), Vector2(2 * hw, 0), Vector2(hw, sl))
		"pyramidal":
			roofs.ftri(M.call(-hl, -hw, ze), M.call(hl, -hw, ze), M.call(0.0, 0.0, z1), Vector3.UP, Vector2(0, 0), Vector2(2 * hl, 0), Vector2(hl, sl))
			roofs.ftri(M.call(hl, hw, ze), M.call(-hl, hw, ze), M.call(0.0, 0.0, z1), Vector3.UP, Vector2(0, 0), Vector2(2 * hl, 0), Vector2(hl, sl))
			roofs.ftri(M.call(-hl, hw, ze), M.call(-hl, -hw, ze), M.call(0.0, 0.0, z1), Vector3.UP, Vector2(0, 0), Vector2(2 * hw, 0), Vector2(hw, sl))
			roofs.ftri(M.call(hl, -hw, ze), M.call(hl, hw, ze), M.call(0.0, 0.0, z1), Vector3.UP, Vector2(0, 0), Vector2(2 * hw, 0), Vector2(hw, sl))
		"round":
			var n := 10
			var prev: Array = []
			var run := 0.0
			for i in n + 1:
				var t := PI * float(i) / n
				var bb := -cos(t) * hw
				var z := zw + sin(t) * rh
				var cur := [M.call(-hl, bb, z), M.call(hl, bb, z), bb, z]
				if i > 0:
					var seg: float = Vector2(bb - prev[2], z - prev[3]).length()
					var nn: Vector3 = (cur[0] - prev[0]).cross(prev[1] - prev[0]).normalized()
					if nn.y < 0.0: nn = -nn
					roofs.quad(prev[0], prev[1], cur[1], cur[0], nn, Vector2(0, run), Vector2(2 * hl, run), Vector2(2 * hl, run + seg), Vector2(0, run + seg))
					run += seg
					# end walls of the barrel
					for e: float in [-1.0, 1.0]:
						var ea: float = e * L * 0.5
						var en: Vector3 = Vector3(ax.x, 0, -ax.y) * e
						walls.tri(M.call(ea, prev[2], zw), M.call(ea, prev[2], prev[3]), M.call(ea, bb, z), en, en, en,
							Vector2(prev[2], zw), Vector2(prev[2], prev[3]), Vector2(bb, z))
						walls.tri(M.call(ea, prev[2], zw), M.call(ea, bb, z), M.call(ea, bb, zw), en, en, en,
							Vector2(prev[2], zw), Vector2(bb, z), Vector2(bb, zw))
				prev = cur
		"skillion":
			roofs.quad(M.call(-hl, -hw, ze), M.call(hl, -hw, ze), M.call(hl, hw, z1), M.call(-hl, hw, z1), _up(M, -hl, -hw, ze, hl, -hw, ze, hl, hw, z1),
				Vector2(0, 0), Vector2(2 * hl, 0), Vector2(2 * hl, 2 * sl), Vector2(0, 2 * sl))
			for e: float in [-1.0, 1.0]:
				var ea: float = e * L * 0.5
				var en: Vector3 = Vector3(ax.x, 0, -ax.y) * e
				walls.tri(M.call(ea, -W * 0.5, zw), M.call(ea, W * 0.5, zw), M.call(ea, W * 0.5, z1), en, en, en,
					Vector2(0, zw), Vector2(W, zw), Vector2(W, z1))
		_:  # gabled (and gambrel approximated)
			roofs.quad(M.call(-hl, -hw, ze), M.call(hl, -hw, ze), M.call(hl, 0.0, z1), M.call(-hl, 0.0, z1), _up(M, -hl, -hw, ze, hl, -hw, ze, hl, 0.0, z1),
				Vector2(0, 0), Vector2(2 * hl, 0), Vector2(2 * hl, sl), Vector2(0, sl))
			roofs.quad(M.call(hl, hw, ze), M.call(-hl, hw, ze), M.call(-hl, 0.0, z1), M.call(hl, 0.0, z1), _up(M, hl, hw, ze, -hl, hw, ze, -hl, 0.0, z1),
				Vector2(0, 0), Vector2(2 * hl, 0), Vector2(2 * hl, sl), Vector2(0, sl))
			for e: float in [-1.0, 1.0]:
				var ea: float = e * L * 0.5
				var en: Vector3 = Vector3(ax.x, 0, -ax.y) * e
				walls.tri(M.call(ea, -W * 0.5, zw), M.call(ea, W * 0.5, zw), M.call(ea, 0.0, z1), en, en, en,
					Vector2(0, zw), Vector2(W, zw), Vector2(W * 0.5, z1))
			if overhang:
				# undersides of the eaves so the roof does not look paper-thin
				roofs.quad(M.call(-hl, -hw, ze - 0.12), M.call(hl, -hw, ze - 0.12), M.call(hl, -hw, ze), M.call(-hl, -hw, ze), Vector3(-pr.x, 0, pr.y))
				roofs.quad(M.call(-hl, hw, ze - 0.12), M.call(hl, hw, ze - 0.12), M.call(hl, hw, ze), M.call(-hl, hw, ze), Vector3(pr.x, 0, -pr.y))

func _up(M: Callable, a1: float, b1: float, z1: float, a2: float, b2: float, z2: float, a3: float, b3: float, z3: float) -> Vector3:
	var p1: Vector3 = M.call(a1, b1, z1); var p2: Vector3 = M.call(a2, b2, z2); var p3: Vector3 = M.call(a3, b3, z3)
	var nn := (p2 - p1).cross(p3 - p1).normalized()
	return nn if nn.y >= 0.0 else -nn

# ------------------------------------------------------------------ special building types
## open-deck multi-storey car park: slabs with upstands, dark open decks, columns, parked cars on the top deck
func _parking(p: PackedVector2Array, holes: Array, z0: float, z1: float, lv: float, b: Dictionary, seed: float) -> void:
	var levels := int(lv) if lv > 0.0 else maxi(int(round((z1 - z0) / 3.0)), 1)
	levels = clampi(levels, 1, 14)
	var dz := (z1 - z0) / levels
	var conc := Color(0.80, 0.79, 0.76) if not b.has("wc") else _col(b.wc)
	var core := _inner(p, 1.6)
	# dark interior seen between the slabs
	walls.color = Color(0.16, 0.16, 0.17, seed)
	walls.u2 = Vector2(4, 3)
	if core.size() >= 3:
		_ring(core, z0, z1, walls)
	var ob := _obb(p)
	for k in range(1, levels + 1):
		var z := z0 + k * dz
		walls.color = Color(conc.r, conc.g, conc.b, seed)
		walls.u2 = Vector2(4, 3)
		_ring(p, z - 0.45, z + 1.0, walls)              # slab edge + upstand
		detail.color = conc.darkened(0.25)
		_fill(p, holes, z - 0.45, detail, true)         # slab soffit
	# columns along the perimeter, 8 m grid
	detail.color = conc.darkened(0.1)
	var inner := _inner(p, 0.6)
	if inner.size() >= 3:
		var run := 0.0
		for i in inner.size():
			var a := inner[i]; var c := inner[(i + 1) % inner.size()]
			var l := a.distance_to(c)
			var t := fmod(8.0 - fmod(run, 8.0), 8.0)
			while t < l:
				var q := a.lerp(c, t / l)
				_mbox(detail, q, z0, Vector3(0.5, 0.5, z1 - z0), 0.0)
				t += 8.0
			run += l
	# top deck
	roofs.color = Color(0.3, 0.3, 0.31, seed)
	roofs.u2 = Vector2(5, 0)
	_fill(p, holes, z1, roofs)
	# stair / lift cores
	if not ob.is_empty():
		var ax: Vector2 = ob.ax
		for e: float in [-0.46, 0.46]:
			var q: Vector2 = ob.c + ax * e * ob.L
			if _inside(p, q):
				walls.color = Color(conc.r * 0.95, conc.g * 0.95, conc.b * 0.95, seed)
				walls.u2 = Vector2(4, 3)
				var sq := PackedVector2Array()
				var pr := Vector2(-ax.y, ax.x)
				for s in [Vector2(-3, -3), Vector2(3, -3), Vector2(3, 3), Vector2(-3, 3)]:
					sq.append(q + ax * s.x + pr * s.y)
				if _area(sq) < 0.0: sq.reverse()
				_ring(sq, z1, z1 + 3.5, walls)
				roofs.u2 = Vector2(0, 0); roofs.color = Color(0.5, 0.5, 0.5, seed)
				_fill(sq, [], z1 + 3.5, roofs)
				roofs.u2 = Vector2(5, 0); roofs.color = Color(0.3, 0.3, 0.31, seed)
		# cars on the top deck, in rows along the long axis
		var r := RandomNumberGenerator.new(); r.seed = int(seed * 99991.0)
		var ax2: Vector2 = ob.ax
		var pr2 := Vector2(-ax2.y, ax2.x)
		var yaw := atan2(-pr2.y, pr2.x)
		var row: float = -ob.W * 0.5 + 6.0
		while row < ob.W * 0.5 - 4.0:
			var t2: float = -ob.L * 0.5 + 3.0
			while t2 < ob.L * 0.5 - 3.0:
				var q: Vector2 = ob.c + ax2 * t2 + pr2 * row
				if r.randf() < 0.55 and _inside(core if core.size() >= 3 else p, q):
					cars.append([Transform3D(Basis(Vector3.UP, yaw + (PI if r.randf() < 0.5 else 0.0)), Kit.P(q.x, q.y, z1)), _car_colour(r)])
				t2 += 2.5
			row += 8.0

func _car_colour(r: RandomNumberGenerator) -> Color:
	var cs := [Color(0.9, 0.9, 0.9), Color(0.1, 0.1, 0.11), Color(0.55, 0.56, 0.58), Color(0.3, 0.32, 0.36), Color(0.62, 0.1, 0.08),
		Color(0.12, 0.2, 0.42), Color(0.75, 0.75, 0.76), Color(0.2, 0.22, 0.2)]
	return cs[r.randi() % cs.size()]

func _cars() -> void:
	if cars.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var k := Kit.new()
	k.box(Vector3(0, 0.45, 0), Vector3(1.8, 0.75, 4.3))
	k.box(Vector3(0, 1.05, -0.2), Vector3(1.6, 0.55, 2.3))
	mm.mesh = k.mesh()
	mm.instance_count = cars.size()
	for i in cars.size():
		mm.set_instance_transform(i, cars[i][0])
		mm.set_instance_color(i, cars[i][1])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.25
	m.metallic = 0.5
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.visibility_range_end = 3500.0
	add_child(mi)

## canopies (forecourts, walkways): thin roof slab on columns; very large ones are glass roofs on steel
func _canopy(p: PackedVector2Array, holes: Array, z0: float, z1: float, area: float, b: Dictionary, seed: float) -> void:
	var big := area > 15000.0
	var top := z1
	var th := 0.7
	if big:
		top = maxf(z1, 30.0); th = 1.2
	var col := Color(0.86, 0.87, 0.88) if not b.has("rc") else _col(b.rc)
	detail.color = col
	_ring(p, top - th, top, detail, false)
	_fill(p, holes, top - th, detail, true)
	if big:
		glass.color = Color(0.70, 0.82, 0.90, 0.35)
		_fill(p, holes, top, glass)
		# steel beams on the glass roof, clipped to the outline
		var ob := _obb(p)
		if not ob.is_empty():
			var ax: Vector2 = ob.ax
			var pr := Vector2(-ax.y, ax.x)
			detail.color = Color(0.9, 0.9, 0.92)
			for dirn: int in 2:
				var u: Vector2 = ax if dirn == 0 else pr
				var v: Vector2 = pr if dirn == 0 else ax
				var span: float = ob.L if dirn == 0 else ob.W
				var other: float = ob.W if dirn == 0 else ob.L
				var t: float = -span * 0.5 + 6.0
				while t < span * 0.5:
					var a0: Vector2 = ob.c + u * t - v * other
					var a1: Vector2 = ob.c + u * t + v * other
					var segs: Array = Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a0, a1]), p)
					for hole in holes:       # no beams over courtyards
						var cut: Array = []
						for sg in segs:
							cut.append_array(Geometry2D.clip_polyline_with_polygon(sg, hole))
						segs = cut
					for seg in segs:
						if seg.size() >= 2:
							var m: Vector2 = (seg[0] + seg[seg.size() - 1]) * 0.5
							var dd: Vector2 = seg[seg.size() - 1] - seg[0]
							_mbox(detail, m, top, Vector3(dd.length(), 0.35, 0.45), atan2(-dd.y, dd.x))
					t += 12.0 if dirn == 0 else 18.0
	else:
		roofs.color = Color(col.r * 0.9, col.g * 0.9, col.b * 0.9, seed)
		roofs.u2 = Vector2(2, 0)
		_fill(p, holes, top, roofs)
	# columns on a grid
	var ob2 := _obb(p)
	if ob2.is_empty():
		return
	var ax2: Vector2 = ob2.ax
	var pr2 := Vector2(-ax2.y, ax2.x)
	var step := 38.0 if big else 10.0
	detail.color = Color(0.82, 0.83, 0.85)
	var a: float = -ob2.L * 0.5 + step * 0.5
	var n := 0
	while a < ob2.L * 0.5 and n < 400:
		var bb: float = -ob2.W * 0.5 + step * 0.5
		while bb < ob2.W * 0.5 and n < 400:
			var q: Vector2 = ob2.c + ax2 * a + pr2 * bb
			if _inside(p, q):
				detail.cyl(Kit.P(q.x, q.y, 0.0), Kit.P(q.x, q.y, top - th), 1.4 if big else 0.25, 14 if big else 6)
				n += 1
			bb += step
		a += step

## storage tanks: cylinder with domed or cone roof
func _tank(p: PackedVector2Array, z0: float, z1: float, roof: String, rh: float, b: Dictionary, seed: float) -> void:
	var c := Vector2.ZERO
	for q in p:
		c += q
	c /= p.size()
	var r := sqrt(absf(_area(p)) / PI)
	var h := z1 - z0
	if rh <= 0.0:
		rh = r * 0.18
	var col := Color(0.88, 0.88, 0.86) if not b.has("wc") else _col(b.wc)
	var segs := 24
	walls.color = Color(col.r, col.g, col.b, seed)
	walls.u2 = Vector2(4, 3)
	var circ := PackedVector2Array()
	for i in segs:
		var t := TAU * float(i) / segs
		circ.append(c + Vector2(cos(t), sin(t)) * r)
	_ring(circ, z0, z0 + h - rh, walls)
	roofs.color = Color(col.r * 0.9, col.g * 0.9, col.b * 0.9, seed)
	roofs.u2 = Vector2(2, 0)
	var apex := Kit.P(c.x, c.y, z0 + h)
	for i in segs:
		var a := circ[i]; var bb := circ[(i + 1) % segs]
		roofs.ftri(Kit.P(a.x, a.y, z0 + h - rh), Kit.P(bb.x, bb.y, z0 + h - rh), apex, Vector3.UP, Vector2(0, 0), Vector2(1, 0), Vector2(0.5, r))
	# stair rail around the top
	detail.color = Color(0.3, 0.3, 0.32)
	detail.cyl(Kit.P(c.x + r, c.y, z0), Kit.P(c.x + r * 0.8, c.y + r * 0.6, z0 + h - rh), 0.15, 4)

# ------------------------------------------------------------------ jet bridges
## OSM-mapped bridges where they exist, otherwise one per contact stand whose nose points at a terminal facade
func _jet_bridges(osm: Array) -> void:
	var osm_pts: Array = []
	for line in osm:
		var pts := PackedVector2Array()
		for i in range(0, line.size() - 1, 2):
			pts.append(Vector2(line[i], line[i + 1]))
		if pts.size() >= 2:
			osm_pts.append(pts)
			_bridge(pts[0], pts[pts.size() - 1], 4.8, 3.9)
	for s in world.D.st:
		var p := Vector2(s[0], s[1])
		var th := deg_to_rad(90.0 - float(s[3]))
		var dir := Vector2(cos(th), sin(th))
		var left := Vector2(-dir.y, dir.x)
		var hit := Vector2.INF
		var hd := INF
		for t in terminals:
			for i in t.size():
				var x: Variant = Geometry2D.segment_intersects_segment(p + dir * 8.0, p + dir * 85.0, t[i], t[(i + 1) % t.size()])
				if x != null:
					var d: float = (x as Vector2).distance_to(p)
					if d < hd:
						hd = d; hit = x
		if hit == Vector2.INF or hd < 18.0:
			continue
		var door := p + dir * 14.5 + left * 2.6
		var near_osm := false
		for line in osm_pts:
			for q in line:
				if q.distance_to(door) < 25.0:
					near_osm = true
		if near_osm:
			continue
		var rot := hit - dir * 5.0 + left * minf(9.0, hd * 0.25)
		# fixed link from the facade to the rotunda
		var fl_a := hit + left * minf(9.0, hd * 0.25)
		detail.color = Color(0.78, 0.80, 0.82)
		_tube(fl_a, rot, 5.2, 5.2, 2.8, 3.0)
		_bridge(rot, door + left * 1.2, 5.2, 4.0)

## telescopic bridge from rotunda a to cab at b: tunnel, cab, drive column with wheels, rotunda column
func _bridge(a: Vector2, b: Vector2, za: float, zb: float) -> void:
	detail.color = Color(0.70, 0.72, 0.74)
	_tube(a, b, za, zb, 2.8, 2.9)
	# telescoping sections: slightly bigger tube for the first half
	detail.color = Color(0.64, 0.66, 0.68)
	_tube(a, a.lerp(b, 0.5), za, lerpf(za, zb, 0.5), 3.0, 3.1)
	# cab
	var d := (b - a).normalized()
	detail.color = Color(0.58, 0.60, 0.62)
	_mbox(detail, b + d * 1.5, zb - 0.2, Vector3(3.2, 4.0, 3.2), atan2(-d.y, d.x))
	detail.color = Color(0.15, 0.15, 0.16)
	_mbox(detail, b + d * 3.2, zb, Vector3(0.6, 3.0, 2.6), atan2(-d.y, d.x))    # canopy bellows
	# drive column at 70 %
	var q := a.lerp(b, 0.7)
	var zq := lerpf(za, zb, 0.7)
	var pr := Vector2(-d.y, d.x)
	detail.color = Color(0.4, 0.42, 0.44)
	for e: float in [-1.0, 1.0]:
		var c := q + pr * e * 1.0
		detail.cyl(Kit.P(c.x, c.y, 0.6), Kit.P(c.x, c.y, zq), 0.22, 6)
	detail.color = Color(0.12, 0.12, 0.12)
	_mbox(detail, q, 0.0, Vector3(1.4, 3.0, 0.9), atan2(-d.y, d.x))
	# rotunda
	detail.color = Color(0.72, 0.74, 0.76)
	detail.cyl(Kit.P(a.x, a.y, 0.0), Kit.P(a.x, a.y, za - 0.4), 0.6, 10)
	detail.cyl(Kit.P(a.x, a.y, za - 0.4), Kit.P(a.x, a.y, za + 3.0), 2.3, 14)

## rectangular tunnel between two map points with floor heights za -> zb
func _tube(a: Vector2, b: Vector2, za: float, zb: float, w: float, h: float) -> void:
	var d := b - a
	if d.length() < 0.5:
		return
	var pr := Vector2(-d.y, d.x).normalized() * w * 0.5
	var A := [Kit.P(a.x - pr.x, a.y - pr.y, za), Kit.P(a.x + pr.x, a.y + pr.y, za), Kit.P(a.x + pr.x, a.y + pr.y, za + h), Kit.P(a.x - pr.x, a.y - pr.y, za + h)]
	var B := [Kit.P(b.x - pr.x, b.y - pr.y, zb), Kit.P(b.x + pr.x, b.y + pr.y, zb), Kit.P(b.x + pr.x, b.y + pr.y, zb + h), Kit.P(b.x - pr.x, b.y - pr.y, zb + h)]
	var ctr: Vector3 = (A[0] + A[2] + B[0] + B[2]) * 0.25
	for i in 4:
		var j := (i + 1) % 4
		var mid: Vector3 = (A[i] + A[j] + B[i] + B[j]) * 0.25
		detail.quad(A[i], A[j], B[j], B[i], (mid - ctr).normalized())
	detail.quad(A[0], A[1], A[2], A[3], (A[0] - B[0]).normalized())
	detail.quad(B[0], B[1], B[2], B[3], (B[0] - A[0]).normalized())
