extends RefCounted
## Самопроверка логики: godot --headless --path . -- --selftest  (код выхода 0 = всё в порядке)
## Проверяет пункты ТЗ: дневник, слухи (60 %), события, торг, улучшения, разбой, независимость игроков,
## обмен с подтверждением, синхронизацию мира, сохранение.

const D := preload("res://scripts/data.gd")
var bad := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		print("  ok  ", what)
	else:
		bad += 1
		print("  FAIL ", what)


func run(main: Node) -> bool:
	print("== selftest Ұлы керуен v2")
	Game.new_game("short")
	Game.running = false
	# --- 11. независимые игроки
	ok(Game.cash(1) == D.START_MONEY and Game.cash(2) == D.START_MONEY, "у каждого свои %d монет" % D.START_MONEY)
	ok(Game.p(1)["city"] == "taraz" and Game.p(2)["city"] == "otrar", "игроки в разных городах (12)")
	ok(Game.buy(1, "metal", 2) == "", "игрок 1 купил железо в Таразе")
	ok(Game.cash(2) == D.START_MONEY, "деньги игрока 2 не тронуты (11)")
	ok(Game.cash(1) < D.START_MONEY, "деньги списаны у игрока 1")
	ok(int(Game.p(2)["cargo"]["metal"]) == 0, "груз игрока 2 не тронут")
	# --- 5. цены животных и вместимость
	ok(int(D.GOODS["horse"]["price"]) == 200 and D.GOODS["horse"]["name"] == "Скот", "скот: базовая цена 200")
	ok(Game.camel_price() == 400, "верблюд: 400")
	ok(Game.cap(1) == 10, "начальная вместимость сумов 10")
	ok(Game.used(1) == 2 * int(D.GOODS["metal"]["u"]), "занятое место считается в единицах груза")
	ok(Game.buy(1, "grain", 999) != "", "нельзя купить больше запаса/места")
	ok(Game.buy(1, "spice", 1) != "", "нельзя купить отсутствующий товар")
	ok(Game.sell(2, "metal", 1) != "", "игрок 2 не может продать чужое железо")
	# --- 1–2. дневник
	ok(Game.diary(1).has("taraz") and not Game.diary(1).has("otrar"), "дневник игрока 1: только Тараз (1)")
	ok(Game.diary(2).has("otrar") and not Game.diary(2).has("taraz"), "у игрока 2 свой дневник: только Отырар")
	var noted: int = int(Game.diary(1)["taraz"]["buy"]["metal"])
	ok(noted == Game.buy_price("taraz", "metal"), "в дневнике текущая цена города, где стоит игрок (2)")
	# --- 7. улучшения
	Game.p(1)["money"] = 5000
	ok(Game.max_hp(1) == 3, "прочность 3")
	ok(Game.buy_upgrade(1, "armor") == "" and Game.max_hp(1) == 4, "защита 1: прочность 4")
	ok(Game.buy_upgrade(1, "armor") == "" and Game.max_hp(1) == 5, "защита 2: прочность 5")
	ok(Game.buy_upgrade(1, "armor") != "", "третьего уровня защиты нет")
	ok(Game.buy_upgrade(1, "bags") == "" and Game.cap(1) == 15, "сумы 1: вместимость 15")
	ok(Game.buy_upgrade(1, "bags") == "" and Game.cap(1) == 20, "сумы 2: вместимость 20")
	ok(Game.cash(1) == 5000 - 300 - 600 - 250 - 500, "улучшения оплачены своими деньгами (%d)" % Game.cash(1))
	ok(Game.p(2)["armor"] == 0 and Game.p(2)["bags"] == 0, "у игрока 2 улучшений нет")
	ok(Game.buy_camel(1) == "" and Game.cap(1) == 25 and Game.cash(1) == 5000 - 1650 - 400, "верблюд за 400: +5 мест")
	# --- 6. торг
	Game.p(1)["money"] = 3000
	var q := Game.quote("taraz", "wool", 3)
	var low := Game.haggle(1, "wool", 3, int(q * 0.5))
	ok(low["res"] == "refuse", "слишком низкая цена — отказ")
	var again := Game.haggle(1, "wool", 3, q)
	ok(again["res"] == "error", "второй попытки торга за тот же товар нет")
	ok(not Game.can_haggle(1, "wool", "buy"), "повторное открытие окна не сбрасывает запрет")
	var m0 := Game.cash(1)
	var q2 := Game.quote("taraz", "leather", 2)
	var fair := Game.haggle(1, "leather", 2, int(ceil(q2 * 0.97)))
	ok(fair["res"] == "accept" and Game.cash(1) == m0 - int(fair["price"]) and int(fair["price"]) < q2, "уступка 3%% принята: %d вместо %d" % [fair.get("price", 0), q2])
	var q3 := Game.quote("taraz", "silk", 1)
	var mid := Game.haggle(1, "silk", 1, int(q3 * 0.8))
	ok(mid["res"] in ["counter", "refuse"], "предложение −20%% — встречная цена или отказ (%s)" % mid["res"])
	if mid["res"] == "counter":
		var before := Game.cash(1)
		ok(Game.accept_counter(1) == "" and Game.cash(1) == before - int(mid["price"]), "встречная цена %d принята один раз" % mid["price"])
		ok(Game.accept_counter(1) != "", "второй скидки на ту же сделку нет")
	var sq := Game.quote("taraz", "metal", -2)
	var sell_h := Game.haggle(1, "metal", -2, int(sq * 1.5))
	ok(sell_h["res"] == "refuse", "продажа на 50% дороже — отказ")
	# --- 9–10. разбойники
	Game.p(1)["cargo"] = {"silk": 2, "spice": 2, "metal": 2, "ceramic": 2, "wool": 2, "leather": 2, "grain": 2, "horse": 2}
	var before_cargo: Dictionary = Game.p(1)["cargo"].duplicate()
	Game.p(1)["hp"] = 3
	Game.p(1)["armor"] = 0
	ok(not Game.raid_hit(1) and not Game.raid_hit(1), "два попадания — караван держится")
	ok(Game.raid_hit(1), "третье попадание — прочность 0")
	var mm := Game.cash(1)
	var txt := Game.raid_finish(1, false)
	var lost_types := 0
	var lost_total := 0
	var over := false
	for g in D.GOOD_ORDER:
		var dlt: int = int(before_cargo[g]) - int(Game.p(1)["cargo"][g])
		over = over or dlt > 1
		if dlt > 0:
			lost_types += 1
			lost_total += dlt
	ok(lost_types == 5 and lost_total == 5 and not over, "разграбление: 5 разных товаров по 1 штуке (9) — %s" % txt)
	ok(Game.cash(1) == mm, "все 5 товаров были — деньги не взяты")
	ok(int(Game.p(1)["hp"]) == Game.max_hp(1), "прочность восстановлена (10)")
	var seen_both := {}
	for i in 40:   # шёлк попадает в выборку с вероятностью 5/8 — проверяем обе ветки
		Game.p(1)["cargo"] = {"silk": 1, "spice": 0, "metal": 0, "ceramic": 0, "wool": 0, "leather": 0, "grain": 0, "horse": 0}
		Game.p(1)["money"] = 1000
		Game.raid_finish(1, false)
		var silk_taken: bool = int(Game.p(1)["cargo"]["silk"]) == 0
		var expect := 1000 - (4 if silk_taken else 5) * D.PLUNDER_COIN
		if Game.cash(1) != expect:
			seen_both["bad"] = true
		seen_both[silk_taken] = true
	ok(seen_both.has(true) and seen_both.has(false) and not seen_both.has("bad"), "нет товара — 150 монет вместо него (обе ветки)")
	Game.p(1)["money"] = 100
	Game.raid_finish(1, false)
	ok(Game.cash(1) == 0, "денег меньше 150 — забраны все, не в минус")
	var neg := false
	for g in D.GOOD_ORDER:
		neg = neg or int(Game.p(1)["cargo"][g]) < 0
	ok(not neg, "нет отрицательного груза")
	# --- 3. слухи: 60 % правдивы, правдивость решается при рождении
	var n_true := 0
	var N := 3000
	for i in N:
		var r := Game._spawn_rumor()
		if r["truth"]:
			n_true += 1
	var ratio := float(n_true) / N
	ok(ratio > 0.56 and ratio < 0.64, "доля правдивых слухов %.3f ≈ 0.60 (3)" % ratio)
	# --- 4–5. правдивый и ложный слух
	Game.new_game("short")
	Game.running = false
	Game.clock = 1000.0
	var base_silk := Game.buy_price("samarkand", "silk")
	var base_grain := Game.buy_price("otrar", "grain")
	var true_r := Game._spawn_rumor()
	true_r["id"] = "wedding"; true_r["city"] = "samarkand"; true_r["goods"] = {"silk": 3.0}; true_r["truth"] = true
	true_r["t0"] = 1000.0; true_r["t1"] = 1240.0
	var false_r := Game._spawn_rumor()
	false_r["city"] = "otrar"; false_r["goods"] = {"grain": 2.5}; false_r["truth"] = false
	false_r["t0"] = 1000.0; false_r["t1"] = 1240.0
	Game.next_rumor = 1e9
	Game.tick_clock(30.0)
	var hi := Game.buy_price("samarkand", "silk")
	ok(hi >= base_silk * 2.7, "правдивый слух: шёлк в Самарканде %d → %d (4)" % [base_silk, hi])
	ok(Game.buy_price("otrar", "grain") == base_grain, "ложный слух цен не меняет (%d)" % base_grain)
	Game.tick_clock(240.0)
	var fading := Game.buy_price("samarkand", "silk")
	Game.tick_clock(80.0)
	var back := Game.buy_price("samarkand", "silk")
	ok(fading < hi and back == base_silk, "событие кончилось: %d → %d → %d (5)" % [hi, fading, back])
	# насыщение рынка
	Game.p(2)["city"] = "samarkand"
	Game.p(2)["cargo"]["silk"] = 10
	var s1 := Game.sell_price("samarkand", "silk")
	Game.sell(2, "silk", 10)
	ok(Game.sell_price("samarkand", "silk") < s1, "привезли много шёлка — цена упала (%d → %d)" % [s1, Game.sell_price("samarkand", "silk")])
	# дневник не обновляется сам по себе для далёкого города
	Game.p(2)["city"] = "otrar"
	Game.note(2, "otrar")
	Game.p(2)["city"] = "taraz"
	var stale: int = int(Game.diary(2)["otrar"]["sell"]["grain"])
	Game.markets["otrar"]["grain"]["stock"] = 5
	Game.remember_all()
	ok(int(Game.diary(2)["otrar"]["sell"]["grain"]) == stale, "цены далёкого города в дневнике не меняются сами (2)")
	ok(int(Game.diary(2)["taraz"]["day"]) == Game.day, "город, где игрок стоит, записан сегодня")
	# мировое событие общее: оба игрока в одном городе видят одну цену в своих дневниках
	Game.p(1)["city"] = "taraz"
	Game.remember_all()
	ok(Game.diary(1)["taraz"]["buy"] == Game.diary(2)["taraz"]["buy"], "один город — одинаковые цены у обоих (15)")
	# источники слухов: слух слышит только тот, кто его узнал
	var fresh := Game._spawn_rumor()
	var heard := Game.hear(1, "чайхана")
	ok(not heard.is_empty() and int(heard["uid"]) in Game.p(1)["heard"], "игрок 1 услышал слух в чайхане")
	ok(not (int(heard["uid"]) in Game.p(2)["heard"]), "игрок 2 его не слышал — узнаёт сам")
	var truth_before: bool = fresh["truth"]
	for i in 5:
		Game.heard_list(1)
	ok(fresh["truth"] == truth_before, "правдивость не пересчитывается при просмотре")
	# --- 13–14. обмен
	Game.new_game("short")
	Game.running = false
	Game.p(1)["cargo"]["silk"] = 5
	Game.p(2)["cargo"]["spice"] = 4
	ok(Game.p(1)["city"] != Game.p(2)["city"], "обмен из разных городов")
	Game.offer_edit(1, 1, "silk", 7)
	ok(int(Game.offer["items"][0]["silk"]) == 5, "нельзя предложить больше, чем есть (14)")
	Game.offer_edit(1, 1, "money", 100)
	Game.offer_edit(1, 1, "money", 9999)
	ok(int(Game.offer["money"][0]) == 500, "монет не больше, чем в кошельке")
	Game.offer_edit(1, 1, "money", -400)
	var v1: int = Game.offer["ver"]
	ok(Game.offer_confirm(1, v1) == "" and Game.offer["ok"][0], "игрок 1 согласен")
	Game.offer_edit(2, 2, "spice", 3)
	ok(not Game.offer["ok"][0], "игрок 2 изменил предложение — согласие игрока 1 сброшено")
	ok(Game.offer_confirm(1, v1) != "", "устаревшую версию подтвердить нельзя")
	var v2: int = Game.offer["ver"]
	ok(Game.offer_confirm(2, v2) == "" and Game.offer_active(), "согласен только игрок 2 — обмена ещё нет")
	var tot_money := Game.cash(1) + Game.cash(2)
	ok(Game.offer_confirm(1, v2) == "" and not Game.offer_active(), "оба согласны — обмен совершён (13)")
	ok(int(Game.p(1)["cargo"]["silk"]) == 0 and int(Game.p(2)["cargo"]["silk"]) == 5 and int(Game.p(1)["cargo"]["spice"]) == 3 and int(Game.p(2)["cargo"]["spice"]) == 1, "товары перешли")
	ok(Game.cash(1) == D.START_MONEY - 100 and Game.cash(2) == D.START_MONEY + 100 and Game.cash(1) + Game.cash(2) == tot_money, "монеты перешли, сумма сохранилась")
	ok(Game.offer_confirm(1, v2) != "", "ту же сделку дважды провести нельзя")
	Game.offer_edit(2, 2, "silk", 5)
	var v3: int = Game.offer["ver"]
	Game.offer_confirm(1, v3)
	Game.p(2)["cargo"]["silk"] = 2
	var c1: Dictionary = Game.p(1)["cargo"].duplicate()
	ok(Game.offer_confirm(2, v3) != "" and Game.p(1)["cargo"] == c1, "товара уже нет — обмен не проходит, ничего не меняется (14)")
	Game.offer_cancel(2)
	ok(not Game.offer_active(), "предложение отменено")
	Game.p(2)["cargo"]["grain"] = 4
	Game.p(1)["cargo"] = {"silk": 0, "spice": 0, "metal": 0, "ceramic": 0, "wool": 0, "leather": 0, "grain": 5, "horse": 0}
	Game.offer_edit(2, 2, "grain", 4)
	var v4: int = Game.offer["ver"]
	Game.offer_confirm(2, v4)
	ok(Game.offer_confirm(1, v4) != "" and int(Game.p(1)["cargo"]["grain"]) == 5, "не влезает в сумы — обмен отклонён")
	Game.offer_cancel(1)
	# --- заказы и маршруты
	var r := Game.route("samarkand", "kayalyk")
	ok(r["path"][0] == "samarkand" and r["path"][-1] == "kayalyk" and r["path"].size() >= 4, "путь Самарканд→Каялык: %s" % str(r["path"]))
	ok(Game.route("sauran", "otrar")["path"] == ["sauran", "yasy", "otrar"], "Сауран→Ясы→Отырар")
	ok(D.CITY_ORDER.size() == 9 and D.ROUTES.size() >= 10, "9 городов, сеть путей")
	Game.p(1)["city"] = "otrar"
	Game.p(1)["cargo"]["horse"] = 3
	var m1 := Game.cash(1)
	Game.sell(1, "horse", 3)
	ok(Game.cash(1) > m1 + 150 and Game.orders["otrar"]["idx"] == 1, "заказ Отрара выполнен, премия получена")
	# --- путешествие
	Game.new_game("short")
	Game.running = false
	var d0 := Game.day
	ok(Game.start_travel(1, "talkhiz") == "", "игрок 1 отправился")
	ok(Game.buy(1, "wool", 1) != "", "в пути торговать нельзя")
	for i in 600:
		Game._process(0.1)
		if not Game.p(1)["event"].is_empty():
			Game.resolve_event(1, 0)
		if not Game.traveling(1):
			break
	ok(not Game.traveling(1) and Game.p(1)["city"] == "talkhiz", "прибытие в Талхиз")
	ok(Game.day > d0 and Game.diary(1).has("talkhiz"), "дни шли, дневник пополнился")
	ok(Game.p(2)["city"] == "otrar", "игрок 2 всё это время в своём городе (11)")
	# --- рост городов
	Game._turnover("otrar", 1600)
	ok(Game.city_level("otrar") == 1, "Отрар — развитый")
	Game._turnover("otrar", 5000)
	ok(Game.city_level("otrar") == 2, "Отрар — процветающий")
	# --- 16. сохранение
	Game.p(1)["money"] = 777
	Game.p(2)["armor"] = 1
	Game.p(2)["bags"] = 2
	var rr := Game._spawn_rumor()
	Game.hear(2, "чайхана")
	var cargo: Dictionary = Game.p(1)["cargo"].duplicate()
	Game.offer_edit(1, 1, "money", 50)
	Game.save_game()
	Game.p(1)["money"] = 1
	Game.p(2)["armor"] = 0
	ok(Game.load_game(), "загрузка сохранения (16)")
	ok(Game.cash(1) == 777 and Game.cash(2) == D.START_MONEY, "деньги каждого восстановлены")
	ok(int(Game.p(2)["armor"]) == 1 and Game.cap(2) == 20, "улучшения восстановлены")
	ok(Game.p(1)["cargo"] == cargo and Game.diary(1).has("talkhiz"), "груз и дневник восстановлены")
	ok(Game.rumors.size() > 0 and Game.rumors[-1]["truth"] == rr["truth"] and Game.p(2)["heard"].size() > 0, "слухи и их правдивость восстановлены")
	ok(not Game.offer_active(), "незавершённое предложение после выхода отменено")
	# --- цель: у каждого свой тандыр
	Game.p(1)["money"] = Game.goal + 5
	ok(Game.can_buy_tandyr(1) and not Game.can_buy_tandyr(2), "тандыр — личная цель")
	ok(Game.buy_tandyr(1) == "" and not Game.finished, "игрок 1 купил свой — игра продолжается")
	Game.p(2)["money"] = Game.goal
	ok(Game.buy_tandyr(2) == "" and Game.finished, "оба купили — победа")
	ok(not Game.has_save(), "после победы «Продолжить» не предлагается")
	# --- стресс: случайные действия не ломают инварианты
	Game.new_game("full")
	Game.running = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for step in 4000:
		var w := rng.randi_range(1, 2)
		var g: String = D.GOOD_ORDER[rng.randi_range(0, 7)]
		match rng.randi_range(0, 9):
			0, 1: Game.buy(w, g, rng.randi_range(1, 4))
			2, 3: Game.sell(w, g, rng.randi_range(1, 4))
			4:
				if not Game.traveling(w):
					Game.start_travel(w, D.CITY_ORDER[rng.randi_range(0, D.CITY_ORDER.size() - 1)])
			5: Game.buy_camel(w)
			6: Game.buy_upgrade(w, "armor" if rng.randf() < 0.5 else "bags")
			7: Game.haggle(w, g, rng.randi_range(-3, 3), rng.randi_range(10, 600))
			8:
				Game.offer_edit(w, rng.randi_range(1, 2), g if rng.randf() < 0.7 else "money", rng.randi_range(-3, 30))
				if Game.offer_active():
					Game.offer_confirm(w, int(Game.offer["ver"]))
			9: Game.hear(w, "чайхана")
		Game._process(0.3)
		for n in [1, 2]:
			if not Game.p(n)["event"].is_empty():
				if Game.raiding(n):
					for k in rng.randi_range(0, 5):
						if Game.raid_hit(n):
							break
					Game.raid_finish(n, int(Game.p(n)["hp"]) > 0)
				else:
					Game.resolve_event(n, rng.randi_range(0, 1))
	var inv := true
	for n in [1, 2]:
		inv = inv and Game.cash(n) >= 0 and Game.used(n) <= Game.cap(n)
		for g in D.GOOD_ORDER:
			inv = inv and int(Game.p(n)["cargo"][g]) >= 0
	for c in D.CITY_ORDER:
		for g in D.GOOD_ORDER:
			inv = inv and int(Game.markets[c][g]["stock"]) >= 0
	ok(inv, "4000 случайных действий: деньги ≥ 0, груз в сумах, запасы ≥ 0 (деньги %d/%d, день %d, слухов %d, обменов %d)" % [Game.cash(1), Game.cash(2), Game.day, Game.rumors.size(), Game.stats["swaps"]])
	Game.running = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))
	print("== FAIL: %d" % bad if bad else "== ALL OK")
	return bad == 0
