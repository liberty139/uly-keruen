extends Control
## Половина экрана одного игрока: его SubViewport с городом, вид пути, HUD и окна (торговля, карта, караван, справки, события).

const D := preload("res://scripts/data.gd")
const U := preload("res://scripts/ui.gd")
const City := preload("res://scripts/city.gd")
const MapView := preload("res://scripts/mapview.gd")
const Hud := preload("res://scripts/hud.gd")
const Road := preload("res://scripts/road.gd")

var who := 1
var acts := {}
var keyname := {}
var svc: SubViewportContainer
var sv: SubViewport
var world: Node2D
var travel: Control
var road: Control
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
var _rep := 0.0
var _built := ""
var _dirty := false
var shake_t := 0.0


func setup(n: int) -> void:
	who = n
	var pre := "p%d_" % n
	for a in ["up", "down", "left", "right", "use", "bag", "map"]:
		acts[a] = pre + a
	keyname = {"use": "E", "bag": "Tab", "map": "M", "move": "WASD"} if n == 1 else {"use": "Enter", "bag": "Правый Shift", "map": "P", "move": "Стрелки"}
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
	# вид пути
	travel = MapView.new()
	travel.who = n
	travel.travel_mode = true
	travel.set_anchors_preset(Control.PRESET_FULL_RECT)
	travel.offset_top = 290; travel.offset_left = 8; travel.offset_right = -8; travel.offset_bottom = -70
	travel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	travel.visible = false
	add_child(travel)
	road = Road.new()
	road.who = n
	road.set_anchors_preset(Control.PRESET_TOP_WIDE)
	road.offset_top = 130; road.offset_bottom = 284; road.offset_left = 8; road.offset_right = -8
	road.mouse_filter = Control.MOUSE_FILTER_IGNORE
	road.visible = false
	add_child(road)
	travel_info = U.label("", 15, U.INK, U.BOLD, true)
	var tp := U.panel("panel", 10)
	tp.name = "TravelPanel"
	tp.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tp.offset_top = -66; tp.offset_left = 8; tp.offset_right = -8; tp.offset_bottom = -6
	tp.add_child(travel_info)
	tp.visible = false
	add_child(tp)
	# HUD (рисуется сам, см. hud.gd)
	hud = Hud.new()
	add_child(hud)
	hud.setup(self, n)
	toast_box = U.panel("toast", 10)
	toast_lbl = U.label("", 14, U.CREAM, U.BOLD, true)
	toast_lbl.custom_minimum_size = Vector2(360, 0)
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
	Game.toast.connect(func(text: String, w: int): if w == 0 or w == who: show_toast(text))
	_sync_view()
	if not Game.visited.has("%d:%s" % [who, Game.p(who)["city"]]):
		_city_card(Game.p(who)["city"])


# ---------- вид: город или дорога ----------
func _sync_view() -> void:
	var tr := Game.traveling(who)
	svc.visible = not tr
	travel.visible = tr
	road.visible = tr
	get_node("TravelPanel").visible = tr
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


func _on_grew(c: String, lv: int) -> void:
	if not Game.traveling(who) and Game.p(who)["city"] == c:
		world.build(c)
		Sfx.play("grow")
	show_toast("Базар города %s вырос до уровня %d!" % [D.CITIES[c]["name"], lv])


func _on_unlock(c: String, g: String) -> void:
	if not Game.traveling(who) and Game.p(who)["city"] == c:
		world.build(c)
	if Game.p(who)["city"] == c or who == 1:
		Sfx.play("grow")
	show_toast("%s: теперь здесь продают «%s»!" % [D.CITIES[c]["name"], D.GOODS[g]["name"]])


func _on_event(n: int, ev: Dictionary) -> void:
	if n != who:
		return
	shake_t = 0.45
	_open("event")


## Заказ выполнен: тому, кто закрыл, — справка «почему городу это было нужно», второму — уведомление.
func _on_order_done(c: String, o: Dictionary, n: int) -> void:
	var got: Array = []
	for g in o["total"]:
		got.append("%s ×%d" % [D.GOODS[g]["name"], o["total"][g]])
	var both: bool = int(o["by"][0]) > 0 and int(o["by"][1]) > 0
	if n == who:
		cards.append({"title": "Заказ выполнен: %s" % D.CITIES[c]["name"],
			"lines": ["Привезли: %s. Премия +%d в казну%s." % [", ".join(got), o["bonus"], " — заказ закрыли вдвоём" if both else ""], o["why"],
				"Новый заказ города: %s." % Game.order_text(c)], "col": U.GOLD})
		if win == "" or win == "trade":
			if win == "trade":
				after = {"win": "trade", "merchant": merchant}
			_open("info")
	else:
		show_toast("Заказ города %s выполнен: +%d в казну!" % [D.CITIES[c]["name"], o["bonus"]])


func show_toast(text: String) -> void:
	toast_lbl.text = text
	toast_box.visible = true
	toast_t = 3.0


# ---------- кадр ----------
func _process(delta: float) -> void:
	if Game.players.is_empty():
		return
	var tr := Game.traveling(who)
	if tr != travel.visible:
		_sync_view()
	if toast_t > 0.0:
		toast_t -= delta
		toast_box.visible = toast_t > 0.0
		toast_box.modulate.a = clampf(toast_t * 2.0, 0.0, 1.0)
		toast_box.position = Vector2(roundf((size.x - toast_box.size.x) / 2), 134)
	if shake_t > 0.0:
		shake_t -= delta
		var k := shake_t * 14.0
		var j := Vector2(randf_range(-k, k), randf_range(-k, k)).round() if shake_t > 0.0 else Vector2.ZERO
		travel.jolt = j
		road.jolt = j
	var pl := Game.p(who)
	if tr:
		var t: Dictionary = pl["travel"]
		var d := mini(int(float(t["t"]) * int(t["days"])) + 1, int(t["days"]))
		travel_info.text = "В пути: %s → %s · день %d из %d · %d км\nКараван идёт сам. %s — караван и компания" % [D.CITIES[t["from"]]["name"], D.CITIES[t["to"]]["name"], d, t["days"], t["km"], keyname["bag"]]
	world.input_on = win == "" and not tr
	if _dirty:
		_dirty = false
		if win in ["trade", "map", "bag", "tandyr", "give"]:
			_render()
	_handle_input(delta)


func _pressed(a: String) -> bool:
	return Input.is_action_just_pressed(acts[a])


func _handle_input(delta: float) -> void:
	if win == "":
		if Game.traveling(who):
			if _pressed("bag"): _open("bag")
			elif _pressed("map"): _open("map")
			return
		if _pressed("use") and not world.near.is_empty():
			_interact(world.near)
		elif _pressed("bag"):
			_open("bag")
		elif _pressed("map"):
			_open("map")
		return
	var up := _pressed("up")
	var down := _pressed("down")
	var lr := 0
	if _pressed("left"): lr = -1; _rep = 0.35
	elif _pressed("right"): lr = 1; _rep = 0.35
	elif Input.is_action_pressed(acts["left"]) or Input.is_action_pressed(acts["right"]):
		_rep -= delta
		if _rep <= 0.0:
			_rep = 0.06
			lr = -1 if Input.is_action_pressed(acts["left"]) else 1
	var use := _pressed("use")
	var close := _pressed("bag") or _pressed("map")
	match win:
		"trade":
			var rows := _trade_rows()
			if up or down:
				sel = wrapi(sel + (1 if down else -1), 0, rows.size()); qty = 0; Sfx.play("click"); _render()
			if lr != 0 and merchant != "camel":
				var g: String = rows[sel]
				var lo := -int(Game.p(who)["cargo"][g])
				var hi := Game.max_buy(who, g)
				var nq := clampi(qty + lr, lo, hi)
				if nq != qty:
					qty = nq; Sfx.play("click"); _render()
				elif _rep >= 0.3:
					Sfx.play("nope")
			if use:
				_trade_do(rows)
			if close:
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
			if close:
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
			elif close or use:
				_close()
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
		"give":
			var cg2 := _cargo_list()
			if cg2.is_empty():
				if use or close:
					_close()
				return
			if up or down:
				sel = wrapi(sel + (1 if down else -1), 0, cg2.size()); qty = 0; Sfx.play("click"); _render()
			if lr != 0:
				var g3: String = cg2[sel]
				var hi2 := mini(int(Game.p(who)["cargo"][g3]), Game.fit(3 - who, g3))
				var nq2 := clampi(qty + lr, 0, hi2)
				if nq2 != qty:
					qty = nq2; Sfx.play("click"); _render()
				elif _rep >= 0.3:
					Sfx.play("nope")
			if use:
				if qty <= 0:
					show_toast("Выберите количество: вправо — больше"); Sfx.play("nope")
				else:
					var err3 := Game.give(who, cg2[sel], qty)
					if err3 != "":
						show_toast(err3); Sfx.play("nope")
					else:
						show_toast("Передано игроку %d" % (3 - who))
						world.refresh()
					qty = 0
					_render()
			if close:
				_close()
		"tandyr":
			if use:
				if Game.can_buy_tandyr():
					Game.buy_tandyr(who)
					_close()
				else:
					Sfx.play("nope")
					show_toast("Не хватает %d монет." % (Game.goal - Game.money))
			if close:
				_close()


# ---------- взаимодействие ----------
func _interact(s: Dictionary) -> void:
	match String(s["kind"]):
		"merchant":
			merchant = s["id"]
			var md: Dictionary = D.MERCHANTS[merchant]
			world.merchant_say(merchant, "Сәлем!")
			# справки о новых для игрока товарах
			for g in md["goods"]:
				var key := "%d:%s" % [who, g]
				if not Game.seen_goods.has(key) and Game.markets[Game.p(who)["city"]][g]["avail"]:
					Game.seen_goods[key] = true
					cards.append({"title": "Новый товар: %s (%s)" % [D.GOODS[g]["name"], D.GOODS[g]["kz"]], "lines": [D.GOODS[g]["desc"], D.GOODS[g]["hist"]], "col": D.GOODS[g]["col"]})
			if cards.is_empty():
				_open("trade")
			else:
				after = {"win": "trade", "merchant": merchant}
				_open("info")
		"landmark":
			var lm: Dictionary = D.CITIES[world.city]["landmarks"][int(s["id"])]
			cards.append({"title": lm["title"], "lines": [lm["text"]], "col": Color("#c2653b")})
			_open("info")
		"caravan":
			_open("map")
		"tandyr":
			_open("tandyr")
		"partner":
			_open("give")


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
	Sfx.play("info" if w in ["info"] else ("event" if w == "event" else "open"))
	_render()


func _close() -> void:
	win = ""
	U.clear(win_root)
	Sfx.play("click")


func _trade_rows() -> Array:
	if merchant == "camel":
		return ["camel"]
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


func _trade_do(rows: Array) -> void:
	if merchant == "camel":
		var err := Game.buy_camel(who)
		if err != "":
			show_toast(err); Sfx.play("nope")
		else:
			world.refresh()
			world.merchant_say("camel", "Рахмет!")
		_render()
		return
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


# ---------- окна ----------
func _window(title: String, width := 600.0) -> VBoxContainer:
	U.clear(win_root)
	var p := U.panel("panel", 14)
	p.custom_minimum_size = Vector2(minf(width, size.x - 16), 0)
	win_root.add_child(p)
	var v := U.vbox(6)
	p.add_child(v)
	var t := U.pix(title, 16, U.CRIMSON.darkened(0.25), true)
	v.add_child(t)
	p.resized.connect(func(): p.position = Vector2((size.x - p.size.x) / 2, maxf(60.0, (size.y - p.size.y) / 2)))
	return v


func _render() -> void:
	match win:
		"trade": _render_trade()
		"map": _render_map()
		"bag": _render_bag()
		"info": _render_info()
		"event": _render_event()
		"tandyr": _render_tandyr()
		"give": _render_give()
	_fit()
	call_deferred("_fit")


## Окно по размеру содержимого и по центру (перенос строк считается после раскладки).
func _fit() -> void:
	for c in win_root.get_children():
		(c as Control).reset_size()
		c.position = Vector2((size.x - c.size.x) / 2, maxf(56.0, (size.y - c.size.y) / 2)).floor()


func _render_trade() -> void:
	var md: Dictionary = D.MERCHANTS[merchant]
	var c: String = Game.p(who)["city"]
	var v := _window("%s — %s" % [md["title"], md["sub"]])
	v.add_child(U.label(md["hello"], 13, U.INK_L, null, true))
	v.add_child(U.label("Казна компании: %d монет" % Game.money, 15, U.INK, U.BOLD))
	if merchant == "camel":
		var r := U.row(true)
		var h := U.hbox(10)
		r.add_child(h)
		h.add_child(U.gicon("camel", 3))
		h.add_child(U.label("Верблюд (түйе): +%d веса, +%d места" % [D.CAMEL_W, D.CAMEL_V], 15, U.INK, U.BOLD))
		v.add_child(r)
		var pl := Game.p(who)
		v.add_child(U.label("Сейчас верблюдов: %d из %d. Цена: %d монет." % [pl["camels"], D.MAX_CAMELS, Game.camel_price(who)], 15))
		v.add_child(U.label("Каждый следующий верблюд дороже, а дорога с большим караваном стоит больше (корм и погонщики).", 13, U.INK_L, null, true))
		v.add_child(U.label("%s — купить · %s — закрыть" % [keyname["use"], keyname["bag"]], 13, U.INK_L))
		return
	var head := U.hbox(4)
	for col in [["Товар", 190], ["Купить", 70], ["Продать", 72], ["На рынке", 80], ["У вас", 60]]:
		var l := U.label(col[0], 13, U.INK_L, U.BOLD)
		l.custom_minimum_size.x = col[1]
		head.add_child(l)
	v.add_child(head)
	var rows := _trade_rows()
	for i in rows.size():
		var g: String = rows[i]
		var m: Dictionary = Game.markets[c][g]
		var r := U.row(i == sel, 4)
		var h := U.hbox(4)
		r.add_child(h)
		var nm := U.hbox(6)
		nm.custom_minimum_size.x = 190
		nm.add_child(U.gicon(g, 2))
		var nv := U.vbox(0)
		nv.add_child(U.label(D.GOODS[g]["name"], 15, U.INK, U.BOLD))
		var left := Game.order_left(c, g)
		if left > 0:
			nv.add_child(U.label("заказ: ещё %d" % left, 12, U.CRIMSON, U.BOLD))
		else:
			nv.add_child(U.label(D.GOODS[g]["kz"], 13, U.INK_L))
		nm.add_child(nv)
		h.add_child(nm)
		var avail: bool = m["avail"] and int(m["stock"]) > 0
		var cells := [str(Game.buy_price(c, g)) if avail else "нет", str(Game.sell_price(c, g)), str(m["stock"]) if m["avail"] else "—", str(Game.p(who)["cargo"][g])]
		var widths := [70, 72, 80, 60]
		for k in 4:
			var l := U.label(cells[k], 15, U.INK if k != 1 else U.GOOD.darkened(0.1), U.BOLD if k < 2 else null)
			l.custom_minimum_size.x = widths[k]
			h.add_child(l)
		r.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				sel = i; qty = 0; _render())
		v.add_child(r)
	# выбранный товар
	var g: String = rows[sel]
	var m2: Dictionary = Game.markets[c][g]
	var deal := U.panel("row", 10)
	var dv := U.vbox(4)
	deal.add_child(dv)
	if qty > 0:
		dv.add_child(U.label("◀ ▶  Купить %d × %s за %d монет" % [qty, D.GOODS[g]["name"], Game.quote(c, g, qty)], 16, U.BAD, U.BOLD))
	elif qty < 0:
		dv.add_child(U.label("◀ ▶  Продать %d × %s за %d монет" % [-qty, D.GOODS[g]["name"], Game.quote(c, g, qty)], 16, U.GOOD, U.BOLD))
	else:
		dv.add_child(U.label("◀ влево — продать · вправо — купить ▶", 15, U.INK, U.BOLD))
	if not m2["avail"]:
		dv.add_child(U.label("Здесь этот товар пока не продают. Привезите его — и купцы начнут им торговать (%d/%d)." % [m2["imported"], D.IMPORT_TO_UNLOCK], 13, U.INK_L, null, true))
	var why := price_reason(c, g)
	if why != "":
		dv.add_child(U.label(why, 14, U.INK, null, true))
	var left2 := Game.order_left(c, g)
	if left2 > 0:
		var o: Dictionary = Game.orders[c]
		dv.add_child(U.label("Заказ города: нужно ещё %d шт. — премия +%d (весь заказ: %s)" % [left2, o["bonus"], Game.order_text(c)], 14, U.CRIMSON, U.BOLD, true))
	dv.add_child(U.label("%s Вес %d, место %d за штуку. Можно купить ещё: %d." % [D.GOODS[g]["desc"], D.GOODS[g]["w"], D.GOODS[g]["v"], Game.max_buy(who, g)], 13, U.INK_L, null, true))
	v.add_child(deal)
	v.add_child(U.label("%s — выбор товара · ◀ ▶ — количество · %s — сделка · %s — закрыть" % [keyname["move"], keyname["use"], keyname["bag"]], 13, U.INK_L, null, true))


func _render_map() -> void:
	var ds := _dests()
	sel = clampi(sel, 0, ds.size() - 1)
	var dest: String = ds[sel]
	var v := _window("Карта караванных путей", 620)
	var mv := MapView.new()
	mv.who = who
	mv.custom_minimum_size = Vector2(minf(590, size.x - 40), 270)
	mv.dest = dest
	var here: String = Game.p(who)["city"]
	var tr := Game.traveling(who)
	if not tr:
		var r := Game.route(here, dest)
		mv.path = r["path"]
		var cost := Game.travel_cost(who, r["days"])
		v.add_child(mv)
		var names: Array = []
		for c in r["path"]:
			names.append(D.CITIES[c]["name"])
		v.add_child(U.label("%s → %s" % [D.CITIES[here]["name"], D.CITIES[dest]["name"]], 18, U.INK, U.BOLD))
		v.add_child(U.label("Путь: %s · %d км · %d дн. · %d монет · риск в пути: %s" % [" → ".join(names), r["km"], r["days"], cost, Game.risk_name(r["km"])], 14, U.INK, null, true))
	var od: Dictionary = Game.orders.get(dest, {})
	if not od.is_empty():
		v.add_child(U.label("Заказ города %s: %s → премия +%d%s" % [D.CITIES[dest]["name"], Game.order_text(dest), od["bonus"], " · большой, везите вдвоём" if od["big"] else ""], 14, U.CRIMSON, U.BOLD, true))
	else:
		v.add_child(mv)
		v.add_child(U.label("Караван в пути. Смотрите сведения о ценах.", 14, U.INK))
	# сведения о ценах
	var kn: Dictionary = Game.known.get(dest, {})
	if kn.is_empty():
		v.add_child(U.label("В городе %s ещё не были: цены неизвестны. Подсказка: восток богат шёлком, запад — пряностями; у кочевников дёшевы кони и шерсть." % D.CITIES[dest]["name"], 13, U.INK_L, null, true))
	else:
		var cheap: Array = []
		var dear: Array = []
		for g in D.GOOD_ORDER:
			var base := float(D.GOODS[g]["price"])
			if int(kn["buy"][g]) > 0:
				cheap.append([float(kn["buy"][g]) / base, g])
			dear.append([float(kn["sell"][g]) / base, g])
		cheap.sort(); dear.sort(); dear.reverse()
		var cs: Array = []
		for x in cheap.slice(0, 3):
			cs.append("%s %d" % [D.GOODS[x[1]]["name"], kn["buy"][x[1]]])
		var dsl: Array = []
		for x in dear.slice(0, 3):
			dsl.append("%s %d" % [D.GOODS[x[1]]["name"], kn["sell"][x[1]]])
		v.add_child(U.label("Цены в городе %s (день %d):" % [D.CITIES[dest]["name"], kn["day"]], 14, U.INK, U.BOLD))
		v.add_child(U.label("Выгодно купить: " + ", ".join(cs), 13, U.INK, null, true))
		v.add_child(U.label("Дорого продать: " + ", ".join(dsl), 13, U.GOOD.darkened(0.15), null, true))
		var mine: Array = []
		for g in _cargo_list():
			mine.append("%s ×%d → %d/шт" % [D.GOODS[g]["name"], Game.p(who)["cargo"][g], kn["sell"][g]])
		if not mine.is_empty():
			v.add_child(U.label("Ваш груз там: " + ", ".join(mine.slice(0, 3)), 13, U.INK_L, null, true))
	v.add_child(U.label("◀ ▶ — город · %s — в путь · %s — закрыть" % [keyname["use"], keyname["map"]], 13, U.INK_L))


func _render_bag() -> void:
	var pl := Game.p(who)
	var v := _window("Караван игрока %d и компания «Ұлы керуен»" % who, 610)
	v.add_child(U.label("Верблюдов: %d · Вес: %d / %d · Место: %d / %d · Груз стоит ~%d" % [pl["camels"], Game.load_w(who), Game.cap_w(who), Game.load_v(who), Game.cap_v(who), Game.cargo_value(who)], 14, U.INK, U.BOLD, true))
	var cg := _cargo_list()
	if cg.is_empty():
		v.add_child(U.label("Караван пуст. Купите товар там, где он дёшев, и везите туда, где он дорог.", 13, U.INK_L, null, true))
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
			var l := U.label("%s × %d" % [D.GOODS[g]["name"], pl["cargo"][g]], 14, U.INK, U.BOLD)
			l.custom_minimum_size.x = 220
			h.add_child(l)
			grid.add_child(r)
		v.add_child(grid)
		v.add_child(U.label("%s — история выбранного товара" % keyname["use"], 13, U.INK_L))
	# компания
	var cp := U.panel("row", 10)
	var cv := U.vbox(4)
	cp.add_child(cv)
	var gh := U.hbox(8)
	gh.add_child(U.label("Казна: %d · Цель — Алтын тандыр: %d" % [Game.money, Game.goal], 14, U.INK, U.BOLD))
	gh.add_child(U.bar(float(Game.money) / Game.goal, U.GOLD, 120, 15))
	cv.add_child(gh)
	var lv: Array = []
	for c in D.CITY_ORDER:
		lv.append("%s %s" % [D.CITIES[c]["name"], "★".repeat(Game.city_level(c)) + "☆".repeat(3 - Game.city_level(c))])
	cv.add_child(U.label("Базары: " + " · ".join(lv), 13, U.INK, null, true))
	cv.add_child(U.label("День %d · сделок %d · поездок %d · выручка %d" % [Game.day, Game.stats["trades"], Game.stats["trips"], Game.stats["profit"]], 13, U.INK_L))
	v.add_child(cp)
	v.add_child(U.label("Заказы городов (засчитывается товар от любого из вас)", 14, U.INK, U.BOLD))
	for c2 in D.CITY_ORDER:
		var o2: Dictionary = Game.orders.get(c2, {})
		if o2.is_empty():
			continue
		v.add_child(U.label("%s: %s → +%d%s" % [D.CITIES[c2]["name"], Game.order_text(c2), o2["bonus"], " (вдвоём)" if o2["big"] else ""], 13, U.CRIMSON.darkened(0.15) if o2["big"] else U.INK, null, true))
	v.add_child(U.label("Журнал компании", 14, U.INK, U.BOLD))
	for e in Game.log_lines.slice(0, 3):
		var who_col: Color = U.INK_L
		if int(e["who"]) == 1: who_col = U.SAFFRON.darkened(0.4)
		elif int(e["who"]) == 2: who_col = U.CRIMSON.darkened(0.1)
		v.add_child(U.label("д.%d  %s" % [e["day"], e["t"]], 13, who_col, null, true))
	v.add_child(U.label("%s — закрыть" % keyname["bag"], 13, U.INK_L))


func _render_info() -> void:
	if cards.is_empty():
		_close(); return
	var cd: Dictionary = cards[0]
	var v := _window(cd["title"], 560)
	var strip := ColorRect.new()
	strip.color = cd.get("col", Color("#c2653b"))
	strip.custom_minimum_size = Vector2(0, 4)
	v.add_child(strip)
	for line in cd["lines"]:
		var col: Color = U.INK
		if String(line).begins_with("Реконструкция"):
			col = U.INK_L
		v.add_child(U.label(line, 15, col, null, true))
	var more := " (ещё %d)" % (cards.size() - 1) if cards.size() > 1 else ""
	v.add_child(U.label("%s — дальше%s" % [keyname["use"], more], 13, U.INK_L))


func _render_event() -> void:
	var ev: Dictionary = Game.p(who)["event"]
	if ev.is_empty():
		_close(); return
	var v := _window("В пути: " + String(ev["title"]), 540)
	v.add_child(U.label(ev["text"], 15, U.INK, null, true))
	var opts := [ev["a"]]
	if String(ev["b"]) != "":
		opts.append(ev["b"])
	for i in opts.size():
		var r := U.row(i == sel, 6)
		r.add_child(U.label(("▶ " if i == sel else "   ") + String(opts[i]), 15, U.INK, U.BOLD))
		v.add_child(r)
	v.add_child(U.label("%s — выбрать · %s — подтвердить" % [keyname["move"], keyname["use"]], 13, U.INK_L))


func _render_tandyr() -> void:
	var v := _window("Алтын тандыр — цель компании", 540)
	v.add_child(U.label("Тандыр — глиняная печь для лепёшек, её знают по всей Средней Азии. Золотой тандыр — игровой символ: компания станет знаменитой на весь Шёлковый путь.", 14, U.INK, null, true))
	var h := U.hbox(10)
	h.add_child(U.label("%d / %d" % [Game.money, Game.goal], 18, U.INK, U.BOLD))
	h.add_child(U.bar(float(Game.money) / Game.goal, U.GOLD, 260, 18))
	v.add_child(h)
	if Game.can_buy_tandyr():
		v.add_child(U.label("Казны хватает! %s — купить Алтын тандыр от имени компании" % keyname["use"], 16, U.GOOD, U.BOLD, true))
	else:
		v.add_child(U.label("Не хватает %d монет. Торгуйте вдвоём: один везёт товары на восток, другой — на запад." % (Game.goal - Game.money), 14, U.INK_L, null, true))
	v.add_child(U.label("%s — закрыть" % keyname["bag"], 13, U.INK_L))


## Почему здесь такая цена: объяснение из игровой модели (см. D.REASONS).
func price_reason(c: String, g: String) -> String:
	var m: float = float(D.CITIES[c]["mult"][g])
	if m <= 0.8:
		return "Почему дёшево: " + String(D.REASONS[g]["cheap"])
	if m >= 1.25:
		return "Почему дорого: " + String(D.REASONS[g]["dear"])
	return ""


func _render_give() -> void:
	var other := 3 - who
	var v := _window("Передать груз игроку %d" % other, 560)
	v.add_child(U.label("Вы в одном городе: можно переложить вьюки в караван компаньона, если он везёт товар туда, где он нужен.", 14, U.INK, null, true))
	v.add_child(U.label("У игрока %d свободно: %d кг, %d мест" % [other, Game.cap_w(other) - Game.load_w(other), Game.cap_v(other) - Game.load_v(other)], 14, U.INK, U.BOLD))
	var cg := _cargo_list()
	if cg.is_empty():
		v.add_child(U.label("Ваш караван пуст — передавать нечего.", 14, U.INK_L))
		v.add_child(U.label("%s — закрыть" % keyname["use"], 13, U.INK_L))
		return
	sel = clampi(sel, 0, cg.size() - 1)
	for i in cg.size():
		var g: String = cg[i]
		var r := U.row(i == sel, 4)
		var h := U.hbox(8)
		r.add_child(h)
		h.add_child(U.gicon(g, 2))
		var l := U.label("%s × %d" % [D.GOODS[g]["name"], Game.p(who)["cargo"][g]], 15, U.INK, U.BOLD)
		l.custom_minimum_size.x = 260
		h.add_child(l)
		h.add_child(U.label("влезет: %d" % Game.fit(other, g), 13, U.INK_L))
		v.add_child(r)
	var g2: String = cg[sel]
	v.add_child(U.label("◀ ▶  Передать %d × %s" % [qty, D.GOODS[g2]["name"]], 16, U.GOOD, U.BOLD))
	v.add_child(U.label("%s — выбор · ◀ ▶ — количество · %s — передать · %s — закрыть" % [keyname["move"], keyname["use"], keyname["bag"]], 13, U.INK_L, null, true))
