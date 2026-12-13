extends Node
## Модель мира (автозагрузка Game). Два независимых купца в одном мире:
## у каждого свои деньги, груз, дневник цен, улучшения каравана, прочность и свой Алтын тандыр.
## Общие — рынки, цены городов, рост базаров и настоящие рыночные события (правдивые слухи).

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
signal order_done(city: String, order: Dictionary, who: int)
signal coins(who: int, amount: int)
signal rumor_heard(who: int, rumor: Dictionary, source: String)
signal offer_changed(by: int)          # предложение обмена создано/изменено/подтверждено
signal offer_closed(text: String)      # обмен совершён или отменён
signal tandyr_bought(who: int)

var goal := 3000
var day := 1
var markets := {}        # city -> good -> {stock, base, avail, imported}
var volume := {}         # city -> оборот в монетах
var levels := {}         # city -> стадия 0..2
var log_lines: Array = []
var seen_goods := {}     # "who:good" — справка о товаре уже показана
var visited := {}        # "who:city" — справка о городе уже показана
var players: Array = []
var stats := {"trades": 0, "profit": 0, "trips": 0, "events": 0, "orders": 0, "swaps": 0, "raids": 0, "haggles": 0}
var orders := {}
var finished := false
var running := false     # идёт партия (в меню слухи не рождаются)
var clock := 0.0         # игровое время в секундах (идёт, пока партия не на паузе)
var rumors: Array = []   # все слухи: {uid, id, city, title, text, goods, truth, t0, t1, born}
var next_rumor := 0.0
var offer := {}          # предложение обмена между игроками
var rng := RandomNumberGenerator.new()
var _travel_clock := 0.0
var _uid := 0


func _enter_tree() -> void:
	_setup_keys()


func _ready() -> void:
	rng.randomize()
	new_game("short")


## Управление: физические клавиши — работает и при русской раскладке.
func _setup_keys() -> void:
	var keys := {
		"p1_up": [KEY_W], "p1_down": [KEY_S], "p1_left": [KEY_A], "p1_right": [KEY_D],
		"p1_use": [KEY_E, KEY_SPACE], "p1_bag": [KEY_TAB], "p1_map": [KEY_M], "p1_diary": [KEY_Q], "p1_swap": [KEY_R],
		"p2_up": [KEY_UP], "p2_down": [KEY_DOWN], "p2_left": [KEY_LEFT], "p2_right": [KEY_RIGHT],
		"p2_use": [KEY_ENTER, KEY_KP_ENTER], "p2_bag": [-KEY_SHIFT], "p2_map": [KEY_P], "p2_diary": [KEY_O], "p2_swap": [KEY_L],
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
	goal = int(D.GOALS.get(mode, 3000))
	day = 1
	markets.clear(); volume.clear(); levels.clear(); log_lines.clear(); seen_goods.clear(); visited.clear()
	stats = {"trades": 0, "profit": 0, "trips": 0, "events": 0, "orders": 0, "swaps": 0, "raids": 0, "haggles": 0}
	finished = false
	orders.clear()
	rumors.clear()
	offer = {}
	clock = 0.0
	next_rumor = rng.randf_range(D.RUMOR_FIRST[0], D.RUMOR_FIRST[1])
	for c in D.CITY_ORDER:
		var cd: Dictionary = D.CITIES[c]
		markets[c] = {}
		for g in D.GOOD_ORDER:
			var absent: bool = g in cd["absent"]
			var base: int = int(cd["stock"][g])
			markets[c][g] = {"stock": 0 if absent else base, "base": maxi(base, 10), "avail": not absent, "imported": 0}
		volume[c] = 0
		levels[c] = 0
		_new_order(c, 0)
	players = [_new_player(1, "taraz"), _new_player(2, "otrar")]
	remember_all()
	add_log("Два купца вышли на Шёлковый путь. У каждого %d монет. Цель — свой Алтын тандыр за %d." % [D.START_MONEY, goal], 0)
	changed.emit()


func _new_player(n: int, city: String) -> Dictionary:
	var cargo := {}
	for g in D.GOOD_ORDER:
		cargo[g] = 0
	return {"n": n, "city": city, "money": D.START_MONEY, "camels": D.START_CAMELS, "cargo": cargo,
		"armor": 0, "bags": 0, "hp": D.ARMOR_HP[0], "tandyr": false,
		"diary": {}, "heard": [], "visit": 1, "haggled": {}, "counter": {}, "told": 0,
		"travel": {}, "pos": Vector2.ZERO, "event": {}}


func p(who: int) -> Dictionary:
	return players[who - 1]


func cash(who: int) -> int:
	return int(p(who)["money"])


func _add_money(who: int, amount: int) -> void:
	p(who)["money"] = maxi(0, cash(who) + amount)


# ---------- караван ----------
## Вместимость торговых сумов: 10 / 15 / 20 единиц и +5 за каждого верблюда сверх двух.
func cap(who: int) -> int:
	var pl := p(who)
	return int(D.BAGS_CAP[int(pl["bags"])]) + D.CAMEL_CAP * (int(pl["camels"]) - D.START_CAMELS)


func used(who: int) -> int:
	var s := 0
	for g in D.GOOD_ORDER:
		s += int(p(who)["cargo"][g]) * int(D.GOODS[g]["u"])
	return s


func cargo_count(who: int) -> int:
	var s := 0
	for g in D.GOOD_ORDER:
		s += int(p(who)["cargo"][g])
	return s


func cargo_value(who: int) -> int:
	var s := 0
	for g in D.GOOD_ORDER:
		s += int(p(who)["cargo"][g]) * int(D.GOODS[g]["price"])
	return s


## Сколько штук товара ещё влезет в сумы.
func fit(who: int, g: String) -> int:
	return maxi(0, int((cap(who) - used(who)) / int(D.GOODS[g]["u"])))


func max_hp(who: int) -> int:
	return int(D.ARMOR_HP[int(p(who)["armor"])])


func camel_price() -> int:
	return D.CAMEL_PRICE


func buy_camel(who: int) -> String:
	var pl := p(who)
	if traveling(who):
		return "Караван в пути."
	if int(pl["camels"]) >= D.MAX_CAMELS:
		return "Больше верблюдов не прокормить (максимум %d)." % D.MAX_CAMELS
	if cash(who) < D.CAMEL_PRICE:
		return "Не хватает %d монет." % (D.CAMEL_PRICE - cash(who))
	_add_money(who, -D.CAMEL_PRICE)
	pl["camels"] = int(pl["camels"]) + 1
	add_log("Игрок %d купил верблюда за %d. Вместимость сумов: %d." % [who, D.CAMEL_PRICE, cap(who)], who)
	coins.emit(who, -D.CAMEL_PRICE)
	Sfx.play("camel")
	_done()
	return ""


## Цена следующего уровня улучшения или -1, если уже максимум. kind: "armor" / "bags".
func upgrade_cost(who: int, kind: String) -> int:
	var lv := int(p(who)[kind])
	var costs: Array = D.ARMOR_COST if kind == "armor" else D.BAGS_COST
	return int(costs[lv]) if lv < costs.size() else -1


func buy_upgrade(who: int, kind: String) -> String:
	var pl := p(who)
	if traveling(who):
		return "Караван в пути."
	var cost := upgrade_cost(who, kind)
	if cost < 0:
		return "Это улучшение уже на максимуме."
	if cash(who) < cost:
		return "Не хватает %d монет." % (cost - cash(who))
	_add_money(who, -cost)
	pl[kind] = int(pl[kind]) + 1
	if kind == "armor":
		pl["hp"] = max_hp(who)
		add_log("Игрок %d укрепил караван: выдержит %d попаданий." % [who, max_hp(who)], who)
	else:
		add_log("Игрок %d купил большие торговые сумы: вместимость %d." % [who, cap(who)], who)
	coins.emit(who, -cost)
	Sfx.play("camel")
	_done()
	return ""


# ---------- цены ----------
## Множитель настоящего события (правдивого слуха) для товара в городе. Ложные слухи не действуют.
## Событие плавно входит в силу за 15 с и после окончания 60 с возвращается к норме.
func event_mult(c: String, g: String) -> float:
	var m := 1.0
	for r in rumors:
		if not r["truth"] or String(r["city"]) != c or not r["goods"].has(g):
			continue
		var k: float = float(r["goods"][g])
		var t0: float = float(r["t0"])
		var t1: float = float(r["t1"])
		var w := 0.0
		if clock >= t0 and clock < t1:
			w = clampf((clock - t0) / 15.0, 0.0, 1.0)
		elif clock >= t1:
			w = clampf(1.0 - (clock - t1) / 60.0, 0.0, 1.0)
		m *= lerpf(1.0, k, w)
	return m


func _unit_price(c: String, g: String, stock: float) -> float:
	var m: Dictionary = markets[c][g]
	var target: float = maxf(float(m["base"]), 10.0)
	var factor := clampf(pow(target / maxf(stock, 1.0), 0.5), 0.55, 2.0)
	return float(D.GOODS[g]["price"]) * float(D.CITIES[c]["mult"][g]) * factor * event_mult(c, g)


func buy_price(c: String, g: String) -> int:
	return int(ceil(_unit_price(c, g, float(markets[c][g]["stock"])) * 1.06))


func sell_price(c: String, g: String) -> int:
	return maxi(1, int(floor(_unit_price(c, g, float(markets[c][g]["stock"]) + 1.0) * 0.94)))


## Стоимость сделки: цена пересчитывается после каждой штуки (рынок насыщается).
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


## Максимум, сколько можно купить: запас рынка, место в сумах, деньги.
func max_buy(who: int, g: String) -> int:
	var c: String = p(who)["city"]
	var m: Dictionary = markets[c][g]
	if not m["avail"]:
		return 0
	var n: int = mini(int(m["stock"]), fit(who, g))
	while n > 0 and quote(c, g, n) > cash(who):
		n -= 1
	return n


## total ≥ 0 — цена, о которой договорились при торге (иначе — рыночная).
func buy(who: int, g: String, qty: int, total := -1) -> String:
	var pl := p(who)
	var c: String = pl["city"]
	if qty <= 0 or traveling(who):
		return "Нечего покупать."
	var m: Dictionary = markets[c][g]
	if not m["avail"]:
		return "Здесь пока не продают этот товар."
	if qty > int(m["stock"]):
		return "На рынке осталось только %d." % int(m["stock"])
	if qty > fit(who, g):
		return "Не влезет в сумы: свободно %d ед., нужно %d." % [cap(who) - used(who), qty * int(D.GOODS[g]["u"])]
	var cost := quote(c, g, qty) if total < 0 else total
	if cost > cash(who):
		return "Не хватает %d монет." % (cost - cash(who))
	_add_money(who, -cost)
	m["stock"] = int(m["stock"]) - qty
	pl["cargo"][g] = int(pl["cargo"][g]) + qty
	_turnover(c, cost)
	stats["trades"] += 1
	add_log("Игрок %d купил %d × %s в городе %s за %d." % [who, qty, D.GOODS[g]["name"], D.CITIES[c]["name"], cost], who)
	coins.emit(who, -cost)
	Sfx.play("buy")
	_done()
	return ""


func sell(who: int, g: String, qty: int, total := -1) -> String:
	var pl := p(who)
	var c: String = pl["city"]
	if qty <= 0 or traveling(who):
		return "Нечего продавать."
	if qty > int(pl["cargo"][g]):
		return "В караване только %d." % int(pl["cargo"][g])
	var gain := quote(c, g, -qty) if total < 0 else total
	var m: Dictionary = markets[c][g]
	_add_money(who, gain)
	m["stock"] = int(m["stock"]) + qty
	pl["cargo"][g] = int(pl["cargo"][g]) - qty
	stats["trades"] += 1
	stats["profit"] += gain
	_turnover(c, gain)
	add_log("Игрок %d продал %d × %s в городе %s: +%d." % [who, qty, D.GOODS[g]["name"], D.CITIES[c]["name"], gain], who)
	if not m["avail"]:
		m["imported"] = int(m["imported"]) + qty
		if int(m["imported"]) >= D.IMPORT_TO_UNLOCK:
			m["avail"] = true
			m["base"] = maxi(int(m["base"]), 15)
			add_log("В городе %s появились торговцы товаром «%s» — его привозят караваны." % [D.CITIES[c]["name"], D.GOODS[g]["name"]], 0)
			good_unlocked.emit(c, g)
	coins.emit(who, gain)
	_order_progress(c, g, qty, who)
	Sfx.play("sell")
	_done()
	return ""


# ---------- торг ----------
## Можно ли ещё торговаться за этот товар (одна попытка на товар и сторону сделки за визит в город).
func can_haggle(who: int, g: String, side: String) -> bool:
	var pl := p(who)
	return not traveling(who) and not pl["haggled"].has(_hkey(who, g, side))


func _hkey(who: int, g: String, side: String) -> String:
	var pl := p(who)
	return "%s:%s:%s:%d" % [pl["city"], g, side, int(pl["visit"])]


## Игрок предлагает свою цену за всю сделку (qty > 0 — покупка, < 0 — продажа).
## Торговец принимает, называет встречную цену или отказывает. Попытка одна — даже если открыть окно заново.
## Возвращает {res: accept/counter/refuse/error, price, text}.
func haggle(who: int, g: String, qty: int, offer_total: int) -> Dictionary:
	var pl := p(who)
	if qty == 0 or traveling(who):
		return {"res": "error", "price": 0, "text": "Сначала выберите количество."}
	var side := "buy" if qty > 0 else "sell"
	if not can_haggle(who, g, side):
		return {"res": "error", "price": 0, "text": "Вы уже торговались за этот товар. Торговец больше не уступит."}
	var c: String = pl["city"]
	if qty > 0 and (qty > int(markets[c][g]["stock"]) or qty > fit(who, g) or not markets[c][g]["avail"]):
		return {"res": "error", "price": 0, "text": "Такую сделку нельзя провести."}
	if qty < 0 and -qty > int(pl["cargo"][g]):
		return {"res": "error", "price": 0, "text": "Столько товара у вас нет."}
	pl["haggled"][_hkey(who, g, side)] = true
	pl["counter"] = {}
	stats["haggles"] += 1
	var market := quote(c, g, qty)
	var give := rng.randf_range(0.05, 0.14)   # сколько этот торговец готов уступить
	var out := {}
	if qty > 0:
		var floor_p := int(ceil(market * (1.0 - give)))
		if offer_total >= floor_p:
			out = {"res": "accept", "price": offer_total}
		elif offer_total >= int(market * 0.75):
			out = {"res": "counter", "price": int(ceil((floor_p + market) / 2.0))}
		else:
			out = {"res": "refuse", "price": market}
	else:
		var ceil_p := int(floor(market * (1.0 + give)))
		if offer_total <= ceil_p:
			out = {"res": "accept", "price": offer_total}
		elif offer_total <= int(market * 1.25):
			out = {"res": "counter", "price": int(floor((ceil_p + market) / 2.0))}
		else:
			out = {"res": "refuse", "price": market}
	if out["res"] == "accept":
		var err := buy(who, g, qty, int(out["price"])) if qty > 0 else sell(who, g, -qty, int(out["price"]))
		if err != "":
			return {"res": "error", "price": 0, "text": err}
	elif out["res"] == "counter":
		pl["counter"] = {"g": g, "qty": qty, "price": int(out["price"]), "key": _hkey(who, g, side)}
	return out


## Согласиться на встречную цену торговца (один раз).
func accept_counter(who: int) -> String:
	var pl := p(who)
	var co: Dictionary = pl["counter"]
	if co.is_empty():
		return "Встречной цены нет."
	pl["counter"] = {}
	var q: int = int(co["qty"])
	return buy(who, co["g"], q, int(co["price"])) if q > 0 else sell(who, co["g"], -q, int(co["price"]))


func drop_counter(who: int) -> void:
	p(who)["counter"] = {}


# ---------- заказы городов ----------
func _new_order(c: String, idx: int) -> void:
	var pool: Array = D.ORDERS[c]
	var i := wrapi(idx, 0, pool.size())
	var o: Dictionary = pool[i]
	orders[c] = {"idx": i, "need": (o["need"] as Dictionary).duplicate(), "total": (o["need"] as Dictionary).duplicate(),
		"bonus": int(o["bonus"]), "big": bool(o.get("big", false)), "why": String(o["why"]), "by": [0, 0]}


## Продажа засчитывается в заказ города — кто бы из игроков ни привёз товар.
## Премия делится по вкладу: кто сколько штук привёз.
func _order_progress(c: String, g: String, qty: int, who: int) -> void:
	var o: Dictionary = orders.get(c, {})
	if o.is_empty() or not o["need"].has(g) or int(o["need"][g]) <= 0:
		return
	var used_n := mini(qty, int(o["need"][g]))
	o["need"][g] = int(o["need"][g]) - used_n
	o["by"][who - 1] = int(o["by"][who - 1]) + used_n
	for k in o["need"]:
		if int(o["need"][k]) > 0:
			return
	var bonus: int = o["bonus"]
	var tot := maxi(1, int(o["by"][0]) + int(o["by"][1]))
	var share1 := int(round(bonus * float(o["by"][0]) / tot))
	var shares := [share1, bonus - share1]
	for n in [1, 2]:
		if shares[n - 1] > 0:
			_add_money(n, shares[n - 1])
			coins.emit(n, shares[n - 1])
	stats["orders"] += 1
	var both: bool = int(o["by"][0]) > 0 and int(o["by"][1]) > 0
	add_log("Заказ города %s выполнен%s: премия %d." % [D.CITIES[c]["name"], " вдвоём (%d + %d)" % shares if both else "", bonus], who)
	var done := o.duplicate(true)
	done["shares"] = shares
	_new_order(c, int(o["idx"]) + 1)
	order_done.emit(c, done, who)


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


# ---------- обмен между игроками ----------
## Предложение: что отдаёт каждый игрок (товары и монеты). Игроки могут быть в разных городах.
## Любое изменение сбрасывает оба согласия и меняет версию: подтвердить устаревшее нельзя.
func offer_open(who: int) -> void:
	if offer.is_empty():
		var empty1 := {}
		var empty2 := {}
		for g in D.GOOD_ORDER:
			empty1[g] = 0
			empty2[g] = 0
		_uid += 1
		offer = {"id": _uid, "from": who, "items": [empty1, empty2], "money": [0, 0], "ok": [false, false], "ver": 1}


func offer_active() -> bool:
	return not offer.is_empty()


func offer_empty() -> bool:
	if offer.is_empty():
		return true
	for i in 2:
		if int(offer["money"][i]) > 0:
			return false
		for g in D.GOOD_ORDER:
			if int(offer["items"][i][g]) > 0:
				return false
	return true


## who меняет то, что отдаёт сторона side (1 или 2): товар g (или "money") на delta.
## Нельзя предложить больше, чем у этой стороны есть сейчас.
func offer_edit(who: int, side: int, g: String, delta: int) -> String:
	offer_open(who)
	var i := side - 1
	if g == "money":
		var nm := clampi(int(offer["money"][i]) + delta, 0, cash(side))
		if nm == int(offer["money"][i]):
			return "Больше монет у игрока %d нет." % side if delta > 0 else ""
		offer["money"][i] = nm
	else:
		var nq := clampi(int(offer["items"][i][g]) + delta, 0, int(p(side)["cargo"][g]))
		if nq == int(offer["items"][i][g]):
			return "Больше этого товара у игрока %d нет." % side if delta > 0 else ""
		offer["items"][i][g] = nq
	offer["ver"] = int(offer["ver"]) + 1
	offer["ok"] = [false, false]
	offer_changed.emit(who)
	return ""


## Проверка: у обоих хватает того, что они отдают, и полученное влезет в сумы.
func offer_check() -> String:
	if offer.is_empty():
		return "Предложения нет."
	if offer_empty():
		return "Предложение пустое."
	for n in [1, 2]:
		var i: int = n - 1
		if int(offer["money"][i]) > cash(n):
			return "У игрока %d уже нет %d монет." % [n, offer["money"][i]]
		var space := cap(n) - used(n)
		for g in D.GOOD_ORDER:
			var give_n: int = int(offer["items"][i][g])
			var get_n: int = int(offer["items"][1 - i][g])
			if give_n > int(p(n)["cargo"][g]):
				return "У игрока %d уже нет %d × %s." % [n, give_n, D.GOODS[g]["name"]]
			space += (give_n - get_n) * int(D.GOODS[g]["u"])
		if space < 0:
			return "Игроку %d не хватит места в сумах (%d ед.)." % [n, -space]
	return ""


## Согласие игрока на версию ver. Когда согласны оба — обмен целиком или отмена целиком.
func offer_confirm(who: int, ver: int) -> String:
	if offer.is_empty():
		return "Предложения уже нет."
	if ver != int(offer["ver"]):
		return "Предложение изменилось — посмотрите его ещё раз."
	var err := offer_check()
	if err != "":
		return err
	offer["ok"][who - 1] = true
	if not (offer["ok"][0] and offer["ok"][1]):
		offer_changed.emit(who)
		return ""
	# обмен: обе стороны одновременно
	var a: Dictionary = offer["items"][0]
	var b: Dictionary = offer["items"][1]
	var ma: int = int(offer["money"][0])
	var mb: int = int(offer["money"][1])
	for g in D.GOOD_ORDER:
		p(1)["cargo"][g] = int(p(1)["cargo"][g]) - int(a[g]) + int(b[g])
		p(2)["cargo"][g] = int(p(2)["cargo"][g]) - int(b[g]) + int(a[g])
	p(1)["money"] = cash(1) - ma + mb
	p(2)["money"] = cash(2) - mb + ma
	var txt := "Обмен совершён: игрок 1 отдал %s, игрок 2 отдал %s." % [_offer_side_text(0), _offer_side_text(1)]
	offer = {}
	stats["swaps"] += 1
	add_log(txt, 0)
	Sfx.play("sell")
	offer_closed.emit(txt)
	_done()
	return ""


func offer_cancel(who: int) -> void:
	if offer.is_empty():
		return
	offer = {}
	var txt := "Игрок %d отменил предложение обмена." % who if who > 0 else "Предложение обмена отменено."
	offer_closed.emit(txt)
	changed.emit()


func _offer_side_text(i: int) -> String:
	var parts: Array = []
	for g in D.GOOD_ORDER:
		if int(offer["items"][i][g]) > 0:
			parts.append("%d × %s" % [offer["items"][i][g], D.GOODS[g]["name"]])
	if int(offer["money"][i]) > 0:
		parts.append("%d монет" % offer["money"][i])
	return ", ".join(parts) if not parts.is_empty() else "ничего"


func offer_side_text(side: int) -> String:
	return "ничего" if offer.is_empty() else _offer_side_text(side - 1)


# ---------- дневник цен ----------
## Игрок записывает цены только того города, где он сейчас стоит.
func note(who: int, c: String) -> void:
	var b := {}
	var sl := {}
	for g in D.GOOD_ORDER:
		b[g] = buy_price(c, g) if markets[c][g]["avail"] and int(markets[c][g]["stock"]) > 0 else -1
		sl[g] = sell_price(c, g)
	p(who)["diary"][c] = {"day": day, "buy": b, "sell": sl}


func remember_all() -> void:
	for n in [1, 2]:
		if not traveling(n):
			note(n, p(n)["city"])


func diary(who: int) -> Dictionary:
	return p(who)["diary"]


func _done() -> void:
	remember_all()
	changed.emit()
	save_game()


func _turnover(c: String, amount: int) -> void:
	volume[c] = int(volume[c]) + amount
	var lv := 0
	for t in D.LEVEL_AT:
		if int(volume[c]) >= int(t):
			lv += 1
	if lv > int(levels[c]):
		levels[c] = lv
		# рост базара: запасы товаров увеличиваются
		for g in D.GOOD_ORDER:
			var m: Dictionary = markets[c][g]
			if m["avail"]:
				m["base"] = int(round(float(m["base"]) * 1.15))
		add_log("Торговля растёт — %s процветает! Город стал «%s». %s" % [D.CITIES[c]["name"], String(D.STAGES[lv]).to_lower(), D.CITIES[c]["grow"]], 0)
		city_grew.emit(c, lv)


func city_level(c: String) -> int:
	return int(levels.get(c, 0))


# ---------- слухи ----------
func _spawn_rumor() -> Dictionary:
	var recent: Array = []
	for r in rumors.slice(maxi(0, rumors.size() - 4)):
		recent.append(r["id"])
	var pool: Array = []
	for t in D.RUMORS:
		if t["id"] in recent:
			continue
		var busy := false
		for r in rumors:
			if r["city"] == t["city"] and clock < float(r["t1"]) + 60.0 and r["truth"]:
				busy = true
		if not busy:
			pool.append(t)
	if pool.is_empty():
		pool = D.RUMORS.duplicate()
	var tpl: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
	_uid += 1
	var truth := rng.randf() < D.RUMOR_TRUTH       # решается один раз — при рождении слуха
	var t0 := clock + 10.0
	var r := {"uid": _uid, "id": tpl["id"], "city": tpl["city"], "title": tpl["title"], "text": tpl["text"],
		"goods": (tpl["goods"] as Dictionary).duplicate(), "truth": truth, "t0": t0, "t1": t0 + float(tpl["dur"]), "born": clock, "day": day}
	rumors.append(r)
	if rumors.size() > 16:
		rumors.pop_front()
	return r


## Свежие слухи, которых игрок ещё не слышал.
func unheard(who: int) -> Array:
	var out: Array = []
	for r in rumors:
		if clock - float(r["born"]) < D.RUMOR_FRESH and not (int(r["uid"]) in p(who)["heard"]):
			out.append(r)
	return out


## Игрок узнаёт слух из источника (чайхана, купец, встречный караван). Возвращает слух или {}.
func hear(who: int, source: String, only_city := "", only_goods: Array = []) -> Dictionary:
	for r in unheard(who):
		if only_city != "" and r["city"] != only_city:
			continue
		if not only_goods.is_empty():
			var hit := false
			for g in r["goods"]:
				if g in only_goods:
					hit = true
			if not hit:
				continue
		p(who)["heard"].append(int(r["uid"]))
		var info: Dictionary = r.duplicate()
		info["source"] = source
		info["heard_day"] = day
		rumor_heard.emit(who, info, source)
		return r
	return {}


func heard_list(who: int) -> Array:
	var out: Array = []
	for r in rumors:
		if int(r["uid"]) in p(who)["heard"]:
			out.append(r)
	out.reverse()
	return out


# ---------- маршруты ----------
## Кратчайший путь по сети маршрутов (Дейкстра).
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
	if traveling(who):
		return "Караван уже в пути."
	if dest == pl["city"]:
		return "Вы уже здесь."
	var r := route(pl["city"], dest)
	var cost := travel_cost(who, int(r["days"]))
	if cost > cash(who):
		return "На дорогу нужно %d монет, у вас %d." % [cost, cash(who)]
	_add_money(who, -cost)
	pl["counter"] = {}
	var ev_at := -1.0
	if rng.randf() < risk(int(r["km"])):
		ev_at = rng.randf_range(0.3, 0.7)
	pl["travel"] = {"from": pl["city"], "to": dest, "days": int(r["days"]), "t": 0.0, "km": int(r["km"]),
		"path": r["path"], "ev_at": ev_at, "ev_done": false, "day0": day,
		"meet_at": rng.randf_range(0.15, 0.85), "met": false}
	stats["trips"] += 1
	add_log("Игрок %d вышел из города %s в %s (%d км, %d дн., %d монет)." % [who, D.CITIES[pl["city"]]["name"], D.CITIES[dest]["name"], r["km"], r["days"], cost], who)
	Sfx.play("depart")
	changed.emit()
	save_game()
	return ""


func traveling(who: int) -> bool:
	return not p(who)["travel"].is_empty()


func raiding(who: int) -> bool:
	return String(p(who)["event"].get("id", "")) == "raid"


func _process(delta: float) -> void:
	if finished or players.is_empty():
		return
	if running:
		tick_clock(delta)
	var any := false
	for who in [1, 2]:
		var pl := p(who)
		var tr: Dictionary = pl["travel"]
		if tr.is_empty() or not pl["event"].is_empty():
			continue
		any = true
		tr["t"] = float(tr["t"]) + delta / (D.SEC_PER_DAY * float(tr["days"]))
		# встречный караван рассказывает слух
		if not tr.get("met", true) and float(tr["t"]) >= float(tr.get("meet_at", 2.0)):
			tr["met"] = true
			if rng.randf() < 0.7:
				hear(who, "встречный караван")
		if float(tr["ev_at"]) > 0.0 and not tr["ev_done"] and float(tr["t"]) >= float(tr["ev_at"]):
			tr["ev_done"] = true
			_fire_event(who)
		elif float(tr["t"]) >= 1.0:
			_arrive(who)
	# игровые дни идут, только пока кто-то в пути
	if any:
		_travel_clock += delta
		while _travel_clock >= D.SEC_PER_DAY:
			_travel_clock -= D.SEC_PER_DAY
			_new_day()


## Игровые часы: рождают слухи и двигают события. Цены в городах, где стоят игроки, сразу попадают в их дневник.
func tick_clock(delta: float) -> void:
	var before := clock
	clock += delta
	if clock >= next_rumor:
		_spawn_rumor()
		next_rumor = clock + rng.randf_range(D.RUMOR_EVERY[0], D.RUMOR_EVERY[1])
	# события начинаются и заканчиваются — дневники тех, кто в этом городе, обновляются
	if int(before / 5.0) != int(clock / 5.0):
		var active := false
		for r in rumors:
			if r["truth"] and clock > float(r["t0"]) and clock < float(r["t1"]) + 60.0:
				active = true
		if active:
			remember_all()
			changed.emit()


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
	remember_all()
	changed.emit()


func _arrive(who: int) -> void:
	var pl := p(who)
	var dest: String = pl["travel"]["to"]
	pl["travel"] = {}
	pl["city"] = dest
	pl["visit"] = int(pl["visit"]) + 1
	pl["haggled"] = {}
	pl["hp"] = max_hp(who)      # в караван-сарае чинят сбрую и перевязывают раны
	note(who, dest)
	add_log("Игрок %d прибыл в город %s." % [who, D.CITIES[dest]["name"]], who)
	Sfx.play("arrive")
	arrived.emit(who, dest)
	changed.emit()
	save_game()


# ---------- события в пути ----------
func _fire_event(who: int) -> void:
	var ev: Dictionary
	if rng.randf() < D.RAID_SHARE:
		ev = {"id": "raid", "title": "Разбойники!", "text": "За караваном скачут грабители.", "a": "", "b": ""}
		stats["raids"] += 1
	else:
		var pool: Array = D.EVENTS.duplicate()
		ev = pool[rng.randi_range(0, pool.size() - 1)].duplicate()
		if cargo_count(who) == 0 and ev["id"] in ["lame", "river"]:
			ev = D.EVENTS[5].duplicate()
		ev["cost"] = _event_cost(who, ev["id"])
		if ev["id"] == "news":
			var r := hear(who, "встречный караван")
			ev["text"] = String(ev["text"]) + "\n" + ("«%s»" % r["text"] if not r.is_empty() else _price_news())
		if ev["id"] == "storm": ev["b"] = "Нанять проводника (%d монет)" % ev["cost"]
		if ev["id"] == "saddle": ev["a"] = "Починить на месте (%d монет)" % ev["cost"]
		if ev["id"] == "toll": ev["a"] = "Заплатить пошлину (%d монет)" % ev["cost"]
	p(who)["event"] = ev
	stats["events"] += 1
	Sfx.play("event")
	travel_event.emit(who, ev)


## Начать нападение разбойников (для проверки и для показа).
func start_raid(who: int) -> void:
	if not traveling(who):
		return
	p(who)["event"] = {"id": "raid", "title": "Разбойники!", "text": "", "a": "", "b": ""}
	stats["raids"] += 1
	travel_event.emit(who, p(who)["event"])


## Стрела попала в караван: −1 прочности. true — прочность кончилась.
func raid_hit(who: int) -> bool:
	var pl := p(who)
	pl["hp"] = maxi(0, int(pl["hp"]) - 1)
	return int(pl["hp"]) <= 0


## Конец нападения. survived=false — разграбление: 5 РАЗНЫХ товаров по 1 штуке,
## а за каждый отсутствующий — 150 монет (или всё, что осталось). Потом прочность восстанавливается.
func raid_finish(who: int, survived: bool) -> String:
	var pl := p(who)
	var out := ""
	if survived:
		out = "Караван ушёл от погони! Груз цел."
	else:
		var types: Array = D.GOOD_ORDER.duplicate()
		for i in range(types.size() - 1, 0, -1):    # перемешать
			var j := rng.randi_range(0, i)
			var tmp = types[i]; types[i] = types[j]; types[j] = tmp
		var lost: Array = []
		var paid := 0
		for g in types.slice(0, mini(D.PLUNDER_TYPES, types.size())):
			if int(pl["cargo"][g]) > 0:
				pl["cargo"][g] = int(pl["cargo"][g]) - 1
				lost.append(D.GOODS[g]["name"])
			else:
				var take := mini(D.PLUNDER_COIN, cash(who))
				pl["money"] = cash(who) - take
				paid += take
		out = "Разбойники ограбили караван. Забрали: %s%s." % [", ".join(lost) if not lost.is_empty() else "товаров не нашли", " и %d монет" % paid if paid > 0 else ""]
		if paid > 0:
			coins.emit(who, -paid)
	pl["hp"] = max_hp(who)
	pl["event"] = {}
	add_log("Игрок %d в пути: %s" % [who, out], who)
	changed.emit()
	save_game()
	return out


## Расход по событию: умеренный — не больше 8% кошелька и не больше 60 монет.
func _event_cost(who: int, id: String) -> int:
	var base := 20
	match id:
		"storm": base = 35
		"saddle": base = 20
		"toll": base = maxi(10, int(cargo_value(who) * 0.03))
	return clampi(mini(base, int(cash(who) * 0.08)), 5, 60)


func _price_news() -> String:
	var best_g := ""
	var best_c := ""
	var best := 0.0
	for c in D.CITY_ORDER:
		for g in D.GOOD_ORDER:
			var r := float(sell_price(c, g)) / float(D.GOODS[g]["price"])
			if r > best:
				best = r; best_g = g; best_c = c
	return "«В городе %s сейчас дорого берут: %s — около %d за штуку»." % [D.CITIES[best_c]["name"], D.GOODS[best_g]["name"], sell_price(best_c, best_g)]


## Игрок выбрал вариант события (0 — первый, 1 — второй).
func resolve_event(who: int, choice: int) -> String:
	var pl := p(who)
	var ev: Dictionary = pl["event"]
	if ev.is_empty():
		return ""
	if ev["id"] == "raid":
		return raid_finish(who, choice == 0)
	var tr: Dictionary = pl["travel"]
	var out := ""
	var cost: int = int(ev.get("cost", 0))
	match String(ev["id"]):
		"storm":
			if choice == 0: out = _delay(tr, 2)
			else: out = _pay(who, cost, "проводнику")
		"saddle":
			if choice == 0: out = _pay(who, cost, "за починку")
			else: out = _delay(tr, 1)
		"lame":
			if choice == 0: out = _delay(tr, 1)
			else: out = _lose_cargo(who, 0.15)
		"river":
			if choice == 0: out = _delay(tr, 1)
			else: out = _lose_cargo(who, 0.1)
		"toll":
			if choice == 0: out = _pay(who, cost, "пошлины")
			else: out = _delay(tr, 2)
		"well":
			out = _delay(tr, -1)
		_:
			out = "Караван продолжает путь."
	add_log("Игрок %d в пути: %s. %s" % [who, ev["title"], out], who)
	pl["event"] = {}
	changed.emit()
	return out


func _pay(who: int, cost: int, what: String) -> String:
	var c := mini(cost, cash(who))
	_add_money(who, -c)
	return "Заплачено %d монет %s." % [c, what]


func _delay(tr: Dictionary, extra: int) -> String:
	if tr.is_empty():
		return ""
	var days: int = int(tr["days"])
	var nd := maxi(1, days + extra)
	var done: float = float(tr["t"]) * days
	tr["days"] = nd
	tr["t"] = clampf(done / float(nd), 0.0, 0.99)
	if extra > 0:
		return "Путь длиннее на %d дн." % extra
	return "Путь короче на %d дн." % -extra


## Потеря части груза: одного товара, не больше доли frac и не больше 3 штук.
func _lose_cargo(who: int, frac: float) -> String:
	var pl := p(who)
	var best := ""
	for g in D.GOOD_ORDER:
		if int(pl["cargo"][g]) > 0 and (best == "" or int(pl["cargo"][g]) > int(pl["cargo"][best])):
			best = g
	if best == "":
		return "Груза нет — ничего не потеряно."
	var n := clampi(int(ceil(int(pl["cargo"][best]) * frac)), 1, 3)
	pl["cargo"][best] = int(pl["cargo"][best]) - n
	return "Потеряно: %d × %s." % [n, D.GOODS[best]["name"]]


# ---------- цель ----------
func can_buy_tandyr(who: int) -> bool:
	return cash(who) >= goal and not p(who)["tandyr"] and not finished


func buy_tandyr(who: int) -> String:
	var pl := p(who)
	if pl["tandyr"] or finished:
		return "Тандыр уже куплен."
	if cash(who) < goal:
		return "Не хватает %d монет." % (goal - cash(who))
	_add_money(who, -goal)
	pl["tandyr"] = true
	add_log("Игрок %d купил свой АЛТЫН ТАНДЫР!" % who, who)
	coins.emit(who, -goal)
	Sfx.play("tandyr")
	tandyr_bought.emit(who)
	if p(1)["tandyr"] and p(2)["tandyr"]:
		finished = true
		offer = {}
		changed.emit()
		save_game()
		won.emit()
	else:
		toast.emit("Игрок %d купил Алтын тандыр! Помогите компаньону: обмен работает из любого города." % who, 0)
		changed.emit()
		save_game()
	return ""


# ---------- журнал ----------
func add_log(text: String, who: int) -> void:
	log_lines.push_front({"t": text, "who": who, "day": day})
	if log_lines.size() > 40:
		log_lines.resize(40)
	logged.emit(text, who)


# ---------- сохранение ----------
func save_game() -> void:
	var data := {"v": 2, "goal": goal, "day": day, "markets": markets, "volume": volume, "levels": levels,
		"log": log_lines, "seen": seen_goods, "visited": visited, "stats": stats, "finished": finished,
		"orders": orders, "clock": clock, "next_rumor": next_rumor, "rumors": rumors, "uid": _uid, "players": []}
	for pl in players:
		var c: Dictionary = pl.duplicate(true)
		c["pos"] = [pl["pos"].x, pl["pos"].y]
		c["event"] = {}
		c["counter"] = {}
		data["players"].append(c)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func has_save() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f else null
	return d is Dictionary and int(d.get("v", 1)) == 2 and not bool(d.get("finished", false))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary) or not d.has("players") or int(d.get("v", 1)) != 2:
		return false
	goal = int(d["goal"]); day = int(d["day"])
	markets = {}
	for c in D.CITY_ORDER:
		markets[c] = {}
		for g in D.GOOD_ORDER:
			var m: Dictionary = d["markets"][c][g]
			markets[c][g] = {"stock": maxi(0, int(m["stock"])), "base": int(m["base"]), "avail": bool(m["avail"]), "imported": int(m["imported"])}
		volume[c] = int(d["volume"].get(c, 0))
		levels[c] = clampi(int(d["levels"].get(c, 0)), 0, 2)
	log_lines = d.get("log", [])
	seen_goods = d.get("seen", {})
	visited = d.get("visited", {})
	stats = d.get("stats", stats)
	for k in ["trades", "profit", "trips", "events", "orders", "swaps", "raids", "haggles"]:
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
	clock = float(d.get("clock", 0.0))
	next_rumor = float(d.get("next_rumor", clock + 120.0))
	_uid = int(d.get("uid", 0))
	rumors = []
	for r in d.get("rumors", []):
		r["uid"] = int(r["uid"]); r["truth"] = bool(r["truth"])
		for k in ["t0", "t1", "born"]:
			r[k] = float(r[k])
		r["day"] = int(r.get("day", 1))
		rumors.append(r)
	finished = bool(d.get("finished", false))
	offer = {}
	players = []
	for pd in d["players"]:
		var pl := _new_player(int(pd["n"]), String(pd["city"]))
		pl["money"] = maxi(0, int(pd.get("money", 0)))
		pl["camels"] = clampi(int(pd["camels"]), 1, D.MAX_CAMELS)
		pl["armor"] = clampi(int(pd.get("armor", 0)), 0, 2)
		pl["bags"] = clampi(int(pd.get("bags", 0)), 0, 2)
		pl["hp"] = clampi(int(pd.get("hp", 3)), 1, 5)
		pl["tandyr"] = bool(pd.get("tandyr", false))
		pl["visit"] = int(pd.get("visit", 1))
		pl["haggled"] = pd.get("haggled", {})
		pl["told"] = int(pd.get("told", 0))
		for g in D.GOOD_ORDER:
			pl["cargo"][g] = maxi(0, int(pd["cargo"].get(g, 0)))
		var dia: Dictionary = pd.get("diary", {})
		for c in dia:
			dia[c]["day"] = int(dia[c].get("day", 1))
		pl["diary"] = dia
		var hd: Array = []
		for u in pd.get("heard", []):
			hd.append(int(u))
		pl["heard"] = hd
		var tr: Dictionary = pd.get("travel", {})
		if not tr.is_empty():
			tr["days"] = int(tr["days"]); tr["t"] = float(tr["t"]); tr["km"] = int(tr["km"])
			tr["ev_at"] = float(tr["ev_at"]); tr["day0"] = int(tr.get("day0", day))
			tr["meet_at"] = float(tr.get("meet_at", 2.0)); tr["met"] = bool(tr.get("met", true))
		pl["travel"] = tr
		var ps = pd.get("pos", [0, 0])
		pl["pos"] = Vector2(float(ps[0]), float(ps[1]))
		players.append(pl)
	changed.emit()
	return true
