## Apron life: service vehicles and ground crew on a navigation mesh baked from the apron surfaces
## (Godot's NavigationServer = Recast/Detour) with RVO avoidance, so they find their way and do not get stuck.
class_name Vehicles
extends Node3D

const AREA := Rect2(-1450, -900, 3300, 1800)     # map x/y region around the terminals

var world: World
var region: NavigationRegion3D
var agents: Array = []       # [{node, agent, speed, kind, wait, beacon}]
var rng := RandomNumberGenerator.new()
var ready_nav := false
var near_stands: Array = []
var night := 0.0
var t := 0.0

func setup(w: World, traffic: Traffic, count: int, crew: int) -> void:
	world = w
	rng.seed = 21
	var nm := NavigationMesh.new()
	nm.cell_size = 1.0
	nm.cell_height = 0.25
	nm.agent_radius = 3.0
	nm.agent_height = 4.0
	nm.agent_max_climb = 0.5
	nm.region_min_size = 30.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_MESH_INSTANCES
	var src := NavigationMeshSourceGeometryData3D.new()
	var faces := PackedVector3Array()
	var k := Kit.new()
	for p in w.D.ap:
		var inside := false
		for i in range(0, p.size() - 1, 2):
			if AREA.has_point(Vector2(p[i], p[i + 1])):
				inside = true; break
		if inside:
			k.poly(p, 0.0)
	for s in w.D.sl:
		for i in range(0, s.size() - 3, 2):
			if AREA.has_point(Vector2(s[i], s[i + 1])):
				k.strip(s[i], s[i + 1], s[i + 2], s[i + 3], 10.0, 0.0)
	faces = k.v
	src.add_faces(faces, Transform3D())
	# parked aircraft fuselages and terminal buildings are obstacles
	for ac in w.parked:
		var c: Vector3 = ac.position
		var yaw: float = ac.rotation.y
		var fw := Vector3(cos(yaw), 0, -sin(yaw)); var sd := Vector3(sin(yaw), 0, cos(yaw))
		var s := 1.72 if ac.body.scale.x > 1.1 else 1.0
		var L := 21.0 * s; var W := 3.0 * s
		src.add_projected_obstruction(PackedVector3Array([c + fw * L + sd * W, c + fw * L - sd * W, c - fw * L - sd * W, c - fw * L + sd * W]), -1.0, 12.0, true)
	for p in w.D.tm + w.D.bd:
		var pts := PackedVector3Array()
		for i in range(0, p.size() - 1, 2):
			pts.append(Kit.P(p[i], p[i + 1]))
		if pts.size() >= 3:
			src.add_projected_obstruction(pts, -1.0, 30.0, true)
	var t0 := Time.get_ticks_msec()
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("navmesh baked in %d ms, %d polygons" % [Time.get_ticks_msec() - t0, nm.get_polygon_count()])
	region = NavigationRegion3D.new()
	region.navigation_mesh = nm
	add_child(region)
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	for st in w.D.st:
		if AREA.grow(-60.0).has_point(Vector2(st[0], st[1])):
			near_stands.append(st)
	var kinds := ["tug", "fuel", "bus", "catering", "follow", "baggage", "van"]
	for i in count:
		_spawn(kinds[i % kinds.size()])
	for i in crew:
		_spawn("crew")

func _spawn(kind: String) -> void:
	var n := Node3D.new()
	add_child(n)
	var a := NavigationAgent3D.new()
	var crew := kind == "crew"
	a.radius = 0.6 if crew else (6.0 if kind == "bus" else 3.5)
	a.height = 2.0
	a.max_speed = 1.5 if crew else rng.randf_range(7.0, 11.0)
	a.avoidance_enabled = true
	a.neighbor_distance = 40.0
	a.time_horizon_agents = 2.5
	a.path_desired_distance = 3.0 if not crew else 1.0
	a.target_desired_distance = 6.0 if not crew else 1.5
	a.path_max_distance = 8.0
	n.add_child(a)
	var info := {node = n, agent = a, speed = a.max_speed, kind = kind, wait = rng.randf_range(0.0, 8.0), vel = Vector3.ZERO, beacon = null, home = Vector2.ZERO}
	a.velocity_computed.connect(func(v: Vector3): info.vel = v)
	_model(n, kind, info)
	var s: Array = near_stands[rng.randi() % near_stands.size()]
	info.home = Vector2(s[0], s[1])
	n.position = Kit.P(s[0] + rng.randf_range(-30, 30), s[1] + rng.randf_range(-30, 30))
	agents.append(info)

func _model(n: Node3D, kind: String, info: Dictionary) -> void:
	var k := Kit.new()
	var paint := Color(0.95, 0.95, 0.93)
	match kind:
		"tug":
			paint = Color(0.95, 0.75, 0.1)
			k.box(Vector3(0, 0.9, 0), Vector3(6.0, 1.2, 3.0)); k.box(Vector3(-1.8, 2.0, 0), Vector3(1.6, 1.2, 2.6))
		"fuel":
			k.box(Vector3(3.4, 1.6, 0), Vector3(2.6, 2.6, 2.5)); k.cyl(Vector3(-4.5, 2.1, 0), Vector3(1.8, 2.1, 0), 1.25, 14)
			k.box(Vector3(-1.4, 0.7, 0), Vector3(9.6, 0.6, 2.4))
		"bus":
			paint = Color(0.15, 0.32, 0.65)
			k.box(Vector3(0, 1.75, 0), Vector3(13.5, 2.9, 3.0))
		"catering":
			k.box(Vector3(3.2, 1.6, 0), Vector3(2.4, 2.4, 2.5)); k.box(Vector3(-1.2, 3.2, 0), Vector3(6.2, 2.8, 2.6))
			k.box(Vector3(-1.2, 0.8, 0), Vector3(7.0, 0.8, 2.4))
		"follow":
			paint = Color(0.98, 0.82, 0.05)
			k.box(Vector3(0, 0.8, 0), Vector3(4.6, 1.0, 1.9)); k.box(Vector3(-0.3, 1.6, 0), Vector3(2.6, 0.8, 1.8))
		"baggage":
			paint = Color(0.85, 0.3, 0.1)
			k.box(Vector3(2.6, 1.0, 0), Vector3(2.0, 1.6, 1.6))
			for c in 3:
				k.box(Vector3(-0.6 - c * 3.2, 1.0, 0), Vector3(2.6, 1.4, 1.6))
		"van":
			k.box(Vector3(0, 1.2, 0), Vector3(5.2, 2.0, 2.0))
		"crew":
			paint = Color(1.0, 0.55, 0.05)  # hi-vis vest
			k.box(Vector3(0, 1.25, 0), Vector3(0.35, 0.65, 0.5)); k.box(Vector3(0, 0.45, 0), Vector3(0.3, 0.9, 0.4))
			k.box(Vector3(0, 1.72, 0), Vector3(0.24, 0.26, 0.24))
	var m := Kit.std(paint, 0.45, 0.1)
	var mi := Kit.mi(n, k.mesh(), m)
	if kind == "crew":
		return
	# wheels
	var w := Kit.new()
	for x in [-2.0, 2.0]:
		for z in [-1.2, 1.2]:
			w.cyl(Vector3(x, 0.45, z - 0.15 * signf(z)), Vector3(x, 0.45, z + 0.15 * signf(z)), 0.45, 10)
	Kit.mi(n, w.mesh(), Kit.std(Color(0.06, 0.06, 0.06), 0.9))
	# amber rotating beacon
	var b := MeshInstance3D.new()
	var q := QuadMesh.new()
	b.mesh = q
	var g := ShaderMaterial.new()
	g.shader = load("res://shaders/glow_sprite.gdshader")
	g.set_shader_parameter("color", Color(1.0, 0.6, 0.05))
	b.material_override = g
	b.scale = Vector3.ONE * 1.4
	b.position = Vector3(0, 4.6 if kind == "catering" else (3.4 if kind == "bus" else 2.8), 0)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(b)
	info.beacon = b

func _physics_process(dt: float) -> void:
	t += dt
	if not ready_nav:
		if NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) > 0:
			ready_nav = true
		return
	for i in agents.size():
		var info: Dictionary = agents[i]
		var n: Node3D = info.node
		var a: NavigationAgent3D = info.agent
		if info.beacon:
			info.beacon.visible = fmod(t + i * 0.37, 0.9) < 0.3
			(info.beacon.material_override as ShaderMaterial).set_shader_parameter("intensity", 0.5 + 2.5 * night)
		if info.wait > 0.0:
			info.wait -= dt
			if info.wait <= 0.0:
				a.target_position = _destination(info)
			a.velocity = Vector3.ZERO
			continue
		if a.is_navigation_finished():
			info.wait = rng.randf_range(4.0, 20.0) if info.kind != "crew" else rng.randf_range(2.0, 10.0)
			continue
		var nxt := a.get_next_path_position()
		var dir := (nxt - n.global_position)
		dir.y = 0.0
		var desired: Vector3 = dir.normalized() * info.speed if dir.length() > 0.1 else Vector3.ZERO
		a.velocity = desired
		var v: Vector3 = info.vel
		v.y = 0.0
		n.global_position += v * dt
		n.global_position.y = 0.0
		if v.length() > 0.3:
			var yaw := atan2(-v.z, v.x)
			n.rotation.y = lerp_angle(n.rotation.y, yaw, clampf(dt * 4.0, 0.0, 1.0))

func _destination(info: Dictionary) -> Vector3:
	if info.kind == "crew":
		var h: Vector2 = info.home
		return Kit.P(h.x + rng.randf_range(-35, 35), h.y + rng.randf_range(-35, 35))
	var s: Array = near_stands[rng.randi() % near_stands.size()]
	var hd := deg_to_rad(90.0 - float(s[3]))
	var side := rng.randf_range(-1.0, 1.0) * 22.0
	return Kit.P(s[0] - cos(hd) * 25.0 - sin(hd) * side, s[1] - sin(hd) * 25.0 + cos(hd) * side)
