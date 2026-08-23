## El bitis kontrolu: 14 tasin gecerli perlere bolunup bolunemedigini bulur.
##
## Iki bitis bicimi desteklenir:
##   1. Normal bitis  : 14 tasin tamami seri/grup perlerine ayrilir.
##   2. Cift ile bitis: 14 tas 7 ciftten olusur (her cift ayni renk-ayni sayi).
##
## ALGORITMA
## ---------
## Taslar "kova" yapisina yerlestirilir: kovalar[renk][sayi] -> tas kimlikleri.
## Okey (joker) taslari ayri bir listede tutulur; herhangi bir tasin yerine
## gecebilirler. Sahte okeyler joker degildir, gostergenin degerinde normal
## tas gibi kovaya girer.
##
## Geri izlemeli (backtracking) arama, kalan en kucuk tasi alir ve bu tasi
## iceren tum olasi perleri dener. 6 ve daha uzun seriler her zaman iki kisa
## seriye bolunebildiginden (6 = 3+3, 7 = 3+4, ...) yalnizca 3, 4 ve 5 tasli
## perleri denemek yeterlidir. Basarisiz durumlar sozlukte saklanarak
## (memoization) ayni durum tekrar hesaplanmaz.
class_name HandValidator
extends RefCounted

## 1 tasinin serinin sonunda (12-13-1) kullanildigi sanal deger.
const HIGH_ACE: int = 14

# ---------------------------------------------------------------------------
# Genel API
# ---------------------------------------------------------------------------

## Bir eli (tam 14 tas) inceler.
## Donen sozluk: {ok: bool, kind: "normal"|"cift"|"none", melds: Array[Meld]}
static func analyze_hand(tile_ids: Array, rules: OkeyRules) -> Dictionary:
	var result: Dictionary = {"ok": false, "kind": "none", "melds": []}
	if tile_ids.size() != OkeyRules.HAND_SIZE:
		return result
	if rules == null or rules.indicator_id == OkeyTile.INVALID_ID:
		return result

	# Cift el daha yuksek puan getirdiginden once o denenir.
	var pair_melds: Array = find_pairs_hand(tile_ids, rules)
	if not pair_melds.is_empty():
		result.ok = true
		result.kind = "cift"
		result.melds = pair_melds
		return result

	var melds: Array = find_partition(tile_ids, rules)
	if not melds.is_empty():
		result.ok = true
		result.kind = "normal"
		result.melds = melds
	return result

## Verilen taslar tamamen perlere bolunebiliyor mu?
## Bolunebiliyorsa per listesini, aksi halde bos dizi dondurur.
static func find_partition(tile_ids: Array, rules: OkeyRules) -> Array:
	if tile_ids.is_empty():
		return []
	var state: Dictionary = _build_buckets(tile_ids, rules)
	if state.is_empty():
		return []
	var found: Variant = _search(state.buckets, state.wilds, {})
	if found == null:
		return []
	return found

## 7 cift kontrolu. Basarisizsa bos dizi doner.
static func find_pairs_hand(tile_ids: Array, rules: OkeyRules) -> Array:
	if tile_ids.size() != OkeyRules.PAIRS_IN_HAND * 2:
		return []
	var state: Dictionary = _build_buckets(tile_ids, rules)
	if state.is_empty():
		return []
	var buckets: Array = state.buckets
	var wilds: Array = state.wilds

	var melds: Array = []
	var singles: Array = []  # eslesmemis tek taslar
	for c in range(OkeyTile.COLOR_COUNT):
		for n in range(OkeyTile.MIN_NUMBER, OkeyTile.MAX_NUMBER + 1):
			var bucket: Array = buckets[c][n]
			var i: int = 0
			while i + 1 < bucket.size():
				melds.append(Meld.create(Meld.Kind.PAIR, [bucket[i], bucket[i + 1]], [], c, n))
				i += 2
			if i < bucket.size():
				singles.append(bucket[i])

	# Her tek tas bir jokerle eslenebilir.
	if singles.size() > wilds.size():
		return []
	var wild_index: int = 0
	for single in singles:
		var wild: int = wilds[wild_index]
		wild_index += 1
		melds.append(Meld.create(Meld.Kind.PAIR, [single, wild], [wild],
			rules.effective_color(single), rules.effective_number(single)))
	# Artan jokerler kendi aralarinda ciftlenir (cift okey).
	var remaining: int = wilds.size() - wild_index
	if remaining % 2 != 0:
		return []
	while wild_index + 1 < wilds.size():
		melds.append(Meld.create(Meld.Kind.PAIR,
			[wilds[wild_index], wilds[wild_index + 1]],
			[wilds[wild_index], wilds[wild_index + 1]], -1, 0))
		wild_index += 2

	if melds.size() != OkeyRules.PAIRS_IN_HAND:
		return []
	return melds

## Elde bir tas atildiktan sonra bitis olup olmadigini kontrol eder.
## `hand` 15 tas icermeli, `discarded` bu elden atilacak tas olmalidir.
static func can_finish_by_discarding(hand: Array, discarded: int, rules: OkeyRules) -> Dictionary:
	var remaining: Array = hand.duplicate()
	var index: int = remaining.find(discarded)
	if index < 0:
		return {"ok": false, "kind": "none", "melds": []}
	remaining.remove_at(index)
	return analyze_hand(remaining, rules)

## Elden atilabilecek ve bitis saglayan taslari dondurur (ipucu / yapay zeka icin).
static func winning_discards(hand: Array, rules: OkeyRules) -> Array:
	var results: Array = []
	var tested: Dictionary = {}
	for tile_id in hand:
		var face: int = _face_key(int(tile_id))
		if tested.has(face):
			continue
		tested[face] = true
		var check: Dictionary = can_finish_by_discarding(hand, int(tile_id), rules)
		if check.ok:
			results.append({"tile": int(tile_id), "kind": check.kind, "melds": check.melds})
	return results

## Elle olusturulmus bir tas grubunun gecerli per olup olmadigini denetler.
## Arayuzdeki gruplama ipuclari icin kullanilir.
static func is_valid_meld(tile_ids: Array, rules: OkeyRules) -> bool:
	if tile_ids.size() < OkeyRules.MIN_MELD_SIZE:
		return false
	var naturals: Array = []
	var wild_count: int = 0
	for tile_id in tile_ids:
		if rules.is_okey(int(tile_id)):
			wild_count += 1
		else:
			naturals.append(int(tile_id))
	if naturals.is_empty():
		return false

	# --- Grup denemesi: ayni sayi, farkli renkler ---
	if tile_ids.size() <= OkeyTile.COLOR_COUNT:
		var number: int = rules.effective_number(naturals[0])
		var colors: Dictionary = {}
		var group_ok: bool = true
		for tile_id in naturals:
			if rules.effective_number(tile_id) != number or colors.has(rules.effective_color(tile_id)):
				group_ok = false
				break
			colors[rules.effective_color(tile_id)] = true
		if group_ok:
			return true

	# --- Seri denemesi: ayni renk, ardisik sayilar ---
	var color: int = rules.effective_color(naturals[0])
	var numbers: Dictionary = {}
	for tile_id in naturals:
		if rules.effective_color(tile_id) != color:
			return false
		var n: int = rules.effective_number(tile_id)
		if numbers.has(n):
			return false
		numbers[n] = true

	var length: int = tile_ids.size()
	for start in range(OkeyTile.MIN_NUMBER, HIGH_ACE - length + 2):
		var window: Dictionary = {}
		for offset in range(length):
			var value: int = start + offset
			window[HIGH_ACE if value == HIGH_ACE else value] = true
		var fits: bool = true
		var missing: int = length
		for n in numbers.keys():
			var as_high: bool = (n == OkeyTile.MIN_NUMBER and window.has(HIGH_ACE))
			if window.has(n) or as_high:
				missing -= 1
			else:
				fits = false
				break
		if fits and missing == wild_count:
			return true
	return false

# ---------------------------------------------------------------------------
# Ic yardimcilar
# ---------------------------------------------------------------------------

## Taslari renk/sayi kovalarina ve joker listesine ayirir.
static func _build_buckets(tile_ids: Array, rules: OkeyRules) -> Dictionary:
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

## Geri izlemeli arama. Basarisizsa `null`, basariliysa per dizisi doner.
static func _search(buckets: Array, wilds: Array, failed: Dictionary) -> Variant:
	var key: String = _state_key(buckets, wilds)
	if failed.has(key):
		return null

	var lowest: Vector2i = _lowest_tile(buckets)
	if lowest.x < 0:
		# Dogal tas kalmadi: artan joker varsa bu dagilim gecersizdir.
		if wilds.is_empty():
			return []
		failed[key] = true
		return null

	for candidate in _candidates(buckets, wilds, lowest.x, lowest.y):
		var taken: Array = _apply(buckets, wilds, candidate)
		var rest: Variant = _search(buckets, wilds, failed)
		_undo(buckets, wilds, candidate, taken)
		if rest != null:
			var used_wilds: Array = []
			for i in range(candidate.slots.size()):
				if candidate.slots[i] == null:
					used_wilds.append(taken[i])
			var meld: Meld = Meld.create(candidate.kind, taken, used_wilds,
				candidate.color, candidate.number)
			var result: Array = [meld]
			result.append_array(rest)
			return result

	failed[key] = true
	return null

## Kovalardaki en kucuk tasi bulur (once renk, sonra sayi sirasi).
static func _lowest_tile(buckets: Array) -> Vector2i:
	for c in range(OkeyTile.COLOR_COUNT):
		for n in range(OkeyTile.MIN_NUMBER, OkeyTile.MAX_NUMBER + 1):
			if not buckets[c][n].is_empty():
				return Vector2i(c, n)
	return Vector2i(-1, -1)

## (renk, sayi) tasini iceren tum olasi perleri uretir.
static func _candidates(buckets: Array, wilds: Array, c: int, n: int) -> Array:
	var candidates: Array = []
	var wild_count: int = wilds.size()

	# --- Gruplar: ayni sayi, farkli renkler (3 veya 4 tas) ---
	var others: Array = []
	for other in range(OkeyTile.COLOR_COUNT):
		if other != c:
			others.append(other)
	for i in range(others.size()):
		for j in range(i + 1, others.size()):
			var triple: Variant = _make_group(buckets, wild_count, c, n, [others[i], others[j]])
			if triple != null:
				candidates.append(triple)
	var quad: Variant = _make_group(buckets, wild_count, c, n, others)
	if quad != null:
		candidates.append(quad)

	# --- Seriler: ayni renk, ardisik sayilar (3, 4 veya 5 tas) ---
	var values: Array = [n]
	if n == OkeyTile.MIN_NUMBER:
		values.append(HIGH_ACE)  # 1 tasi serinin sonunda da kullanilabilir
	for value in values:
		for length in range(OkeyRules.MIN_MELD_SIZE, OkeyRules.MAX_MELD_SIZE + 1):
			var min_start: int = maxi(OkeyTile.MIN_NUMBER, value - length + 1)
			var max_start: int = mini(value, HIGH_ACE - length + 1)
			for start in range(min_start, max_start + 1):
				var run: Variant = _make_run(buckets, wild_count, c, start, length)
				if run != null:
					candidates.append(run)
	return candidates

## Grup adayi olusturur; yeterli joker yoksa null doner.
static func _make_group(buckets: Array, wild_count: int, c: int, n: int, extra_colors: Array) -> Variant:
	var slots: Array = [Vector2i(c, n)]
	var needed_wilds: int = 0
	# Kovadaki tas sayisini takip etmek gerekmez: her renk grupta bir kez gecer.
	for other in extra_colors:
		if buckets[other][n].is_empty():
			needed_wilds += 1
			slots.append(null)
		else:
			slots.append(Vector2i(other, n))
	if needed_wilds > wild_count:
		return null
	return {"kind": Meld.Kind.GROUP, "slots": slots, "color": -1, "number": n}

## Seri adayi olusturur; yeterli joker yoksa null doner.
static func _make_run(buckets: Array, wild_count: int, c: int, start: int, length: int) -> Variant:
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
	return {"kind": Meld.Kind.RUN, "slots": slots, "color": c, "number": start}

## Adaydaki taslari kovalardan/jokerlerden alir; alinan kimlikleri dondurur.
static func _apply(buckets: Array, wilds: Array, candidate: Dictionary) -> Array:
	var taken: Array = []
	for slot in candidate.slots:
		if slot == null:
			taken.append(wilds.pop_back())
		else:
			taken.append(buckets[slot.x][slot.y].pop_back())
	return taken

## `_apply` islemini geri alir.
static func _undo(buckets: Array, wilds: Array, candidate: Dictionary, taken: Array) -> void:
	for i in range(candidate.slots.size() - 1, -1, -1):
		var slot: Variant = candidate.slots[i]
		if slot == null:
			wilds.append(taken[i])
		else:
			buckets[slot.x][slot.y].append(taken[i])

## Memoization anahtari: kovalardaki tas sayilari + joker sayisi.
static func _state_key(buckets: Array, wilds: Array) -> String:
	var key: PackedByteArray = PackedByteArray()
	for c in range(OkeyTile.COLOR_COUNT):
		for n in range(OkeyTile.MIN_NUMBER, OkeyTile.MAX_NUMBER + 1):
			key.append(48 + buckets[c][n].size())
	key.append(48 + wilds.size())
	return key.get_string_from_ascii()

## Ayni yuze sahip taslari tek seferde denemek icin anahtar.
static func _face_key(tile_id: int) -> int:
	if OkeyTile.is_fake_joker_id(tile_id):
		return 1000
	return OkeyTile.color_of(tile_id) * 100 + OkeyTile.number_of(tile_id)
