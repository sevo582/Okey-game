## Tek oyunculu oturum: insan oyuncu + 3 yapay zeka.
##
## Motoru dogrudan bu cihazda calistirir. Yapay zeka siralari, oyunun
## dogal bir ritmi olmasi icin kisa gecikmelerle oynanir.
class_name LocalSession
extends GameSession

## Yapay zeka cekme ile atma arasinda bekledigi sure.
const AI_ACTION_GAP: float = 0.45

var engine: OkeyGameEngine = OkeyGameEngine.new()
var brains: Dictionary = {}   ## koltuk -> OkeyAI
var _running: bool = false
var _ai_busy: bool = false

func _ready() -> void:
	_connect_engine()

## Oyunu kurar: 0. koltuk insan, digerleri yapay zeka.
func setup(player_name: String, difficulty: int, target: int) -> void:
	local_seat = 0
	var players: Array = []
	var ai_names: Array[String] = ["Zeynep", "Mert", "Elif"]
	for seat in range(OkeyRules.PLAYER_COUNT):
		if seat == local_seat:
			players.append(OkeyPlayer.new(seat, player_name, false))
		else:
			var player := OkeyPlayer.new(seat, ai_names[seat - 1], true)
			player.ai_difficulty = difficulty
			players.append(player)
			brains[seat] = OkeyAI.new(seat, difficulty)
	engine.configure(players, target)

func start_game() -> void:
	_running = true
	engine.start_round()
	_after_state_change()

func request_draw(source: int) -> void:
	if not _running or not is_my_turn():
		return
	var result: Dictionary = engine.draw(local_seat, source)
	if not result.ok:
		notice.emit(String(result.error), true)
		return
	if source == OkeyGameEngine.DrawSource.DISCARD:
		_notify_pickup(local_seat, int(result.tile))
	_after_state_change()

func request_discard(tile_id: int) -> void:
	if not _running or not is_my_turn():
		return
	var result: Dictionary = engine.discard(local_seat, tile_id)
	if not result.ok:
		notice.emit(String(result.error), true)
		return
	_after_state_change()

func request_next_round() -> void:
	if engine.phase == OkeyGameEngine.Phase.MATCH_OVER:
		return
	for brain in brains.values():
		brain.reset_memory()
	engine.start_round()
	_after_state_change()

func shutdown() -> void:
	_running = false

# ---------------------------------------------------------------------------
# Motor baglantilari
# ---------------------------------------------------------------------------

func _connect_engine() -> void:
	engine.round_started.connect(_on_round_started)
	engine.tile_drawn.connect(_on_tile_drawn)
	engine.tile_discarded.connect(_on_tile_discarded)
	engine.turn_started.connect(_on_turn_started)
	engine.round_ended.connect(_on_round_ended)
	engine.match_ended.connect(_on_match_ended)

func _on_round_started(indicator_id: int) -> void:
	rules = engine.rules
	game_event.emit({"type": EVENT_ROUND_START, "indicator": indicator_id})
	game_event.emit({"type": EVENT_DEAL, "dealer": engine.dealer_seat})

func _on_tile_drawn(seat: int, tile_id: int, source: int) -> void:
	# Rakiplerin desteden cektigi tas gizlidir; yerden alinan tas herkese acik.
	var visible_id: int = tile_id
	if seat != local_seat and source == OkeyGameEngine.DrawSource.STACK:
		visible_id = OkeyTile.INVALID_ID
	game_event.emit({"type": EVENT_DRAW, "seat": seat, "tile": visible_id, "source": source})

func _on_tile_discarded(seat: int, tile_id: int) -> void:
	game_event.emit({"type": EVENT_DISCARD, "seat": seat, "tile": tile_id})

func _on_turn_started(seat: int, phase: int) -> void:
	game_event.emit({"type": EVENT_TURN, "seat": seat, "phase": phase})

func _on_round_ended(result: Dictionary) -> void:
	_publish()
	round_over.emit(result)

func _on_match_ended(winner_seat: int) -> void:
	match_over.emit({"winner": winner_seat, "players": engine.get_public_state().players})

# ---------------------------------------------------------------------------
# Akis
# ---------------------------------------------------------------------------

## Durum degistikten sonra arayuzu gunceller ve gerekiyorsa yapay zekayi isletir.
func _after_state_change() -> void:
	_publish()
	_maybe_run_ai()

func _publish() -> void:
	rules = engine.rules
	_apply_public_state(engine.get_public_state())
	_apply_hand(engine.get_private_state(local_seat).hand)

func _maybe_run_ai() -> void:
	if not _running or _ai_busy:
		return
	if not engine.is_round_active():
		return
	if engine.current_seat == local_seat:
		return
	_run_ai_turn(engine.current_seat)

## Bir yapay zeka oyuncusunun sirasini oynatir.
func _run_ai_turn(seat: int) -> void:
	_ai_busy = true
	var brain: OkeyAI = brains.get(seat)
	if brain == null:
		_ai_busy = false
		return

	await _wait(brain.thinking_time())
	if not _is_still_valid(seat):
		_ai_busy = false
		return

	if engine.phase == OkeyGameEngine.Phase.DRAW:
		var source: int = brain.decide_draw(engine)
		var drawn: Dictionary = engine.draw(seat, source)
		if drawn.ok and source == OkeyGameEngine.DrawSource.DISCARD:
			_notify_pickup(seat, int(drawn.tile))
		_publish()
		await _wait(AI_ACTION_GAP)
		if not _is_still_valid(seat):
			_ai_busy = false
			return

	if engine.phase == OkeyGameEngine.Phase.DISCARD and engine.current_seat == seat:
		var tile_id: int = brain.decide_discard(engine)
		if tile_id != OkeyTile.INVALID_ID:
			engine.discard(seat, tile_id)
	_publish()
	_ai_busy = false
	_maybe_run_ai()

## Bekleme yardimcisi — oturum kapandiysa akisi guvenle durdurur.
func _wait(seconds: float) -> void:
	if not GameSettings.animations_enabled:
		seconds = minf(seconds, 0.05)
	await get_tree().create_timer(seconds).timeout

func _is_still_valid(seat: int) -> bool:
	return _running and is_inside_tree() and engine.is_round_active() and engine.current_seat == seat

## Yapay zekalarin rakip tercihlerini ogrenmesini saglar.
func _notify_pickup(seat: int, tile_id: int) -> void:
	for brain in brains.values():
		brain.note_pickup(seat, tile_id, engine)
