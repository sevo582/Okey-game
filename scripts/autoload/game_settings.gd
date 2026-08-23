## Kalici oyuncu ayarlari (otomatik yuklenen tekil — autoload).
##
## Ayarlar `user://settings.cfg` dosyasinda saklanir. Cevrim ici oyunda
## yeniden baglanabilmek icin kalici bir oturum anahtari da burada tutulur.
extends Node

signal settings_changed()

const SETTINGS_PATH: String = "user://settings.cfg"

## Varsayilan relay sunucusu. Kendi sunucunuzu calistirirsaniz burayi
## Ayarlar ekranindan degistirebilirsiniz (bkz. server/relay_server.gd).
const DEFAULT_SERVER_URL: String = "ws://127.0.0.1:9080"

var player_name: String = "Oyuncu"
var sound_enabled: bool = true
var volume: float = 0.8
var ai_difficulty: int = 1            ## 0 kolay, 1 normal, 2 zor
var target_score: int = OkeyRules.DEFAULT_TARGET_SCORE
var server_url: String = DEFAULT_SERVER_URL
var animations_enabled: bool = true

## Yeniden baglanma icin: cihaza ozel kalici kimlik ve son oda.
var session_token: String = ""
var last_room_code: String = ""

func _ready() -> void:
	load_settings()

func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		player_name = String(config.get_value("oyuncu", "ad", player_name))
		sound_enabled = bool(config.get_value("ses", "acik", sound_enabled))
		volume = float(config.get_value("ses", "seviye", volume))
		ai_difficulty = int(config.get_value("oyun", "zorluk", ai_difficulty))
		target_score = int(config.get_value("oyun", "hedef_puan", target_score))
		animations_enabled = bool(config.get_value("oyun", "animasyon", animations_enabled))
		server_url = String(config.get_value("ag", "sunucu", server_url))
		session_token = String(config.get_value("ag", "oturum", session_token))
		last_room_code = String(config.get_value("ag", "son_oda", last_room_code))
	if session_token.is_empty():
		session_token = _generate_token()
		save_settings()

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("oyuncu", "ad", player_name)
	config.set_value("ses", "acik", sound_enabled)
	config.set_value("ses", "seviye", volume)
	config.set_value("oyun", "zorluk", ai_difficulty)
	config.set_value("oyun", "hedef_puan", target_score)
	config.set_value("oyun", "animasyon", animations_enabled)
	config.set_value("ag", "sunucu", server_url)
	config.set_value("ag", "oturum", session_token)
	config.set_value("ag", "son_oda", last_room_code)
	config.save(SETTINGS_PATH)
	settings_changed.emit()

## Cihaza ozel, tahmin edilmesi zor bir oturum anahtari uretir.
func _generate_token() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var chars: String = "abcdefghijklmnopqrstuvwxyz0123456789"
	var token: String = ""
	for i in range(24):
		token += chars[rng.randi_range(0, chars.length() - 1)]
	return token

## Oyuncu adini gecerli hale getirir (bos ad, asiri uzunluk vb.).
func sanitized_name() -> String:
	var name_text: String = player_name.strip_edges()
	if name_text.is_empty():
		name_text = "Oyuncu"
	if name_text.length() > 16:
		name_text = name_text.substr(0, 16)
	return name_text
