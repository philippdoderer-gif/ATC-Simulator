## Procedural twin-jet airliner (A320 family proportions; widebody = scaled). Origin: ground under the main gear,
## nose along local +X. Pitch rotates around the main gear like the real thing during rotation and flare.
class_name Aircraft
extends Node3D

const FUS_Y := 3.9            # fuselage axis height
const MAIN_X := -1.0          # main gear station (model coordinates before shift)

static var _meshes := {}
static var _wing_mat: StandardMaterial3D
static var _dark_mat: StandardMaterial3D
static var _gear_mat: StandardMaterial3D
static var _glow_shader: Shader
static var _smoke_mat: ShaderMaterial

var body: Node3D               # pitches around the main gear
var gear: Node3D
var gear_down := true
var gear_t := 1.0              # 1 = down, 0 = up
var strobe_t := 0.0
var beacon: Array[MeshInstance3D] = []
var strobes: Array[MeshInstance3D] = []
var land_glow: Array[MeshInstance3D] = []
var land_spot: SpotLight3D
var landing_lights := false
var fus_mat: ShaderMaterial
var smoke: Array[GPUParticles3D] = []
var spray: GPUParticles3D
var pitch := 0.0               # degrees, nose up positive
var roll := 0.0
var compress := 0.0            # gear compression bounce (m)

func setup(accent: Color, style: Dictionary, wide := false) -> void:
	if _meshes.is_empty():
		_build_shared()
	body = Node3D.new()
	add_child(body)
	var s := 1.72 if wide else 1.0
	body.scale = Vector3.ONE * s
	fus_mat = Kit.shader_mat("res://shaders/fuselage.gdshader")
	fus_mat.set_shader_parameter("accent", accent)
	fus_mat.set_shader_parameter("belly", style.get("belly", 0.0))
	fus_mat.set_shader_parameter("top", style.get("top", 0.0))
	fus_mat.set_shader_parameter("cheat", style.get("cheat", 0.0))
	var tail := Kit.std(accent, 0.35, 0.1)
	tail.clearcoat_enabled = true
	var eng := Kit.std(style.get("engine", Color(0.9, 0.9, 0.92)), 0.35, 0.3)
	var off := Vector3(-MAIN_X, 0, 0)
	_part(_meshes.fuselage, fus_mat, off)
	_part(_meshes.wings, _wing_mat, off)
	_part(_meshes.fin, tail, off)
	_part(_meshes.winglets, tail, off)
	_part(_meshes.nacelles, eng, off)
	_part(_meshes.intakes, _dark_mat, off)
	gear = Node3D.new()
	body.add_child(gear)
	var g := MeshInstance3D.new()
	g.mesh = _meshes.gear
	g.material_override = _gear_mat
	g.position = off
	gear.add_child(g)
	# lights
	var red := Color(1.0, 0.1, 0.05); var green := Color(0.1, 1.0, 0.3); var white := Color(1, 1, 1)
	_glow(Vector3(0, FUS_Y + 2.05, 0) + off, red, 1.4, beacon)
	_glow(Vector3(0, FUS_Y - 2.05, 0) + off, red, 1.4, beacon)
	_glow(Vector3(-5.6, FUS_Y - 0.3, -17.0) + off, red, 1.0, [])
	_glow(Vector3(-5.6, FUS_Y - 0.3, 17.0) + off, green, 1.0, [])
	_glow(Vector3(-6.2, FUS_Y - 0.3, -17.1) + off, white, 2.2, strobes)
	_glow(Vector3(-6.2, FUS_Y - 0.3, 17.1) + off, white, 2.2, strobes)
	_glow(Vector3(-18.8, FUS_Y + 0.2, 0) + off, white, 1.6, strobes)
	for z in [-2.4, 2.4]:
		_glow(Vector3(2.8, FUS_Y - 1.5, z) + off, Color(1.0, 0.96, 0.88), 4.5, land_glow)
	_glow(Vector3(13.6, 1.6, 0) + off, Color(1.0, 0.96, 0.88), 3.5, land_glow)
	land_spot = SpotLight3D.new()
	land_spot.position = Vector3(13.6, 1.6, 0) + off
	land_spot.rotation_degrees = Vector3(0, -90, 0)
	land_spot.rotate_object_local(Vector3.RIGHT, deg_to_rad(-4))
	land_spot.spot_range = 450.0
	land_spot.spot_angle = 14.0
	land_spot.light_energy = 0.0
	land_spot.light_color = Color(1.0, 0.95, 0.85)
	land_spot.shadow_enabled = false
	body.add_child(land_spot)
	# tyre smoke on touchdown, spray when wet
	for z in [-3.8, 3.8]:
		var p := _particles(24, 2.8, 0.0, Color(0.92, 0.92, 0.92, 1))
		p.position = Vector3(0, 0.6, z)
		p.one_shot = true
		p.emitting = false
		add_child(p)
		smoke.append(p)
	spray = _particles(40, 1.2, 4.0, Color(0.82, 0.86, 0.9, 0.7))
	spray.position = Vector3(-6, 0.5, 0)
	spray.emitting = false
	add_child(spray)
	set_landing_lights(false)

func _part(m: Mesh, mat: Material, off: Vector3) -> void:
	var o := MeshInstance3D.new()
	o.mesh = m
	o.material_override = mat
	o.position = off
	body.add_child(o)

func _glow(p: Vector3, c: Color, size: float, into: Array) -> void:
	var o := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	o.mesh = q
	var m := ShaderMaterial.new()
	m.shader = _glow_shader
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("intensity", 1.0)
	o.material_override = m
	o.scale = Vector3.ONE * size
	o.position = p
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(o)
	into.append(o)

func _particles(amount: int, life: float, rate_spread: float, c: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.85 if rate_spread == 0.0 else 0.0
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(-1, 0.4, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3(0, 0.6, 0)
	pm.damping_min = 1.5
	pm.damping_max = 3.0
	pm.scale_min = 3.5
	pm.scale_max = 6.5
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4)); curve.add_point(Vector2(1, 2.2))
	var ct := CurveTexture.new(); ct.curve = curve
	pm.scale_curve = ct
	var grad := Gradient.new()
	grad.set_color(0, c); grad.set_color(1, Color(c.r, c.g, c.b, 0.0))
	var gt := GradientTexture1D.new(); gt.gradient = grad
	pm.color_ramp = gt
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.material = _smoke_mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-200, -10, -200), Vector3(400, 60, 400))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

# ------------------------------------------------------------------ behaviour
func set_landing_lights(on: bool) -> void:
	landing_lights = on
	for g in land_glow:
		g.visible = on

func touchdown() -> void:
	compress = 0.35
	for p in smoke:
		p.restart()
		p.emitting = true

func set_gear(down: bool) -> void:
	gear_down = down

func tick(dt: float, night: float, wet: bool, ground_speed: float, on_ground: bool) -> void:
	strobe_t += dt
	var on := fmod(strobe_t, 1.2)
	for b in beacon:
		b.visible = fmod(strobe_t, 1.0) < 0.12
	for s in strobes:
		s.visible = on < 0.05 or (on > 0.15 and on < 0.2)
	land_spot.light_energy = (14.0 * night + 1.0) if landing_lights else 0.0
	for g in land_glow:
		(g.material_override as ShaderMaterial).set_shader_parameter("intensity", 0.6 + 2.2 * night)
	gear_t = move_toward(gear_t, 1.0 if gear_down else 0.0, dt / 6.0)
	gear.visible = gear_t > 0.02
	gear.position.y = (1.0 - gear_t) * 1.6
	gear.scale = Vector3(1, maxf(gear_t, 0.05), 1)
	compress = move_toward(compress, 0.0, dt * 0.5) if compress > 0.0 else 0.0
	var bounce := sin((0.35 - compress) * 40.0) * compress * 0.5
	body.position.y = -bounce
	body.rotation = Vector3(deg_to_rad(roll), 0, deg_to_rad(pitch))
	spray.emitting = wet and on_ground and ground_speed > 25.0
	(fus_mat as ShaderMaterial).set_shader_parameter("night", night)

# ------------------------------------------------------------------ geometry (built once, shared)
static func _build_shared() -> void:
	_wing_mat = Kit.std(Color(0.78, 0.80, 0.83), 0.35, 0.55)
	_dark_mat = Kit.std(Color(0.05, 0.05, 0.06), 0.5, 0.6)
	_gear_mat = Kit.std(Color(0.25, 0.26, 0.28), 0.5, 0.4)
	_glow_shader = load("res://shaders/glow_sprite.gdshader")
	_smoke_mat = Kit.shader_mat("res://shaders/smoke.gdshader")
	# fuselage: tail (x = -18.8) .. nose (x = 18.8)
	var k := Kit.new()
	var prof := [Vector2(-18.8, 0.18), Vector2(-17.6, 0.55), Vector2(-15.5, 1.05), Vector2(-12.5, 1.65), Vector2(-9.5, 1.95),
		Vector2(-7.0, 1.98), Vector2(11.5, 1.98), Vector2(13.6, 1.90), Vector2(15.3, 1.70), Vector2(16.6, 1.38),
		Vector2(17.6, 1.00), Vector2(18.3, 0.58), Vector2(18.7, 0.22), Vector2(18.82, 0.0)]
	k.lathe(prof, 32, Vector3(0, FUS_Y, 0))
	# belly fairing
	_meshes.fuselage = k.mesh()
	# wings + stabilisers
	var w := Kit.new()
	for side in [-1.0, 1.0]:
		_surface(w, Vector3(3.6, FUS_Y - 1.1, 1.6 * side), 7.4, Vector3(-4.6, FUS_Y - 1.1 + 1.35, 16.9 * side), 1.6, 0.12, 0.10)
		_surface(w, Vector3(-13.6, FUS_Y + 0.4, 0.8 * side), 4.4, Vector3(-17.4, FUS_Y + 1.0, 6.2 * side), 1.5, 0.10, 0.09)
		# wing-root fairing block
		w.box(Vector3(0.0, FUS_Y - 1.45, 0.9 * side), Vector3(7.0, 0.9, 1.4))
	_meshes.wings = w.mesh()
	# vertical fin (in the x-y plane)
	var f := Kit.new()
	_fin(f, Vector3(-11.2, FUS_Y + 1.4, 0), 6.3, Vector3(-16.6, FUS_Y + 7.6, 0), 2.4, 0.10)
	_meshes.fin = f.mesh()
	# sharklets
	var sk := Kit.new()
	for side in [-1.0, 1.0]:
		_fin(sk, Vector3(-4.3, FUS_Y + 0.25, 16.9 * side), 1.6, Vector3(-5.9, FUS_Y + 2.6, 17.15 * side), 0.6, 0.08)
	_meshes.winglets = sk.mesh()
	# engines
	var nk := Kit.new()
	var ik := Kit.new()
	for side in [-1.0, 1.0]:
		var c := Vector3(1.1, FUS_Y - 2.45, 5.75 * side)
		nk.lathe([Vector2(-1.2, 0.0), Vector2(-0.9, 0.42), Vector2(-0.4, 0.62), Vector2(0.0, 0.88), Vector2(1.0, 1.02), Vector2(2.6, 1.07), Vector2(3.4, 1.0), Vector2(3.62, 0.9)], 24, c)
		ik.lathe([Vector2(3.0, 0.0), Vector2(3.05, 0.35), Vector2(3.1, 0.86), Vector2(3.62, 0.9)], 20, c)
		# pylon
		nk.box(c + Vector3(0.6, 1.05, 0), Vector3(4.6, 0.9, 0.35))
	_meshes.nacelles = nk.mesh()
	_meshes.intakes = ik.mesh()
	# landing gear (down position)
	var g := Kit.new()
	for z in [-3.8, 3.8]:
		g.cyl(Vector3(MAIN_X, 0.6, z), Vector3(MAIN_X, FUS_Y - 1.1, z * 0.85), 0.16, 8)
		for dz in [-0.45, 0.45]:
			g.cyl(Vector3(MAIN_X, 0.58, z + dz - 0.18), Vector3(MAIN_X, 0.58, z + dz + 0.18), 0.58, 14)
	g.cyl(Vector3(13.6, 0.4, 0), Vector3(13.6, FUS_Y - 1.6, 0), 0.11, 8)
	for dz in [-0.28, 0.28]:
		g.cyl(Vector3(13.6, 0.38, dz - 0.12), Vector3(13.6, 0.38, dz + 0.12), 0.38, 12)
	_meshes.gear = g.mesh()

## Tapered, swept lifting surface with a NACA-like section. root/tip are leading-edge points.
static func _surface(k: Kit, root: Vector3, rc: float, tip: Vector3, tc: float, rt: float, tt: float) -> void:
	var N := 12
	var top := []; var bot := []
	for sec in [[root, rc, rt], [tip, tc, tt]]:
		var le: Vector3 = sec[0]; var ch: float = sec[1]; var t: float = sec[2]
		var rowt := []; var rowb := []
		for i in N + 1:
			var c := pow(float(i) / N, 1.6)
			var ht := 5.0 * t * (0.2969 * sqrt(c) - 0.126 * c - 0.3516 * c * c + 0.2843 * c * c * c - 0.1036 * c * c * c * c) * ch
			var p := le + Vector3(-c * ch, 0, 0)
			rowt.append(p + Vector3(0, ht * 1.15, 0))
			rowb.append(p - Vector3(0, ht * 0.85, 0))
		top.append(rowt); bot.append(rowb)
	k.grid(top, Vector3.UP)
	k.grid(bot, Vector3.DOWN)
	# tip cap
	var tt2: Array = top[1]; var tb: Array = bot[1]
	var out := Vector3(0, 0, signf(tip.z - root.z))
	for i in N:
		k.ftri(tt2[i], tt2[i + 1], tb[i + 1], out)
		k.ftri(tt2[i], tb[i + 1], tb[i], out)

static func _fin(k: Kit, root: Vector3, rc: float, tip: Vector3, tc: float, t: float) -> void:
	var N := 10
	var a := []; var b := []
	for sec in [[root, rc], [tip, tc]]:
		var le: Vector3 = sec[0]; var ch: float = sec[1]
		var ra := []; var rb := []
		for i in N + 1:
			var c := pow(float(i) / N, 1.6)
			var ht := 5.0 * t * (0.2969 * sqrt(c) - 0.126 * c - 0.3516 * c * c + 0.2843 * c * c * c - 0.1036 * c * c * c * c) * ch
			var p := le + Vector3(-c * ch, 0, 0)
			ra.append(p + Vector3(0, 0, ht)); rb.append(p - Vector3(0, 0, ht))
		a.append(ra); b.append(rb)
	k.grid(a, Vector3.BACK)
	k.grid(b, Vector3.FORWARD)
	var ta: Array = a[1]; var tb: Array = b[1]
	for i in N:
		k.ftri(ta[i], ta[i + 1], tb[i + 1], Vector3.UP)
		k.ftri(ta[i], tb[i + 1], tb[i], Vector3.UP)
