extends Node2D
## Живой пиксельный персонаж (лист 4×4 кадра 16×24: вниз, влево, вправо, вверх) или верблюд.

const PIXEL := preload("res://assets/fonts/PressStart2P.ttf")

var kind := "person"   # person / camel
var skin := "town1"    # имя листа ch_<skin>
var tag := ""          # «1» / «2» над игроком
var tag_col := Color("#ffd27a")
var dir := 0           # 0 вниз, 1 влево, 2 вправо, 3 вверх
var face := 1.0        # для верблюда: 1 вправо, -1 влево
var moving := false
var loaded := false
var t := 0.0
var bubble := ""
var bubble_t := 0.0
var wander := false
var home := Vector2.ZERO
var area := Vector2(90, 50)
var target := Vector2.ZERO
var wait := 0.0
var speed := 18.0
var _tex: Texture2D
var _last := Vector2.ZERO


func _ready() -> void:
	t = randf() * 10.0
	_last = position


func set_dir_from(v: Vector2) -> void:
	if v.length() < 0.01:
		return
	if absf(v.x) > absf(v.y):
		dir = 2 if v.x > 0 else 1
		face = signf(v.x)
	else:
		dir = 0 if v.y > 0 else 3


func _process(delta: float) -> void:
	t += delta
	if bubble_t > 0.0:
		bubble_t -= delta
	if wander:
		if wait > 0.0:
			wait -= delta
			moving = false
		else:
			var d := target - position
			if d.length() < 2.0:
				wait = randf_range(1.0, 4.0)
				target = home + Vector2(randf_range(-area.x, area.x), randf_range(-area.y, area.y))
			else:
				var step := d.normalized() * speed * delta
				position += step
				moving = true
				set_dir_from(step)
	queue_redraw()


func say(text: String, secs := 3.0) -> void:
	bubble = text
	bubble_t = secs


func _draw() -> void:
	if _tex == null:
		var path := "res://assets/sprites/%s.png" % ("camel" if kind == "camel" else "ch_" + skin)
		if not ResourceLoader.exists(path):
			return
		_tex = load(path)
	if kind == "camel":
		var f := int(t * 6.0) % 4 if moving else 0
		if face < 0:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1, 1))
		draw_texture_rect_region(_tex, Rect2(-17, -27, 34, 28), Rect2(f * 34, (1 if loaded else 0) * 28, 34, 28))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var f2 := int(t * 8.0) % 4 if moving else 0
		draw_rect(Rect2(-5, -1, 10, 2), Color(0.3, 0.15, 0.05, 0.3))
		draw_texture_rect_region(_tex, Rect2(-8, -23, 16, 24), Rect2(f2 * 16, dir * 24, 16, 24))
	if tag != "":
		var y := -34 + int(round(sin(t * 4.0)))
		draw_rect(Rect2(-5, y - 9, 10, 10), Color("#2b1812"))
		draw_rect(Rect2(-4, y - 8, 8, 8), tag_col)
		draw_string(PIXEL, Vector2(-3, y - 1), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#2b1812"))
		draw_colored_polygon(PackedVector2Array([Vector2(-3, y + 1), Vector2(4, y + 1), Vector2(0, y + 4)]), Color("#2b1812"))
	if bubble_t > 0.0 and bubble != "":
		var w := PIXEL.get_string_size(bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		var r := Rect2(Vector2(-w / 2 - 4, -46), Vector2(w + 8, 13))
		draw_rect(r.grow(1), Color("#2b1812"))
		draw_rect(r, Color("#fff4d8"))
		draw_colored_polygon(PackedVector2Array([Vector2(-3, -33), Vector2(3, -33), Vector2(0, -29)]), Color("#2b1812"))
		draw_string(PIXEL, r.position + Vector2(4, 10), bubble, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#2b1812"))
