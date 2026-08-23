## Istaka (tas rafi) yuva mantigi testleri.
##
## Raf 2 satir x 13 sutunluk bir yuva izgarasidir. Buradaki testler taslarin
## siralara bolunmesini, elin degismesine ragmen duzenin korunmasini ve
## surukle-birak sirasinda taslarin kaydirilmasini dogrular.
##
## NOT: `TileRack` betigi otomatik yuklenen tekillere (AudioManager,
## GameSettings) basvurdugu icin sinif adiyla degil, `load` ile alinir.
extends TestCase

const RACK_PATH: String = "res://scripts/ui/tile_rack.gd"

func _new_rack() -> Node:
	var script: GDScript = load(RACK_PATH)
	return script.new()

## Yuvalari dogrudan kurar (gorunum olusturmadan).
func _fill(rack: Node, entries: Dictionary) -> void:
	rack._clear_slots()
	for slot in entries:
		rack._slots[int(slot)] = int(entries[slot])

func test_slot_grid_size() -> void:
	var rack: Node = _new_rack()
	assert_eq(rack._slots.size(), 26, "Izgara 2 x 13 = 26 yuva olmali")
	assert_eq(rack.ROW_COUNT, 2, "Iki sira olmali")
	assert_eq(rack.SLOTS_PER_ROW, 13, "Her sirada 13 yuva olmali")
	rack.free()

func test_deal_splits_into_two_rows() -> void:
	var rack: Node = _new_rack()
	var tiles: Array = []
	for i in range(15):
		tiles.append(i)
	rack._place_evenly(tiles)

	var top: int = 0
	var bottom: int = 0
	for slot in range(26):
		if rack._slots[slot] == -1:
			continue
		if slot < 13:
			top += 1
		else:
			bottom += 1
	assert_eq(top, 8, "15 tasin 8'i ust siraya gitmeli")
	assert_eq(bottom, 7, "15 tasin 7'si alt siraya gitmeli")
	assert_eq(rack.current_order().size(), 15, "Tum taslar yerlesmeli")
	rack.free()

func test_rows_are_centered() -> void:
	var rack: Node = _new_rack()
	var tiles: Array = [10, 11, 12, 13, 14, 15]  # 3 + 3
	rack._place_evenly(tiles)
	# 13 sutunda 3 tas -> (13-3)/2 = 5. sutundan baslar
	assert_eq(rack._slots[5], 10, "Ust sira ortalanmali")
	assert_eq(rack._slots[13 + 5], 13, "Alt sira ortalanmali")
	rack.free()

func test_layout_is_preserved_when_hand_changes() -> void:
	var rack: Node = _new_rack()
	_fill(rack, {2: 100, 5: 101, 14: 102})
	# 101 elden cikti, 200 eklendi
	rack._sync_slots([100, 102, 200])
	assert_eq(rack._slots[2], 100, "Yerinde kalan tas ayni yuvada olmali")
	assert_eq(rack._slots[5], -1, "Giden tasin yuvasi bosalmali")
	assert_eq(rack._slots[14], 102, "Diger tas yerinde kalmali")
	assert_true(rack.current_order().has(200), "Yeni tas yerlestirilmeli")
	rack.free()

func test_new_tile_goes_after_last_one() -> void:
	var rack: Node = _new_rack()
	_fill(rack, {0: 10, 1: 11})
	rack._sync_slots([10, 11, 12])
	assert_eq(rack._slots[2], 12, "Yeni tas son tastan sonraki yuvaya gitmeli")
	rack.free()

func test_move_to_empty_slot() -> void:
	var rack: Node = _new_rack()
	_fill(rack, {0: 10, 1: 11})
	rack._move_tile(0, 6)
	assert_eq(rack._slots[0], -1, "Eski yuva bosalmali")
	assert_eq(rack._slots[6], 10, "Tas yeni yuvaya gitmeli")
	rack.free()

func test_move_onto_occupied_slot_shifts_neighbours() -> void:
	var rack: Node = _new_rack()
	# Ust sirada 0..3 dolu, 4 bos
	_fill(rack, {0: 10, 1: 11, 2: 12, 3: 13, 20: 99})
	# 99 tasini 1. yuvaya birak: 11,12,13 saga kaysin
	rack._move_tile(20, 1)
	assert_eq(rack._slots[1], 99, "Birakilan tas hedef yuvaya oturmali")
	assert_eq(rack._slots[2], 11, "Komsu taslar saga kaymali")
	assert_eq(rack._slots[3], 12, "Komsu taslar saga kaymali")
	assert_eq(rack._slots[4], 13, "Komsu taslar saga kaymali")
	assert_eq(rack._slots[0], 10, "Soldaki tas yerinde kalmali")
	assert_eq(rack._slots[20], -1, "Kaynak yuva bosalmali")
	rack.free()

func test_move_shifts_left_when_closer() -> void:
	var rack: Node = _new_rack()
	# Ust sirada 1..12 dolu, yalnizca 0 bos
	var entries: Dictionary = {}
	for slot in range(1, 13):
		entries[slot] = 100 + slot
	entries[20] = 99
	_fill(rack, entries)
	rack._move_tile(20, 3)
	assert_eq(rack._slots[3], 99, "Birakilan tas hedefe oturmali")
	assert_eq(rack._slots[0], 101, "Soldaki taslar sola kaymali")
	assert_eq(rack._slots[2], 103, "Soldaki taslar sola kaymali")
	assert_eq(rack._slots[4], 104, "Sagdaki taslar yerinde kalmali")
	rack.free()

func test_move_swaps_when_row_is_full() -> void:
	var rack: Node = _new_rack()
	var entries: Dictionary = {}
	for slot in range(13):
		entries[slot] = 100 + slot
	entries[20] = 99
	_fill(rack, entries)
	rack._move_tile(20, 4)
	assert_eq(rack._slots[4], 99, "Dolu sirada taslar yer degistirmeli")
	assert_eq(rack._slots[20], 104, "Yer degistiren tas kaynak yuvaya gitmeli")
	rack.free()

func test_order_is_row_major() -> void:
	var rack: Node = _new_rack()
	_fill(rack, {3: 30, 1: 10, 15: 50, 13: 40})
	var order: Array = rack.current_order()
	assert_eq(str(order), str([10, 30, 40, 50]), "Sira: ust satir soldan saga, sonra alt satir")
	rack.free()

func test_reset_layout_reorders_from_scratch() -> void:
	var rack: Node = _new_rack()
	_fill(rack, {12: 10, 25: 11})
	rack._clear_slots()
	rack._place_evenly([1, 2, 3, 4])
	assert_eq(rack.current_order().size(), 4, "Bastan dizilen taslarin hepsi yerlesmeli")
	assert_eq(str(rack.current_order()), str([1, 2, 3, 4]), "Sira korunmali")
	rack.free()
