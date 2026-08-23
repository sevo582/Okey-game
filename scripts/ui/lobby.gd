## Cevrim ici oyun lobisi.
##
## Oda kodunu gosterir, katilan oyuncularin listesini canli olarak gunceller
## ve 4 oyuncu tamamlandiginda oyunu otomatik baslatir. Oda sahibi dilerse
## eksik koltuklari yapay zeka ile doldurup erken de baslatabilir.
extends Control

## 4 oyuncu tamamlandiginda oyunun baslamasi icin beklenen kisa sure.
const AUTO_START_DELAY: float = 1.5

@onready var _code_label: Label = $Center/Panel/Column/CodeLabel
@onready var _players_label: Label = $Center/Panel/Column/PlayersLabel
@onready var _player_list: VBoxContainer = $Center/Panel/Column/PlayerList
@onready var _start_button: Button = $Center/Panel/Column/Buttons/StartButton
@onready var _leave_button: Button = $Center/Panel/Column/Buttons/LeaveButton
@onready var _copy_button: Button = $Center/Panel/Column/CopyButton
@onready var _status_label: Label = $StatusLabel

var _room: Dictionary = {}
var _auto_start_pending: bool = false

func _ready() -> void:
	_start_button.pressed.connect(_on_start_pressed)
	_leave_button.pressed.connect(_on_leave_pressed)
	_copy_button.pressed.connect(_on_copy_pressed)

	Net.room_updated.connect(_apply_room)
	Net.message_received.connect(_on_message_received)
	Net.error_received.connect(_on_net_error)
	Net.left_room.connect(_on_left_room)

	var payload: Dictionary = SceneRouter.take_payload()
	if payload.is_empty():
		payload = {
			"code": Net.room_code, "seat": Net.my_seat,
			"host": Net.is_host, "players": Net.room_players,
		}
	_apply_room(payload)

## Oda bilgilerini ekrana yansitir.
func _apply_room(room: Dictionary) -> void:
	_room = room
	_code_label.text = String(room.get("code", "------"))
	var players: Array = room.get("players", [])
	_players_label.text = "Oyuncular (%d/4)" % players.size()

	# Oyuncu listesini yeniden kur.
	for child in _player_list.get_children():
		child.queue_free()
	for seat in range(OkeyRules.PLAYER_COUNT):
		var entry: Dictionary = _player_at(players, seat)
		_player_list.add_child(_make_row(seat, entry))

	var is_host: bool = bool(room.get("host", false))
	_start_button.visible = is_host
	_start_button.disabled = not is_host or players.size() < 1
	if is_host:
		_start_button.text = "Oyunu Baslat" if players.size() >= OkeyRules.PLAYER_COUNT \
			else "Yapay Zeka ile Baslat"
		_status_label.text = "Oda sahibisiniz."
	else:
		_status_label.text = "Oda sahibinin oyunu baslatmasi bekleniyor..."

	if players.size() >= OkeyRules.PLAYER_COUNT and is_host and not _auto_start_pending:
		_auto_start_pending = true
		_status_label.text = "Oda doldu! Oyun basliyor..."
		await get_tree().create_timer(AUTO_START_DELAY).timeout
		if is_inside_tree():
			_start_game()

## Bir oyuncu satiri olusturur.
func _make_row(seat: int, entry: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var seat_label := Label.new()
	seat_label.text = "%d." % (seat + 1)
	seat_label.custom_minimum_size = Vector2(26, 0)
	seat_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	row.add_child(seat_label)

	var name_label := Label.new()
	if entry.is_empty():
		name_label.text = "Bos koltuk — bekleniyor"
		name_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	else:
		var suffix: String = ""
		if bool(entry.get("host", false)):
			suffix += "  (oda sahibi)"
		if int(entry.get("seat", -1)) == Net.my_seat:
			suffix += "  — siz"
		name_label.text = String(entry.get("name", "Oyuncu")) + suffix
		if not bool(entry.get("connected", true)):
			name_label.text += "  [baglanti bekleniyor]"
			name_label.add_theme_color_override("font_color", UiTheme.DANGER)
	row.add_child(name_label)
	return row

func _player_at(players: Array, seat: int) -> Dictionary:
	for entry in players:
		if typeof(entry) == TYPE_DICTIONARY and int(entry.get("seat", -1)) == seat:
			return entry
	return {}

# ---------------------------------------------------------------------------
# Eylemler
# ---------------------------------------------------------------------------

func _on_start_pressed() -> void:
	AudioManager.play("click")
	_start_game()

## Oda sahibi oyunu baslatir: once herkese haber verir, sonra masaya gecer.
func _start_game() -> void:
	if not bool(_room.get("host", false)):
		return
	Net.mark_room_started()
	Net.send_to_all({"k": NetProtocol.G_START})
	_goto_table()

func _on_message_received(_from_seat: int, data: Dictionary) -> void:
	if String(data.get("k", "")) == NetProtocol.G_START:
		_goto_table()

func _goto_table() -> void:
	SceneRouter.goto_game({
		"mode": "online",
		"seat": Net.my_seat,
		"host": Net.is_host,
		"players": Net.room_players,
		"code": Net.room_code,
	})

func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(String(_room.get("code", "")))
	_status_label.text = "Oda kodu panoya kopyalandi."
	AudioManager.play("click")

func _on_leave_pressed() -> void:
	AudioManager.play("click")
	Net.leave_room()
	SceneRouter.goto_main_menu()

func _on_left_room() -> void:
	if is_inside_tree():
		SceneRouter.goto_main_menu()

func _on_net_error(_code: String, message: String) -> void:
	_status_label.text = message
	_status_label.add_theme_color_override("font_color", UiTheme.DANGER)
