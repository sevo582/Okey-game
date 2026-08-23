## Okey oyununun kural motoru — tum oyun akisinin tek yetkili kaynagi.
##
## Motor arayuzden ve agdan tamamen bagimsizdir: sadece kurallari uygular ve
## olan biteni sinyallerle duyurur. Bu sayede ayni motor
##   * tek oyunculu oyunda dogrudan,
##   * cevrim ici oyunda ise oda sahibinin (host) cihazinda otorite olarak
## kullanilabilir.
##
## TUR AKISI
## ---------
##   1. `start_round()` desteyi karistirir, gostergeyi acar ve taslari dagitir.
##      Basi ceken oyuncu 15, digerleri 14 tas alir.
##   2. Sirasi gelen oyuncu once TAS CEKER:
##        - ortadaki desteden, ya da
##        - solundaki oyuncunun attigi son tasi alarak.
##      (Basi ceken oyuncunun ilk turunda cekme adimi yoktur; 15 tasi vardir.)
##   3. Ardindan bir tas ATAR. Attiktan sonra elinde 14 tas kalir; bu 14 tas
##      gecerli perlere bolunuyorsa oyuncu eli kazanir.
##   4. Deste biterse el berabere biter.
class_name OkeyGameEngine
extends RefCounted

## Oyunun icinde bulundugu asama.
enum Phase {
	IDLE,        ## El baslamadi
	DRAW,        ## Sirasi gelen oyuncu tas cekmeli
	DISCARD,     ## Sirasi gelen oyuncu tas atmali
	ROUND_OVER,  ## El bitti (kazanan ya da berabere)
	MATCH_OVER,  ## Hedef puana ulasildi
}

## Tas cekme kaynaklari.
enum DrawSource { STACK, DISCARD }

signal round_started(indicator_id: int)
signal turn_started(seat: int, phase: int)
signal tile_drawn(seat: int, tile_id: int, source: int)
signal tile_discarded(seat: int, tile_id: int)
signal round_ended(result: Dictionary)
signal match_ended(winner_seat: int)
signal state_changed()

## Oyuncular (koltuk sirasina gore, 4 adet).
var players: Array[OkeyPlayer] = []
## Kural yardimcisi (gosterge/okey bilgisi).
var rules: OkeyRules = OkeyRules.new()
## Ortadaki deste.
var deck: OkeyDeck = OkeyDeck.new()
## Her oyuncunun onundeki atilan tas yigini. discards[p] yiginini p+1 alabilir.
var discards: Array = [[], [], [], []]

var phase: int = Phase.IDLE
var current_seat: int = 0
var dealer_seat: int = 0        ## 15 tas alan, eli baslatan oyuncu
var round_number: int = 0
var target_score: int = OkeyRules.DEFAULT_TARGET_SCORE
var last_round_result: Dictionary = {}

## Bir onceki hamlede yerden alinan tas (ayni turda geri atilamaz).
var _restricted_discard: int = OkeyTile.INVALID_ID
## Yerden alinan tasin ayni tur atilmasini yasaklayan kural acik mi?
var forbid_immediate_return: bool = true

# ---------------------------------------------------------------------------
# Kurulum
# ---------------------------------------------------------------------------

## Oyuncu listesini ayarlar. Tam 4 oyuncu beklenir.
func configure(player_list: Array, match_target: int = OkeyRules.DEFAULT_TARGET_SCORE) -> void:
	players.clear()
	for i in range(player_list.size()):
		var player: OkeyPlayer = player_list[i]
		player.seat = i
		players.append(player)
	target_score = match_target
	phase = Phase.IDLE
	round_number = 0

## Yeni bir el baslatir.
## `deck_seed` 0 disinda verilirse dagitim tekrar uretilebilir olur.
func start_round(deck_seed: int = 0, starting_dealer: int = -1) -> void:
	assert(players.size() == OkeyRules.PLAYER_COUNT, "Okey 4 oyuncu ile oynanir")
	round_number += 1
	if starting_dealer >= 0:
		dealer_seat = starting_dealer
	elif round_number > 1:
		dealer_seat = next_seat(dealer_seat)

	deck = OkeyDeck.new(deck_seed)
	deck.reset()
	deck.shuffle()

	var indicator: int = deck.pick_indicator()
	rules = OkeyRules.new()
	rules.set_indicator(indicator)

	discards = [[], [], [], []]
	_restricted_discard = OkeyTile.INVALID_ID
	last_round_result = {}

	var hands: Array = deck.deal(dealer_seat)
	for seat in range(players.size()):
		players[seat].hand.assign(hands[seat])
		players[seat].sort_hand()

	current_seat = dealer_seat
	# Basi ceken oyuncunun elinde 15 tas var; dogrudan atmakla baslar.
	phase = Phase.DISCARD
	round_started.emit(indicator)
	turn_started.emit(current_seat, phase)
	state_changed.emit()

# ---------------------------------------------------------------------------
# Sira yardimcilari
# ---------------------------------------------------------------------------

## Sira yonu: 0 -> 1 -> 2 -> 3 -> 0
func next_seat(seat: int) -> int:
	return (seat + 1) % OkeyRules.PLAYER_COUNT

## Bir oyuncunun tas alabilecegi (solundaki) oyuncunun koltugu.
func left_seat_of(seat: int) -> int:
	return (seat + OkeyRules.PLAYER_COUNT - 1) % OkeyRules.PLAYER_COUNT

## Solundaki oyuncunun attigi son tas (yoksa -1).
func top_of_left_discard(seat: int) -> int:
	var pile: Array = discards[left_seat_of(seat)]
	if pile.is_empty():
		return OkeyTile.INVALID_ID
	return int(pile[-1])

func current_player() -> OkeyPlayer:
	if current_seat < 0 or current_seat >= players.size():
		return null
	return players[current_seat]

func is_round_active() -> bool:
	return phase == Phase.DRAW or phase == Phase.DISCARD

# ---------------------------------------------------------------------------
# Hamleler
# ---------------------------------------------------------------------------

## Oyuncu su anda tas cekebilir mi?
func can_draw(seat: int, source: int) -> bool:
	if phase != Phase.DRAW or seat != current_seat:
		return false
	if source == DrawSource.STACK:
		return not deck.is_empty()
	return top_of_left_discard(seat) != OkeyTile.INVALID_ID

## Ortadaki desteden ya da soldaki yigindan tas ceker.
## Donen sozluk: {ok: bool, tile: int, error: String}
func draw(seat: int, source: int) -> Dictionary:
	if phase != Phase.DRAW:
		return _error("Su anda tas cekilemez.")
	if seat != current_seat:
		return _error("Sira sizde degil.")

	var tile_id: int = OkeyTile.INVALID_ID
	if source == DrawSource.STACK:
		if deck.is_empty():
			_finish_round_as_draw()
			return _error("Destede tas kalmadi.")
		tile_id = deck.draw_top()
		_restricted_discard = OkeyTile.INVALID_ID
	else:
		var pile: Array = discards[left_seat_of(seat)]
		if pile.is_empty():
			return _error("Solunuzda alinacak tas yok.")
		tile_id = int(pile.pop_back())
		# Yerden alinan tas ayni turda geri atilamaz.
		_restricted_discard = tile_id if forbid_immediate_return else OkeyTile.INVALID_ID

	players[seat].add_tile(tile_id)
	phase = Phase.DISCARD
	tile_drawn.emit(seat, tile_id, source)
	state_changed.emit()
	return {"ok": true, "tile": tile_id, "source": source, "error": ""}

## Oyuncu bu tasi atabilir mi?
func can_discard(seat: int, tile_id: int) -> bool:
	if phase != Phase.DISCARD or seat != current_seat:
		return false
	if not players[seat].has_tile(tile_id):
		return false
	if forbid_immediate_return and tile_id == _restricted_discard:
		return false
	return true

## Tas atar. Atistan sonra el bitmisse sonuc bilgisi doner.
## Donen sozluk: {ok, tile, finished, kind, score, winner, error}
func discard(seat: int, tile_id: int) -> Dictionary:
	if phase != Phase.DISCARD:
		return _error("Su anda tas atilamaz.")
	if seat != current_seat:
		return _error("Sira sizde degil.")
	if not players[seat].has_tile(tile_id):
		return _error("Bu tas elinizde yok.")
	if forbid_immediate_return and tile_id == _restricted_discard:
		return _error("Yerden aldiginiz tasi ayni turda atamazsiniz.")

	players[seat].remove_tile(tile_id)
	discards[seat].append(tile_id)
	_restricted_discard = OkeyTile.INVALID_ID
	tile_discarded.emit(seat, tile_id)

	# Atistan sonra elde 14 tas kaldiysa bitis kontrolu yapilir.
	var analysis: Dictionary = HandValidator.analyze_hand(players[seat].hand, rules)
	if analysis.ok:
		_finish_round_with_winner(seat, tile_id, analysis)
		return {
			"ok": true, "tile": tile_id, "finished": true,
			"kind": analysis.kind, "winner": seat, "error": "",
			"score": last_round_result.get("score", 0),
		}

	# Sira sonraki oyuncuya gecer.
	current_seat = next_seat(seat)
	if deck.is_empty() and top_of_left_discard(current_seat) == OkeyTile.INVALID_ID:
		_finish_round_as_draw()
		return {"ok": true, "tile": tile_id, "finished": true, "kind": "berabere", "error": ""}

	phase = Phase.DRAW
	turn_started.emit(current_seat, phase)
	state_changed.emit()
	return {"ok": true, "tile": tile_id, "finished": false, "kind": "", "error": ""}

## Ag katmani icin tek giris noktasi: sozluk halindeki hamleyi uygular.
func apply_action(seat: int, action: Dictionary) -> Dictionary:
	match String(action.get("type", "")):
		"draw":
			var source: int = DrawSource.DISCARD if String(action.get("source", "stack")) == "discard" else DrawSource.STACK
			return draw(seat, source)
		"discard":
			return discard(seat, int(action.get("tile", OkeyTile.INVALID_ID)))
		_:
			return _error("Bilinmeyen hamle.")

# ---------------------------------------------------------------------------
# El sonu
# ---------------------------------------------------------------------------

func _finish_round_with_winner(seat: int, discarded_tile: int, analysis: Dictionary) -> void:
	var with_okey: bool = rules.is_okey(discarded_tile)
	var is_pairs: bool = analysis.kind == "cift"
	var points: int = OkeyRules.score_for_finish(is_pairs, with_okey)
	players[seat].score += points
	players[seat].finished_rounds += 1

	var meld_dicts: Array = []
	for meld in analysis.melds:
		meld_dicts.append(meld.to_dict())

	last_round_result = {
		"winner": seat,
		"kind": analysis.kind,
		"with_okey": with_okey,
		"score": points,
		"melds": meld_dicts,
		"hand": players[seat].hand.duplicate(),
		"draw": false,
	}
	phase = Phase.ROUND_OVER
	round_ended.emit(last_round_result)
	state_changed.emit()

	if players[seat].score >= target_score:
		phase = Phase.MATCH_OVER
		match_ended.emit(seat)

func _finish_round_as_draw() -> void:
	last_round_result = {
		"winner": -1, "kind": "berabere", "with_okey": false,
		"score": 0, "melds": [], "hand": [], "draw": true,
	}
	phase = Phase.ROUND_OVER
	round_ended.emit(last_round_result)
	state_changed.emit()

func _error(message: String) -> Dictionary:
	return {"ok": false, "tile": OkeyTile.INVALID_ID, "finished": false, "error": message}

# ---------------------------------------------------------------------------
# Durum aktarimi (arayuz ve ag icin)
# ---------------------------------------------------------------------------

## Herkesin gorebilecegi durum.
func get_public_state() -> Dictionary:
	var public_players: Array = []
	for player in players:
		public_players.append(player.to_public_dict())
	var piles: Array = []
	for pile in discards:
		piles.append(pile.duplicate())
	return {
		"phase": phase,
		"current": current_seat,
		"dealer": dealer_seat,
		"round": round_number,
		"indicator": rules.indicator_id,
		"stack": deck.size(),
		"discards": piles,
		"players": public_players,
		"target": target_score,
		"restricted": _restricted_discard,
		"result": last_round_result,
	}

## Yalnizca ilgili oyuncuya gonderilen gizli bilgi.
func get_private_state(seat: int) -> Dictionary:
	if seat < 0 or seat >= players.size():
		return {"hand": []}
	return {"seat": seat, "hand": players[seat].hand.duplicate()}
