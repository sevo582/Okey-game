## Tas modeli ve deste testleri.
extends TestCase

func _id(color: int, number: int, copy: int = 0) -> int:
	return OkeyTile.make_id(color, number, copy)

func test_tile_counts() -> void:
	assert_eq(OkeyTile.TOTAL_COUNT, 106, "Toplam tas sayisi 106 olmali")
	assert_eq(OkeyTile.NUMBERED_COUNT, 104, "Numarali tas sayisi 104 olmali")
	assert_eq(OkeyTile.FAKE_JOKER_COUNT, 2, "2 sahte okey olmali")

func test_id_mapping() -> void:
	assert_eq(OkeyTile.color_of(0), OkeyTile.TileColor.YELLOW, "0 -> Sari")
	assert_eq(OkeyTile.number_of(0), 1, "0 -> 1")
	assert_eq(OkeyTile.color_of(51), OkeyTile.TileColor.RED, "51 -> Kirmizi")
	assert_eq(OkeyTile.number_of(51), 13, "51 -> 13")
	assert_eq(OkeyTile.copy_of(52), 1, "52 ikinci kopya")
	assert_eq(OkeyTile.color_of(52), OkeyTile.TileColor.YELLOW, "52 -> Sari 1")
	assert_true(OkeyTile.is_fake_joker_id(104), "104 sahte okey")
	assert_true(OkeyTile.is_fake_joker_id(105), "105 sahte okey")
	assert_false(OkeyTile.is_fake_joker_id(103), "103 normal tas")

func test_make_id_round_trip() -> void:
	for color in range(OkeyTile.COLOR_COUNT):
		for number in range(1, 14):
			for copy in range(2):
				var tile_id: int = _id(color, number, copy)
				assert_eq(OkeyTile.color_of(tile_id), color, "renk gidis-donus")
				assert_eq(OkeyTile.number_of(tile_id), number, "sayi gidis-donus")
				assert_eq(OkeyTile.copy_of(tile_id), copy, "kopya gidis-donus")

func test_each_face_appears_twice() -> void:
	var counts: Dictionary = {}
	for tile_id in range(OkeyTile.NUMBERED_COUNT):
		var key: int = OkeyTile.color_of(tile_id) * 100 + OkeyTile.number_of(tile_id)
		counts[key] = int(counts.get(key, 0)) + 1
	assert_eq(counts.size(), 52, "52 farkli tas yuzu olmali")
	var all_two: bool = true
	for key in counts:
		if int(counts[key]) != 2:
			all_two = false
	assert_true(all_two, "Her yuz tam 2 kez bulunmali")

func test_deck_reset_and_shuffle() -> void:
	var deck := OkeyDeck.new(12345)
	assert_eq(deck.size(), 106, "Deste 106 tas")
	var before: Array = deck.tiles.duplicate()
	deck.shuffle()
	assert_eq(deck.size(), 106, "Karistirma tas sayisini degistirmez")
	var sorted_after: Array = deck.tiles.duplicate()
	sorted_after.sort()
	before.sort()
	assert_eq(str(sorted_after), str(before), "Karistirma ayni tas kumesini korur")
	assert_ne(str(deck.tiles), str(before), "Karistirma sirayi degistirmeli")

func test_deck_seed_is_reproducible() -> void:
	var a := OkeyDeck.new(777)
	var b := OkeyDeck.new(777)
	a.shuffle()
	b.shuffle()
	assert_eq(str(a.tiles), str(b.tiles), "Ayni tohum ayni dagilimi vermeli")

func test_indicator_is_never_fake_joker() -> void:
	for seed_value in range(1, 60):
		var deck := OkeyDeck.new(seed_value)
		deck.shuffle()
		var indicator: int = deck.pick_indicator()
		assert_false(OkeyTile.is_fake_joker_id(indicator), "Gosterge sahte okey olamaz")
		assert_eq(deck.size(), 105, "Gosterge cekilince 105 tas kalir")

func test_deal_counts() -> void:
	var deck := OkeyDeck.new(999)
	deck.shuffle()
	deck.pick_indicator()
	var hands: Array = deck.deal(2)
	assert_eq(hands.size(), 4, "4 oyuncuya dagitilir")
	assert_eq(hands[2].size(), 15, "Basi ceken oyuncu 15 tas alir")
	assert_eq(hands[0].size(), 14, "Diger oyuncular 14 tas alir")
	assert_eq(hands[1].size(), 14, "Diger oyuncular 14 tas alir")
	assert_eq(hands[3].size(), 14, "Diger oyuncular 14 tas alir")
	assert_eq(deck.size(), 48, "Dagitim sonrasi ortada 48 tas kalir")
	# Hicbir tas iki oyuncuda birden olmamali.
	var seen: Dictionary = {}
	var duplicated: bool = false
	for hand in hands:
		for tile_id in hand:
			if seen.has(tile_id):
				duplicated = true
			seen[tile_id] = true
	assert_false(duplicated, "Ayni tas iki elde birden olamaz")
