## Radar scope (Center position): range rings, extended runway centrelines, fixes, targets with trails and data blocks.
## Click a target to select it; mouse wheel / pinch zooms, right-drag pans.
class_name Radar
extends Control

signal picked(f: Dictionary)

var traffic: Traffic
var center: Center
var world: World
var scale_m := 160000.0      # metres across the short side
var offset := Vector2.ZERO   # map metres at the scope centre
var selected: Dictionary = {}
var font: Font

func _ready() -> void:
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true

func _process(_dt: float) -> void:
	if visible:
		queue_redraw()

func to_screen(p: Vector2) -> Vector2:
	var k := minf(size.x, size.y) / scale_m
	return size * 0.5 + Vector2(p.x - offset.x, -(p.y - offset.y)) * k

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.035, 0.03, 0.96))
	var k := minf(size.x, size.y) / scale_m
	var o := to_screen(Vector2.ZERO)
	for nm in [5, 10, 20, 30, 40, 60, 80]:
		draw_arc(o, nm * Center.NM * k, 0, TAU, 96, Color(0.2, 0.42, 0.32, 0.35), 1.0)
		draw_string(font, o + Vector2(3, -nm * Center.NM * k - 2), "%d" % nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.3, 0.55, 0.4, 0.6))
	# runways + extended centrelines with 1 NM ticks
	for n in world.RW:
		var r: Dictionary = world.RW[n]
		var a := Vector2(r.x, r.y); var u := Vector2(r.ux, r.uy)
		draw_line(to_screen(a), to_screen(a + u * r.len), Color(0.85, 0.9, 0.85), 3.0)
		if Cfg.cfg().arr.has(n):
			draw_line(to_screen(a), to_screen(a - u * 20.0 * Center.NM), Color(0.3, 0.6, 0.45, 0.6), 1.0)
			for i in range(1, 21):
				var p := to_screen(a - u * i * Center.NM)
				var nrm := Vector2(-u.y, -u.x) * (6.0 if i % 5 == 0 else 3.0)
				draw_line(p - nrm, p + nrm, Color(0.3, 0.6, 0.45, 0.6), 1.0)
	# fixes
	for fx in center.fixes:
		var p := to_screen(center.fixes[fx])
		var col := Color(0.55, 0.75, 0.9, 0.8) if center.ent.has(fx) else (Color(0.9, 0.7, 0.4, 0.8) if center.ex.has(fx) else Color(0.5, 0.6, 0.6, 0.6))
		draw_polyline(PackedVector2Array([p + Vector2(0, -6), p + Vector2(5, 4), p + Vector2(-5, 4), p + Vector2(0, -6)]), col, 1.2)
		draw_string(font, p + Vector2(7, 4), fx, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
	# center targets
	for f in center.C:
		var p := to_screen(f.pos)
		for i in f.trail.size():
			draw_circle(to_screen(f.trail[i]), 2.0, Color(0.5, 0.9, 0.6, 0.5 - i * 0.07))
		var col := Color(1, 0.3, 0.25) if f.conflict else (Color(0.3, 1.0, 0.75) if f == selected else (Color(0.95, 0.95, 0.85) if f.rc or not Traffic.local("C") else Color(0.95, 0.8, 0.3)))
		draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), col, false, 1.5)
		var h := deg_to_rad(f.hdg)
		var lead: Vector2 = f.pos + Vector2(sin(h), cos(h)) * f.spd * Center.KT * 60.0
		draw_line(p, to_screen(lead), col, 1.0)
		var trend := "+" if f.ta > f.alt + 50.0 else ("-" if f.ta < f.alt - 50.0 else " ")
		var l1: String = f.cs
		var l2 := "%03d%s%03d %d" % [int(f.alt / 100.0), trend, int(f.ta / 100.0), int(f.spd / 10.0)]
		var l3: String = ("ILS " + f.rw) if f.ils else (("dct " + f.dct) if f.dct != "" else ("H%03d" % int(f.th) if f.th >= 0.0 else "")) + ("  " + f.exit if f.dep else "")
		draw_line(p + Vector2(5, -5), p + Vector2(14, -14), col, 1.0)
		draw_string(font, p + Vector2(16, -26), l1, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		draw_string(font, p + Vector2(16, -13), l2, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		draw_string(font, p + Vector2(16, 0), l3, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col * Color(1, 1, 1, 0.8))
	# tower traffic (airborne finals / departures)
	for f in traffic.P:
		if f.st in ["final", "takeoff", "goaround"]:
			var p := to_screen(f.pos)
			draw_circle(p, 3.0, Color(0.55, 0.75, 1.0))
			draw_string(font, p + Vector2(6, -4), "%s %03d" % [f.cs, int(f.alt * 3.281 / 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.75, 1.0, 0.8))
	draw_string(font, Vector2(10, size.y - 10), "%s RADAR  ·  range %d NM  ·  wheel: zoom · right-drag: pan · click: select" % [Cfg.cfg().icao, int(scale_m / Center.NM / 2.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.4, 0.7, 0.5, 0.8))

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: scale_m = maxf(scale_m * 0.85, 15000.0)
			MOUSE_BUTTON_WHEEL_DOWN: scale_m = minf(scale_m * 1.18, 400000.0)
			MOUSE_BUTTON_LEFT:
				var best := {}
				var bd := 30.0
				for f in center.C + traffic.P.filter(func(o): return o.st in ["final", "takeoff", "goaround"]):
					var d := to_screen(f.pos).distance_to(e.position)
					if d < bd:
						bd = d; best = f
				if not best.is_empty():
					selected = best
					picked.emit(best)
		accept_event()
	elif e is InputEventMouseMotion and (e.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)):
		var k := minf(size.x, size.y) / scale_m
		offset += Vector2(-e.relative.x, e.relative.y) / k
		accept_event()
	elif e is InputEventMagnifyGesture:
		scale_m = clampf(scale_m / e.factor, 15000.0, 400000.0)
		accept_event()
	elif e is InputEventScreenDrag:
		var k := minf(size.x, size.y) / scale_m
		offset += Vector2(-e.relative.x, e.relative.y) / k
		accept_event()
