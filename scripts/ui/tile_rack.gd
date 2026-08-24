## Oyuncunun istakasi (tas rafi) — gercek Okey istakasi gibi IKI SIRALI.
##
## Raf, 2 satir x 13 sutundan olusan bir YUVA IZGARASIDIR. Taslar istenen
## yuvaya konabilir ve aralarinda bosluk birakilabilir; boylece oyuncu
## perlerini gruplayarak dizebilir — tipki gercek masadaki gibi.
##
## Gorevleri:
##   * Eldeki taslari iki sira halinde dizmek
##   * Surukle-birak ile taslari yuvalar arasinda tasimak (dolu yuvaya
##     birakilirsa satirdaki taslar en yakin bosluga dogru kayar)
##   * Tas secmek ve secili tasi atmak (rafin ustune surukleyerek ya da
##     secili tasa tekrar dokunarak)
##   * Tamamlanmis perleri renkli cerceveyle vurgulamak
##
## Taslarin yerlesimi her zaman animasyonlu yapilir; boylece elin duzeni
## degistiginde hareket akici gorunur.
class_name TileRack
extends Control

signal tile_selected(tile_id: int)
signal tile_discard_requested(tile_id: int)
signal order_changed(order: Array)

const ROW_COUNT: int = 2
const SLOTS_PER_ROW: int = 13
const SLOT_COUNT: int = ROW_COUNT * SLOTS_PER_ROW
const EMPTY_SLOT: int = -1

const TILE_GAP: float = 4.0          ## Yan yana taslar arasi bosluk
const ROW_GAP: float = 6.0           ## Iki sira arasi bosluk
const RAIL_HEIGHT: float = 10.0      ## Ahsap rafin on cikinti yuksekligi
const DRAG_THRESHOLD: float = 6.0    ## Tiklama / surukleme ayrimi (piksel)
const LAYOUT_TIME: float = 0.16      ## Yerlesim animasyonu suresi
const SELECT_LIFT: float = 10.0      ## Secili tasin yukari kalkma miktari
## Genis ekranlarda taslar temel olcunun bu katina kadar buyuyebilir.
const MAX_TILE_SCALE: float = 1.3

var rules: OkeyRules = null
var selected_tile: int = OkeyTile.INVALID_ID
var interactive: bool = true
var can_discard: bool = false

## Yuvalar: her eleman ya bir tas kimligi ya da EMPTY_SLOT.
var _slots: Array[int] = []
## tas kimligi -> gorunum
var _views: Dictionary = {}
var _highlights: Dictionary = {}

# --- Olculer (ekran boyutuna gore hesaplanir) ---
var _tile_size: Vector2 = UiTheme.TILE_SIZE
var _step: Vector2 = Vector2.ZERO
var _origin: Vector2 = Vector2.ZERO

# --- Surukleme durumu ---
var _drag_view: TileView = null
var _drag_slot: int = -1
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_start_position: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
## Surukleme bittikten sonra gelen "birakma" olayi tiklama sayilmamalidir.
## (Godot'ta `_input` GUI olaylarindan once isler: surukleme bittiginde tasin
## kendi birakma olayi hemen ardindan gelir ve tiklama gibi gorunur.)
var _suppress_click: bool = false

## Yuva dizisi nesne olusturulurken hazirlanir; boylece raf mantigi
## sahne agacina eklenmeden de (testlerde) kullanilabilir.
func _init() -> void:
	_clear_slots()

func _ready() -> void:
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(_on_resized)

func _clear_slots() -> void:
	_slots.clear()
	for i in range(SLOT_COUNT):
		_slots.append(EMPTY_SLOT)

func _on_resized() -> void:
	_compute_metrics()
	_relayout(false)

# ---------------------------------------------------------------------------
# Genel API
# ---------------------------------------------------------------------------

## Eli gunceller.
## `reset_layout` true ise taslar iki siraya esit bolunerek bastan dizilir
## (dagitimdan sonra ve "Sirala" dugmesinde kullanilir). False ise oyuncunun
## kurdugu duzen korunur: giden taslarin yuvasi bosalir, yeni tas ilk uygun
## yuvaya yerlesir.
func set_hand(new_tiles: Array, new_rules: OkeyRules, reset_layout: bool = false) -> void:
	rules = new_rules
	var incoming: Array[int] = []
	for tile_id in new_tiles:
		incoming.append(int(tile_id))

	if reset_layout:
		_clear_slots()
		_place_evenly(incoming)
	else:
		_sync_slots(incoming)

	_sync_views(incoming)
	if not incoming.has(selected_tile):
		selected_tile = OkeyTile.INVALID_ID
	_refresh_states()
	_compute_metrics()
	_relayout(true)

## Vurgulari uygular: {tas kimligi: TileView.Highlight}
func set_highlights(map: Dictionary) -> void:
	_highlights = map
	_refresh_states()

## Secimi disaridan degistirir.
func set_selected(tile_id: int) -> void:
	selected_tile = tile_id
	_refresh_states()
	_relayout(true)

func clear_selection() -> void:
	set_selected(OkeyTile.INVALID_ID)

## Taslarin su anki sirasi (ust satir soldan saga, sonra alt satir).
func current_order() -> Array:
	var order: Array[int] = []
	for tile_id in _slots:
		if tile_id != EMPTY_SLOT:
			order.append(tile_id)
	return order

# ---------------------------------------------------------------------------
# Yuva yonetimi
# ---------------------------------------------------------------------------

## Taslari iki siraya esit bolerek ortalar (dagitim ve siralama sonrasi).
func _place_evenly(tiles: Array) -> void:
	var total: int = tiles.size()
	if total == 0:
		return
	var top_count: int = mini(int(ceil(total / 2.0)), SLOTS_PER_ROW)
	var bottom_count: int = total - top_count
	var index: int = 0
	for row in range(ROW_COUNT):
		var count: int = top_count if row == 0 else bottom_count
		if count <= 0:
			continue
		# Satiri izgaranin ortasina hizala.
		var start_column: int = int((SLOTS_PER_ROW - count) / 2)
		for column in range(count):
			if index >= total:
				return
			_slots[row * SLOTS_PER_ROW + start_column + column] = tiles[index]
			index += 1

## Var olan duzeni koruyarak eli yuvalarla eslestirir.
func _sync_slots(tiles: Array) -> void:
	var wanted: Dictionary = {}
	for tile_id in tiles:
		wanted[tile_id] = true

	# Elden cikan taslarin yuvalarini bosalt.
	for i in range(SLOT_COUNT):
		var tile_id: int = _slots[i]
		if tile_id != EMPTY_SLOT and not wanted.has(tile_id):
			_slots[i] = EMPTY_SLOT
		elif tile_id != EMPTY_SLOT:
			wanted.erase(tile_id)

	# Yeni gelen taslari yerlestir (varsa son tastan sonraki ilk bos yuvaya).
	for tile_id in tiles:
		if wanted.has(tile_id):
			var slot: int = _next_free_slot()
			if slot >= 0:
				_slots[slot] = tile_id
			wanted.erase(tile_id)

## Son dolu yuvadan sonraki ilk bos yuva; yoksa bastan ilk bos yuva.
func _next_free_slot() -> int:
	var last_used: int = -1
	for i in range(SLOT_COUNT):
		if _slots[i] != EMPTY_SLOT:
			last_used = i
	for i in range(last_used + 1, SLOT_COUNT):
		if _slots[i] == EMPTY_SLOT:
			return i
	for i in range(SLOT_COUNT):
		if _slots[i] == EMPTY_SLOT:
			return i
	return -1

func _slot_of(tile_id: int) -> int:
	return _slots.find(tile_id)

## Bir tasi baska bir yuvaya tasir.
## Hedef doluysa satirdaki taslar en yakin bosluga dogru kaydirilir;
## satir tamamen doluysa iki tas yer degistirir.
func _move_tile(from_slot: int, to_slot: int) -> void:
	if from_slot == to_slot or from_slot < 0 or to_slot < 0:
		return
	var tile_id: int = _slots[from_slot]
	if tile_id == EMPTY_SLOT:
		return
	_slots[from_slot] = EMPTY_SLOT

	if _slots[to_slot] == EMPTY_SLOT:
		_slots[to_slot] = tile_id
		return

	var row_start: int = int(to_slot / SLOTS_PER_ROW) * SLOTS_PER_ROW
	var row_end: int = row_start + SLOTS_PER_ROW - 1
	var free_right: int = -1
	for i in range(to_slot, row_end + 1):
		if _slots[i] == EMPTY_SLOT:
			free_right = i
			break
	var free_left: int = -1
	for i in range(to_slot, row_start - 1, -1):
		if _slots[i] == EMPTY_SLOT:
			free_left = i
			break

	if free_right >= 0 and (free_left < 0 or (free_right - to_slot) <= (to_slot - free_left)):
		for i in range(free_right, to_slot, -1):
			_slots[i] = _slots[i - 1]
		_slots[to_slot] = tile_id
	elif free_left >= 0:
		for i in range(free_left, to_slot):
			_slots[i] = _slots[i + 1]
		_slots[to_slot] = tile_id
	else:
		# Satirda bosluk yok: taslar yer degistirir.
		_slots[from_slot] = _slots[to_slot]
		_slots[to_slot] = tile_id

# ---------------------------------------------------------------------------
# Gorunum yonetimi
# ---------------------------------------------------------------------------

## Tas gorunumlerini elle eslestirir (var olanlar korunur).
func _sync_views(tiles: Array) -> void:
	var wanted: Dictionary = {}
	for tile_id in tiles:
		wanted[tile_id] = true
		if not _views.has(tile_id):
			_views[tile_id] = _create_view(tile_id)
		else:
			_views[tile_id].set_tile(tile_id, rules)
	for tile_id in _views.keys():
		if not wanted.has(tile_id):
			_views[tile_id].queue_free()
			_views.erase(tile_id)

func _create_view(tile_id: int) -> TileView:
	var view := TileView.new()
	view.set_tile(tile_id, rules)
	view.tile_pressed.connect(_on_tile_pressed)
	view.tile_drag_started.connect(_on_tile_drag_started)
	add_child(view)
	# Yeni tas kucukten buyuyerek belirir.
	view.scale = Vector2(0.7, 0.7)
	view.modulate.a = 0.0
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(view, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(view, "modulate:a", 1.0, 0.14)
	return view

func _refresh_states() -> void:
	for tile_id in _views:
		var view: TileView = _views[tile_id]
		view.set_selected(tile_id == selected_tile)
		view.set_highlight(int(_highlights.get(tile_id, TileView.Highlight.NONE)))
		view.interactive = interactive

## Yuva izgarasinin olculerini ekran boyutuna gore hesaplar.
func _compute_metrics() -> void:
	var padding: float = UiTheme.RACK_PADDING
	var available := Vector2(
		maxf(120.0, size.x - padding * 2.0),
		maxf(80.0, size.y - padding * 2.0 - RAIL_HEIGHT))

	var aspect: float = UiTheme.TILE_SIZE.y / UiTheme.TILE_SIZE.x
	# Genislik ve yukseklik kisitlarinin ikisine birden uy.
	var width_limit: float = (available.x - TILE_GAP * (SLOTS_PER_ROW - 1)) / float(SLOTS_PER_ROW)
	var height_limit: float = ((available.y - ROW_GAP * (ROW_COUNT - 1)) / float(ROW_COUNT)) / aspect
	# Tas, hem sutun genisligine hem de satir yuksekligine sigmali; genis
	# ekranlarda okunakli olmasi icin temel olcunun uzerine cikabilir.
	var tile_width: float = minf(UiTheme.TILE_SIZE.x * MAX_TILE_SCALE, minf(width_limit, height_limit))
	_tile_size = Vector2(tile_width, tile_width * aspect)
	_step = Vector2(_tile_size.x + TILE_GAP, _tile_size.y + ROW_GAP)

	var grid_size := Vector2(
		_step.x * SLOTS_PER_ROW - TILE_GAP,
		_step.y * ROW_COUNT - ROW_GAP)
	_origin = Vector2(
		(size.x - grid_size.x) * 0.5,
		(size.y - RAIL_HEIGHT - grid_size.y) * 0.5)

func _slot_position(slot: int) -> Vector2:
	var row: int = int(slot / SLOTS_PER_ROW)
	var column: int = slot % SLOTS_PER_ROW
	return _origin + Vector2(column * _step.x, row * _step.y)

## Verilen konuma en yakin yuvayi bulur.
func _slot_at(position_in_rack: Vector2) -> int:
	if _step.x <= 0.0 or _step.y <= 0.0:
		return -1
	var column: int = clampi(int(round((position_in_rack.x - _origin.x) / _step.x)), 0, SLOTS_PER_ROW - 1)
	var row: int = clampi(int(round((position_in_rack.y - _origin.y) / _step.y)), 0, ROW_COUNT - 1)
	return row * SLOTS_PER_ROW + column

## Taslari yuvalarina dizer.
func _relayout(animated: bool = true) -> void:
	if _views.is_empty():
		queue_redraw()
		return
	for slot in range(SLOT_COUNT):
		var tile_id: int = _slots[slot]
		if tile_id == EMPTY_SLOT or not _views.has(tile_id):
			continue
		var view: TileView = _views[tile_id]
		if view == _drag_view:
			continue
		view.custom_minimum_size = _tile_size
		view.size = _tile_size
		view.pivot_offset = _tile_size * 0.5
		var lift: float = -SELECT_LIFT if tile_id == selected_tile else 0.0
		var target: Vector2 = _slot_position(slot) + Vector2(0, lift)
		if animated and GameSettings.animations_enabled:
			var tween: Tween = create_tween()
			tween.tween_property(view, "position", target, LAYOUT_TIME) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			view.position = target
	queue_redraw()

## Ahsap istaka zemini: iki sira icin iki raf.
##
## Ahsap govde tum ekrani degil, yalnizca yuva izgarasini sarar; boylece
## masanin uzerinde duran gercek bir istaka gibi gorunur ve genis ekranlarda
## orantisiz uzamaz.
func _draw() -> void:
	var grid_size := Vector2(
		_step.x * SLOTS_PER_ROW - TILE_GAP,
		_step.y * ROW_COUNT - ROW_GAP)
	if grid_size.x <= 0.0:
		return
	var padding: float = maxf(10.0, _tile_size.x * 0.22)
	var body_rect := Rect2(
		_origin - Vector2(padding, padding * 0.8),
		grid_size + Vector2(padding * 2.0, padding * 1.6 + RAIL_HEIGHT * 0.6))

	var body := StyleBoxFlat.new()
	body.bg_color = UiTheme.WOOD
	body.set_corner_radius_all(14)
	body.border_color = UiTheme.WOOD_LIGHT
	body.set_border_width_all(2)
	draw_style_box(body, body_rect)

	# Her siranin altinda taslarin dayandigi cikinti.
	for row in range(ROW_COUNT):
		var row_bottom: float = _origin.y + row * _step.y + _tile_size.y
		var rail := Rect2(
			Vector2(_origin.x - padding * 0.45, row_bottom - 2.0),
			Vector2(grid_size.x + padding * 0.9, RAIL_HEIGHT * 0.7))
		var rail_box := StyleBoxFlat.new()
		rail_box.bg_color = UiTheme.WOOD_LIGHT
		rail_box.set_corner_radius_all(5)
		draw_style_box(rail_box, rail)

# ---------------------------------------------------------------------------
# Girdi: secme, surukleme, atma
# ---------------------------------------------------------------------------

func _on_tile_drag_started(view: TileView) -> void:
	if not interactive:
		return
	_suppress_click = false
	_drag_view = view
	_drag_slot = _slot_of(view.tile_id)
	_drag_start_position = view.position
	_drag_offset = view.get_global_mouse_position() - view.global_position
	_drag_moved = false
	view.z_index = 10
	move_child(view, get_child_count() - 1)

func _on_tile_pressed(view: TileView) -> void:
	# Az once surukleme bittiyse bu birakma olayi tiklama degildir.
	if _suppress_click:
		_suppress_click = false
		return
	if _drag_moved or not interactive:
		return
	if view.tile_id == selected_tile and can_discard:
		# Secili tasa tekrar dokunmak onu atar.
		tile_discard_requested.emit(view.tile_id)
		return
	set_selected(view.tile_id)
	tile_selected.emit(view.tile_id)
	AudioManager.play("click")

func _input(event: InputEvent) -> void:
	if _drag_view == null:
		return
	if event is InputEventMouseMotion:
		var target: Vector2 = get_global_mouse_position() - _drag_offset - global_position
		if not _drag_moved and target.distance_to(_drag_start_position) > DRAG_THRESHOLD:
			_drag_moved = true
		_drag_view.position = target
		queue_redraw()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_drag()

func _finish_drag() -> void:
	var view: TileView = _drag_view
	_drag_view = null
	if view == null:
		return
	view.z_index = 0

	if _drag_moved:
		# Rafin ustune dogru cikarildiysa tasi at.
		var lifted_out: bool = view.position.y + _tile_size.y * 0.6 < 0.0
		_suppress_click = true
		if lifted_out and can_discard and interactive:
			_drag_moved = false
			tile_discard_requested.emit(view.tile_id)
			return
		# Birakildigi yuvaya tasi (dolu ise satirda kaydirarak).
		# Yuva konumlari tasin sol ust kosesine gore hesaplanir.
		var target_slot: int = _slot_at(view.position)
		_move_tile(_drag_slot, target_slot)
		order_changed.emit(current_order())
		AudioManager.play("tile")
	_drag_moved = false
	_relayout(true)
