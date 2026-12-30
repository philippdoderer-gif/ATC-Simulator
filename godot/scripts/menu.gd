## Main menu: airport, position, traffic. Starting reloads the scene with the chosen settings.
class_name Menu
extends CanvasLayer

const POS := ["tower", "ground", "both", "center", "all"]
var pick_ap: OptionButton
var pick_pos: OptionButton
var pick_tr: OptionButton
var pick_mp: OptionButton
var room_edit: LineEdit
var name_edit: LineEdit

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
	pick_pos = _opt(v, "Position", ["Tower (runways)", "Ground (pushback & taxi)", "Ground + Tower", "Center (radar)", "All positions"], POS.find(Cfg.position))
	pick_tr = _opt(v, "Traffic", ["Light", "Normal", "Busy"], Cfg.traffic)
	pick_mp = _opt(v, "Mode", ["Single player", "Multiplayer: host new room", "Multiplayer: join room"], 0 if Cfg.net_room == "" else (1 if Cfg.net_host else 2))
	var h := HBoxContainer.new(); v.add_child(h)
	name_edit = LineEdit.new(); name_edit.placeholder_text = "Your name"; name_edit.text = Cfg.net_name if Cfg.net_name != "Controller" else ""; name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(name_edit)
	room_edit = LineEdit.new(); room_edit.placeholder_text = "Room code"; room_edit.text = Cfg.net_room; room_edit.custom_minimum_size.x = 140; h.add_child(room_edit)
	var upd := func(_i := 0):
		h.visible = pick_mp.selected != 0
		room_edit.visible = pick_mp.selected == 2
	pick_mp.item_selected.connect(upd)
	upd.call()
	var b := Button.new(); b.text = "Start"; b.custom_minimum_size.y = 46; b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(_start)
	v.add_child(b)
	var help := Label.new()
	help.text = "Select a flight strip, then use the buttons or type a call, e.g.\n\"Lufthansa 456 cleared to land runway 26 right\" · \"Speedbird 12A pushback approved\" · \"DLH123 heading 250 descend 5000\".\nMultiplayer: one player hosts and shares the room code; everyone picks a different position, AI works the rest."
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
	Cfg.position = POS[pick_pos.selected]
	Cfg.net_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Controller"
	Cfg.net_host = pick_mp.selected == 1
	if pick_mp.selected == 0:
		Cfg.net_room = ""
	elif pick_mp.selected == 1:
		const L := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
		Cfg.net_room = ""
		for i in 5:
			Cfg.net_room += L[randi() % L.length()]
	else:
		Cfg.net_room = room_edit.text.strip_edges().to_upper()
		if Cfg.net_room == "":
			room_edit.placeholder_text = "enter the host's code"; return
	Cfg.traffic = pick_tr.selected
	Cfg.started = true
	get_tree().reload_current_scene()
