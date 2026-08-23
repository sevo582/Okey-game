## Bir "per"i (gecerli tas grubunu) temsil eder.
##
## Okey'de iki tur per vardir:
##   * SERI (run)   : Ayni renkten ardisik en az 3 tas. Ornegin Mavi 5-6-7.
##                    1 tasi hem en basta (1-2-3) hem en sonda (12-13-1)
##                    kullanilabilir; 13-1-2 seklinde donen seri gecersizdir.
##   * GRUP (set)   : Ayni sayidan, renkleri farkli 3 veya 4 tas. Ornegin
##                    Sari 7 - Mavi 7 - Siyah 7.
##   * CIFT (pair)  : Sadece "cift el" (7 cift) bitisinde kullanilir.
##
## Okey (joker) taslari eksik taslarin yerine gecebilir; hangi taslarin joker
## olarak kullanildigi `wild_ids` icinde tutulur.
class_name Meld
extends RefCounted

enum Kind { RUN, GROUP, PAIR }

var kind: int = Kind.RUN
## Perdeki fiziksel tas kimlikleri (dizilis sirasina gore).
var tile_ids: Array[int] = []
## Bu perde joker olarak kullanilan taslarin kimlikleri.
var wild_ids: Array[int] = []
## Seriler icin renk, gruplar icin -1.
var color: int = -1
## Seriler icin baslangic sayisi, gruplar icin perdeki ortak sayi.
var number: int = 0

static func create(meld_kind: int, ids: Array, wilds: Array, meld_color: int, meld_number: int) -> Meld:
	var meld := Meld.new()
	meld.kind = meld_kind
	meld.tile_ids.assign(ids)
	meld.wild_ids.assign(wilds)
	meld.color = meld_color
	meld.number = meld_number
	return meld

func size() -> int:
	return tile_ids.size()

func is_run() -> bool:
	return kind == Kind.RUN

func is_group() -> bool:
	return kind == Kind.GROUP

func is_pair() -> bool:
	return kind == Kind.PAIR

## Perdeki taslarin toplam "el degeri" — ipucu ve yapay zeka puanlamasinda kullanilir.
func value() -> int:
	return tile_ids.size()

## Insan tarafindan okunabilir aciklama (gunluk ve arayuz ipuclari icin).
func describe() -> String:
	match kind:
		Kind.RUN:
			return "Seri: %s" % OkeyTile.ids_to_string(tile_ids)
		Kind.GROUP:
			return "Grup: %s" % OkeyTile.ids_to_string(tile_ids)
		_:
			return "Cift: %s" % OkeyTile.ids_to_string(tile_ids)

## Ag uzerinden gonderim icin sadelestirilmis sozluk.
func to_dict() -> Dictionary:
	return {"k": kind, "t": tile_ids, "w": wild_ids, "c": color, "n": number}

static func from_dict(data: Dictionary) -> Meld:
	var ids: Array = data.get("t", [])
	var wilds: Array = data.get("w", [])
	return Meld.create(int(data.get("k", Kind.RUN)), ids, wilds,
		int(data.get("c", -1)), int(data.get("n", 0)))
