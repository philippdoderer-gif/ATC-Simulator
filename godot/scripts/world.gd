## Builds the static world: countryside, Alps, airport surfaces, markings, lights, buildings, tower, parked aircraft.
class_name World
extends Node3D

var D: Dictionary
var RW := {}                 # runway name -> {x, y, ux, uy, len, w}
var tower_eye := Vector3(-560.0, 71.0, 0.0)
var mats_wet: Array[ShaderMaterial] = []
var mats_night: Array[ShaderMaterial] = []
var lamp_mats: Array[ShaderMaterial] = []
var alps: MeshInstance3D
var alps_mat: ShaderMaterial
var ground_mat: ShaderMaterial
var flood_lights: Array[SpotLight3D] = []
var flood_heads: StandardMaterial3D
var parked: Array[Node3D] = []

var center := Vector2.ZERO
var field := Rect2()     # centre of the terminal area (map)

func build(data: Dictionary, quality_high: bool) -> void:
	D = data
	var c: Dictionary = Cfg.cfg()
	tower_eye = Kit.P(c.tower.x, c.tower.y, c.eye)
	var n := 0
	for p in D.tm:
		for i in range(0, p.size() - 1, 2):
			center += Vector2(p[i], p[i + 1]); n += 1
	center /= maxf(n, 1)
	for r in D.rw:
		var a: Array = r.a; var b: Array = r.b
		var l := Vector2(a[0] - b[0], a[1] - b[1]).length()
		RW[r.n2] = {x = b[0], y = b[1], ux = (a[0] - b[0]) / l, uy = (a[1] - b[1]) / l, len = l, w = r.w, name = r.n2}
		RW[r.n1] = {x = a[0], y = a[1], ux = (b[0] - a[0]) / l, uy = (b[1] - a[1]) / l, len = l, w = r.w, name = r.n1}
	for name in RW:
		var r: Dictionary = RW[name]
		# +1 if the terminals lie on the left-hand perpendicular (-uy, ux)
		r.tside = signf((center.x - r.x) * -r.uy + (center.y - r.y) * r.ux)
	_countryside(quality_high)
	match c.hills:
		"alps": _mountains(125.0, 262.0, 68000.0, 118000.0, 2900.0, 450.0, 2050.0)
		"taunus": _mountains(282.0, 350.0, 18000.0, 42000.0, 650.0, 220.0, 5000.0)
		_: _mountains(290.0, 340.0, 30000.0, 55000.0, 180.0, 60.0, 9000.0)
	_surfaces()
	_markings()
	_lights()
	_buildings()
	_tower()
	_masts(quality_high)

# ---------------------------------------------------------------- countryside
func _countryside(hq: bool) -> void:
	ground_mat = Kit.shader_mat("res://shaders/ground.gdshader")
	var bb := Rect2(center, Vector2.ZERO)
	for p in D.ap:
		for i in range(0, p.size() - 1, 2):
			bb = bb.expand(Vector2(p[i], p[i + 1]))
	for r in D.rw:
		bb = bb.expand(Vector2(r.a[0], r.a[1])).expand(Vector2(r.b[0], r.b[1]))
	bb = bb.grow(350.0)
	field = bb
	ground_mat.set_shader_parameter("airfield", Vector4(bb.position.x, bb.end.x, bb.position.y, bb.end.y))
	mats_wet.append(ground_mat)
	var g := PlaneMesh.new()
	g.size = Vector2(160000, 160000)
	g.subdivide_width = 8
	g.subdivide_depth = 8
	var gi := Kit.mi(self, g, ground_mat, false)
	gi.position.y = -0.4
	# forests: clustered low-poly trees (instanced)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tk := Kit.new()
	tk.cyl(Vector3(0, 0, 0), Vector3(0, 4, 0), 0.35, 5)
	var crown := Kit.new()
	# a cone-ish spruce made of two stacked pyramids
	for layer in [[3.0, 12.0, 3.2], [8.0, 17.0, 2.2]]:
		var y0: float = layer[0]; var y1: float = layer[1]; var r: float = layer[2]
		for k in 7:
			var t0 := k / 7.0 * TAU; var t1 := (k + 1) / 7.0 * TAU
			var a := Vector3(cos(t0) * r, y0, sin(t0) * r); var b := Vector3(cos(t1) * r, y0, sin(t1) * r)
			var nrm := Vector3(cos((t0 + t1) / 2), 0.45, sin((t0 + t1) / 2)).normalized()
			crown.tri(a, b, Vector3(0, y1, 0), nrm, nrm, Vector3.UP)
	var tree_mesh := crown.mesh()
	tk.mesh(tree_mesh)
	tree_mesh.surface_set_material(0, Kit.std(Color(0.13, 0.22, 0.11), 0.95))
	tree_mesh.surface_set_material(1, Kit.std(Color(0.25, 0.18, 0.12), 0.95))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var xf: Array[Transform3D] = []
	var cols: Array[Color] = []
	var clusters := 520 if hq else 300
	var fk := Kit.new()
	for c in clusters:
		var cx := rng.randf_range(-26000, 26000)
		var cy := rng.randf_range(-20000, 20000)
		if field.grow(300.0).has_point(Vector2(cx, cy)):
			continue
		var big := rng.randf() < 0.15
		var rx := rng.randf_range(250, 1400) if big else rng.randf_range(70, 420)
		var ry := rx * rng.randf_range(0.4, 0.9)
		var rot := rng.randf() * TAU
		var pts := []
		var nseg := 18
		var outline: Array[Vector2] = []
		for k in nseg:
			var a := float(k) / nseg * TAU
			var r := 0.75 + 0.45 * rng.randf()
			var q := Vector2(cos(a) * rx * r, sin(a) * ry * r).rotated(rot)
			pts.append(cx + q.x); pts.append(cy + q.y)
			outline.append(Vector2(cx + q.x, cy + q.y))
		var th := rng.randf_range(17.0, 25.0)
		fk.extrude(pts, th - 0.4, -0.4)
		# trees along the edge break up the silhouette
		var dist_km := Vector2(cx, cy).length() / 1000.0
		if dist_km < 12.0 or hq:
			for k in nseg:
				var p0: Vector2 = outline[k]; var p1: Vector2 = outline[(k + 1) % nseg]
				var l := p0.distance_to(p1)
				var steps := int(l / (7.0 if dist_km < 8.0 else 16.0))
				for j in steps:
					var p := p0.lerp(p1, (j + rng.randf()) / maxf(steps, 1))
					var sc := th / 15.0 * rng.randf_range(0.75, 1.2)
					xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Kit.P(p.x, p.y, -0.4)))
					cols.append(Color(1, 1, 1).darkened(rng.randf() * 0.35))
	var forest := Kit.shader_mat("res://shaders/forest.gdshader")
	mats_wet.append(forest)
	Kit.mi(self, fk.mesh(), forest)
	# tree lines along field edges near the airport
	for k in 900:
		var x := rng.randf_range(-9000, 9000); var y := rng.randf_range(-6000, 6000)
		if field.grow(150.0).has_point(Vector2(x, y)):
			continue
		for j in 8:
			xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.1)), Kit.P(x + j * 9.0, y + rng.randf_range(-2, 2), -0.4)))
			cols.append(Color(1, 1, 1).darkened(rng.randf() * 0.3))
	mm.instance_count = xf.size()
	mm.mesh = tree_mesh
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)
	for i in 2:
		var m: StandardMaterial3D = tree_mesh.surface_get_material(i)
		m.vertex_color_use_as_albedo = true
	# villages (approximate positions of Freising, Hallbergmoos, Erding, Moosburg, Eitting, Attaching, Schwaig)
	var towns := [[-8200, 3200, 900], [-5400, -5600, 650], [9800, -7400, 1000], [8500, 13500, 700], [6200, -2900, 350],
		[-4300, 1900, 280], [3600, 3100, 300], [-1500, -4300, 300], [12500, 2500, 400], [-12000, -2000, 500]]
	var hk := Kit.new()
	var rk := Kit.new()
	for t in towns:
		if field.grow(t[2] + 400.0).has_point(Vector2(t[0], t[1])):
			continue
		var n := int(t[2] * t[2] / 9000.0)
		for k in n:
			var a := rng.randf() * TAU; var rr: float = sqrt(rng.randf()) * t[2]
			var cx: float = t[0] + cos(a) * rr; var cy: float = t[1] + sin(a) * rr
			var w := rng.randf_range(9, 16); var d := rng.randf_range(8, 12); var h := rng.randf_range(5, 8)
			var yaw := rng.randf() * TAU
			hk.box(Kit.P(cx, cy, h / 2 - 0.4), Vector3(w, h, d), yaw)
			# gable roof
			var bs := Basis(Vector3.UP, yaw)
			var c := Kit.P(cx, cy, h - 0.4)
			var e := [bs * Vector3(-w / 2 - 0.6, 0, -d / 2 - 0.6), bs * Vector3(w / 2 + 0.6, 0, -d / 2 - 0.6), bs * Vector3(w / 2 + 0.6, 0, d / 2 + 0.6), bs * Vector3(-w / 2 - 0.6, 0, d / 2 + 0.6)]
			var ridge0 := c + bs * Vector3(-w / 2 - 0.6, d * 0.42, 0); var ridge1 := c + bs * Vector3(w / 2 + 0.6, d * 0.42, 0)
			rk.ftri(c + e[0], c + e[1], ridge1, bs * Vector3(0, 1, -1)); rk.ftri(c + e[0], ridge1, ridge0, bs * Vector3(0, 1, -1))
			rk.ftri(c + e[3], ridge1, c + e[2], bs * Vector3(0, 1, 1)); rk.ftri(c + e[3], ridge0, ridge1, bs * Vector3(0, 1, 1))
			rk.ftri(c + e[0], ridge0, c + e[3], bs * Vector3(-1, 0, 0)); rk.ftri(c + e[1], c + e[2], ridge1, bs * Vector3(1, 0, 0))
	var houses := Kit.shader_mat("res://shaders/building.gdshader")
	houses.set_shader_parameter("wall", Color(0.86, 0.84, 0.78))
	mats_night.append(houses); mats_wet.append(houses)
	Kit.mi(self, hk.mesh(), houses)
	Kit.mi(self, rk.mesh(), Kit.std(Color(0.55, 0.25, 0.17), 0.8))

# ---------------------------------------------------------------- mountains/hills band (bearing range, distance range), with earth curvature
func _mountains(b0: float, b1: float, r0: float, r1: float, peak: float, base_h: float, snow: float) -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 6
	noise.frequency = 0.00011
	noise.seed = 3
	var warp := FastNoiseLite.new()
	warp.frequency = 0.00003
	var AZ := 520
	var RN := 46
	var az0 := deg_to_rad(b0); var az1 := deg_to_rad(b1)
	noise.frequency = 0.00011 * clampf(90000.0 / r1, 1.0, 3.0)
	var pts := []
	var hs := []
	for i in RN + 1:
		var row := []; var hrow := []
		var r := lerpf(r0, r1, float(i) / RN)
		for j in AZ + 1:
			var az := lerpf(az0, az1, float(j) / AZ)
			var x := sin(az) * r; var y := cos(az) * r
			var depth := r1 - r0
			var band := smoothstep(r0, r0 + depth * 0.28, r) * (1.0 - smoothstep(r1 - depth * 0.24, r1, r))
			var main := 0.55 + 0.45 * smoothstep(r0 + depth * 0.24, r0 + depth * 0.54, r)
			var edge := smoothstep(0.0, 0.08, float(j) / AZ) * smoothstep(1.0, 0.9, float(j) / AZ)
			var hgt := (noise.get_noise_2d(x, y) * 0.5 + 0.5) * peak * band * main * edge + base_h * band * edge
			hgt += warp.get_noise_2d(x, y) * peak * 0.1 * band
			hgt = maxf(hgt, 0.0)
			var drop := r * r / (2.0 * 6371000.0) * 0.87    # curvature minus refraction
			row.append(Vector3(x, hgt - drop, -y))
			hrow.append(hgt)
		pts.append(row); hs.append(hrow)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RN + 1:
		for j in AZ + 1:
			st.set_color(Color(hs[i][j] / maxf(peak + base_h, 300.0), 0, 0))
			st.add_vertex(pts[i][j])
	for i in RN:
		for j in AZ:
			var a := i * (AZ + 1) + j; var b := a + 1; var c := a + AZ + 1; var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_normals()
	var m := st.commit()
	# make sure the normals point up (winding independent)
	var arr := m.surface_get_arrays(0)
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	if nr.size() > 0 and nr[nr.size() / 2].y < 0.0:
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for k in range(0, idx.size(), 3):
			var t := idx[k + 1]; idx[k + 1] = idx[k + 2]; idx[k + 2] = t
		arr[Mesh.ARRAY_INDEX] = idx
		for k in nr.size():
			nr[k] = -nr[k]
		arr[Mesh.ARRAY_NORMAL] = nr
		m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	alps_mat = Kit.shader_mat("res://shaders/alps.gdshader")
	alps_mat.set_shader_parameter("snow_line", snow)
	alps_mat.set_shader_parameter("height_scale", maxf(peak + base_h, 300.0))
	alps = Kit.mi(self, m, alps_mat, false)
	alps.extra_cull_margin = 4000

# ---------------------------------------------------------------- pavement
func _surfaces() -> void:
	var concrete := Kit.shader_mat("res://shaders/pavement.gdshader")
	var asphalt := Kit.shader_mat("res://shaders/pavement.gdshader")
	asphalt.set_shader_parameter("base", Color(0.30, 0.30, 0.31))
	asphalt.set_shader_parameter("joint", 0.0)
	asphalt.set_shader_parameter("stains", 0.12)
	var rwmat := Kit.shader_mat("res://shaders/pavement.gdshader")
	rwmat.set_shader_parameter("base", Color(0.22, 0.22, 0.23))
	rwmat.set_shader_parameter("joint", 0.0)
	rwmat.set_shader_parameter("var_amount", 0.06)
	rwmat.set_shader_parameter("stains", 0.08)
	mats_wet.append_array([concrete, asphalt, rwmat])
	var k := Kit.new()
	for p in D.ap:
		k.poly(p, 0.0)
	Kit.mi(self, k.mesh(), concrete, false)
	k.clear()
	for t in D.tp:
		k.strip(t[0], t[1], t[2], t[3], 23.0, 0.05)
	for s in D.sl:
		for i in range(0, s.size() - 3, 2):
			k.strip(s[i], s[i + 1], s[i + 2], s[i + 3], 8.0, 0.03)
	Kit.mi(self, k.mesh(), asphalt, false)
	k.clear()
	for r in D.rw:
		k.strip(r.a[0], r.a[1], r.b[0], r.b[1], r.w + 15.0, 0.02)   # shoulders
	var sh := Kit.mi(self, k.mesh(), asphalt, false)
	sh.position.y = 0.0
	k.clear()
	for r in D.rw:
		k.strip(r.a[0], r.a[1], r.b[0], r.b[1], r.w, 0.09)
	Kit.mi(self, k.mesh(), rwmat, false)
	# rubber deposits in the touchdown zones
	var rub := StandardMaterial3D.new()
	rub.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rub.albedo_color = Color(0.03, 0.03, 0.03, 0.55)
	rub.albedo_texture = _rubber_tex()
	rub.roughness = 0.6
	k.clear()
	for name in RW:
		var r: Dictionary = RW[name]
		for seg in 6:
			var d0 := 250.0 + seg * 110.0
			var x1: float = r.x + r.ux * d0; var y1: float = r.y + r.uy * d0
			var x2: float = r.x + r.ux * (d0 + 110.0); var y2: float = r.y + r.uy * (d0 + 110.0)
			k.strip(x1, y1, x2, y2, 22.0, 0.11)
	Kit.mi(self, k.mesh(), rub, false)

func _rubber_tex() -> ImageTexture:
	var img := Image.create(256, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 900:
		var y := rng.randi_range(0, 63)
		if not (y > 10 and y < 22 or y > 42 and y < 54):
			if rng.randf() > 0.15:
				continue
		var x := rng.randi_range(0, 255)
		var l := rng.randi_range(10, 60)
		var a := rng.randf_range(0.2, 0.9)
		for t in l:
			if x + t < 256:
				img.set_pixel(x + t, y, Color(0, 0, 0, maxf(a, img.get_pixel(x + t, y).a)))
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- paint
func _markings() -> void:
	var white := Kit.new()
	var yellow := Kit.new()
	for name in RW:
		var r: Dictionary = RW[name]
		var L: float = r.len; var hw: float = r.w / 2.0
		var at := func(d: float, o: float) -> Vector2: return Vector2(r.x + r.ux * d - r.uy * o, r.y + r.uy * d + r.ux * o)
		# only paint each physical runway once for shared items: use the "2x" end for side stripes/centreline
		var primary: bool = name.begins_with("2")
		if primary:
			for o in [-hw + 1.5, hw - 1.5]:
				var a: Vector2 = at.call(0.0, o); var b: Vector2 = at.call(L, o)
				white.strip(a.x, a.y, b.x, b.y, 0.9, 0.14)
			var d := 180.0
			while d < L - 180.0:
				var a: Vector2 = at.call(d, 0.0); var b: Vector2 = at.call(d + 30.0, 0.0)
				white.strip(a.x, a.y, b.x, b.y, 0.9, 0.14)
				d += 50.0
		# threshold piano keys
		var o2 := -hw + 3.0
		while o2 <= hw - 3.0:
			if absf(o2) > 2.5:
				var a: Vector2 = at.call(6.0, o2); var b: Vector2 = at.call(51.0, o2)
				white.strip(a.x, a.y, b.x, b.y, 1.8, 0.14)
			o2 += 3.6
		# aiming point and touchdown zone
		for o in [-11.0, 11.0]:
			var a: Vector2 = at.call(400.0, o); var b: Vector2 = at.call(460.0, o)
			white.strip(a.x, a.y, b.x, b.y, 9.0, 0.14)
			for dd in [150.0, 300.0, 600.0, 750.0, 900.0]:
				var pairs := 3 if dd < 200 else (2 if dd < 700 else 1)
				for q in pairs:
					var oo: float = o + signf(o) * (q * 3.0) - signf(o) * 1.5
					var a2: Vector2 = at.call(dd, oo); var b2: Vector2 = at.call(dd + 22.5, oo)
					white.strip(a2.x, a2.y, b2.x, b2.y, 1.8, 0.14)
		# designator
		var lbl := Label3D.new()
		lbl.text = name
		lbl.font_size = 512
		lbl.pixel_size = 0.04
		lbl.outline_size = 0
		lbl.modulate = Color(0.95, 0.95, 0.95)
		lbl.shaded = true
		lbl.double_sided = false
		var p: Vector2 = at.call(95.0, 0.0)
		lbl.position = Kit.P(p.x, p.y, 0.16)
		lbl.rotation = Vector3(-PI / 2, atan2(r.uy, r.ux) - PI / 2 + PI, 0)
		lbl.rotation_order = EULER_ORDER_YXZ
		add_child(lbl)
	for t in D.tp:
		yellow.strip(t[0], t[1], t[2], t[3], 0.35, 0.08)
	var wm := Kit.std(Color(0.92, 0.92, 0.9), 0.75)
	var ym := Kit.std(Color(0.95, 0.72, 0.1), 0.7)
	Kit.mi(self, white.mesh(), wm, false)
	Kit.mi(self, yellow.mesh(), ym, false)
	# stand and taxiway names (signs)
	for lb in D.lb:
		var s := Label3D.new()
		s.text = str(lb[0])
		s.font_size = 64
		s.pixel_size = 0.022
		s.modulate = Color(1.0, 0.83, 0.0)
		s.outline_modulate = Color(0.05, 0.05, 0.05)
		s.outline_size = 18
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		s.position = Kit.P(lb[1] + 20.0, lb[2], 2.0)
		s.visibility_range_end = 1800.0
		add_child(s)

# ---------------------------------------------------------------- airfield lighting
func _lights() -> void:
	var groups := {}   # colour -> Array of [pos, phase]
	var add := func(c: Color, x: float, y: float, h := 0.4, phase := 0.0) -> void:
		if not groups.has(c):
			groups[c] = []
		groups[c].append([Kit.P(x, y, h), phase])
	var app := []
	for name in RW:
		var r: Dictionary = RW[name]
		var L: float = r.len; var hw: float = r.w / 2.0
		var at := func(d: float, o: float) -> Vector2: return Vector2(r.x + r.ux * d - r.uy * o, r.y + r.uy * d + r.ux * o)
		var o := -hw
		while o <= hw:
			var p: Vector2 = at.call(0.0, o); add.call(Color(0.1, 1.0, 0.35), p.x, p.y)
			var q: Vector2 = at.call(-3.0, o); add.call(Color(1.0, 0.12, 0.08), q.x, q.y)
			o += 3.0
		if name.begins_with("2"):
			var d := 0.0
			while d <= L:
				for oo in [-hw - 1.5, hw + 1.5]:
					var p: Vector2 = at.call(d, oo); add.call(Color(1.0, 0.95, 0.8), p.x, p.y)
				var c: Vector2 = at.call(d, 0.0)
				add.call(Color(1.0, 0.25, 0.15) if d > L - 300.0 else (Color(1.0, 0.95, 0.85)), c.x, c.y, 0.2)
				d += 30.0
		# approach lighting (ALS) with sequenced flashers
		var d2 := 30.0
		while d2 <= 900.0:
			for oo in [-6.0, -3.0, 0.0, 3.0, 6.0] if d2 > 0 else []:
				var p: Vector2 = at.call(-d2, oo); add.call(Color(1.0, 0.95, 0.8), p.x, p.y, 1.2)
			if d2 == 300.0:
				for oo in range(-15, 16, 3):
					var p: Vector2 = at.call(-d2, oo); add.call(Color(1.0, 0.95, 0.8), p.x, p.y, 1.2)
			var f: Vector2 = at.call(-d2, 0.0)
			app.append([Kit.P(f.x, f.y, 1.6), d2 / 900.0])
			d2 += 30.0
		# PAPI (left side)
		for i in 4:
			var p: Vector2 = at.call(400.0, -hw - 15.0 - i * 9.0)
			add.call(Color(1, 1, 1) if i < 2 else Color(1, 0.1, 0.1), p.x, p.y, 0.9)
	for i in range(0, D.tp.size(), 2):
		var t: Array = D.tp[i]
		add.call(Color(0.1, 0.85, 0.3), (t[0] + t[2]) / 2.0, (t[1] + t[3]) / 2.0, 0.15)
		var l := Vector2(t[2] - t[0], t[3] - t[1]).length()
		if l > 1.0:
			var ox: float = -(t[3] - t[1]) / l * 12.5; var oy: float = (t[2] - t[0]) / l * 12.5
			add.call(Color(0.15, 0.3, 1.0), t[0] + ox, t[1] + oy)
			add.call(Color(0.15, 0.3, 1.0), t[0] - ox, t[1] - oy)
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.5
	sphere.radial_segments = 6
	sphere.rings = 3
	for c in groups:
		lamp_mats.append(_lamp_multimesh(sphere, groups[c], c, false))
	lamp_mats.append(_lamp_multimesh(sphere, app, Color(1, 1, 1), true))

func _lamp_multimesh(m: Mesh, items: Array, c: Color, rabbit: bool) -> ShaderMaterial:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.instance_count = items.size()
	mm.mesh = m
	for i in items.size():
		mm.set_instance_transform(i, Transform3D(Basis(), items[i][0]))
		mm.set_instance_color(i, c)
		mm.set_instance_custom_data(i, Color(items[i][1], 0, 0, 0))
	var mat := Kit.shader_mat("res://shaders/lamp.gdshader")
	mat.set_shader_parameter("rabbit", 1.0 if rabbit else 0.0)
	var o := MultiMeshInstance3D.new()
	o.multimesh = mm
	o.material_override = mat
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(o)
	return mat

# ---------------------------------------------------------------- buildings
func _buildings() -> void:
	var b := Kit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for p in D.bd:
		b.extrude(p, rng.randf_range(9.0, 18.0))
	var wall := Kit.shader_mat("res://shaders/building.gdshader")
	mats_night.append(wall); mats_wet.append(wall)
	Kit.mi(self, b.mesh(), wall)
	var t := Kit.new()
	for p in D.tm:
		t.extrude(p, 24.0)
	var glass := Kit.shader_mat("res://shaders/building.gdshader")
	glass.set_shader_parameter("curtain", 1.0)
	glass.set_shader_parameter("wall", Color(0.82, 0.84, 0.86))
	glass.set_shader_parameter("roof", Color(0.62, 0.64, 0.66))
	mats_night.append(glass); mats_wet.append(glass)
	Kit.mi(self, t.mesh(), glass)

func _tower() -> void:
	# lathe meshes are built around X and turned upright (X -> Y)
	var c := Vector3(tower_eye.x, 0, tower_eye.z)
	var up := Vector3(0, 0, 90)
	var k := Kit.new()
	k.lathe([Vector2(0, 7.5), Vector2(58, 5.2), Vector2(63, 7.5), Vector2(66, 10.8), Vector2(67, 10.8)], 28)
	var mi := Kit.mi(self, k.mesh(), Kit.std(Color(0.9, 0.9, 0.88), 0.6))
	mi.rotation_degrees = up
	mi.position = c
	var cab := Kit.new()
	cab.lathe([Vector2(0, 10.8), Vector2(5.5, 12.4), Vector2(6.0, 11.2)], 20)
	var ci := Kit.mi(self, cab.mesh(), Kit.std(Color(0.16, 0.24, 0.30), 0.04, 0.7))
	ci.rotation_degrees = up
	ci.position = c + Vector3(0, 67, 0)
	var roof := Kit.new()
	roof.lathe([Vector2(0, 12.8), Vector2(1.2, 12.8), Vector2(2.0, 4.0), Vector2(2.1, 0.01)], 20)
	var ri := Kit.mi(self, roof.mesh(), Kit.std(Color(0.85, 0.85, 0.85), 0.5))
	ri.rotation_degrees = up
	ri.position = c + Vector3(0, 73, 0)
	var ant := Kit.new()
	ant.cyl(c + Vector3(0, 75, 0), c + Vector3(0, 88, 0), 0.25, 6)
	Kit.mi(self, ant.mesh(), Kit.std(Color(0.8, 0.1, 0.1), 0.5))

func _masts(hq: bool) -> void:
	flood_heads = Kit.std(Color(0.2, 0.2, 0.2), 0.5)
	flood_heads.emission_enabled = true
	flood_heads.emission = Color(1.0, 0.92, 0.75)
	flood_heads.emission_energy_multiplier = 0.0
	var k := Kit.new()
	var h := Kit.new()
	var i := 0
	for s in D.st:
		i += 1
		if i % 7 != 0:
			continue
		var p := Kit.P(s[0] + 26.0, s[1] + 14.0)
		k.cyl(p, p + Vector3(0, 30, 0), 0.45, 6)
		h.box(p + Vector3(0, 30.5, 0), Vector3(5, 1.2, 2.2))
		if hq and i % 14 == 0:
			var sl := SpotLight3D.new()
			sl.position = p + Vector3(0, 30, 0)
			sl.rotation_degrees = Vector3(-90, 0, 0)
			sl.spot_range = 90.0
			sl.spot_angle = 55.0
			sl.light_energy = 0.0
			sl.light_color = Color(1.0, 0.9, 0.72)
			sl.shadow_enabled = false
			sl.distance_fade_enabled = true
			sl.distance_fade_begin = 2500.0
			add_child(sl)
			flood_lights.append(sl)
	Kit.mi(self, k.mesh(), Kit.std(Color(0.6, 0.62, 0.64), 0.5, 0.5))
	Kit.mi(self, h.mesh(), flood_heads, false)

func set_conditions(night: float, wet: float, lamps_on: bool) -> void:
	for m in mats_wet:
		m.set_shader_parameter("wet", wet)
	for m in mats_night:
		m.set_shader_parameter("night", night)
	for m in lamp_mats:
		m.set_shader_parameter("on", 1.0 if lamps_on else 0.0)
	flood_heads.emission_energy_multiplier = 6.0 * night
	for l in flood_lights:
		l.light_energy = 3.0 * night
