## Yapay zeka oyuncu — tas cekme ve atma kararlarini verir.
##
## Karar mekanizmasi tamamen `HandEvaluator` puanlamasina dayanir:
##   * CEKME  : Soldaki oyuncunun attigi tas elimin puanini yeterince
##              artiriyorsa yerden alinir, aksi halde desteden cekilir.
##   * ATMA   : Once bitirici bir atis var mi bakilir. Yoksa her tas tek tek
##              cikarilip kalan elin puani hesaplanir; en yuksek puani birakan
##              tas atilir. Okey (joker) ozel olarak korunur.
##
## ZORLUK SEVIYELERI
##   KOLAY  : Yalnizca cok bariz firsatlari degerlendirir, bazen rastgele oynar.
##   NORMAL : Puanlamaya birebir uyar.
##   ZOR    : Puanlamaya uyar + sagindaki oyuncuyu besleyecek taslari atmaktan
##            kacinir (rakibin yerden aldigi taslari hatirlar).
class_name OkeyAI
extends RefCounted

enum Difficulty { EASY, NORMAL, HARD }

## Yerden tas almak icin gereken en az puan kazanci (zorluga gore).
const TAKE_THRESHOLD: Dictionary = {
	Difficulty.EASY: 20,    # sadece per tamamlayan taslari alir
	Difficulty.NORMAL: 8,   # guclu ikili olusturan taslari da alir
	Difficulty.HARD: 6,     # bosluklu ikilileri bile degerlendirir
}

## Okeyi atmamak icin uygulanan ceza.
const OKEY_DISCARD_PENALTY: int = 60
## Sahte okeyi (gosterge degerindeki tasi) korumak icin kucuk ceza.
const FAKE_JOKER_PENALTY: int = 6
## Rakibi besleyecek tas icin uygulanan ceza carpani (yalnizca ZOR seviye).
const DANGER_PENALTY: int = 4

var seat: int = 0
var difficulty: int = Difficulty.NORMAL
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Sagimizdaki (bizden tas alan) oyuncunun istedigi tahmin edilen tas yuzleri.
## anahtar: MeldFinder.face_key(...), deger: tehlike agirligi
var _danger: Dictionary = {}

func _init(ai_seat: int = 0, level: int = Difficulty.NORMAL, random_seed: int = 0) -> void:
	seat = ai_seat
	difficulty = level
	if random_seed == 0:
		rng.randomize()
	else:
		rng.seed = random_seed

## Yeni el basladiginda hafizayi temizler.
func reset_memory() -> void:
	_danger.clear()

## Bir oyuncu yerden tas aldiginda cagrilir.
## Yalnizca bizden tas alan oyuncunun (sagimizdaki) tercihleri onemlidir.
func note_pickup(taker_seat: int, tile_id: int, engine: OkeyGameEngine) -> void:
	if engine == null or taker_seat != engine.next_seat(seat):
		return
	if OkeyTile.is_fake_joker_id(tile_id):
		return
	var color: int = OkeyTile.color_of(tile_id)
	var number: int = OkeyTile.number_of(tile_id)
	# Ayni sayidan diger renkler (grup ihtimali)
	for other_color in range(OkeyTile.COLOR_COUNT):
		_add_danger(other_color, number, 2)
	# Komsu sayilar (seri ihtimali)
	for offset in [-2, -1, 1, 2]:
		_add_danger(color, number + offset, 3 if absi(offset) == 1 else 1)

func _add_danger(color: int, number: int, weight: int) -> void:
	if number < OkeyTile.MIN_NUMBER or number > OkeyTile.MAX_NUMBER:
		return
	var key: int = color * 100 + number
	_danger[key] = int(_danger.get(key, 0)) + weight

# ---------------------------------------------------------------------------
# Kararlar
# ---------------------------------------------------------------------------

## Nereden tas cekilecegine karar verir.
## Donen deger: `OkeyGameEngine.DrawSource` degeri.
func decide_draw(engine: OkeyGameEngine) -> int:
	var pile_tile: int = engine.top_of_left_discard(seat)
	if pile_tile == OkeyTile.INVALID_ID:
		return OkeyGameEngine.DrawSource.STACK
	if engine.deck.is_empty():
		return OkeyGameEngine.DrawSource.DISCARD

	var hand: Array = engine.players[seat].hand
	var rules: OkeyRules = engine.rules

	# Tas bizi bitiriyorsa tereddut etmeden aliriz.
	var extended: Array = hand.duplicate()
	extended.append(pile_tile)
	if not HandValidator.winning_discards(extended, rules).is_empty():
		return OkeyGameEngine.DrawSource.DISCARD

	var memo: Dictionary = {}
	var base_score: int = HandEvaluator.fast_score(hand, rules, memo)
	var new_score: int = HandEvaluator.fast_score(extended, rules, memo)
	var gain: int = new_score - base_score

	var threshold: int = int(TAKE_THRESHOLD.get(difficulty, 8))
	if difficulty == Difficulty.EASY and rng.randf() < 0.25:
		# Kolay seviye bazen firsati kacirir.
		return OkeyGameEngine.DrawSource.STACK
	return OkeyGameEngine.DrawSource.DISCARD if gain >= threshold else OkeyGameEngine.DrawSource.STACK

## Hangi tasin atilacagina karar verir. Atilamayacak durumda -1 doner.
func decide_discard(engine: OkeyGameEngine) -> int:
	var player: OkeyPlayer = engine.players[seat]
	var hand: Array = player.hand
	var rules: OkeyRules = engine.rules
	if hand.is_empty():
		return OkeyTile.INVALID_ID

	# 1) Bitirici bir atis var mi? Okey atarak bitirmek puani ikiye katlar.
	var wins: Array = HandValidator.winning_discards(hand, rules)
	var best_win: int = OkeyTile.INVALID_ID
	for win in wins:
		var tile_id: int = int(win.tile)
		if not engine.can_discard(seat, tile_id):
			continue
		if best_win == OkeyTile.INVALID_ID or rules.is_okey(tile_id):
			best_win = tile_id
	if best_win != OkeyTile.INVALID_ID:
		return best_win

	# 2) Her tasi tek tek cikarip kalan elin degerini olc.
	var memo: Dictionary = {}
	var scored: Array = []
	var evaluated_faces: Dictionary = {}
	for raw_id in hand:
		var tile_id: int = int(raw_id)
		if not engine.can_discard(seat, tile_id):
			continue  # yerden alinan tas ayni turda atilamaz
		var face: int = MeldFinder.face_key(tile_id)
		if evaluated_faces.has(face):
			continue
		evaluated_faces[face] = true

		var trial: Array = hand.duplicate()
		trial.remove_at(trial.find(tile_id))
		var score: int = HandEvaluator.fast_score(trial, rules, memo)
		score -= _discard_penalty(tile_id, rules)
		scored.append({"tile": tile_id, "score": score})

	if scored.is_empty():
		# Tum taslar kisitliysa (teorik olarak imkansiz) ilk atilabilir tasi at.
		for raw_id in hand:
			if engine.can_discard(seat, int(raw_id)):
				return int(raw_id)
		return int(hand[0])

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.score) > int(b.score))
	return _pick_by_difficulty(scored)

## Bir tasi atmanin ek maliyeti (okey korunur, rakip beslenmez).
func _discard_penalty(tile_id: int, rules: OkeyRules) -> int:
	var penalty: int = 0
	if rules.is_okey(tile_id):
		penalty += OKEY_DISCARD_PENALTY
	if OkeyTile.is_fake_joker_id(tile_id):
		penalty += FAKE_JOKER_PENALTY
	if difficulty == Difficulty.HARD:
		var face: int = MeldFinder.face_key(tile_id)
		penalty += int(_danger.get(face, 0)) * DANGER_PENALTY
	return penalty

## Zorluk seviyesine gore siralanmis adaylardan birini secer.
func _pick_by_difficulty(scored: Array) -> int:
	match difficulty:
		Difficulty.EASY:
			# Ilk 3 aday arasindan rastgele: bazen hatali oynar.
			var limit: int = mini(3, scored.size())
			return int(scored[rng.randi_range(0, limit - 1)].tile)
		Difficulty.HARD:
			return int(scored[0].tile)
		_:
			# Normal: en iyiyi oynar, esitlikte rastgele secer.
			var best_score: int = int(scored[0].score)
			var ties: Array = []
			for entry in scored:
				if int(entry.score) == best_score:
					ties.append(int(entry.tile))
			return int(ties[rng.randi_range(0, ties.size() - 1)])

## Yapay zekanin "dusunme suresi" (saniye) — arayuzde dogal bir ritim saglar.
func thinking_time() -> float:
	match difficulty:
		Difficulty.EASY:
			return rng.randf_range(0.5, 0.9)
		Difficulty.HARD:
			return rng.randf_range(0.7, 1.3)
		_:
			return rng.randf_range(0.6, 1.1)
