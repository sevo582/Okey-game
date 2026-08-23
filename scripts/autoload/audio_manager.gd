## Ses yoneticisi (autoload).
##
## Tum sesler kod icinde uretilir (prosedurel): projeye ek ses dosyasi
## eklemeye gerek kalmaz, boyut kucuk kalir ve tonlar buradan ayarlanabilir.
extends Node

const MIX_RATE: int = 22050
const VOICE_COUNT: int = 6  ## Ust uste calabilecek ses sayisi

var _streams: Dictionary = {}                  ## ad -> AudioStreamWAV
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0

func _ready() -> void:
	for i in range(VOICE_COUNT):
		var player := AudioStreamPlayer.new()
		player.bus = "Master"
		add_child(player)
		_voices.append(player)
	_build_sounds()

## Sesleri bir kez uretir.
func _build_sounds() -> void:
	# Arayuz tiklamasi — kisa ve tiz
	_streams["click"] = _make_tone(880.0, 660.0, 0.06, 0.0, 18.0)
	# Tas yerlestirme — tahta tokusma hissi icin gurultu karisimi
	_streams["tile"] = _make_tone(420.0, 240.0, 0.09, 0.35, 26.0)
	# Tas cekme — yukselen kisa ton
	_streams["draw"] = _make_tone(520.0, 860.0, 0.12, 0.05, 12.0)
	# Tas atma — alcalan kisa ton
	_streams["discard"] = _make_tone(760.0, 380.0, 0.13, 0.08, 11.0)
	# Hatali hamle — bogut alcak ton
	_streams["error"] = _make_tone(190.0, 150.0, 0.22, 0.15, 7.0)
	# Sira sizde uyarisi
	_streams["turn"] = _make_tone(660.0, 990.0, 0.16, 0.0, 8.0)
	# Kazanma — kucuk arpej
	_streams["win"] = _make_arpeggio([523.25, 659.25, 783.99, 1046.5], 0.12)

## Adiyla ses calar.
func play(sound_name: String, pitch_variation: float = 0.06) -> void:
	if not GameSettings.sound_enabled:
		return
	if not _streams.has(sound_name):
		return
	var player: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	player.stream = _streams[sound_name]
	player.volume_db = linear_to_db(clampf(GameSettings.volume, 0.0, 1.0))
	player.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	player.play()

# ---------------------------------------------------------------------------
# Prosedurel ses uretimi
# ---------------------------------------------------------------------------

## Frekansi `start_hz` -> `end_hz` arasinda kayan, ussel sonumlu bir ton uretir.
## `noise_mix` 0..1 arasinda gurultu karisimidir (tahta/plastik tokusma hissi).
func _make_tone(start_hz: float, end_hz: float, duration: float,
		noise_mix: float, decay: float) -> AudioStreamWAV:
	var sample_count: int = int(MIX_RATE * duration)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(sample_count)
	var phase: float = 0.0
	for i in range(sample_count):
		var t: float = float(i) / MIX_RATE
		var progress: float = float(i) / maxf(1.0, float(sample_count))
		var freq: float = lerpf(start_hz, end_hz, progress)
		phase += TAU * freq / MIX_RATE
		var wave: float = sin(phase)
		if noise_mix > 0.0:
			wave = lerpf(wave, randf_range(-1.0, 1.0), noise_mix)
		samples[i] = wave * exp(-decay * t)
	return _to_stream(samples)

## Birden fazla notayi arka arkaya calan kisa bir ezgi uretir.
func _make_arpeggio(frequencies: Array, note_duration: float) -> AudioStreamWAV:
	var samples: PackedFloat32Array = PackedFloat32Array()
	for freq in frequencies:
		var count: int = int(MIX_RATE * note_duration)
		var phase: float = 0.0
		for i in range(count):
			var t: float = float(i) / MIX_RATE
			phase += TAU * float(freq) / MIX_RATE
			# Hafif ikinci harmonik ile daha dolgun bir ton
			var wave: float = sin(phase) * 0.75 + sin(phase * 2.0) * 0.25
			samples.append(wave * exp(-6.0 * t))
	return _to_stream(samples)

## -1..1 arasindaki ornekleri 16 bit PCM akisa cevirir.
func _to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var value: int = int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, value)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream
