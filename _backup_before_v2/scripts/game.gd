extends Node
## Общая модель компании (автозагрузка Game): казна, рынки, время, журнал, путешествия, сохранение.
## Оба игрока работают с этим объектом — поэтому покупка одного сразу меняет цены для другого.

const D := preload("res://scripts/data.gd")
const SAVE_PATH := "user://uly_keruen_save.json"

signal changed                         # что-то в экономике изменилось — интерфейсы перерисовываются
signal logged(text: String, who: int)  # новая запись в журнале
signal toast(text: String, who: int)   # короткое уведомление (who = 0 для обоих)
signal city_grew(city: String, level: int)
signal good_unlocked(city: String, good: String)
signal arrived(who: int, city: String)
signal travel_event(who: int, ev: Dictionary)
signal won
signal order_done(city: String, order: Dictionary, who: int)  # заказ города выполнен
signal coins(who: int, amount: int)    # деньги пришли (+) или ушли (−): для летящих монет

var money := 0
var goal := 3000
var day := 1
var markets := {}        # city -> good -> {stock, base, avail, imported}
var volume := {}         # city -> оборот в монетах
var levels := {}         # city -> уровень базара 0..3
var log_lines: Array = []
var seen_goods := {}     # товары, о которых уже была справка
var visited := {}        # города, где уже показана справка
var known := {}          # город -> последние известные цены {day, buy, sell}
var players: Array = []  # два словаря-состояния игроков
var stats := {"trades": 0, "profit": 0, "trips": 0, "events": 0, "orders": 0, "gifts": 0}
var orders := {}         # city -> текущий заказ {idx, need, total, bonus, big, why, by}
var finished := false
var rng := RandomNumberGenerator.new()
var _travel_clock := 0.0


func _enter_tree() -> void:
	_setup_keys()


func _ready() -> void:
	rng.randomize()
	new_game("short")


## Управление: физические клавиши — работает и при русской раскладке.
## Игрок 1: WASD, E (действие), Tab (караван), M (карта). Игрок 2: стрелки, Enter, правый Shift, P.
func _setup_keys() -> void:
	var keys := {
		"p1_up": [KEY_W], "p1_down": [KEY_S], "p1_left": [KEY_A], "p1_right": [KEY_D],
		"p1_use": [KEY_E, KEY_SPACE], "p1_bag": [KEY_TAB], "p1_map": [KEY_M],
		"p2_up": [KEY_UP], "p2_down": [KEY_DOWN], "p2_left": [KEY_LEFT], "p2_right": [KEY_RIGHT],
		"p2_use": [KEY_ENTER, KEY_KP_ENTER], "p2_bag": [-KEY_SHIFT], "p2_map": [KEY_P],
		"pause": [KEY_ESCAPE],
	}
	for act in keys:
		if InputMap.has_action(act):
			InputMap.erase_action(act)
		InputMap.add_action(act, 0.2)
		for k in keys[act]:
			var ev := InputEventKey.new()
			ev.physical_keycode = absi(k)
			if k < 0:
				ev.location = KEY_LOCATION_RIGHT  # только правый Shift
			InputMap.action_add_event(act, ev)


# ---------- новая игра / игроки ----------
func new_game(mode: String) -> void:
	money = D.START_MONEY
	goal = int(D.GOALS.get(mode, 3000))
	day = 1
	markets.clear(); volume.clear(); levels.clear(); log_lines.clear(); seen_goods.clear(); visited.clear(); known.clear()
	stats = {"trades": 0, "profit": 0, "trips": 0, "events": 0, "orders": 0, "gifts": 0}
	finished = false
	orders.clear()
	for c in D.CITY_ORDER:
		var cd: Dictionary = D.CITIES[c]
		markets[c] = {}
		for g in D.GOOD_ORDER:
			var absent: bool = g in cd["absent"]
			var base: int = int(cd["stock"][g])
			markets[c][g] = {"stock": 0 if absent else base, "base": base, "avail": not absent, "imported": 0}
		volume[c] = 0
		levels[c] = 0
		_new_order(c, 0)
	players = [_new_player(1, "taraz"), _new_player(2, "otrar")]
	remember("taraz"); remember("otrar")
	add_log("Компания «Ұлы керуен» основана. Казна: %d монет. Цель — Алтын тандыр за %d." % [money, goal], 0)
	changed.emit()


func _new_player(n: int, city: String) -> Dictionary:
	var cargo := {}
	for g in D.GOOD_ORDER:
		cargo[g] = 0
	return {"n": n, "city": city, "camels": D.START_CAMELS, "cargo": cargo,
		"travel": {}, "pos": Vector2.ZERO, "event": {}}


func p(who: int) -> Dictionary:
	return players[who - 1]


# ---------- караван ----------
func cap_w(who: int) -> int:
	return int(p(who)["camels"]) * D.CAMEL_W


func cap_v(who: int) -> int:
	return int(p(who)["camels"]) * D.CAMEL_V


func load_w(who: int) -> int:
	var s := 0
	for g in D.GOOD_ORDER:
		s += int(p(who)["cargo"][g]) * int(D.GOODS[g]["w"])
	return s


func load_v(who: int) -> int:
	var s := 0
	for g in D.GOOD_ORDER:
		s += int(p(who)["cargo"][g]) * int(D.GOODS[g]["v"])
	return s


func cargo_value(who: int) -> int:
	var s := 0
	for g in D.GOOD_ORDER:
		s += int(p(who)["cargo"][g]) * int(D.GOODS[g]["price"])
	return s


## Сколько единиц товара ещё влезет в караван (по весу и по объёму).
func fit(who: int, g: String) -> int:
	var w: int = int(D.GOODS[g]["w"])
	var v: int = int(D.GOODS[g]["v"])
	var by_w: int = 9999 if w == 0 else int((cap_w(who) - load_w(who)) / w)
	var by_v: int = 9999 if v == 0 else int((cap_v(who) - load_v(who)) / v)
	return maxi(0, mini(by_w, by_v))


func camel_price(who: int) -> int:
	return 110 + 40 * (int(p(who)["camels"]) - D.START_CAMELS)


func buy_camel(who: int) -> String:
	var pl := p(who)
	if not pl["travel"].is_empty():
		return "Караван в пути."
	if int(pl["camels"]) >= D.MAX_CAMELS:
		return "Больше верблюдов не прокормить (максимум %d)." % D.MAX_CAMELS
	var price := camel_price(who)
	if money < price:
		return "В казне не хватает %d монет." % (price - money)
	money -= price
	pl["camels"] = int(pl["camels"]) + 1
	add_log("Игрок %d купил верблюда за %d. Теперь верблюдов: %d." % [who, price, pl["camels"]], who)
	Sfx.play("camel")
	changed.emit()
	save_game()
	return ""


# ---------- цены ----------
func _unit_price(c: String, g: String, stock: float) -> float:
	var m: Dictionary = markets[c][g]
	var target: float = maxf(float(m["base"]), 10.0)
	var factor := clampf(pow(target / maxf(stock, 1.0), 0.5), 0.55, 2.0)
	return float(D.GOODS[g]["price"]) * float(D.CITIES[c]["mult"][g]) * factor


func buy_price(c: String, g: String) -> int:
	return int(ceil(_unit_price(c, g, float(markets[c][g]["stock"])) * 1.06))


func sell_price(c: String, g: String) -> int:
	return maxi(1, int(floor(_unit_price(c, g, float(markets[c][g]["stock"]) + 1.0) * 0.94)))


## Стоимость сделки: цена пересчитывается после каждой единицы, так нельзя «выкачать» рынок по одной цене.
func quote(c: String, g: String, qty: int) -> int:
	var s := 0
	var st: float = float(markets[c][g]["stock"])
	if qty > 0:
		for i in qty:
			s += int(ceil(_unit_price(c, g, st) * 1.06))
			st -= 1.0
	elif qty < 0:
		for i in -qty:
			s += maxi(1, int(floor(_unit_price(c, g, st + 1.0) * 0.94)))
			st += 1.0
	return s


## Максимум, сколько можно купить: запас рынка, место в караване, деньги.
func max_buy(who: int, g: String) -> int:
	var c: String = p(who)["city"]
	var m: Dictionary = markets[c][g]
	if not m["avail"]:
		return 0
	var n: int = mini(int(m["stock"]), fit(who, g))
	while n > 0 and quote(c, g, n) > money:
		n -= 1
	return n


func buy(who: int, g: String, qty: int) -> String:
	var pl := p(who)
	var c: String = pl["city"]
	if qty <= 0 or not pl["travel"].is_empty():
		return "Нечего покупать."
	var m: Dictionary = markets[c][g]
	if not m["avail"]:
		return "Здесь пока не продают этот товар."
	if qty > int(m["stock"]):
		return "На рынке осталось только %d." % int(m["stock"])
	if qty > fit(who, g):
		return "Караван не увезёт: не хватает места или сил верблюдов."
	var cost := quote(c, g, qty)
	if cost > money:
		return "В казне не хватает %d монет." % (cost - money)
	money -= cost
	m["stock"] = int(m["stock"]) - qty
	pl["cargo"][g] = int(pl["cargo"][g]) + qty
	_turnover(c, cost)
	remember(c)
	stats["trades"] += 1
	add_log("Игрок %d купил %d × %s в городе %s за %d." % [who, qty, D.GOODS[g]["name"], D.CITIES[c]["name"], cost], who)
	coins.emit(who, -cost)
	Sfx.play("buy")
	changed.emit()
	save_game()
	return ""


func sell(who: int, g: String, qty: int) -> String:
	var pl := p(who)
	var c: String = pl["city"]
	if qty <= 0 or not pl["travel"].is_empty():
		return "Нечего продавать."
	if qty > int(pl["cargo"][g]):
		return "В караване только %d." % int(pl["cargo"][g])
	var gain := quote(c, g, -qty)
	var m: Dictionary = markets[c][g]
	money += gain
	m["stock"] = int(m["stock"]) + qty
	pl["cargo"][g] = int(pl["cargo"][g]) - qty
	stats["trades"] += 1
	stats["profit"] += gain
	_turnover(c, gain)
	remember(c)
	add_log("Игрок %d продал %d × %s в городе %s: +%d в казну." % [who, qty, D.GOODS[g]["name"], D.CITIES[c]["name"], gain], who)
	if not m["avail"]:
		m["imported"] = int(m["imported"]) + qty
		if int(m["imported"]) >= D.IMPORT_TO_UNLOCK:
			m["avail"] = true
			m["base"] = maxi(int(m["base"]), 15)
			var txt := "В городе %s появились торговцы товаром «%s» — его привозят караваны компании." % [D.CITIES[c]["name"], D.GOODS[g]["name"]]
			add_log(txt, 0)
			good_unlocked.emit(c, g)
	coins.emit(who, gain)
	_order_progress(c, g, qty, who)
	Sfx.play("sell")
	changed.emit()
	save_game()
	return ""


# ---------- заказы городов ----------
func _new_order(c: String, idx: int) -> void:
	var pool: Array = D.ORDERS[c]
	var i := wrapi(idx, 0, pool.size())
	var o: Dictionary = pool[i]
	orders[c] = {"idx": i, "need": (o["need"] as Dictionary).duplicate(), "total": (o["need"] as Dictionary).duplicate(),
		"bonus": int(o["bonus"]), "big": bool(o.get("big", false)), "why": String(o["why"]), "by": [0, 0]}


## Продажа в городе засчитывается в его заказ — кто бы из игроков ни привёз товар.
func _order_progress(c: String, g: String, qty: int, who: int) -> void:
	var o: Dictionary = orders.get(c, {})
	if o.is_empty() or not o["need"].has(g) or int(o["need"][g]) <= 0:
		return
	var used := mini(qty, int(o["need"][g]))
	o["need"][g] = int(o["need"][g]) - used
	o["by"][who - 1] = int(o["by"][who - 1]) + used
	for k in o["need"]:
		if int(o["need"][k]) > 0:
			return
	var bonus: int = o["bonus"]
	money += bonus
	stats["orders"] += 1
	var both: bool = int(o["by"][0]) > 0 and int(o["by"][1]) > 0
	add_log("Заказ города %s выполнен%s: премия +%d в казну." % [D.CITIES[c]["name"], " вдвоём" if both else "", bonus], who)
	var done := o.duplicate(true)
	_new_order(c, int(o["idx"]) + 1)
	coins.emit(who, bonus)
	order_done.emit(c, done, who)


## «Лошади 2/6, Шерсть 0/10» — сколько уже привезено.
func order_text(c: String) -> String:
	var o: Dictionary = orders.get(c, {})
	var parts: Array = []
	for g in o.get("total", {}):
		var tot := int(o["total"][g])
		parts.append("%s %d/%d" % [D.GOODS[g]["name"], tot - int(o["need"][g]), tot])
	return ", ".join(parts)


func order_left(c: String, g: String) -> int:
	var o: Dictionary = orders.get(c, {})
	return int(o.get("need", {}).get(g, 0))


# ---------- передача груза ----------
## Компаньоны в одном городе могут передать друг другу груз (если у второго хватит места).
func give(who: int, g: String, qty: int) -> String:
	var a := p(who)
	var other := 3 - who
	var b := p(other)
	if traveling(who) or traveling(other):
		return "Один из караванов в пути."
	if a["city"] != b["city"]:
		return "Передать груз можно, только когда оба в одном городе."
	if qty <= 0 or qty > int(a["cargo"][g]):
		return "Нечего передавать."
	if qty > fit(other, g):
		return "Каравану игрока %d не хватит места или сил верблюдов." % other
	a["cargo"][g] = int(a["cargo"][g]) - qty
	b["cargo"][g] = int(b["cargo"][g]) + qty
	stats["gifts"] += 1
	add_log("Игрок %d передал игроку %d: %d × %s." % [who, other, qty, D.GOODS[g]["name"]], who)
	Sfx.play("buy")
	changed.emit()
	save_game()
	return ""


func _turnover(c: String, coins: int) -> void:
	volume[c] = int(volume[c]) + coins
	var lv := 0
	for t in D.LEVEL_AT:
		if int(volume[c]) >= int(t):
			lv += 1
	if lv > int(levels[c]):
		levels[c] = lv
		# рост базара: запасы ремесленных товаров увеличиваются
		for g in D.GOOD_ORDER:
			var m: Dictionary = markets[c][g]
			if m["avail"]:
				m["base"] = int(round(float(m["base"]) * 1.12))
		add_log("Базар города %s растёт (уровень %d). %s" % [D.CITIES[c]["name"], lv, D.CITIES[c]["grow"]], 0)
		city_grew.emit(c, lv)


## Запомнить цены города (их увидят на карте: «при последнем посещении»).
func remember(c: String) -> void:
	var b := {}
	var sl := {}
	for g in D.GOOD_ORDER:
		b[g] = buy_price(c, g) if markets[c][g]["avail"] and int(markets[c][g]["stock"]) > 0 else -1
		sl[g] = sell_price(c, g)
	known[c] = {"day": day, "buy": b, "sell": sl}


func city_level(c: String) -> int:
	return int(levels.get(c, 0))


# ---------- маршруты ----------
## Кратчайший путь по сети маршрутов (Дейкстра на 5 городах).
func route(a: String, b: String) -> Dictionary:
	var dist := {}
	var prev := {}
	var todo: Array = D.CITY_ORDER.duplicate()
	for c in todo:
		dist[c] = 1e9
	dist[a] = 0.0
	while not todo.is_empty():
		var best: String = todo[0]
		for c in todo:
			if float(dist[c]) < float(dist[best]):
				best = c
		todo.erase(best)
		for r in D.ROUTES:
			var other := ""
			if r[0] == best: other = r[1]
			elif r[1] == best: other = r[0]
			if other == "" or not (other in todo):
				continue
			var nd: float = float(dist[best]) + float(r[2])
			if nd < float(dist[other]):
				dist[other] = nd
				prev[other] = best
	var path: Array = [b]
	while path[0] != a and prev.has(path[0]):
		path.push_front(prev[path[0]])
	var km := int(dist[b])
	var days := maxi(1, int(ceil(km / D.KM_PER_DAY)))
	return {"km": km, "days": days, "path": path}


func travel_cost(who: int, days: int) -> int:
	return days * (4 + 2 * int(p(who)["camels"]))


func risk(km: int) -> float:
	return clampf(0.1 + km / 1500.0, 0.1, 0.45)


func risk_name(km: int) -> String:
	var r := risk(km)
	if r < 0.22: return "низкий"
	if r < 0.32: return "средний"
	return "высокий"


func start_travel(who: int, dest: String) -> String:
	var pl := p(who)
	if not pl["travel"].is_empty():
		return "Караван уже в пути."
	if dest == pl["city"]:
		return "Вы уже здесь."
	var r := route(pl["city"], dest)
	var cost := travel_cost(who, int(r["days"]))
	if cost > money:
		return "На дорогу нужно %d монет, в казне %d." % [cost, money]
	money -= cost
	var ev_at := -1.0
	if rng.randf() < risk(int(r["km"])):
		ev_at = rng.randf_range(0.3, 0.7)
	pl["travel"] = {"from": pl["city"], "to": dest, "days": int(r["days"]), "t": 0.0, "km": int(r["km"]),
		"path": r["path"], "ev_at": ev_at, "ev_done": false, "day0": day}
	stats["trips"] += 1
	add_log("Игрок %d вышел из города %s в %s (%d км, %d дн., %d монет)." % [who, D.CITIES[pl["city"]]["name"], D.CITIES[dest]["name"], r["km"], r["days"], cost], who)
	Sfx.play("depart")
	changed.emit()
	save_game()
	return ""


func traveling(who: int) -> bool:
	return not p(who)["travel"].is_empty()


func _process(delta: float) -> void:
	if finished or players.is_empty():
		return
	var any := false
	for who in [1, 2]:
		var pl := p(who)
		var tr: Dictionary = pl["travel"]
		if tr.is_empty() or not pl["event"].is_empty():
			continue
		any = true
		tr["t"] = float(tr["t"]) + delta / (D.SEC_PER_DAY * float(tr["days"]))
		if float(tr["ev_at"]) > 0.0 and not tr["ev_done"] and float(tr["t"]) >= float(tr["ev_at"]):
			tr["ev_done"] = true
			_fire_event(who)
		elif float(tr["t"]) >= 1.0:
			_arrive(who)
	# общее игровое время идёт, только пока кто-то в пути
	if any:
		_travel_clock += delta
		while _travel_clock >= D.SEC_PER_DAY:
			_travel_clock -= D.SEC_PER_DAY
			_new_day()


func _new_day() -> void:
	day += 1
	for c in D.CITY_ORDER:
		for g in D.GOOD_ORDER:
			var m: Dictionary = markets[c][g]
			if not m["avail"]:
				continue
			var st: float = float(m["stock"])
			var base: float = float(m["base"])
			var step: float = (base - st) * 0.1
			if absf(step) < 1.0 and st != base:
				step = signf(base - st)
			m["stock"] = int(round(st + step))
	changed.emit()


func _arrive(who: int) -> void:
	var pl := p(who)
	var dest: String = pl["travel"]["to"]
	pl["travel"] = {}
	pl["city"] = dest
	remember(dest)
	add_log("Игрок %d прибыл в город %s." % [who, D.CITIES[dest]["name"]], who)
	Sfx.play("arrive")
	arrived.emit(who, dest)
	changed.emit()
	save_game()


# ---------- события ----------
func _fire_event(who: int) -> void:
	var pool: Array = D.EVENTS.duplicate()
	var ev: Dictionary = pool[rng.randi_range(0, pool.size() - 1)].duplicate()
	# если груза нет — события про груз заменяем
	if load_w(who) + load_v(who) == 0 and ev["id"] in ["lame", "river"]:
		ev = D.EVENTS[5].duplicate()
	ev["cost"] = _event_cost(who, ev["id"])
	if ev["id"] == "news":
		ev["text"] = String(ev["text"]) + "\n" + _price_news()
	if ev["id"] == "storm" or ev["id"] == "saddle" or ev["id"] == "toll":
		if ev["id"] == "storm": ev["b"] = "Нанять проводника (%d монет)" % ev["cost"]
		if ev["id"] == "saddle": ev["a"] = "Починить на месте (%d монет)" % ev["cost"]
		if ev["id"] == "toll": ev["a"] = "Заплатить пошлину (%d монет)" % ev["cost"]
	p(who)["event"] = ev
	stats["events"] += 1
	Sfx.play("event")
	travel_event.emit(who, ev)


## Расход по событию: умеренный — не больше 8% казны и не больше 60 монет.
func _event_cost(who: int, id: String) -> int:
	var base := 20
	match id:
		"storm": base = 35
		"saddle": base = 20
		"toll": base = maxi(10, int(cargo_value(who) * 0.04))
	return clampi(mini(base, int(money * 0.08)), 5, 60)


func _price_news() -> String:
	var best_g := ""
	var best_c := ""
	var best := 0.0
	for c in D.CITY_ORDER:
		for g in D.GOOD_ORDER:
			var r := float(sell_price(c, g)) / float(D.GOODS[g]["price"])
			if r > best:
				best = r; best_g = g; best_c = c
	return "«В городе %s сейчас дорого берут: %s — около %d за единицу»." % [D.CITIES[best_c]["name"], D.GOODS[best_g]["name"], sell_price(best_c, best_g)]


## Игрок выбрал вариант события (0 — первый, 1 — второй).
func resolve_event(who: int, choice: int) -> String:
	var pl := p(who)
	var ev: Dictionary = pl["event"]
	if ev.is_empty():
		return ""
	var tr: Dictionary = pl["travel"]
	var out := ""
	var cost: int = int(ev.get("cost", 0))
	match String(ev["id"]):
		"storm":
			if choice == 0: out = _delay(tr, 2)
			else: out = _pay(cost, "проводнику")
		"saddle":
			if choice == 0: out = _pay(cost, "за починку")
			else: out = _delay(tr, 1)
		"lame":
			if choice == 0: out = _delay(tr, 1)
			else: out = _lose_cargo(who, 0.15)
		"river":
			if choice == 0: out = _delay(tr, 1)
			else: out = _lose_cargo(who, 0.1)
		"toll":
			if choice == 0: out = _pay(cost, "пошлины")
			else: out = _delay(tr, 2)
		"well":
			out = _delay(tr, -1)
		_:
			out = "Караван продолжает путь."
	add_log("Игрок %d в пути: %s. %s" % [who, ev["title"], out], who)
	pl["event"] = {}
	changed.emit()
	return out


func _pay(cost: int, what: String) -> String:
	var c := mini(cost, money)
	money -= c
	return "Заплачено %d монет %s." % [c, what]


func _delay(tr: Dictionary, extra: int) -> String:
	if tr.is_empty():
		return ""
	var days: int = int(tr["days"])
	var nd := maxi(1, days + extra)
	# сохраняем пройденную долю пути в днях
	var done: float = float(tr["t"]) * days
	tr["days"] = nd
	tr["t"] = clampf(done / float(nd), 0.0, 0.99)
	if extra > 0:
		return "Путь длиннее на %d дн." % extra
	return "Путь короче на %d дн." % -extra


## Потеря части груза: одного товара, не больше доли frac и не больше 5 единиц.
func _lose_cargo(who: int, frac: float) -> String:
	var pl := p(who)
	var best := ""
	for g in D.GOOD_ORDER:
		if int(pl["cargo"][g]) > 0 and (best == "" or int(pl["cargo"][g]) * int(D.GOODS[g]["w"]) > int(pl["cargo"][best]) * int(D.GOODS[best]["w"])):
			best = g
	if best == "":
		return "Груза нет — ничего не потеряно."
	var n := clampi(int(ceil(int(pl["cargo"][best]) * frac)), 1, 5)
	pl["cargo"][best] = int(pl["cargo"][best]) - n
	return "Потеряно: %d × %s." % [n, D.GOODS[best]["name"]]


# ---------- цель ----------
func can_buy_tandyr() -> bool:
	return money >= goal and not finished


func buy_tandyr(who: int) -> String:
	if finished:
		return ""
	if money < goal:
		return "Не хватает %d монет." % (goal - money)
	money -= goal
	finished = true
	add_log("Игрок %d от имени компании купил АЛТЫН ТАНДЫР!" % who, who)
	Sfx.play("tandyr")
	changed.emit()
	save_game()
	won.emit()
	return ""


# ---------- журнал ----------
func add_log(text: String, who: int) -> void:
	log_lines.push_front({"t": text, "who": who, "day": day})
	if log_lines.size() > 40:
		log_lines.resize(40)
	logged.emit(text, who)


# ---------- сохранение ----------
func save_game() -> void:
	var data := {"v": 1, "money": money, "goal": goal, "day": day, "markets": markets, "volume": volume,
		"levels": levels, "known": known, "log": log_lines, "seen": seen_goods, "visited": visited, "stats": stats,
		"finished": finished, "orders": orders, "players": []}
	for pl in players:
		var c: Dictionary = pl.duplicate(true)
		c["pos"] = [pl["pos"].x, pl["pos"].y]
		c["event"] = {}
		data["players"].append(c)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func has_save() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f else null
	return d is Dictionary and not bool(d.get("finished", false))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary) or not d.has("players"):
		return false
	money = int(d["money"]); goal = int(d["goal"]); day = int(d["day"])
	markets = {}
	for c in D.CITY_ORDER:
		markets[c] = {}
		for g in D.GOOD_ORDER:
			var m: Dictionary = d["markets"][c][g]
			markets[c][g] = {"stock": maxi(0, int(m["stock"])), "base": int(m["base"]), "avail": bool(m["avail"]), "imported": int(m["imported"])}
		volume[c] = int(d["volume"].get(c, 0))
		levels[c] = int(d["levels"].get(c, 0))
	log_lines = d.get("log", [])
	known = d.get("known", {})
	for c in known:
		known[c]["day"] = int(known[c].get("day", 1))
	seen_goods = d.get("seen", {})
	visited = d.get("visited", {})
	stats = d.get("stats", stats)
	for k in ["trades", "profit", "trips", "events", "orders", "gifts"]:
		stats[k] = int(stats.get(k, 0))
	orders = {}
	var od: Dictionary = d.get("orders", {})
	for c in D.CITY_ORDER:
		if od.has(c) and od[c] is Dictionary and od[c].has("need"):
			_new_order(c, int(od[c].get("idx", 0)))
			for g in orders[c]["need"]:
				orders[c]["need"][g] = clampi(int(od[c]["need"].get(g, 0)), 0, int(orders[c]["total"][g]))
			var by = od[c].get("by", [0, 0])
			orders[c]["by"] = [int(by[0]), int(by[1])]
		else:
			_new_order(c, 0)
	finished = bool(d.get("finished", false))
	players = []
	for pd in d["players"]:
		var pl := _new_player(int(pd["n"]), String(pd["city"]))
		pl["camels"] = clampi(int(pd["camels"]), 1, D.MAX_CAMELS)
		for g in D.GOOD_ORDER:
			pl["cargo"][g] = maxi(0, int(pd["cargo"].get(g, 0)))
		var tr: Dictionary = pd.get("travel", {})
		if not tr.is_empty():
			tr["days"] = int(tr["days"]); tr["t"] = float(tr["t"]); tr["km"] = int(tr["km"])
			tr["ev_at"] = float(tr["ev_at"]); tr["day0"] = int(tr.get("day0", day))
		pl["travel"] = tr
		var ps = pd.get("pos", [0, 0])
		pl["pos"] = Vector2(float(ps[0]), float(ps[1]))
		players.append(pl)
	changed.emit()
	return true
