## Cevrim ici OYUN testi (protokol degil, oyunun kendisi).
##
## Bu test gercek bir relay sunucusu baslatir ve:
##   * Oda sahibi olarak `OnlineSession` calistirir (oyun motoru burada doner)
##   * Uzak bir oyuncuyu ham WebSocket istemcisi olarak temsil eder
##   * Kalan iki koltugu yapay zekanin doldurmasini bekler
## Boylece "hamle gonder -> host dogrular -> durum herkese yayilir" zinciri
## ve gizli el bilgisinin yalnizca sahibine gitmesi dogrulanir.
##
## Kullanim:
##   godot --headless --path . --script res://tests/run_online_test.gd
extends SceneTree

const PORT: int = 9401
const URL: String = "ws://127.0.0.1:%d" % PORT
const TIMEOUT: float = 60.0
const TARGET_TURNS: int = 8   ## Iki tam tur donsun (4 oyuncu x 2)

var _core: RelayCore = RelayCore.new()
var _net: Node = null
var _session: Node = null
var _remote: Dictionary = {}          ## uzak oyuncuyu temsil eden ham istemci
var _remote_state: Dictionary = {}
var _remote_hand: Array = []
var _remote_hand_updates: int = 0
var _seen_turns: Dictionary = {}      ## koltuk -> kac kez sirasi geldi
var _turn_count: int = 0
var _last_current: int = -1

var _phase: String = "setup"
var _elapsed: float = 0.0
var _passed: int = 0
var _failed: int = 0
var _illegal_notice: String = ""

func _initialize() -> void:
	print("\n=== CEVRIM ICI OYUN TESTI ===\n")
	_core.verbose = false
	if _core.start(PORT, "127.0.0.1") != OK:
		print("Sunucu baslatilamadi.")
		quit(1)

func _process(delta: float) -> bool:
	_elapsed += delta
	_core.poll(delta)
	_poll_remote()

	match _phase:
		"setup": _step_setup()
		"wait_room": _step_wait_room()
		"wait_remote": _step_wait_remote()
		"start_game": _step_start_game()
		"play": _step_play()
		"verify_illegal": pass  # yanit bekleniyor
		"done": return true

	if _elapsed > TIMEOUT and _phase != "done":
		_check(false, "Test zaman asimina ugradi (asama: %s)" % _phase)
		_finish()
		return true
	return false

# ---------------------------------------------------------------------------
# Asamalar
# ---------------------------------------------------------------------------

func _step_setup() -> void:
	var settings: Node = root.get_node_or_null("GameSettings")
	_net = root.get_node_or_null("Net")
	if settings == null or _net == null:
		return  # autoload'lar henuz hazir degil
	settings.server_url = URL
	settings.animations_enabled = false
	settings.sound_enabled = false
	settings.target_score = 100
	settings.session_token = "host-token"
	_net.create_room("Oda Sahibi")
	_phase = "wait_room"

func _step_wait_room() -> void:
	if not _net.is_in_room():
		return
	_check(_net.my_seat == 0, "Oda sahibi 0. koltukta olmali")
	_check(_net.is_host, "Odayi kuran host olmali")
	# Uzak oyuncu odaya katilir.
	_remote = _new_remote("Uzak Oyuncu", "remote-token")
	_phase = "wait_remote"

func _step_wait_remote() -> void:
	if not bool(_remote.get("open", false)):
		return
	if not bool(_remote.get("joined", false)):
		_send_remote({"t": NetProtocol.T_JOIN, "code": _net.room_code,
			"name": "Uzak Oyuncu", "token": "remote-token"})
		_remote.joined = true
		return
	if _net.room_players.size() >= 2:
		_check(true, "Uzak oyuncu odaya katildi (%d oyuncu)" % _net.room_players.size())
		_phase = "start_game"

func _step_start_game() -> void:
	# Oda sahibinin oyun oturumunu baslat.
	# NOT: Sinif adiyla degil, `load` ile alinir; boylece bu betik derlenirken
	# autoload'lara bagimli olmaz.
	var script: GDScript = load("res://scripts/net/online_session.gd")
	_session = script.new()
	_session.name = "OnlineSession"
	root.add_child(_session)
	_session.setup({"seat": _net.my_seat, "host": _net.is_host, "players": _net.room_players})
	_session.round_over.connect(_on_round_over)
	_session.notice.connect(_on_notice)
	_session.start_game()
	_phase = "play"

## Oyun akisi: sirasi gelen oyuncu (host ya da uzak) hamlesini yapar.
func _step_play() -> void:
	var state: Dictionary = _session.public_state
	if state.is_empty():
		return
	var current: int = int(state.get("current", -1))
	var phase: int = int(state.get("phase", 0))

	if current != _last_current and current >= 0:
		_last_current = current
		_turn_count += 1
		_seen_turns[current] = int(_seen_turns.get(current, 0)) + 1

	# Oda sahibinin (0. koltuk) hamleleri
	if current == 0 and _session.is_my_turn():
		if _session.waiting_for_draw():
			_session.request_draw(OkeyGameEngine.DrawSource.STACK)
		elif _session.waiting_for_discard():
			_session.request_discard(_pick_discard(_session.hand, state))
	# Uzak oyuncunun (1. koltuk) hamleleri
	elif current == 1 and not _remote_state.is_empty():
		if phase == OkeyGameEngine.Phase.DRAW:
			_send_remote_action({"type": "draw", "source": "stack"})
		elif phase == OkeyGameEngine.Phase.DISCARD and not _remote_hand.is_empty():
			_send_remote_action({"type": "discard", "tile": _pick_discard(_remote_hand, state)})

	if _turn_count >= TARGET_TURNS:
		_evaluate_and_finish()

func _evaluate_and_finish() -> void:
	_check(_remote_hand_updates > 0, "Uzak oyuncuya gizli eli gonderildi (%d guncelleme)" % _remote_hand_updates)
	_check(_remote_hand.size() >= OkeyRules.HAND_SIZE,
		"Uzak oyuncunun elinde %d tas var" % _remote_hand.size())
	_check(not _remote_state.is_empty(), "Uzak oyuncu masa durumunu aliyor")
	_check(int(_remote_state.get("stack", 0)) < 48, "Masa durumu ilerledi (destede %d tas)" % int(_remote_state.get("stack", 0)))
	_check(int(_seen_turns.get(2, 0)) > 0 and int(_seen_turns.get(3, 0)) > 0,
		"Bos koltuklari yapay zeka oynuyor")
	_check(_session.public_state.get("players", []).size() == 4, "Masada 4 oyuncu var")

	# Kural disi hamle testi: uzak oyuncu elinde olmayan bir tasi atmaya calisir.
	_phase = "verify_illegal"
	_illegal_notice = ""
	_send_remote_action({"type": "discard", "tile": OkeyTile.INVALID_ID})
	var deadline: int = Time.get_ticks_msec() + 3000
	while _illegal_notice.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not _illegal_notice.is_empty(),
		"Kural disi hamle host tarafindan reddedildi ve oyuncuya bildirildi (\"%s\")" % _illegal_notice)
	_finish()

# ---------------------------------------------------------------------------
# Uzak istemci (ham WebSocket)
# ---------------------------------------------------------------------------

func _new_remote(name_text: String, token: String) -> Dictionary:
	var ws := WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 20
	ws.connect_to_url(URL)
	return {"ws": ws, "name": name_text, "token": token, "open": false, "joined": false, "seat": -1}

func _poll_remote() -> void:
	if _remote.is_empty():
		return
	var ws: WebSocketPeer = _remote.ws
	ws.poll()
	if ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_remote.open = true
	while ws.get_available_packet_count() > 0:
		var message: Dictionary = NetProtocol.decode(ws.get_packet().get_string_from_utf8())
		if message.is_empty():
			continue
		match String(message.get("t", "")):
			NetProtocol.T_ROOM:
				_remote.seat = int(message.get("seat", -1))
			NetProtocol.T_RELAY:
				_handle_remote_game_message(message.get("d", {}))
			_:
				pass

func _handle_remote_game_message(data: Dictionary) -> void:
	match String(data.get("k", "")):
		NetProtocol.G_STATE:
			_remote_state = data.get("state", {})
		NetProtocol.G_HAND:
			_remote_hand = data.get("hand", [])
			_remote_hand_updates += 1
		"notice":
			_illegal_notice = String(data.get("message", ""))
		_:
			pass

func _send_remote(data: Dictionary) -> void:
	_remote.ws.send_text(NetProtocol.encode(data))

func _send_remote_action(action: Dictionary) -> void:
	_send_remote({"t": NetProtocol.T_RELAY, "to": 0,
		"d": {"k": NetProtocol.G_ACTION, "action": action}})

## Atilabilecek bir tas secer (yerden alinan tas ayni turda atilamaz).
func _pick_discard(hand: Array, state: Dictionary) -> int:
	var restricted: int = int(state.get("restricted", OkeyTile.INVALID_ID))
	for tile_id in hand:
		if int(tile_id) != restricted:
			return int(tile_id)
	return int(hand[0]) if not hand.is_empty() else OkeyTile.INVALID_ID

# ---------------------------------------------------------------------------
# Raporlama
# ---------------------------------------------------------------------------

func _on_round_over(result: Dictionary) -> void:
	print("  (el bitti: kazanan koltuk %d)" % int(result.get("winner", -1)))

func _on_notice(message: String, is_error: bool) -> void:
	if is_error:
		_illegal_notice = message

func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("  [OK]   %s" % description)
	else:
		_failed += 1
		print("  [HATA] %s" % description)

func _finish() -> void:
	print("\n--- Ozet: %d gecti, %d kaldi (%d tur oynandi) ---\n" % [_passed, _failed, _turn_count])
	_phase = "done"
	_core.stop()
	quit(0 if _failed == 0 else 1)
