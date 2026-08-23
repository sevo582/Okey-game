## Cevrim ici oyun oturumu.
##
## MIMARI: "oda sahibi otoritedir"
## ---------------------------------
## Oyun motoru yalnizca odayi kuran oyuncunun (host) cihazinda calisir.
## Diger oyuncular hamle isteklerini gonderir, sonuclari durum paketleri
## halinde alir. Bu yaklasim hile ihtimalini azaltir ve tum oyuncularin
## ayni oyunu gormesini garanti eder.
##
##   Istemci -> Host : {k:"action", action:{type:"draw"|"discard", ...}}
##   Host -> Herkes  : {k:"state",  state:{...}}      acik masa durumu
##                     {k:"event",  event:{...}}      animasyon olayi
##                     {k:"round_end"/"match_end", ...}
##   Host -> Tek kisi: {k:"hand", hand:[...]}         gizli el
##
## BAGLANTI KOPMASI
## ----------------
## Baglantisi kopan oyuncunun koltugu odada saklanir (relay sunucusu oturum
## anahtarini tanir). Oyuncu geri donene kadar kisa bir bekleme suresinden
## sonra yerine yapay zeka oynar; oyuncu dondugunde durum ve eli aninda
## kendisine gonderilir ve kaldigi yerden devam eder.
class_name OnlineSession
extends GameSession

## Baglantisi kopan oyuncunun yerine yapay zekanin gecmesi icin beklenen sure.
const DISCONNECT_GRACE: float = 15.0
## Yapay zeka hamleleri arasindaki sure.
const AI_STEP_DELAY: float = 0.6

var is_host: bool = false
var host_seat: int = 0

## Yalnizca host'ta dolu olan alanlar:
var engine: OkeyGameEngine = null
var brains: Dictionary = {}
var _ai_timer: float = 0.0
var _disconnect_timers: Dictionary = {}   ## koltuk -> kopuk gecen sure

var _room: Dictionary = {}
var _game_started: bool = false

func _ready() -> void:
	set_process(true)
	Net.message_received.connect(_on_message_received)
	Net.room_updated.connect(_on_room_updated)
	Net.connection_state_changed.connect(_on_connection_state_changed)

## Sahneye gecerken verilen bilgilerle oturumu hazirlar.
func setup(data: Dictionary) -> void:
	local_seat = int(data.get("seat", Net.my_seat))
	is_host = bool(data.get("host", Net.is_host))
	_room = data

func start_game() -> void:
	if is_host:
		_host_start_match()
	else:
		# Guncel durumu iste (gec katilma / yeniden baglanma durumu icin).
		Net.send_to(host_seat, {"k": NetProtocol.G_SYNC_REQUEST})

func shutdown() -> void:
	set_process(false)
	_game_started = false

# ---------------------------------------------------------------------------
# Oyuncu istekleri
# ---------------------------------------------------------------------------

func request_draw(source: int) -> void:
	var action: Dictionary = {
		"type": "draw",
		"source": "discard" if source == OkeyGameEngine.DrawSource.DISCARD else "stack",
	}
	_submit_action(action)

func request_discard(tile_id: int) -> void:
	_submit_action({"type": "discard", "tile": tile_id})

func request_next_round() -> void:
	if is_host:
		_host_start_round()
	else:
		Net.send_to(host_seat, {"k": NetProtocol.G_ACTION, "action": {"type": "next_round"}})

## Hamleyi host'a iletir (host ise dogrudan uygular).
func _submit_action(action: Dictionary) -> void:
	if is_host:
		_host_apply_action(local_seat, action)
	else:
		Net.send_to(host_seat, {"k": NetProtocol.G_ACTION, "action": action})

# ---------------------------------------------------------------------------
# Ag mesajlari
# ---------------------------------------------------------------------------

func _on_message_received(from_seat: int, data: Dictionary) -> void:
	var kind: String = String(data.get("k", ""))
	if is_host:
		match kind:
			NetProtocol.G_ACTION:
				var action: Dictionary = data.get("action", {})
				if String(action.get("type", "")) == "next_round":
					_host_start_round()
				else:
					_host_apply_action(from_seat, action)
			NetProtocol.G_SYNC_REQUEST:
				_host_send_full_state(from_seat)
			_:
				pass
	# Host da kendi yayinini alabilir; asagidaki dallar herkes icin gecerlidir.
	match kind:
		NetProtocol.G_STATE:
			if not is_host:
				_apply_public_state(data.get("state", {}))
		NetProtocol.G_HAND:
			if not is_host:
				_apply_hand(data.get("hand", []))
		NetProtocol.G_EVENT:
			if not is_host:
				game_event.emit(data.get("event", {}))
		NetProtocol.G_ROUND_END:
			if not is_host:
				round_over.emit(data.get("result", {}))
		NetProtocol.G_MATCH_END:
			if not is_host:
				match_over.emit(data.get("result", {}))
		"notice":
			notice.emit(String(data.get("message", "")), bool(data.get("error", false)))
		_:
			pass

func _on_room_updated(room: Dictionary) -> void:
	_room = room
	local_seat = int(room.get("seat", local_seat))
	is_host = bool(room.get("host", is_host))
	if is_host and engine != null:
		_host_sync_players(room)
	elif not is_host and _game_started:
		# Yeniden baglandik: guncel durumu iste.
		Net.send_to(host_seat, {"k": NetProtocol.G_SYNC_REQUEST})

func _on_connection_state_changed(state: int) -> void:
	match state:
		Net.State.RECONNECTING:
			game_event.emit({"type": EVENT_PLAYER_STATUS, "message": "Baglanti koptu, yeniden baglaniliyor..."})
		Net.State.IN_ROOM:
			if _game_started:
				game_event.emit({"type": EVENT_PLAYER_STATUS, "message": "Baglanti kuruldu."})
		Net.State.OFFLINE:
			if _game_started:
				notice.emit("Sunucu baglantisi kesildi.", true)

# ---------------------------------------------------------------------------
# HOST: oyun yonetimi
# ---------------------------------------------------------------------------

func _host_start_match() -> void:
	engine = OkeyGameEngine.new()
	engine.round_started.connect(_host_on_round_started)
	engine.tile_drawn.connect(_host_on_tile_drawn)
	engine.tile_discarded.connect(_host_on_tile_discarded)
	engine.turn_started.connect(_host_on_turn_started)
	engine.round_ended.connect(_host_on_round_ended)
	engine.match_ended.connect(_host_on_match_ended)

	var players: Array = []
	var room_players: Array = _room.get("players", Net.room_players)
	for seat in range(OkeyRules.PLAYER_COUNT):
		var entry: Dictionary = _find_room_player(room_players, seat)
		if entry.is_empty():
			# Bos koltuklari yapay zeka doldurur.
			var bot := OkeyPlayer.new(seat, _bot_name(seat), true)
			bot.ai_difficulty = GameSettings.ai_difficulty
			players.append(bot)
			brains[seat] = OkeyAI.new(seat, GameSettings.ai_difficulty)
		else:
			var player := OkeyPlayer.new(seat, String(entry.get("name", "Oyuncu")), false)
			player.connected = bool(entry.get("connected", true))
			players.append(player)
			# Baglanti koparsa devralmak uzere her koltuk icin bir beyin hazir tutulur.
			brains[seat] = OkeyAI.new(seat, GameSettings.ai_difficulty)
	engine.configure(players, GameSettings.target_score)
	_game_started = true
	_host_start_round()

func _host_start_round() -> void:
	if engine == null or engine.phase == OkeyGameEngine.Phase.MATCH_OVER:
		return
	for brain in brains.values():
		brain.reset_memory()
	engine.start_round()
	_host_broadcast_state()

func _host_apply_action(seat: int, action: Dictionary) -> void:
	if engine == null:
		return
	var result: Dictionary = engine.apply_action(seat, action)
	if not result.ok:
		var message: String = String(result.get("error", "Gecersiz hamle."))
		if seat == local_seat:
			notice.emit(message, true)
		else:
			Net.send_to(seat, {"k": "notice", "message": message, "error": true})
		return
	if String(action.get("type", "")) == "draw" and String(action.get("source", "")) == "discard":
		for brain in brains.values():
			brain.note_pickup(seat, int(result.get("tile", -1)), engine)
	_host_broadcast_state()

## Acik durumu herkese, gizli elleri sahiplerine gonderir.
func _host_broadcast_state() -> void:
	if engine == null:
		return
	rules = engine.rules
	var state: Dictionary = engine.get_public_state()
	_apply_public_state(state)
	_apply_hand(engine.get_private_state(local_seat).hand)
	Net.send_to_all({"k": NetProtocol.G_STATE, "state": state})
	for seat in range(OkeyRules.PLAYER_COUNT):
		if seat == local_seat or engine.players[seat].is_ai:
			continue
		Net.send_to(seat, {"k": NetProtocol.G_HAND, "hand": engine.players[seat].hand})

## Yeniden baglanan / gec katilan oyuncuya her seyi tek seferde gonderir.
func _host_send_full_state(seat: int) -> void:
	if engine == null:
		return
	Net.send_to(seat, {"k": NetProtocol.G_STATE, "state": engine.get_public_state()})
	if seat >= 0 and seat < engine.players.size():
		Net.send_to(seat, {"k": NetProtocol.G_HAND, "hand": engine.players[seat].hand})

## Odadaki oyuncu listesindeki degisiklikleri motora yansitir.
func _host_sync_players(room: Dictionary) -> void:
	var room_players: Array = room.get("players", [])
	for seat in range(OkeyRules.PLAYER_COUNT):
		if seat >= engine.players.size():
			continue
		var player: OkeyPlayer = engine.players[seat]
		if player.is_ai:
			continue
		var entry: Dictionary = _find_room_player(room_players, seat)
		var connected: bool = not entry.is_empty() and bool(entry.get("connected", true))
		if connected != player.connected:
			player.connected = connected
			_disconnect_timers[seat] = 0.0
			var message: String = "%s oyuna geri dondu." % player.display_name if connected \
				else "%s baglantisi koptu." % player.display_name
			var event: Dictionary = {"type": EVENT_PLAYER_STATUS, "message": message}
			game_event.emit(event)
			Net.send_to_all({"k": NetProtocol.G_EVENT, "event": event})
			if connected:
				_host_send_full_state(seat)
	_host_broadcast_state()

# --- Motor sinyalleri (host) ----------------------------------------------

func _host_on_round_started(indicator_id: int) -> void:
	rules = engine.rules
	_host_emit_event({"type": EVENT_ROUND_START, "indicator": indicator_id})
	_host_emit_event({"type": EVENT_DEAL, "dealer": engine.dealer_seat})

func _host_on_tile_drawn(seat: int, tile_id: int, source: int) -> void:
	# Desteden cekilen tas yalnizca sahibine acik gonderilir; digerleri kapali
	# bir tas gorur. Her oyuncuya TEK olay gider (aksi halde arayuz ayni cekis
	# icin iki animasyon oynatirdi).
	var public_event: Dictionary = {
		"type": EVENT_DRAW, "seat": seat, "source": source,
		"tile": tile_id if source == OkeyGameEngine.DrawSource.DISCARD else OkeyTile.INVALID_ID,
	}
	var private_event: Dictionary = {
		"type": EVENT_DRAW, "seat": seat, "source": source, "tile": tile_id,
	}
	for target_seat in range(engine.players.size()):
		if target_seat == local_seat or engine.players[target_seat].is_ai:
			continue
		Net.send_to(target_seat, {"k": NetProtocol.G_EVENT,
			"event": private_event if target_seat == seat else public_event})
	# Oda sahibinin kendi ekrani
	game_event.emit(private_event if seat == local_seat else public_event)

func _host_on_tile_discarded(seat: int, tile_id: int) -> void:
	_host_emit_event({"type": EVENT_DISCARD, "seat": seat, "tile": tile_id})

func _host_on_turn_started(seat: int, phase: int) -> void:
	_host_emit_event({"type": EVENT_TURN, "seat": seat, "phase": phase})

func _host_on_round_ended(result: Dictionary) -> void:
	_host_broadcast_state()
	Net.send_to_all({"k": NetProtocol.G_ROUND_END, "result": result})
	round_over.emit(result)

func _host_on_match_ended(winner_seat: int) -> void:
	var result: Dictionary = {"winner": winner_seat, "players": engine.get_public_state().players}
	Net.send_to_all({"k": NetProtocol.G_MATCH_END, "result": result})
	match_over.emit(result)

func _host_emit_event(event: Dictionary) -> void:
	Net.send_to_all({"k": NetProtocol.G_EVENT, "event": event})
	game_event.emit(event)

# ---------------------------------------------------------------------------
# HOST: yapay zeka ve baglanti takibi
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not is_host or engine == null or not engine.is_round_active():
		return

	# Kopuk oyuncularin bekleme sureleri
	for seat in range(engine.players.size()):
		var player: OkeyPlayer = engine.players[seat]
		if not player.is_ai and not player.connected:
			_disconnect_timers[seat] = float(_disconnect_timers.get(seat, 0.0)) + delta

	var seat_to_play: int = engine.current_seat
	if not _is_ai_controlled(seat_to_play):
		_ai_timer = 0.0
		return

	_ai_timer -= delta
	if _ai_timer > 0.0:
		return
	_ai_timer = AI_STEP_DELAY
	_host_play_ai_step(seat_to_play)

## Bu koltugu su anda yapay zeka mi oynuyor?
func _is_ai_controlled(seat: int) -> bool:
	if seat < 0 or seat >= engine.players.size():
		return false
	var player: OkeyPlayer = engine.players[seat]
	if player.is_ai:
		return true
	if player.connected:
		return false
	return float(_disconnect_timers.get(seat, 0.0)) >= DISCONNECT_GRACE

## Yapay zekanin tek bir hamlesini oynatir (cek ya da at).
func _host_play_ai_step(seat: int) -> void:
	var brain: OkeyAI = brains.get(seat)
	if brain == null:
		brain = OkeyAI.new(seat, GameSettings.ai_difficulty)
		brains[seat] = brain
	if engine.phase == OkeyGameEngine.Phase.DRAW:
		var source: int = brain.decide_draw(engine)
		var drawn: Dictionary = engine.draw(seat, source)
		if drawn.ok and source == OkeyGameEngine.DrawSource.DISCARD:
			for other in brains.values():
				other.note_pickup(seat, int(drawn.tile), engine)
	elif engine.phase == OkeyGameEngine.Phase.DISCARD:
		var tile_id: int = brain.decide_discard(engine)
		if tile_id != OkeyTile.INVALID_ID:
			engine.discard(seat, tile_id)
	_host_broadcast_state()

# ---------------------------------------------------------------------------
# Yardimcilar
# ---------------------------------------------------------------------------

func _find_room_player(room_players: Array, seat: int) -> Dictionary:
	for entry in room_players:
		if typeof(entry) == TYPE_DICTIONARY and int(entry.get("seat", -1)) == seat:
			return entry
	return {}

func _bot_name(seat: int) -> String:
	var names: Array[String] = ["Zeynep", "Mert", "Elif", "Kaan"]
	return "%s (YZ)" % names[seat % names.size()]
