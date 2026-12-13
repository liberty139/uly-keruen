extends Control
## Пиксельная карта юга Казахстана и Жетысу: города, пути, реки, горы, караваны игроков.
## Схема для игры: положение городов и расстояния — приблизительные. Самарканд лежит за юго-западным краем карты.

const D := preload("res://scripts/data.gd")
const PIXEL := preload("res://assets/fonts/PressStart2P.ttf")
const MAP := preload("res://assets/ui/map.png")
const ICON := preload("res://assets/sprites/city_icon.png")
const CAMEL := preload("res://assets/sprites/camel.png")
const INK := Color("#2b1812")
## Точки городов на картинке карты (в единицах карты ×3). Первые пять совпадают с нарисованной картой,
## новые пересчитаны из широты и долготы (D.CITIES[c]["geo"]) по тем же пяти опорным точкам.
const MAP_POS := {
	"otrar": Vector2(40, 293), "isfijab": Vector2(117, 340), "taraz": Vector2(200, 289),
	"talkhiz": Vector2(502, 252), "kayalyk": Vector2(650, 70),
	"yasy": Vector2(50, 242), "sauran": Vector2(16, 198), "balasagun": Vector2(402, 300),
	"samarkand": Vector2(12, 388),
}
## Куда ставить подпись: below — под значком, left — слева, иначе над значком.
const LABEL_AT := {"isfijab": "right", "otrar": "below", "yasy": "left", "sauran": "left", "samarkand": "right"}

var who := 1
var dest := ""
var path: Array = []
var travel_mode := false
var t := 0.0
var jolt := Vector2.ZERO   # тряска при событии в пути


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _k() -> int:
	return maxi(1, int(minf(size.x / MAP.get_width(), size.y / MAP.get_height())))


func _off() -> Vector2:
	var k := _k()
	return ((size - Vector2(MAP.get_size()) * k) / 2.0).floor()


func _tf(p: Vector2) -> Vector2:
	return _off() + (Vector2(p.x / 3.0, (p.y - 20.0) / 3.0) * _k()).floor()


func _cp(c: String) -> Vector2:
	return _tf(MAP_POS[c])


func _draw() -> void:
	draw_set_transform(jolt)
	var k := _k()
	var off := _off()
	draw_rect(Rect2(off - Vector2(k, k) * 2, Vector2(MAP.get_size()) * k + Vector2(k, k) * 4), INK)
	draw_texture_rect(MAP, Rect2(off, Vector2(MAP.get_size()) * k), false)
	var fs := 8 * maxi(1, int(k / 2))
	_text("Балқаш", _tf(Vector2(410, 44)), fs, Color("#2f5d55"))
	_text("Сырдария", _tf(Vector2(4, 262)), fs, Color("#2f5d55"))
	_text("Іле", _tf(Vector2(560, 186)), fs, Color("#2f5d55"))
	# пути: пиксельный пунктир
	for r in D.ROUTES:
		var a := _cp(r[0])
		var b := _cp(r[1])
		var on := _on_path(r[0], r[1])
		var n := int(a.distance_to(b) / (3 * k))
		for i in n:
			if i % 2 == 0:
				var p := a.lerp(b, float(i) / n).floor()
				draw_rect(Rect2(p, Vector2(k, k) * (2 if on else 1)), Color("#b8323a") if on else Color("#6b4026"))
		if a.distance_to(b) > 70.0:   # у коротких путей подпись не помещается — длина видна в окне карты
			var mid := ((a + b) / 2).floor() + Vector2(2, -2) * k
			_text("%d км" % r[2], mid, 8, Color("#6b4026"), true)
	# города
	for c in D.CITY_ORDER:
		var p := _cp(c)
		var sel: bool = c == dest
		var s := k
		var r := Rect2(p - Vector2(ICON.get_size()) * s / 2.0, Vector2(ICON.get_size()) * s)
		if sel:
			var pulse := int(t * 4.0) % 2
			draw_rect(r.grow(2 * k + pulse * k), Color("#ffd27a"))
			draw_rect(r.grow(k), INK)
		draw_texture_rect(ICON, r, false)
		for i in Game.city_level(c) + 1:
			draw_rect(Rect2(r.position + Vector2(i * 4 * k, r.size.y + k), Vector2(3 * k, 3 * k)), Color("#e8a93a"))
		var at: String = LABEL_AT.get(c, "above")
		var fs2 := 8 * maxi(1, int(k / 2)) if k >= 2 else 8
		var nm := String(D.CITIES[c]["name"]) + (" ↙" if c == "samarkand" else "")
		var tw := PIXEL.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		match at:
			"below": _text(nm, p + Vector2(0, r.size.y / 2 + 12 * k), fs2, INK, true, true)
			"left": _text(nm, p + Vector2(-r.size.x / 2 - 4 - tw / 2, fs2 / 2.0), fs2, INK, true, true)
			"right": _text(nm, p + Vector2(r.size.x / 2 + 4 + tw / 2, fs2 / 2.0 - 4 * k), fs2, INK, true, true)
			_: _text(nm, p + Vector2(0, -r.size.y / 2 - 3 * k), fs2, INK, true, true)
	# караваны
	for n in [1, 2]:
		var pl := Game.p(n)
		var pos: Vector2
		var moving := false
		if Game.traveling(n):
			pos = _travel_pos(pl["travel"])
			moving = true
		else:
			pos = _cp(pl["city"]) + Vector2(10 if n == 1 else -10, 9) * k
		_marker(pos.floor(), n, moving, k)
	if travel_mode:   # в окне карты под схемой идут строки маршрута — там подпись не помещается
		_text("Схема путей · расстояния приблизительные · Самарканд — за краем карты", Vector2(off.x, off.y + MAP.get_height() * k + 6 + 8), 8, Color("#fff1d6"))


func _text(s: String, pos: Vector2, size: int, col: Color, center := false, bg := false) -> void:
	var w := PIXEL.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos - Vector2(w / 2 if center else 0.0, 0)
	if bg:
		draw_rect(Rect2(p + Vector2(-3, -size - 2), Vector2(w + 6, size + 5)), Color(1, 0.95, 0.84, 0.85))
	draw_string(PIXEL, p.floor(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _on_path(a: String, b: String) -> bool:
	for i in range(path.size() - 1):
		if (path[i] == a and path[i + 1] == b) or (path[i] == b and path[i + 1] == a):
			return true
	return false


func _travel_pos(tr: Dictionary) -> Vector2:
	var pts: Array = tr["path"]
	var segs: Array = []
	var total := 0.0
	for i in range(pts.size() - 1):
		var a := _cp(pts[i])
		var b := _cp(pts[i + 1])
		segs.append([a, b, a.distance_to(b)])
		total += a.distance_to(b)
	var d := clampf(float(tr["t"]), 0.0, 1.0) * total
	for s in segs:
		if d <= float(s[2]):
			return (s[0] as Vector2).lerp(s[1], d / maxf(float(s[2]), 0.001))
		d -= float(s[2])
	return _cp(tr["to"])


func _marker(p: Vector2, n: int, moving: bool, k: int) -> void:
	var s := maxi(1, int(k / 2)) if k > 1 else 1
	var f := int(t * 6.0) % 4 if moving else 0
	draw_texture_rect_region(CAMEL, Rect2(p - Vector2(17, 26) * s, Vector2(34, 28) * s), Rect2(f * 34, 28, 34, 28))
	var c := p + Vector2(-5, -36) * s
	draw_rect(Rect2(c, Vector2(10, 10) * s), INK)
	draw_rect(Rect2(c + Vector2(1, 1) * s, Vector2(8, 8) * s), Color("#ffd27a") if n == 1 else Color("#ff9a8a"))
	draw_string(PIXEL, c + Vector2(1, 8) * s + Vector2(s, 0), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 8 * s, INK)
