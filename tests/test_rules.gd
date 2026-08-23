## Gosterge / okey belirleme ve puanlama testleri.
extends TestCase

func _id(color: int, number: int, copy: int = 0) -> int:
	return OkeyTile.make_id(color, number, copy)

func test_okey_is_indicator_plus_one() -> void:
	var rules := OkeyRules.new(_id(OkeyTile.TileColor.BLUE, 5))
	assert_eq(rules.okey_color, OkeyTile.TileColor.BLUE, "Okey gosterge rengindedir")
	assert_eq(rules.okey_number, 6, "Okey gostergenin bir fazlasidir")
	assert_true(rules.is_okey(_id(OkeyTile.TileColor.BLUE, 6, 0)), "Mavi 6 okeydir")
	assert_true(rules.is_okey(_id(OkeyTile.TileColor.BLUE, 6, 1)), "Ikinci kopya da okeydir")
	assert_false(rules.is_okey(_id(OkeyTile.TileColor.RED, 6)), "Kirmizi 6 okey degildir")

func test_thirteen_wraps_to_one() -> void:
	var rules := OkeyRules.new(_id(OkeyTile.TileColor.BLACK, 13))
	assert_eq(rules.okey_number, 1, "13 gosterge ise okey 1'dir")
	assert_true(rules.is_okey(_id(OkeyTile.TileColor.BLACK, 1)), "Siyah 1 okeydir")

func test_fake_joker_takes_indicator_value() -> void:
	var rules := OkeyRules.new(_id(OkeyTile.TileColor.RED, 8))
	assert_false(rules.is_okey(104), "Sahte okey joker degildir")
	assert_eq(rules.effective_color(104), OkeyTile.TileColor.RED, "Sahte okey gosterge rengini alir")
	assert_eq(rules.effective_number(104), 8, "Sahte okey gosterge sayisini alir")

func test_fake_joker_cannot_be_indicator() -> void:
	var rules := OkeyRules.new()
	assert_false(rules.set_indicator(104), "Sahte okey gosterge olamaz")
	assert_eq(rules.indicator_id, OkeyTile.INVALID_ID, "Gecersiz gosterge atanmamali")

func test_scoring() -> void:
	assert_eq(OkeyRules.score_for_finish(false, false), 1, "Normal bitis 1 puan")
	assert_eq(OkeyRules.score_for_finish(true, false), 2, "Cift bitis 2 puan")
	assert_eq(OkeyRules.score_for_finish(false, true), 2, "Okey atarak bitis 2 kat")
	assert_eq(OkeyRules.score_for_finish(true, true), 4, "Cift + okey = 4 puan")
