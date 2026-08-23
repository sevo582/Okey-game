## Ana menu ekrani.
##
## Buradan tek oyunculu oyun baslatilir, cevrim ici oda olusturulur veya
## var olan bir odaya kod ile katilinir. Ayarlar ve "Odaya Katil" pencereleri
## kod ile olusturulan basit ortu panellerdir.
extends Control

@onready var _name_input: LineEdit = $Center/Panel/Column/NameRow/NameInput
@onready var _status_label: Label = $StatusLabel

var _dialog_backdrop: ColorRect = null
var _dialog: PanelContainer = null
var _code_input: LineEdit = null
var _pending_action: String = ""

func _ready() -> void:
	_name_input.text = GameSettings.player_name
	_name_input.text_changed.connect(_on_name_changed)

	$Center/Panel/Column/SinglePlayerButton.pressed.connect(_on_single_player)
	$Center/Panel/Column/CreateRoomButton.pressed.connect(_on_create_room)
	$Center/Panel/Column/JoinRoomButton.pressed.connect(_on_join_room)
	$Center/Panel/Column/SettingsButton.pressed.connect(_on_settings)
	$Center/Panel/Column/QuitButton.pressed.connect(_on_quit)

	Net.room_updated.connect(_on_room_updated)
	Net.error_received.connect(_on_net_error)
	Net.connection_state_changed.connect(_on_connection_state)
	_status_label.text = ""

func _on_name_changed(new_text: String) -> void:
	GameSettings.player_name = new_text
	GameSettings.save_settings()

# ---------------------------------------------------------------------------
# Menu eylemleri
# ---------------------------------------------------------------------------

func _on_single_player() -> void:
	AudioManager.play("click")
	SceneRouter.goto_game({"mode": "local"})

func _on_create_room() -> void:
	AudioManager.play("click")
	_pending_action = "create"
	_set_status("Oda olusturuluyor...")
	Net.create_room(GameSettings.sanitized_name())

func _on_join_room() -> void:
	AudioManager.play("click")
	_show_join_dialog()

func _on_settings() -> void:
	AudioManager.play("click")
	_show_settings_dialog()

func _on_quit() -> void:
	get_tree().quit()

# ---------------------------------------------------------------------------
# Ag geri bildirimleri
# ---------------------------------------------------------------------------

func _on_room_updated(room: Dictionary) -> void:
	_close_dialog()
	_set_status("")
	SceneRouter.goto_lobby(room)

func _on_net_error(_code: String, message: String) -> void:
	_pending_action = ""
	_set_status(message, true)

func _on_connection_state(state: int) -> void:
	if state == Net.State.CONNECTING:
		_set_status("Sunucuya baglaniliyor...")

func _set_status(message: String, is_error: bool = false) -> void:
	_status_label.text = message
	_status_label.add_theme_color_override("font_color",
		UiTheme.DANGER if is_error else UiTheme.TEXT_DIM)

# ---------------------------------------------------------------------------
# Ortu pencereleri (odaya katil / ayarlar)
# ---------------------------------------------------------------------------

## Ortak pencere govdesi olusturur ve icine yerlestirilecek kolonu dondurur.
func _open_dialog(title_text: String) -> VBoxContainer:
	_close_dialog()

	_dialog_backdrop = ColorRect.new()
	_dialog_backdrop.color = Color(0, 0, 0, 0.55)
	_dialog_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dialog_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog_backdrop.add_child(center)

	_dialog = PanelContainer.new()
	center.add_child(_dialog)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.custom_minimum_size = Vector2(360, 0)
	_dialog.add_child(column)

	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	return column

func _close_dialog() -> void:
	if _dialog_backdrop != null:
		_dialog_backdrop.queue_free()
		_dialog_backdrop = null
		_dialog = null
		_code_input = null

func _show_join_dialog() -> void:
	var column: VBoxContainer = _open_dialog("Odaya Katil")

	var info := Label.new()
	info.text = "Arkadasinizdan aldiginiz 6 haneli oda kodunu girin."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	column.add_child(info)

	_code_input = LineEdit.new()
	_code_input.placeholder_text = "ORNEK: K7M2QP"
	_code_input.max_length = RoomCode.LENGTH
	_code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_input.add_theme_font_size_override("font_size", 26)
	_code_input.text = GameSettings.last_room_code
	_code_input.text_changed.connect(_on_code_typed)
	column.add_child(_code_input)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)

	var cancel := Button.new()
	cancel.text = "Vazgec"
	cancel.pressed.connect(_close_dialog)
	row.add_child(cancel)

	var join := Button.new()
	join.text = "Katil"
	join.pressed.connect(_on_join_confirmed)
	row.add_child(join)

	_code_input.grab_focus()

## Kod yazilirken buyuk harfe cevirir ve gecersiz karakterleri temizler.
func _on_code_typed(new_text: String) -> void:
	var normalized: String = RoomCode.normalize(new_text)
	if normalized != new_text:
		_code_input.text = normalized
		_code_input.caret_column = normalized.length()

func _on_join_confirmed() -> void:
	var code: String = RoomCode.normalize(_code_input.text)
	if not RoomCode.is_valid(code):
		_set_status("Oda kodu 6 karakter olmalidir.", true)
		return
	AudioManager.play("click")
	_pending_action = "join"
	_set_status("Odaya katiliniyor...")
	Net.join_room(code, GameSettings.sanitized_name())

func _show_settings_dialog() -> void:
	var column: VBoxContainer = _open_dialog("Ayarlar")

	# Zorluk secimi
	column.add_child(_make_label("Yapay zeka zorlugu"))
	var difficulty := OptionButton.new()
	difficulty.add_item("Kolay", OkeyAI.Difficulty.EASY)
	difficulty.add_item("Normal", OkeyAI.Difficulty.NORMAL)
	difficulty.add_item("Zor", OkeyAI.Difficulty.HARD)
	difficulty.selected = GameSettings.ai_difficulty
	difficulty.item_selected.connect(func(index: int) -> void:
		GameSettings.ai_difficulty = index
		GameSettings.save_settings())
	column.add_child(difficulty)

	# Hedef puan
	column.add_child(_make_label("Maci kazanmak icin gereken puan"))
	var target := SpinBox.new()
	target.min_value = 1
	target.max_value = 20
	target.value = GameSettings.target_score
	target.value_changed.connect(func(value: float) -> void:
		GameSettings.target_score = int(value)
		GameSettings.save_settings())
	column.add_child(target)

	# Ses
	var sound := CheckBox.new()
	sound.text = "Ses efektleri"
	sound.button_pressed = GameSettings.sound_enabled
	sound.toggled.connect(func(pressed: bool) -> void:
		GameSettings.sound_enabled = pressed
		GameSettings.save_settings())
	column.add_child(sound)

	# Animasyonlar
	var animations := CheckBox.new()
	animations.text = "Animasyonlar"
	animations.button_pressed = GameSettings.animations_enabled
	animations.toggled.connect(func(pressed: bool) -> void:
		GameSettings.animations_enabled = pressed
		GameSettings.save_settings())
	column.add_child(animations)

	# Sunucu adresi
	column.add_child(_make_label("Cevrim ici sunucu adresi"))
	var server := LineEdit.new()
	server.text = GameSettings.server_url
	server.placeholder_text = GameSettings.DEFAULT_SERVER_URL
	server.text_changed.connect(func(value: String) -> void:
		GameSettings.server_url = value
		GameSettings.save_settings())
	column.add_child(server)

	var close := Button.new()
	close.text = "Kapat"
	close.pressed.connect(_close_dialog)
	column.add_child(close)

func _make_label(text_value: String) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	label.add_theme_font_size_override("font_size", 14)
	return label
