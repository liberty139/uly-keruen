extends Control
## Вид дороги: караван игрока идёт по степи, пейзаж прокручивается слоями, день сменяется ночью.
## Один игровой день пути = один круг солнца. Пока открыто событие, караван стоит.

const D := preload("res://scripts/data.gd")
const PIXEL := preload("res://assets/fonts/PressStart2P.ttf")
const CAMEL := preload("res://assets/sprites/camel.png")
const INK := Color("#2b1812")
const NIGHT := Color("#2c2546")
const DAY := Color("#f6d9a4")
const GLOW := Color("#f08a4a")

var who := 1
var t := 0.0         # время анимации шагов
var scroll := 0.0    # пройденный путь в пикселях
var jolt := Vector2.ZERO
var _hero: Texture2D
var _stars: Array = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hero = load("res://assets/sprites/ch_p%d.png" % who)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + who
	for i in 40:
		_stars.append(Vector2(rng.randf(), rng.randf() * 0.6))


func _process(delta: float) -> void:
	if not visible or Game.players.is_empty():
		return
	var pl := Game.p(who)
	if not pl["travel"].is_empty() and pl["event"].is_empty():
		t += delta
		scroll += delta * 34.0
	queue_redraw()


## 0 — рассвет, 0.4 — закат, после 0.5 — ночь. Возвращает яркость дня 0..1.
func _light(phase: float) -> float:
	if phase < 0.5:
		return clampf(sin(PI * phase / 0.5) * 1.6, 0.0, 1.0)
	return 0.0


func _draw() -> void:
	if Game.players.is_empty():
		return
	var pl := Game.p(who)
	var tr: Dictionary = pl["travel"]
	if tr.is_empty():
		return
	draw_set_transform(jolt)
	var r := Rect2(Vector2.ZERO, size).grow(-2)
	var days := float(tr["days"])
	var phase := fmod(float(tr["t"]) * days + 0.08, 1.0)
	var b := _light(phase)
	var glow := clampf(1.0 - absf(b - 0.35) * 3.0, 0.0, 1.0) * (1.0 if b > 0.0 else 0.0)
	draw_rect(r.grow(2), INK)
	# небо: ночь → день, на восходе и закате — оранжевый край
	var sky := NIGHT.lerp(DAY, b)
	draw_rect(r, sky)
	var hz := r.end.y - 58
	draw_rect(Rect2(r.position.x, hz - 22, r.size.x, 22), sky.lerp(GLOW, 0.55 * glow))
	draw_rect(Rect2(r.position.x, hz - 8, r.size.x, 8), sky.lerp(GLOW, 0.8 * glow))
	# звёзды ночью
	if b < 0.6:
		for s in _stars:
			var sp: Vector2 = s
			var a := (1.0 - b / 0.6) * (0.6 + 0.4 * sin(t * 2.0 + sp.x * 30.0))
			draw_rect(Rect2((r.position + Vector2(sp.x * r.size.x, 6 + sp.y * (hz - r.position.y - 30))).floor(), Vector2(2, 2)), Color(1, 0.95, 0.8, a))
	# солнце днём, луна ночью — по дуге
	if b > 0.0:
		var u := clampf(phase / 0.5, 0.0, 1.0)
		var c := Vector2(r.position.x + 30 + u * (r.size.x - 60), hz - 14 - sin(u * PI) * (hz - r.position.y - 40)).floor()
		draw_rect(Rect2(c - Vector2(9, 9), Vector2(18, 18)), Color("#ffd27a"))
		draw_rect(Rect2(c - Vector2(12, 5), Vector2(24, 10)), Color("#ffd27a"))
		draw_rect(Rect2(c - Vector2(5, 12), Vector2(10, 24)), Color("#ffd27a"))
		draw_rect(Rect2(c - Vector2(5, 5), Vector2(10, 10)), Color("#fff1d6"))
	else:
		var u2 := clampf((phase - 0.5) / 0.5, 0.0, 1.0)
		var m := Vector2(r.position.x + 30 + u2 * (r.size.x - 60), hz - 20 - sin(u2 * PI) * (hz - r.position.y - 46)).floor()
		draw_rect(Rect2(m - Vector2(7, 7), Vector2(14, 14)), Color("#f3ead2"))
		draw_rect(Rect2(m - Vector2(2, 7), Vector2(9, 9)), NIGHT.lerp(DAY, 0.15))
	# дальний план: горы Алатау на востоке, холмы — на западе
	var east: bool = "talkhiz" in tr["path"] or "kayalyk" in tr["path"]
	var far := Color("#a98a76").lerp(Color("#3d3552"), 1.0 - b)
	var snow := Color("#fff1d6").lerp(Color("#8b84a6"), 1.0 - b)
	var off := fmod(scroll * 0.15, 120.0)
	for i in int(r.size.x / 120) + 3:
		var x := r.position.x - off + i * 120 - 60
		var h := (46 if east else 20) + (i * 37 % 3) * (10 if east else 5)
		draw_colored_polygon(PackedVector2Array([Vector2(x, hz), Vector2(x + 60, hz - h), Vector2(x + 120, hz)]), far)
		if east:
			draw_colored_polygon(PackedVector2Array([Vector2(x + 46, hz - h + 14), Vector2(x + 60, hz - h), Vector2(x + 74, hz - h + 14)]), snow)
	# средний план: барханы и степь
	var mid := Color("#e3b77a").lerp(Color("#4c4060"), 1.0 - b)
	var off2 := fmod(scroll * 0.45, 90.0)
	for i in int(r.size.x / 90) + 3:
		var x2 := r.position.x - off2 + i * 90 - 45
		draw_colored_polygon(PackedVector2Array([Vector2(x2, hz + 6), Vector2(x2 + 45, hz - 10 - (i % 2) * 4), Vector2(x2 + 90, hz + 6)]), mid)
	# земля и дорога
	var ground := Color("#d9a866").lerp(Color("#3f3550"), 1.0 - b)
	draw_rect(Rect2(r.position.x, hz, r.size.x, r.end.y - hz), ground)
	var road := Color("#c48e52").lerp(Color("#362d46"), 1.0 - b)
	draw_rect(Rect2(r.position.x, hz + 24, r.size.x, 14), road)
	var off3 := fmod(scroll, 40.0)
	for i in int(r.size.x / 40) + 2:
		var x3 := r.position.x - off3 + i * 40
		draw_rect(Rect2(Vector2(x3, hz + 30).floor(), Vector2(8, 2)), road.darkened(0.2))
		draw_rect(Rect2(Vector2(x3 + 22, hz + 12).floor(), Vector2(4, 2)), ground.darkened(0.25))
		draw_rect(Rect2(Vector2(x3 + 12, hz + 46).floor(), Vector2(6, 2)), ground.darkened(0.2))
		if i % 3 == 0:   # кустик саксаула
			draw_rect(Rect2(Vector2(x3 + 30, hz + 6).floor(), Vector2(2, 6)), Color("#6b5a2a").lerp(Color("#2b2438"), 1.0 - b))
			draw_rect(Rect2(Vector2(x3 + 27, hz + 4).floor(), Vector2(8, 3)), Color("#8a8a3a").lerp(Color("#3a3a4a"), 1.0 - b))
	# караван: верблюды и сам игрок, крупно, пиксель ×2
	var moving: bool = pl["event"].is_empty()
	var n := mini(int(pl["camels"]), 5)
	var base := Vector2(r.position.x + r.size.x * 0.62, hz + 34).floor()
	var tint := Color(1, 1, 1).lerp(Color(0.55, 0.55, 0.75), 1.0 - b)
	var loaded := Game.load_w(who) + Game.load_v(who) > 0
	for i in n:
		var f := (int(t * 6.0) + i) % 4 if moving else 0
		var p := base - Vector2(56 + i * 58, 0)
		draw_rect(Rect2(p + Vector2(-24, -2), Vector2(48, 4)), Color(0, 0, 0, 0.18))
		draw_texture_rect_region(CAMEL, Rect2(p - Vector2(34, 54), Vector2(68, 56)), Rect2(f * 34, (28 if loaded else 0), 34, 28), tint)
		if i > 0:   # верёвка между верблюдами
			draw_line(p + Vector2(28, -30), p + Vector2(44, -26), INK, 2.0)
	if _hero:
		var f2 := int(t * 8.0) % 4 if moving else 0
		draw_rect(Rect2(base + Vector2(-10, -2), Vector2(20, 4)), Color(0, 0, 0, 0.18))
		draw_texture_rect_region(_hero, Rect2(base - Vector2(16, 46), Vector2(32, 48)), Rect2(f2 * 16, 2 * 24, 16, 24), tint)
		draw_line(base + Vector2(-8, -22), base + Vector2(-26, -30), INK, 2.0)
	# подпись маршрута
	var lbl := "%s → %s" % [D.CITIES[tr["from"]]["name"], D.CITIES[tr["to"]]["name"]]
	var w := PIXEL.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	draw_rect(Rect2(r.position + Vector2(6, 6), Vector2(w + 12, 16)), Color(0.17, 0.09, 0.07, 0.75))
	draw_string(PIXEL, r.position + Vector2(12, 18), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#ffd27a"))
	var dl := "ночь" if b <= 0.0 else ("закат" if phase > 0.36 else ("рассвет" if phase < 0.1 else "день"))
	var w2 := PIXEL.get_string_size(dl, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	draw_rect(Rect2(Vector2(r.end.x - w2 - 18, r.position.y + 6), Vector2(w2 + 12, 16)), Color(0.17, 0.09, 0.07, 0.75))
	draw_string(PIXEL, Vector2(r.end.x - w2 - 12, r.position.y + 18), dl, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#fff1d6"))
	draw_set_transform(Vector2.ZERO)
