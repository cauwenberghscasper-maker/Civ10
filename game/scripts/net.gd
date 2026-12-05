extends Node
## Online koppeling via Supabase Realtime (broadcast-kanaal per kamercode).
## De host (speler 0) bewaart de echte toestand; de gast (speler 1) stuurt acties.
## Werkt in de browser (iPhone/Android) en in een geëxporteerde app.

signal status_changed(text: String)
signal message(data: Dictionary)
signal joined_channel

const URL := "wss://ztxekgrfwrjxyazovzcx.supabase.co/realtime/v1/websocket?apikey=%s&vsn=1.0.0"
# publieke "anon" sleutel: mag in de client staan, geeft alleen toegang tot realtime-kanalen
const KEY := "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inp0eGVrZ3Jmd3JqeHlhem92emN4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY0NDAxNTcsImV4cCI6MjExMjAxNjE1N30.ygaFIKoP5qKYQxflzuW85bdzxq1DJZbu6bUKGwbseBo"

var ws := WebSocketPeer.new()
var online := false
var is_host := true
var code := ""
var topic := ""
var _ref := 1
var _hb := 0.0
var _joined := false
var _state := WebSocketPeer.STATE_CLOSED
var _queue: Array = []
var _retry := 0.0


func _ready() -> void:
	set_process(true)
	ws.inbound_buffer_size = 4 * 1024 * 1024
	ws.outbound_buffer_size = 4 * 1024 * 1024


static func make_code() -> String:
	var letters := "ABCDEFGHJKLMNPQRSTUVWXYZ"
	var out := ""
	for i in 4:
		out += letters[randi() % letters.length()]
	return out


func start(room: String, host: bool) -> void:
	online = true
	is_host = host
	code = room.strip_edges().to_upper()
	topic = "realtime:slagorde-" + code
	_connect()


func stop() -> void:
	online = false
	_joined = false
	ws.close()


func _connect() -> void:
	_joined = false
	var err := ws.connect_to_url(URL % KEY)
	status_changed.emit("Verbinden..." if err == OK else "Kan niet verbinden (%d)" % err)


func send(data: Dictionary) -> void:
	if not online:
		return
	var msg := {"topic": topic, "event": "broadcast", "ref": str(_ref),
		"payload": {"type": "broadcast", "event": "m", "payload": data}}
	_ref += 1
	if _joined and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(msg))
	else:
		_queue.append(msg)


func _raw(topic_: String, event: String, payload: Dictionary) -> void:
	ws.send_text(JSON.stringify({"topic": topic_, "event": event, "payload": payload, "ref": str(_ref)}))
	_ref += 1


func _process(delta: float) -> void:
	if not online:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st != _state:
		_state = st
		if st == WebSocketPeer.STATE_OPEN:
			_raw(topic, "phx_join", {"config": {"broadcast": {"self": false, "ack": false}, "presence": {"key": ""}, "private": false}, "access_token": KEY})
		elif st == WebSocketPeer.STATE_CLOSED:
			_joined = false
			status_changed.emit("Verbinding verbroken, opnieuw proberen...")
			_retry = 2.0
	if st == WebSocketPeer.STATE_CLOSED:
		_retry -= delta
		if _retry <= 0.0:
			_retry = 4.0
			_connect()
		return
	if st != WebSocketPeer.STATE_OPEN:
		return
	_hb += delta
	if _hb > 25.0:
		_hb = 0.0
		_raw("phoenix", "heartbeat", {})
	while ws.get_available_packet_count() > 0:
		var txt := ws.get_packet().get_string_from_utf8()
		var m = JSON.parse_string(txt)
		if typeof(m) != TYPE_DICTIONARY:
			continue
		if m.get("event") == "phx_reply" and m.get("topic") == topic and not _joined:
			if m.payload.get("status") == "ok":
				_joined = true
				status_changed.emit("Verbonden met kamer %s" % code)
				joined_channel.emit()
				for q in _queue:
					ws.send_text(JSON.stringify(q))
				_queue.clear()
			else:
				status_changed.emit("Kamer weigert: %s" % str(m.payload))
		elif m.get("event") == "broadcast" and m.get("topic") == topic:
			var inner = m.payload.get("payload")
			if typeof(inner) == TYPE_DICTIONARY:
				message.emit(GameState.ints(inner))
