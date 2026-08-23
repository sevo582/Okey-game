## Oyun masasi ekrani — oyunun gorsel merkezi.
##
## Sorumluluklari:
##   * Masa duzenini kurmak (koltuk panelleri, deste, atilan tas yiginlari,
##     istaka) ve ekran boyutuna gore yeniden yerlestirmek
##   * `GameSession` sinyallerini dinleyip arayuzu guncellemek
##   * Tas cekme/atma/dagitma animasyonlarini oynatmak
##   * Oyuncu girdilerini (tiklama, surukleme) oturuma iletmek
##
## Duzen tamamen kod ile kurulur; boylece masa her ekran oranina (bilgisayar
## ve mobil) ayni sekilde uyum saglar. Koltuklar yerel oyuncu her zaman altta
## olacak sekilde donduruler:
##     gorunum sirasi 0 = alt (ben), 1 = sag, 2 = ust, 3 = sol
## Sira saat yonunun tersine ilerler ve oyuncu solundaki oyuncunun attigi
## tasi alabilir — gercek masadaki duzenin aynisi.
extends Control

const RACK_MARGIN: float = 14.0
const FLIGHT_TIME: float = 0.3
const DEAL_STAGGER: float = 0.035
## Merkez sutununun (ust yigin + deste + alt yigin) tasarim yuksekligi.
## Ekran kisaysa bu sutun oranli olarak kucultulur.
const CENTER_COLUMN_HEIGHT: float = 332.0
## Panellerin kucuk kipe gectigi ekran yuksekligi.
const COMPACT_HEIGHT_LIMIT: float = 640.0

## Istaka yuksekligi ekran boyutuna gore hesaplanir (iki sira tas sigar).
var _rack_height: float = 200.0
## Yeni el basladiginda istaka duzeni bastan kurulur.
var _reset_rack_layout: bool = true

var session: GameSession = null

# --- Sahne dugumleri (kod ile olusturulur) ---
var _background: TableBackground
var _table_layer: Control
var _deck_view: DeckView
var _piles: Array[DiscardPileView] = []
var _seats: Array[SeatPanel] = []
var _rack: TileRack
var _anim_layer: Control
var _hud: Control
var _status_label: Label
var _round_label: Label
var _hint_label: Label
var _discard_button: Button
var _overlay: PanelContainer
var _overlay_title: Label
var _overlay_text: Label
var _overlay_button: Button
var _overlay_menu_button: Button
var _toast_label: Label

var _hint_enabled: bool = false
var _selected_tile: int = OkeyTile.INVALID_ID

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	resized.connect(_layout)
	# Once oturum KURULUR (baslatilmaz), sonra duzen hesaplanir: boylece
	# dagitim animasyonu dogru konumlardan (deste, koltuklar) yola cikar.
	_create_session()
	_layout()
	await get_tree().process_frame
	_layout()
	session.start_game()

func _exit_tree() -> void:
	if session != null:
		session.shutdown()

# ---------------------------------------------------------------------------
# Kurulum
# ---------------------------------------------------------------------------

## Sahneye gecerken verilen bilgiye gore yerel ya da cevrim ici oturum kurar.
## Oyunu baslatmaz — baslatma, duzen hesaplandiktan sonra yapilir.
func _create_session() -> void:
	var data: Dictionary = SceneRouter.take_payload()
	var mode: String = String(data.get("mode", "local"))

	if mode == "online":
		var online := OnlineSession.new()
		online.name = "OnlineSession"
		add_child(online)
		session = online
		online.setup(data)
	else:
		var local := LocalSession.new()
		local.name = "LocalSession"
		add_child(local)
		session = local
		local.setup(GameSettings.sanitized_name(), GameSettings.ai_difficulty, GameSettings.target_score)

	session.state_updated.connect(_on_state_updated)
	session.hand_updated.connect(_on_hand_updated)
	session.game_event.connect(_on_game_event)
	session.round_over.connect(_on_round_over)
	session.match_over.connect(_on_match_over)
	session.notice.connect(_on_notice)

func _build_ui() -> void:
	_background = TableBackground.new()
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_background)

	_table_layer = Control.new()
	_table_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_table_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_table_layer)

	_deck_view = DeckView.new()
	_deck_view.deck_pressed.connect(_on_deck_pressed)
	_table_layer.add_child(_deck_view)

	for seat in range(OkeyRules.PLAYER_COUNT):
		var pile := DiscardPileView.new()
		pile.seat = seat
		pile.pile_pressed.connect(_on_pile_pressed)
		_table_layer.add_child(pile)
		_piles.append(pile)

		var panel := SeatPanel.new()
		panel.seat = seat
		_table_layer.add_child(panel)
		_seats.append(panel)

	_rack = TileRack.new()
	_rack.tile_selected.connect(_on_tile_selected)
	_rack.tile_discard_requested.connect(_on_tile_discard_requested)
	_rack.order_changed.connect(_on_order_changed)
	add_child(_rack)

	_anim_layer = Control.new()
	_anim_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_anim_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_anim_layer)

	_build_hud()
	_build_overlay()

func _build_hud() -> void:
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	_round_label = Label.new()
	_round_label.position = Vector2(28, 22)
	_round_label.add_theme_font_size_override("font_size", 16)
	_round_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_hud.add_child(_round_label)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 20)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud.add_child(_status_label)

	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 14)
	_hint_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud.add_child(_hint_label)

	_toast_label = Label.new()
	_toast_label.add_theme_font_size_override("font_size", 17)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.modulate.a = 0.0
	# Masa uzerinde okunakli kalmasi icin koyu, yuvarlak zemin.
	var toast_box := StyleBoxFlat.new()
	toast_box.bg_color = Color(0, 0, 0, 0.72)
	toast_box.set_corner_radius_all(10)
	toast_box.content_margin_left = 16
	toast_box.content_margin_right = 16
	toast_box.content_margin_top = 6
	toast_box.content_margin_bottom = 6
	_toast_label.add_theme_stylebox_override("normal", toast_box)
	_hud.add_child(_toast_label)

	# Ust sag kose butonlari
	var buttons := HBoxContainer.new()
	buttons.name = "TopButtons"
	buttons.add_theme_constant_override("separation", 8)
	buttons.mouse_filter = Control.MOUSE_FILTER_PASS
	_hud.add_child(buttons)

	var sort_button := Button.new()
	sort_button.text = "Sirala"
	sort_button.pressed.connect(_on_sort_pressed)
	buttons.add_child(sort_button)

	var hint_button := Button.new()
	hint_button.text = "Ipucu"
	hint_button.toggle_mode = true
	hint_button.toggled.connect(_on_hint_toggled)
	buttons.add_child(hint_button)

	var menu_button := Button.new()
	menu_button.text = "Menu"
	menu_button.pressed.connect(_on_menu_pressed)
	buttons.add_child(menu_button)

	# Secili tasi atma butonu (mobil icin kolay erisim)
	_discard_button = Button.new()
	_discard_button.text = "Tasi At"
	_discard_button.visible = false
	_discard_button.pressed.connect(_on_discard_button_pressed)
	_hud.add_child(_discard_button)

func _build_overlay() -> void:
	_overlay = PanelContainer.new()
	_overlay.visible = false
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	_overlay.add_child(column)

	_overlay_title = Label.new()
	_overlay_title.add_theme_font_size_override("font_size", 30)
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_overlay_title)

	_overlay_text = Label.new()
	_overlay_text.add_theme_font_size_override("font_size", 17)
	_overlay_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay_text.custom_minimum_size = Vector2(420, 0)
	column.add_child(_overlay_text)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)

	_overlay_menu_button = Button.new()
	_overlay_menu_button.text = "Ana Menu"
	_overlay_menu_button.pressed.connect(_on_menu_pressed)
	row.add_child(_overlay_menu_button)

	_overlay_button = Button.new()
	_overlay_button.text = "Sonraki El"
	_overlay_button.pressed.connect(_on_next_round_pressed)
	row.add_child(_overlay_button)

# ---------------------------------------------------------------------------
# Yerlesim
# ---------------------------------------------------------------------------

## Ekran boyutuna gore tum ogeleri yerlestirir.
##
## Duzen su siraya gore kurulur:
##   1. Istaka (alt serit) — iki sira tas sigacak yukseklikte
##   2. Koltuk panelleri — dar ekranlarda kucuk kipe geceR
##   3. Ortadaki "masa seridi": ust panel ile istaka arasinda kalan alan.
##      Deste bu seridin merkezine, atilan tas yiginlari cevresine dizilir.
##      Serit dar kalirsa merkez ogeleri oranli olarak kucultulur.
func _layout() -> void:
	var view_size: Vector2 = size
	if view_size.x <= 0.0 or session == null:
		return

	# 1) Istaka
	_rack_height = clampf(view_size.y * 0.33, 150.0, 230.0)
	_rack.position = Vector2(RACK_MARGIN, view_size.y - _rack_height - RACK_MARGIN)
	_rack.size = Vector2(view_size.x - RACK_MARGIN * 2.0, _rack_height)

	# 2) Paneller (yerel oyuncunun paneli her zaman kucuk: taslari istakada)
	var compact: bool = view_size.y < COMPACT_HEIGHT_LIMIT
	for seat in range(OkeyRules.PLAYER_COUNT):
		_seats[seat].set_compact(compact or _view_index(seat) == 0)

	# 3) Masa seridi
	var top_panel: SeatPanel = _seats[_seat_at_view(2)]
	var band_top: float = 46.0 + top_panel.size.y + 12.0
	var band_bottom: float = _rack.position.y - 10.0
	var band_center: float = (band_top + band_bottom) * 0.5
	var band_height: float = maxf(120.0, band_bottom - band_top)
	var center_scale: float = clampf(band_height / CENTER_COLUMN_HEIGHT, 0.6, 1.0)
	var center_x: float = view_size.x * 0.5

	# Deste + gosterge
	_deck_view.scale = Vector2(center_scale, center_scale)
	var deck_size: Vector2 = DeckView.VIEW_SIZE * center_scale
	_deck_view.position = Vector2(center_x - deck_size.x * 0.5, band_center - deck_size.y * 0.5)

	# Atilan tas yiginlari desteyi cevreler
	var pile_size: Vector2 = DiscardPileView.VIEW_SIZE * center_scale
	var offset_y: float = deck_size.y * 0.5 + 12.0 * center_scale + pile_size.y * 0.5
	var offset_x: float = minf(view_size.x * 0.24, 250.0)
	var pile_centers: Array[Vector2] = [
		Vector2(center_x, band_center + offset_y),   # alt (ben)
		Vector2(center_x + offset_x, band_center),   # sag
		Vector2(center_x, band_center - offset_y),   # ust
		Vector2(center_x - offset_x, band_center),   # sol
	]

	for seat in range(OkeyRules.PLAYER_COUNT):
		var view_index: int = _view_index(seat)
		var pile: DiscardPileView = _piles[seat]
		pile.scale = Vector2(center_scale, center_scale)
		pile.position = pile_centers[view_index] - pile_size * 0.5
		_seats[seat].position = _panel_position(view_index, _seats[seat].size, view_size, band_center)

	_layout_hud(view_size, band_center)

## Bir koltuk panelinin ekrandaki yeri.
func _panel_position(view_index: int, panel_size: Vector2, view_size: Vector2, band_center: float) -> Vector2:
	match view_index:
		0:  # alt — istakanin hemen ustunde
			return Vector2(RACK_MARGIN + 6.0, _rack.position.y - panel_size.y - 8.0)
		1:  # sag
			return Vector2(view_size.x - panel_size.x - 24.0, band_center - panel_size.y * 0.5)
		2:  # ust
			return Vector2(view_size.x * 0.5 - panel_size.x * 0.5, 46.0)
		_:  # sol
			return Vector2(24.0, band_center - panel_size.y * 0.5)

## Ust serit, ipucu, bildirim ve dugmelerin yerlesimi.
func _layout_hud(view_size: Vector2, band_center: float) -> void:
	_round_label.position = Vector2(26.0, 18.0)
	# Ipucu metni sol ustte, tur bilgisinin altinda durur (ust panelle cakismaz).
	_hint_label.position = Vector2(26.0, 42.0)
	_hint_label.size = Vector2(320, 20)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_status_label.position = Vector2(view_size.x * 0.5 - 300.0, 14.0)
	_status_label.size = Vector2(600, 28)

	# Bildirim masanin ortasinda, okunakli olmasi icin koyu zeminle gosterilir.
	_toast_label.position = Vector2(view_size.x * 0.5 - 260.0, band_center - 24.0)
	_toast_label.size = Vector2(520, 34)

	var buttons: Control = _hud.get_node("TopButtons")
	buttons.position = Vector2(view_size.x - 300.0, 14.0)
	buttons.size = Vector2(280, 40)

	_discard_button.size = Vector2(120, 42)
	_discard_button.position = Vector2(view_size.x - 146.0, _rack.position.y - 52.0)

## Koltugun ekrandaki yerini verir (0 alt, 1 sag, 2 ust, 3 sol).
func _view_index(seat: int) -> int:
	var local: int = session.local_seat if session != null else 0
	return (seat - local + OkeyRules.PLAYER_COUNT) % OkeyRules.PLAYER_COUNT

## Ekrandaki bir yerde hangi koltugun oturdugunu verir (`_view_index` tersi).
func _seat_at_view(view_index: int) -> int:
	var local: int = session.local_seat if session != null else 0
	return (local + view_index) % OkeyRules.PLAYER_COUNT

# ---------------------------------------------------------------------------
# Oturum sinyalleri
# ---------------------------------------------------------------------------

func _on_state_updated(state: Dictionary) -> void:
	var current: int = int(state.get("current", -1))
	var phase: int = int(state.get("phase", OkeyGameEngine.Phase.IDLE))

	# Koltuk panelleri
	for seat in range(OkeyRules.PLAYER_COUNT):
		_seats[seat].update_info(session.player_info(seat), seat == current and phase != OkeyGameEngine.Phase.ROUND_OVER)

	# Deste + gosterge
	var can_draw_stack: bool = session.waiting_for_draw() and int(state.get("stack", 0)) > 0
	_deck_view.update_deck(int(state.get("stack", 0)), int(state.get("indicator", OkeyTile.INVALID_ID)),
		session.rules, can_draw_stack)

	# Atilan tas yiginlari
	var left: int = session.left_seat()
	for seat in range(OkeyRules.PLAYER_COUNT):
		var selectable: bool = seat == left and session.waiting_for_draw()
		_piles[seat].update_pile(session.discard_pile(seat), session.rules, selectable)

	# Istaka etkilesim durumu
	_rack.interactive = session.is_my_turn()
	_rack.can_discard = session.waiting_for_discard()
	_discard_button.visible = session.waiting_for_discard() and _selected_tile != OkeyTile.INVALID_ID

	_round_label.text = "El %d   •   Hedef: %d puan" % [
		int(state.get("round", 1)), int(state.get("target", OkeyRules.DEFAULT_TARGET_SCORE))]
	_update_status_text(state)
	_update_hint()

func _on_hand_updated(new_hand: Array) -> void:
	# Yeni el dagitildiginda taslar iki siraya esit bolunerek dizilir;
	# el icinde ise oyuncunun kurdugu duzen korunur.
	_rack.set_hand(new_hand, session.rules, _reset_rack_layout)
	_reset_rack_layout = false
	if not new_hand.has(_selected_tile):
		_selected_tile = OkeyTile.INVALID_ID
	_update_hint()

func _on_game_event(event: Dictionary) -> void:
	match String(event.get("type", "")):
		GameSession.EVENT_ROUND_START:
			_reset_rack_layout = true
			_overlay.visible = false
			_toast("Yeni el basladi — Gosterge: %s" % OkeyTile.id_to_string(int(event.get("indicator", -1))))
		GameSession.EVENT_DEAL:
			_animate_deal()
		GameSession.EVENT_DRAW:
			_animate_draw(int(event.get("seat", 0)), int(event.get("tile", -1)), int(event.get("source", 0)))
		GameSession.EVENT_DISCARD:
			_animate_discard(int(event.get("seat", 0)), int(event.get("tile", -1)))
		GameSession.EVENT_TURN:
			if int(event.get("seat", -1)) == session.local_seat:
				AudioManager.play("turn")
		GameSession.EVENT_PLAYER_STATUS:
			_toast(String(event.get("message", "")))

func _on_round_over(result: Dictionary) -> void:
	var winner: int = int(result.get("winner", -1))
	if bool(result.get("draw", false)) or winner < 0:
		_overlay_title.text = "El Berabere"
		_overlay_text.text = "Destede tas kalmadi. Kimse elini bitiremedi."
	else:
		var info: Dictionary = session.player_info(winner)
		var name_text: String = String(info.get("name", "Oyuncu"))
		var kind: String = String(result.get("kind", "normal"))
		var detail: String = "cift ile bitirdi" if kind == "cift" else "elini bitirdi"
		if bool(result.get("with_okey", false)):
			detail += " ve okeyi atarak puanini ikiye katladi"
		_overlay_title.text = "%s kazandi!" % name_text
		_overlay_text.text = "%s %s. Kazanilan puan: %d" % [name_text, detail, int(result.get("score", 0))]
		if winner == session.local_seat:
			AudioManager.play("win")
	_overlay_button.text = "Sonraki El"
	_overlay_button.visible = true
	_show_overlay()

func _on_match_over(result: Dictionary) -> void:
	var winner: int = int(result.get("winner", -1))
	var info: Dictionary = session.player_info(winner)
	_overlay_title.text = "Mac Bitti"
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Kazanan: %s" % String(info.get("name", "Oyuncu")))
	lines.append("")
	for seat in range(OkeyRules.PLAYER_COUNT):
		var player: Dictionary = session.player_info(seat)
		lines.append("%s — %d puan" % [String(player.get("name", "?")), int(player.get("score", 0))])
	_overlay_text.text = "\n".join(lines)
	_overlay_button.visible = false
	_show_overlay()
	if winner == session.local_seat:
		AudioManager.play("win")

func _on_notice(message: String, is_error: bool) -> void:
	_toast(message, is_error)

# ---------------------------------------------------------------------------
# Kullanici girdileri
# ---------------------------------------------------------------------------

func _on_deck_pressed() -> void:
	if not session.waiting_for_draw():
		return
	session.request_draw(OkeyGameEngine.DrawSource.STACK)

func _on_pile_pressed(seat: int) -> void:
	if not session.waiting_for_draw() or seat != session.left_seat():
		return
	session.request_draw(OkeyGameEngine.DrawSource.DISCARD)

func _on_tile_selected(tile_id: int) -> void:
	_selected_tile = tile_id
	_discard_button.visible = session.waiting_for_discard()

func _on_tile_discard_requested(tile_id: int) -> void:
	if not session.waiting_for_discard():
		_toast("Once tas cekmelisiniz.", true)
		return
	_selected_tile = OkeyTile.INVALID_ID
	_discard_button.visible = false
	session.request_discard(tile_id)

func _on_discard_button_pressed() -> void:
	if _selected_tile != OkeyTile.INVALID_ID:
		_on_tile_discard_requested(_selected_tile)

func _on_order_changed(order: Array) -> void:
	session.set_hand_order(order)

## Elde tamamlanmis perleri one alacak sekilde akilli siralama yapar.
func _on_sort_pressed() -> void:
	AudioManager.play("click")
	var evaluation: Dictionary = session.evaluate_hand()
	var ordered: Array[int] = []
	var used: Dictionary = {}
	for group in [evaluation.melds, evaluation.partials]:
		for meld in group:
			for tile_id in meld.tile_ids:
				if not used.has(tile_id):
					used[tile_id] = true
					ordered.append(int(tile_id))
	var leftovers: Array[int] = []
	for tile_id in session.hand:
		if not used.has(tile_id):
			leftovers.append(tile_id)
	leftovers.sort_custom(OkeyTile.compare_ids)
	ordered.append_array(leftovers)
	session.set_hand_order(ordered)
	_rack.set_hand(session.hand, session.rules, true)

func _on_hint_toggled(enabled: bool) -> void:
	_hint_enabled = enabled
	AudioManager.play("click")
	_update_hint()

func _on_next_round_pressed() -> void:
	_overlay.visible = false
	session.request_next_round()

func _on_menu_pressed() -> void:
	AudioManager.play("click")
	if session != null:
		session.shutdown()
	if Net.is_in_room():
		Net.leave_room()
	SceneRouter.goto_main_menu()

# ---------------------------------------------------------------------------
# Durum metinleri ve ipucu
# ---------------------------------------------------------------------------

func _update_status_text(state: Dictionary) -> void:
	var phase: int = int(state.get("phase", OkeyGameEngine.Phase.IDLE))
	if phase == OkeyGameEngine.Phase.ROUND_OVER or phase == OkeyGameEngine.Phase.MATCH_OVER:
		_status_label.text = ""
		return
	var current: int = int(state.get("current", -1))
	if current == session.local_seat:
		_status_label.text = "Sira sizde — tas cekin" if phase == OkeyGameEngine.Phase.DRAW \
			else "Sira sizde — bir tas atin"
		_status_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	else:
		var info: Dictionary = session.player_info(current)
		_status_label.text = "%s oynuyor..." % String(info.get("name", "Rakip"))
		_status_label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)

## Ipucu: tamamlanmis perleri vurgular ve bitis durumunu bildirir.
func _update_hint() -> void:
	if not _hint_enabled:
		_rack.set_highlights({})
		_hint_label.text = ""
		return
	var evaluation: Dictionary = session.evaluate_hand()
	var highlights: Dictionary = {}
	for meld in evaluation.melds:
		for tile_id in meld.tile_ids:
			highlights[int(tile_id)] = TileView.Highlight.MELD
	for meld in evaluation.partials:
		for tile_id in meld.tile_ids:
			if not highlights.has(int(tile_id)):
				highlights[int(tile_id)] = TileView.Highlight.PARTIAL

	var winners: Array = session.winning_tiles()
	for tile_id in winners:
		highlights[int(tile_id)] = TileView.Highlight.WINNING
	_rack.set_highlights(highlights)

	if not winners.is_empty():
		_hint_label.text = "Bitirebilirsiniz! Altin cerceveli tasi atin."
	else:
		var meld_tiles: int = 0
		for meld in evaluation.melds:
			meld_tiles += meld.size()
		_hint_label.text = "Perlerdeki tas: %d / %d" % [meld_tiles, OkeyRules.HAND_SIZE]

## Kisa bildirim gosterir.
func _toast(message: String, is_error: bool = false) -> void:
	if message.is_empty():
		return
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", UiTheme.DANGER if is_error else UiTheme.TEXT)
	if is_error:
		AudioManager.play("error")
	_toast_label.modulate.a = 1.0
	var tween: Tween = create_tween()
	tween.tween_interval(1.8)
	tween.tween_property(_toast_label, "modulate:a", 0.0, 0.5)

func _show_overlay() -> void:
	_overlay.visible = true
	_overlay.scale = Vector2(0.85, 0.85)
	_overlay.pivot_offset = _overlay.size * 0.5
	_overlay.modulate.a = 0.0
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(_overlay, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_overlay, "modulate:a", 1.0, 0.2)

# ---------------------------------------------------------------------------
# Animasyonlar
# ---------------------------------------------------------------------------

## Bir koltugun ekrandaki "el" konumu — animasyonlarin hedef noktasi.
func _seat_anchor(seat: int) -> Vector2:
	if seat == session.local_seat:
		return Vector2(_rack.position.x + _rack.size.x * 0.5, _rack.position.y + 24.0)
	var panel: SeatPanel = _seats[seat]
	return panel.position + panel.size * 0.5

## Destenin merkezi — ucan taslarin cikis noktasi.
func _deck_anchor() -> Vector2:
	return _deck_view.position + DeckView.VIEW_SIZE * _deck_view.scale * 0.5

## Bir yiginin merkezi.
func _pile_anchor(seat: int) -> Vector2:
	var pile: DiscardPileView = _piles[seat]
	return pile.position + DiscardPileView.VIEW_SIZE * pile.scale * 0.5

## Ucan bir tas olusturur ve hedefe dogru hareket ettirir.
func _fly_tile(tile_id: int, from_position: Vector2, to_position: Vector2,
		face_down: bool, duration: float = FLIGHT_TIME, delay: float = 0.0) -> void:
	if not GameSettings.animations_enabled:
		return
	var view := TileView.new()
	view.interactive = false
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.set_tile(tile_id, session.rules)
	view.set_face_down(face_down or tile_id == OkeyTile.INVALID_ID)
	view.position = from_position
	view.scale = Vector2(0.9, 0.9)
	_anim_layer.add_child(view)

	var tween: Tween = create_tween().set_parallel(true)
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.chain().tween_property(view, "position", to_position, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(view, "rotation", randf_range(-0.18, 0.18), duration)
	tween.chain().tween_property(view, "modulate:a", 0.0, 0.12)
	tween.chain().tween_callback(view.queue_free)

## Dagitim animasyonu: taslar desteden oyunculara ucar.
func _animate_deal() -> void:
	var deck_center: Vector2 = _deck_anchor()
	var delay: float = 0.0
	# Her oyuncuya sirayla, gorsel olarak hos bir ritimle dagit.
	for round_index in range(4):
		for seat in range(OkeyRules.PLAYER_COUNT):
			_fly_tile(OkeyTile.INVALID_ID, deck_center, _seat_anchor(seat), true, 0.28, delay)
			delay += DEAL_STAGGER
	AudioManager.play("tile")

func _animate_draw(seat: int, tile_id: int, source: int) -> void:
	var from_position: Vector2 = _deck_anchor()
	if source == OkeyGameEngine.DrawSource.DISCARD:
		var pile_seat: int = (seat + OkeyRules.PLAYER_COUNT - 1) % OkeyRules.PLAYER_COUNT
		from_position = _pile_anchor(pile_seat)
	var hidden: bool = tile_id == OkeyTile.INVALID_ID
	_fly_tile(tile_id, from_position, _seat_anchor(seat), hidden)
	AudioManager.play("draw")

func _animate_discard(seat: int, tile_id: int) -> void:
	_fly_tile(tile_id, _seat_anchor(seat), _pile_anchor(seat), false)
	AudioManager.play("discard")
