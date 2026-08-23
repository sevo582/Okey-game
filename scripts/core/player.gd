## Bir oyuncunun durumu (insan ya da yapay zeka).
##
## Oyun motoru bu nesneleri tutar; arayuz ve ag katmani bunlari okur.
class_name OkeyPlayer
extends RefCounted

var seat: int = 0                 ## Masadaki koltuk numarasi (0..3)
var display_name: String = ""     ## Ekranda gorunen ad
var is_ai: bool = false           ## Yapay zeka mi?
var ai_difficulty: int = 1        ## 0 = kolay, 1 = normal, 2 = zor
var is_local: bool = false        ## Bu cihazdaki insan oyuncu mu?
var connected: bool = true        ## Cevrim ici oyunda baglantisi acik mi?
var peer_token: String = ""       ## Cevrim ici oturum kimligi (yeniden baglanma)
var hand: Array[int] = []         ## Elindeki tas kimlikleri
var score: int = 0                ## Mac puani
var finished_rounds: int = 0      ## Kazandigi el sayisi

func _init(player_seat: int = 0, name_text: String = "", ai: bool = false) -> void:
	seat = player_seat
	display_name = name_text
	is_ai = ai

func hand_size() -> int:
	return hand.size()

func has_tile(tile_id: int) -> bool:
	return hand.has(tile_id)

## Eldeki tasi cikarir; yoksa false doner.
func remove_tile(tile_id: int) -> bool:
	var index: int = hand.find(tile_id)
	if index < 0:
		return false
	hand.remove_at(index)
	return true

func add_tile(tile_id: int) -> void:
	hand.append(tile_id)

## Elini varsayilan duzene gore siralar (renk, sonra sayi).
func sort_hand() -> void:
	hand.sort_custom(OkeyTile.compare_ids)

## Ag uzerinden gonderilecek acik bilgiler (el icerigi gizlidir).
func to_public_dict() -> Dictionary:
	return {
		"seat": seat,
		"name": display_name,
		"ai": is_ai,
		"connected": connected,
		"tiles": hand.size(),
		"score": score,
		"wins": finished_rounds,
	}

func apply_public_dict(data: Dictionary) -> void:
	seat = int(data.get("seat", seat))
	display_name = String(data.get("name", display_name))
	is_ai = bool(data.get("ai", is_ai))
	connected = bool(data.get("connected", connected))
	score = int(data.get("score", score))
	finished_rounds = int(data.get("wins", finished_rounds))
