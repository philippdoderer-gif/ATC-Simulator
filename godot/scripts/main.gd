## ATC Tower 3D – Munich (EDDM). Godot 4.8, Forward+.
extends Node3D

var world: World
var traffic: Traffic
var center: Center
var radar: Radar
var net: Net
var t_snap := 0.0
var vehicles: Vehicles
var hud: Hud
var cam: Camera3D
var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var rain: GPUParticles3D
var night_f := 0.0
var refl_vp: SubViewport
var refl_cam: Camera3D
var hq := not (OS.has_feature("mobile") or OS.has_feature("web_ios") or OS.has_feature("web_android"))
var hour := 12.0
var live_time := true
var weather := 1        # 0 clear, 1 few, 2 overcast, 3 rain, 4 fog
var yaw := deg_to_rad(180.0)
var pitch_v := -0.08
var tracking := false
var selected: Dictionary = {}
var tA := 4.0
var tD := 10.0
var drift := Vector2.ZERO
var touches := {}
var pinch := 0.0
var shot_dir := ""
var tts_ok := false

func _ready() -> void:
	tts_ok = OS.get_name() != "Linux" or FileAccess.file_exists("/usr/lib/x86_64-linux-gnu/libspeechd.so.2")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shot_dir = a.substr(8); Cfg.started = true
		elif a.begins_with("--airport="):
			Cfg.airport = a.substr(10)
		elif a.begins_with("--position="):
			Cfg.position = a.substr(11)
		elif a.begins_with("--room="):
			Cfg.net_room = a.substr(7); Cfg.started = true
		elif a == "--host":
			Cfg.net_host = true
		elif a.begins_with("--broker="):
			Cfg.broker = a.substr(9)
	if not Cfg.started:
		add_child(Menu.new())
		return
	if FileAccess.file_exists("user://quality.txt"):
		hq = FileAccess.get_file_as_string("user://quality.txt").strip_edges() != "low"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Cfg.cfg().file))
	_environment()
	world = World.new()
	add_child(world)
	world.build(data, hq)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.setup(world)
	center = Center.new()
	add_child(center)
	center.setup(traffic, world)
	traffic.center = center
	vehicles = Vehicles.new()
	add_child(vehicles)
	vehicles.setup(world, traffic, 34 if hq else 18, 40 if hq else 16)
	cam = Camera3D.new()
	cam.near = 0.5
	cam.far = 140000.0
	cam.fov = 55.0
	var ca := CameraAttributesPractical.new()
	cam.attributes = ca
	add_child(cam)
	cam.position = world.tower_eye
	# look at the touchdown zone of the arrival runway
	var ra: Dictionary = world.RW[Cfg.cfg().arr[0]]
	var tdz := Vector2(ra.x + ra.ux * 600.0, ra.y + ra.uy * 600.0)
	var to := tdz - Vector2(world.tower_eye.x, -world.tower_eye.z)
	yaw = atan2(-to.x, to.y)
	_rain()
	hud = Hud.new()
	add_child(hud)
	hud.build()
	hud.quality.select(0 if hq else 1)
	hud.transmit.connect(_on_transmit)
	hud.select.connect(func(f): selected = f)
	hud.setting.connect(_on_setting)
	radar = Radar.new()
	radar.traffic = traffic; radar.center = center; radar.world = world
	hud.add_child(radar)
	hud.move_child(radar, 0)
	radar.set_anchors_preset(Control.PRESET_FULL_RECT)
	radar.offset_left = 10; radar.offset_top = 10; radar.offset_right = -310; radar.offset_bottom = -215
	radar.visible = Traffic.local("C")
	radar.picked.connect(func(f): selected = f; hud.selected = f; _strips())
	hud.radar_toggle.connect(func(on): radar.visible = on)
	traffic.radio.connect(_on_radio)
	center.radio.connect(_on_radio)
	traffic.changed.connect(_strips)
	center.changed.connect(_strips)
	traffic.scored.connect(func(p): traffic.score += p; _score())
	center.scored.connect(func(p): traffic.score += p; _score())
	_score()
	_apply_conditions()
	hud.menu.connect(func(): Cfg.started = false; get_tree().reload_current_scene())
	if Cfg.net_room != "":
		net = Net.new()
		add_child(net)
		net.state.connect(_on_state)
		net.command.connect(_on_remote_command)
		net.radio.connect(func(cs, msg, ctl):
			if not cs.begins_with("@"):
				_on_radio(cs, msg, ctl, false)
			elif cs == "@" + net.me:
				_on_radio("ATC", msg, "", false))
		net.connected.connect(func(): hud.net_lbl.text = "Room %s · %s · connected" % [Cfg.net_room, "host" if Cfg.net_host else "guest"]; _peers())
		net.failed.connect(func(w): hud.net_lbl.text = "Room %s · no connection (%s)" % [Cfg.net_room, w])
		net.peers_changed.connect(_peers)
		hud.net_lbl.visible = true
		hud.net_lbl.text = "Room %s · connecting..." % Cfg.net_room
		net.start(Cfg.net_room, Cfg.net_host)
		if not Cfg.net_host:
			traffic.remote = true
			center.remote = true
	if not traffic.remote:
		traffic.spawn_arrival(-5200.0)
		traffic.spawn_departure(true)
		traffic.spawn_departure(false)
		center.spawn_arrival(true)
		center.spawn_arrival()
	if shot_dir != "":
		_shots()

# ------------------------------------------------------------------ environment
func _environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = Kit.shader_mat("res://shaders/sky.gdshader")
	sky.sky_material = sky_mat
	sky_mat.set_shader_parameter("hdri", load("res://textures/sky_partly_cloudy.png"))
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		sky_mat.set_shader_parameter("hdri_gamma", 1.0)
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_aerial_perspective = 0.9
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	env.adjustment_color_correction = _grade_lut()
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 3500.0
	sun.directional_shadow_split_1 = 0.03
	sun.directional_shadow_split_2 = 0.12
	sun.directional_shadow_split_3 = 0.4
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.5
	sun.light_angular_distance = 0.5
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 0.9)
	moon.light_energy = 0.0
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.rotation_degrees = Vector3(-35, 140, 0)
	add_child(moon)

## colour grading: a 3D LUT with a gentle filmic S-curve, cool shadows and warm highlights
func _grade_lut() -> ImageTexture3D:
	var n := 17
	var imgs: Array[Image] = []
	for b in n:
		var img := Image.create(n, n, false, Image.FORMAT_RGB8)
		for g in n:
			for r in n:
				var c := Vector3(r, g, b) / float(n - 1)
				var l := c.dot(Vector3(0.2126, 0.7152, 0.0722))
				var curve := func(x: float) -> float: return x + 0.10 * x * (1.0 - x) * (x - 0.5) * 4.0
				c = Vector3(curve.call(c.x), curve.call(c.y), curve.call(c.z))
				var sh := 1.0 - smoothstep(0.0, 0.45, l)
				var hi := smoothstep(0.55, 1.0, l)
				c += Vector3(-0.012, 0.004, 0.022) * sh + Vector3(0.020, 0.008, -0.016) * hi
				img.set_pixel(r, g, Color(clampf(c.x, 0, 1), clampf(c.y, 0, 1), clampf(c.z, 0, 1)))
		imgs.append(img)
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGB8, n, n, n, false, imgs)
	return t

func _quality_effects() -> void:
	env.ssao_enabled = hq
	env.ssao_radius = 2.0
	env.ssao_intensity = 1.6
	env.ssil_enabled = hq
	env.ssr_enabled = hq and weather == 3
	env.ssr_max_steps = 56
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.0
	env.volumetric_fog_enabled = hq and (weather in [3, 4] or night_f > 0.5)
	# bloom: tight halo around lights plus a wide soft one (high quality only)
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(4, 0.6 if hq else 0.0)
	env.set_glow_level(6, 0.3 if hq else 0.0)
	_reflection(hq and weather == 3)
	get_viewport().msaa_3d = Viewport.MSAA_2X if hq else Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if not hq else Viewport.SCREEN_SPACE_AA_DISABLED
	get_viewport().use_taa = hq
	sun.shadow_enabled = true
	RenderingServer.directional_shadow_atlas_set_size(8192 if hq else 2048, true)

## sun direction for the airport; h = local time (hours)
func _sun_dir(h: float) -> Vector3:
	var c: Dictionary = Cfg.cfg()
	var dt := Time.get_datetime_dict_from_system(true)
	var doy: float = dt.day + (dt.month - 1) * 30.44
	var decl := deg_to_rad(-23.44) * cos(TAU / 365.0 * (doy + 10.0))
	var lat := deg_to_rad(c.lat)
	var utc: float = h - Cfg.utc_offset()
	var solar: float = utc + c.lon / 15.0
	var ha := deg_to_rad((solar - 12.0) * 15.0)
	var el := asin(sin(lat) * sin(decl) + cos(lat) * cos(decl) * cos(ha))
	var az := atan2(sin(ha), cos(ha) * sin(lat) - tan(decl) * cos(lat)) + PI   # from north, clockwise
	return Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))

func _apply_conditions() -> void:
	if live_time:
		var t := Time.get_time_dict_from_system(true)
		hour = fposmod(t.hour + t.minute / 60.0 + Cfg.utc_offset(), 24.0)
		hud.time_slider.set_value_no_signal(hour)
	var d := _sun_dir(hour)
	var el := asin(d.y)
	sun.look_at_from_position(Vector3.ZERO, -d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)
	var day := smoothstep(deg_to_rad(-4.0), deg_to_rad(12.0), el)
	var night := 1.0 - smoothstep(deg_to_rad(-7.0), deg_to_rad(3.0), el)
	var golden := (1.0 - smoothstep(deg_to_rad(2.0), deg_to_rad(18.0), el)) * (1.0 if weather <= 1 else 0.25)
	var cover: float = [0.0, 0.26, 0.85, 0.95, 0.6][weather]
	var overcast: float = [0.0, 0.0, 0.75, 0.95, 1.0][weather]
	sky_mat.set_shader_parameter("sun_dir", d)
	sun.light_color = Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.55, 0.28), golden * 0.85).lerp(Color(0.9, 0.92, 0.95), overcast)
	sun.light_energy = maxf(day, 0.0) * 1.35 * (1.0 - overcast * 0.8)
	sun.visible = el > deg_to_rad(-6.0)
	sun.shadow_opacity = 1.0 - overcast * 0.85
	moon.light_energy = night * 0.12 * (1.0 - overcast)
	sky_mat.set_shader_parameter("sun_col", sun.light_color)
	sky_mat.set_shader_parameter("coverage", cover)
	sky_mat.set_shader_parameter("overcast", overcast)
	env.ambient_light_energy = lerpf(0.25, 1.0, day)
	env.ambient_light_sky_contribution = 1.0
	env.background_energy_multiplier = lerpf(1.0, 1.0, day)
	# visibility
	var dens: float = [0.000035, 0.00005, 0.00009, 0.0005, 0.0016][weather]
	env.fog_density = dens
	var fogc := Color(0.62, 0.70, 0.80).lerp(Color(0.66, 0.66, 0.67), overcast).lerp(Color(0.02, 0.025, 0.04), night)
	fogc = fogc.lerp(Color(0.95, 0.62, 0.42), golden * (1.0 - night) * 0.4 * (1.0 - overcast))
	env.fog_light_color = fogc
	night_f = night
	env.volumetric_fog_density = 0.004 if weather == 4 else (0.0015 if weather == 3 else 0.0006)
	sky_mat.set_shader_parameter("hdri_mix", [0.0, 1.0, 0.55, 0.0, 0.0][weather])
	env.volumetric_fog_albedo = Color(0.9, 0.9, 0.92)
	env.volumetric_fog_length = 1200.0
	env.glow_intensity = lerpf(0.5, 1.2, night)
	env.tonemap_exposure = lerpf(1.0, 1.9, night)
	# Alps: visible on clear days, fade with haze
	world.alps.visible = weather <= 1
	world.alps_mat.set_shader_parameter("haze", fogc.lerp(Color(0.72, 0.8, 0.92), day * 0.3))
	world.alps_mat.set_shader_parameter("haze_amount", 0.5 if weather == 0 else 0.62)
	var wet := 1.0 if weather == 3 else (0.0)
	world.set_conditions(night, wet, night > 0.15 or weather >= 3)
	traffic.night = night
	traffic.wet = weather == 3
	vehicles.night = night
	if rain:
		rain.emitting = weather == 3
		rain.visible = weather == 3
	_quality_effects()
	hud.clock_lbl.text = "Local time %02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]

# ------------------------------------------------------------------ planar reflection (wet pavement)
## a second camera mirrored in the ground plane renders the scene (without ground and pavement, layer 2)
## into a small texture; the pavement shader projects each fragment with that camera's matrix
func _reflection(on: bool) -> void:
	if on and refl_vp == null:
		refl_vp = SubViewport.new()
		refl_vp.size = Vector2i(640, 360)
		refl_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		refl_vp.msaa_3d = Viewport.MSAA_DISABLED
		add_child(refl_vp)
		refl_cam = Camera3D.new()
		refl_cam.cull_mask = 0xFFFFF & ~2
		refl_cam.far = 9000.0
		refl_vp.add_child(refl_cam)
		for m: ShaderMaterial in world.pave_mats:
			m.set_shader_parameter("refl_tex", refl_vp.get_texture())
	if refl_vp:
		refl_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	for m: ShaderMaterial in world.pave_mats:
		m.set_shader_parameter("refl_on", 1.0 if on else 0.0)

func _update_reflection() -> void:
	if refl_vp == null or refl_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	var c := get_viewport().get_camera_3d()
	var t := c.global_transform
	var fwd := -t.basis.z
	var pos := Vector3(t.origin.x, -t.origin.y, t.origin.z)
	var f2 := Vector3(fwd.x, -fwd.y, fwd.z)
	refl_cam.fov = c.fov
	refl_cam.near = maxf(c.near, 0.5)
	refl_vp.size = Vector2i(get_viewport().size) / 2
	refl_cam.look_at_from_position(pos, pos + f2, Vector3.UP)
	var vp: Projection = refl_cam.get_camera_projection() * Projection(refl_cam.global_transform.affine_inverse())
	for m: ShaderMaterial in world.pave_mats:
		m.set_shader_parameter("refl_vp", vp)

func _rain() -> void:
	rain = GPUParticles3D.new()
	rain.amount = 9000 if hq else 3000
	rain.lifetime = 1.2
	rain.preprocess = 1.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(120, 5, 120)
	pm.direction = Vector3(0.1, -1, 0)
	pm.spread = 2.0
	pm.initial_velocity_min = 55.0
	pm.initial_velocity_max = 70.0
	pm.gravity = Vector3.ZERO
	rain.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 1.4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.78, 0.82, 0.9, 0.28)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	rain.draw_pass_1 = q
	rain.visibility_aabb = AABB(Vector3(-150, -120, -150), Vector3(300, 140, 300))
	rain.local_coords = false
	add_child(rain)

# ------------------------------------------------------------------ loop
func _process(dt: float) -> void:
	if world == null:
		return
	_update_reflection()
	if not traffic.remote:
		tA -= dt; tD -= dt
		var n := traffic.P.size() + center.C.size()
		if tA < 0.0:
			tA = randf_range(110.0, 170.0) * [1.6, 1.0, 0.65][Cfg.traffic] / Cfg.cfg().arr.size()
			if n < [8, 12, 16][Cfg.traffic]:
				center.spawn_arrival()
		if tD < 0.0:
			tD = randf_range(100.0, 150.0) * [1.6, 1.0, 0.65][Cfg.traffic] / Cfg.cfg().dep.size()
			if n < [8, 12, 16][Cfg.traffic]:
				traffic.spawn_departure()
	traffic.step(dt)
	center.step(dt)
	if net and net.host and net.up:
		t_snap += dt
		if t_snap > 0.5:
			t_snap = 0.0
			net.publish("s", {p = traffic.snapshot(), c = center.snapshot(), sc = traffic.score, h = snappedf(hour, 0.01), w = weather, live = live_time})
	drift += Vector2(0.0025, 0.001) * dt
	sky_mat.set_shader_parameter("drift", drift)
	if live_time and Engine.get_process_frames() % 600 == 0:
		_apply_conditions()
	cam.position = world.tower_eye
	if rain.visible:
		rain.global_position = cam.global_position + Vector3(0, 40, 0) - cam.global_basis.z * 60.0
	if tracking and not selected.is_empty() and selected.has("ac") and traffic.P.has(selected):
		var tgt: Vector3 = selected.ac.global_position + Vector3(0, 4, 0)
		cam.look_at(tgt)
		var e := cam.rotation
		yaw = e.y; pitch_v = e.x
	else:
		cam.rotation = Vector3(pitch_v, yaw, 0)

func _unhandled_input(e: InputEvent) -> void:
	if world == null:
		return
	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) and touches.size() < 2:
		_look(e.relative)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom(0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.1)
	elif e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)
		pinch = 0.0
	elif e is InputEventScreenDrag:
		touches[e.index] = e.position
		if touches.size() >= 2:
			var k := touches.values()
			var d: float = k[0].distance_to(k[1])
			if pinch > 0.0: _zoom(pinch / d)
			pinch = d
		else:
			_look(e.relative)
	elif e is InputEventMagnifyGesture:
		_zoom(1.0 / e.factor)

func _look(rel: Vector2) -> void:
	tracking = false
	hud.track.set_pressed_no_signal(false)
	var k := cam.fov / 55.0 * 0.0045
	yaw -= rel.x * k
	pitch_v = clampf(pitch_v - rel.y * k, -1.3, 0.6)

func _zoom(f: float) -> void:
	cam.fov = clampf(cam.fov * f, 1.5, 75.0)

# ------------------------------------------------------------------ ui glue
func _score() -> void:
	hud.score_lbl.text = "Score %d" % traffic.score

func _strips() -> void:
	hud.strips(traffic.P, center.C)

func _on_transmit(t: String) -> void:
	hud.add_log("You", t)
	if net and not net.host:
		net.publish("c", {id = net.me, role = Cfg.position, text = t, sel = selected.get("cs", "")})
		return
	var r := _exec(t, selected, Cfg.position)
	if r != "":
		hud.add_log("ATC", r)

## run a transmission on the simulation (host / single player); routes to Center or Ground/Tower
func _exec(t: String, sel: Dictionary, role: String) -> String:
	var s := " " + t.to_lower() + " "
	var hit := func(f: Dictionary) -> bool: return s.contains(f.cs.to_lower()) or s.contains(" " + f.num.to_lower() + " ")
	for f in center.C:
		if hit.call(f):
			return center.parse(t, f, role)
	for f in traffic.P:
		if hit.call(f):
			return traffic.parse(t, f, role)
	if not sel.is_empty() and center.C.has(sel):
		return center.parse(t, sel, role)
	return traffic.parse(t, sel, role)

func _find(cs: String) -> Dictionary:
	for f in traffic.P + center.C:
		if f.cs == cs:
			return f
	return {}

func _on_remote_command(m: Dictionary) -> void:
	var role := str(m.get("role", "tower"))
	if not Cfg.ROLES.has(role):
		return
	var r := _exec(str(m.get("text", "")), _find(str(m.get("sel", ""))), role)
	if r != "":
		net.publish("r", {cs = "@" + str(m.id), msg = r, ctl = ""})

func _on_state(m: Dictionary) -> void:
	traffic.apply(m.get("p", []))
	center.apply(m.get("c", []))
	traffic.score = int(m.get("sc", 0)); _score()
	var w := int(m.get("w", weather))
	var h := float(m.get("h", hour))
	if w != weather or absf(h - hour) > 0.05:
		weather = w; hour = h; live_time = false
		hud.weather.select(w)
		_apply_conditions()

func _peers() -> void:
	if net == null:
		return
	if net.host:
		traffic.humans = net.human_roles()
	var names := [Cfg.net_name + " (" + Cfg.ROLE_NAMES[Cfg.position] + ")"]
	for k in net.peers:
		names.append("%s (%s)" % [net.peers[k].name, Cfg.ROLE_NAMES.get(net.peers[k].role, "?")])
	hud.net_lbl.text = "Room %s · %s\n%s" % [Cfg.net_room, "host" if net.host else "guest", "\n".join(names)]

func _on_radio(cs: String, msg: String, ctl := "", relay := true) -> void:
	if net and net.host and relay:
		net.publish("r", {cs = cs, msg = msg, ctl = ctl})
	hud.add_log(Traffic.who(cs, ctl) if ctl != "" else cs, msg)
	if not tts_ok or (ctl != "" and not Traffic.local(ctl)):
		return
	var voices := DisplayServer.tts_get_voices_for_language("en")
	if voices.size() > 0:
		DisplayServer.tts_speak(msg + ", " + cs, voices[abs(cs.hash()) % voices.size()], 80, 1.0, 1.1)

func _on_setting(n: String, v: Variant) -> void:
	match n:
		"time":
			hour = v; live_time = false; hud.realtime.set_pressed_no_signal(false)
		"realtime":
			live_time = v
		"weather":
			weather = v
		"quality":
			hq = v == 0
			var f := FileAccess.open("user://quality.txt", FileAccess.WRITE)
			f.store_string("high" if hq else "low")
		"track":
			tracking = v
			if v:
				cam.fov = 12.0
			else:
				cam.fov = 55.0
	_apply_conditions()

# ------------------------------------------------------------------ automated screenshots (testing)
func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir.path_join(name + ".png"))
	print("shot ", name)

func _shots() -> void:
	live_time = false
	DirAccess.make_dir_recursive_absolute(shot_dir)
	traffic.P[0].clr = true
	await get_tree().create_timer(1.0).timeout
	# yaw: 0 = north, 90 = west, 180 = south, 270 = east
	var views := [
		["day_apron", 11.0, 1, 200.0, -0.12, 55.0],
		["day_east", 11.0, 1, 285.0, -0.04, 40.0],
		["alps", 15.0, 0, 182.0, 0.0, 22.0],
		["dusk", 16.6, 1, 235.0, -0.05, 55.0],
		["night", 22.0, 0, 200.0, -0.12, 55.0],
		["rain", 13.0, 3, 200.0, -0.12, 55.0],
		["fog", 9.0, 4, 200.0, -0.10, 55.0],
	]
	for v in views:
		hour = v[1]; weather = v[2]
		yaw = deg_to_rad(v[3]); pitch_v = v[4]; cam.fov = v[5]
		_apply_conditions()
		for i in 6:
			await get_tree().process_frame
		await _snap(v[0])
	# follow the arrival through the flare with binoculars
	weather = 1; hour = 12.0; _apply_conditions()
	var f: Dictionary = traffic.P[0]
	f.d = -900.0; f.alt = (400.0 - f.d) * Traffic.GS; f.st = "final"
	selected = f; tracking = true; cam.fov = 2.2
	while f.st == "final" and f.alt > 4.0:
		traffic.step(0.1)
	for i in 4:
		await get_tree().process_frame
	await _snap("flare_closeup")
	while f.st == "final":
		traffic.step(0.05)
	for i in 30:
		traffic.step(1.0 / 30.0)
		await get_tree().process_frame
	await _snap("touchdown_smoke")
	# departure rotating
	var dep: Dictionary = {}
	for o in traffic.P:
		if o.dep:
			dep = o
	if not dep.is_empty():
		dep.pos = traffic._hold_point(dep.rw); dep.st = "hold"
		traffic.command(dep, "takeoff")
		while dep.st != "takeoff":
			traffic.step(0.1)
		while dep.v < 72.0:
			traffic.step(0.1)
		selected = dep; cam.fov = 3.0
		for i in 30:
			traffic.step(1.0 / 15.0)
			await get_tree().process_frame
		await _snap("rotation")
	# apron life close-up
	tracking = false
	cam.fov = 9.0
	for i in 10:
		await get_tree().process_frame
	var busy_spot: Vector3 = vehicles.agents[0].node.global_position
	for a in vehicles.agents:
		if a.kind != "crew" and a.node.global_position.distance_to(cam.position) < busy_spot.distance_to(cam.position):
			busy_spot = a.node.global_position
	cam.look_at(busy_spot)
	yaw = cam.rotation.y; pitch_v = cam.rotation.x
	for i in 4:
		await get_tree().process_frame
	await _snap("apron_vehicles")
	hour = 8.25; _apply_conditions()
	yaw = deg_to_rad(285.0); pitch_v = -0.03; cam.fov = 55.0
	for i in 6:
		await get_tree().process_frame
	await _snap("sunrise")
	get_tree().quit()
