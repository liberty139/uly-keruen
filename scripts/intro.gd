extends Control
## Заставка перед новой игрой (около 35 секунд, E / Enter / Esc — пропустить).
## Пиксельная схема Евразии: пути постепенно складываются в сеть от Китая до Средиземноморья,
## по ним идут караваны, вдоль путей растут базары, мастерские и караван-сараи; затем камера
## приближается к югу Казахстана — и начинается игра. Карта — упрощённая схема, не точная география.

signal finished

const U := preload("res://scripts/ui.gd")
const CAMEL := preload("res://assets/sprites/camel.png")
const P1 := preload("res://assets/sprites/ch_p1.png")
const P2 := preload("res://assets/sprites/ch_p2.png")
## Текстуры держим в константах: загруженная внутри _draw() картинка освобождается раньше, чем кадр нарисуется.
const CARD_TEX := {"stall_gold": preload("res://assets/sprites/stall_gold.png"), "kiln": preload("res://assets/sprites/kiln.png"), "rabat": preload("res://assets/sprites/rabat.png")}
const INK := Color("#2b1812")
const LON0 := 20.0
const LAT1 := 56.0
const COLS := 120
const ROWS := 68
const DLON := 0.9
const DLAT := 0.62
const CELL := 10.0
const LENGTH := 35.0

## Моря и озёра (долгота, широта) — грубые контуры.
const WATER := [
	[Vector2(28, 41.3), Vector2(28, 46), Vector2(33, 46.6), Vector2(37, 45.6), Vector2(41.6, 42), Vector2(39, 41), Vector2(33, 42), Vector2(29.5, 41)],
	[Vector2(19, 30), Vector2(19, 39), Vector2(22, 40), Vector2(26, 40.6), Vector2(27, 37), Vector2(30, 36.6), Vector2(36.2, 36.6), Vector2(35.5, 33), Vector2(34.5, 31.3), Vector2(32, 31), Vector2(29, 31), Vector2(25, 32), Vector2(20, 31)],
	[Vector2(47, 44.3), Vector2(46.6, 46.6), Vector2(49, 47.2), Vector2(51.6, 46.6), Vector2(53.2, 45), Vector2(51, 43.2), Vector2(52, 41.3), Vector2(53.8, 40), Vector2(53.6, 37.2), Vector2(50.2, 36.8), Vector2(49, 38.4), Vector2(49.4, 40.4), Vector2(47.6, 42.6)],
	[Vector2(58.4, 44), Vector2(58.5, 46.2), Vector2(60, 46.8), Vector2(61.6, 46.1), Vector2(61.1, 44), Vector2(59.6, 43.4)],
	[Vector2(73.4, 46.4), Vector2(74, 46.9), Vector2(76, 46.7), Vector2(78.2, 46.5), Vector2(79.2, 46), Vector2(77, 45.8), Vector2(75, 46.1)],
	[Vector2(47.8, 30.2), Vector2(50, 29.6), Vector2(56.4, 26.6), Vector2(56.6, 24), Vector2(54, 24), Vector2(51, 25), Vector2(48.4, 28)],
	[Vector2(32.4, 30), Vector2(34.2, 28), Vector2(43.4, 12), Vector2(44.5, 12.5), Vector2(38, 20), Vector2(33.6, 27.4)],
	[Vector2(14, 14), Vector2(40, 14), Vector2(44, 12), Vector2(52, 16), Vector2(57, 19), Vector2(59, 22.5), Vector2(62, 25.2), Vector2(66.5, 25), Vector2(68.2, 23.4), Vector2(70, 21), Vector2(73, 16), Vector2(75.5, 12), Vector2(80, 13), Vector2(80.3, 16), Vector2(87, 21.3), Vector2(91, 22.3), Vector2(94, 17), Vector2(98, 16), Vector2(99, 12), Vector2(104, 10), Vector2(104, 14)],
	[Vector2(104, 14), Vector2(106, 16), Vector2(108, 16.5), Vector2(106.5, 20), Vector2(110, 21.2), Vector2(117, 23), Vector2(121, 28), Vector2(122, 31), Vector2(121, 32.6), Vector2(119.2, 35), Vector2(122.6, 37.2), Vector2(121, 39), Vector2(118, 39), Vector2(121.6, 41), Vector2(124.4, 39.8), Vector2(126.4, 37), Vector2(126.4, 34.4), Vector2(129.4, 35), Vector2(130, 42), Vector2(132, 44), Vector2(132, 14)],
]
const MOUNTAINS := [
	[Vector2(69, 42.2), Vector2(74, 42.4), Vector2(80, 42.6), Vector2(86, 43.2), Vector2(94, 43.4)],
	[Vector2(67, 36.4), Vector2(71, 37), Vector2(75, 38.2)],
	[Vector2(74, 34.6), Vector2(79, 31), Vector2(85, 28.6), Vector2(95, 28.2)],
	[Vector2(78, 36.4), Vector2(88, 36.4), Vector2(98, 35.4)],
	[Vector2(39.6, 43.4), Vector2(43, 42.8), Vector2(47.4, 41.6)],
	[Vector2(45, 35.4), Vector2(49, 32.4), Vector2(53, 29.6)],
	[Vector2(50, 36.6), Vector2(56, 37.4)],
	[Vector2(78, 45), Vector2(81, 45.2)],
	[Vector2(85, 49.4), Vector2(91, 48.2)],
]
const DESERTS := [Rect2(78, 37, 10, 4), Rect2(55, 37, 7, 4), Rect2(62, 41, 4, 3), Rect2(96, 40, 14, 5), Rect2(40, 18, 14, 10)]
const RIVERS := [
	[Vector2(72, 41), Vector2(68.6, 42.4), Vector2(66.2, 44.4), Vector2(61.6, 46)],
	[Vector2(68.6, 37.2), Vector2(64.2, 39), Vector2(61.2, 41.6), Vector2(59.6, 43.6)],
	[Vector2(80.4, 43.8), Vector2(77.2, 44), Vector2(74.6, 45.6)],
	[Vector2(96, 35.6), Vector2(104, 37), Vector2(110, 40.4), Vector2(111, 35), Vector2(118.6, 37.6)],
	[Vector2(97, 32), Vector2(104, 29), Vector2(112, 30), Vector2(121, 31.6)],
	[Vector2(39, 38.6), Vector2(44, 33.2), Vector2(47.8, 30.2)],
	[Vector2(75, 35.2), Vector2(72, 30), Vector2(68.4, 24.4)],
	[Vector2(78, 30), Vector2(84, 25.6), Vector2(89, 24), Vector2(90.4, 22.4)],
	[Vector2(45, 54), Vector2(47, 50), Vector2(46.2, 48), Vector2(47.6, 46.6)],
]
## Города схемы (существовали в X–XIII веках).
const NODES := {
	"changan": ["Чанъань", Vector2(108.9, 34.3)], "dunhuang": ["Дуньхуан", Vector2(94.7, 40.1)],
	"turfan": ["Турфан", Vector2(89.2, 42.9)], "kashgar": ["Кашгар", Vector2(76.0, 39.5)],
	"balasagun": ["Баласагун", Vector2(75.25, 42.75)], "taraz": ["Тараз", Vector2(71.37, 42.9)],
	"otrar": ["Отырар", Vector2(68.3, 42.85)], "samarkand": ["Самарканд", Vector2(66.96, 39.65)],
	"bukhara": ["Бухара", Vector2(64.4, 39.8)], "merv": ["Мерв", Vector2(61.8, 37.6)],
	"balkh": ["Балх", Vector2(66.9, 36.7)], "india": ["Индия", Vector2(77.2, 28.6)],
	"rey": ["Рей", Vector2(51.4, 35.6)], "baghdad": ["Багдад", Vector2(44.4, 33.3)],
	"constantinople": ["Константинополь", Vector2(28.97, 41.0)], "itil": ["Итиль", Vector2(47.5, 46.4)],
	"kayalyk": ["Каялык", Vector2(80.0, 45.05)],
}
## Пути: [от, до, когда начинает прокладываться (с)]. Сеть растёт с востока на запад.
const LINKS := [
	["changan", "dunhuang", 5.5], ["dunhuang", "turfan", 7.0], ["dunhuang", "kashgar", 7.4],
	["turfan", "balasagun", 8.6], ["kashgar", "samarkand", 9.0], ["balasagun", "taraz", 9.6], ["turfan", "kayalyk", 9.9],
	["kayalyk", "balasagun", 10.6], ["taraz", "otrar", 10.4], ["samarkand", "bukhara", 10.8], ["otrar", "samarkand", 11.2],
	["bukhara", "merv", 11.6], ["samarkand", "balkh", 11.9], ["balkh", "india", 12.6], ["merv", "rey", 12.4],
	["rey", "baghdad", 13.2], ["otrar", "itil", 13.0], ["baghdad", "constantinople", 14.0], ["itil", "constantinople", 14.4],
]
const CARAVANS := [
	[["changan", "dunhuang", "kashgar", "samarkand", "merv", "rey", "baghdad"], 14.0, 0.06],
	[["constantinople", "itil", "otrar", "taraz", "balasagun", "turfan"], 15.0, 0.07],
	[["india", "balkh", "samarkand", "bukhara"], 16.0, 0.12],
	[["baghdad", "rey", "merv", "bukhara", "samarkand", "kashgar"], 17.0, 0.08],
]
const CAPTIONS := [
	[0.0, "Шёлковый путь — это не одна дорога, а целая сеть караванных путей через Евразию."],
	[5.5, "Пути складывались постепенно, веками: от городов Китая через Среднюю Азию — к Ирану, Индии и Средиземноморью."],
	[14.5, "Пути соединяли регионы и народы. Шёлк и бумага шли на запад, серебро, стекло и кони — на восток, а вместе с товарами — знания и ремёсла."],
	[21.0, "Вдоль путей росли базары, мастерские и караван-сараи: города богатели от торговли."],
	[27.5, "Юг Казахстана и Жетысу, X–XIII века. Здесь начинается путь двух купцов!"],
]

var t := 0.0
var tex: ImageTexture
var _done := false
var _panel: StyleBox
## Куда ставить подпись города на общей карте, чтобы соседние не налезали друг на друга.
const LABEL_SIDE := {"otrar": "left", "taraz": "up", "balasagun": "down", "samarkand": "down", "bukhara": "left", "kashgar": "down", "merv": "left", "balkh": "down", "kayalyk": "up", "turfan": "up"}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_map()
	_panel = U.frame("panel", 0)


## Карта рисуется один раз в маленькую картинку 120×68 и растягивается без сглаживания — пиксели крупные.
func _build_map() -> void:
	var img := Image.create(COLS, ROWS, false, Image.FORMAT_RGBA8)
	var polys: Array = []
	for w in WATER:
		polys.append(PackedVector2Array(w))
	for y in ROWS:
		for x in COLS:
			var g := _geo(x + 0.5, y + 0.5)
			var col := Color("#f0d49c") if (x * 7 + y * 13) % 11 != 0 else Color("#e8c78c")
			for d in DESERTS:
				if (d as Rect2).has_point(g) and (x + y) % 3 == 0:
					col = Color("#e3b876")
			for pl in polys:
				if Geometry2D.is_point_in_polygon(g, pl):
					col = Color("#5aa6a0")
			img.set_pixel(x, y, col)
	for line in RIVERS:
		_stroke(img, line, Color("#4a948e"), false)
	for line in MOUNTAINS:
		_stroke(img, line, Color("#a8785a"), true)
	tex = ImageTexture.create_from_image(img)


func _stroke(img: Image, line: Array, col: Color, peaks: bool) -> void:
	for i in range(line.size() - 1):
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var n := int(a.distance_to(b) / 0.25) + 1
		for k in n + 1:
			var g := a.lerp(b, float(k) / n)
			var c := _cell(g)
			if c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS:
				img.set_pixelv(c, col)
				if peaks and c.y > 0 and (c.x % 3 == 0):
					img.set_pixel(c.x, c.y - 1, Color("#fff1d6") if c.x % 2 == 0 else Color("#8a5a3e"))


func _geo(cx: float, cy: float) -> Vector2:
	return Vector2(LON0 + cx * DLON, LAT1 - cy * DLAT)


func _cell(g: Vector2) -> Vector2i:
	return Vector2i(int((g.x - LON0) / DLON), int((LAT1 - g.y) / DLAT))


## Точка карты (в пикселях большой карты 1200×680).
func _base(g: Vector2) -> Vector2:
	return Vector2((g.x - LON0) / DLON, (LAT1 - g.y) / DLAT) * CELL


func _zoom() -> float:
	return lerpf(1.0, 3.4, _ease(clampf((t - 27.5) / 5.0, 0.0, 1.0)))


func _focus() -> Vector2:
	var a := Vector2(COLS, ROWS) * CELL / 2.0
	var b := _base(Vector2(72.5, 43.4))
	return a.lerp(b, _ease(clampf((t - 27.5) / 5.0, 0.0, 1.0)))


func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _screen(g: Vector2) -> Vector2:
	return ((_base(g) - _focus()) * _zoom() + size / 2.0).floor()


func _process(delta: float) -> void:
	t += delta
	queue_redraw()
	if t > 1.0 and (Input.is_action_just_pressed("p1_use") or Input.is_action_just_pressed("p2_use") or Input.is_action_just_pressed("pause") or Input.is_action_just_pressed("ui_accept")):
		_finish()
	elif t >= LENGTH:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	Sfx.play("depart")
	finished.emit()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	var z := _zoom()
	var origin := (size / 2.0 - _focus() * z).floor()
	var appear := clampf(t / 1.5, 0.0, 1.0)
	draw_set_transform(origin, 0.0, Vector2(z, z))
	draw_texture_rect(tex, Rect2(Vector2.ZERO, Vector2(COLS, ROWS) * CELL), false, Color(1, 1, 1, appear))
	draw_set_transform(Vector2.ZERO)
	var k := maxi(1, int(z))
	# пути: пиксельный пунктир, который «прокладывается» от города к городу
	for l in LINKS:
		var p0: float = clampf((t - float(l[2])) / 1.4, 0.0, 1.0)
		if p0 <= 0.0:
			continue
		var a := _screen(NODES[l[0]][1])
		var b := _screen(NODES[l[1]][1])
		var dist := a.distance_to(b)
		var n := int(dist * p0 / (5.0 * k))
		for i in n:
			if i % 2 == 0:
				var p := a.lerp(b, float(i) / maxf(dist / (5.0 * k), 1.0)).floor()
				draw_rect(Rect2(p - Vector2(k, k), Vector2(3, 3) * k), Color("#b8323a"))
	# города: появляются, когда к ним подходит путь
	var shown := {}
	for l in LINKS:
		if t >= float(l[2]):
			shown[l[0]] = maxf(float(shown.get(l[0], 0.0)), t - float(l[2]))
		if t >= float(l[2]) + 1.4:
			shown[l[1]] = maxf(float(shown.get(l[1], 0.0)), t - float(l[2]) - 1.4)
	for id in shown:
		var p2 := _screen(NODES[id][1])
		var pop := clampf(float(shown[id]) / 0.25, 0.0, 1.0)
		var s := roundf(4.0 * k * pop)
		var home: bool = id in ["otrar", "taraz", "balasagun", "kayalyk"]
		draw_rect(Rect2(p2 - Vector2(s + 2, s + 2), Vector2(s * 2 + 4, s * 2 + 4)), INK)
		draw_rect(Rect2(p2 - Vector2(s, s), Vector2(s * 2, s * 2)), Color("#ffd27a") if home else Color("#fff1d6"))
		if pop >= 1.0 and not (z > 2.4 and id in ["samarkand", "kashgar", "merv", "balkh"]):   # в финальном кадре их закрывают караван и подпись
			var fs := 8 * (2 if z > 2.4 else 1)
			var nm := String(NODES[id][0])
			var w := U.PIX.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var off := Vector2(0, -s - 6)
			match String(LABEL_SIDE.get(id, "up")):
				"down": off = Vector2(0, s + fs + 8)
				"left": off = Vector2(-w / 2 - s - 8, fs / 2.0)
				"right": off = Vector2(w / 2 + s + 8, fs / 2.0)
			_label(nm, p2 + off, fs)
	# караваны идут по путям туда и обратно
	for cv in CARAVANS:
		if t < float(cv[1]):
			continue
		var path: Array = cv[0]
		var u := fmod((t - float(cv[1])) * float(cv[2]), 2.0)
		if u > 1.0:
			u = 2.0 - u
		var pos := _along(path, u)
		var f := int(t * 6.0) % 4
		var cs := 1 if z < 2.0 else 2
		draw_texture_rect_region(CAMEL, Rect2(pos - Vector2(17, 26) * cs, Vector2(34, 28) * cs), Rect2(f * 34, 28, 34, 28))
	# базары, мастерские, караван-сараи — карточки из спрайтов игры
	if t > 21.0 and t < 29.0:
		var cards := [["stall_gold", "базары", 21.0], ["kiln", "мастерские", 22.5], ["rabat", "караван-сараи", 24.0]]
		var x := 40.0
		for c in cards:
			if t < float(c[2]):
				continue
			var a2 := clampf((t - float(c[2])) / 0.3, 0.0, 1.0) * clampf((29.0 - t) / 0.5, 0.0, 1.0)
			var r := Rect2(Vector2(x, 380), Vector2(200, 170))
			draw_style_box(_panel, r)
			var sp: Texture2D = CARD_TEX[c[0]]
			var sc := 2.0 if sp.get_width() <= 60 else 1.0
			var sz := Vector2(sp.get_size()) * sc
			draw_texture_rect(sp, Rect2(Vector2(x + (200 - sz.x) / 2, 380 + 118 - sz.y).floor(), sz), false, Color(1, 1, 1, a2))
			var w := U.PIX.get_string_size(String(c[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			draw_string(U.PIX, Vector2(x + (200 - w) / 2, 380 + 150).floor(), String(c[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, INK)
			x += 220
	# финал: крупный караван двух купцов на фоне Жетысу
	if t > 30.5:
		var a3 := clampf((t - 30.5) / 0.8, 0.0, 1.0)
		var base := Vector2(size.x / 2 + 120, size.y - 150).floor()
		var f2 := int(t * 6.0) % 4
		for i in 3:
			var cp := base - Vector2(120 + i * 110, 0)
			draw_texture_rect_region(CAMEL, Rect2(cp - Vector2(51, 81), Vector2(102, 84)), Rect2(((f2 + i) % 4) * 34, 28, 34, 28), Color(1, 1, 1, a3))
		draw_texture_rect_region(P1, Rect2(base - Vector2(24, 70), Vector2(48, 72)), Rect2(((int(t * 8.0)) % 4) * 16, 48, 16, 24), Color(1, 1, 1, a3))
		draw_texture_rect_region(P2, Rect2(base + Vector2(46, -70), Vector2(48, 72)), Rect2(((int(t * 8.0) + 2) % 4) * 16, 48, 16, 24), Color(1, 1, 1, a3))
	# подпись внизу
	var cap := ""
	var cap_t := 0.0
	for c2 in CAPTIONS:
		if t >= float(c2[0]):
			cap = c2[1]
			cap_t = t - float(c2[0])
	if cap != "":
		var ca := clampf(cap_t / 0.4, 0.0, 1.0)
		var pr := Rect2(Vector2(size.x / 2 - 460, size.y - 96), Vector2(920, 76))
		draw_style_box(_panel, pr)
		var lines := _wrap(cap, 17, 880)
		for i in lines.size():
			var lw := U.BOLD.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			draw_string(U.BOLD, Vector2(size.x / 2 - lw / 2, pr.position.y + 32 + i * 24).floor(), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(INK, ca))
	# заголовок, подсказка «пропустить», схема
	var title := "ҰЛЫ КЕРУЕН"
	var tw := U.PIX.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var tx := floorf(size.x / 2 - tw / 2)
	draw_rect(Rect2(tx - 14, 30, tw + 28, 38), Color(0.17, 0.09, 0.07, 0.85))
	draw_string(U.PIX, Vector2(tx + 3, 62), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
	draw_string(U.PIX, Vector2(tx, 59), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#ffd27a"))
	_label("E / Enter — пропустить", Vector2(size.x - 120, 30), 8)
	_label("схема: берега и пути упрощены", Vector2(130, size.y - 108), 8)
	# затемнение в конце
	if t > LENGTH - 1.2:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf((t - (LENGTH - 1.2)) / 1.2, 0.0, 1.0)))
	elif t < 0.6:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 1.0 - t / 0.6))


func _along(path: Array, u: float) -> Vector2:
	var pts: Array = []
	var total := 0.0
	for i in path.size():
		pts.append(_screen(NODES[path[i]][1]))
		if i > 0:
			total += (pts[i] as Vector2).distance_to(pts[i - 1])
	var d := u * total
	for i in range(1, pts.size()):
		var seg: float = (pts[i] as Vector2).distance_to(pts[i - 1])
		if d <= seg:
			return (pts[i - 1] as Vector2).lerp(pts[i], d / maxf(seg, 0.001)).floor()
		d -= seg
	return pts[pts.size() - 1]


func _label(s: String, center: Vector2, fs: int) -> void:
	var w := U.PIX.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := (center - Vector2(w / 2, 0)).floor()
	draw_rect(Rect2(p + Vector2(-3, -fs - 2), Vector2(w + 6, fs + 5)), Color(0.17, 0.09, 0.07, 0.8))
	draw_string(U.PIX, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#fff1d6"))


func _wrap(s: String, fs: int, width: float) -> Array:
	var out: Array = []
	var line := ""
	for word in s.split(" "):
		var tryl := word if line == "" else line + " " + word
		if U.BOLD.get_string_size(tryl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width and line != "":
			out.append(line)
			line = word
		else:
			line = tryl
	if line != "":
		out.append(line)
	return out
