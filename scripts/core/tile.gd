## Okey tasinin veri modeli.
##
## Bir Okey destesi 106 tastan olusur:
##   * 4 renk x 13 sayi x 2 kopya = 104 numarali tas
##   * 2 adet sahte okey (joker sembollu tas)
##
## Her fiziksel tasin 0..105 arasinda benzersiz bir kimligi (`id`) vardir.
## Kimlik -> ozellik donusumu tamamen matematikseldir, boylece ag uzerinden
## sadece tam sayi gondererek tas paylasabiliriz.
##
##   id 0..103   -> numarali taslar
##                  kopya  = id / 52          (0 veya 1)
##                  renk   = (id % 52) / 13   (0..3)
##                  sayi   = (id % 13) + 1    (1..13)
##   id 104,105  -> sahte okeyler
class_name OkeyTile
extends RefCounted

## Taslarin renkleri. `Color` motorun yerlesik tipiyle cakistigi icin
## bilerek `TileColor` adi kullanildi.
enum TileColor { YELLOW = 0, BLUE = 1, BLACK = 2, RED = 3 }

const COLOR_COUNT: int = 4
const MIN_NUMBER: int = 1
const MAX_NUMBER: int = 13
const COPIES_PER_TILE: int = 2
const NUMBERED_COUNT: int = COLOR_COUNT * MAX_NUMBER * COPIES_PER_TILE  # 104
const FAKE_JOKER_COUNT: int = 2
const TOTAL_COUNT: int = NUMBERED_COUNT + FAKE_JOKER_COUNT              # 106
const INVALID_ID: int = -1

## Arayuzde kullanilan renk adlari (Turkce).
const COLOR_NAMES: Array[String] = ["Sari", "Mavi", "Siyah", "Kirmizi"]

## Her rengin arayuzdeki temsili (taslarin uzerine basilan rakam rengi).
const COLOR_VALUES: Array[Color] = [
	Color("#e0a020"), # Sari
	Color("#2f6fd0"), # Mavi
	Color("#2b2b2b"), # Siyah
	Color("#d33a3a"), # Kirmizi
]

var id: int = INVALID_ID          ## 0..105 arasi benzersiz fiziksel tas kimligi
var color: int = 0                ## TileColor degeri (sahte okeyde anlamsizdir)
var number: int = 0               ## 1..13 (sahte okeyde 0)
var is_fake_joker: bool = false   ## Sahte okey mi?

func _init(tile_id: int = INVALID_ID) -> void:
	set_id(tile_id)

## Kimlikten tum ozellikleri turetir.
func set_id(tile_id: int) -> void:
	id = tile_id
	is_fake_joker = is_fake_joker_id(tile_id)
	if is_fake_joker or tile_id < 0:
		color = 0
		number = 0
	else:
		color = color_of(tile_id)
		number = number_of(tile_id)

# ---------------------------------------------------------------------------
# Statik yardimcilar — tas nesnesi olusturmadan kimlik uzerinde calisirlar.
# ---------------------------------------------------------------------------

static func is_fake_joker_id(tile_id: int) -> bool:
	return tile_id >= NUMBERED_COUNT and tile_id < TOTAL_COUNT

static func is_valid_id(tile_id: int) -> bool:
	return tile_id >= 0 and tile_id < TOTAL_COUNT

static func color_of(tile_id: int) -> int:
	if not is_valid_id(tile_id) or is_fake_joker_id(tile_id):
		return -1
	return int((tile_id % 52) / 13)

static func number_of(tile_id: int) -> int:
	if not is_valid_id(tile_id) or is_fake_joker_id(tile_id):
		return 0
	return (tile_id % 13) + 1

static func copy_of(tile_id: int) -> int:
	if not is_valid_id(tile_id) or is_fake_joker_id(tile_id):
		return 0
	return int(tile_id / 52)

## Renk + sayi + kopya bilgisinden kimlik uretir.
static func make_id(tile_color: int, tile_number: int, copy_index: int = 0) -> int:
	if tile_color < 0 or tile_color >= COLOR_COUNT:
		return INVALID_ID
	if tile_number < MIN_NUMBER or tile_number > MAX_NUMBER:
		return INVALID_ID
	return copy_index * 52 + tile_color * 13 + (tile_number - 1)

## Iki tas kimligi ayni yuze mi sahip? (kopya farki onemsenmez)
static func same_face(a: int, b: int) -> bool:
	if is_fake_joker_id(a) and is_fake_joker_id(b):
		return true
	if is_fake_joker_id(a) != is_fake_joker_id(b):
		return false
	return color_of(a) == color_of(b) and number_of(a) == number_of(b)

## Hata ayiklama / gunluk icin okunabilir metin: "Mavi 7", "Sahte Okey".
static func id_to_string(tile_id: int) -> String:
	if tile_id == INVALID_ID:
		return "-"
	if is_fake_joker_id(tile_id):
		return "Sahte Okey"
	if not is_valid_id(tile_id):
		return "Gecersiz(%d)" % tile_id
	return "%s %d" % [COLOR_NAMES[color_of(tile_id)], number_of(tile_id)]

## Bir kimlik dizisini okunabilir metne cevirir (testler ve gunluk icin).
static func ids_to_string(ids: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for tile_id in ids:
		parts.append(id_to_string(int(tile_id)))
	return "[" + ", ".join(parts) + "]"

## Elde siralama icin varsayilan anahtar: once renk, sonra sayi.
static func sort_key(tile_id: int) -> int:
	if is_fake_joker_id(tile_id):
		return 9999
	return color_of(tile_id) * 100 + number_of(tile_id)

## `Array.sort_custom` ile kullanilmak uzere karsilastirici.
static func compare_ids(a: int, b: int) -> bool:
	return sort_key(a) < sort_key(b)
