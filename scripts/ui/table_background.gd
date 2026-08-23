## Oyun masasinin zemini.
##
## Gercek bir Okey masasi gibi gorunmesi icin: koyu ahsap cerceve, yesil
## cuha ve merkezde hafif bir isik halesi cizilir. Tamami kod ile cizildigi
## icin her ekran oranina uyum saglar.
class_name TableBackground
extends Control

const BORDER_WIDTH: float = 26.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)

	# En arka plan
	draw_rect(rect, UiTheme.BG)

	# Ahsap masa cercevesi
	var wood := StyleBoxFlat.new()
	wood.bg_color = UiTheme.WOOD
	wood.set_corner_radius_all(int(minf(56.0, size.y * 0.09)))
	draw_style_box(wood, rect.grow(-8.0))

	# Yesil cuha
	var felt := StyleBoxFlat.new()
	felt.bg_color = UiTheme.FELT_DARK
	felt.set_corner_radius_all(int(minf(44.0, size.y * 0.07)))
	draw_style_box(felt, rect.grow(-8.0 - BORDER_WIDTH))

	# Merkezdeki acik hale — masanin ortasini one cikarir.
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.42
	var steps: int = 7
	for i in range(steps):
		var t: float = float(i) / float(steps)
		var ring_color: Color = UiTheme.FELT
		ring_color.a = 0.09 * (1.0 - t)
		draw_circle(center, radius * (1.0 - t * 0.55), ring_color)

	# Cuhanin uzerindeki ince altin cizgi (masa kenari dikisi)
	var stitch := StyleBoxFlat.new()
	stitch.draw_center = false
	stitch.border_color = Color(UiTheme.ACCENT.r, UiTheme.ACCENT.g, UiTheme.ACCENT.b, 0.18)
	stitch.set_border_width_all(2)
	stitch.set_corner_radius_all(int(minf(40.0, size.y * 0.065)))
	draw_style_box(stitch, rect.grow(-8.0 - BORDER_WIDTH - 8.0))
