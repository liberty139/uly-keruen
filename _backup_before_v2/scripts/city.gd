extends Node2D
## Пиксельный город одного игрока (внутри его SubViewport): тайлы, постройки, торговцы, горожане, ходьба.
## Единица — один пиксель арта; тайл 16×16. Экран увеличивает всё в 3 раза без сглаживания.

const D := preload("res://scripts/data.gd")
const Prop := preload("res://scripts/prop.gd")
const Char := preload("res://scripts/char.gd")

const T := 16
const W := 512
const H := 416
const WALK := Rect2(10, 68, 492, 332)
const CENTER := Vector2(256, 252)
const GATE := Vector2(446, 262)
const SPEED := 74.0
const REACH := 24.0
const SKY := 44      # столько пикселей неба над городом: под плашкой HUD не прячутся постройки
const FLOOR := 16    # и земли под городом — под подсказками клавиш
const MERCH_POS := {"craft": Vector2(190, 206), "foreign": Vector2(322, 206), "farmer": Vector2(190, 312), "nomad": Vector2(84, 252), "camel": Vector2(404, 356)}
const LAND_POS := [Vector2(84, 126), Vector2(300, 126)]
const STALL_TEX := {"craft": "stall_teal", "foreign": "stall_purple", "farmer": "stall_olive"}
const SKIN := {"nomad": "nomad", "craft": "craft", "farmer": "farmer", "foreign": "foreign", "camel": "camelman"}
const TINT := {"river": Color(1, 1, 1), "rabat": Color(1, 0.97, 0.93), "mausoleum": Color(1, 0.95, 0.9), "mountain": Color(0.98, 0.99, 0.93), "temples": Color(0.97, 1, 0.92)}

var who := 1
var city := ""
var style := "river"
var input_on := true
var ysort: Node2D
var player: Node2D
var ghost: Node2D
var cam: Camera2D
var caravan: Array = []
var obstacles: Array = []
var spots: Array = []
var near := {}
var _tiles: Texture2D
var _wall: Texture2D
var _gate: Texture2D
var _water_f := 0
var _water_t := 0.0
var _step_t := 0.0
var _acts := {}
var dust: Array = []   # пылинки из-под ног: [pos, age]
var _dust_node: Node2D
var _dust_t := 0.0


func setup(n: int) -> void:
	who = n
	var pre := "p%d_" % n
	_acts = {"left": pre + "left", "right": pre + "right", "up": pre + "up", "down": pre + "down"}
	_tiles = load("res://assets/sprites/tiles.png")
	_wall = load("res://assets/sprites/wall.png")
	_gate = load("res://assets/sprites/gate.png")


func build(c: String) -> void:
	city = c
	style = D.CITIES[c]["style"]
	for ch in get_children():
		ch.queue_free()
	obstacles.clear(); spots.clear(); caravan.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c)
	dust.clear()
	_dust_node = Node2D.new()
	_dust_node.draw.connect(_draw_dust)
	add_child(_dust_node)
	ysort = Node2D.new()
	ysort.y_sort_enabled = true
	add_child(ysort)
	obstacles.append(Rect2(416, 40, 64, 26))  # ворота
	_build_edges(rng)
	_build_landmarks()
	_build_bazaar(rng)
	player = _char("p%d" % who)
	player.tag = str(who)
	player.tag_col = Color("#ffd27a") if who == 1 else Color("#ff9a8a")
	var pos: Vector2 = Game.p(who)["pos"]
	player.position = pos if WALK.has_point(pos) and not _blocked(pos) else GATE + Vector2(-26, (who - 1.5) * 24)
	cam = Camera2D.new()
	cam.limit_left = 0; cam.limit_top = -SKY; cam.limit_right = W; cam.limit_bottom = H + FLOOR
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	player.add_child(cam)
	cam.make_current()
	ghost = _char("p%d" % (3 - who))
	ghost.tag = str(3 - who)
	ghost.tag_col = Color("#ff9a8a") if who == 1 else Color("#ffd27a")
	ghost.visible = false
	_refresh_caravan()
	queue_redraw()


func _char(skin: String) -> Node2D:
	var c := Char.new()
	c.skin = skin
	ysort.add_child(c)
	return c


func _add(kind: String, pos: Vector2, params := {}, foot := Vector2.ZERO) -> Node2D:
	var pr := Prop.new().setup(kind, pos, params)
	ysort.add_child(pr)
	if foot != Vector2.ZERO:
		obstacles.append(Rect2(pos.x - foot.x / 2, pos.y - foot.y, foot.x, foot.y))
	return pr


# ---------- окраины ----------
func _build_edges(rng: RandomNumberGenerator) -> void:
	var houses := ["house_a", "house_b", "house_c", "house_dome"]
	var widths := {"house_a": 48, "house_b": 38, "house_c": 56, "house_dome": 48}
	if style != "river":
		for x in [36, 116, 300, 380, 476]:
			if style == "temples" and x < 200:
				continue
			var hk: String = houses[rng.randi_range(0, 3)]
			_add(hk, Vector2(x, 414), {"tex": hk}, Vector2(widths[hk] - 4, 12))
	else:
		for x in [60, 250, 470]:
			_add("poplar", Vector2(x, 370), {}, Vector2(6, 4))
		for pos in [Vector2(140, 362), Vector2(318, 362)]:
			_add("pots", pos, {}, Vector2(26, 6))
	_add("house_b", Vector2(388, 120), {"tex": "house_b"}, Vector2(34, 12))
	for pos in [Vector2(22, 160), Vector2(20, 350), Vector2(498, 380)]:
		var tk := "tree_apple" if style == "mountain" else ("poplar" if style in ["rabat", "river"] else "tree")
		_add(tk, pos, {"tex": tk}, Vector2(8, 4))
	match style:
		"rabat":
			_add("minaret", Vector2(186, 126), {}, Vector2(14, 6))
		"mausoleum":
			_add("minaret", Vector2(186, 126), {}, Vector2(14, 6))
			_add("well", Vector2(140, 360), {}, Vector2(18, 6))
		"mountain":
			for pos in [Vector2(140, 365), Vector2(370, 380)]:
				_add("tree_apple", pos, {"tex": "tree_apple"}, Vector2(8, 4))
		"temples":
			for pos in [Vector2(46, 400), Vector2(110, 410)]:
				_add("yurt", pos, {}, Vector2(36, 10))
			_add("fire", Vector2(80, 374), {}, Vector2(10, 4))
			_add("horse", Vector2(160, 396), {"tex": "horse"}, Vector2(22, 4))


func _build_landmarks() -> void:
	var lm: Array = D.CITIES[city]["landmarks"]
	var a: Vector2 = LAND_POS[0]
	var b: Vector2 = LAND_POS[1]
	match style:
		"river":
			_add("citadel", a + Vector2(0, 8), {}, Vector2(120, 22))
			_add("kiln", b, {}, Vector2(50, 12))
			_add("pots", b + Vector2(36, 14), {}, Vector2(26, 6))
		"rabat":
			_add("rabat", a + Vector2(6, 0), {}, Vector2(104, 14))
			_garden(b)
		"mausoleum":
			_add("mausoleum", a, {}, Vector2(76, 14))
			_add("bath", b, {}, Vector2(84, 12))
		"mountain":
			_add("tower", a + Vector2(-46, 0), {}, Vector2(26, 10))
			for i in 4:
				_add("wall_seg", a + Vector2(-30 + i * 16, -6), {"tex": "wall"}, Vector2(16, 8))
			_add("tower", a + Vector2(46, 0), {}, Vector2(26, 10))
			_garden(b)
		"temples":
			_add("temple", a, {}, Vector2(66, 14))
			for o in [Vector2(-34, -6), Vector2(30, 2), Vector2(0, 26)]:
				_add("yurt", b + o, {}, Vector2(36, 10))
			_add("fire", b + Vector2(-2, 2), {}, Vector2(10, 4))
	for i in 2:
		var pos: Vector2 = LAND_POS[i]
		spots.append({"pos": pos + Vector2(0, 14), "kind": "landmark", "id": i, "label": String(lm[i]["title"])})
		_add("label", pos + Vector2(0, 28), {"text": "?"})


func _garden(b: Vector2) -> void:
	for o in [Vector2(-50, -10), Vector2(-24, -14), Vector2(24, -12), Vector2(50, -8), Vector2(-40, 20), Vector2(40, 22)]:
		var tk := "tree_apple" if style == "mountain" else "tree"
		_add(tk, b + o, {"tex": tk}, Vector2(8, 4))


func _build_bazaar(rng: RandomNumberGenerator) -> void:
	var lv := Game.city_level(city)
	for m in MERCH_POS:
		var pos: Vector2 = MERCH_POS[m]
		var md: Dictionary = D.MERCHANTS[m]
		var cols := []
		for g in md["goods"]:
			if Game.markets[city][g]["avail"]:
				cols.append(D.GOODS[g]["col"])
		var npc := _char(SKIN[m])
		match m:
			"nomad":
				_add("yurt", pos + Vector2(-30, -26), {}, Vector2(36, 10))
				_add("horse", pos + Vector2(-38, 76), {"tex": "horse"}, Vector2(44, 6))
				_add("rugs", pos + Vector2(-4, 24), {})
				npc.position = pos + Vector2(4, 0)
				npc.dir = 0
			"camel":
				for i in 3:
					_add("fence", pos + Vector2(-34 + i * 17, 16), {}, Vector2(17, 4))
				var cm := _char("")
				cm.kind = "camel"
				cm.position = pos + Vector2(-20, 6)
				cm.face = 1.0
				npc.position = pos + Vector2(14, 2)
				npc.dir = 1
			_:
				var icons: Array = md["goods"]
				_add("stall", pos, {"tex": STALL_TEX[m], "goods": cols, "icons": icons}, Vector2(44, 14))
				npc.position = pos + Vector2(0, -14)
				npc.dir = 0
		var spot_pos: Vector2 = pos + (Vector2(0, 10) if m in STALL_TEX else Vector2(14, 14))
		spots.append({"pos": spot_pos, "kind": "merchant", "id": m, "label": "%s — %s" % [md["title"], md["sub"]], "npc": npc})
	_add("tandyr_gold", CENTER + Vector2(0, -4), {}, Vector2(24, 8))
	spots.append({"pos": CENTER + Vector2(0, 8), "kind": "tandyr", "id": "", "label": "Алтын тандыр — цель компании"})
	_add("tandyr", Vector2(322, 312), {}, Vector2(16, 6))
	_add("sacks", Vector2(300, 318), {}, Vector2(22, 6))
	spots.append({"pos": GATE, "kind": "caravan", "id": "", "label": "Ваш караван — карта путей"})
	# рост базара: новые лавки, флажки, фонари, больше народу
	var extra := [Vector2(256, 188), Vector2(256, 336), Vector2(382, 210), Vector2(140, 316), Vector2(372, 300), Vector2(120, 196)]
	var tex := ["stall_crimson", "stall_gold", "stall_terra"]
	for i in mini(lv * 2, extra.size()):
		var gs := []
		for k in 3:
			gs.append(D.GOODS[D.GOOD_ORDER[rng.randi_range(0, 7)]]["col"])
		_add("stall", extra[i], {"tex": tex[i % 3], "goods": gs}, Vector2(44, 14))
		var seller := _char("town%d" % rng.randi_range(1, 6))
		seller.position = extra[i] + Vector2(0, -14)
	if lv >= 2:
		_add("banner", Vector2(180, 168), {"w": 152})
	if lv >= 3:
		for pos in [Vector2(146, 256), Vector2(366, 256), Vector2(206, 340), Vector2(306, 340)]:
			_add("lantern", pos, {}, Vector2(4, 3))
	for i in 5 + lv * 3:
		var npc := _char("town%d" % rng.randi_range(1, 6))
		npc.wander = true
		npc.home = CENTER + Vector2(0, 14)
		npc.area = Vector2(96, 50)
		npc.position = CENTER + Vector2(rng.randf_range(-90, 90), rng.randf_range(-30, 60))
		npc.target = npc.position
		npc.speed = rng.randf_range(14, 22)


## Караван у дороги: по верблюду на каждого, с вьюками, если есть груз.
func _refresh_caravan() -> void:
	for c in caravan:
		c.queue_free()
	caravan.clear()
	var n: int = Game.p(who)["camels"]
	var has_cargo := Game.load_w(who) + Game.load_v(who) > 0
	for i in n:
		var c := _char("")
		c.kind = "camel"
		c.face = -1.0
		c.loaded = has_cargo
		c.position = Vector2(478 + (i % 2) * 22, 236 + int(i / 2) * 20 + (i % 2) * 8)
		caravan.append(c)


func refresh() -> void:
	_refresh_caravan()


# ---------- земля ----------
func _tile(cx: int, cy: int) -> int:
	var hsh := absi(hash(Vector2i(cx, cy)))
	var px := cx * T + 8
	var py := cy * T + 8
	if style == "river":
		if cy >= 24: return 11 + _water_f
		if cy == 23: return 13
	if style in ["rabat", "mountain"] and cy == 8 and cx >= 15 and cx <= 23:
		return 14
	var dx := (px - CENTER.x) / 124.0
	var dy := (py - CENTER.y - 6) / 84.0
	if dx * dx + dy * dy <= 1.0:
		return 4 + hsh % 3
	if (cy == 15 or cy == 16) and px > 360:
		return 7 + hsh % 2
	if (cx == 27 or cx == 28) and py < 270:
		return 7 + hsh % 2
	if style in ["temples", "mountain"] and hsh % 3 == 0:
		return 9 + hsh % 2
	var r := hsh % 10
	return 0 if r < 6 else (1 if r < 8 else (2 if r < 9 else 3))


func _draw() -> void:
	if city == "":
		return
	var tint: Color = TINT.get(style, Color.WHITE)
	for cy in int((H + FLOOR) / T) + 1:
		for cx in int(W / T):
			if cy < 3:
				continue
			var i := _tile(cx, cy)
			draw_texture_rect_region(_tiles, Rect2(cx * T, cy * T, T, T), Rect2(i * T, 0, T, T), tint if i < 11 else Color.WHITE)
	# небо и дальний план над стеной
	draw_rect(Rect2(0, -SKY - 4, W, SKY + 4), Color("#f8e2b4"))
	draw_rect(Rect2(0, -14, W, 14), Color("#f7dcaa"))
	draw_rect(Rect2(0, 0, W, 48), Color("#f6d6a0"))
	draw_rect(Rect2(0, 36, W, 12), Color("#f0c890"))
	if style == "mountain":
		for i in 7:
			var x := -40 + i * 90
			var h := 26 + (i % 3) * 6
			draw_colored_polygon(PackedVector2Array([Vector2(x, 48), Vector2(x + 45, 48 - h), Vector2(x + 90, 48)]), Color("#b88a6a") if i % 2 == 0 else Color("#a87a5a"))
			draw_colored_polygon(PackedVector2Array([Vector2(x + 36, 48 - h + 9), Vector2(x + 45, 48 - h), Vector2(x + 54, 48 - h + 9)]), Color("#fff1d6"))
	else:
		for i in 6:
			var x2 := i * 100 - 20
			draw_colored_polygon(PackedVector2Array([Vector2(x2, 48), Vector2(x2 + 50, 34 + (i % 2) * 4), Vector2(x2 + 110, 48)]), Color("#ebbd84"))
	for x in range(0, W, 16):
		if x >= 416 and x < 480:
			continue
		draw_texture(_wall, Vector2(x, 28))
	draw_texture(_gate, Vector2(416, 0))


# ---------- ходьба ----------
func _process(delta: float) -> void:
	if player == null:
		return
	if style == "river":
		_water_t += delta
		if _water_t > 0.6:
			_water_t = 0.0
			_water_f = 1 - _water_f
			queue_redraw()
	var dirv := Vector2.ZERO
	if input_on and not Game.traveling(who):
		dirv = Input.get_vector(_acts["left"], _acts["right"], _acts["up"], _acts["down"])
	player.moving = dirv != Vector2.ZERO
	if player.moving:
		player.set_dir_from(dirv)
		var step := dirv * SPEED * delta
		var np: Vector2 = player.position + Vector2(step.x, 0)
		if not _blocked(np): player.position = np
		np = player.position + Vector2(0, step.y)
		if not _blocked(np): player.position = np
		_step_t += delta
		if _step_t > 0.3:
			_step_t = 0.0
			Sfx.play("step")
		_dust_t += delta
		if _dust_t > 0.12:
			_dust_t = 0.0
			dust.append([player.position + Vector2(randf_range(-3, 3), 0) - dirv * 3.0, 0.0])
	for d in dust:
		d[1] = float(d[1]) + delta
	while not dust.is_empty() and float(dust[0][1]) > 0.5:
		dust.pop_front()
	if _dust_node:
		_dust_node.queue_redraw()
	Game.p(who)["pos"] = player.position
	var other := Game.p(3 - who)
	ghost.visible = other["city"] == city and not Game.traveling(3 - who)
	if ghost.visible:
		var gp: Vector2 = other["pos"]
		var mv: Vector2 = gp - ghost.position
		ghost.moving = mv.length() > 0.05
		ghost.set_dir_from(mv)
		ghost.position = gp
	near = {}
	var best := REACH
	for s in spots:
		var d: float = player.position.distance_to(s["pos"])
		if d < best:
			best = d
			near = s
	# компаньон рядом — можно передать ему груз
	if ghost.visible:
		var dg: float = player.position.distance_to(ghost.position)
		if dg < REACH and dg < best:
			near = {"pos": ghost.position, "kind": "partner", "id": "", "label": "Передать груз игроку %d" % (3 - who)}


func _draw_dust() -> void:
	for d in dust:
		var a: float = float(d[1]) / 0.5
		var pp: Vector2 = d[0]
		var r := 1.0 + a * 2.0
		_dust_node.draw_rect(Rect2((pp - Vector2(r, r * 0.6 + a * 3.0)).round(), Vector2(r * 2, r * 1.2).round()), Color(0.86, 0.72, 0.5, 0.55 * (1.0 - a)))


func _blocked(p: Vector2) -> bool:
	if not WALK.has_point(p):
		return true
	if style == "river" and p.y > 372:
		return true
	var box := Rect2(p - Vector2(4, 3), Vector2(8, 4))
	for r in obstacles:
		if (r as Rect2).intersects(box):
			return true
	return false


func merchant_say(id: String, text: String) -> void:
	for s in spots:
		if s["kind"] == "merchant" and s["id"] == id and s.has("npc"):
			(s["npc"] as Node2D).call("say", text, 3.0)
