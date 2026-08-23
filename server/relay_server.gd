## Okey oda (relay) sunucusu — calistirilabilir kabuk.
##
## CALISTIRMA
##   godot --headless --path . --script res://server/relay_server.gd -- --port 9080
##
## Varsayilan port 9080'dir. Istemciler Ayarlar ekranindan
## `ws://SUNUCU_ADRESI:9080` yazarak baglanir.
##
## Sunucu oyunun kurallarini bilmez; odalari yonetir ve mesajlari iletir
## (bkz. server/relay_core.gd).
extends SceneTree

var _core: RelayCore = RelayCore.new()

func _initialize() -> void:
	var port: int = RelayCore.DEFAULT_PORT
	var address: String = "*"
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--port" and i + 1 < args.size():
			port = int(args[i + 1])
		elif args[i] == "--bind" and i + 1 < args.size():
			address = args[i + 1]

	if _core.start(port, address) != OK:
		quit(1)
		return
	print("Kapatmak icin Ctrl+C.")

func _process(delta: float) -> bool:
	_core.poll(delta)
	return false

func _finalize() -> void:
	_core.stop()
