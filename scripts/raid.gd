extends Control
## Мини-игра «Разбойники»: вид сбоку, караван сам идёт вправо, за ним скачут всадники с луками.
## Три полосы, только вверх/вниз. Разбойник натягивает лук — по его полосе мигает линия прицела — и стреляет.
## Попадание — минус 1 прочности. Прочность кончилась — грабёж (Game.raid_finish). Пережил залпы — оторвался.
## Играет только тот, на кого напали: у второго игрока всё идёт как обычно.

const D := preload("res://scripts/data.gd")
const U := preload("res://scripts/ui.gd")
const CAMEL := preload("res://assets/sprites/camel.png")
const HORSE := preload("res://assets/sprites/horse.png")
const RIDER := preload("res://assets/sprites/ch_nomad.png")
const INK := Color("#2b1812")
const SHOTS_TO_WIN := 10      # столько стрел нужно пережить, чтобы оторваться
const ARROW_SPEED := 620.0
const LANE_SPEED := 12.0      # как быстро караван переходит между полосами

var half: Control
var who := 1
var t := 0.0
var scroll := 0.0
var lane := 1                 # 0 верхняя, 1 средняя, 2 нижняя
var cy := 0.0                 # текущая высота каравана (плавно тянется к полосе)
var bandits: Array = []       # {lane, y, x, state: ride/aim/rest, timer, draw}
var arrows: Array = []        # {x, lane, done}
var fired := 0
var phase := "intro"          # intro / play / win / lose / done
var phase_t := 0.0
var flash := 0.0
var shake := 0.0
var pops: Array = []          # всплывающие «−1»: [pos, age]
var dust: Array = []          # пыль из-под копыт: [pos, age]
var _hero: Texture2D
var _next_shot := 1.2


func begin() -> void:
	visible = true
	_hero = load("res://assets/sprites/ch_p%d.png" % who)
	t = 0.0
	lane = 1
	cy = _lane_y(1)
	arrows.clear(); pops.clear(); dust.clear()
	fired = 0
	phase = "intro"
	phase_t = 0.0
	flash = 0.0
	_next_shot = 1.0
	bandits.clear()
	var n := 2 if Game.max_hp(who) <= 3 else 3
	for i in n:
		bandits.append({"lane": i % 3, "y": _lane_y(i % 3), "x": 70.0 + i * 46.0, "state": "ride", "timer": 0.0, "draw": 0.0, "to": i % 3})
	Sfx.play("event")


func _lanes_top() -> float:
	return size.y * 0.42


func _lane_y(i: int) -> float:
	var top := _lanes_top()
	var h := (size.y - 14.0 - top) / 3.0
	return roundf(top + h * (i + 0.78))


func _caravan_x() -> float:
	return roundf(size.x * 0.74)


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	phase_t += delta
	scroll += delta * (170.0 if phase in ["intro", "play"] else 90.0)
	flash = maxf(0.0, flash - delta * 3.0)
	shake = maxf(0.0, shake - delta)
	for p in pops:
		p[1] = float(p[1]) + delta
	pops = pops.filter(func(p): return float(p[1]) < 0.9)
	for d in dust:
		d[1] = float(d[1]) + delta
		d[0] = (d[0] as Vector2) + Vector2(-150.0 * delta, -8.0 * delta)
	dust = dust.filter(func(d): return float(d[1]) < 0.5)
	# управление: только вверх/вниз
	if phase in ["intro", "play"]:
		if Input.is_action_just_pressed(half.acts["up"]):
			lane = maxi(0, lane - 1)
			Sfx.play("click")
		elif Input.is_action_just_pressed(half.acts["down"]):
			lane = mini(2, lane + 1)
			Sfx.play("click")
	cy = lerpf(cy, _lane_y(lane), clampf(delta * LANE_SPEED, 0.0, 1.0))
	match phase:
		"intro":
			_ride(delta, false)
			if phase_t > 1.6:
				phase = "play"; phase_t = 0.0
		"play":
			_ride(delta, true)
			_fly(delta)
			if fired >= SHOTS_TO_WIN and arrows.is_empty() and not _anyone_aiming():
				phase = "win"; phase_t = 0.0
				Sfx.play("arrive")
		"win":
			for b in bandits:
				b["x"] = float(b["x"]) - delta * 140.0   # отстают и исчезают слева
			if phase_t > 1.6:
				_finish(true)
		"lose":
			if phase_t > 1.4:
				_finish(false)
	queue_redraw()


func _anyone_aiming() -> bool:
	for b in bandits:
		if b["state"] == "aim":
			return true
	return false


## Всадники: скачут, переходят на полосу каравана, целятся (линия прицела) и стреляют.
func _ride(delta: float, shoot: bool) -> void:
	var aim_time := lerpf(0.95, 0.6, clampf(float(fired) / SHOTS_TO_WIN, 0.0, 1.0))
	for b in bandits:
		b["y"] = lerpf(float(b["y"]), _lane_y(int(b["lane"])), clampf(delta * 9.0, 0.0, 1.0))
		if randf() < delta * 12.0:
			dust.append([Vector2(float(b["x"]) - 22, float(b["y"]) - 2 + randf_range(-3, 3)), 0.0])
		match String(b["state"]):
			"aim":
				b["timer"] = float(b["timer"]) - delta
				b["draw"] = clampf(1.0 - float(b["timer"]) / aim_time, 0.0, 1.0)
				if float(b["timer"]) <= 0.0:
					arrows.append({"x": float(b["x"]) + 36.0, "lane": int(b["lane"]), "done": false})
					fired += 1
					b["state"] = "rest"
					b["timer"] = randf_range(0.5, 1.0)
					b["draw"] = 0.0
					Sfx.play("click")
			"rest":
				b["timer"] = float(b["timer"]) - delta
				if float(b["timer"]) <= 0.0:
					b["state"] = "ride"
	if not shoot or fired + _aiming_count() >= SHOTS_TO_WIN:
		return
	_next_shot -= delta
	if _next_shot > 0.0:
		return
	# кто свободен — тот и целится; полосу выбирает чаще ту, где караван. Одна полоса всегда безопасна.
	var free: Array = bandits.filter(func(b): return b["state"] == "ride")
	if free.is_empty():
		return
	var busy: Array = []
	for b in bandits:
		if b["state"] == "aim":
			busy.append(int(b["lane"]))
	var options: Array = [0, 1, 2].filter(func(l): return not (l in busy))
	if options.size() <= 1:
		return
	var target: int = lane if (lane in options and randf() < 0.7) else options[randi() % options.size()]
	var shooter: Dictionary = free[randi() % free.size()]
	shooter["lane"] = target
	shooter["state"] = "aim"
	shooter["timer"] = aim_time
	shooter["draw"] = 0.0
	_next_shot = lerpf(1.3, 0.7, clampf(float(fired) / SHOTS_TO_WIN, 0.0, 1.0))


func _aiming_count() -> int:
	var n := 0
	for b in bandits:
		if b["state"] == "aim":
			n += 1
	return n


## Стрелы летят по своей полосе; у каравана — попадание, если он на этой полосе.
func _fly(delta: float) -> void:
	var cx := _caravan_x()
	for a in arrows:
		var before: float = a["x"]
		a["x"] = before + ARROW_SPEED * delta
		var rear := cx - 128.0
		if not a["done"] and before < rear and float(a["x"]) >= rear:
			if absf(cy - _lane_y(int(a["lane"]))) < 26.0:
				a["done"] = true
				a["hit"] = true
				_hit()
	arrows = arrows.filter(func(a): return float(a["x"]) < size.x + 30 and not a.get("hit", false))


func _hit() -> void:
	flash = 1.0
	shake = 0.35
	half.shake_t = 0.3
	pops.append([Vector2(_caravan_x() - 60, cy - 70), 0.0])
	Sfx.play("nope")
	if Game.raid_hit(who):
		phase = "lose"
		phase_t = 0.0
		Sfx.play("event")


func _finish(survived: bool) -> void:
	if phase == "done":
		return
	phase = "done"
	var out := Game.raid_finish(who, survived)
	visible = false
	half._sync_view()
	half.cards.append({"title": "Отбились от разбойников!" if survived else "Караван ограблен", "lines": [out,
		"Прочность каравана восстановлена: %d. Защиту можно улучшить у караванщика." % Game.max_hp(who)], "col": U.GOOD if survived else U.CRIMSON})
	half._topic("guard")
	if String(half.win) == "":
		half._open("info")


# ---------- рисование ----------
func _draw() -> void:
	if size.x < 10:
		return
	var j := Vector2(randf_range(-4, 4), randf_range(-4, 4)).round() if shake > 0.0 else Vector2.ZERO
	draw_set_transform(j)
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(2), INK)
	# небо и солнце
	var hz := _lanes_top() - 18
	draw_rect(Rect2(0, 0, size.x, hz), Color("#f6d9a4"))
	draw_rect(Rect2(0, hz - 30, size.x, 30), Color("#f3c98a"))
	var sc := Vector2(size.x * 0.82, 46).floor()
	draw_rect(Rect2(sc - Vector2(12, 12), Vector2(24, 24)), Color("#ffd27a"))
	draw_rect(Rect2(sc - Vector2(16, 6), Vector2(32, 12)), Color("#ffd27a"))
	draw_rect(Rect2(sc - Vector2(6, 16), Vector2(12, 32)), Color("#ffd27a"))
	# дальние холмы и барханы
	var off := fmod(scroll * 0.12, 140.0)
	for i in int(size.x / 140) + 3:
		var x := -off + i * 140 - 70
		draw_colored_polygon(PackedVector2Array([Vector2(x, hz), Vector2(x + 70, hz - 26 - (i % 3) * 8), Vector2(x + 140, hz)]), Color("#d9a878"))
	var off2 := fmod(scroll * 0.4, 100.0)
	for i in int(size.x / 100) + 3:
		var x2 := -off2 + i * 100 - 50
		draw_colored_polygon(PackedVector2Array([Vector2(x2, hz + 10), Vector2(x2 + 50, hz - 8 - (i % 2) * 5), Vector2(x2 + 100, hz + 10)]), Color("#e3b77a"))
	# земля и три полосы
	draw_rect(Rect2(0, hz + 6, size.x, size.y - hz - 6), Color("#d9a866"))
	var off3 := fmod(scroll, 48.0)
	for l in 3:
		var ly := _lane_y(l) + 6
		draw_rect(Rect2(0, ly - 3, size.x, 8), Color("#c99a5a"))
		for i in int(size.x / 48) + 2:
			var x3 := -off3 + i * 48
			draw_rect(Rect2(Vector2(x3, ly + 10).floor(), Vector2(10, 2)), Color("#b88a4e"))
			if (i + l) % 4 == 0:
				draw_rect(Rect2(Vector2(x3 + 20, ly - 22).floor(), Vector2(2, 6)), Color("#6b5a2a"))
				draw_rect(Rect2(Vector2(x3 + 17, ly - 24).floor(), Vector2(8, 3)), Color("#8a8a3a"))
	# линии прицела: где разбойник натягивает лук — туда полетит стрела
	for b in bandits:
		if b["state"] == "aim":
			var ly2 := _lane_y(int(b["lane"])) - 26
			var on := int(t * 10.0) % 2 == 0
			var x0 := float(b["x"]) + 40
			var n := int((size.x - x0) / 14)
			for i in n:
				if i % 2 == 0:
					draw_rect(Rect2(Vector2(x0 + i * 14, ly2).floor(), Vector2(8, 3)), Color("#e8402a") if on else Color("#ffb04a"))
			draw_rect(Rect2(Vector2(size.x - 34, ly2 - 12), Vector2(26, 26)), INK)
			draw_rect(Rect2(Vector2(size.x - 31, ly2 - 9), Vector2(20, 20)), Color("#e8402a") if on else Color("#ffd27a"))
			draw_string(U.PIX, Vector2(size.x - 25, ly2 + 6), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)
	# пыль
	for d in dust:
		var a: float = float(d[1]) / 0.5
		var dp: Vector2 = d[0]
		var s := 3.0 + a * 5.0
		draw_rect(Rect2((dp - Vector2(s, s) / 2).floor(), Vector2(s, s).floor()), Color(0.9, 0.78, 0.55, 0.7 * (1.0 - a)))
	# всё, что стоит на полосах, — сверху вниз, чтобы нижние перекрывали верхние
	var items: Array = []
	for b in bandits:
		items.append([float(b["y"]), "b", b])
	items.append([cy, "c", null])
	items.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	for it in items:
		if it[1] == "b":
			_draw_bandit(it[2])
		else:
			_draw_caravan()
	# стрелы
	for a2 in arrows:
		var ay := _lane_y(int(a2["lane"])) - 26
		var ax: float = a2["x"]
		draw_rect(Rect2(Vector2(ax - 22, ay).floor(), Vector2(22, 2)), Color("#6b4026"))
		draw_rect(Rect2(Vector2(ax - 26, ay - 2).floor(), Vector2(5, 2)), Color("#fff1d6"))
		draw_rect(Rect2(Vector2(ax - 26, ay + 2).floor(), Vector2(5, 2)), Color("#fff1d6"))
		draw_rect(Rect2(Vector2(ax, ay - 2).floor(), Vector2(4, 6)), Color("#9aa2b0"))
		draw_rect(Rect2(Vector2(ax + 4, ay).floor(), Vector2(3, 2)), Color("#9aa2b0"))
	# «−1»
	for p in pops:
		var pp: Vector2 = (p[0] as Vector2) + Vector2(0, -40.0 * float(p[1]))
		draw_string_outline(U.PIX, pp.floor(), "-1", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 8, INK)
		draw_string(U.PIX, pp.floor(), "-1", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#ff6a4a"))
	if flash > 0.0:
		draw_rect(r, Color(1, 0.2, 0.1, 0.28 * flash))
	draw_set_transform(Vector2.ZERO)
	_draw_ui()


func _draw_caravan() -> void:
	var cx := _caravan_x()
	var f := int(t * 8.0) % 4
	var loaded := Game.used(who) > 0
	var pl := Game.p(who)
	for i in 2:
		var p := Vector2(cx - 54 - i * 64, cy + 4).floor()
		draw_rect(Rect2(p + Vector2(-24, -2), Vector2(48, 4)), Color(0, 0, 0, 0.18))
		draw_texture_rect_region(CAMEL, Rect2(p - Vector2(34, 54), Vector2(68, 56)), Rect2(((f + i) % 4) * 34, 28 if loaded else 0, 34, 28))
		if int(pl["armor"]) > i:   # щиты на боку — видимая защита
			var sp := p + Vector2(-20 + i * 10, -32)
			draw_rect(Rect2(sp + Vector2(2, 0), Vector2(8, 12)), INK)
			draw_rect(Rect2(sp + Vector2(0, 2), Vector2(12, 8)), INK)
			draw_rect(Rect2(sp + Vector2(2, 2), Vector2(8, 8)), Color("#8a5530"))
			draw_rect(Rect2(sp + Vector2(4, 4), Vector2(4, 4)), Color("#e8a93a"))
		if i == 0:
			draw_line(p + Vector2(28, -30), p + Vector2(46, -26), INK, 2.0)
	if _hero:
		var hp := Vector2(cx, cy + 4).floor()
		draw_rect(Rect2(hp + Vector2(-10, -2), Vector2(20, 4)), Color(0, 0, 0, 0.18))
		draw_texture_rect_region(_hero, Rect2(hp - Vector2(16, 46), Vector2(32, 48)), Rect2((int(t * 10.0) % 4) * 16, 2 * 24, 16, 24))
	if flash > 0.5:
		draw_rect(Rect2(Vector2(cx - 180, cy - 56), Vector2(200, 60)), Color(1, 1, 1, 0.25))


func _draw_bandit(b: Dictionary) -> void:
	var p := Vector2(float(b["x"]), float(b["y"]) + 4).floor()
	var f := int(t * 10.0 + float(b["x"])) % 2
	var bob := float((int(t * 10.0) + int(b["x"])) % 2) * -2.0
	draw_rect(Rect2(p + Vector2(-24, -2), Vector2(48, 4)), Color(0, 0, 0, 0.18))
	draw_texture_rect_region(HORSE, Rect2(p + Vector2(-28, -44 + bob), Vector2(56, 44)), Rect2(f * 28, 0, 28, 22))
	# всадник: верхняя половина кочевника, смотрит вправо
	var rp := p + Vector2(-10, -70 + bob)
	draw_texture_rect_region(RIDER, Rect2(rp, Vector2(32, 32)), Rect2(0, 2 * 24, 16, 16))
	draw_rect(Rect2(rp + Vector2(6, 2), Vector2(20, 6)), Color("#2b1812"))   # повязка на лице
	# лук: дуга из пикселей, тетива оттягивается назад
	var drawn: float = b["draw"]
	var bx := rp.x + 34
	var by := rp.y + 20
	for k in range(-5, 6):
		var bend := 4 - absi(k) * 0.8
		draw_rect(Rect2(Vector2(bx + bend, by + k * 3).floor(), Vector2(3, 3)), Color("#6b3a1a"))
	var pull := Vector2(bx - 4 - drawn * 14.0, by)
	draw_line(Vector2(bx, by - 15), pull, Color("#fff1d6"), 1.0)
	draw_line(Vector2(bx, by + 15), pull, Color("#fff1d6"), 1.0)
	if b["state"] == "aim":
		draw_rect(Rect2(Vector2(pull.x, by - 1).floor(), Vector2(bx + 10 - pull.x, 2)), Color("#6b4026"))
		draw_rect(Rect2(Vector2(bx + 10, by - 2).floor(), Vector2(4, 4)), Color("#9aa2b0"))
		if int(t * 8.0) % 2 == 0:
			draw_rect(Rect2(rp + Vector2(10, -20), Vector2(12, 16)), INK)
			draw_rect(Rect2(rp + Vector2(12, -18), Vector2(8, 12)), Color("#e8402a"))
			draw_string(U.PIX, rp + Vector2(12, -7), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#fff1d6"))


func _draw_ui() -> void:
	# плашка: прочность и сколько стрел осталось пережить
	var pr := Rect2(8, 8, 300, 58)
	draw_rect(pr, INK)
	draw_rect(pr.grow(-3), Color("#4a2c1c"))
	draw_string(U.PIX, Vector2(18, 30), "РАЗБОЙНИКИ!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ff9a8a"))
	var hp: int = int(Game.p(who)["hp"])
	var mh := Game.max_hp(who)
	draw_string(U.BOLD, Vector2(18, 54), "прочность", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, U.CREAM)
	for i in mh:
		var hr := Rect2(96 + i * 18, 42, 14, 15)
		draw_rect(hr, Color("#1a0d08"))
		draw_rect(hr.grow(-2), U.CRIMSON if i < hp else Color("#6b5a4a"))
	var left := maxi(0, SHOTS_TO_WIN - fired)
	draw_string(U.BOLD, Vector2(200, 54), "стрел: %d" % left, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, U.GOLD_L)
	var msg := ""
	match phase:
		"intro": msg = "Уклоняйтесь от стрел: %s — вверх/вниз" % half.keyname["ud"]
		"win": msg = "Оторвались от погони!"
		"lose": msg = "Прочность кончилась — разбойники грабят караван..."
	if msg != "":
		var w := U.BOLD.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var mr := Rect2(Vector2((size.x - w) / 2 - 14, 84).floor(), Vector2(w + 28, 36))
		draw_rect(mr, INK)
		draw_rect(mr.grow(-3), Color("#fff1d6"))
		draw_string(U.BOLD, mr.position + Vector2(14, 25), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
