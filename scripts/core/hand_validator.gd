## El bitis kontrolu: 14 tasin gecerli perlere bolunup bolunemedigini bulur.
##
## Iki bitis bicimi desteklenir:
##   1. Normal bitis  : 14 tasin tamami seri/grup perlerine ayrilir.
##   2. Cift ile bitis: 14 tas 7 ciftten olusur (her cift ayni renk-ayni sayi).
##
## ALGORITMA
## ---------
## Taslar `MeldFinder` yardimiyla kovalara ayrilir. Geri izlemeli (backtracking)
## arama, kalan en kucuk tasi alir ve bu tasi iceren tum olasi perleri dener.
## Basarisiz durumlar sozlukte saklanarak (memoization) ayni durum tekrar
## hesaplanmaz — 14 tasli bir el milisaniyenin altinda cozulur.
class_name HandValidator
extends RefCounted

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
	var state: Dictionary = MeldFinder.build_buckets(tile_ids, rules)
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
	var state: Dictionary = MeldFinder.build_buckets(tile_ids, rules)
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
	if (wilds.size() - wild_index) % 2 != 0:
		return []
	while wild_index + 1 < wilds.size():
		melds.append(Meld.create(Meld.Kind.PAIR,
			[wilds[wild_index], wilds[wild_index + 1]],
			[wilds[wild_index], wilds[wild_index + 1]], -1, 0))
		wild_index += 2

	if melds.size() != OkeyRules.PAIRS_IN_HAND:
		return []
	return melds

## Elden bir tas atildiktan sonra bitis olup olmadigini kontrol eder.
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
		var face: int = MeldFinder.face_key(int(tile_id))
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
	for start in range(OkeyTile.MIN_NUMBER, MeldFinder.HIGH_ACE - length + 2):
		var window: Dictionary = {}
		for offset in range(length):
			window[start + offset] = true
		var fits: bool = true
		var missing: int = length
		for n in numbers.keys():
			var as_high: bool = (n == OkeyTile.MIN_NUMBER and window.has(MeldFinder.HIGH_ACE))
			if window.has(n) or as_high:
				missing -= 1
			else:
				fits = false
				break
		if fits and missing == wild_count:
			return true
	return false

# ---------------------------------------------------------------------------
# Geri izlemeli arama
# ---------------------------------------------------------------------------

## Basarisizsa `null`, basariliysa per dizisi doner.
static func _search(buckets: Array, wilds: Array, failed: Dictionary) -> Variant:
	var key: String = MeldFinder.state_key(buckets, wilds)
	if failed.has(key):
		return null

	var lowest: Vector2i = MeldFinder.lowest_tile(buckets)
	if lowest.x < 0:
		# Dogal tas kalmadi: artan joker varsa bu dagilim gecersizdir
		# (en az 3 tas gerektiginden 2 joker tek basina per olusturamaz).
		if wilds.is_empty():
			return []
		failed[key] = true
		return null

	for candidate in MeldFinder.meld_candidates(buckets, wilds.size(), lowest.x, lowest.y):
		var taken: Array = MeldFinder.apply(buckets, wilds, candidate)
		var rest: Variant = _search(buckets, wilds, failed)
		MeldFinder.undo(buckets, wilds, candidate, taken)
		if rest != null:
			var meld: Meld = Meld.create(candidate.kind, taken,
				MeldFinder.extract_wilds(candidate, taken), candidate.color, candidate.number)
			var result: Array = [meld]
			result.append_array(rest)
			return result

	failed[key] = true
	return null
