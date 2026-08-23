## Oda (relay) sunucusunun cekirdek mantigi.
##
## Sunucu oyunun kurallarini BILMEZ; yalnizca odalari yonetir ve oyuncular
## arasindaki mesajlari iletir. Oyun mantigi oda sahibinin cihazinda calisir.
## Bu sayede sunucu cok hafiftir ve tek bir islemcide yuzlerce odayi tasiyabilir.
##
## Neden ayri bir sinif?
##   `relay_server.gd` yalnizca bu sinifi calistiran ince bir kabuktur.
##   Mantik burada oldugu icin testlerde sunucu ve istemciler ayni surecte
##   calistirilip protokol uctan uca dogrulanabilir.
##
## Baglanti kopmasi: Oyuncunun koltugu `RECONNECT_GRACE` saniye boyunca
## saklanir. Oyuncu ayni oturum anahtari (token) ile geri donerse eski
## koltuguna oturur ve oyun kaldigi yerden devam eder.
class_name RelayCore
extends RefCounted

const DEFAULT_PORT: int = 9080
const MAX_PLAYERS: int = 4
## Kopan oyuncunun koltugunun saklanma suresi (saniye).
const RECONNECT_GRACE: float = 120.0
## Bos kalan odanin silinme suresi (saniye).
const ROOM_TTL: float = 300.0
## El sikisma (handshake) icin taninan sure.
const HANDSHAKE_TIMEOUT: float = 8.0
const BUFFER_SIZE: int = 1 << 20

## Gunlukleri ekrana yazdir.
var verbose: bool = true

var _tcp: TCPServer = TCPServer.new()
var _pending: Array = []          ## el sikismasi suren baglantilar
var _clients: Dictionary = {}     ## client_id -> {ws, room, seat, token, name}
var _rooms: Dictionary = {}       ## oda kodu -> oda sozlugu
var _next_client_id: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _init() -> void:
	_rng.randomize()

## Sunucuyu baslatir. Basarisizsa hata kodu doner.
func start(port: int = DEFAULT_PORT, bind_address: String = "*") -> int:
	var error: int = _tcp.listen(port, bind_address)
	if error == OK:
		_log("Okey relay sunucusu %s:%d adresinde dinliyor." % [bind_address, port])
	else:
		_log("Sunucu baslatilamadi (hata %d). Port kullaniliyor olabilir." % error)
	return error

func stop() -> void:
	for client in _clients.values():
		client.ws.close(1001, "server_stop")
	_clients.clear()
	_rooms.clear()
	_pending.clear()
	_tcp.stop()

## Her karede cagrilir: yeni baglantilari kabul eder, paketleri isler.
func poll(delta: float) -> void:
	_accept_new_connections()
	_poll_pending(delta)
	_poll_clients()
	_expire(delta)

# ---------------------------------------------------------------------------
# Baglanti kabulu
# ---------------------------------------------------------------------------

func _accept_new_connections() -> void:
	while _tcp.is_connection_available():
		var stream: StreamPeerTCP = _tcp.take_connection()
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = BUFFER_SIZE
		ws.outbound_buffer_size = BUFFER_SIZE
		if ws.accept_stream(stream) == OK:
			_pending.append({"ws": ws, "age": 0.0})

## El sikismasi tamamlanan baglantilari istemci listesine alir.
func _poll_pending(delta: float) -> void:
	var still_pending: Array = []
	for entry in _pending:
		var ws: WebSocketPeer = entry.ws
		ws.poll()
		match ws.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				_register_client(ws)
			WebSocketPeer.STATE_CONNECTING:
				entry.age += delta
				if entry.age < HANDSHAKE_TIMEOUT:
					still_pending.append(entry)
			_:
				pass  # kapandi, birak
	_pending = still_pending

func _register_client(ws: WebSocketPeer) -> void:
	var client_id: int = _next_client_id
	_next_client_id += 1
	_clients[client_id] = {
		"id": client_id, "ws": ws, "room": "", "seat": -1, "token": "", "name": "Oyuncu",
	}

# ---------------------------------------------------------------------------
# Paket dongusu
# ---------------------------------------------------------------------------

func _poll_clients() -> void:
	var closed: Array = []
	for client_id in _clients:
		var client: Dictionary = _clients[client_id]
		var ws: WebSocketPeer = client.ws
		ws.poll()
		if ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
			closed.append(client_id)
			continue
		while ws.get_available_packet_count() > 0:
			var text: String = ws.get_packet().get_string_from_utf8()
			var message: Dictionary = NetProtocol.decode(text)
			if message.is_empty():
				continue
			_handle_message(client, message)
	for client_id in closed:
		_drop_client(client_id)

func _handle_message(client: Dictionary, message: Dictionary) -> void:
	match String(message.get("t", "")):
		NetProtocol.T_CREATE:
			_handle_create(client, message)
		NetProtocol.T_JOIN:
			_handle_join(client, message)
		NetProtocol.T_LEAVE:
			_handle_leave(client)
		NetProtocol.T_START:
			_handle_start(client)
		NetProtocol.T_RELAY:
			_handle_relay(client, message)
		NetProtocol.T_PING:
			_send(client, {"t": NetProtocol.T_PONG})
		_:
			_send_error(client, NetProtocol.E_BAD_REQUEST)

# ---------------------------------------------------------------------------
# Oda islemleri
# ---------------------------------------------------------------------------

func _handle_create(client: Dictionary, message: Dictionary) -> void:
	var code: String = _unique_room_code()
	_rooms[code] = {
		"code": code,
		"players": {},          ## koltuk -> oyuncu sozlugu
		"host_seat": 0,
		"started": false,
		"empty_for": 0.0,
	}
	client.token = String(message.get("token", ""))
	client.name = _clean_name(String(message.get("name", "Oyuncu")))
	_seat_player(_rooms[code], client, 0)
	_log("Oda olusturuldu: %s (kuran: %s)" % [code, client.name])
	_broadcast_room(_rooms[code])

func _handle_join(client: Dictionary, message: Dictionary) -> void:
	var code: String = String(message.get("code", "")).to_upper()
	if not _rooms.has(code):
		_send_error(client, NetProtocol.E_ROOM_NOT_FOUND)
		return
	var room: Dictionary = _rooms[code]
	client.token = String(message.get("token", ""))
	client.name = _clean_name(String(message.get("name", "Oyuncu")))

	# 1) Ayni oturum anahtariyla donen oyuncu eski koltuguna oturur.
	var seat: int = _find_seat_by_token(room, client.token)
	if seat >= 0:
		_seat_player(room, client, seat)
		_log("Oyuncu geri dondu: %s -> %s (koltuk %d)" % [client.name, code, seat])
		_broadcast_room(room)
		return

	# 2) Bos koltuk ara.
	seat = _find_free_seat(room)
	if seat < 0:
		_send_error(client, NetProtocol.E_ROOM_FULL)
		return
	if bool(room.started):
		# Oyun baslamissa yalnizca eski oyuncular donebilir.
		_send_error(client, NetProtocol.E_ALREADY_STARTED)
		return
	_seat_player(room, client, seat)
	_log("Oyuncu katildi: %s -> %s (koltuk %d)" % [client.name, code, seat])
	_broadcast_room(room)

func _handle_leave(client: Dictionary) -> void:
	var room: Dictionary = _room_of(client)
	if room.is_empty():
		return
	room.players.erase(client.seat)
	client.room = ""
	client.seat = -1
	_broadcast_room(room)

## Oda sahibi oyunu baslattiginda odayi yeni katilimlara kapatir.
## (Baglantisi kopan oyuncular yine de eski koltuklarina donebilir.)
func _handle_start(client: Dictionary) -> void:
	var room: Dictionary = _room_of(client)
	if room.is_empty() or client.seat != int(room.host_seat):
		return
	room.started = true
	_log("Oyun basladi: oda %s" % room.code)
	_broadcast_room(room)

## Oyun mesajlarini odadaki hedeflere iletir.
func _handle_relay(client: Dictionary, message: Dictionary) -> void:
	var room: Dictionary = _room_of(client)
	if room.is_empty():
		_send_error(client, NetProtocol.E_BAD_REQUEST)
		return
	var payload: Dictionary = {
		"t": NetProtocol.T_RELAY,
		"from": client.seat,
		"d": message.get("d", {}),
	}
	var target: int = int(message.get("to", -1))
	for seat in room.players:
		var player: Dictionary = room.players[seat]
		if int(seat) == client.seat:
			continue  # gonderen kendi mesajini almaz
		if target >= 0 and int(seat) != target:
			continue
		var other: Dictionary = _clients.get(int(player.client_id), {})
		if not other.is_empty():
			_send(other, payload)

# ---------------------------------------------------------------------------
# Oyuncu / koltuk yonetimi
# ---------------------------------------------------------------------------

func _seat_player(room: Dictionary, client: Dictionary, seat: int) -> void:
	client.room = String(room.code)
	client.seat = seat
	room.players[seat] = {
		"seat": seat,
		"name": client.name,
		"token": client.token,
		"client_id": client.id,
		"connected": true,
		"since": 0.0,
	}
	room.empty_for = 0.0

func _find_seat_by_token(room: Dictionary, token: String) -> int:
	if token.is_empty():
		return -1
	for seat in room.players:
		if String(room.players[seat].token) == token:
			return int(seat)
	return -1

func _find_free_seat(room: Dictionary) -> int:
	for seat in range(MAX_PLAYERS):
		if not room.players.has(seat):
			return seat
	return -1

## Baglantisi kopan istemciyi isaretler; koltugu bir sure saklanir.
func _drop_client(client_id: int) -> void:
	var client: Dictionary = _clients.get(client_id, {})
	_clients.erase(client_id)
	if client.is_empty():
		return
	var room: Dictionary = _room_of(client)
	if room.is_empty():
		return
	var player: Dictionary = room.players.get(client.seat, {})
	if player.is_empty() or int(player.client_id) != client_id:
		return  # koltuk baskasina gecmis
	player.connected = false
	player.since = 0.0
	_log("Baglanti koptu: %s (oda %s, koltuk %d)" % [client.name, room.code, client.seat])
	_broadcast_room(room)

## Sureleri isler: geri donmeyen oyuncularin koltugunu bosaltir, bos odalari siler.
func _expire(delta: float) -> void:
	var rooms_to_remove: Array = []
	for code in _rooms:
		var room: Dictionary = _rooms[code]
		var seats_to_free: Array = []
		var connected_count: int = 0
		for seat in room.players:
			var player: Dictionary = room.players[seat]
			if bool(player.connected):
				connected_count += 1
				continue
			player.since = float(player.since) + delta
			if float(player.since) > RECONNECT_GRACE:
				seats_to_free.append(int(seat))
		var host_left: bool = false
		for seat in seats_to_free:
			_log("Koltuk bosaltildi (sure doldu): oda %s koltuk %d" % [code, seat])
			room.players.erase(seat)
			if seat == int(room.host_seat):
				host_left = true
		if host_left:
			# Oyun motoru oda sahibinin cihazinda calistigi icin sahip
			# donmezse oda devam edemez; kalan oyunculara haber verilir.
			_log("Oda sahibi donmedi, oda kapatiliyor: %s" % code)
			_notify_room(room, {"t": NetProtocol.T_ERROR,
				"code": NetProtocol.E_HOST_LEFT,
				"message": NetProtocol.message_for(NetProtocol.E_HOST_LEFT)})
			rooms_to_remove.append(code)
			continue
		if not seats_to_free.is_empty():
			_broadcast_room(room)

		if connected_count == 0:
			room.empty_for = float(room.empty_for) + delta
			if float(room.empty_for) > ROOM_TTL:
				rooms_to_remove.append(code)
		else:
			room.empty_for = 0.0
	for code in rooms_to_remove:
		_log("Oda kapatildi (bos): %s" % code)
		_rooms.erase(code)

# ---------------------------------------------------------------------------
# Yardimcilar
# ---------------------------------------------------------------------------

## Odadaki herkese guncel oyuncu listesini gonderir.
func _broadcast_room(room: Dictionary) -> void:
	var players: Array = []
	for seat in room.players:
		var player: Dictionary = room.players[seat]
		players.append({
			"seat": int(seat),
			"name": String(player.name),
			"connected": bool(player.connected),
			"host": int(seat) == int(room.host_seat),
		})
	players.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.seat) < int(b.seat))

	for seat in room.players:
		var player: Dictionary = room.players[seat]
		var client: Dictionary = _clients.get(int(player.client_id), {})
		if client.is_empty():
			continue
		_send(client, {
			"t": NetProtocol.T_ROOM,
			"code": String(room.code),
			"seat": int(seat),
			"host": int(seat) == int(room.host_seat),
			"players": players,
			"started": bool(room.started),
		})

## Odadaki tum bagli oyunculara ayni mesaji gonderir.
func _notify_room(room: Dictionary, message: Dictionary) -> void:
	for seat in room.players:
		var client: Dictionary = _clients.get(int(room.players[seat].client_id), {})
		if not client.is_empty():
			_send(client, message)

func _room_of(client: Dictionary) -> Dictionary:
	if String(client.room).is_empty():
		return {}
	return _rooms.get(String(client.room), {})

func _unique_room_code() -> String:
	var code: String = RoomCode.generate(_rng)
	var guard: int = 0
	while _rooms.has(code) and guard < 200:
		code = RoomCode.generate(_rng)
		guard += 1
	return code

func _clean_name(raw: String) -> String:
	var name_text: String = raw.strip_edges()
	if name_text.is_empty():
		name_text = "Oyuncu"
	if name_text.length() > 16:
		name_text = name_text.substr(0, 16)
	return name_text

func _send(client: Dictionary, data: Dictionary) -> void:
	var ws: WebSocketPeer = client.ws
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(NetProtocol.encode(data))

func _send_error(client: Dictionary, code: String) -> void:
	_send(client, {"t": NetProtocol.T_ERROR, "code": code, "message": NetProtocol.message_for(code)})

func _log(message: String) -> void:
	if verbose:
		print("[relay] %s" % message)

# --- Testler ve izleme icin sayaclar --------------------------------------

func room_count() -> int:
	return _rooms.size()

func client_count() -> int:
	return _clients.size()

func room_info(code: String) -> Dictionary:
	return _rooms.get(code, {})
