## Yapay zeka testleri: karar kalitesi ve kural uyumu.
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
		list.append(OkeyPlayer.new(seat, "YZ %d" % (seat + 1), true))
	engine.configure(list)
	engine.start_round(31337, 0)
	# Testlerin ongorulebilir olmasi icin gostergeyi sabitle: Okey = Siyah 1
	engine.rules = OkeyRules.new(_id(BLACK, 13))
	return engine

## 1. oyuncuyu (solu 0. oyuncu) belirli bir elle atma sirasina getirir.
func _seat_one_with_hand(engine: OkeyGameEngine, hand: Array) -> void:
	var typed: Array[int] = []
	typed.assign(hand)
	engine.players[1].hand = typed
	engine.current_seat = 1
	engine.phase = OkeyGameEngine.Phase.DISCARD

# --- Cekme karari ---------------------------------------------------------

func test_ai_takes_tile_that_completes_a_meld() -> void:
	var engine := _make_engine()
	var hand: Array = [
		_id(BLUE, 5), _id(BLUE, 7),
		_id(YELLOW, 2), _id(YELLOW, 3), _id(YELLOW, 4),
		_id(RED, 9), _id(RED, 10), _id(RED, 11),
		_id(BLACK, 4), _id(BLACK, 8), _id(YELLOW, 12), _id(RED, 6), _id(BLUE, 11), _id(BLACK, 6),
	]
	engine.players[1].hand.assign(hand)
	engine.current_seat = 1
	engine.phase = OkeyGameEngine.Phase.DRAW
	engine.discards[0] = [_id(BLUE, 6)]  # 5-6-7 serisini tamamlar
	var ai := OkeyAI.new(1, OkeyAI.Difficulty.NORMAL, 5)
	assert_eq(ai.decide_draw(engine), OkeyGameEngine.DrawSource.DISCARD, "Per tamamlayan tas yerden alinmali")

func test_ai_ignores_useless_tile() -> void:
	var engine := _make_engine()
	var hand: Array = [
		_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7),
		_id(YELLOW, 2), _id(YELLOW, 3), _id(YELLOW, 4),
		_id(RED, 9), _id(RED, 10), _id(RED, 11),
		_id(BLACK, 4), _id(BLACK, 5), _id(BLACK, 6),
		_id(RED, 2), _id(RED, 3),
	]
	engine.players[1].hand.assign(hand)
	engine.current_seat = 1
	engine.phase = OkeyGameEngine.Phase.DRAW
	engine.discards[0] = [_id(YELLOW, 12)]  # hicbir ise yaramaz
	var ai := OkeyAI.new(1, OkeyAI.Difficulty.HARD, 5)
	assert_eq(ai.decide_draw(engine), OkeyGameEngine.DrawSource.STACK, "Ise yaramaz tas alinmamali")

func test_ai_takes_okey_from_pile() -> void:
	var engine := _make_engine()
	var hand: Array = [
		_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7),
		_id(YELLOW, 2), _id(YELLOW, 3), _id(YELLOW, 4),
		_id(RED, 9), _id(RED, 10), _id(RED, 11),
		_id(BLACK, 4), _id(BLACK, 8), _id(YELLOW, 12), _id(RED, 6), _id(BLUE, 11),
	]
	engine.players[1].hand.assign(hand)
	engine.current_seat = 1
	engine.phase = OkeyGameEngine.Phase.DRAW
	engine.discards[0] = [_id(BLACK, 1)]  # OKEY
	var ai := OkeyAI.new(1, OkeyAI.Difficulty.NORMAL, 5)
	assert_eq(ai.decide_draw(engine), OkeyGameEngine.DrawSource.DISCARD, "Okey her zaman alinmali")

# --- Atma karari -----------------------------------------------------------

func test_ai_plays_winning_discard() -> void:
	var engine := _make_engine()
	_seat_one_with_hand(engine, [
		_id(YELLOW, 1), _id(YELLOW, 2), _id(YELLOW, 3),
		_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7),
		_id(YELLOW, 9), _id(BLUE, 9), _id(RED, 9),
		_id(RED, 10), _id(RED, 11), _id(RED, 12), _id(RED, 13), _id(RED, 1),
		_id(BLUE, 13),  # fazlalik
	])
	var ai := OkeyAI.new(1, OkeyAI.Difficulty.NORMAL, 5)
	assert_eq(ai.decide_discard(engine), _id(BLUE, 13), "Bitiren atis oynanmali")

func test_ai_protects_the_okey() -> void:
	var engine := _make_engine()
	_seat_one_with_hand(engine, [
		_id(BLACK, 1),  # OKEY — atilmamali
		_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7),
		_id(YELLOW, 2), _id(YELLOW, 3), _id(YELLOW, 4),
		_id(RED, 9), _id(RED, 10), _id(RED, 11),
		_id(BLACK, 4), _id(BLACK, 5), _id(BLACK, 6),
		_id(YELLOW, 12), _id(RED, 7),
	])
	var ai := OkeyAI.new(1, OkeyAI.Difficulty.NORMAL, 5)
	var choice: int = ai.decide_discard(engine)
	assert_ne(choice, _id(BLACK, 1), "Okey atilmamali")
	assert_true(engine.can_discard(1, choice), "Secilen tas kurallara uygun olmali")

func test_ai_discards_the_most_useless_tile() -> void:
	var engine := _make_engine()
	_seat_one_with_hand(engine, [
		_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7),      # tam per
		_id(YELLOW, 2), _id(YELLOW, 3), _id(YELLOW, 4), # tam per
		_id(RED, 9), _id(RED, 10), _id(RED, 11),        # tam per
		_id(BLACK, 4), _id(BLACK, 5),                   # ikili
		_id(RED, 2), _id(RED, 3),                       # ikili
		_id(YELLOW, 12),                                # bosta
		_id(BLUE, 1),                                   # bosta
	])
	var ai := OkeyAI.new(1, OkeyAI.Difficulty.NORMAL, 5)
	var choice: int = ai.decide_discard(engine)
	var loose_tiles: Array = [_id(YELLOW, 12), _id(BLUE, 1)]
	assert_true(loose_tiles.has(choice), "Bosta kalan taslardan biri atilmali")

func test_ai_respects_restricted_discard() -> void:
	var engine := _make_engine()
	engine.start_round(9090, 0)
	var thrown: int = engine.players[0].hand[0]
	engine.discard(0, thrown)
	engine.draw(1, OkeyGameEngine.DrawSource.DISCARD)
	var ai := OkeyAI.new(1, OkeyAI.Difficulty.NORMAL, 5)
	var choice: int = ai.decide_discard(engine)
	assert_ne(choice, thrown, "Yerden alinan tas geri atilmamali")
	assert_true(engine.can_discard(1, choice), "Secim kurallara uygun olmali")

func test_hard_ai_avoids_feeding_next_player() -> void:
	var engine := _make_engine()
	var ai := OkeyAI.new(1, OkeyAI.Difficulty.HARD, 5)
	# 2. oyuncu (bizim sagimiz) Kirmizi 7 aldi -> Kirmizi 6/8 tehlikeli olur.
	ai.note_pickup(2, _id(RED, 7), engine)
	assert_gt(float(ai._danger.get(RED * 100 + 6, 0)), 0.0, "Komsu taslar tehlikeli isaretlenmeli")
	assert_gt(float(ai._danger.get(BLUE * 100 + 7, 0)), 0.0, "Ayni sayidan renkler tehlikeli isaretlenmeli")
	ai.reset_memory()
	assert_eq(ai._danger.size(), 0, "Hafiza temizlenebilmeli")

# --- Tam oyun simulasyonu --------------------------------------------------

func test_four_ai_players_complete_rounds() -> void:
	var completed: int = 0
	var illegal_moves: int = 0
	for round_index in range(3):
		var engine := OkeyGameEngine.new()
		var list: Array = []
		for seat in range(4):
			list.append(OkeyPlayer.new(seat, "YZ %d" % (seat + 1), true))
		engine.configure(list)
		engine.start_round(1000 + round_index * 37, 0)
		var brains: Array = []
		for seat in range(4):
			brains.append(OkeyAI.new(seat, OkeyAI.Difficulty.NORMAL, 100 + seat))

		var guard: int = 0
		while engine.is_round_active() and guard < 300:
			guard += 1
			var seat: int = engine.current_seat
			var brain: OkeyAI = brains[seat]
			if engine.phase == OkeyGameEngine.Phase.DRAW:
				var source: int = brain.decide_draw(engine)
				var drew: Dictionary = engine.draw(seat, source)
				if not drew.ok:
					illegal_moves += 1
					break
				if source == OkeyGameEngine.DrawSource.DISCARD:
					for other in brains:
						other.note_pickup(seat, int(drew.tile), engine)
			else:
				var tile_id: int = brain.decide_discard(engine)
				var thrown: Dictionary = engine.discard(seat, tile_id)
				if not thrown.ok:
					illegal_moves += 1
					break
		if engine.phase == OkeyGameEngine.Phase.ROUND_OVER:
			completed += 1
	assert_eq(illegal_moves, 0, "Yapay zeka kural disi hamle yapmamali")
	assert_ge(float(completed), 1.0, "En az bir el sonuclanmali")

func test_ai_beats_random_player() -> void:
	# Yapay zekanin el degeri, rastgele oynayan bir oyuncudan yuksek olmali.
	var rng := RandomNumberGenerator.new()
	rng.seed = 555
	var ai_total: int = 0
	var random_total: int = 0
	for trial in range(4):
		var engine := OkeyGameEngine.new()
		var list: Array = []
		for seat in range(4):
			list.append(OkeyPlayer.new(seat, "P%d" % seat, true))
		engine.configure(list)
		engine.start_round(4000 + trial * 11, 0)
		var brain := OkeyAI.new(1, OkeyAI.Difficulty.NORMAL, 7 + trial)
		var guard: int = 0
		while engine.is_round_active() and guard < 120:
			guard += 1
			var seat: int = engine.current_seat
			if engine.phase == OkeyGameEngine.Phase.DRAW:
				# 1. oyuncu yapay zeka, digerleri rastgele
				var source: int = brain.decide_draw(engine) if seat == 1 else OkeyGameEngine.DrawSource.STACK
				if not engine.draw(seat, source).ok:
					break
			else:
				var tile_id: int = OkeyTile.INVALID_ID
				if seat == 1:
					tile_id = brain.decide_discard(engine)
				else:
					var hand: Array = engine.players[seat].hand
					tile_id = int(hand[rng.randi_range(0, hand.size() - 1)])
					var attempts: int = 0
					while not engine.can_discard(seat, tile_id) and attempts < 20:
						tile_id = int(hand[rng.randi_range(0, hand.size() - 1)])
						attempts += 1
				if not engine.discard(seat, tile_id).ok:
					break
		ai_total += HandEvaluator.score_of(engine.players[1].hand, engine.rules)
		random_total += HandEvaluator.score_of(engine.players[3].hand, engine.rules)
	assert_gt(float(ai_total), float(random_total), "Yapay zeka rastgele oyuncudan iyi olmali")
