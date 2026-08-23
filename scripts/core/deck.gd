## 106 tasli Okey destesi: olusturma, karistirma, gosterge secimi ve dagitim.
##
## Karistirma tohumlu (seed) bir rastgele sayi ureteci ile yapilir. Boylece
## ayni tohum ayni dagilimi verir; bu hem testlerde hem de cevrim ici oyunda
## sunucunun dagitimi yeniden uretebilmesi icin kullanislidir.
class_name OkeyDeck
extends RefCounted

## Destede kalan taslar (son eleman = destenin ustu).
var tiles: Array[int] = []
## Karistirma icin kullanilan uretec.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Kullanilan tohum — tekrar uretilebilirlik icin saklanir.
var seed_value: int = 0

func _init(deck_seed: int = 0) -> void:
	set_seed(deck_seed)
	reset()

## Tohumu ayarlar. 0 verilirse rastgele bir tohum uretilir.
func set_seed(value: int) -> void:
	if value == 0:
		rng.randomize()
		seed_value = int(rng.seed)
	else:
		seed_value = value
	rng.seed = seed_value

## Desteyi 106 tasla bastan olusturur (karistirmaz).
func reset() -> void:
	tiles.clear()
	for tile_id in range(OkeyTile.TOTAL_COUNT):
		tiles.append(tile_id)

## Fisher-Yates karistirmasi (tohuma bagli, tekrar uretilebilir).
func shuffle() -> void:
	for i in range(tiles.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = tiles[i]
		tiles[i] = tiles[j]
		tiles[j] = tmp

## Destenin ustunden bir tas ceker. Deste bossa -1 doner.
func draw_top() -> int:
	if tiles.is_empty():
		return OkeyTile.INVALID_ID
	return tiles.pop_back()

## Kalan tas sayisi.
func size() -> int:
	return tiles.size()

func is_empty() -> bool:
	return tiles.is_empty()

## Gosterge tasini secer.
##
## Kural: gosterge sahte okey olamaz. Sahte okey cikarsa tas desteye
## rastgele bir yere geri konur ve yeniden cekilir.
func pick_indicator() -> int:
	var guard: int = 0
	while guard < OkeyTile.TOTAL_COUNT:
		guard += 1
		var tile_id: int = draw_top()
		if tile_id == OkeyTile.INVALID_ID:
			return OkeyTile.INVALID_ID
		if not OkeyTile.is_fake_joker_id(tile_id):
			return tile_id
		# Sahte okey: desteye geri karistir.
		tiles.insert(rng.randi_range(0, tiles.size()), tile_id)
	return OkeyTile.INVALID_ID

## Taslari dagitir.
##
## `dealer_seat` sirayi baslatan (15 tas alan) oyuncunun koltugudur.
## Donen deger: her koltuk icin tas kimliklerinden olusan dizi.
func deal(dealer_seat: int, player_count: int = OkeyRules.PLAYER_COUNT) -> Array:
	var hands: Array = []
	for seat in range(player_count):
		hands.append([])
	# Gercek masadaki gibi teker teker degil, oyuncu oyuncu dagitmak
	# sonucu degistirmez; deste zaten karisiktir.
	for seat in range(player_count):
		var count: int = OkeyRules.DEALER_HAND_SIZE if seat == dealer_seat else OkeyRules.HAND_SIZE
		for i in range(count):
			var tile_id: int = draw_top()
			if tile_id == OkeyTile.INVALID_ID:
				push_error("Deste dagitim icin yetersiz!")
				return hands
			hands[seat].append(tile_id)
	return hands
