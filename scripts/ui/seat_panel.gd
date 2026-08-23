## Bir oyuncunun masa kenarindaki bilgi paneli.
##
## Gosterdikleri: ad, mac puani, elindeki tas sayisi, sira durumu ve
## (cevrim ici oyunda) baglanti durumu. Sirasi gelen oyuncunun paneli
## altin cerceveyle yaniz sonup yanar.
class_name SeatPanel
extends Control

const PANEL_SIZE: Vector2 = Vector2(196, 104)
## Dar ekranlarda ve yerel oyuncu icin kullanilan kucuk kip
## (kendi taslarimizi zaten istakada gordugumuz icin yelpazeye gerek yok).
const COMPACT_SIZE: Vector2 = Vector2(172, 58)
## Panelin altinda gosterilen kucuk kapali taslarin olculeri.
const MINI_TILE: Vector2 = Vector2(11, 20)
const MINI_STEP: float = 12.0

var seat: int = 0
var is_active: bool = false
var is_connected_player: bool = true
var is_ai: bool = false
var tile_count: int = 0
var compact: bool = false

var _name_label: Label
var _detail_label: Label
var _pulse: float = 0.0

func _ready() -> void:
	_apply_size()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	set_process(true)

## Panelin kucuk kipte olup olmadigini ayarlar.
func set_compact(value: bool) -> void:
	if compact == value:
		return
	compact = value
	_apply_size()
	if _name_label != null:
		_name_label.add_theme_font_size_override("font_size", 14 if compact else 17)
		_detail_label.position = Vector2(12, 30) if compact else Vector2(14, 36)
		_detail_label.add_theme_font_size_override("font_size", 12 if compact else 14)
	queue_redraw()

func _apply_size() -> void:
	var target: Vector2 = COMPACT_SIZE if compact else PANEL_SIZE
	custom_minimum_size = target
	size = target

func _build() -> void:
	_name_label = Label.new()
	_name_label.position = Vector2(12, 8) if compact else Vector2(14, 10)
	_name_label.add_theme_font_size_override("font_size", 14 if compact else 17)
	add_child(_name_label)

	_detail_label = Label.new()
	_detail_label.position = Vector2(12, 30) if compact else Vector2(14, 36)
	_detail_label.add_theme_font_size_override("font_size", 12 if compact else 14)
	_detail_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	add_child(_detail_label)

## Panel bilgilerini gunceller.
func update_info(info: Dictionary, active: bool) -> void:
	seat = int(info.get("seat", seat))
	is_ai = bool(info.get("ai", false))
	is_connected_player = bool(info.get("connected", true))
	is_active = active

	var display_name: String = String(info.get("name", "Oyuncu"))
	if is_ai:
		display_name += "  •  YZ"
	_name_label.text = display_name
	_name_label.add_theme_color_override("font_color",
		UiTheme.TEXT if is_connected_player else UiTheme.TEXT_DIM)

	tile_count = int(info.get("tiles", 0))
	var score: int = int(info.get("score", 0))
	var status: String = "%d tas   |   %d puan" % [tile_count, score]
	if not is_connected_player:
		status = "Baglanti bekleniyor..."
	_detail_label.text = status
	queue_redraw()

func _process(delta: float) -> void:
	if not is_active:
		return
	_pulse += delta * 3.0
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.PANEL if is_connected_player else UiTheme.PANEL.darkened(0.25)
	box.bg_color.a = 0.92
	box.set_corner_radius_all(12)
	box.set_border_width_all(2)
	if is_active:
		# Sira bu oyuncuda: yumusak bir nabiz efekti.
		var glow: float = 0.55 + 0.45 * sin(_pulse)
		box.border_color = Color(UiTheme.ACCENT.r, UiTheme.ACCENT.g, UiTheme.ACCENT.b, glow)
		box.set_border_width_all(3)
	else:
		box.border_color = Color(1, 1, 1, 0.06)
	draw_style_box(box, rect)

	# Sol kenarda oyuncunun durum seridi
	var strip_color: Color = UiTheme.ACCENT if is_active else (
		UiTheme.SUCCESS if is_connected_player else UiTheme.DANGER)
	var strip := StyleBoxFlat.new()
	strip.bg_color = strip_color
	strip.set_corner_radius_all(3)
	var strip_margin: float = 10.0 if compact else 12.0
	draw_style_box(strip, Rect2(Vector2(5, strip_margin),
		Vector2(4, size.y - strip_margin * 2.0 - (0.0 if compact else 16.0))))

	if not compact:
		_draw_mini_tiles()

## Oyuncunun elindeki tas sayisini kucuk kapali taslarla gosterir —
## masaya gercek bir istaka hissi verir.
func _draw_mini_tiles() -> void:
	if tile_count <= 0:
		return
	var count: int = mini(tile_count, OkeyRules.DEALER_HAND_SIZE)
	var total_width: float = MINI_STEP * (count - 1) + MINI_TILE.x
	var start_x: float = (size.x - total_width) * 0.5
	var y: float = size.y - MINI_TILE.y - 8.0
	for i in range(count):
		var box := StyleBoxFlat.new()
		box.bg_color = UiTheme.TILE_BACK if is_connected_player else UiTheme.TILE_BACK.darkened(0.35)
		box.set_corner_radius_all(3)
		box.border_color = UiTheme.TILE_BACK_EDGE
		box.set_border_width_all(1)
		draw_style_box(box, Rect2(Vector2(start_x + MINI_STEP * i, y), MINI_TILE))
