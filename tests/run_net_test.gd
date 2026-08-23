## Cevrim ici oda sisteminin uctan uca testi.
##
## Relay sunucusunu ve birkac WebSocket istemcisini AYNI surecte calistirir;
## boylece oda olusturma, koda gore katilma, mesaj iletimi, oda dolulugu ve
## yeniden baglanma senaryolari gercek ag uzerinden dogrulanir.
##
## Kullanim:
##   godot --headless --path . --script res://tests/run_net_test.gd
extends SceneTree

const PORT: int = 9399
const URL: String = "ws://127.0.0.1:%d" % PORT
const STEP_TIMEOUT: float = 5.0

var _core: RelayCore = RelayCore.new()
var _clients: Array = []
var _started: bool = false
var _done: bool = false
var _passed: int = 0
var _failed: int = 0
var _room_code: String = ""

# ---------------------------------------------------------------------------
# Ana dongu
# ---------------------------------------------------------------------------

func _initialize() -> void:
	print("\n=== CEVRIM ICI ODA TESTI ===\n")
	_core.verbose = false
	if _core.start(PORT, "127.0.0.1") != OK:
		print("Sunucu baslatilamadi — test atlandi.")
		quit(1)

func _process(delta: float) -> bool:
	_core.poll(delta)
	for client in _clients:
		_poll_client(client)
	if not _started:
		_started = true
		_run_scenario()
	return _done

# ---------------------------------------------------------------------------
# Senaryo
# ---------------------------------------------------------------------------

func _run_scenario() -> void:
	# 1) Oda olusturma
	var host: Dictionary = _new_client("Ahmet", "token-host")
	await _wait_open(host)
	_send(host, {"t": NetProtocol.T_CREATE, "name": host.name, "token": host.token})
	var room: Dictionary = await _expect(host, NetProtocol.T_ROOM)
	_room_code = String(room.get("code", ""))
	_check(RoomCode.is_valid(_room_code), "Sunucu gecerli bir oda kodu uretmeli (%s)" % _room_code)
	_check(int(room.get("seat", -1)) == 0, "Odayi kuran 0. koltuga oturur")
	_check(bool(room.get("host", false)), "Odayi kuran oyuncu oda sahibidir")

	# 2) Koda gore katilma
	var guest: Dictionary = _new_client("Zeynep", "token-guest")
	await _wait_open(guest)
	_send(guest, {"t": NetProtocol.T_JOIN, "code": _room_code, "name": guest.name, "token": guest.token})
	var guest_room: Dictionary = await _expect(guest, NetProtocol.T_ROOM)
	_check(int(guest_room.get("seat", -1)) == 1, "Katilan oyuncu 1. koltuga oturur")
	_check(not bool(guest_room.get("host", true)), "Katilan oyuncu oda sahibi degildir")

	var host_update: Dictionary = await _expect(host, NetProtocol.T_ROOM)
	_check(host_update.get("players", []).size() == 2, "Oda sahibi yeni oyuncuyu gorur")

	# 3) Yanlis kod ile katilma reddedilir
	var stranger: Dictionary = _new_client("Yabanci", "token-stranger")
	await _wait_open(stranger)
	_send(stranger, {"t": NetProtocol.T_JOIN, "code": "ZZZZZZ", "name": "Yabanci", "token": "x"})
	var error_message: Dictionary = await _expect(stranger, NetProtocol.T_ERROR)
	_check(String(error_message.get("code", "")) == NetProtocol.E_ROOM_NOT_FOUND,
		"Olmayan oda icin hata donmeli")

	# 4) Mesaj iletimi (oyun hamlesi benzeri)
	_send(host, {"t": NetProtocol.T_RELAY, "to": -1, "d": {"k": "state", "deger": 42}})
	var relayed: Dictionary = await _expect(guest, NetProtocol.T_RELAY)
	_check(int(relayed.get("from", -1)) == 0, "Mesajin gonderen koltugu dogru olmali")
	_check(int(relayed.get("d", {}).get("deger", 0)) == 42, "Mesaj icerigi bozulmadan iletilmeli")

	# 5) Belirli bir oyuncuya ozel mesaj
	_send(guest, {"t": NetProtocol.T_RELAY, "to": 0, "d": {"k": "action", "tas": 7}})
	var private_message: Dictionary = await _expect(host, NetProtocol.T_RELAY)
	_check(int(private_message.get("d", {}).get("tas", 0)) == 7, "Ozel mesaj hedefine ulasmali")

	# 6) Oda dolulugu: 4 oyuncu + 1 fazla
	var third: Dictionary = _new_client("Mert", "token-3")
	await _wait_open(third)
	_send(third, {"t": NetProtocol.T_JOIN, "code": _room_code, "name": third.name, "token": third.token})
	await _expect(third, NetProtocol.T_ROOM)

	var fourth: Dictionary = _new_client("Elif", "token-4")
	await _wait_open(fourth)
	_send(fourth, {"t": NetProtocol.T_JOIN, "code": _room_code, "name": fourth.name, "token": fourth.token})
	var fourth_room: Dictionary = await _expect(fourth, NetProtocol.T_ROOM)
	_check(fourth_room.get("players", []).size() == 4, "Oda 4 oyuncuya ulasmali")

	var extra: Dictionary = _new_client("Fazla", "token-5")
	await _wait_open(extra)
	_send(extra, {"t": NetProtocol.T_JOIN, "code": _room_code, "name": extra.name, "token": extra.token})
	var full_error: Dictionary = await _expect(extra, NetProtocol.T_ERROR)
	_check(String(full_error.get("code", "")) == NetProtocol.E_ROOM_FULL,
		"5. oyuncu icin 'oda dolu' hatasi donmeli")

	# 7) Baglanti kopmasi ve yeniden baglanma
	_clear_inbox(host)
	guest.ws.close(1000, "test")
	guest.closed = true
	var disconnect_update: Dictionary = await _expect(host, NetProtocol.T_ROOM)
	var guest_entry: Dictionary = _find_player(disconnect_update.get("players", []), 1)
	_check(not bool(guest_entry.get("connected", true)), "Kopan oyuncu 'baglantisi yok' olarak gorunmeli")
	_check(disconnect_update.get("players", []).size() == 4, "Kopan oyuncunun koltugu saklanmali")

	var returning: Dictionary = _new_client("Zeynep", "token-guest")
	await _wait_open(returning)
	_send(returning, {"t": NetProtocol.T_JOIN, "code": _room_code, "name": returning.name, "token": returning.token})
	var back_room: Dictionary = await _expect(returning, NetProtocol.T_ROOM)
	_check(int(back_room.get("seat", -1)) == 1, "Yeniden baglanan oyuncu ayni koltuga doner")
	var back_entry: Dictionary = _find_player(back_room.get("players", []), 1)
	_check(bool(back_entry.get("connected", false)), "Geri donen oyuncu bagli gorunmeli")

	# 8) Oyun basladiktan sonra yeni oyuncu alinmaz (eski oyuncular donebilir)
	var host2: Dictionary = _new_client("Sahip2", "token-host2")
	await _wait_open(host2)
	_send(host2, {"t": NetProtocol.T_CREATE, "name": host2.name, "token": host2.token})
	var room2: Dictionary = await _expect(host2, NetProtocol.T_ROOM)
	var code2: String = String(room2.get("code", ""))
	_send(host2, {"t": NetProtocol.T_START})
	var started_room: Dictionary = await _expect(host2, NetProtocol.T_ROOM)
	_check(bool(started_room.get("started", false)), "Oyun baslayinca oda 'basladi' olarak isaretlenir")

	var latecomer: Dictionary = _new_client("Gec", "token-late")
	await _wait_open(latecomer)
	_send(latecomer, {"t": NetProtocol.T_JOIN, "code": code2, "name": latecomer.name, "token": latecomer.token})
	var late_error: Dictionary = await _expect(latecomer, NetProtocol.T_ERROR)
	_check(String(late_error.get("code", "")) == NetProtocol.E_ALREADY_STARTED,
		"Baslamis odaya yeni oyuncu katilamaz")

	_finish()

# ---------------------------------------------------------------------------
# Istemci yardimcilari
# ---------------------------------------------------------------------------

func _new_client(name_text: String, token: String) -> Dictionary:
	var ws := WebSocketPeer.new()
	ws.connect_to_url(URL)
	var client: Dictionary = {
		"ws": ws, "name": name_text, "token": token, "inbox": [], "open": false, "closed": false,
	}
	_clients.append(client)
	return client

func _poll_client(client: Dictionary) -> void:
	# Kapatilan soket de pollanmaya devam etmeli: kapanma el sikismasi
	# ancak boylece tamamlanir ve sunucu kopmayi fark eder.
	var ws: WebSocketPeer = client.ws
	ws.poll()
	if bool(client.closed):
		return
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		client.open = true
		while ws.get_available_packet_count() > 0:
			var message: Dictionary = NetProtocol.decode(ws.get_packet().get_string_from_utf8())
			if not message.is_empty():
				client.inbox.append(message)

func _send(client: Dictionary, data: Dictionary) -> void:
	client.ws.send_text(NetProtocol.encode(data))

func _clear_inbox(client: Dictionary) -> void:
	client.inbox.clear()

func _wait_open(client: Dictionary) -> void:
	var deadline: int = Time.get_ticks_msec() + int(STEP_TIMEOUT * 1000.0)
	while not bool(client.open) and Time.get_ticks_msec() < deadline:
		await process_frame

## Belirli turde bir mesaj bekler ve dondurur.
func _expect(client: Dictionary, message_type: String) -> Dictionary:
	var deadline: int = Time.get_ticks_msec() + int(STEP_TIMEOUT * 1000.0)
	while Time.get_ticks_msec() < deadline:
		for i in range(client.inbox.size()):
			if String(client.inbox[i].get("t", "")) == message_type:
				var found: Dictionary = client.inbox[i]
				client.inbox.remove_at(i)
				return found
		await process_frame
	_check(false, "'%s' mesaji zaman asimina ugradi (%s)" % [message_type, String(client.name)])
	return {}

func _find_player(players: Array, seat: int) -> Dictionary:
	for entry in players:
		if int(entry.get("seat", -1)) == seat:
			return entry
	return {}

# ---------------------------------------------------------------------------
# Raporlama
# ---------------------------------------------------------------------------

func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  [OK]   %s" % description)
	else:
		_failed += 1
		print("  [HATA] %s" % description)

func _finish() -> void:
	print("\n--- Ozet: %d gecti, %d kaldi ---\n" % [_passed, _failed])
	_core.stop()
	_done = true
	quit(0 if _failed == 0 else 1)
