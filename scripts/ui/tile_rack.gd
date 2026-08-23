## Oyuncunun istakasi (tas rafi).
##
## Gorevleri:
##   * Eldeki taslari ahsap bir raf uzerinde dizmek
##   * Surukle-birak ile taslarin sirasini degistirmek
##   * Tas secmek ve secili tasi atmak (yukari surukleyerek ya da secili
##     tasa tekrar dokunarak)
##   * Tamamlanmis perleri renkli cerceveyle vurgulamak
##
## Taslarin yerlesimi her zaman animasyonlu yapilir; boylece elin duzeni
## degistiginde hareket akici gorunur.
class_name TileRack
extends Control

signal tile_selected(tile_id: int)
signal tile_discard_requested(tile_id: int)
signal order_changed(order: Array)

const TILE_GAP: float = 6.0          ## Taslar arasi bosluk
const RAIL_HEIGHT: float = 16.0      ## Ahsap rafin on cikinti yuksekligi
const DRAG_THRESHOLD: float = 6.0    ## Tiklama / surukleme ayrimi (piksel)
const DISCARD_DRAG_DISTANCE: float = 60.0  ## Atmak icin yukari surukleme mesafesi
const LAYOUT_TIME: float = 0.16      ## Yerlesim animasyonu suresi

var rules: OkeyRules = null
var tiles: Array[int] = []
var selected_tile: int = OkeyTile.INVALID_ID
var interactive: bool = true
var can_discard: bool = false

var _views: Array[TileView] = []
var _highlights: Dictionary = {}     ## tas kimligi -> TileView.Highlight
var _tile_size: Vector2 = UiTheme.TILE_SIZE

# --- Surukleme durumu ---
var _drag_view: TileView = null
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_origin: Vector2 = Vector2.ZERO
var _drag_index: int = -1
var _drag_moved: bool = false

func _ready() -> void:
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(_relayout.bind(true))

# ---------------------------------------------------------------------------
# Genel API
# ---------------------------------------------------------------------------

## Eli gunceller. Var olan taslarin gorunumleri korunur, yenileri eklenir.
func set_hand(new_tiles: Array, new_rules: OkeyRules) -> void:
	rules = new_rules
	var previous: Dictionary = {}
	for view in _views:
		previous[view.tile_id] = view

	var ordered: Array[int] = []
	for tile_id in new_tiles:
		ordered.append(int(tile_id))
	tiles = ordered

	var fresh_views: Array[TileView] = []
	for tile_id in tiles:
		var view: TileView = previous.get(tile_id)
		if view == null:
			view = _create_view(tile_id)
		else:
			previous.erase(tile_id)
			view.set_tile(tile_id, rules)
		fresh_views.append(view)

	# Elden cikan taslarin gorunumlerini kaldir.
	for leftover in previous.values():
		leftover.queue_free()

	_views = fresh_views
	if not tiles.has(selected_tile):
		selected_tile = OkeyTile.INVALID_ID
	_refresh_states()
	_relayout(true)

## Vurgulari uygular: {tas kimligi: TileView.Highlight}
func set_highlights(map: Dictionary) -> void:
	_highlights = map
	_refresh_states()

## Secimi disaridan degistirir.
func set_selected(tile_id: int) -> void:
	selected_tile = tile_id
	_refresh_states()
	_relayout(false)

func clear_selection() -> void:
	set_selected(OkeyTile.INVALID_ID)

## Elin su anki sirasi.
func current_order() -> Array:
	return tiles.duplicate()

# ---------------------------------------------------------------------------
# Gorunum yonetimi
# ---------------------------------------------------------------------------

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
	for view in _views:
		view.set_selected(view.tile_id == selected_tile)
		view.set_highlight(int(_highlights.get(view.tile_id, TileView.Highlight.NONE)))
		view.interactive = interactive

## Taslari raf uzerine dizer.
func _relayout(animated: bool = true) -> void:
	if _views.is_empty():
		return
	var count: int = _views.size()
	var padding: float = UiTheme.RACK_PADDING
	var available: float = maxf(100.0, size.x - padding * 2.0)

	# Tas genisligi mevcut alana gore olceklenir (mobilde de tasmaz).
	var natural_step: float = UiTheme.TILE_SIZE.x + TILE_GAP
	var step: float = minf(natural_step, available / float(count))
	var scale_factor: float = clampf(step / natural_step, 0.62, 1.0)
	_tile_size = UiTheme.TILE_SIZE * scale_factor

	var total_width: float = step * (count - 1) + _tile_size.x
	var start_x: float = (size.x - total_width) * 0.5
	var base_y: float = (size.y - _tile_size.y) * 0.5 - RAIL_HEIGHT * 0.35

	for i in range(count):
		var view: TileView = _views[i]
		if view == _drag_view:
			continue
		view.custom_minimum_size = _tile_size
		view.size = _tile_size
		view.pivot_offset = _tile_size * 0.5
		var lift: float = -TileView.LIFT if view.tile_id == selected_tile else 0.0
		var target := Vector2(start_x + step * i, base_y + lift)
		if animated and GameSettings.animations_enabled:
			var tween: Tween = create_tween()
			tween.tween_property(view, "position", target, LAYOUT_TIME) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			view.position = target
	queue_redraw()

## Ahsap istaka zemini.
func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var body := StyleBoxFlat.new()
	body.bg_color = UiTheme.WOOD
	body.set_corner_radius_all(14)
	body.border_color = UiTheme.WOOD_LIGHT
	body.set_border_width_all(2)
	draw_style_box(body, rect)

	# On raf: taslarin uzerinde durdugu cikinti.
	var rail := Rect2(Vector2(6, size.y - RAIL_HEIGHT - 6), Vector2(size.x - 12, RAIL_HEIGHT))
	var rail_box := StyleBoxFlat.new()
	rail_box.bg_color = UiTheme.WOOD_LIGHT
	rail_box.set_corner_radius_all(8)
	draw_style_box(rail_box, rail)

# ---------------------------------------------------------------------------
# Girdi: secme, surukleme, atma
# ---------------------------------------------------------------------------

func _on_tile_drag_started(view: TileView) -> void:
	if not interactive:
		return
	_drag_view = view
	_drag_index = _views.find(view)
	_drag_origin = view.position
	_drag_offset = view.get_global_mouse_position() - view.global_position
	_drag_moved = false
	view.z_index = 10
	move_child(view, get_child_count() - 1)

func _on_tile_pressed(view: TileView) -> void:
	# Surukleme olmadiysa bu bir tiklamadir.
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
		var mouse: Vector2 = get_global_mouse_position()
		var target: Vector2 = mouse - _drag_offset - global_position
		if not _drag_moved and target.distance_to(_drag_origin) > DRAG_THRESHOLD:
			_drag_moved = true
		_drag_view.position = target
		if _drag_moved:
			_reorder_during_drag(target.x)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_finish_drag()

## Surukleme sirasinda diger taslar yer acar.
func _reorder_during_drag(x_position: float) -> void:
	var count: int = _views.size()
	if count <= 1:
		return
	var step: float = maxf(1.0, _tile_size.x + TILE_GAP)
	var total_width: float = step * (count - 1) + _tile_size.x
	var start_x: float = (size.x - total_width) * 0.5
	var target_index: int = clampi(int(round((x_position - start_x) / step)), 0, count - 1)
	if target_index == _drag_index:
		return
	_views.remove_at(_drag_index)
	_views.insert(target_index, _drag_view)
	_drag_index = target_index
	_relayout(true)

func _finish_drag() -> void:
	var view: TileView = _drag_view
	_drag_view = null
	if view == null:
		return
	view.z_index = 0

	if _drag_moved:
		# Yukari dogru surukleme = tasi at.
		var dragged_up: bool = view.position.y < _drag_origin.y - DISCARD_DRAG_DISTANCE
		if dragged_up and can_discard and interactive:
			tile_discard_requested.emit(view.tile_id)
			_drag_moved = false
			return
		# Yeni sirayi kaydet.
		var order: Array[int] = []
		for item in _views:
			order.append(item.tile_id)
		tiles = order
		order_changed.emit(current_order())
		AudioManager.play("tile")
	_drag_moved = false
	_relayout(true)
