## Oda kodu uretimi ve dogrulamasi.
##
## Kodlar 6 karakterlidir ve karistirilmasi kolay harfler (I, O, 0, 1)
## bilerek disarida birakilmistir. Boylece kod telefonla soylenip
## yazildiginda hata olasiligi dusuktur.
class_name RoomCode
extends RefCounted

const ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const LENGTH: int = 6

## Rastgele bir oda kodu uretir.
static func generate(rng: RandomNumberGenerator = null) -> String:
	var generator: RandomNumberGenerator = rng
	if generator == null:
		generator = RandomNumberGenerator.new()
		generator.randomize()
	var code: String = ""
	for i in range(LENGTH):
		code += ALPHABET[generator.randi_range(0, ALPHABET.length() - 1)]
	return code

## Kullanicinin yazdigi kodu duzeltir: bosluklari atar, buyuk harfe cevirir,
## kolayca karistirilan karakterleri esler (0 -> O yerine O -> 0 gibi).
static func normalize(text: String) -> String:
	var cleaned: String = text.strip_edges().to_upper()
	var result: String = ""
	for i in range(cleaned.length()):
		var ch: String = cleaned[i]
		match ch:
			"0": ch = "Q"   # 0 alfabede yok; en yakin gorunumlu harfe esle
			"1": ch = "L"
			"I": ch = "L"
			"O": ch = "Q"
			_: pass
		if ALPHABET.find(ch) >= 0:
			result += ch
	return result

## Kod bicim olarak gecerli mi?
static func is_valid(code: String) -> bool:
	if code.length() != LENGTH:
		return false
	for i in range(code.length()):
		if ALPHABET.find(code[i]) < 0:
			return false
	return true
