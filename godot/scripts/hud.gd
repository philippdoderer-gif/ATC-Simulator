## On-screen tower interface: settings, flight strips, radio log, command buttons, text transmission.
class_name Hud
extends CanvasLayer

signal transmit(text: String)
signal select(f: Dictionary)
signal setting(name: String, value: Variant)
signal menu
signal radar_toggle(on: bool)

var score_lbl: Label
var clock_lbl: Label
var strips_box: VBoxContainer
var log_box: RichTextLabel
var entry: LineEdit
var time_slider: HSlider
var realtime: CheckBox
var weather: OptionButton
var quality: OptionButton
var track: Button
var selected: Dictionary = {}
var radar_btn: Button
var net_lbl: Label
var root_panels: Array = []

func _panel(anchor: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.10, 0.78)
	sb.border_color = Color(0.17, 0.22, 0.36)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	p.set_anchors_preset(anchor)
	add_child(p)
	root_panels.append(p)
	return p

func build() -> void:
	var top := _panel(Control.PRESET_TOP_LEFT)
	top.position = Vector2(10, 10)
	var v := VBoxContainer.new(); top.add_child(v)
	var c: Dictionary = Cfg.cfg()
	var title := Label.new(); title.text = "%s %s – %s" % [c.icao, Cfg.ROLE_NAMES[Cfg.position], c.name]; title.add_theme_font_size_override("font_size", 18); v.add_child(title)
	score_lbl = Label.new(); v.add_child(score_lbl)
	clock_lbl = Label.new(); v.add_child(clock_lbl)
	var h := HBoxContainer.new(); v.add_child(h)
	time_slider = HSlider.new(); time_slider.min_value = 0; time_slider.max_value = 24; time_slider.step = 0.05; time_slider.custom_minimum_size.x = 170
	time_slider.value_changed.connect(func(x): setting.emit("time", x))
	h.add_child(time_slider)
	realtime = CheckBox.new(); realtime.text = "Live"; realtime.button_pressed = true
	realtime.toggled.connect(func(x): setting.emit("realtime", x))
	h.add_child(realtime)
	weather = OptionButton.new()
	for w in ["Clear", "Few clouds", "Overcast", "Rain", "Fog"]:
		weather.add_item(w)
	weather.select(1)
	weather.item_selected.connect(func(i): setting.emit("weather", i))
	v.add_child(weather)
	quality = OptionButton.new()
	for q in ["Quality: High", "Quality: Low (iPad/phone)"]:
		quality.add_item(q)
	quality.item_selected.connect(func(i): setting.emit("quality", i))
	v.add_child(quality)
	track = Button.new(); track.text = "Binoculars on selected"; track.toggle_mode = true
	track.toggled.connect(func(x): setting.emit("track", x))
	v.add_child(track)
	radar_btn = Button.new(); radar_btn.text = "Radar scope"; radar_btn.toggle_mode = true; radar_btn.button_pressed = Traffic.local("C")
	radar_btn.toggled.connect(func(x): radar_toggle.emit(x))
	v.add_child(radar_btn)
	net_lbl = Label.new(); net_lbl.add_theme_font_size_override("font_size", 13); net_lbl.modulate = Color(0.6, 1.0, 0.8); net_lbl.visible = false; v.add_child(net_lbl)
	var mb := Button.new(); mb.text = "Main menu"; mb.pressed.connect(func(): menu.emit()); v.add_child(mb)
	var hint := Label.new(); hint.text = "Drag: look · Wheel/pinch: zoom"; hint.add_theme_font_size_override("font_size", 12); hint.modulate = Color(1, 1, 1, 0.7); v.add_child(hint)
	var credit := Label.new(); credit.text = "Map data © OpenStreetMap contributors (ODbL)"; credit.add_theme_font_size_override("font_size", 11); credit.modulate = Color(1, 1, 1, 0.5); v.add_child(credit)

	var right := _panel(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.offset_left = -310; right.offset_right = -10; right.offset_top = 10
	var rv := VBoxContainer.new(); right.add_child(rv)
	var st := Label.new(); st.text = "Flight strips"; rv.add_child(st)
	var sc := ScrollContainer.new(); sc.custom_minimum_size = Vector2(280, 330); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; rv.add_child(sc)
	strips_box = VBoxContainer.new(); strips_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(strips_box)

	var bot := _panel(Control.PRESET_BOTTOM_WIDE)
	bot.offset_left = 10; bot.offset_right = -10; bot.offset_bottom = -10; bot.offset_top = -200
	var bv := VBoxContainer.new(); bot.add_child(bv)
	log_box = RichTextLabel.new(); log_box.custom_minimum_size.y = 84; log_box.scroll_following = true; log_box.bbcode_enabled = true
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bv.add_child(log_box)
	var flow := HFlowContainer.new(); bv.add_child(flow)
	var row: Container = flow
	var cmds := []
	if Traffic.local("C"):
		cmds += [["Radar contact", "radar contact"], ["Direct IF", "direct IF{rw}"], ["Cleared ILS", "cleared ILS approach"], ["Contact tower", "contact tower"], ["Climb FL110", "climb flight level 110"], ["Next sector", "contact next sector"]]
	if Traffic.local("G"):
		cmds += [["Pushback", "pushback approved"], ["Taxi to holding", "taxi to holding point"], ["Taxi to stand", "taxi to stand"], ["Hold position", "hold position"], ["Continue", "continue taxi"]]
	if Traffic.local("T"):
		cmds += [["Cleared to land", "cleared to land"], ["Line up", "line up and wait"], ["Takeoff", "cleared for takeoff"], ["Go around", "go around"]]
	for c2 in cmds:
		var b := Button.new(); b.text = c2[0]
		var cmd: String = c2[1]
		b.pressed.connect(func():
			if selected.is_empty():
				add_log("TOWER", "(select a flight strip first)")
			else:
				transmit.emit("%s %s %s" % [selected.tel, selected.num, cmd.replace("{rw}", selected.rw)]))
		row.add_child(b)
	var row2 := HBoxContainer.new(); bv.add_child(row2)
	row = row2
	entry = LineEdit.new(); var rw: String = Cfg.cfg().arr[0]
	entry.placeholder_text = "or type: " + ("Lufthansa 456 turn left heading 250, descend 5000, cleared ILS" if Cfg.position == "center" else ("Lufthansa 456 cleared to land runway %s%s" % [rw.substr(0, 2), {"R": " right", "L": " left", "C": " center"}.get(rw.substr(2), "")] if Traffic.local("T") else "Speedbird 12A pushback approved"))
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.text_submitted.connect(func(t):
		if t.strip_edges() != "":
			transmit.emit(t.strip_edges())
		entry.text = "")
	row.add_child(entry)

func add_log(who: String, msg: String) -> void:
	if who.begins_with("("):
		log_box.append_text("[color=#6a7388]%s: %s[/color]\n" % [who, msg])
	else:
		log_box.append_text("[color=#8fb8ff]%s[/color]: %s\n" % [who, msg])

func strips(P: Array, CC: Array = []) -> void:
	for c in strips_box.get_children():
		c.queue_free()
	for f in CC + P:
		if f.get("st", "") == "parked":
			continue
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var yours: bool
		if f.has("spd"):
			yours = Traffic.local("C")
			var lat: String = ("ILS " + f.rw) if f.ils else (("dct " + f.dct) if f.dct != "" else ("hdg %03d" % int(f.th) if f.th >= 0.0 else ""))
			b.text = "%s %s  %s %s %s\n%s %s · %d kt · %s%s%s" % ["DEP" if f.dep else "ARR", f.cs, f.typ, "to" if f.dep else "from", f.other,
				"FL%03d" % int(f.alt / 100.0) if f.alt >= 6000.0 else "%d ft" % int(f.alt), "+" if f.ta > f.alt + 50.0 else ("-" if f.ta < f.alt - 50.0 else "="), int(f.spd), lat,
				"  CONFLICT" if f.conflict else "", "" if yours else "  (RDR)"]
		else:
			var state: String = {"ready_push": "req. pushback", "ready_taxi": "req. taxi", "vacated": "req. taxi to stand", "final": "final", "rollout": "landing roll", "vacate": "vacating", "taxi_in": "taxi in", "pushback": "pushback",
				"taxi_out": "taxi out", "hold": "holding short", "lineup": "lining up", "lined": "lined up", "takeoff": "takeoff", "goaround": "go-around"}.get(f.st, f.st)
			yours = Traffic.local(f.ctl)
			b.text = "%s %s  %s %s %s\nRWY %s · %s%s%s" % ["DEP" if f.dep else "ARR", f.cs, f.typ, "to" if f.dep else "from", f.other, f.rw, state, "  CLR" if f.clr else "", "" if yours else "  (%s)" % ("TWR" if f.ctl == "T" else "GND")]
		b.modulate = Color(1, 1, 1, 1.0 if yours else 0.55)
		b.toggle_mode = true
		b.button_pressed = not selected.is_empty() and f.cs == selected.get("cs", "")
		var col := Color(1.0, 0.7, 0.25) if f.dep else Color(0.45, 0.68, 1.0)
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_pressed_color", Color(0.3, 1.0, 0.75))
		b.pressed.connect(func(): selected = f; select.emit(f); strips(P, CC))
		strips_box.add_child(b)
