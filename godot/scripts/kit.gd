## Mesh building helpers. Map coordinates: x east, y north (metres) -> Godot (x, up, -y).
class_name Kit
extends RefCounted

var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var col := PackedColorArray()
var with_color := false
var color := Color.WHITE
var uv2 := PackedVector2Array()
var with_uv2 := false
var u2 := Vector2.ZERO          # second UV for every new vertex (style data for shaders)

static func P(x: float, y: float, h: float = 0.0) -> Vector3:
	return Vector3(x, h, -y)

## One triangle. Godot draws clockwise faces as front faces; the order is fixed from the given normals.
func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var t := b; b = c; c = t
		t = nb; nb = nc; nc = t
		var tu := ub; ub = uc; uc = tu
	v.append(a); v.append(b); v.append(c)
	n.append(na); n.append(nb); n.append(nc)
	uv.append(ua); uv.append(ub); uv.append(uc)
	if with_color:
		col.append(color); col.append(color); col.append(color)
	if with_uv2:
		uv2.append(u2); uv2.append(u2); uv2.append(u2)

## Flat-shaded triangle facing roughly along `facing`.
func ftri(a: Vector3, b: Vector3, c: Vector3, facing: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	var fn := (b - a).cross(c - a).normalized()
	if fn.dot(facing) < 0.0:
		fn = -fn
	tri(a, b, c, fn, fn, fn, ua, ub, uc)

## Quad a-b-c-d (in loop order) with a normal.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, nrm: Vector3,
		ua := Vector2(0, 0), ub := Vector2(1, 0), uc := Vector2(1, 1), ud := Vector2(0, 1)) -> void:
	tri(a, b, c, nrm, nrm, nrm, ua, ub, uc)
	tri(a, c, d, nrm, nrm, nrm, ua, uc, ud)

## Horizontal strip between two map points.
func strip(x1: float, y1: float, x2: float, y2: float, w: float, h: float) -> void:
	var dx := x2 - x1
	var dy := y2 - y1
	var l := sqrt(dx * dx + dy * dy)
	if l < 0.01:
		return
	var ox := -dy / l * w * 0.5
	var oy := dx / l * w * 0.5
	quad(P(x1 + ox, y1 + oy, h), P(x2 + ox, y2 + oy, h), P(x2 - ox, y2 - oy, h), P(x1 - ox, y1 - oy, h), Vector3.UP,
		Vector2(0, 0), Vector2(l, 0), Vector2(l, w), Vector2(0, w))

## Flat polygon from a flat [x, y, x, y, ...] list.
func poly(pts: Array, h: float) -> void:
	var p2 := PackedVector2Array()
	for i in range(0, pts.size() - 1, 2):
		p2.append(Vector2(pts[i], pts[i + 1]))
	if p2.size() > 3 and p2[0].distance_to(p2[p2.size() - 1]) < 0.01:
		p2.remove_at(p2.size() - 1)
	var idx := Geometry2D.triangulate_polygon(p2)
	for i in range(0, idx.size(), 3):
		var a := p2[idx[i]]; var b := p2[idx[i + 1]]; var c := p2[idx[i + 2]]
		tri(P(a.x, a.y, h), P(b.x, b.y, h), P(c.x, c.y, h), Vector3.UP, Vector3.UP, Vector3.UP, a, b, c)

## Extruded building: walls get UV (metres along wall, metres up), roof is flat.
func extrude(pts: Array, h: float, base := 0.0) -> void:
	var p2 := PackedVector2Array()
	for i in range(0, pts.size() - 1, 2):
		p2.append(Vector2(pts[i], pts[i + 1]))
	if p2.size() > 3 and p2[0].distance_to(p2[p2.size() - 1]) < 0.01:
		p2.remove_at(p2.size() - 1)
	if p2.size() < 3:
		return
	var area := 0.0
	for i in p2.size():
		var a := p2[i]; var b := p2[(i + 1) % p2.size()]
		area += a.x * b.y - b.x * a.y
	var s := 1.0 if area > 0.0 else -1.0
	var run := 0.0
	for i in p2.size():
		var a := p2[i]; var b := p2[(i + 1) % p2.size()]
		var d := b - a
		var l := d.length()
		if l < 0.01:
			continue
		var out := Vector3(d.y, 0.0, d.x).normalized() * s
		quad(P(a.x, a.y, base), P(b.x, b.y, base), P(b.x, b.y, h), P(a.x, a.y, h), out,
			Vector2(run, 0), Vector2(run + l, 0), Vector2(run + l, h - base), Vector2(run, h - base))
		run += l
	var idx := Geometry2D.triangulate_polygon(p2)
	for i in range(0, idx.size(), 3):
		var a := p2[idx[i]]; var b := p2[idx[i + 1]]; var c := p2[idx[i + 2]]
		tri(P(a.x, a.y, h), P(b.x, b.y, h), P(c.x, c.y, h), Vector3.UP, Vector3.UP, Vector3.UP, a, b, c)

## Box centred at c with size s, rotated by yaw (radians, around up).
func box(c: Vector3, s: Vector3, yaw := 0.0) -> void:
	var bs := Basis(Vector3.UP, yaw)
	var h := s * 0.5
	var faces := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
	for f in faces:
		var nn: Vector3 = f[0]; var uu: Vector3 = f[1]; var rr: Vector3 = f[2]
		var cc := nn * h
		var ue := uu * h
		var re := rr * h
		var pts := [cc - re - ue, cc + re - ue, cc + re + ue, cc - re + ue]
		var q := []
		for p in pts:
			q.append(c + bs * p)
		quad(q[0], q[1], q[2], q[3], bs * nn)

## Surface of revolution around the local X axis. prof: Array of Vector2(x, r). UV: (x 0..1, angle 0..1 with 0 = top).
func lathe(prof: Array, segs: int, origin := Vector3.ZERO, squash := 1.0) -> void:
	var x0: float = prof[0].x
	var x1: float = prof[prof.size() - 1].x
	for i in prof.size() - 1:
		var p0: Vector2 = prof[i]; var p1: Vector2 = prof[i + 1]
		var slope := (p1.y - p0.y) / maxf(p1.x - p0.x, 0.0001)
		for k in segs:
			var t0 := float(k) / segs * TAU
			var t1 := float(k + 1) / segs * TAU
			var r00 := ring(p0, t0, squash); var r01 := ring(p0, t1, squash)
			var r10 := ring(p1, t0, squash); var r11 := ring(p1, t1, squash)
			var n0 := Vector3(-slope, cos(t0), sin(t0) / squash).normalized()
			var n1 := Vector3(-slope, cos(t1), sin(t1) / squash).normalized()
			var u0 := (p0.x - x0) / (x1 - x0); var u1 := (p1.x - x0) / (x1 - x0)
			tri(origin + r00, origin + r10, origin + r11, n0, n0, n1, Vector2(u0, t0 / TAU), Vector2(u1, t0 / TAU), Vector2(u1, t1 / TAU))
			tri(origin + r00, origin + r11, origin + r01, n0, n1, n1, Vector2(u0, t0 / TAU), Vector2(u1, t1 / TAU), Vector2(u0, t1 / TAU))

static func ring(p: Vector2, t: float, squash: float) -> Vector3:
	return Vector3(p.x, cos(t) * p.y, sin(t) * p.y * squash)

## Cylinder between two points.
func cyl(a: Vector3, b: Vector3, r: float, segs := 8) -> void:
	var ax := (b - a).normalized()
	var o1 := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var o2 := ax.cross(o1)
	for k in segs:
		var t0 := float(k) / segs * TAU
		var t1 := float(k + 1) / segs * TAU
		var d0 := o1 * cos(t0) + o2 * sin(t0)
		var d1 := o1 * cos(t1) + o2 * sin(t1)
		tri(a + d0 * r, b + d0 * r, b + d1 * r, d0, d0, d1)
		tri(a + d0 * r, b + d1 * r, a + d1 * r, d0, d1, d1)
		tri(b, b + d0 * r, b + d1 * r, ax, ax, ax)
		tri(a, a + d1 * r, a + d0 * r, -ax, -ax, -ax)

## Smooth surface patch from a grid of points rows[i][j]; normals by central differences, oriented along `facing`.
func grid(rows: Array, facing: Vector3) -> void:
	var R := rows.size(); var C: int = rows[0].size()
	var nr := []
	for i in R:
		var line := []
		for j in C:
			var a: Vector3 = rows[mini(i + 1, R - 1)][j] - rows[maxi(i - 1, 0)][j]
			var b: Vector3 = rows[i][mini(j + 1, C - 1)] - rows[i][maxi(j - 1, 0)]
			var nn := a.cross(b).normalized()
			if nn.dot(facing) < 0.0:
				nn = -nn
			line.append(nn)
		nr.append(line)
	for i in R - 1:
		for j in C - 1:
			var u := func(ii: int, jj: int) -> Vector2: return Vector2(float(jj) / (C - 1), float(ii) / (R - 1))
			tri(rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], nr[i][j], nr[i + 1][j], nr[i + 1][j + 1], u.call(i, j), u.call(i + 1, j), u.call(i + 1, j + 1))
			tri(rows[i][j], rows[i + 1][j + 1], rows[i][j + 1], nr[i][j], nr[i + 1][j + 1], nr[i][j + 1], u.call(i, j), u.call(i + 1, j + 1), u.call(i, j + 1))

func mesh(into: ArrayMesh = null) -> ArrayMesh:
	var m := into if into else ArrayMesh.new()
	if v.is_empty():
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	if with_color:
		arr[Mesh.ARRAY_COLOR] = col
	if with_uv2:
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func clear() -> void:
	v.clear(); n.clear(); uv.clear(); col.clear(); uv2.clear()

static func mi(parent: Node, m: Mesh, mat: Material, shadows := true) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = m
	o.material_override = mat
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(o)
	return o

static func std(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

static func shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m
