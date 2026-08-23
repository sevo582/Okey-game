## Okey kurallarinin merkezi: gosterge/okey belirleme, taslarin "etkin" degeri
## ve puanlama sabitleri.
##
## Klasik kurallar:
##   * Destenin ustunden bir tas "gosterge" olarak acilir.
##   * Okey, gostergenin bir fazlasidir; ayni renkte olmak zorundadir.
##     13 acilirsa okey ayni rengin 1'idir.
##   * Okey taslari joker gibi davranir (istenen her tasin yerine gecer).
##   * 2 adet "sahte okey" tasi ise gostergenin kendisini temsil eder,
##     joker DEGILDIR.
##   * Gosterge olarak sahte okey acilamaz; acilirsa deste tekrar karistirilir.
class_name OkeyRules
extends RefCounted

## --- Puanlama sabitleri ---------------------------------------------------
const SCORE_NORMAL: int = 1            ## Normal (per ile) bitis
const SCORE_PAIRS: int = 2             ## Cift (7 cift) ile bitis
const OKEY_FINISH_MULTIPLIER: int = 2  ## Okey tasini atarak bitirme carpani
const DEFAULT_TARGET_SCORE: int = 5    ## Maci kazanmak icin gereken puan

## --- Dagitim sabitleri ----------------------------------------------------
const PLAYER_COUNT: int = 4
const HAND_SIZE: int = 14              ## Normal oyuncunun tas sayisi
const DEALER_HAND_SIZE: int = 15       ## Basi ceken oyuncunun tas sayisi
const MIN_MELD_SIZE: int = 3           ## Bir perdeki en az tas sayisi
const MAX_MELD_SIZE: int = 5           ## Arama icin ust sinir (bkz. HandValidator)
const PAIRS_IN_HAND: int = 7           ## Cift el icin gereken cift sayisi

## Gosterge tasinin kimligi (-1 ise henuz belirlenmedi).
var indicator_id: int = OkeyTile.INVALID_ID
## Okey tasinin rengi ve sayisi (gostergeden turetilir).
var okey_color: int = -1
var okey_number: int = 0

func _init(indicator: int = OkeyTile.INVALID_ID) -> void:
	if indicator != OkeyTile.INVALID_ID:
		set_indicator(indicator)

## Gostergeyi belirler ve okey degerini hesaplar.
## Sahte okey gosterge olamaz; bu durumda `false` doner.
func set_indicator(tile_id: int) -> bool:
	if not OkeyTile.is_valid_id(tile_id) or OkeyTile.is_fake_joker_id(tile_id):
		return false
	indicator_id = tile_id
	okey_color = OkeyTile.color_of(tile_id)
	okey_number = next_number(OkeyTile.number_of(tile_id))
	return true

## Gostergenin bir fazlasi; 13'ten sonra 1'e doner.
static func next_number(value: int) -> int:
	if value >= OkeyTile.MAX_NUMBER:
		return OkeyTile.MIN_NUMBER
	return value + 1

## Verilen tas joker (okey) mi?
## Sahte okeyler joker degildir; onlar gostergenin degerini tasir.
func is_okey(tile_id: int) -> bool:
	if not OkeyTile.is_valid_id(tile_id) or OkeyTile.is_fake_joker_id(tile_id):
		return false
	if okey_color < 0:
		return false
	return OkeyTile.color_of(tile_id) == okey_color and OkeyTile.number_of(tile_id) == okey_number

## Tasin per hesaplarinda kullanilan etkin rengi.
## Sahte okey -> gostergenin rengi.
func effective_color(tile_id: int) -> int:
	if OkeyTile.is_fake_joker_id(tile_id):
		return OkeyTile.color_of(indicator_id)
	return OkeyTile.color_of(tile_id)

## Tasin per hesaplarinda kullanilan etkin sayisi.
## Sahte okey -> gostergenin sayisi.
func effective_number(tile_id: int) -> int:
	if OkeyTile.is_fake_joker_id(tile_id):
		return OkeyTile.number_of(indicator_id)
	return OkeyTile.number_of(tile_id)

## Okey tasinin (jokerin) ornek bir kimligi — arayuzde gostermek icin.
func okey_example_id() -> int:
	if okey_color < 0:
		return OkeyTile.INVALID_ID
	return OkeyTile.make_id(okey_color, okey_number, 0)

## Tasin arayuzde nasil gorunecegini anlatan kisa metin.
func describe_tile(tile_id: int) -> String:
	if OkeyTile.is_fake_joker_id(tile_id):
		return "Sahte Okey (%s)" % OkeyTile.id_to_string(indicator_id)
	if is_okey(tile_id):
		return "%s — OKEY" % OkeyTile.id_to_string(tile_id)
	return OkeyTile.id_to_string(tile_id)

## Bitis turune gore kazanilan puani hesaplar.
## `with_okey` -> oyuncu okey tasini atarak bittiyse puan ikiye katlanir.
static func score_for_finish(is_pairs: bool, with_okey: bool) -> int:
	var base: int = SCORE_PAIRS if is_pairs else SCORE_NORMAL
	return base * (OKEY_FINISH_MULTIPLIER if with_okey else 1)

## Ag uzerinden gonderim icin.
func to_dict() -> Dictionary:
	return {"indicator": indicator_id}

func from_dict(data: Dictionary) -> void:
	set_indicator(int(data.get("indicator", OkeyTile.INVALID_ID)))
