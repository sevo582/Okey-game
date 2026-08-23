## Oyun oturumu icin ortak arayuz.
##
## Arayuz (GameTable) yalnizca bu sinifin sinyallerini ve metodlarini bilir;
## oyunun yerel mi (yapay zekaya karsi) yoksa cevrim ici mi oynandigini
## bilmesi gerekmez. Boylece ayni masa ekrani her iki modda da calisir.
##
## Turetilmis siniflar:
##   * LocalSession  — motoru dogrudan calistirir, rakipler yapay zekadir.
##   * OnlineSession — oda sahibinde motor calisir, digerleri durumu izler.
class_name GameSession
extends Node

## Acik oyun durumu degisti (masa, puanlar, tas sayilari).
signal state_updated(state: Dictionary)
## Yerel oyuncunun eli degisti.
signal hand_updated(hand: Array)
## Animasyon tetikleyen olay: {type, seat, tile, source...}
signal game_event(event: Dictionary)
## El bitti.
signal round_over(result: Dictionary)
## Mac bitti.
signal match_over(result: Dictionary)
## Kullaniciya gosterilecek kisa bildirim.
signal notice(message: String, is_error: bool)

## Olay turleri (arayuz animasyonlari bunlara gore oynatilir).
const EVENT_DEAL: String = "deal"
const EVENT_DRAW: String = "draw"
const EVENT_DISCARD: String = "discard"
const EVENT_TURN: String = "turn"
const EVENT_ROUND_START: String = "round_start"
const EVENT_PLAYER_STATUS: String = "player_status"

## Bu cihazdaki oyuncunun koltugu.
var local_seat: int = 0
## En son bilinen acik durum.
var public_state: Dictionary = {}
## Yerel oyuncunun eli.
var hand: Array[int] = []
## Gecerli el icin kural bilgisi (gosterge/okey).
var rules: OkeyRules = OkeyRules.new()

# --- Turetilmis siniflarin doldurdugu arayuz ------------------------------

func start_game() -> void:
	pass

func request_draw(_source: int) -> void:
	pass

func request_discard(_tile_id: int) -> void:
	pass

func request_next_round() -> void:
	pass

## Oturumu kapatir (sahneden cikarken).
func shutdown() -> void:
	pass

# --- Ortak yardimcilar -----------------------------------------------------

func is_my_turn() -> bool:
	return int(public_state.get("current", -1)) == local_seat

func current_phase() -> int:
	return int(public_state.get("phase", OkeyGameEngine.Phase.IDLE))

func waiting_for_draw() -> bool:
	return is_my_turn() and current_phase() == OkeyGameEngine.Phase.DRAW

func waiting_for_discard() -> bool:
	return is_my_turn() and current_phase() == OkeyGameEngine.Phase.DISCARD

## Yerel oyuncunun solundaki (tas alabilecegi) koltuk.
func left_seat() -> int:
	return (local_seat + OkeyRules.PLAYER_COUNT - 1) % OkeyRules.PLAYER_COUNT

## Belirli bir koltugun atilan tas yigini.
func discard_pile(seat: int) -> Array:
	var piles: Array = public_state.get("discards", [])
	if seat < 0 or seat >= piles.size():
		return []
	return piles[seat]

## Yerel oyuncunun alabilecegi tas (yoksa -1).
func available_pile_tile() -> int:
	var pile: Array = discard_pile(left_seat())
	if pile.is_empty():
		return OkeyTile.INVALID_ID
	return int(pile[-1])

## Koltuk bilgisi (ad, puan, tas sayisi).
func player_info(seat: int) -> Dictionary:
	var list: Array = public_state.get("players", [])
	for entry in list:
		if int(entry.get("seat", -1)) == seat:
			return entry
	return {}

## Elin su anki durumunu degerlendirir (arayuzdeki ipucu paneli icin).
func evaluate_hand() -> Dictionary:
	if rules.indicator_id == OkeyTile.INVALID_ID or hand.is_empty():
		return {"score": 0, "melds": [], "partials": [], "loose": [], "wilds": [], "mode": "normal"}
	return HandEvaluator.evaluate(hand, rules)

## Elde bitirici bir atis var mi?
func winning_tiles() -> Array:
	if rules.indicator_id == OkeyTile.INVALID_ID:
		return []
	if hand.size() != OkeyRules.DEALER_HAND_SIZE:
		return []
	var tiles: Array = []
	for win in HandValidator.winning_discards(hand, rules):
		tiles.append(int(win.tile))
	return tiles

## Durum sozlugunu isler ve sinyalleri yayar (turetilmis siniflar cagirir).
func _apply_public_state(state: Dictionary) -> void:
	public_state = state
	var indicator: int = int(state.get("indicator", OkeyTile.INVALID_ID))
	if indicator != rules.indicator_id and indicator != OkeyTile.INVALID_ID:
		rules = OkeyRules.new()
		rules.set_indicator(indicator)
	state_updated.emit(public_state)

func _apply_hand(new_hand: Array) -> void:
	# Oyuncunun elle yaptigi siralamayi mumkun oldugunca koru:
	# yeni gelen taslar sona eklenir, kaybolanlar cikarilir.
	var incoming: Dictionary = {}
	for tile_id in new_hand:
		incoming[int(tile_id)] = true
	var merged: Array[int] = []
	for tile_id in hand:
		if incoming.has(tile_id):
			merged.append(tile_id)
			incoming.erase(tile_id)
	for tile_id in new_hand:
		if incoming.has(int(tile_id)):
			merged.append(int(tile_id))
			incoming.erase(int(tile_id))
	hand = merged
	hand_updated.emit(hand)

## Oyuncunun istaka duzenini gunceller (surukle-birak sonrasi).
func set_hand_order(order: Array) -> void:
	var valid: Array[int] = []
	var owned: Dictionary = {}
	for tile_id in hand:
		owned[tile_id] = true
	for tile_id in order:
		var id_value: int = int(tile_id)
		if owned.has(id_value):
			valid.append(id_value)
			owned.erase(id_value)
	for tile_id in hand:
		if owned.has(tile_id):
			valid.append(tile_id)
	hand = valid
