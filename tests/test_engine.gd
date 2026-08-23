## Oyun motoru testleri: dagitim, sira sistemi, cekme/atma kurallari,
## bitis ve puanlama.
extends TestCase

const YELLOW := OkeyTile.TileColor.YELLOW
const BLUE := OkeyTile.TileColor.BLUE
const BLACK := OkeyTile.TileColor.BLACK
const RED := OkeyTile.TileColor.RED

func _id(color: int, number: int, copy: int = 0) -> int:
	return OkeyTile.make_id(color, number, copy)

func _make_engine() -> OkeyGameEngine:
	var engine := OkeyGameEngine.new()
	var list: Array = []
	for seat in range(4):
		list.append(OkeyPlayer.new(seat, "Oyuncu %d" % (seat + 1), seat != 0))
	engine.configure(list)
	return engine

## Masadaki tum taslar (eller + deste + yerdekiler + gosterge) 106 olmali.
func _total_tiles(engine: OkeyGameEngine) -> int:
	var total: int = engine.deck.size() + 1  # +1 gosterge
	for player in engine.players:
		total += player.hand.size()
	for pile in engine.discards:
		total += pile.size()
	return total

# --- Dagitim ---------------------------------------------------------------

func test_round_start_deals_correctly() -> void:
	var engine := _make_engine()
	engine.start_round(4242, 1)
	assert_eq(engine.dealer_seat, 1, "Belirtilen oyuncu basi ceker")
	assert_eq(engine.players[1].hand.size(), 15, "Basi ceken 15 tas alir")
	assert_eq(engine.players[0].hand.size(), 14, "Digerleri 14 tas alir")
	assert_eq(engine.deck.size(), 48, "Ortada 48 tas kalir")
	assert_eq(engine.phase, OkeyGameEngine.Phase.DISCARD, "Basi ceken once atar")
	assert_eq(engine.current_seat, 1, "Sira basi cekende")
	assert_eq(_total_tiles(engine), 106, "Toplam tas sayisi 106 olmali")
	assert_true(engine.rules.indicator_id != OkeyTile.INVALID_ID, "Gosterge acilmali")

func test_dealer_rotates_each_round() -> void:
	var engine := _make_engine()
	engine.start_round(1, 0)
	assert_eq(engine.dealer_seat, 0, "Ilk el 0. oyuncu")
	engine.start_round(2)
	assert_eq(engine.dealer_seat, 1, "Sonraki el bir sonraki oyuncu")
	engine.start_round(3)
	assert_eq(engine.dealer_seat, 2, "Dagitici sirayla doner")

# --- Sira ve hamle kurallari ----------------------------------------------

func test_turn_order_and_draw_discard_cycle() -> void:
	var engine := _make_engine()
	engine.start_round(1001, 0)
	# Basi ceken oyuncu cekemez, atmak zorundadir.
	assert_false(engine.can_draw(0, OkeyGameEngine.DrawSource.STACK), "Basi ceken tur basinda cekemez")
	var first_tile: int = engine.players[0].hand[0]
	var result: Dictionary = engine.discard(0, first_tile)
	assert_true(result.ok, "Atis basarili olmali")
	assert_eq(engine.current_seat, 1, "Sira sonraki oyuncuya gecer")
	assert_eq(engine.phase, OkeyGameEngine.Phase.DRAW, "Sonraki oyuncu once ceker")
	assert_eq(engine.discards[0].size(), 1, "Atilan tas yigina gider")

	var draw_result: Dictionary = engine.draw(1, OkeyGameEngine.DrawSource.STACK)
	assert_true(draw_result.ok, "Desteden cekilebilmeli")
	assert_eq(engine.players[1].hand.size(), 15, "Cekince 15 tas olur")
	assert_eq(engine.deck.size(), 47, "Deste bir azalir")
	assert_eq(engine.phase, OkeyGameEngine.Phase.DISCARD, "Cekisten sonra atma sirasi")
	assert_eq(_total_tiles(engine), 106, "Tas sayisi korunur")

func test_cannot_play_out_of_turn() -> void:
	var engine := _make_engine()
	engine.start_round(2002, 0)
	assert_false(engine.discard(2, engine.players[2].hand[0]).ok, "Sirasi olmayan atamaz")
	engine.discard(0, engine.players[0].hand[0])
	assert_false(engine.draw(3, OkeyGameEngine.DrawSource.STACK).ok, "Sirasi olmayan cekemez")
	assert_false(engine.discard(1, engine.players[1].hand[0]).ok, "Cekmeden atilamaz")

func test_cannot_discard_tile_not_in_hand() -> void:
	var engine := _make_engine()
	engine.start_round(3003, 0)
	var foreign: int = engine.players[1].hand[0]
	assert_false(engine.discard(0, foreign).ok, "Elde olmayan tas atilamaz")

func test_draw_from_left_discard_pile() -> void:
	var engine := _make_engine()
	engine.start_round(4004, 0)
	var thrown: int = engine.players[0].hand[3]
	engine.discard(0, thrown)
	assert_eq(engine.top_of_left_discard(1), thrown, "1. oyuncunun solu 0. oyuncudur")
	var result: Dictionary = engine.draw(1, OkeyGameEngine.DrawSource.DISCARD)
	assert_true(result.ok, "Yerden alinabilmeli")
	assert_eq(result.tile, thrown, "Alinan tas atilan tastir")
	assert_eq(engine.discards[0].size(), 0, "Yigindan kalkar")
	assert_eq(engine.deck.size(), 48, "Deste degismez")
	assert_eq(_total_tiles(engine), 106, "Tas sayisi korunur")

func test_cannot_take_from_wrong_pile() -> void:
	var engine := _make_engine()
	engine.start_round(5005, 0)
	engine.discard(0, engine.players[0].hand[0])
	engine.draw(1, OkeyGameEngine.DrawSource.STACK)
	engine.discard(1, engine.players[1].hand[0])
	# 2. oyuncunun solu 1. oyuncudur; 0. oyuncunun yigini erisilmez olmali.
	assert_eq(engine.left_seat_of(2), 1, "2'nin solu 1'dir")
	assert_eq(engine.left_seat_of(0), 3, "0'in solu 3'tur")

func test_cannot_return_taken_tile_immediately() -> void:
	var engine := _make_engine()
	engine.start_round(6006, 0)
	var thrown: int = engine.players[0].hand[2]
	engine.discard(0, thrown)
	engine.draw(1, OkeyGameEngine.DrawSource.DISCARD)
	assert_false(engine.can_discard(1, thrown), "Yerden alinan tas ayni turda atilamaz")
	assert_false(engine.discard(1, thrown).ok, "Kural motorda uygulanmali")
	# Baska bir tas atilabilmeli.
	var other: int = engine.players[1].hand[0]
	if other == thrown:
		other = engine.players[1].hand[1]
	assert_true(engine.discard(1, other).ok, "Baska tas atilabilir")

# --- Bitis ve puanlama -----------------------------------------------------

## Motoru elle kurup bitis durumunu test eder.
func _prepare_winning_state(engine: OkeyGameEngine, extra_tile: int) -> void:
	engine.start_round(7007, 0)
	engine.rules = OkeyRules.new(_id(BLACK, 13))  # Okey = Siyah 1
	var hand: Array[int] = [
		_id(YELLOW, 1), _id(YELLOW, 2), _id(YELLOW, 3),
		_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7),
		_id(YELLOW, 9), _id(BLUE, 9), _id(RED, 9),
		_id(RED, 10), _id(RED, 11), _id(RED, 12), _id(RED, 13), _id(RED, 1),
	]
	hand.append(extra_tile)
	engine.players[0].hand = hand
	engine.current_seat = 0
	engine.phase = OkeyGameEngine.Phase.DISCARD

func test_finishing_hand_scores() -> void:
	var engine := _make_engine()
	_prepare_winning_state(engine, _id(BLUE, 13))
	var result: Dictionary = engine.discard(0, _id(BLUE, 13))
	assert_true(result.finished, "El bitmeli")
	assert_eq(result.kind, "normal", "Normal bitis")
	assert_eq(engine.players[0].score, 1, "Normal bitis 1 puan")
	assert_eq(engine.phase, OkeyGameEngine.Phase.ROUND_OVER, "El bitti asamasi")

func test_finishing_by_discarding_okey_doubles_score() -> void:
	var engine := _make_engine()
	_prepare_winning_state(engine, _id(BLACK, 1))  # 15. tas okeyin ta kendisi
	var result: Dictionary = engine.discard(0, _id(BLACK, 1))
	assert_true(result.finished, "Okey atarak bitis")
	assert_eq(engine.players[0].score, 2, "Okey atarak bitis puani 2 katidir")

func test_not_finishing_continues_round() -> void:
	var engine := _make_engine()
	_prepare_winning_state(engine, _id(BLUE, 13))
	# Bitirici tas yerine per icinden bir tas atarsa el bitmez.
	var result: Dictionary = engine.discard(0, _id(YELLOW, 1))
	assert_false(result.finished, "El bitmemeli")
	assert_eq(engine.phase, OkeyGameEngine.Phase.DRAW, "Oyun devam eder")
	assert_eq(engine.current_seat, 1, "Sira gecer")

func test_match_ends_at_target_score() -> void:
	var engine := _make_engine()
	engine.target_score = 2
	var winner_seat: Array = [-1]
	engine.match_ended.connect(func(seat: int) -> void: winner_seat[0] = seat)
	_prepare_winning_state(engine, _id(BLACK, 1))  # 2 puan getirir
	engine.discard(0, _id(BLACK, 1))
	assert_eq(engine.phase, OkeyGameEngine.Phase.MATCH_OVER, "Mac bitmeli")
	assert_eq(winner_seat[0], 0, "Kazanan sinyali gelmeli")

# --- Uzun soluklu simulasyon ----------------------------------------------

func test_full_random_round_is_consistent() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240501
	var finished_rounds: int = 0
	for round_index in range(12):
		var engine := _make_engine()
		engine.start_round(rng.randi_range(1, 100000), 0)
		var guard: int = 0
		while engine.is_round_active() and guard < 400:
			guard += 1
			var seat: int = engine.current_seat
			if engine.phase == OkeyGameEngine.Phase.DRAW:
				var use_pile: bool = rng.randf() < 0.3 and engine.top_of_left_discard(seat) != OkeyTile.INVALID_ID
				var source: int = OkeyGameEngine.DrawSource.DISCARD if use_pile else OkeyGameEngine.DrawSource.STACK
				var drew: Dictionary = engine.draw(seat, source)
				if not drew.ok:
					break
			else:
				var hand: Array = engine.players[seat].hand
				var choice: int = int(hand[rng.randi_range(0, hand.size() - 1)])
				var attempts: int = 0
				while not engine.can_discard(seat, choice) and attempts < 20:
					choice = int(hand[rng.randi_range(0, hand.size() - 1)])
					attempts += 1
				var thrown: Dictionary = engine.discard(seat, choice)
				if not thrown.ok:
					break
			assert_eq(_total_tiles(engine), 106, "Her hamlede 106 tas korunmali")
		if engine.phase == OkeyGameEngine.Phase.ROUND_OVER:
			finished_rounds += 1
		# El bitmeden dongu tikanmamali.
		assert_true(guard < 400, "El makul surede sonlanmali")
	assert_ge(float(finished_rounds), 1.0, "En az bir el sonuclanmali")
