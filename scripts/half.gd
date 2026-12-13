extends Control
## Половина экрана одного купца: его город (SubViewport), вид дороги, мини-игра с разбойниками, HUD и окна:
## торговля и торг, караванщик (верблюды и улучшения), карта, караван, дневник цен, обмен, справки, события.

const D := preload("res://scripts/data.gd")
const U := preload("res://scripts/ui.gd")
const City := preload("res://scripts/city.gd")
const MapView := preload("res://scripts/mapview.gd")
const Hud := preload("res://scripts/hud.gd")
const Road := preload("res://scripts/road.gd")
const Raid := preload("res://scripts/raid.gd")
const SHORT := {"silk": "Шёлк", "spice": "Пряности", "metal": "Железо", "ceramic": "Керамика", "wool": "Шерсть", "leather": "Кожа", "grain": "Зерно", "horse": "Скот"}

var who := 1
var acts := {}
var keyname := {}
var svc: SubViewportContainer
var sv: SubViewport
var world: Node2D
var travel: Control
var road: Control
var raid: Control
var travel_info: Label
var hud: Control
var win_root: Control
var toast_box: PanelContainer
var toast_lbl: Label
var toast_t := 0.0

var win := ""
var sel := 0
var qty := 0
var merchant := ""
var cards: Array = []
var after := {}
var hag := {}            # торг: {g, qty, pct, stage: offer/counter/done, price, say}
var diary_mode := 0      # 0 — цены покупки, 1 — цены продажи
var whisper := ""        # что шепнул купец при открытии лавки
var _seen_ver := -1      # версия предложения обмена, которую игрок видел
var _rep := 0.0
var _hold := 0
var _built := ""
var _dirty := false
var shake_t := 0.0


func setup(n: int) -> void:
	who = n
	var pre := "p%d_" % n
	for a in ["up", "down", "left", "right", "use", "bag", "map", "diary", "swap"]:
		acts[a] = pre + a
	keyname = {"use": "E", "bag": "Tab", "map": "M", "diary": "Q", "swap": "R", "move": "WASD", "ud": "W/S"} if n == 1 else {"use": "Enter", "bag": "П.Shift", "map": "P", "diary": "O", "swap": "L", "move": "Стрелки", "ud": "↑/↓"}
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	svc = SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)
	svc.stretch_shrink = 3
	svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sv = SubViewport.new()
	sv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sv.snap_2d_transforms_to_pixel = true
	sv.snap_2d_vertices_to_pixel = true
	sv.handle_input_locally = false
	sv.gui_disable_input = true
	svc.add_child(sv)
	world = City.new()
	world.setup(n)
	sv.add_child(world)
	# вид пути: пейзаж сверху, карта снизу
	travel = MapView.new()
	travel.who = n
	travel.travel_mode = true
	travel.set_anchors_preset(Control.PRESET_FULL_RECT)
	travel.offset_top = 292; travel.offset_left = 8; travel.offset_right = -8; travel.offset_bottom = -72
	travel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	travel.visible = false
	add_child(travel)
	road = Road.new()
	road.who = n
	road.set_anchors_preset(Control.PRESET_TOP_WIDE)
	road.offset_top = 132; road.offset_bottom = 286; road.offset_left = 8; road.offset_right = -8
	road.mouse_filter = Control.MOUSE_FILTER_IGNORE
	road.visible = false
	add_child(road)
	travel_info = U.label("", 15, U.INK, U.BOLD, true)
	var tp := U.panel("panel", 10)
	tp.name = "TravelPanel"
	tp.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tp.offset_top = -68; tp.offset_left = 8; tp.offset_right = -8; tp.offset_bottom = -6
	tp.add_child(travel_info)
	tp.visible = false
	add_child(tp)
	raid = Raid.new()
	raid.half = self
	raid.who = n
	raid.set_anchors_preset(Control.PRESET_FULL_RECT)
	raid.offset_top = 132; raid.offset_left = 8; raid.offset_right = -8; raid.offset_bottom = -8
	raid.visible = false
	add_child(raid)
	hud = Hud.new()
	add_child(hud)
	hud.setup(self, n)
	toast_box = U.panel("toast", 10)
	toast_lbl = U.label("", 15, U.CREAM, U.BOLD, true)
	toast_lbl.custom_minimum_size = Vector2(380, 0)
	toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_box.add_child(toast_lbl)
	toast_box.visible = false
	add_child(toast_box)
	win_root = Control.new()
	win_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	win_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(win_root)
	Game.changed.connect(func(): _dirty = true)
	Game.arrived.connect(_on_arrived)
	Game.travel_event.connect(_on_event)
	Game.city_grew.connect(_on_grew)
	Game.good_unlocked.connect(_on_unlock)
	Game.order_done.connect(_on_order_done)
	Game.rumor_heard.connect(_on_rumor)
	Game.offer_changed.connect(_on_offer)
	Game.offer_closed.connect(func(text: String): show_toast(text); _dirty = true)
	Game.toast.connect(func(text: String, w: int): if w == 0 or w == who: show_toast(text))
	_sync_view()
	if not Game.visited.has("%d:%s" % [who, Game.p(who)["city"]]):
		_city_card(Game.p(who)["city"])


# ---------- вид: город, дорога или нападение ----------
func _sync_view() -> void:
	var tr := Game.traveling(who)
	var rd := Game.raiding(who) or raid.visible
	svc.visible = not tr
	travel.visible = tr and not rd
	road.visible = tr and not rd
	get_node("TravelPanel").visible = tr and not rd
	if Game.raiding(who) and not raid.visible:
		raid.begin()
	if not tr:
		var c: String = Game.p(who)["city"]
		if _built != c:
			world.build(c)
			_built = c
		Sfx.ambience(who - 1, "bazaar")
	else:
		_built = ""
		Sfx.ambience(who - 1, "wind")


func _on_arrived(n: int, c: String) -> void:
	if n != who:
		return
	_sync_view()
	show_toast("Караван прибыл: %s\nЗаказ города: %s" % [D.CITIES[c]["name"], Game.order_text(c)])
	if not Game.visited.has("%d:%s" % [who, c]):
		_city_card(c)
	if c == "samarkand":
		_topic("knowledge")
	if Game.city_level(c) >= 1:
		_topic("craft")


func _on_grew(c: String, lv: int) -> void:
	var here: bool = not Game.traveling(who) and Game.p(who)["city"] == c
	if here:
		world.build(c)
		Sfx.play("grow")
		_topic("craft" if lv == 1 else "culture")
	show_toast("Торговля растёт — %s процветает!\nГород стал «%s»" % [D.CITIES[c]["name"], String(D.STAGES[lv]).to_lower()])


func _on_unlock(c: String, g: String) -> void:
	if not Game.traveling(who) and Game.p(who)["city"] == c:
		world.build(c)
		Sfx.play("grow")
	show_toast("%s: теперь здесь продают «%s»!" % [D.CITIES[c]["name"], D.GOODS[g]["name"]])


func _on_event(n: int, ev: Dictionary) -> void:
	if n != who:
		return
	shake_t = 0.45
	if ev["id"] == "raid":
		if win != "":
			_close()
		_sync_view()
		return
	_open("event")


func _on_rumor(n: int, r: Dictionary, source: String) -> void:
	if n != who:
		return
	if source == "встречный караван":
		show_toast("Встречный караван: «%s»" % r["text"])
		_topic("news")


func _on_offer(by: int) -> void:
	_dirty = true
	if by != who and Game.offer_active():
		var ok_other: bool = Game.offer["ok"][by - 1]
		show_toast("Игрок %d %s обмен.\n%s — открыть окно обмена" % [by, "согласен на" if ok_other else "предлагает", keyname["swap"]])


## Заказ выполнен: справка «почему городу это было нужно» — тому, кто закрыл заказ.
func _on_order_done(c: String, o: Dictionary, n: int) -> void:
	var got: Array = []
	for g in o["total"]:
		got.append("%s ×%d" % [D.GOODS[g]["name"], o["total"][g]])
	var both: bool = int(o["by"][0]) > 0 and int(o["by"][1]) > 0
	var mine: int = int(o["shares"][who - 1])
	if n == who:
		cards.append({"title": "Заказ выполнен: %s" % D.CITIES[c]["name"],
			"lines": ["Привезли: %s. Премия %d%s." % [", ".join(got), o["bonus"], " — поделена по вкладу, ваша доля %d" % mine if both else ""], o["why"],
				"Новый заказ города: %s." % Game.order_text(c)], "col": U.GOLD})
		if win == "" or win == "trade":
			if win == "trade":
				after = {"win": "trade", "merchant": merchant}
			_open("info")
	elif mine > 0:
		show_toast("Заказ города %s выполнен: ваша доля премии +%d" % [D.CITIES[c]["name"], mine])


func show_toast(text: String) -> void:
	toast_lbl.text = text
	toast_box.visible = true
	toast_t = 3.5


## Короткая историческая справка — один раз для каждого игрока.
func _topic(id: String) -> void:
	var key := "%d:t:%s" % [who, id]
	if Game.seen_goods.has(key):
		return
	Game.seen_goods[key] = true
	var tp: Dictionary = D.TOPICS[id]
	cards.append({"title": tp["title"], "lines": tp["lines"], "col": U.SAFFRON})
	if win == "" and not Game.raiding(who):
		_open("info")


# ---------- кадр ----------
func _process(delta: float) -> void:
	if Game.players.is_empty():
		return
	var tr := Game.traveling(who)
	var rd := Game.raiding(who)
	var want_road: bool = tr and not rd and not raid.visible
	if tr == svc.visible or (rd and not raid.visible) or road.visible != want_road:
		_sync_view()
	if toast_t > 0.0:
		toast_t -= delta
		toast_box.visible = toast_t > 0.0
		toast_box.modulate.a = clampf(toast_t * 2.0, 0.0, 1.0)
		toast_box.reset_size()
		toast_box.position = Vector2(roundf((size.x - toast_box.size.x) / 2), 136)
	if shake_t > 0.0:
		shake_t -= delta
		var k := shake_t * 14.0
		var j := Vector2(randf_range(-k, k), randf_range(-k, k)).round() if shake_t > 0.0 else Vector2.ZERO
		travel.jolt = j
		road.jolt = j
	var pl := Game.p(who)
	if want_road:
		var t: Dictionary = pl["travel"]
		var d := mini(int(float(t["t"]) * int(t["days"])) + 1, int(t["days"]))
		travel_info.text = "В пути: %s → %s · день %d из %d · %d км\nКараван идёт сам. %s — караван · %s — дневник · %s — обмен" % [D.CITIES[t["from"]]["name"], D.CITIES[t["to"]]["name"], d, t["days"], t["km"], keyname["bag"], keyname["diary"], keyname["swap"]]
	world.input_on = win == "" and not tr
	if _dirty:
		_dirty = false
		if win in ["trade", "map", "bag", "tandyr", "diary", "swap", "caravan"]:
			_render()
	if rd or raid.visible:
		return    # мини-игра сама читает «вверх/вниз»
	_handle_input(delta)


func _pressed(a: String) -> bool:
	return Input.is_action_just_pressed(acts[a])


func _handle_input(delta: float) -> void:
	if win == "":
		if Game.traveling(who):
			if _pressed("bag"): _open("bag")
			elif _pressed("map"): _open("map")
			elif _pressed("diary"): _open("diary")
			elif _pressed("swap"): _open("swap")
			return
		if _pressed("use") and not world.near.is_empty():
			_interact(world.near)
		elif _pressed("bag"):
			_open("bag")
		elif _pressed("map"):
			_open("map")
		elif _pressed("diary"):
			_open("diary")
		elif _pressed("swap"):
			_open("swap")
		return
	var up := _pressed("up")
	var down := _pressed("down")
	var lr := 0
	if _pressed("left"): lr = -1; _rep = 0.35; _hold = 0
	elif _pressed("right"): lr = 1; _rep = 0.35; _hold = 0
	elif Input.is_action_pressed(acts["left"]) or Input.is_action_pressed(acts["right"]):
		_rep -= delta
		if _rep <= 0.0:
			_rep = 0.06
			_hold += 1
			lr = -1 if Input.is_action_pressed(acts["left"]) else 1
	var use := _pressed("use")
	var close := _pressed("bag")
	match win:
		"trade":
			if not hag.is_empty():
				_haggle_input(lr, use, close or _pressed("map"))
				return
			var rows := _trade_rows()
			if up or down:
				sel = wrapi(sel + (1 if down else -1), 0, rows.size()); qty = 0; Sfx.play("click"); _render()
			if lr != 0:
				var g: String = rows[sel]
				var lo := -int(Game.p(who)["cargo"][g])
				var hi := Game.max_buy(who, g)
				var nq := clampi(qty + lr, lo, hi)
				if nq != qty:
					qty = nq; Sfx.play("click"); _render()
				elif _rep >= 0.3:
					Sfx.play("nope")
					if lr > 0 and hi == 0:
						show_toast(_why_cant_buy(g))
			if _pressed("map"):
				_haggle_start(rows)
			elif use:
				_trade_do(rows)
			if close:
				_close()
		"caravan":
			if up or down:
				sel = wrapi(sel + (1 if down else -1), 0, 3); Sfx.play("click"); _render()
			if use:
				var err := ""
				match sel:
					0: err = Game.buy_camel(who)
					1: err = Game.buy_upgrade(who, "armor")
					2: err = Game.buy_upgrade(who, "bags")
				if err != "":
					show_toast(err); Sfx.play("nope")
				else:
					world.refresh()
					world.merchant_say("camel", "Рахмет! Доброй дороги!")
				_render()
			if close or _pressed("map"):
				_close()
		"map":
			var ds := _dests()
			if up or down or lr != 0:
				sel = wrapi(sel + (1 if (down or lr > 0) else -1), 0, ds.size()); Sfx.play("click"); _render()
			if use:
				if Game.traveling(who):
					show_toast("Караван уже в пути.")
					Sfx.play("nope")
				else:
					var err := Game.start_travel(who, ds[sel])
					if err != "":
						show_toast(err); Sfx.play("nope")
					else:
						_close(); _sync_view()
						_topic("rabat")
			if close or _pressed("map"):
				_close()
		"bag":
			var cg := _cargo_list()
			if (up or down) and cg.size() > 0:
				sel = wrapi(sel + (1 if down else -1), 0, cg.size()); Sfx.play("click"); _render()
			if use and cg.size() > 0:
				var g2: String = cg[sel]
				cards.append({"title": "%s (%s)" % [D.GOODS[g2]["name"], D.GOODS[g2]["kz"]], "lines": [D.GOODS[g2]["desc"], D.GOODS[g2]["hist"]], "col": D.GOODS[g2]["col"]})
				after = {"win": "bag"}
				_open("info")
			elif close or use or _pressed("map"):
				_close()
		"diary":
			if lr != 0 or up or down:
				diary_mode = 1 - diary_mode; Sfx.play("click"); _render()
			if use or close or _pressed("diary") or _pressed("map"):
				_close()
		"swap":
			_swap_input(up, down, lr, use, close or _pressed("swap"))
		"info":
			if use or close:
				cards.pop_front()
				if cards.is_empty():
					var nxt := after
					after = {}
					_close()
					if nxt.has("win"):
						merchant = nxt.get("merchant", merchant)
						_open(nxt["win"])
				else:
					Sfx.play("open"); _render()
		"event":
			var ev: Dictionary = Game.p(who)["event"]
			if ev.is_empty():
				_close(); return
			var nopt := 2 if String(ev["b"]) != "" else 1
			if up or down or lr != 0:
				sel = wrapi(sel + 1, 0, nopt); Sfx.play("click"); _render()
			if use:
				var out := Game.resolve_event(who, sel)
				_close()
				show_toast(out)
		"tandyr":
			if use:
				if Game.can_buy_tandyr(who):
					Game.buy_tandyr(who)
					world.refresh()
					_close()
				else:
					Sfx.play("nope")
					show_toast("Не хватает %d монет." % maxi(0, Game.goal - Game.cash(who)) if not Game.p(who)["tandyr"] else "Ваш тандыр уже куплен!")
			if close or _pressed("map"):
				_close()


# ---------- взаимодействие ----------
func _interact(s: Dictionary) -> void:
	match String(s["kind"]):
		"merchant":
			merchant = s["id"]
			var md: Dictionary = D.MERCHANTS[merchant]
			world.merchant_say(merchant, "Сәлем!")
			if merchant == "camel":
				_open("caravan")
				return
			whisper = ""
			var pl := Game.p(who)
			if int(pl["told"]) != int(pl["visit"]) and Game.rng.randf() < 0.6:
				pl["told"] = int(pl["visit"])
				var r := Game.hear(who, "купец", "", md["goods"])
				if not r.is_empty():
					whisper = String(r["text"])
					world.merchant_say(merchant, "Слышал новость?..")
			for g in md["goods"]:
				var key := "%d:%s" % [who, g]
				if not Game.seen_goods.has(key) and Game.markets[pl["city"]][g]["avail"]:
					Game.seen_goods[key] = true
					cards.append({"title": "Новый товар: %s (%s)" % [D.GOODS[g]["name"], D.GOODS[g]["kz"]], "lines": [D.GOODS[g]["desc"], D.GOODS[g]["hist"]], "col": D.GOODS[g]["col"]})
			if whisper != "" and not Game.seen_goods.has("%d:t:news" % who):
				Game.seen_goods["%d:t:news" % who] = true
				cards.append({"title": D.TOPICS["news"]["title"], "lines": D.TOPICS["news"]["lines"], "col": U.SAFFRON})
			if not Game.seen_goods.has("%d:t:bazaar" % who):
				Game.seen_goods["%d:t:bazaar" % who] = true
				cards.append({"title": D.TOPICS["bazaar"]["title"], "lines": D.TOPICS["bazaar"]["lines"], "col": U.SAFFRON})
			if cards.is_empty():
				_open("trade")
			else:
				after = {"win": "trade", "merchant": merchant}
				_open("info")
		"landmark":
			var lm: Dictionary = D.CITIES[world.city]["landmarks"][int(s["id"])]
			cards.append({"title": lm["title"], "lines": [lm["text"]], "col": Color("#c2653b")})
			_open("info")
		"tavern":
			var got: Array = []
			for i in 3:
				var r := Game.hear(who, "чайхана")
				if r.is_empty():
					break
				got.append(r)
			if got.is_empty():
				cards.append({"title": "Чайхана", "lines": ["Чайханщик наливает чай: «Свежих новостей нет. Загляни позже — купцы приходят каждый день»."], "col": U.SAFFRON})
			for r in got:
				cards.append({"title": "Слух в чайхане: %s" % r["title"], "lines": ["«%s»" % r["text"], "Правда это или нет — неизвестно. Слух записан в дневник (%s)." % keyname["diary"]], "col": U.CRIMSON})
			_open("info")
			_topic("news")   # справка о новостях — после самих слухов
		"caravan":
			_open("map")
		"tandyr":
			_open("tandyr")
		"partner":
			_open("swap")


func _city_card(c: String) -> void:
	Game.visited["%d:%s" % [who, c]] = true
	var cd: Dictionary = D.CITIES[c]
	var lines: Array = cd["hist"].duplicate()
	cards.append({"title": "%s (%s)" % [cd["name"], cd["ru"]], "lines": lines, "col": U.CRIMSON})
	if win == "":
		_open("info")


func _open(w: String) -> void:
	win = w
	sel = 0
	qty = 0
	hag = {}
	if w == "swap":
		Game.offer_open(who)
	Sfx.play("info" if w in ["info"] else ("event" if w == "event" else "open"))
	_render()


func _close() -> void:
	if win == "swap" and Game.offer_active() and Game.offer_empty():
		Game.offer = {}
	if win == "trade" and not hag.is_empty():
		Game.drop_counter(who)
	win = ""
	hag = {}
	U.clear(win_root)
	Sfx.play("click")


func _trade_rows() -> Array:
	return D.MERCHANTS[merchant]["goods"]


func _dests() -> Array:
	var here: String = Game.p(who)["city"]
	var out: Array = []
	for c in D.CITY_ORDER:
		if c != here or Game.traveling(who):
			out.append(c)
	return out


func _cargo_list() -> Array:
	var out: Array = []
	for g in D.GOOD_ORDER:
		if int(Game.p(who)["cargo"][g]) > 0:
			out.append(g)
	return out


func _why_cant_buy(g: String) -> String:
	var c: String = Game.p(who)["city"]
	var m: Dictionary = Game.markets[c][g]
	if not m["avail"] or int(m["stock"]) <= 0:
		return "Этого товара на рынке нет."
	if Game.fit(who, g) <= 0:
		return "Сумы полны: свободно %d ед., а «%s» занимает %d." % [Game.cap(who) - Game.used(who), D.GOODS[g]["name"], D.GOODS[g]["u"]]
	return "Не хватает денег."


func _trade_do(rows: Array) -> void:
	var g: String = rows[sel]
	if qty == 0:
		show_toast("Выберите количество: влево — продать, вправо — купить")
		Sfx.play("nope")
		return
	var err2 := Game.buy(who, g, qty) if qty > 0 else Game.sell(who, g, -qty)
	if err2 != "":
		show_toast(err2); Sfx.play("nope")
	else:
		world.merchant_say(merchant, "Рахмет!")
		world.refresh()
	qty = 0
	_render()


# ---------- торг ----------
func _haggle_start(rows: Array) -> void:
	var g: String = rows[sel]
	if qty == 0:
		show_toast("Сначала выберите количество, потом торгуйтесь")
		Sfx.play("nope"); return
	if not Game.can_haggle(who, g, "buy" if qty > 0 else "sell"):
		show_toast("Вы уже торговались за этот товар — торговец больше не уступит")
		Sfx.play("nope"); return
	hag = {"g": g, "qty": qty, "pct": 90 if qty > 0 else 110, "stage": "offer", "say": ""}
	Sfx.play("open")
	_render()


func _haggle_offer() -> int:
	var c: String = Game.p(who)["city"]
	return int(round(Game.quote(c, hag["g"], hag["qty"]) * hag["pct"] / 100.0))


func _haggle_input(lr: int, use: bool, back: bool) -> void:
	match String(hag["stage"]):
		"offer":
			if lr != 0:
				var buy: bool = int(hag["qty"]) > 0
				var lo := 70 if buy else 100
				var hi := 100 if buy else 130
				var np := clampi(int(hag["pct"]) + lr * 5, lo, hi)
				if np != int(hag["pct"]):
					hag["pct"] = np; Sfx.play("click"); _render()
			if use:
				var res := Game.haggle(who, hag["g"], hag["qty"], _haggle_offer())
				match String(res["res"]):
					"accept":
						hag["stage"] = "done"
						hag["say"] = "«По рукам! Договорились на %d.»" % res["price"]
						world.merchant_say(merchant, "По рукам!")
						world.refresh()
						qty = 0
					"counter":
						hag["stage"] = "counter"
						hag["price"] = res["price"]
						hag["say"] = "«Нет-нет, дорогой! Давай за %d — и по рукам.»" % res["price"]
						world.merchant_say(merchant, "Давай за %d!" % res["price"])
					"refuse":
						hag["stage"] = "done"
						hag["say"] = "«Смеёшься надо мной? Цена прежняя: %d.»" % res["price"]
						world.merchant_say(merchant, "Нет уж!")
						Sfx.play("nope")
					_:
						hag["stage"] = "done"
						hag["say"] = String(res.get("text", ""))
						Sfx.play("nope")
				_render()
			elif back:
				hag = {}; _render()
		"counter":
			if use:
				var err := Game.accept_counter(who)
				hag["stage"] = "done"
				hag["say"] = "Сделка по встречной цене: %d." % hag["price"] if err == "" else err
				if err == "":
					world.merchant_say(merchant, "Рахмет!")
					world.refresh()
					qty = 0
				_render()
			elif back:
				Game.drop_counter(who)
				hag["stage"] = "done"
				hag["say"] = "Вы отказались. Можно купить по обычной цене."
				_render()
		"done":
			if use or back or lr != 0:
				hag = {}; _render()


# ---------- обмен ----------
func _swap_rows() -> Array:
	var other := 3 - who
	var rows: Array = []
	if not Game.offer_active():
		return [["ok"], ["cancel"]]
	for g in D.GOOD_ORDER:
		if int(Game.p(who)["cargo"][g]) > 0 or int(Game.offer["items"][who - 1][g]) > 0:
			rows.append([who, g])
	rows.append([who, "money"])
	for g in D.GOOD_ORDER:
		if int(Game.p(other)["cargo"][g]) > 0 or int(Game.offer["items"][other - 1][g]) > 0:
			rows.append([other, g])
	rows.append([other, "money"])
	rows.append(["ok"])
	rows.append(["cancel"])
	return rows


func _swap_input(up: bool, down: bool, lr: int, use: bool, close: bool) -> void:
	var rows := _swap_rows()
	if up or down:
		sel = wrapi(sel + (1 if down else -1), 0, rows.size()); Sfx.play("click"); _render()
	var row: Array = rows[clampi(sel, 0, rows.size() - 1)]
	if lr != 0 and row.size() == 2:
		var step := 1
		if row[1] == "money":
			step = 50 if _hold > 8 else 10
		var err := Game.offer_edit(who, int(row[0]), row[1], lr * step)
		if err != "":
			if _rep >= 0.3:
				show_toast(err); Sfx.play("nope")
		else:
			Sfx.play("click")
		_render()
	if use:
		if row[0] is String and row[0] == "ok":
			var err2 := Game.offer_confirm(who, _seen_ver)
			if err2 != "":
				show_toast(err2); Sfx.play("nope"); _render()
			else:
				Sfx.play("buy")
				if not Game.offer_active():
					_close()
					world.refresh()
				else:
					_render()
		elif row[0] is String and row[0] == "cancel":
			Game.offer_cancel(who)
			_close()
	if close:
		_close()


# ---------- окна ----------
func _window(title: String, width := 600.0) -> VBoxContainer:
	U.clear(win_root)
	var p := U.panel("panel", 14)
	p.custom_minimum_size = Vector2(minf(width, size.x - 12), 0)
	win_root.add_child(p)
	var v := U.vbox(5)
	p.add_child(v)
	var t := U.pix(title, 16, U.CRIMSON.darkened(0.25), true)
	v.add_child(t)
	return v


func _render() -> void:
	match win:
		"trade": _render_trade()
		"caravan": _render_caravan()
		"map": _render_map()
		"bag": _render_bag()
		"info": _render_info()
		"event": _render_event()
		"tandyr": _render_tandyr()
		"diary": _render_diary()
		"swap": _render_swap()
	_fit()
	call_deferred("_fit")


## Окно по размеру содержимого и по центру (перенос строк считается после раскладки).
func _fit() -> void:
	for c in win_root.get_children():
		(c as Control).reset_size()
		c.position = Vector2((size.x - c.size.x) / 2, maxf(4.0, minf(132.0, size.y - c.size.y - 6))).floor()


func _keys_line(parts: Array) -> Label:
	return U.label(" · ".join(parts), 14, U.INK_L, null, true)


func _render_trade() -> void:
	var md: Dictionary = D.MERCHANTS[merchant]
	var c: String = Game.p(who)["city"]
	var v := _window("%s — %s" % [md["title"], md["sub"]])
	if whisper != "":
		v.add_child(U.label("Купец шепчет: «%s»" % whisper, 14, U.CRIMSON.darkened(0.2), U.BOLD, true))
	else:
		v.add_child(U.label(md["hello"], 14, U.INK_L, null, true))
	v.add_child(U.label("Ваши деньги: %d · место в сумах: %d / %d" % [Game.cash(who), Game.used(who), Game.cap(who)], 15, U.INK, U.BOLD))
	var head := U.hbox(4)
	for col in [["Товар", 196], ["Купить", 70], ["Продать", 72], ["Рынок", 64], ["У вас", 60]]:
		var l := U.label(col[0], 14, U.INK_L, U.BOLD)
		l.custom_minimum_size.x = col[1]
		head.add_child(l)
	v.add_child(head)
	var rows := _trade_rows()
	sel = clampi(sel, 0, rows.size() - 1)
	for i in rows.size():
		var g: String = rows[i]
		var m: Dictionary = Game.markets[c][g]
		var r := U.row(i == sel, 4)
		var h := U.hbox(4)
		r.add_child(h)
		var nm := U.hbox(6)
		nm.custom_minimum_size.x = 196
		nm.add_child(U.gicon(g, 2))
		var nv := U.vbox(0)
		nv.add_child(U.label(D.GOODS[g]["name"], 16, U.INK, U.BOLD))
		var left := Game.order_left(c, g)
		var em := Game.event_mult(c, g)
		if left > 0:
			nv.add_child(U.label("заказ: ещё %d" % left, 13, U.CRIMSON, U.BOLD))
		elif absf(em - 1.0) > 0.05:
			nv.add_child(U.label("событие! цена ×%.1f" % em, 13, U.CRIMSON if em > 1 else U.GOOD, U.BOLD))
		else:
			nv.add_child(U.label("%s · %d ед." % [D.GOODS[g]["kz"], D.GOODS[g]["u"]], 13, U.INK_L))
		nm.add_child(nv)
		h.add_child(nm)
		var avail: bool = m["avail"] and int(m["stock"]) > 0
		var cells := [str(Game.buy_price(c, g)) if avail else "нет", str(Game.sell_price(c, g)), str(m["stock"]) if m["avail"] else "—", str(Game.p(who)["cargo"][g])]
		var widths := [70, 72, 64, 60]
		for k in 4:
			var l := U.label(cells[k], 16, U.INK if k != 1 else U.GOOD.darkened(0.1), U.BOLD if k < 2 else null)
			l.custom_minimum_size.x = widths[k]
			h.add_child(l)
		v.add_child(r)
	var g: String = rows[sel]
	var m2: Dictionary = Game.markets[c][g]
	var deal := U.panel("row", 10)
	var dv := U.vbox(4)
	deal.add_child(dv)
	if not hag.is_empty():
		_render_haggle(dv)
		v.add_child(deal)
		return
	if qty > 0:
		dv.add_child(U.label("◀ ▶  Купить %d × %s за %d монет" % [qty, D.GOODS[g]["name"], Game.quote(c, g, qty)], 17, U.BAD, U.BOLD))
	elif qty < 0:
		dv.add_child(U.label("◀ ▶  Продать %d × %s за %d монет" % [-qty, D.GOODS[g]["name"], Game.quote(c, g, qty)], 17, U.GOOD, U.BOLD))
	else:
		dv.add_child(U.label("◀ влево — продать · вправо — купить ▶", 16, U.INK, U.BOLD))
	if not m2["avail"]:
		dv.add_child(U.label("Здесь этот товар пока не продают. Привезите его — и купцы начнут им торговать (%d/%d)." % [m2["imported"], D.IMPORT_TO_UNLOCK], 14, U.INK_L, null, true))
	var why := price_reason(c, g)
	if why != "":
		dv.add_child(U.label(why, 14, U.INK, null, true))
	var left2 := Game.order_left(c, g)
	if left2 > 0:
		var o: Dictionary = Game.orders[c]
		dv.add_child(U.label("Заказ города: нужно ещё %d шт. — премия %d (весь заказ: %s)" % [left2, o["bonus"], Game.order_text(c)], 14, U.CRIMSON, U.BOLD, true))
	dv.add_child(U.label("%s Обычная цена: %d. Занимает %d ед. Можно купить ещё: %d." % [D.GOODS[g]["desc"], D.GOODS[g]["price"], D.GOODS[g]["u"], Game.max_buy(who, g)], 14, U.INK_L, null, true))
	v.add_child(deal)
	var hk := ""
	if qty != 0:
		hk = "%s — поторговаться" % keyname["map"] if Game.can_haggle(who, g, "buy" if qty > 0 else "sell") else "торг уже был"
	var parts := ["%s — товар" % keyname["ud"], "◀ ▶ — количество", "%s — сделка" % keyname["use"]]
	if hk != "":
		parts.append(hk)
	parts.append("%s — закрыть" % keyname["bag"])
	v.add_child(_keys_line(parts))


func _render_haggle(dv: VBoxContainer) -> void:
	var c: String = Game.p(who)["city"]
	var g: String = hag["g"]
	var q: int = int(hag["qty"])
	var market := Game.quote(c, g, q)
	var buying := q > 0
	dv.add_child(U.label("Торг: %s %d × %s" % ["покупаете" if buying else "продаёте", absi(q), D.GOODS[g]["name"]], 17, U.CRIMSON.darkened(0.2), U.BOLD))
	match String(hag["stage"]):
		"offer":
			dv.add_child(U.label("Рыночная цена сделки: %d монет" % market, 15, U.INK))
			dv.add_child(U.label("Ваша цена:  ◀ %d%% ▶  =  %d монет" % [hag["pct"], _haggle_offer()], 18, U.INK, U.BOLD))
			dv.add_child(U.label("Попытка одна. Слишком жадное предложение торговец сразу отклонит, умеренное — может принять или назвать свою цену.", 14, U.INK_L, null, true))
			dv.add_child(_keys_line(["◀ ▶ — цена", "%s — предложить" % keyname["use"], "%s — назад" % keyname["bag"]]))
		"counter":
			dv.add_child(U.label(hag["say"], 17, U.INK, U.BOLD, true))
			dv.add_child(U.label("Рыночная цена была %d." % market, 14, U.INK_L))
			dv.add_child(_keys_line(["%s — согласиться" % keyname["use"], "%s — отказаться" % keyname["bag"]]))
		"done":
			dv.add_child(U.label(hag["say"], 17, U.INK, U.BOLD, true))
			dv.add_child(_keys_line(["%s — дальше" % keyname["use"]]))


func _render_caravan() -> void:
	var md: Dictionary = D.MERCHANTS["camel"]
	var pl := Game.p(who)
	var v := _window("%s — %s" % [md["title"], md["sub"]], 600)
	v.add_child(U.label(md["hello"], 14, U.INK_L, null, true))
	v.add_child(U.label("Ваши деньги: %d" % Game.cash(who), 16, U.INK, U.BOLD))
	var ac := Game.upgrade_cost(who, "armor")
	var bc := Game.upgrade_cost(who, "bags")
	var items := [
		["camel", "Верблюд (түйе) — %d монет" % D.CAMEL_PRICE, "+%d ед. к вместимости. Сейчас верблюдов: %d из %d." % [D.CAMEL_CAP, pl["camels"], D.MAX_CAMELS]],
		["star", "Защита каравана — уровень %d/2" % pl["armor"], ("Цена %d. Прочность %d → %d попаданий стрел. Щиты и кожаные попоны на верблюдах." % [ac, Game.max_hp(who), D.ARMOR_HP[int(pl["armor"]) + 1]]) if ac > 0 else "Максимум: караван выдержит %d попаданий." % Game.max_hp(who)],
		["box", "Торговые сумы — уровень %d/2" % pl["bags"], ("Цена %d. Вместимость %d → %d ед. Большие вьюки на верблюдах." % [bc, Game.cap(who), Game.cap(who) + 5]) if bc > 0 else "Максимум: самые большие сумы, вместимость %d." % Game.cap(who)],
	]
	for i in items.size():
		var r := U.row(i == sel, 6)
		var h := U.hbox(10)
		r.add_child(h)
		h.add_child(U.gicon(items[i][0], 3))
		var tv := U.vbox(0)
		tv.add_child(U.label(items[i][1], 16, U.INK, U.BOLD))
		var dl := U.label(items[i][2], 14, U.INK_L, null, true)
		dl.custom_minimum_size.x = 440
		tv.add_child(dl)
		h.add_child(tv)
		v.add_child(r)
	v.add_child(U.label("Прочность каравана сейчас: %d из %d · вместимость: %d" % [pl["hp"], Game.max_hp(who), Game.cap(who)], 14, U.INK))
	v.add_child(_keys_line(["%s — выбор" % keyname["ud"], "%s — купить" % keyname["use"], "%s — закрыть" % keyname["bag"]]))


func _render_map() -> void:
	var ds := _dests()
	sel = clampi(sel, 0, ds.size() - 1)
	var dest: String = ds[sel]
	var v := _window("Карта караванных путей", 620)
	var mv := MapView.new()
	mv.who = who
	mv.custom_minimum_size = Vector2(minf(596, size.x - 36), 262)
	mv.dest = dest
	var here: String = Game.p(who)["city"]
	var tr := Game.traveling(who)
	v.add_child(mv)
	if not tr:
		var r := Game.route(here, dest)
		mv.path = r["path"]
		var cost := Game.travel_cost(who, r["days"])
		var names: Array = []
		for c in r["path"]:
			names.append(D.CITIES[c]["name"])
		v.add_child(U.label("%s → %s" % [D.CITIES[here]["name"], D.CITIES[dest]["name"]], 18, U.INK, U.BOLD))
		v.add_child(U.label("Путь: %s · %d км · %d дн. · %d монет · риск: %s" % [" → ".join(names), r["km"], r["days"], cost, Game.risk_name(r["km"])], 14, U.INK, null, true))
	else:
		v.add_child(U.label("Караван в пути. Ниже — то, что вы знаете о городе %s." % D.CITIES[dest]["name"], 14, U.INK))
	var od: Dictionary = Game.orders.get(dest, {})
	if not od.is_empty():
		v.add_child(U.label("Заказ города: %s → премия %d%s" % [Game.order_text(dest), od["bonus"], " · большой, везите вдвоём" if od["big"] else ""], 14, U.CRIMSON, U.BOLD, true))
	var kn: Dictionary = Game.diary(who).get(dest, {})
	if kn.is_empty():
		v.add_child(U.label("Вы ещё не были в городе %s: цен в дневнике нет. Подсказка: восток богат шёлком, запад — пряностями." % D.CITIES[dest]["name"], 14, U.INK_L, null, true))
	else:
		var mine: Array = []
		for g in _cargo_list():
			mine.append("%s ×%d → %d" % [D.GOODS[g]["name"], Game.p(who)["cargo"][g], kn["sell"][g]])
		v.add_child(U.label("По дневнику (день %d): ваш груз там: %s" % [kn["day"], ", ".join(mine) if not mine.is_empty() else "груза нет"], 14, U.INK, null, true))
	for r2 in Game.heard_list(who):
		if r2["city"] == dest:
			v.add_child(U.label("Слух: «%s»" % r2["text"], 14, U.CRIMSON.darkened(0.25), null, true))
			break
	v.add_child(_keys_line(["◀ ▶ — город", "%s — в путь" % keyname["use"], "%s — закрыть" % keyname["map"]]))


func _render_bag() -> void:
	var pl := Game.p(who)
	var v := _window("Караван игрока %d" % who, 610)
	v.add_child(U.label("Деньги: %d · Верблюдов: %d · Сумы: %d / %d ед. · Прочность: %d / %d · Защита %d/2 · Сумы %d/2" % [Game.cash(who), pl["camels"], Game.used(who), Game.cap(who), pl["hp"], Game.max_hp(who), pl["armor"], pl["bags"]], 14, U.INK, U.BOLD, true))
	var cg := _cargo_list()
	if cg.is_empty():
		v.add_child(U.label("Караван пуст. Купите товар там, где он дёшев, и везите туда, где он дорог.", 14, U.INK_L, null, true))
	else:
		sel = clampi(sel, 0, cg.size() - 1)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 2)
		for i in cg.size():
			var g: String = cg[i]
			var r := U.row(i == sel, 3)
			var h := U.hbox(6)
			r.add_child(h)
			h.add_child(U.gicon(g, 2))
			var l := U.label("%s × %d" % [D.GOODS[g]["name"], pl["cargo"][g]], 15, U.INK, U.BOLD)
			l.custom_minimum_size.x = 220
			h.add_child(l)
			grid.add_child(r)
		v.add_child(grid)
		v.add_child(U.label("%s — история выбранного товара" % keyname["use"], 14, U.INK_L))
	var cp := U.panel("row", 10)
	var cv := U.vbox(4)
	cp.add_child(cv)
	var gh := U.hbox(8)
	if pl["tandyr"]:
		gh.add_child(U.label("Ваш Алтын тандыр уже куплен! Помогите компаньону обменом (%s)." % keyname["swap"], 15, U.GOOD, U.BOLD, true))
	else:
		gh.add_child(U.label("Алтын тандыр: %d / %d" % [Game.cash(who), Game.goal], 15, U.INK, U.BOLD))
		gh.add_child(U.bar(float(Game.cash(who)) / Game.goal, U.GOLD, 160, 16))
	cv.add_child(gh)
	var lv: Array = []
	for c in D.CITY_ORDER:
		lv.append("%s %s" % [D.CITIES[c]["name"], "★".repeat(Game.city_level(c) + 1) + "☆".repeat(2 - Game.city_level(c))])
	cv.add_child(U.label("Города: " + " · ".join(lv), 13, U.INK, null, true))
	v.add_child(cp)
	v.add_child(U.label("Заказы городов (засчитывается товар от любого из вас)", 15, U.INK, U.BOLD))
	var shown := 0
	for c2 in D.CITY_ORDER:
		var o2: Dictionary = Game.orders.get(c2, {})
		if o2.is_empty() or shown >= 5:
			continue
		if not Game.diary(who).has(c2) and not o2["big"]:
			continue
		shown += 1
		v.add_child(U.label("%s: %s → %d%s" % [D.CITIES[c2]["name"], Game.order_text(c2), o2["bonus"], " (вдвоём)" if o2["big"] else ""], 14, U.CRIMSON.darkened(0.15) if o2["big"] else U.INK, null, true))
	v.add_child(_keys_line(["%s — закрыть" % keyname["bag"], "%s — дневник цен" % keyname["diary"], "%s — обмен" % keyname["swap"]]))


func _render_diary() -> void:
	var dia := Game.diary(who)
	var here: String = "" if Game.traveling(who) else String(Game.p(who)["city"])
	var v := _window("Торговый дневник игрока %d" % who, 624)
	v.add_child(U.label("Последние известные вам цены: %s ◀ ▶" % ("ПОКУПКИ (сколько платить)" if diary_mode == 0 else "ПРОДАЖИ (сколько дадут)"), 15, U.INK, U.BOLD))
	var grid := GridContainer.new()
	grid.columns = 1 + D.CITY_ORDER.size()
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 2)
	grid.add_child(U.label("Товар", 13, U.INK_L, U.BOLD))
	for c in D.CITY_ORDER:
		var nm := String(D.CITIES[c]["name"])
		var l := U.label(nm.substr(0, 6) + ("." if nm.length() > 6 else ""), 13, U.CRIMSON.darkened(0.2) if c == here else U.INK, U.BOLD)
		l.custom_minimum_size.x = 52
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(l)
	grid.add_child(U.label("день", 12, U.INK_L))
	for c in D.CITY_ORDER:
		var dl := U.label("д.%d" % dia[c]["day"] if dia.has(c) else "—", 12, U.INK_L)
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(dl)
	var key := "buy" if diary_mode == 0 else "sell"
	for g in D.GOOD_ORDER:
		var best := -1
		var best_c := ""
		for c in D.CITY_ORDER:
			if dia.has(c):
				var pr: int = int(dia[c][key][g])
				if pr > 0 and (best < 0 or (pr < best if diary_mode == 0 else pr > best)):
					best = pr; best_c = c
		var gh := U.hbox(3)
		gh.add_child(U.gicon(g, 1))
		var gl := U.label(SHORT.get(g, String(D.GOODS[g]["name"])), 13, U.INK, U.BOLD)
		gl.custom_minimum_size.x = 74
		gh.add_child(gl)
		grid.add_child(gh)
		for c in D.CITY_ORDER:
			var txt := "?"
			var col := U.INK_L
			if dia.has(c):
				var pr2: int = int(dia[c][key][g])
				txt = str(pr2) if pr2 > 0 else "нет"
				col = U.INK
				if c == best_c:
					col = U.GOOD if diary_mode == 0 else Color("#b06a00")
			var cl := U.label(txt, 14, col, U.BOLD if c == best_c else null)
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			grid.add_child(cl)
	v.add_child(grid)
	v.add_child(U.label("Зелёным — где дешевле всего купить, оранжевым — где дороже всего продать. «?» — вы там ещё не были. Цены меняются: старые записи могут устареть.", 13, U.INK_L, null, true))
	var hl := Game.heard_list(who)
	v.add_child(U.label("Слухи, которые вы слышали (%d):" % hl.size(), 15, U.INK, U.BOLD))
	if hl.is_empty():
		v.add_child(U.label("Пока ни одного. Слухи рассказывают в чайхане, купцы на базаре и встречные караваны.", 14, U.INK_L, null, true))
	for r in hl.slice(0, 3):
		v.add_child(U.label("• д.%d · %s: «%s»" % [r["day"], D.CITIES[r["city"]]["name"], r["text"]], 13, U.INK, null, true))
	v.add_child(_keys_line(["◀ ▶ — покупка/продажа", "%s — закрыть" % keyname["diary"]]))


func _render_swap() -> void:
	var other := 3 - who
	var v := _window("Обмен с игроком %d" % other, 600)
	if not Game.offer_active():
		v.add_child(U.label("Предложения нет.", 15, U.INK))
		v.add_child(_keys_line(["%s — закрыть" % keyname["bag"]]))
		return
	_seen_ver = int(Game.offer["ver"])
	v.add_child(U.label("Вы можете быть в разных городах: товары и монеты передают гонцы. Обмен пройдёт, только когда согласятся оба.", 13, U.INK_L, null, true))
	var rows := _swap_rows()
	sel = clampi(sel, 0, rows.size() - 1)
	var last_side := 0
	for i in rows.size():
		var row: Array = rows[i]
		if row.size() == 2 and int(row[0]) != last_side:
			last_side = int(row[0])
			v.add_child(U.label("Вы отдаёте:" if last_side == who else "Вы получаете от игрока %d:" % other, 15, U.INK, U.BOLD))
		var r := U.row(i == sel, 3)
		var h := U.hbox(8)
		r.add_child(h)
		if row.size() == 2:
			var side: int = int(row[0])
			var g: String = row[1]
			var have: int = Game.cash(side) if g == "money" else int(Game.p(side)["cargo"][g])
			var n: int = int(Game.offer["money"][side - 1]) if g == "money" else int(Game.offer["items"][side - 1][g])
			h.add_child(U.gicon("coin" if g == "money" else g, 1))
			var l := U.label("Монеты" if g == "money" else String(D.GOODS[g]["name"]), 15, U.INK, U.BOLD)
			l.custom_minimum_size.x = 170
			h.add_child(l)
			h.add_child(U.label("◀ %d ▶" % n, 16, U.CRIMSON.darkened(0.2) if n > 0 else U.INK, U.BOLD))
			h.add_child(U.label("  есть: %d" % have, 13, U.INK_L))
		elif row[0] == "ok":
			var mine_ok: bool = Game.offer["ok"][who - 1]
			h.add_child(U.label("✔ Согласен на обмен" + (" (вы уже согласны)" if mine_ok else ""), 16, U.GOOD, U.BOLD))
		else:
			h.add_child(U.label("✖ Отменить предложение", 16, U.BAD, U.BOLD))
		v.add_child(r)
	var st := U.panel("row", 8)
	var sv2 := U.vbox(2)
	st.add_child(sv2)
	sv2.add_child(U.label("Игрок 1 отдаёт: %s" % Game.offer_side_text(1), 14, U.INK, null, true))
	sv2.add_child(U.label("Игрок 2 отдаёт: %s" % Game.offer_side_text(2), 14, U.INK, null, true))
	var oks: Array = []
	for n2 in [1, 2]:
		oks.append("игрок %d: %s" % [n2, "✔ согласен" if Game.offer["ok"][n2 - 1] else "ждём согласия"])
	sv2.add_child(U.label("Предложение №%d · %s" % [Game.offer["ver"], " · ".join(oks)], 14, U.INK, U.BOLD))
	var chk := Game.offer_check()
	if chk != "" and not Game.offer_empty():
		sv2.add_child(U.label("⚠ " + chk, 14, U.BAD, U.BOLD, true))
	v.add_child(st)
	v.add_child(_keys_line(["%s — строка" % keyname["ud"], "◀ ▶ — сколько", "%s — выбрать" % keyname["use"], "%s — закрыть" % keyname["swap"]]))


func _render_info() -> void:
	if cards.is_empty():
		_close(); return
	var cd: Dictionary = cards[0]
	var v := _window(cd["title"], 560)
	var strip := ColorRect.new()
	strip.color = cd.get("col", Color("#c2653b"))
	strip.custom_minimum_size = Vector2(0, 5)
	v.add_child(strip)
	for line in cd["lines"]:
		var col: Color = U.INK
		if String(line).begins_with("Реконструкция"):
			col = U.INK_L
		v.add_child(U.label(line, 16, col, null, true))
	var more := " (ещё %d)" % (cards.size() - 1) if cards.size() > 1 else ""
	v.add_child(U.label("%s — дальше%s" % [keyname["use"], more], 14, U.INK_L))


func _render_event() -> void:
	var ev: Dictionary = Game.p(who)["event"]
	if ev.is_empty() or ev["id"] == "raid":
		_close(); return
	var v := _window("В пути: " + String(ev["title"]), 540)
	v.add_child(U.label(ev["text"], 16, U.INK, null, true))
	var opts := [ev["a"]]
	if String(ev["b"]) != "":
		opts.append(ev["b"])
	for i in opts.size():
		var r := U.row(i == sel, 6)
		r.add_child(U.label(("▶ " if i == sel else "   ") + String(opts[i]), 16, U.INK, U.BOLD))
		v.add_child(r)
	v.add_child(_keys_line(["%s — выбрать" % keyname["ud"], "%s — подтвердить" % keyname["use"]]))


func _render_tandyr() -> void:
	var v := _window("Алтын тандыр — ваша цель", 540)
	v.add_child(U.label("Тандыр — глиняная печь для лепёшек, её знают по всей Средней Азии. Золотой тандыр — игровой символ богатства и славы купца. У каждого из вас — свой.", 15, U.INK, null, true))
	if Game.p(who)["tandyr"]:
		v.add_child(U.label("Ваш Алтын тандыр уже куплен! Помогите компаньону: обмен (%s) работает из любого города." % keyname["swap"], 16, U.GOOD, U.BOLD, true))
	else:
		var h := U.hbox(10)
		h.add_child(U.label("%d / %d" % [Game.cash(who), Game.goal], 19, U.INK, U.BOLD))
		h.add_child(U.bar(float(Game.cash(who)) / Game.goal, U.GOLD, 260, 20))
		v.add_child(h)
		if Game.can_buy_tandyr(who):
			v.add_child(U.label("Денег хватает! %s — купить Алтын тандыр" % keyname["use"], 17, U.GOOD, U.BOLD, true))
		else:
			v.add_child(U.label("Не хватает %d монет." % (Game.goal - Game.cash(who)), 15, U.INK_L, null, true))
	var o := Game.p(3 - who)
	v.add_child(U.label("Игрок %d: %s" % [3 - who, "тандыр куплен" if o["tandyr"] else "%d / %d" % [o["money"], Game.goal]], 15, U.INK))
	v.add_child(_keys_line(["%s — закрыть" % keyname["bag"]]))


## Почему здесь такая цена: объяснение из игровой модели (см. D.REASONS).
func price_reason(c: String, g: String) -> String:
	var m: float = float(D.CITIES[c]["mult"][g])
	if m <= 0.8:
		return "Почему дёшево: " + String(D.REASONS[g]["cheap"])
	if m >= 1.25:
		return "Почему дорого: " + String(D.REASONS[g]["dear"])
	return ""
