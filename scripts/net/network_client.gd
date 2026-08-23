## Cevrim ici oyunun istemci tarafi (autoload: `Net`).
##
## Relay sunucusuna WebSocket ile baglanir, oda olusturur/katilir ve oyun
## mesajlarini iletir. Baglanti koparsa otomatik olarak yeniden baglanmayi
## dener; sunucu oturum anahtarini (token) tanidiginda oyuncu ayni koltuga
## geri doner ve oyun kaldigi yerden devam eder.
extends Node

signal connection_state_changed(state: int)
signal room_updated(room: Dictionary)
signal message_received(from_seat: int, data: Dictionary)
signal error_received(code: String, message: String)
signal left_room()

## Baglanti durumlari.
enum State { OFFLINE, CONNECTING, CONNECTED, IN_ROOM, RECONNECTING }

const PING_INTERVAL: float = 12.0
const RECONNECT_DELAYS: Array[float] = [1.0, 2.0, 4.0, 6.0, 8.0]
const MAX_MESSAGE_SIZE: int = 1 << 20  ## 1 MB — buyuk durum paketleri icin

var state: int = State.OFFLINE
var room_code: String = ""
var my_seat: int = -1
var is_host: bool = false
var room_players: Array = []
var last_error: String = ""

var _socket: WebSocketPeer = null
var _ping_timer: float = 0.0
var _reconnect_timer: float = 0.0
var _reconnect_attempt: int = 0
var _want_reconnect: bool = false
var _pending_request: Dictionary = {}   ## Baglanti kurulunca gonderilecek istek
var _server_url: String = ""

func _ready() -> void:
	set_process(true)

func _process(delta: float) -> void:
	if _socket == null:
		if _want_reconnect:
			_tick_reconnect(delta)
		return

	_socket.poll()
	var ready_state: int = _socket.get_ready_state()

	match ready_state:
		WebSocketPeer.STATE_OPEN:
			if state == State.CONNECTING or state == State.RECONNECTING:
				_on_socket_open()
			_read_packets()
			_tick_ping(delta)
		WebSocketPeer.STATE_CLOSED:
			var code: int = _socket.get_close_code()
			_socket = null
			_on_socket_closed(code)

# ---------------------------------------------------------------------------
# Genel API
# ---------------------------------------------------------------------------

## Yeni bir oda olusturur. Sunucu benzersiz bir oda kodu uretir.
func create_room(player_name: String) -> void:
	_pending_request = {
		"t": NetProtocol.T_CREATE,
		"name": player_name,
		"token": GameSettings.session_token,
	}
	_connect_to_server()

## Var olan bir odaya katilir.
func join_room(code: String, player_name: String) -> void:
	_pending_request = {
		"t": NetProtocol.T_JOIN,
		"code": code,
		"name": player_name,
		"token": GameSettings.session_token,
	}
	_connect_to_server()

## Odadan ayrilir ve baglantiyi kapatir.
func leave_room() -> void:
	_want_reconnect = false
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send({"t": NetProtocol.T_LEAVE})
		_socket.close(1000, "leave")
	_socket = null
	_reset_room()
	_set_state(State.OFFLINE)
	left_room.emit()

## Oda sahibi oyunu baslattiginda cagrilir: oda yeni katilimlara kapanir.
func mark_room_started() -> void:
	_send({"t": NetProtocol.T_START})

## Odadaki herkese oyun mesaji gonderir.
func send_to_all(data: Dictionary) -> void:
	_send({"t": NetProtocol.T_RELAY, "to": -1, "d": data})

## Belirli bir koltuktaki oyuncuya mesaj gonderir.
func send_to(seat: int, data: Dictionary) -> void:
	_send({"t": NetProtocol.T_RELAY, "to": seat, "d": data})

## Baglanti kurulu ve odada miyiz?
func is_in_room() -> bool:
	return state == State.IN_ROOM

## Odadaki oyuncu sayisi.
func player_count() -> int:
	return room_players.size()

# ---------------------------------------------------------------------------
# Baglanti yonetimi
# ---------------------------------------------------------------------------

func _connect_to_server() -> void:
	_server_url = GameSettings.server_url.strip_edges()
	if _server_url.is_empty():
		_emit_error("bad_request", "Sunucu adresi bos. Ayarlardan bir adres girin.")
		return
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = MAX_MESSAGE_SIZE
	_socket.outbound_buffer_size = MAX_MESSAGE_SIZE
	var error: int = _socket.connect_to_url(_server_url)
	if error != OK:
		_socket = null
		_emit_error("connect_failed", "Sunucuya baglanilamadi: %s" % _server_url)
		_set_state(State.OFFLINE)
		return
	_set_state(State.RECONNECTING if _reconnect_attempt > 0 else State.CONNECTING)

func _on_socket_open() -> void:
	_set_state(State.CONNECTED)
	_reconnect_attempt = 0
	_ping_timer = 0.0
	if not _pending_request.is_empty():
		_send(_pending_request)

func _on_socket_closed(code: int) -> void:
	if _want_reconnect and not room_code.is_empty():
		# Oyun sirasinda koptu: yeniden baglanmayi dene.
		_set_state(State.RECONNECTING)
		_reconnect_timer = _current_reconnect_delay()
		# Yeniden baglandiginda ayni odaya, ayni oturum anahtariyla don.
		_pending_request = {
			"t": NetProtocol.T_JOIN,
			"code": room_code,
			"name": GameSettings.sanitized_name(),
			"token": GameSettings.session_token,
		}
	else:
		_reset_room()
		_set_state(State.OFFLINE)
		if code != 1000:
			_emit_error("disconnected", "Sunucu baglantisi kapandi.")

func _tick_reconnect(delta: float) -> void:
	_reconnect_timer -= delta
	if _reconnect_timer > 0.0:
		return
	if _reconnect_attempt >= RECONNECT_DELAYS.size():
		_want_reconnect = false
		_reset_room()
		_set_state(State.OFFLINE)
		_emit_error("disconnected", "Yeniden baglanilamadi.")
		return
	_reconnect_attempt += 1
	_connect_to_server()

func _current_reconnect_delay() -> float:
	var index: int = mini(_reconnect_attempt, RECONNECT_DELAYS.size() - 1)
	return RECONNECT_DELAYS[index]

func _tick_ping(delta: float) -> void:
	_ping_timer += delta
	if _ping_timer >= PING_INTERVAL:
		_ping_timer = 0.0
		_send({"t": NetProtocol.T_PING})

# ---------------------------------------------------------------------------
# Mesajlasma
# ---------------------------------------------------------------------------

func _send(data: Dictionary) -> void:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_socket.send_text(NetProtocol.encode(data))

func _read_packets() -> void:
	while _socket != null and _socket.get_available_packet_count() > 0:
		var text: String = _socket.get_packet().get_string_from_utf8()
		var message: Dictionary = NetProtocol.decode(text)
		if message.is_empty():
			continue
		_handle_message(message)

func _handle_message(message: Dictionary) -> void:
	match String(message.get("t", "")):
		NetProtocol.T_ROOM:
			_apply_room(message)
		NetProtocol.T_RELAY:
			var payload: Variant = message.get("d", {})
			if typeof(payload) == TYPE_DICTIONARY:
				message_received.emit(int(message.get("from", -1)), payload)
		NetProtocol.T_ERROR:
			var code: String = String(message.get("code", "bad_request"))
			_emit_error(code, NetProtocol.message_for(code, String(message.get("message", ""))))
		NetProtocol.T_PONG:
			pass
		_:
			pass

func _apply_room(message: Dictionary) -> void:
	room_code = String(message.get("code", room_code))
	my_seat = int(message.get("seat", my_seat))
	is_host = bool(message.get("host", is_host))
	room_players = message.get("players", [])
	_want_reconnect = true
	_pending_request.clear()
	GameSettings.last_room_code = room_code
	_set_state(State.IN_ROOM)
	room_updated.emit({
		"code": room_code,
		"seat": my_seat,
		"host": is_host,
		"players": room_players,
		"started": bool(message.get("started", false)),
	})

func _reset_room() -> void:
	room_code = ""
	my_seat = -1
	is_host = false
	room_players.clear()

func _set_state(new_state: int) -> void:
	if state == new_state:
		return
	state = new_state
	connection_state_changed.emit(state)

func _emit_error(code: String, message: String) -> void:
	last_error = message
	error_received.emit(code, message)

## Durumun Turkce aciklamasi (arayuzde gostermek icin).
func state_text() -> String:
	match state:
		State.CONNECTING: return "Baglaniyor..."
		State.CONNECTED: return "Baglandi"
		State.IN_ROOM: return "Odada"
		State.RECONNECTING: return "Yeniden baglaniyor..."
		_: return "Cevrim disi"
