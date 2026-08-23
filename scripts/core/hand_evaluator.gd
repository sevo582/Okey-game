## El degerlendirici: bir elin "ne kadar iyi" oldugunu sayisal olarak olcer.
##
## Yapay zekanin tas cekme/atma kararlari ve arayuzdeki ipucu (tamamlanmis
## perleri vurgulama) bu modulu kullanir.
##
## PUANLAMA
## --------
##   * Tamamlanmis perdeki her tas        : 10 puan
##   * Guclu yarim per (ardisik ikili ya
##     da ayni sayidan farkli renk ikili) : tas basina 4 puan
##   * Bosluklu ikili (5-7 gibi)          : tas basina 3 puan
##   * Ayni yuzden ikili (cift)           : tas basina 2 puan
##   * Elde kalan okey (joker)            : 12 puan
##   * Ise yaramayan tek tas              : 0 puan
##
## Ayrica "cift el" (7 cift) stratejisi ayrica puanlanir; yuksek olan secilir.
class_name HandEvaluator
extends RefCounted

const MELD_TILE_VALUE: int = 10
const STRONG_PARTIAL_TILE: int = 4
const WEAK_PARTIAL_TILE: int = 3
const PAIR_PARTIAL_TILE: int = 2
const WILD_VALUE: int = 12
const PAIRS_MODE_PAIR_VALUE: int = 22

## Elin tam degerlendirmesi.
## Donen sozluk:
##   score    : toplam puan
##   melds    : tamamlanmis perler (Array[Meld])
##   partials : yarim perler (Array[Meld])
##   loose    : hicbir yere girmeyen taslar (Array[int])
##   wilds    : elde kalan joker kimlikleri
##   mode     : "normal" ya da "cift" (hangi strateji daha degerliyse)
static func evaluate(tile_ids: Array, rules: OkeyRules) -> Dictionary:
	var empty_result: Dictionary = {
		"score": 0, "melds": [], "partials": [], "loose": [], "wilds": [], "mode": "normal",
	}
	if tile_ids.is_empty() or rules == null or rules.indicator_id == OkeyTile.INVALID_ID:
		return empty_result

	var state: Dictionary = MeldFinder.build_buckets(tile_ids, rules)
	if state.is_empty():
		return empty_result

	var best: Dictionary = _search(state.buckets, state.wilds, {})
	var result: Dictionary = _plan_to_result(best, state.wilds)

	# Cift el stratejisi daha degerliyse onu bildir.
	var pairs_score: int = pairs_score_of(state.buckets, state.wilds.size())
	if pairs_score > int(result.score):
		result.score = pairs_score
		result.mode = "cift"
	return result

## Sadece toplam puani hesaplar (yapay zeka icin hizli yol).
static func score_of(tile_ids: Array, rules: OkeyRules) -> int:
	return int(evaluate(tile_ids, rules).score)

## "7 cift" stratejisinin puani.
static func pairs_score_of(buckets: Array, wild_count: int) -> int:
	var pairs: int = 0
	var singles: int = 0
	for c in range(OkeyTile.COLOR_COUNT):
		for n in range(OkeyTile.MIN_NUMBER, OkeyTile.MAX_NUMBER + 1):
			var count: int = buckets[c][n].size()
			pairs += int(count / 2)
			singles += count % 2
	var wilds_left: int = wild_count
	var completed: int = mini(singles, wilds_left)
	wilds_left -= completed
	pairs += completed
	pairs += int(wilds_left / 2)  # iki joker birlikte cift sayilir
	return pairs * PAIRS_MODE_PAIR_VALUE

## Elde tamamlanmis perleri bulur (arayuz ipucu icin).
static func completed_melds(tile_ids: Array, rules: OkeyRules) -> Array:
	return evaluate(tile_ids, rules).melds

## Yalnizca puan hesaplayan hizli yol.
##
## `memo` disaridan verilirse birden fazla el arasinda paylasilabilir: anahtar
## yalnizca renk/sayi adetlerinden uretildigi icin ayni tas dagilimina sahip
## farkli eller ayni puani verir. Yapay zeka, atilacak tasi secerken 14 farkli
## eli degerlendirir; ortak bellek sayesinde bu islem 10 kat hizlanir.
static func fast_score(tile_ids: Array, rules: OkeyRules, memo: Dictionary = {}) -> int:
	var state: Dictionary = MeldFinder.build_buckets(tile_ids, rules)
	if state.is_empty():
		return 0
	return _search_score(state.buckets, state.wilds, memo)

## `_search` ile ayni mantik, fakat plan (per listesi) uretmez.
## Ayri tutulmasinin sebebi hiz: dizi kopyalama olmadan calisir.
static func _search_score(buckets: Array, wilds: Array, memo: Dictionary) -> int:
	var key: String = MeldFinder.state_key(buckets, wilds)
	if memo.has(key):
		return int(memo[key])

	var lowest: Vector2i = MeldFinder.lowest_tile(buckets)
	if lowest.x < 0:
		var leftover: int = wilds.size() * WILD_VALUE
		memo[key] = leftover
		return leftover

	var best: int = -1
	var candidates: Array = MeldFinder.meld_candidates(buckets, wilds.size(), lowest.x, lowest.y)
	candidates.append_array(MeldFinder.partial_candidates(buckets, wilds.size(), lowest.x, lowest.y))
	for candidate in candidates:
		var taken: Array = MeldFinder.apply(buckets, wilds, candidate)
		var total: int = _candidate_value(candidate, taken.size()) + _search_score(buckets, wilds, memo)
		MeldFinder.undo(buckets, wilds, candidate, taken)
		if total > best:
			best = total

	# Secenek: bu tasi bosta birak.
	var loose_id: int = buckets[lowest.x][lowest.y].pop_back()
	var without: int = _search_score(buckets, wilds, memo)
	buckets[lowest.x][lowest.y].append(loose_id)
	if without > best:
		best = without

	memo[key] = best
	return best

# ---------------------------------------------------------------------------
# Ic arama
# ---------------------------------------------------------------------------

## En yuksek puanli dagilimi arar.
## Donen sozluk: {score: int, plan: Array} — plan ogeleri:
##   {kind, complete, tiles: Array[int], wilds: Array[int], color, number, quality}
static func _search(buckets: Array, wilds: Array, memo: Dictionary) -> Dictionary:
	var key: String = MeldFinder.state_key(buckets, wilds)
	if memo.has(key):
		return memo[key]

	var lowest: Vector2i = MeldFinder.lowest_tile(buckets)
	if lowest.x < 0:
		# Dogal tas kalmadi; artan jokerler elde deger tasir.
		var result: Dictionary = {"score": wilds.size() * WILD_VALUE, "plan": []}
		memo[key] = result
		return result

	var best: Dictionary = {"score": -1, "plan": []}
	var candidates: Array = MeldFinder.meld_candidates(buckets, wilds.size(), lowest.x, lowest.y)
	candidates.append_array(MeldFinder.partial_candidates(buckets, wilds.size(), lowest.x, lowest.y))

	for candidate in candidates:
		var taken: Array = MeldFinder.apply(buckets, wilds, candidate)
		var used_wilds: Array = MeldFinder.extract_wilds(candidate, taken)
		var value: int = _candidate_value(candidate, taken.size())
		var rest: Dictionary = _search(buckets, wilds, memo)
		MeldFinder.undo(buckets, wilds, candidate, taken)
		var total: int = value + int(rest.score)
		if total > int(best.score):
			var plan: Array = [{
				"kind": candidate.kind,
				"complete": bool(candidate.complete),
				"tiles": taken.duplicate(),
				"wilds": used_wilds,
				"color": candidate.color,
				"number": candidate.number,
			}]
			plan.append_array(rest.plan)
			best = {"score": total, "plan": plan}

	# Secenek: bu tasi hicbir yere koyma (bosta birak).
	var loose_id: int = buckets[lowest.x][lowest.y].pop_back()
	var without: Dictionary = _search(buckets, wilds, memo)
	buckets[lowest.x][lowest.y].append(loose_id)
	if int(without.score) > int(best.score):
		var plan: Array = [{
			"kind": -1, "complete": false, "tiles": [loose_id], "wilds": [],
			"color": lowest.x, "number": lowest.y,
		}]
		plan.append_array(without.plan)
		best = {"score": int(without.score), "plan": plan}

	memo[key] = best
	return best

## Bir adayin katkisini hesaplar.
static func _candidate_value(candidate: Dictionary, tile_count: int) -> int:
	if bool(candidate.complete):
		return tile_count * MELD_TILE_VALUE
	match int(candidate.get("quality", 2)):
		2:
			if int(candidate.kind) == Meld.Kind.PAIR:
				return tile_count * PAIR_PARTIAL_TILE
			return tile_count * STRONG_PARTIAL_TILE
		1:
			return tile_count * WEAK_PARTIAL_TILE
		_:
			return 0

## Arama sonucunu disariya acilan sozluge cevirir.
static func _plan_to_result(best: Dictionary, wilds: Array) -> Dictionary:
	var melds: Array = []
	var partials: Array = []
	var loose: Array = []
	var used_wilds: Array = []
	for entry in best.get("plan", []):
		if int(entry.kind) == -1:
			loose.append_array(entry.tiles)
			continue
		var meld: Meld = Meld.create(int(entry.kind), entry.tiles, entry.wilds,
			int(entry.color), int(entry.number))
		used_wilds.append_array(entry.wilds)
		if bool(entry.complete):
			melds.append(meld)
		else:
			partials.append(meld)
	var free_wilds: Array = []
	for wild in wilds:
		if not used_wilds.has(wild):
			free_wilds.append(wild)
	return {
		"score": int(best.get("score", 0)),
		"melds": melds,
		"partials": partials,
		"loose": loose,
		"wilds": free_wilds,
		"mode": "normal",
	}
