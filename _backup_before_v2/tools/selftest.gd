extends RefCounted
## Самопроверка логики: godot --headless -- --selftest  (код выхода 0 = всё в порядке)

const D := preload("res://scripts/data.gd")
var bad := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		print("  ok  ", what)
	else:
		bad += 1
		print("  FAIL ", what)


func run(main: Node) -> bool:
	print("== selftest Ұлы керуен")
	Game.new_game("short")
	ok(Game.money == D.START_MONEY, "стартовая казна")
	ok(Game.p(1)["city"] == "taraz" and Game.p(2)["city"] == "otrar", "игроки в разных городах")
	# общая экономика: покупка одного игрока меняет цену для другого
	Game.p(2)["city"] = "taraz"
	var before := Game.buy_price("taraz", "silk")
	ok(Game.buy(1, "silk", 3) == "", "игрок 1 купил шёлк")
	var after := Game.buy_price("taraz", "silk")
	ok(after > before, "цена шёлка выросла для обоих игроков (%d → %d)" % [before, after])
	ok(Game.buy(1, "wool", 5) == "", "игрок 1 купил шерсть")
	ok(Game.money < D.START_MONEY, "деньги списаны из общей казны")
	# ограничения
	ok(Game.buy(1, "grain", 999) != "", "нельзя купить больше запаса/места")
	ok(Game.buy(1, "spice", 1) != "", "нельзя купить отсутствующий товар")
	ok(Game.sell(2, "wool", 1) != "", "игрок 2 не может продать чужую шерсть")
	ok(Game.buy(1, "wool", -3) != "", "отрицательное количество отклонено")
	var mb := Game.max_buy(1, "metal")
	ok(Game.fit(1, "metal") >= mb, "max_buy учитывает место")
	# вес/объём
	var pl := Game.p(1)
	ok(Game.load_w(1) == 5 * D.GOODS["wool"]["w"] + 3 * D.GOODS["silk"]["w"] and Game.load_v(1) == 5 * D.GOODS["wool"]["v"] + 3 * D.GOODS["silk"]["v"], "вес и объём груза считаются")
	# продажа
	var m0 := Game.money
	ok(Game.sell(1, "wool", 3) == "", "продажа")
	ok(Game.money > m0, "выручка зачислена")
	# верблюд
	var cw := Game.cap_w(1)
	ok(Game.buy_camel(1) == "", "купили верблюда")
	ok(Game.cap_w(1) == cw + D.CAMEL_W, "грузоподъёмность выросла")
	# маршрут
	var r := Game.route("otrar", "kayalyk")
	ok(r["path"] == ["otrar", "taraz", "talkhiz", "kayalyk"], "кратчайший путь Отырар→Каялык: %s" % str(r["path"]))
	ok(int(r["days"]) > 0, "дни пути")
	# путешествие и время
	var d0 := Game.day
	Game.money += 1000
	ok(Game.start_travel(1, "talkhiz") == "", "игрок 1 отправился")
	ok(Game.start_travel(1, "otrar") != "", "нельзя уехать второй раз в пути")
	ok(Game.buy(1, "wool", 1) != "", "в пути торговать нельзя")
	for i in 400:
		Game._process(0.1)
		if not Game.p(1)["event"].is_empty():
			Game.resolve_event(1, 0)
		if not Game.traveling(1):
			break
	ok(not Game.traveling(1) and Game.p(1)["city"] == "talkhiz", "прибытие в Талхиз")
	ok(Game.day > d0, "время шло только в пути (день %d)" % Game.day)
	var d1 := Game.day
	for i in 50:
		Game._process(0.1)
	ok(Game.day == d1, "без поездок время стоит")
	# события: каждое разрешается без ошибок
	Game.p(2)["city"] = "otrar"
	Game.start_travel(2, "isfijab")
	for ev in D.EVENTS:
		for ch in [0, 1]:
			Game.p(2)["event"] = ev.duplicate()
			Game.p(2)["event"]["cost"] = 10
			var out := Game.resolve_event(2, ch)
			ok(Game.p(2)["event"].is_empty(), "событие %s/%d → %s" % [ev["id"], ch, out])
			if String(ev["b"]) == "":
				break
	ok(Game.money >= 0, "казна не ушла в минус")
	# новый товар появляется после ввоза
	Game.p(2)["travel"] = {}
	Game.p(2)["city"] = "taraz"
	Game.p(2)["cargo"]["spice"] = D.IMPORT_TO_UNLOCK
	ok(not Game.markets["taraz"]["spice"]["avail"], "пряностей в Таразе сначала нет")
	ok(Game.sell(2, "spice", D.IMPORT_TO_UNLOCK) == "", "продали пряности в Таразе")
	ok(Game.markets["taraz"]["spice"]["avail"], "в Таразе появились пряности")
	# рост базара
	Game._turnover("otrar", 5000)
	ok(Game.city_level("otrar") == 3, "базар Отрара вырос до 3")
	# прибыльная схема существует: шёлк Каялык → Отырар
	var buy := Game.buy_price("kayalyk", "silk")
	var sell := Game.sell_price("otrar", "silk")
	ok(sell > buy * 1.5, "шёлк: Каялык %d → Отырар %d" % [buy, sell])
	var hb := Game.buy_price("talkhiz", "horse")
	var hs := Game.sell_price("otrar", "horse")
	ok(hs > hb, "кони: Талхиз %d → Отырар %d" % [hb, hs])
	var cb := Game.buy_price("otrar", "ceramic")
	var cs := Game.sell_price("kayalyk", "ceramic")
	ok(cs > cb, "керамика: Отырар %d → Каялык %d" % [cb, cs])
	# сохранение и загрузка
	var money := Game.money
	var cargo: Dictionary = Game.p(1)["cargo"].duplicate()
	Game.save_game()
	Game.money = 1
	ok(Game.load_game(), "загрузка сохранения")
	ok(Game.money == money, "казна восстановлена")
	ok(Game.p(1)["cargo"] == cargo, "груз восстановлен")
	ok(Game.markets["taraz"]["spice"]["avail"], "рынки восстановлены")
	# цель
	Game.money = Game.goal + 5
	ok(Game.can_buy_tandyr(), "хватает на тандыр")
	ok(Game.buy_tandyr(1) == "", "тандыр куплен")
	ok(Game.finished, "игра завершена")
	ok(not Game.has_save(), "после победы «Продолжить» не предлагается")
	# стресс: случайные действия не ломают инварианты
	Game.new_game("full")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for step in 3000:
		var w := rng.randi_range(1, 2)
		var g: String = D.GOOD_ORDER[rng.randi_range(0, 7)]
		match rng.randi_range(0, 5):
			0, 1: Game.buy(w, g, rng.randi_range(1, 6))
			2, 3: Game.sell(w, g, rng.randi_range(1, 6))
			4:
				if not Game.traveling(w):
					Game.start_travel(w, D.CITY_ORDER[rng.randi_range(0, 4)])
			5: Game.buy_camel(w)
		Game._process(0.2)
		for n in [1, 2]:
			if not Game.p(n)["event"].is_empty():
				Game.resolve_event(n, rng.randi_range(0, 1))
	var inv := Game.money >= 0
	for n in [1, 2]:
		inv = inv and Game.load_w(n) <= Game.cap_w(n) and Game.load_v(n) <= Game.cap_v(n)
		for g in D.GOOD_ORDER:
			inv = inv and int(Game.p(n)["cargo"][g]) >= 0
	for c in D.CITY_ORDER:
		for g in D.GOOD_ORDER:
			inv = inv and int(Game.markets[c][g]["stock"]) >= 0
	ok(inv, "3000 случайных действий: казна ≥ 0, груз в пределах, запасы ≥ 0 (казна %d, день %d)" % [Game.money, Game.day])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))
	print("== FAIL: %d" % bad if bad else "== ALL OK")
	return bad == 0
