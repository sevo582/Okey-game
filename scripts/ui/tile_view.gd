## Tek bir Okey tasinin gorsel temsili.
##
## Tas tamamen kod ile cizilir (`_draw`): projeye gorsel dosyasi eklemeye
## gerek kalmaz, her cozunurlukte keskin gorunur ve renkler tek yerden
## (UiTheme) yonetilir.
##
## Durumlar:
##   * face_down  : Rakiplerin taslari icin kapali yuz
##   * selected   : Oyuncunun sectigi tas (yukari kalkar, altin cerceve)
##   * highlight  : Tamamlanmis per / bitirici tas vurgusu
class_name TileView
extends Control

signal tile_pressed(view: TileView)
signal tile_drag_started(view: TileView)

enum Highlight { NONE, MELD, PARTIAL, WINNING }

## Cerceve renkleri (vurgu turune gore).
const HIGHLIGHT_COLORS: Dictionary = {
	Highlight.MELD: Color("#3ec98a"),
	Highlight.PARTIAL: Color("#5f9ea0"),
	Highlight.WINNING: Color("#f0b429"),
}

## Secili tasin yukari kalkma miktari (piksel).
const LIFT: float = 14.0

var tile_id: int = OkeyTile.INVALID_ID
var face_down: bool = false
var selected: bool = false
var highlight: int = Highlight.NONE
var interactive: bool = true

var _is_okey: bool = false        ## Bu tas joker mi? (altin yildiz rozeti)
var _is_fake_joker: bool = false
var _color_index: int = 0
var _number: int = 0

## Cizimde kullanilan bicimler bir kez uretilip paylasilir.
static var _face_box: StyleBoxFlat = null
static var _back_box: StyleBoxFlat = null
static var _shadow_box: StyleBoxFlat = null

func _init() -> void:
	custom_minimum_size = UiTheme.TILE_SIZE
	size = UiTheme.TILE_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	pivot_offset = UiTheme.TILE_SIZE * 0.5

## Tasi ayarlar. `rules` verilirse okey/sahte okey durumu hesaplanir.
func set_tile(new_tile_id: int, rules: OkeyRules = null) -> void:
	tile_id = new_tile_id
	_is_fake_joker = OkeyTile.is_fake_joker_id(tile_id)
	_color_index = maxi(0, OkeyTile.color_of(tile_id))
	_number = OkeyTile.number_of(tile_id)
	_is_okey = rules != null and rules.is_okey(tile_id)
	if _is_fake_joker and rules != null and rules.indicator_id != OkeyTile.INVALID_ID:
		# Sahte okey gostergenin degerini tasir; oyuncunun gormesi icin
		# uzerine gostergenin rengi/sayisi da islenir.
		_color_index = rules.effective_color(tile_id)
		_number = rules.effective_number(tile_id)
	queue_redraw()

func set_face_down(value: bool) -> void:
	if face_down == value:
		return
	face_down = value
	queue_redraw()

func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	queue_redraw()

func set_highlight(value: int) -> void:
	if highlight == value:
		return
	highlight = value
	queue_redraw()

# ---------------------------------------------------------------------------
# Cizim
# ---------------------------------------------------------------------------

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	_ensure_styles()

	# Golge — tasin masadan yukselmis gorunmesini saglar.
	draw_style_box(_shadow_box, Rect2(rect.position + Vector2(2, 4), rect.size))

	if face_down:
		_draw_back(rect)
	else:
		_draw_face(rect)

	_draw_border(rect)

## Tasin on yuzu: sayi, nokta ve (varsa) okey rozeti.
func _draw_face(rect: Rect2) -> void:
	draw_style_box(_face_box, rect)

	# Ust kenardaki acik cizgi, fildisi tasa hafif bir kabartma hissi verir.
	draw_line(rect.position + Vector2(6, 4), rect.position + Vector2(rect.size.x - 6, 4),
		Color(1, 1, 1, 0.65), 2.0)

	var font: Font = ThemeDB.fallback_font
	var tint: Color = UiTheme.TILE_FACE

	if _is_fake_joker:
		_draw_star(rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.38),
			rect.size.y * 0.20, UiTheme.ACCENT)
		var label_size: int = maxi(9, int(rect.size.y * 0.15))
		draw_string(font, rect.position + Vector2(0, rect.size.y * 0.78), "SAHTE",
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, label_size, Color("#8a7a55"))
		return

	if _number >= OkeyTile.MIN_NUMBER:
		tint = OkeyTile.COLOR_VALUES[_color_index]
		var font_size: int = maxi(12, int(rect.size.y * 0.44))
		# draw_string dikey olarak taban cizgisine hizalar; ortalamak icin kaydir.
		var baseline: float = rect.size.y * 0.58
		draw_string(font, rect.position + Vector2(0, baseline), str(_number),
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, tint)
		# Gercek okey taslarindaki gibi sayinin altinda kucuk bir nokta.
		draw_circle(rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.775),
			maxf(2.0, rect.size.y * 0.045), tint)

	if _is_okey:
		# Joker rozeti: sag ust kosede kucuk altin yildiz.
		_draw_star(rect.position + Vector2(rect.size.x - 11, 12), 7.0, UiTheme.ACCENT)

## Tasin arkasi (rakiplerin taslari).
func _draw_back(rect: Rect2) -> void:
	draw_style_box(_back_box, rect)
	var inset: Rect2 = Rect2(rect.position + Vector2(7, 7), rect.size - Vector2(14, 14))
	draw_rect(inset, Color(1, 1, 1, 0.06), false, 2.0)
	draw_circle(rect.position + rect.size * 0.5, rect.size.x * 0.16, Color(1, 1, 1, 0.08))

## Secim / vurgu cercevesi.
func _draw_border(rect: Rect2) -> void:
	var border_color: Color = Color(0, 0, 0, 0)
	var width: float = 3.0
	if selected:
		border_color = UiTheme.ACCENT
		width = 3.5
	elif highlight != Highlight.NONE and HIGHLIGHT_COLORS.has(highlight):
		border_color = HIGHLIGHT_COLORS[highlight]
	if border_color.a <= 0.0:
		return
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = border_color
	box.set_border_width_all(int(width))
	box.set_corner_radius_all(int(UiTheme.TILE_CORNER))
	draw_style_box(box, rect)

## Bes kollu yildiz cizer (okey rozeti ve sahte okey sembolu icin).
func _draw_star(center: Vector2, radius: float, color: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for i in range(10):
		var angle: float = -PI / 2.0 + i * PI / 5.0
		var r: float = radius if i % 2 == 0 else radius * 0.45
		points.append(center + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(points, color)

## Paylasilan bicimleri (bir kez) olusturur.
static func _ensure_styles() -> void:
	if _face_box != null:
		return
	_face_box = StyleBoxFlat.new()
	_face_box.bg_color = UiTheme.TILE_FACE
	_face_box.set_corner_radius_all(int(UiTheme.TILE_CORNER))
	_face_box.border_color = UiTheme.TILE_FACE_EDGE
	_face_box.set_border_width_all(1)

	_back_box = StyleBoxFlat.new()
	_back_box.bg_color = UiTheme.TILE_BACK
	_back_box.set_corner_radius_all(int(UiTheme.TILE_CORNER))
	_back_box.border_color = UiTheme.TILE_BACK_EDGE
	_back_box.set_border_width_all(2)

	_shadow_box = StyleBoxFlat.new()
	_shadow_box.bg_color = UiTheme.TILE_SHADOW
	_shadow_box.set_corner_radius_all(int(UiTheme.TILE_CORNER))

# ---------------------------------------------------------------------------
# Girdi
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			tile_drag_started.emit(self)
		else:
			tile_pressed.emit(self)
