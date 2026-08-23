## Istemci ile relay sunucusu arasindaki mesaj sozlesmesi.
##
## Tum mesajlar JSON metin cerceveleri olarak tasinir ve "t" alani mesaj
## turunu belirtir. Bu dosya hem istemci hem sunucu tarafindan kullanilir,
## boylece protokol tek yerde tanimli kalir.
##
## ISTEMCI -> SUNUCU
##   {"t":"create", "name":"Ali",  "token":"..."}      Oda olustur
##   {"t":"join",   "code":"A1B2C3", "name":"Ay", "token":"..."}  Odaya katil
##   {"t":"leave"}                                     Odadan ayril
##   {"t":"start"}                                     Oyunu baslat (oda sahibi)
##   {"t":"relay",  "to":-1, "d":{...}}                Mesaji odaya ilet
##   {"t":"ping"}                                      Baglanti canli mi?
##
## SUNUCU -> ISTEMCI
##   {"t":"room",  "code":..., "seat":0, "host":true, "players":[...]}
##   {"t":"relay", "from":2, "d":{...}}
##   {"t":"error", "code":"room_full", "message":"..."}
##   {"t":"pong"}
class_name NetProtocol
extends RefCounted

# --- Mesaj turleri ---------------------------------------------------------
const T_CREATE: String = "create"
const T_JOIN: String = "join"
const T_LEAVE: String = "leave"
const T_RELAY: String = "relay"
const T_START: String = "start"   ## Oda sahibi: oyun basladi, yeni katilim kapansin
const T_PING: String = "ping"
const T_PONG: String = "pong"
const T_ROOM: String = "room"
const T_ERROR: String = "error"

# --- Oyun mesajlari (relay "d" alani icinde tasinir) -----------------------
const G_STATE: String = "state"        ## Sunucu -> herkes: acik oyun durumu
const G_HAND: String = "hand"          ## Sunucu -> tek oyuncu: gizli el
const G_EVENT: String = "event"        ## Sunucu -> herkes: animasyon olayi
const G_ACTION: String = "action"      ## Oyuncu -> sunucu: hamle istegi
const G_START: String = "start"        ## Sunucu -> herkes: oyun basladi
const G_ROUND_END: String = "round_end"
const G_MATCH_END: String = "match_end"
const G_CHAT: String = "chat"
const G_SYNC_REQUEST: String = "sync"  ## Yeniden baglanan oyuncu durum ister

# --- Hata kodlari ----------------------------------------------------------
const E_ROOM_NOT_FOUND: String = "room_not_found"
const E_ROOM_FULL: String = "room_full"
const E_ALREADY_STARTED: String = "already_started"
const E_BAD_REQUEST: String = "bad_request"
const E_HOST_LEFT: String = "host_left"

## Hata kodlarinin Turkce karsiliklari (arayuzde gosterilir).
const ERROR_MESSAGES: Dictionary = {
	E_ROOM_NOT_FOUND: "Boyle bir oda bulunamadi. Kodu kontrol edin.",
	E_ROOM_FULL: "Oda dolu (en fazla 4 oyuncu).",
	E_ALREADY_STARTED: "Bu odada oyun coktan basladi.",
	E_BAD_REQUEST: "Gecersiz istek.",
	E_HOST_LEFT: "Oda sahibi ayrildi, oda kapandi.",
}

static func message_for(code: String, fallback: String = "") -> String:
	if ERROR_MESSAGES.has(code):
		return String(ERROR_MESSAGES[code])
	return fallback if not fallback.is_empty() else "Bilinmeyen hata: %s" % code

## Sozlugu JSON metnine cevirir.
static func encode(data: Dictionary) -> String:
	return JSON.stringify(data)

## JSON metnini sozluge cevirir; hatali veride bos sozluk doner.
static func decode(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed
