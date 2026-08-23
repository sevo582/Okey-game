## Arayuz temasi — tum renkler ve bicimler tek yerden yonetilir.
##
## Tema kod icinde uretilir; boylece proje ek kaynak dosyasi (font, doku)
## gerektirmez ve renk paleti tek noktadan degistirilebilir.
class_name UiTheme
extends RefCounted

# --- Renk paleti -----------------------------------------------------------
const BG: Color = Color("#0b1712")            ## En arka plan
const FELT: Color = Color("#15704a")          ## Masa cuhasi (acik)
const FELT_DARK: Color = Color("#0c4530")     ## Masa cuhasi (koyu, kenarlar)
const WOOD: Color = Color("#4a3421")          ## Masa kenari / istaka ahsabi
const WOOD_LIGHT: Color = Color("#6b4c30")
const PANEL: Color = Color("#122a21")         ## Panel zemini
const PANEL_LIGHT: Color = Color("#1b3a2d")
const ACCENT: Color = Color("#f0b429")        ## Altin vurgu (sira, okey)
const ACCENT_SOFT: Color = Color("#ffd97a")
const SUCCESS: Color = Color("#3ec98a")
const DANGER: Color = Color("#e2574c")
const TEXT: Color = Color("#f2f7f4")
const TEXT_DIM: Color = Color("#9db5aa")

# --- Tas renkleri ----------------------------------------------------------
const TILE_FACE: Color = Color("#f7f1e2")     ## Tas on yuzu
const TILE_FACE_EDGE: Color = Color("#ddd2b8")
const TILE_SHADOW: Color = Color(0, 0, 0, 0.35)
const TILE_BACK: Color = Color("#1f5f45")     ## Tasin arkasi (kapali tas)
const TILE_BACK_EDGE: Color = Color("#15422f")

# --- Olculer ---------------------------------------------------------------
const TILE_SIZE: Vector2 = Vector2(56, 80)
const TILE_CORNER: float = 7.0
const RACK_PADDING: float = 12.0

## Tum arayuz icin ortak temayi uretir.
static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 16

	_setup_button(theme)
	_setup_panel(theme)
	_setup_line_edit(theme)
	_setup_labels(theme)
	_setup_misc(theme)
	return theme

static func _flat(color: Color, radius: float = 10.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box

static func _setup_button(theme: Theme) -> void:
	var normal: StyleBoxFlat = _flat(PANEL_LIGHT)
	normal.border_width_bottom = 3
	normal.border_color = Color(0, 0, 0, 0.25)
	var hover: StyleBoxFlat = _flat(PANEL_LIGHT.lightened(0.12))
	hover.border_width_bottom = 3
	hover.border_color = Color(0, 0, 0, 0.25)
	var pressed: StyleBoxFlat = _flat(PANEL_LIGHT.darkened(0.15))
	var disabled: StyleBoxFlat = _flat(PANEL.lightened(0.03))

	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("disabled", "Button", disabled)
	theme.set_stylebox("focus", "Button", _flat(Color(0, 0, 0, 0)))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", ACCENT)
	theme.set_color("font_disabled_color", "Button", TEXT_DIM.darkened(0.2))
	theme.set_font_size("font_size", "Button", 17)

static func _setup_panel(theme: Theme) -> void:
	var panel: StyleBoxFlat = _flat(PANEL, 14.0)
	panel.content_margin_left = 18
	panel.content_margin_right = 18
	panel.content_margin_top = 16
	panel.content_margin_bottom = 16
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "Panel", panel)

static func _setup_line_edit(theme: Theme) -> void:
	var normal: StyleBoxFlat = _flat(Color("#0d1f18"), 8.0)
	normal.border_width_bottom = 2
	normal.border_color = PANEL_LIGHT
	var focus: StyleBoxFlat = _flat(Color("#0d1f18"), 8.0)
	focus.border_width_bottom = 2
	focus.border_color = ACCENT
	theme.set_stylebox("normal", "LineEdit", normal)
	theme.set_stylebox("focus", "LineEdit", focus)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	theme.set_color("caret_color", "LineEdit", ACCENT)
	theme.set_font_size("font_size", "LineEdit", 18)

static func _setup_labels(theme: Theme) -> void:
	theme.set_color("font_color", "Label", TEXT)
	theme.set_font_size("font_size", "Label", 16)

static func _setup_misc(theme: Theme) -> void:
	theme.set_color("font_color", "CheckBox", TEXT)
	theme.set_color("font_color", "OptionButton", TEXT)
	theme.set_stylebox("normal", "OptionButton", _flat(PANEL_LIGHT))
	theme.set_stylebox("hover", "OptionButton", _flat(PANEL_LIGHT.lightened(0.12)))
	theme.set_stylebox("pressed", "OptionButton", _flat(PANEL_LIGHT.darkened(0.15)))
	theme.set_stylebox("focus", "OptionButton", _flat(Color(0, 0, 0, 0)))
	theme.set_color("font_color", "HSlider", TEXT)
