## Per arama altyapisi — hem `HandValidator` (bitis kontrolu) hem de
## `HandEvaluator` (yapay zeka puanlamasi) bu modulu kullanir.
##
## Taslar "kova" yapisinda tutulur:
##     buckets[renk][sayi] -> ayni yuze sahip fiziksel tas kimlikleri
## Okey (joker) taslari ayri bir listede (`wilds`) durur.
##
## Buradaki fonksiyonlar durumu yerinde (in-place) degistirir; `apply` ile
## alinan taslar `undo` ile geri konur. Bu, geri izlemeli aramayi kopyalama
## maliyeti olmadan yapmayi saglar.
class_name MeldFinder
extends RefCounted

## 1 tasinin serinin sonunda (12-13-1) kullanildigi sanal deger.
const HIGH_ACE: int = 14

## Aday turleri.
const KIND_RUN: int = Meld.Kind.RUN
const KIND_GROUP: int = Meld.Kind.GROUP
const KIND_PAIR: int = Meld.Kind.PAIR

## Taslari renk/sayi kovalarina ve joker listesine ayirir.
## Basarisizsa bos sozluk doner.
static func build_buckets(tile_ids: Array, rules: OkeyRules) -> Dictionary:
	if rules == null or rules.indicator_id == OkeyTile.INVALID_ID:
		return {}
	var buckets: Array = []
	for c in range(OkeyTile.COLOR_COUNT):
		var column: Array = []
		for n in range(OkeyTile.MAX_NUMBER + 1):
			column.append([])
		buckets.append(column)
	var wilds: Array = []
	for raw_id in tile_ids:
		var tile_id: int = int(raw_id)
		if not OkeyTile.is_valid_id(tile_id):
			return {}
		if rules.is_okey(tile_id):
			wilds.append(tile_id)
			continue
		var c: int = rules.effective_color(tile_id)
		var n: int = rules.effective_number(tile_id)
		if c < 0 or n < OkeyTile.MIN_NUMBER:
			return {}
		buckets[c][n].append(tile_id)
	return {"buckets": buckets, "wilds": wilds}

## Kovalardaki en kucuk tasi bulur (once renk, sonra sayi). Yoksa (-1,-1).
static func lowest_tile(buckets: Array) -> Vector2i:
	for c in range(OkeyTile.COLOR_COUNT):
		for n in range(OkeyTile.MIN_NUMBER, OkeyTile.MAX_NUMBER + 1):
			if not buckets[c][n].is_empty():
				return Vector2i(c, n)
	return Vector2i(-1, -1)

## Kovalardaki toplam dogal tas sayisi.
static func count_naturals(buckets: Array) -> int:
	var total: int = 0
	for c in range(OkeyTile.COLOR_COUNT):
		for n in range(OkeyTile.MIN_NUMBER, OkeyTile.MAX_NUMBER + 1):
			total += buckets[c][n].size()
	return total

## (renk, sayi) tasini iceren TAMAMLANMIS per adaylarini uretir.
##
## 6 ve daha uzun seriler her zaman iki kisa seriye bolunebildiginden
## (6 = 3+3, 7 = 3+4, ...) yalnizca 3, 4 ve 5 tasli perleri uretmek yeterlidir.
static func meld_candidates(buckets: Array, wild_count: int, c: int, n: int) -> Array:
	var candidates: Array = []

	# --- Gruplar: ayni sayi, farkli renkler (3 veya 4 tas) ---
	var others: Array = []
	for other in range(OkeyTile.COLOR_COUNT):
		if other != c:
			others.append(other)
	for i in range(others.size()):
		for j in range(i + 1, others.size()):
			var triple: Variant = make_group(buckets, wild_count, c, n, [others[i], others[j]])
			if triple != null:
				candidates.append(triple)
	var quad: Variant = make_group(buckets, wild_count, c, n, others)
	if quad != null:
		candidates.append(quad)

	# --- Seriler: ayni renk, ardisik sayilar (3, 4 veya 5 tas) ---
	for value in _values_for(n):
		for length in range(OkeyRules.MIN_MELD_SIZE, OkeyRules.MAX_MELD_SIZE + 1):
			var min_start: int = maxi(OkeyTile.MIN_NUMBER, value - length + 1)
			var max_start: int = mini(value, HIGH_ACE - length + 1)
			for start in range(min_start, max_start + 1):
				var run: Variant = make_run(buckets, wild_count, c, start, length)
				if run != null:
					candidates.append(run)
	return candidates

## (renk, sayi) tasini iceren YARIM per adaylarini uretir (2 tas).
## Yapay zekanin "gelismekte olan" elleri degerlendirmesi icin kullanilir.
##   * ayni sayidan farkli renk ikilisi     -> gruba dogru
##   * ardisik ikili (n, n+1)               -> seriye dogru
##   * bir bosluklu ikili (n, n+2)          -> seriye dogru (daha zayif)
##   * ayni yuzden iki tas                  -> cift ele dogru
static func partial_candidates(buckets: Array, wild_count: int, c: int, n: int) -> Array:
	var candidates: Array = []

	# Ayni yuzden ikili (cift)
	if buckets[c][n].size() >= 2:
		candidates.append({
			"kind": KIND_PAIR, "slots": [Vector2i(c, n), Vector2i(c, n)],
			"color": c, "number": n, "complete": false, "quality": 2,
		})

	# Gruba dogru ikili
	for other in range(OkeyTile.COLOR_COUNT):
		if other == c or buckets[other][n].is_empty():
			continue
		candidates.append({
			"kind": KIND_GROUP, "slots": [Vector2i(c, n), Vector2i(other, n)],
			"color": -1, "number": n, "complete": false, "quality": 2,
		})

	# Seriye dogru ikili (ardisik ve bir bosluklu)
	for step in [1, 2]:
		for direction in [1, -1]:
			var neighbour: int = n + step * direction
			if neighbour < OkeyTile.MIN_NUMBER or neighbour > OkeyTile.MAX_NUMBER:
				continue
			if buckets[c][neighbour].is_empty():
				continue
			candidates.append({
				"kind": KIND_RUN, "slots": [Vector2i(c, n), Vector2i(c, neighbour)],
				"color": c, "number": mini(n, neighbour), "complete": false,
				"quality": 2 if step == 1 else 1,
			})
	return candidates

## Bir sayinin seri icinde alabilecegi degerler (1 hem bas hem son olabilir).
static func _values_for(n: int) -> Array:
	if n == OkeyTile.MIN_NUMBER:
		return [n, HIGH_ACE]
	return [n]

## Grup adayi olusturur; yeterli joker yoksa null doner.
static func make_group(buckets: Array, wild_count: int, c: int, n: int, extra_colors: Array) -> Variant:
	var slots: Array = [Vector2i(c, n)]
	var needed_wilds: int = 0
	for other in extra_colors:
		if buckets[other][n].is_empty():
			needed_wilds += 1
			slots.append(null)
		else:
			slots.append(Vector2i(other, n))
	if needed_wilds > wild_count:
		return null
	return {"kind": KIND_GROUP, "slots": slots, "color": -1, "number": n, "complete": true, "quality": 3}

## Seri adayi olusturur; yeterli joker yoksa null doner.
static func make_run(buckets: Array, wild_count: int, c: int, start: int, length: int) -> Variant:
	var slots: Array = []
	var needed_wilds: int = 0
	for offset in range(length):
		var value: int = start + offset
		var number: int = OkeyTile.MIN_NUMBER if value == HIGH_ACE else value
		if number > OkeyTile.MAX_NUMBER:
			return null
		if buckets[c][number].is_empty():
			needed_wilds += 1
			slots.append(null)
		else:
			slots.append(Vector2i(c, number))
	if needed_wilds > wild_count:
		return null
	return {"kind": KIND_RUN, "slots": slots, "color": c, "number": start, "complete": true, "quality": 3}

## Adaydaki taslari kovalardan/joker listesinden alir; alinan kimlikleri dondurur.
static func apply(buckets: Array, wilds: Array, candidate: Dictionary) -> Array:
	var taken: Array = []
	for slot in candidate.slots:
		if slot == null:
			taken.append(wilds.pop_back())
		else:
			taken.append(buckets[slot.x][slot.y].pop_back())
	return taken

## `apply` islemini geri alir.
static func undo(buckets: Array, wilds: Array, candidate: Dictionary, taken: Array) -> void:
	for i in range(candidate.slots.size() - 1, -1, -1):
		var slot: Variant = candidate.slots[i]
		if slot == null:
			wilds.append(taken[i])
		else:
			buckets[slot.x][slot.y].append(taken[i])

## Adayda kullanilan joker kimliklerini ayiklar.
static func extract_wilds(candidate: Dictionary, taken: Array) -> Array:
	var used: Array = []
	for i in range(candidate.slots.size()):
		if candidate.slots[i] == null:
			used.append(taken[i])
	return used

## Memoization anahtari: kovalardaki tas sayilari + joker sayisi.
static func state_key(buckets: Array, wilds: Array) -> String:
	var key: PackedByteArray = PackedByteArray()
	for c in range(OkeyTile.COLOR_COUNT):
		for n in range(OkeyTile.MIN_NUMBER, OkeyTile.MAX_NUMBER + 1):
			key.append(48 + buckets[c][n].size())
	key.append(48 + wilds.size())
	return key.get_string_from_ascii()

## Ayni yuze sahip taslari tek seferde denemek icin anahtar.
static func face_key(tile_id: int) -> int:
	if OkeyTile.is_fake_joker_id(tile_id):
		return 1000
	return OkeyTile.color_of(tile_id) * 100 + OkeyTile.number_of(tile_id)
