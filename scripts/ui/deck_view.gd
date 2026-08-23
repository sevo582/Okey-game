## Masanin ortasindaki deste ve gosterge tasi.
##
## Deste, ust uste dizilmis kapali taslar olarak cizilir ve kalan tas sayisi
## uzerinde gosterilir. Yaninda gosterge tasi ile okey bilgisi durur.
class_name DeckView
extends Control

signal deck_pressed()

const VIEW_SIZE: Vector2 = Vector2(210, 120)
const STACK_LAYERS: int = 6

var remaining: int = 0
var selectable: bool = false

var _indicator_view: TileView
var _count_label: Label
var _okey_label: Label

func _ready() -> void:
	custom_minimum_size = VIEW_SIZE
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP

	_indicator_view = TileView.new()
	_indicator_view.interactive = false
	_indicator_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicator_view.position = Vector2(118, 14)
	_indicator_view.visible = false
	add_child(_indicator_view)

	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 15)
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.position = Vector2(6, 96)
	_count_label.size.x = 96
	add_child(_count_label)

	_okey_label = Label.new()
	_okey_label.add_theme_font_size_override("font_size", 12)
	_okey_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	_okey_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_okey_label.position = Vector2(108, 96)
	_okey_label.size.x = 96
	add_child(_okey_label)

## Deste ve gosterge bilgisini gunceller.
func update_deck(remaining_count: int, indicator_id: int, rules: OkeyRules, is_selectable: bool) -> void:
	remaining = remaining_count
	selectable = is_selectable
	_count_label.text = "Deste: %d" % remaining
	if indicator_id != OkeyTile.INVALID_ID and rules != null:
		_indicator_view.visible = true
		_indicator_view.set_tile(indicator_id, rules)
		_okey_label.text = "Gosterge\nOkey: %s %d" % [
			OkeyTile.COLOR_NAMES[rules.okey_color], rules.okey_number]
	else:
		_indicator_view.visible = false
		_okey_label.text = ""
	queue_redraw()

func _draw() -> void:
	var base := Rect2(Vector2(20, 10), UiTheme.TILE_SIZE)
	if remaining <= 0:
		var empty_box := StyleBoxFlat.new()
		empty_box.draw_center = false
		empty_box.border_color = Color(1, 1, 1, 0.12)
		empty_box.set_border_width_all(2)
		empty_box.set_corner_radius_all(8)
		draw_style_box(empty_box, base)
		return

	# Kalan tas sayisina gore yigin yuksekligi
	var layers: int = clampi(int(remaining / 9), 1, STACK_LAYERS)
	for i in range(layers):
		var offset: float = float(layers - i - 1) * 3.0
		var box := StyleBoxFlat.new()
		box.bg_color = UiTheme.TILE_BACK.darkened(0.05 * (layers - i - 1))
		box.set_corner_radius_all(int(UiTheme.TILE_CORNER))
		box.border_color = UiTheme.TILE_BACK_EDGE
		box.set_border_width_all(1)
		draw_style_box(box, Rect2(base.position + Vector2(offset, -offset), base.size))

	if selectable:
		var marker := StyleBoxFlat.new()
		marker.draw_center = false
		marker.border_color = UiTheme.ACCENT
		marker.set_border_width_all(3)
		marker.set_corner_radius_all(10)
		draw_style_box(marker, base.grow(6.0))

func _gui_input(event: InputEvent) -> void:
	if not selectable:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		deck_pressed.emit()
