## Uctan uca "duman testi" (smoke test).
##
## Oyun masasi sahnesini gercek bir sahne agacinda calistirir, insan
## oyuncunun hamlelerini otomatik oynar ve birkac elin sorunsuz
## tamamlandigini dogrular. Arayuz, oturum, motor ve yapay zekanin birlikte
## calistigini gosterir.
##
## Kullanim:
##   godot --headless --path . --script res://tests/run_smoke.gd
extends SceneTree

const MAX_SECONDS: float = 90.0
const TARGET_ROUNDS: int = 2

var _table: Node = null
var _session: GameSession = null
var _elapsed: float = 0.0
var _rounds_finished: int = 0
var _errors: Array[String] = []
var _moves: int = 0
var _ready_done: bool = false

func _initialize() -> void:
	print("\n=== UCTAN UCA DUMAN TESTI ===\n")

## Kurulum ilk karede yapilir: otomatik yuklenen tekiller (`GameSettings` vb.)
## `_initialize()` calistiktan SONRA sahne agacina eklenir.
func _setup() -> void:
	_ready_done = true
	# `-- --animasyon` ile calistirilirsa animasyon kod yollari da denenir.
	var with_animations: bool = OS.get_cmdline_user_args().has("--animasyon")
	var settings: Node = root.get_node_or_null("GameSettings")
	if settings != null:
		# Animasyonlar ve ses varsayilan olarak kapali: test hizli calissin.
		settings.animations_enabled = with_animations
		settings.sound_enabled = false
		settings.target_score = 100  # mac erken bitmesin, elleri sayalim
	else:
		_fail("GameSettings autoload bulunamadi")

	var packed: PackedScene = load("res://scenes/game/game_table.tscn")
	if packed == null:
		_fail("Oyun masasi sahnesi yuklenemedi")
		return
	_table = packed.instantiate()
	root.add_child(_table)

func _process(delta: float) -> bool:
	_elapsed += delta
	if not _ready_done:
		_setup()
		return not _errors.is_empty()
	if _table == null:
		_finish()
		return true

	if _session == null:
		_session = _table.get("session")
		if _session != null:
			_session.round_over.connect(_on_round_over)
			_session.notice.connect(_on_notice)
		return false

	_play_local_turn()

	if _rounds_finished >= TARGET_ROUNDS:
		_finish()
		return true
	if _elapsed > MAX_SECONDS:
		_fail("Sure asildi: %d el tamamlandi (%d hamle)" % [_rounds_finished, _moves])
		_finish()
		return true
	return false

## Yerel oyuncunun sirasi geldiyse gecerli bir hamle oynar.
func _play_local_turn() -> void:
	if not _session.is_my_turn():
		return
	var engine: OkeyGameEngine = _session.get("engine")
	if engine == null:
		return
	if _session.waiting_for_draw():
		# Yerden alinabiliyorsa bazen oradan, cogunlukla desteden cek.
		var source: int = OkeyGameEngine.DrawSource.STACK
		if _session.available_pile_tile() != OkeyTile.INVALID_ID and randf() < 0.3:
			source = OkeyGameEngine.DrawSource.DISCARD
		_session.request_draw(source)
		_moves += 1
	elif _session.waiting_for_discard():
		# Kurallara uygun ilk tasi at.
		for tile_id in _session.hand:
			if engine.can_discard(_session.local_seat, tile_id):
				_session.request_discard(tile_id)
				_moves += 1
				return

func _on_round_over(result: Dictionary) -> void:
	_rounds_finished += 1
	var winner: int = int(result.get("winner", -1))
	var label: String = "berabere" if winner < 0 else "kazanan koltuk %d (%s, %d puan)" % [
		winner, String(result.get("kind", "")), int(result.get("score", 0))]
	print("El %d bitti: %s" % [_rounds_finished, label])
	if _rounds_finished < TARGET_ROUNDS:
		_session.request_next_round()

func _on_notice(message: String, is_error: bool) -> void:
	if is_error:
		_fail("Kural disi hamle uyarisi: %s" % message)

func _fail(message: String) -> void:
	_errors.append(message)

func _finish() -> void:
	print("\nToplam hamle: %d, tamamlanan el: %d, sure: %.1f sn" % [_moves, _rounds_finished, _elapsed])
	if _errors.is_empty() and _rounds_finished >= TARGET_ROUNDS:
		print("SONUC: BASARILI — arayuz, oturum, motor ve yapay zeka birlikte calisiyor.\n")
		quit(0)
	else:
		for error in _errors:
			print("  HATA: %s" % error)
		print("SONUC: BASARISIZ\n")
		quit(1)
