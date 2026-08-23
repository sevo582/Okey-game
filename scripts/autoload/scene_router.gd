## Sahne yonlendirici (autoload).
##
## Sahneler arasi gecisi yumusak bir kararma efektiyle yapar ve sahneler
## arasinda veri tasimayi (ornegin oda kodunu oyun masasina iletmek) saglar.
extends Node

## Sahne yollari — tek yerden yonetmek icin.
const SCENE_MAIN_MENU: String = "res://scenes/ui/main_menu.tscn"
const SCENE_LOBBY: String = "res://scenes/ui/lobby.tscn"
const SCENE_GAME: String = "res://scenes/game/game_table.tscn"

const FADE_TIME: float = 0.22

## Bir sonraki sahnenin okuyacagi veri.
var payload: Dictionary = {}

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect
var _busy: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Ortak tema tum arayuze uygulanir.
	get_tree().root.theme = UiTheme.build()
	_build_fade_layer()

func _build_fade_layer() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 128
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)

## Sahneyi kararma efektiyle degistirir.
func goto_scene(path: String, data: Dictionary = {}) -> void:
	if _busy:
		return
	_busy = true
	payload = data
	if not GameSettings.animations_enabled:
		_swap_scene(path)
		_busy = false
		return

	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween: Tween = create_tween()
	tween.tween_property(_fade_rect, "color:a", 1.0, FADE_TIME)
	await tween.finished
	_swap_scene(path)
	# Yeni sahnenin ilk karesini bekle, sonra ac.
	await get_tree().process_frame
	var out: Tween = create_tween()
	out.tween_property(_fade_rect, "color:a", 0.0, FADE_TIME)
	await out.finished
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false

func _swap_scene(path: String) -> void:
	var error: int = get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("Sahne yuklenemedi: %s (hata %d)" % [path, error])

## Kisayollar
func goto_main_menu() -> void:
	goto_scene(SCENE_MAIN_MENU)

func goto_lobby(data: Dictionary = {}) -> void:
	goto_scene(SCENE_LOBBY, data)

func goto_game(data: Dictionary = {}) -> void:
	goto_scene(SCENE_GAME, data)

## Sahne acildiginda tasinan veriyi okur (bir kez).
func take_payload() -> Dictionary:
	var data: Dictionary = payload.duplicate(true)
	payload.clear()
	return data
