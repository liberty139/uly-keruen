extends Node2D
## Предмет мира в пиксель-арте: постройка, дерево, лавка... position — точка основания (по ней y-сортировка).

const SP := "res://assets/sprites/"
const PIXEL := preload("res://assets/fonts/PressStart2P.ttf")
const FRAMES := {"tandyr_gold": 2, "fire": 3}
const ICONS := ["silk", "spice", "metal", "ceramic", "wool", "leather", "grain", "horse", "camel", "coin", "tandyr", "map"]

var kind := ""
var p := {}
var tex: Texture2D
var frames := 1
var t := 0.0
var _f := 0


static func sprite(name: String) -> Texture2D:
	return load(SP + name + ".png")


func setup(k: String, pos: Vector2, params := {}) -> Node2D:
	kind = k
	position = pos.round()
	p = params
	var file: String = params.get("tex", k)
	if ResourceLoader.exists(SP + file + ".png"):
		tex = sprite(file)
	frames = FRAMES.get(file, 1)
	return self


func _process(delta: float) -> void:
	if frames > 1 or kind == "banner":
		t += delta
		var nf := int(t * (3.0 if frames == 2 else 8.0)) % frames if frames > 1 else 0
		if nf != _f or kind == "banner":
			_f = nf
			queue_redraw()


func _draw() -> void:
	if tex:
		var fw := tex.get_width() / frames
		var fh := tex.get_height()
		var flip: bool = p.get("flip", false)
		if flip:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1, 1))
		draw_texture_rect_region(tex, Rect2(Vector2(-fw / 2, -fh), Vector2(fw, fh)), Rect2(Vector2(_f * fw, 0), Vector2(fw, fh)))
		if flip:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if kind == "stall":
		# товары на прилавке — цветные кучки
		var goods: Array = p.get("goods", [])
		for i in goods.size():
			var x := -16 + i * 12
			var col: Color = goods[i]
			draw_rect(Rect2(x, -18, 9, 4), col.darkened(0.25))
			draw_rect(Rect2(x + 1, -21, 7, 3), col)
			draw_rect(Rect2(x + 2, -21, 2, 1), col.lightened(0.4))
		# вывеска со значками товаров
		var icons: Array = p.get("icons", [])
		if not icons.is_empty():
			var ic := sprite("icons")
			var w := icons.size() * 15 + 3
			var y0 := -58
			draw_rect(Rect2(-w / 2 - 1, y0 - 1, w + 2, 18), Color("#2b1812"))
			draw_rect(Rect2(-w / 2, y0, w, 16), Color("#8a5530"))
			draw_rect(Rect2(-w / 2, y0, w, 1), Color("#b07a4a"))
			draw_line(Vector2(-6, y0 + 16), Vector2(-6, -40), Color("#2b1812"))
			draw_line(Vector2(6, y0 + 16), Vector2(6, -40), Color("#2b1812"))
			for i in icons.size():
				var idx := ICONS.find(String(icons[i]))
				draw_texture_rect_region(ic, Rect2(Vector2(-w / 2 + 2 + i * 15, y0 + 1), Vector2(14, 14)), Rect2(Vector2(idx * 14, 0), Vector2(14, 14)))
	elif kind == "banner":
		var w2: float = p.get("w", 160)
		var cols := [Color("#b8323a"), Color("#e8a93a"), Color("#f09a2c"), Color("#3f8f86")]
		draw_rect(Rect2(-1, -50, 2, 50), Color("#6b4026"))
		draw_rect(Rect2(w2 - 1, -50, 2, 50), Color("#6b4026"))
		var n := int(w2 / 8)
		for i in n:
			var u := (i + 0.5) / n
			var y := -48 + int(sin(u * PI) * 10)
			draw_rect(Rect2(i * 8, y, 8, 1), Color("#2b1812"))
			var sway := int(round(sin(t * 3.0 + i)))
			draw_colored_polygon(PackedVector2Array([Vector2(i * 8 + 1, y + 1), Vector2(i * 8 + 7, y + 1), Vector2(i * 8 + 4 + sway, y + 7)]), cols[i % 4])
	elif kind == "balbal":
		# каменное изваяние-балбал: серый столбик с лицом и руками, держащими чашу
		draw_rect(Rect2(-4, -15, 8, 15), Color("#2b1812"))
		draw_rect(Rect2(-3, -14, 6, 14), Color("#9a948a"))
		draw_rect(Rect2(-3, -14, 6, 1), Color("#bdb6aa"))
		draw_rect(Rect2(-2, -11, 1, 1), Color("#2b1812"))
		draw_rect(Rect2(1, -11, 1, 1), Color("#2b1812"))
		draw_rect(Rect2(-1, -9, 2, 1), Color("#5a5650"))
		draw_rect(Rect2(-2, -6, 4, 2), Color("#7a746a"))
		draw_rect(Rect2(-5, -1, 10, 2), Color(0.3, 0.15, 0.05, 0.3))
	elif kind == "label":
		var txt: String = p.get("text", "")
		var w3 := PIXEL.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		draw_rect(Rect2(-w3 / 2 - 3, -11, w3 + 6, 12), Color("#2b1812"))
		draw_string(PIXEL, Vector2(-w3 / 2, -2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#ffd27a"))
