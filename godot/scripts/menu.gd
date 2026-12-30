## Main menu: airport, position, traffic. Starting reloads the scene with the chosen settings.
class_name Menu
extends CanvasLayer

var pick_ap: OptionButton
var pick_pos: OptionButton
var pick_tr: OptionButton

func _ready() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.04, 0.10)); g.set_color(1, Color(0.10, 0.18, 0.32))
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_from = Vector2(0, 0); gt.fill_to = Vector2(0, 1)
	var tr := TextureRect.new(); tr.texture = gt; tr.set_anchors_preset(Control.PRESET_FULL_RECT); tr.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(tr)
	var center := CenterContainer.new(); center.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(center)
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.03, 0.05, 0.10, 0.85); sb.border_color = Color(0.2, 0.28, 0.45)
	sb.set_border_width_all(1); sb.set_corner_radius_all(14); sb.set_content_margin_all(28)
	p.add_theme_stylebox_override("panel", sb)
	center.add_child(p)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); v.custom_minimum_size.x = 460; p.add_child(v)
	var t := Label.new(); t.text = "ATC Simulator 3D"; t.add_theme_font_size_override("font_size", 34); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t)
	var st := Label.new(); st.text = "Tower view · Godot 4.8 · simulation only, not for real navigation"; st.modulate = Color(1, 1, 1, 0.6); st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(st)
	pick_ap = _opt(v, "Airport", ["Munich (EDDM)", "Frankfurt (EDDF)", "London Heathrow (EGLL)"], ["MUC", "FRA", "LHR"].find(Cfg.airport))
	pick_pos = _opt(v, "Position", ["Tower (runways)", "Ground (pushback & taxi)", "Ground + Tower"], ["tower", "ground", "both"].find(Cfg.position))
	pick_tr = _opt(v, "Traffic", ["Light", "Normal", "Busy"], Cfg.traffic)
	var b := Button.new(); b.text = "Start"; b.custom_minimum_size.y = 46; b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(_start)
	v.add_child(b)
	var help := Label.new()
	help.text = "Select a flight strip, then use the buttons or type a call, e.g.\n\"Lufthansa 456 cleared to land runway 26 right\" · \"Speedbird 12A pushback approved\"."
	help.modulate = Color(1, 1, 1, 0.65); help.add_theme_font_size_override("font_size", 13); help.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(help)
	var cr := Label.new(); cr.text = "Map data © OpenStreetMap contributors (ODbL)"; cr.modulate = Color(1, 1, 1, 0.4); cr.add_theme_font_size_override("font_size", 11); v.add_child(cr)

func _opt(parent: Control, label: String, items: Array, sel: int) -> OptionButton:
	var h := HBoxContainer.new(); parent.add_child(h)
	var l := Label.new(); l.text = label; l.custom_minimum_size.x = 110; h.add_child(l)
	var o := OptionButton.new(); o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in items:
		o.add_item(i)
	o.select(maxi(sel, 0))
	h.add_child(o)
	return o

func _start() -> void:
	Cfg.airport = ["MUC", "FRA", "LHR"][pick_ap.selected]
	Cfg.position = ["tower", "ground", "both"][pick_pos.selected]
	Cfg.traffic = pick_tr.selected
	Cfg.started = true
	get_tree().reload_current_scene()
