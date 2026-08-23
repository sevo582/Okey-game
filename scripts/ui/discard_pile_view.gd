## Bir oyuncunun attigi taslarin yigini ("yer").
##
## Yalnizca en ustteki tas acikca gosterilir; altindakiler derinlik hissi
## icin hafif kaydirilmis dikdortgenler olarak cizilir. Oyuncunun solundaki
## yigin tiklanabilir olur (yerden tas alma).
class_name DiscardPileView
extends Control

signal pile_pressed(seat: int)

const VIEW_SIZE: Vector2 = Vector2(66, 92)
const STACK_OFFSET: float = 2.5
const MAX_SHADOW_TILES: int = 5

var seat: int = 0
var pile: Array = []
var selectable: bool = false   ## Yerel oyuncu bu yigindan tas alabilir mi?

var _top_view: TileView
var _count_label: Label
var _rules: OkeyRules = null

func _ready() -> void:
	custom_minimum_size = VIEW_SIZE
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP

	_top_view = TileView.new()
	_top_view.interactive = false
	_top_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_view.visible = false
	add_child(_top_view)

	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 12)
	_count_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_count_label.position = Vector2(0, VIEW_SIZE.y - 2)
	_count_label.size.x = VIEW_SIZE.x
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_count_label)

## Yigini gunceller.
func update_pile(new_pile: Array, rules: OkeyRules, is_selectable: bool) -> void:
	pile = new_pile
	_rules = rules
	selectable = is_selectable
	if pile.is_empty():
		_top_view.visible = false
		_count_label.text = ""
	else:
		_top_view.visible = true
		_top_view.set_tile(int(pile[-1]), rules)
		_top_view.size = UiTheme.TILE_SIZE * 0.92
		_top_view.position = (VIEW_SIZE - _top_view.size) * 0.5
		_count_label.text = "%d" % pile.size()
	queue_redraw()

func _draw() -> void:
	# Bos yigin icin ince kesikli cerceve
	if pile.is_empty():
		var empty_box := StyleBoxFlat.new()
		empty_box.draw_center = false
		empty_box.border_color = Color(1, 1, 1, 0.10)
		empty_box.set_border_width_all(2)
		empty_box.set_corner_radius_all(8)
		draw_style_box(empty_box, Rect2(Vector2(6, 6), size - Vector2(12, 12)))
		return

	# Alttaki taslarin golgeleri
	var shadow_count: int = mini(pile.size() - 1, MAX_SHADOW_TILES)
	for i in range(shadow_count):
		var offset: float = float(shadow_count - i) * STACK_OFFSET
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.86, 0.82, 0.72, 0.55)
		box.set_corner_radius_all(int(UiTheme.TILE_CORNER))
		var tile_size: Vector2 = UiTheme.TILE_SIZE * 0.92
		draw_style_box(box, Rect2((VIEW_SIZE - tile_size) * 0.5 + Vector2(offset, -offset), tile_size))

	# Alinabilir yiginlar altin cerceveyle isaretlenir.
	if selectable:
		var marker := StyleBoxFlat.new()
		marker.draw_center = false
		marker.border_color = UiTheme.ACCENT
		marker.set_border_width_all(3)
		marker.set_corner_radius_all(10)
		draw_style_box(marker, Rect2(Vector2(2, 2), size - Vector2(4, 4)))

func _gui_input(event: InputEvent) -> void:
	if not selectable:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		pile_pressed.emit(seat)
