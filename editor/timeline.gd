extends Control
## Beats as ticks, titles as chapter marks. Click or drag to seek.

signal picked(time: float)

var beats: Array = []
var total := 0.0
var time := 0.0

func _init() -> void:
	custom_minimum_size.y = 48
	clip_contents = true

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("1b1e24"))
	if total <= 0.0:
		return
	for b in beats:
		var x: float = b.start / total * size.x
		var title: bool = b.type == "title"
		draw_line(Vector2(x, 0 if title else 30), Vector2(x, size.y), Color("e0b453") if title else Color("4b5563"))
		if title:
			draw_string(ThemeDB.fallback_font, Vector2(x + 4, 16), b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var head := time / total * size.x
	draw_line(Vector2(head, 0), Vector2(head, size.y), Color.WHITE, 2.0)

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		picked.emit(clampf(event.position.x / size.x, 0.0, 1.0) * total)
