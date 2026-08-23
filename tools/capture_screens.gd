## Ekran goruntusu alma araci (gelistirme yardimcisi).
##
## Oyunu gercek bir pencerede calistirir, ana menu ve oyun masasindan
## goruntu alip PNG olarak kaydeder. Arayuz degisikliklerini gozle
## dogrulamak ve belgelerdeki gorselleri tazelemek icin kullanilir.
##
## Kullanim (sunucusuz bir makinede sanal ekranla):
##   xvfb-run -a godot --path . --script res://tools/capture_screens.gd \
##       --rendering-driver opengl3 --resolution 1280x720
##
## Goruntuler `--` sonrasi verilen klasore yazilir (varsayilan: user://).
extends SceneTree

var _out_dir: String = ""
var _frame: int = 0
var _node: Node = null

func _initialize() -> void:
	_out_dir = "user:/"  # rstrip sonrasi "user://" olarak birlestirilir
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--out" and i + 1 < args.size():
			_out_dir = args[i + 1].rstrip("/")
	# Hedef klasor yoksa olustur (aksi halde kaydetme sessizce basarisiz olur).
	if not _out_dir.begins_with("user://") and not DirAccess.dir_exists_absolute(_out_dir):
		var error: int = DirAccess.make_dir_recursive_absolute(_out_dir)
		if error != OK:
			push_error("Hedef klasor olusturulamadi: %s" % _out_dir)

func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		5:
			_load("res://scenes/ui/main_menu.tscn")
		40:
			_shot("ana-menu.png")
		45:
			_load("res://scenes/game/game_table.tscn")
		200:
			_shot("dagitim.png")
	# Insan oyuncunun sirasini otomatik oynayarak masayi dolu goster.
	if _frame > 200 and _frame % 30 == 0:
		_auto_play()
	if _frame == 880:
		_shot("oyun-masasi.png")
	elif _frame >= 900:
		return true
	return false

func _load(path: String) -> void:
	if _node != null:
		_node.queue_free()
	var packed: PackedScene = load(path)
	if packed == null:
		push_error("Sahne yuklenemedi: %s" % path)
		return
	_node = packed.instantiate()
	root.add_child(_node)

func _auto_play() -> void:
	if _node == null:
		return
	var session: Variant = _node.get("session")
	if session == null:
		return
	if session.waiting_for_draw():
		session.request_draw(OkeyGameEngine.DrawSource.STACK)

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = "%s/%s" % [_out_dir, file_name]
	if image.save_png(path) == OK:
		print("kaydedildi: %s (%s)" % [path, str(image.get_size())])
	else:
		push_error("Goruntu kaydedilemedi: %s" % path)
