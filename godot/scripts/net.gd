## Multiplayer over a public MQTT broker (WebSocket), same idea as the browser game: no own server needed.
## The host runs the simulation and publishes snapshots; other players send their transmissions to the host.
## Topics: atcsim3d/<room>/s (state), /c (commands), /r (radio), /p (presence)
class_name Net
extends Node

signal connected
signal failed(reason: String)
signal state(data: Dictionary)
signal command(data: Dictionary)
signal radio(cs: String, msg: String, ctl: String)
signal peers_changed

const BROKERS := ["wss://broker.emqx.io:8084/mqtt", "wss://broker.hivemq.com:8884/mqtt", "wss://test.mosquitto.org:8081"]
var ws := WebSocketPeer.new()
var buf := PackedByteArray()
var room := ""
var host := false
var me := ""
var up := false
var broker_i := 0
var t_ping := 0.0
var t_pres := 0.0
var t_try := 0.0
var peers := {}              # id -> {name, role, t}

func start(code: String, is_host: bool) -> void:
	room = code.to_upper()
	host = is_host
	me = "%s-%06d" % [Cfg.net_name.left(12), randi() % 1000000]
	_open()

func _open() -> void:
	ws = WebSocketPeer.new()
	ws.supported_protocols = PackedStringArray(["mqtt"])
	ws.inbound_buffer_size = 1 << 20
	ws.outbound_buffer_size = 1 << 20
	var url: String = Cfg.broker if Cfg.broker != "" else BROKERS[broker_i % BROKERS.size()]
	buf.clear()
	up = false
	t_try = 0.0
	if ws.connect_to_url(url) != OK:
		_next("cannot open " + url)

func _next(why: String) -> void:
	broker_i += 1
	if broker_i >= BROKERS.size() * 2:
		failed.emit(why)
		set_process(false)
		return
	_open()

# ------------------------------------------------------------------ MQTT 3.1.1 (QoS 0)
static func _len(n: int) -> PackedByteArray:
	var out := PackedByteArray()
	while true:
		var b := n % 128
		n /= 128
		out.append(b | (128 if n > 0 else 0))
		if n == 0:
			break
	return out

static func _str(s: String) -> PackedByteArray:
	var u := s.to_utf8_buffer()
	var out := PackedByteArray([u.size() >> 8, u.size() & 255])
	out.append_array(u)
	return out

func _packet(kind: int, body: PackedByteArray) -> void:
	var p := PackedByteArray([kind])
	p.append_array(_len(body.size()))
	p.append_array(body)
	ws.send(p, WebSocketPeer.WRITE_MODE_BINARY)

func _connect_packet() -> void:
	var b := _str("MQTT")
	b.append_array(PackedByteArray([4, 2, 0, 60]))
	b.append_array(_str(me))
	_packet(0x10, b)

func _subscribe(topic: String) -> void:
	var b := PackedByteArray([0, randi_range(1, 60000) & 255])
	b[0] = 0
	b.append_array(_str(topic))
	b.append(0)
	_packet(0x82, b)

func publish(sub: String, data: Variant) -> void:
	if not up:
		return
	var b := _str("atcsim3d/%s/%s" % [room, sub])
	b.append_array(JSON.stringify(data).to_utf8_buffer())
	_packet(0x30, b)

func _process(dt: float) -> void:
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_CONNECTING:
		t_try += dt
		if t_try > 8.0:
			ws.close(); _next("timeout")
		return
	if st == WebSocketPeer.STATE_CLOSED:
		if up:
			up = false
			_open()
		else:
			_next("closed (%d)" % ws.get_close_code())
		return
	if st != WebSocketPeer.STATE_OPEN:
		return
	if t_try >= 0.0 and not up and t_try < 100.0:
		_connect_packet()
		t_try = 100.0
	while ws.get_available_packet_count() > 0:
		buf.append_array(ws.get_packet())
	_parse()
	if up:
		t_ping += dt; t_pres += dt
		if t_ping > 30.0:
			t_ping = 0.0; _packet(0xC0, PackedByteArray())
		if t_pres > 3.0:
			t_pres = 0.0
			publish("p", {id = me, name = Cfg.net_name, role = Cfg.position, host = host})
			var now := Time.get_unix_time_from_system()
			for k in peers.keys():
				if now - peers[k].t > 12.0:
					peers.erase(k); peers_changed.emit()

func _parse() -> void:
	while buf.size() >= 2:
		var mult := 1
		var n := 0
		var i := 1
		while true:
			if i >= buf.size():
				return
			var b := buf[i]
			n += (b & 127) * mult
			mult *= 128
			i += 1
			if b & 128 == 0:
				break
		if buf.size() < i + n:
			return
		var hdr := buf[0]
		var kind := hdr >> 4
		var body := buf.slice(i, i + n)
		buf = buf.slice(i + n)
		match kind:
			2:  # CONNACK
				if body.size() >= 2 and body[1] == 0:
					up = true
					_subscribe("atcsim3d/%s/#" % room)
					connected.emit()
				else:
					ws.close()
			3:  # PUBLISH
				var tl := (body[0] << 8) | body[1]
				var topic := body.slice(2, 2 + tl).get_string_from_utf8()
				var qos := (hdr >> 1) & 3
				var off := 2 + tl + (2 if qos > 0 else 0)
				var msg: Variant = JSON.parse_string(body.slice(off).get_string_from_utf8())
				if msg is Dictionary:
					_on_message(topic.get_slice("/", 2), msg)

func _on_message(sub: String, m: Dictionary) -> void:
	match sub:
		"s":
			if not host:
				state.emit(m)
		"c":
			if host:
				command.emit(m)
		"r":
			if not host:
				radio.emit(str(m.cs), str(m.msg), str(m.get("ctl", "")))
		"p":
			if str(m.get("id", "")) == me:
				return
			var fresh := not peers.has(m.id)
			peers[m.id] = {name = str(m.name), role = str(m.role), host = bool(m.get("host", false)), t = Time.get_unix_time_from_system()}
			if fresh:
				peers_changed.emit()

## controller letters worked by people in this room (incl. me)
func human_roles() -> Dictionary:
	var out := {}
	for l in Cfg.ROLES[Cfg.position]:
		out[l] = true
	for k in peers:
		for l in Cfg.ROLES.get(peers[k].role, []):
			out[l] = true
	return out
