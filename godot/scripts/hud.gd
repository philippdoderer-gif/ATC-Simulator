## On-screen tower interface: settings, flight strips, radio log, command buttons, text transmission.
class_name Hud
extends CanvasLayer

signal transmit(text: String)
signal select(f: Dictionary)
signal setting(name: String, value: Variant)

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
	return p

func build() -> void:
	var top := _panel(Control.PRESET_TOP_LEFT)
	top.position = Vector2(10, 10)
	var v := VBoxContainer.new(); top.add_child(v)
	var title := Label.new(); title.text = "EDDM Tower – Munich"; title.add_theme_font_size_override("font_size", 18); v.add_child(title)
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
	track = Button.new(); track.text = "🔭 Binoculars on selected"; track.toggle_mode = true
	track.toggled.connect(func(x): setting.emit("track", x))
	v.add_child(track)
	var hint := Label.new(); hint.text = "Drag: look · Wheel/pinch: zoom"; hint.add_theme_font_size_override("font_size", 12); hint.modulate = Color(1, 1, 1, 0.7); v.add_child(hint)
	var credit := Label.new(); credit.text = "Map data © OpenStreetMap contributors (ODbL)"; credit.add_theme_font_size_override("font_size", 11); credit.modulate = Color(1, 1, 1, 0.5); v.add_child(credit)

	var right := _panel(Control.PRESET_TOP_RIGHT)
	right.position = Vector2(-300, 10)
	right.custom_minimum_size = Vector2(290, 0)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var rv := VBoxContainer.new(); right.add_child(rv)
	var st := Label.new(); st.text = "Flight strips"; rv.add_child(st)
	strips_box = VBoxContainer.new(); rv.add_child(strips_box)

	var bot := _panel(Control.PRESET_BOTTOM_WIDE)
	bot.offset_left = 10; bot.offset_right = -10; bot.offset_bottom = -10; bot.offset_top = -170
	var bv := VBoxContainer.new(); bot.add_child(bv)
	log_box = RichTextLabel.new(); log_box.custom_minimum_size.y = 84; log_box.scroll_following = true; log_box.bbcode_enabled = true
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bv.add_child(log_box)
	var row := HBoxContainer.new(); bv.add_child(row)
	for c in [["Cleared to land", "cleared to land"], ["Line up and wait", "line up and wait"], ["Cleared for takeoff", "cleared for takeoff"], ["Go around", "go around"]]:
		var b := Button.new(); b.text = c[0]
		var cmd: String = c[1]
		b.pressed.connect(func():
			if selected.is_empty():
				add_log("TOWER", "(select a flight strip first)")
			else:
				transmit.emit("%s %s %s" % [selected.tel, selected.num, cmd]))
		row.add_child(b)
	entry = LineEdit.new(); entry.placeholder_text = "or type: Lufthansa 456 cleared to land runway 26 right"
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entry.text_submitted.connect(func(t):
		if t.strip_edges() != "":
			transmit.emit(t.strip_edges())
		entry.text = "")
	row.add_child(entry)

func add_log(who: String, msg: String) -> void:
	log_box.append_text("[color=#8fb8ff]%s[/color]: %s\n" % [who, msg])

func strips(P: Array) -> void:
	for c in strips_box.get_children():
		c.queue_free()
	for f in P:
		if f.st == "parked":
			continue
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var state: String = {"final": "final", "rollout": "landing roll", "vacate": "vacating", "taxi_in": "taxi in", "pushback": "pushback",
			"taxi_out": "taxi out", "hold": "holding short", "lineup": "lining up", "lined": "lined up", "takeoff": "takeoff", "goaround": "go-around"}.get(f.st, f.st)
		b.text = "%s %s  %s · RWY %s · %s%s" % ["▲" if f.dep else "▼", f.cs, "H" if f.wide else "M", f.rw, state, "  ✓" if f.clr else ""]
		b.toggle_mode = true
		b.button_pressed = f == selected
		var col := Color(1.0, 0.7, 0.25) if f.dep else Color(0.45, 0.68, 1.0)
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_pressed_color", Color(0.3, 1.0, 0.75))
		b.pressed.connect(func(): selected = f; select.emit(f); strips(P))
		strips_box.add_child(b)
