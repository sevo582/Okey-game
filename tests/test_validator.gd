## Per (seri/grup) ve el bitis kontrolu testleri.
##
## Testlerde gosterge Siyah 13 secilir; boylece OKEY = Siyah 1 olur ve
## diger taslar joker etkisi olmadan test edilebilir.
extends TestCase

const YELLOW := OkeyTile.TileColor.YELLOW
const BLUE := OkeyTile.TileColor.BLUE
const BLACK := OkeyTile.TileColor.BLACK
const RED := OkeyTile.TileColor.RED

func _id(color: int, number: int, copy: int = 0) -> int:
	return OkeyTile.make_id(color, number, copy)

func _rules() -> OkeyRules:
	# Gosterge Siyah 13 -> Okey Siyah 1, sahte okeyler Siyah 13 degerindedir.
	return OkeyRules.new(_id(BLACK, 13))

## Ornek gecerli el: 3 + 3 + 3 + 5 = 14 tas
func _valid_hand() -> Array:
	return [
		_id(YELLOW, 1), _id(YELLOW, 2), _id(YELLOW, 3),          # seri
		_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7),                # seri
		_id(YELLOW, 9), _id(BLUE, 9), _id(RED, 9),               # grup
		_id(RED, 10), _id(RED, 11), _id(RED, 12), _id(RED, 13), _id(RED, 1),  # 10-11-12-13-1 serisi
	]

# --- Tekil per kontrolleri -------------------------------------------------

func test_valid_run_and_group() -> void:
	var rules := _rules()
	assert_true(HandValidator.is_valid_meld([_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7)], rules), "Ardisik seri gecerli")
	assert_true(HandValidator.is_valid_meld([_id(YELLOW, 9), _id(BLUE, 9), _id(RED, 9)], rules), "Farkli renk grubu gecerli")
	assert_true(HandValidator.is_valid_meld(
		[_id(YELLOW, 9), _id(BLUE, 9), _id(RED, 9), _id(BLACK, 9)], rules), "4'lu grup gecerli")

func test_invalid_melds() -> void:
	var rules := _rules()
	assert_false(HandValidator.is_valid_meld([_id(BLUE, 5), _id(BLUE, 7), _id(BLUE, 8)], rules), "Bosluklu seri gecersiz")
	assert_false(HandValidator.is_valid_meld([_id(BLUE, 5), _id(RED, 6), _id(BLUE, 7)], rules), "Karisik renkli seri gecersiz")
	assert_false(HandValidator.is_valid_meld([_id(YELLOW, 9), _id(YELLOW, 9, 1), _id(BLUE, 9)], rules), "Ayni renk iki kez gruba giremez")
	assert_false(HandValidator.is_valid_meld([_id(BLUE, 5), _id(BLUE, 6)], rules), "2 tas per olmaz")

func test_ace_high_and_no_wrap() -> void:
	var rules := _rules()
	assert_true(HandValidator.is_valid_meld([_id(RED, 12), _id(RED, 13), _id(RED, 1)], rules), "12-13-1 gecerli")
	assert_true(HandValidator.is_valid_meld([_id(RED, 1), _id(RED, 2), _id(RED, 3)], rules), "1-2-3 gecerli")
	assert_false(HandValidator.is_valid_meld([_id(RED, 13), _id(RED, 1), _id(RED, 2)], rules), "13-1-2 donen seri gecersiz")

# --- Tam el kontrolleri ----------------------------------------------------

func test_valid_hand_finishes() -> void:
	var rules := _rules()
	var result: Dictionary = HandValidator.analyze_hand(_valid_hand(), rules)
	assert_true(result.ok, "Gecerli el bitirmeli")
	assert_eq(result.kind, "normal", "Normal bitis olmali")
	var total: int = 0
	for meld in result.melds:
		total += meld.size()
	assert_eq(total, 14, "Tum taslar perlere girmeli")

func test_hand_with_one_tile_out_of_place_fails() -> void:
	var rules := _rules()
	var hand: Array = _valid_hand()
	hand[0] = _id(BLUE, 12)  # Sari 1 yerine ise yaramaz bir tas
	var result: Dictionary = HandValidator.analyze_hand(hand, rules)
	assert_false(result.ok, "Bozuk el bitmemeli")

func test_wrong_hand_size_fails() -> void:
	var rules := _rules()
	var short_hand: Array = _valid_hand()
	short_hand.pop_back()
	assert_false(HandValidator.analyze_hand(short_hand, rules).ok, "13 tasli el gecersiz")
	var long_hand: Array = _valid_hand()
	long_hand.append(_id(BLUE, 2))
	assert_false(HandValidator.analyze_hand(long_hand, rules).ok, "15 tasli el gecersiz")

func test_joker_completes_hand() -> void:
	var rules := _rules()
	var hand: Array = _valid_hand()
	hand[4] = _id(BLACK, 1)  # Mavi 6 yerine OKEY (Siyah 1)
	var result: Dictionary = HandValidator.analyze_hand(hand, rules)
	assert_true(result.ok, "Okey eksik tasin yerine gecmeli")

func test_two_jokers_complete_hand() -> void:
	var rules := _rules()
	var hand: Array = _valid_hand()
	hand[4] = _id(BLACK, 1, 0)   # Mavi 6 yerine okey
	hand[10] = _id(BLACK, 1, 1)  # Kirmizi 11 yerine ikinci okey
	var result: Dictionary = HandValidator.analyze_hand(hand, rules)
	assert_true(result.ok, "Iki okey de joker olarak kullanilabilir")

func test_fake_joker_is_not_wild() -> void:
	var rules := _rules()
	var hand: Array = _valid_hand()
	hand[4] = 104  # Mavi 6 yerine sahte okey (Siyah 13 degerinde)
	var result: Dictionary = HandValidator.analyze_hand(hand, rules)
	assert_false(result.ok, "Sahte okey joker gibi davranmaz")

func test_fake_joker_used_at_indicator_value() -> void:
	var rules := _rules()  # gosterge Siyah 13
	var hand: Array = [
		_id(BLACK, 11), _id(BLACK, 12), 104,                     # Siyah 11-12-13(sahte okey)
		_id(BLUE, 5), _id(BLUE, 6), _id(BLUE, 7),
		_id(YELLOW, 9), _id(BLUE, 9), _id(RED, 9),
		_id(RED, 10), _id(RED, 11), _id(RED, 12), _id(RED, 13), _id(RED, 1),
	]
	var result: Dictionary = HandValidator.analyze_hand(hand, rules)
	assert_true(result.ok, "Sahte okey gosterge degerinde kullanilabilir")

func test_seven_pairs_hand() -> void:
	var rules := _rules()
	var hand: Array = [
		_id(YELLOW, 3, 0), _id(YELLOW, 3, 1),
		_id(BLUE, 4, 0), _id(BLUE, 4, 1),
		_id(BLACK, 6, 0), _id(BLACK, 6, 1),
		_id(RED, 8, 0), _id(RED, 8, 1),
		_id(YELLOW, 10, 0), _id(YELLOW, 10, 1),
		_id(BLUE, 12, 0), _id(BLUE, 12, 1),
		_id(RED, 2, 0), _id(RED, 2, 1),
	]
	var result: Dictionary = HandValidator.analyze_hand(hand, rules)
	assert_true(result.ok, "7 cift el bitmeli")
	assert_eq(result.kind, "cift", "Cift ile bitis olarak isaretlenmeli")
	assert_eq(result.melds.size(), 7, "7 cift bulunmali")

func test_seven_pairs_with_joker() -> void:
	var rules := _rules()
	var hand: Array = [
		_id(YELLOW, 3, 0), _id(YELLOW, 3, 1),
		_id(BLUE, 4, 0), _id(BLUE, 4, 1),
		_id(BLACK, 6, 0), _id(BLACK, 6, 1),
		_id(RED, 8, 0), _id(RED, 8, 1),
		_id(YELLOW, 10, 0), _id(YELLOW, 10, 1),
		_id(BLUE, 12, 0), _id(BLUE, 12, 1),
		_id(RED, 2, 0), _id(BLACK, 1, 0),  # ciftin ikinci tasi yerine okey
	]
	var result: Dictionary = HandValidator.analyze_hand(hand, rules)
	assert_true(result.ok, "Okey cifti tamamlayabilir")
	assert_eq(result.kind, "cift", "Cift bitisi")

func test_six_pairs_and_two_singles_fails() -> void:
	var rules := _rules()
	var hand: Array = [
		_id(YELLOW, 3, 0), _id(YELLOW, 3, 1),
		_id(BLUE, 4, 0), _id(BLUE, 4, 1),
		_id(BLACK, 6, 0), _id(BLACK, 6, 1),
		_id(RED, 8, 0), _id(RED, 8, 1),
		_id(YELLOW, 10, 0), _id(YELLOW, 10, 1),
		_id(BLUE, 12, 0), _id(BLUE, 12, 1),
		_id(RED, 2, 0), _id(RED, 5, 0),  # eslesmeyen iki tas
	]
	assert_false(HandValidator.analyze_hand(hand, rules).ok, "6 cift + 2 tek bitmez")

func test_winning_discards() -> void:
	var rules := _rules()
	var hand: Array = _valid_hand()
	hand.append(_id(BLUE, 13))  # 15. tas: atilinca bitis saglar
	var wins: Array = HandValidator.winning_discards(hand, rules)
	assert_eq(wins.size(), 1, "Tek bir bitirici atis olmali")
	assert_eq(wins[0].tile, _id(BLUE, 13), "Fazla tas atilmali")

func test_no_winning_discard() -> void:
	var rules := _rules()
	var hand: Array = [
		_id(YELLOW, 1), _id(YELLOW, 4), _id(YELLOW, 7),
		_id(BLUE, 2), _id(BLUE, 5), _id(BLUE, 8),
		_id(BLACK, 3), _id(BLACK, 6), _id(BLACK, 9),
		_id(RED, 4), _id(RED, 7), _id(RED, 10), _id(RED, 12), _id(YELLOW, 11),
		_id(BLUE, 13),
	]
	assert_eq(HandValidator.winning_discards(hand, rules).size(), 0, "Dagilmis el bitiremez")

func test_long_run_splits_correctly() -> void:
	var rules := _rules()
	# 8 tasli tek renk seri (1..8) + 3'lu grup + 3'lu seri = 14
	var hand: Array = [
		_id(YELLOW, 1), _id(YELLOW, 2), _id(YELLOW, 3), _id(YELLOW, 4),
		_id(YELLOW, 5), _id(YELLOW, 6), _id(YELLOW, 7), _id(YELLOW, 8),
		_id(RED, 5), _id(BLUE, 5), _id(BLACK, 5),
		_id(RED, 11), _id(RED, 12), _id(RED, 13),
	]
	var result: Dictionary = HandValidator.analyze_hand(hand, rules)
	assert_true(result.ok, "8'li seri iki pere bolunerek bitmeli")
