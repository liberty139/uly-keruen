extends Control
## Корень игры: меню, общий экран (верхняя панель + две половины + журнал), пауза, настройки, финал.

const D := preload("res://scripts/data.gd")
const MENU_BG := preload("res://assets/ui/menu_bg.png")
const CAMEL := preload("res://assets/sprites/camel.png")
const P1 := preload("res://assets/sprites/ch_p1.png")
const P2 := preload("res://assets/sprites/ch_p2.png")
const GOLDT := preload("res://assets/sprites/tandyr_gold.png")
const U := preload("res://scripts/ui.gd")
const Half := preload("res://scripts/half.gd")
const Intro := preload("res://scripts/intro.gd")

const TOP := 45.0
const LOGH := 30.0
const HALF_W := 636.0

var screen := "menu"        # menu / game / pause / settings / howto / final
var back_to := "menu"       # куда вернуться из настроек и справки
var msel := 0
var bg: Control
var menu_box: Control
var game_root: Control
var halves: Array = []
var top_bar: Control
var log_lbl: Label
var overlay: Control
var final_fx: Control
var t := 0.0
var _rep := 0.0
var _tool: RefCounted
var intro: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = U.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_FULL_RECT)
	bg = Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.draw.connect(_draw_bg)
	add_child(bg)
	game_root = Control.new()
	game_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game_root)
	menu_box = Control.new()
	menu_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(menu_box)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	Game.won.connect(func(): get_tree().create_timer(1.6).timeout.connect(_show_final))
	Game.logged.connect(func(_t, _w): _update_log())
	_show_menu()
	var args := OS.get_cmdline_user_args()
	if "--selftest" in args:
		await get_tree().process_frame
		var st = load("res://tools/selftest.gd").new()
		var ok: bool = st.run(self)
		get_tree().quit(0 if ok else 1)
	elif "--cities" in args:
		_tool = load("res://tools/shots_cities.gd").new()
		_tool.run(self)
	elif "--shot" in args:
		_tool = load("res://tools/shots.gd").new()
		_tool.run(self)


# ---------- меню ----------
func _menu_items() -> Array:
	match screen:
		"menu":
			var it := []
			if Game.has_save():
				it.append(["Продолжить", "continue"])
			it.append_array([["Новая игра — короткая (цель %d)" % D.GOALS["short"], "new_short"], ["Новая игра — полная (цель %d)" % D.GOALS["full"], "new_full"], ["Как играть", "howto"], ["Настройки", "settings"], ["Выход", "quit"]])
			return it
		"pause":
			return [["Продолжить", "resume"], ["Как играть", "howto"], ["Настройки", "settings"], ["Сохранить и выйти в меню", "to_menu"]]
		"settings":
			var it2 := []
			for b in [["Master", "Общая громкость"], ["Music", "Музыка"], ["SFX", "Звуки"], ["Ambience", "Атмосфера (базар, ветер)"]]:
				it2.append(["%s:  ◀ %d%% ▶" % [b[1], int(round(Sfx.vol[b[0]] * 100))], "vol:" + b[0]])
			it2.append(["Полный экран: %s" % ("да" if Sfx.fullscreen else "нет"), "fullscreen"])
			it2.append(["Назад", "back"])
			return it2
		"howto", "final":
			return [["Понятно" if screen == "howto" else "В главное меню", "back" if screen == "howto" else "to_menu_final"]]
	return []


func _show_menu() -> void:
	screen = "menu"
	msel = 0
	get_tree().paused = false
	Sfx.music("travel")
	Sfx.ambience(0, ""); Sfx.ambience(1, "")
	bg.visible = true
	_render_menu()


func _render_menu() -> void:
	U.clear(menu_box)
	if screen == "game":
		return
	var shade := ColorRect.new()
	shade.color = Color(0.2, 0.08, 0.02, 0.45) if screen in ["pause", "settings", "howto"] and halves.size() > 0 else Color(0, 0, 0, 0)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_box.add_child(shade)
	if screen == "final":
		return
	var p := U.panel("panel", 20)
	menu_box.add_child(p)
	var v := U.vbox(8)
	p.add_child(v)
	if screen == "menu":
		var t1 := U.pix("ҰЛЫ КЕРУЕН", 40, U.CRIMSON.darkened(0.25))
		t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t1)
		var t2 := U.label("Великий караван · торговля на Шёлковом пути, X–XIII века", 16, U.INK_L)
		t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t2)
		var t3 := U.label("Кооператив на двоих за одной клавиатурой", 14, U.INK_L)
		t3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t3)
		v.add_child(U.spacer(0, 6))
	elif screen == "pause":
		v.add_child(U.pix("Пауза", 24, U.CRIMSON.darkened(0.25)))
	elif screen == "settings":
		v.add_child(U.pix("Настройки", 24, U.CRIMSON.darkened(0.25)))
	elif screen == "howto":
		v.add_child(U.pix("Как играть", 24, U.CRIMSON.darkened(0.25)))
		var l := U.label(D.HOW_TO, 15, U.INK, null, true)
		l.custom_minimum_size.x = 640
		v.add_child(l)
		var keys := U.label("Игрок 1: WASD — ходить, E — говорить/выбрать, Tab — караван, M — карта, Q — дневник цен, R — обмен.\nИгрок 2: стрелки — ходить, Enter — говорить/выбрать, правый Shift — караван, P — карта, O — дневник, L — обмен.\nВ окне торговли: ◀ — продать, ▶ — купить, M / P — поторговаться. В нападении: вверх/вниз — уклоняться. Esc — пауза.", 14, U.INK_L, null, true)
		keys.custom_minimum_size.x = 640
		v.add_child(keys)
	var items := _menu_items()
	msel = clampi(msel, 0, items.size() - 1)
	for i in items.size():
		var r := U.row(i == msel, 8)
		var l2 := U.pix(items[i][0], 16, U.INK)
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l2.custom_minimum_size.x = 420
		r.add_child(l2)
		r.gui_input.connect(_row_click.bind(i))
		r.mouse_entered.connect(func(): if msel != i: msel = i; _render_menu())
		v.add_child(r)
	var hint := U.label("W/S или стрелки — выбор · E / Enter — выбрать", 12, U.INK_L)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	var dy := 60.0 if screen == "menu" else 0.0
	p.resized.connect(func(): p.position = ((size - p.size) / 2 + Vector2(0, dy)).floor())
	p.reset_size()
	p.call_deferred("reset_size")


func _row_click(e: InputEvent, i: int) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		msel = i
		_choose(_menu_items()[i][1], 0)


func _choose(id: String, lr: int) -> void:
	Sfx.play("click")
	if id.begins_with("vol:"):
		var b := id.substr(4)
		var step := 0.1 if lr >= 0 else -0.1
		var nv: float = Sfx.vol[b] + step
		if lr == 0 and nv > 1.001:
			nv = 0.0
		Sfx.set_volume(b, snappedf(clampf(nv, 0.0, 1.0), 0.1))
		Sfx.save_settings()
		_render_menu()
		return
	match id:
		"continue":
			if Game.load_game():
				_start_game()
			else:
				Game.new_game("short"); _start_game()
		"new_short", "new_full":
			Game.new_game("short" if id == "new_short" else "full")
			_play_intro()
		"howto":
			back_to = screen
			screen = "howto"; msel = 0; _render_menu()
		"settings":
			back_to = screen
			screen = "settings"; msel = 0; _render_menu()
		"fullscreen":
			Sfx.set_fullscreen(not Sfx.fullscreen); Sfx.save_settings(); _render_menu()
		"back":
			screen = back_to; msel = 0; _render_menu()
		"resume":
			_resume()
		"to_menu":
			Game.offer_cancel(0)
			Game.save_game()
			_end_game()
			_show_menu()
		"to_menu_final":
			_end_game()
			_show_menu()
		"quit":
			get_tree().quit()


# ---------- игра ----------
## Заставка перед новой игрой: как складывалась сеть Шёлкового пути (около 35 с, можно пропустить).
func _play_intro() -> void:
	screen = "intro"
	U.clear(menu_box)
	bg.visible = false
	intro = Intro.new()
	intro.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro.finished.connect(_intro_done)
	overlay.add_child(intro)


func _intro_done() -> void:
	if intro:
		intro.queue_free()
		intro = null
	_start_game()


func _start_game() -> void:
	_end_game()
	screen = "game"
	Game.running = true
	bg.visible = false
	U.clear(menu_box)
	var hw := HALF_W
	for n in [1, 2]:
		var h := Half.new()
		h.process_mode = Node.PROCESS_MODE_PAUSABLE
		h.position = Vector2(0 if n == 1 else size.x - hw, TOP)
		h.size = Vector2(hw, size.y - TOP - LOGH)
		game_root.add_child(h)
		h.setup(n)
		halves.append(h)
	var div := ColorRect.new()
	div.color = U.DARK
	div.position = Vector2(hw, TOP)
	div.size = Vector2(size.x - 2 * hw, size.y - TOP)
	game_root.add_child(div)
	# верхняя панель
	top_bar = Control.new()
	top_bar.position = Vector2.ZERO
	top_bar.size = Vector2(size.x, TOP)
	top_bar.draw.connect(_draw_top)
	game_root.add_child(top_bar)
	# журнал
	var lb := Control.new()
	lb.position = Vector2(0, size.y - LOGH)
	lb.size = Vector2(size.x, LOGH)
	lb.draw.connect(_draw_log.bind(lb))
	lb.set_meta("log", true)
	game_root.add_child(lb)
	log_lbl = U.label("", 14, U.CREAM)
	log_lbl.position = Vector2(112, size.y - LOGH + 5)
	log_lbl.size = Vector2(size.x - 126, 22)
	log_lbl.clip_text = true
	game_root.add_child(log_lbl)
	_update_log()
	Sfx.music("city")


func _end_game() -> void:
	Game.running = false
	Game.offer_cancel(0)   # незавершённый обмен отменяется, когда игроки выходят
	for c in game_root.get_children():
		c.queue_free()
	halves.clear()
	U.clear(overlay)
	final_fx = null
	Sfx.ambience(0, ""); Sfx.ambience(1, "")


func _resume() -> void:
	screen = "game"
	get_tree().paused = false
	U.clear(menu_box)


func _update_log() -> void:
	if log_lbl == null or not is_instance_valid(log_lbl) or Game.log_lines.is_empty():
		return
	var e: Dictionary = Game.log_lines[0]
	log_lbl.text = String(e["t"])
	log_lbl.add_theme_color_override("font_color", [U.CREAM, U.GOLD_L, Color("#ffb0a0")][clampi(int(e["who"]), 0, 2)])
	for c in game_root.get_children():
		if c is Control and c.has_meta("log"):
			(c as Control).queue_redraw()


func _icon(ci: CanvasItem, name: String, pos: Vector2, sc := 2) -> void:
	var i := maxi(0, U.ICON_NAMES.find(name))
	ci.draw_texture_rect_region(U.ICONS, Rect2(pos, Vector2(14, 14) * sc), Rect2(i * 14, 0, 14, 14))


func _draw_top() -> void:
	var w := top_bar.size.x
	var wood := U.DARK.lerp(U.BROWN, 0.35)
	top_bar.draw_rect(Rect2(0, 0, w, TOP), wood)
	top_bar.draw_rect(Rect2(0, 0, w, 3), wood.lightened(0.12))
	top_bar.draw_rect(Rect2(0, TOP - 6, w, 3), U.DARK)
	top_bar.draw_rect(Rect2(0, TOP - 3, w, 3), U.GOLD)
	# у каждого купца своя казна и свой путь к тандыру
	_player_strip(1, 10.0)
	_player_strip(2, w - 550.0)
	# день — посередине
	var ds := "ДЕНЬ %d" % Game.day
	var dw := U.PIX.get_string_size(ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var dx := (w - dw) / 2.0 + 16
	top_bar.draw_rect(Rect2((w - dw - 60) / 2.0, 6, dw + 60, 30), U.DARK)
	_icon(top_bar, "sun", Vector2(dx - 40, 8), 2)
	top_bar.draw_string(U.PIX, Vector2(dx + 2, 30), ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, U.DARK)
	top_bar.draw_string(U.PIX, Vector2(dx, 28), ds, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, U.CREAM)


func _player_strip(n: int, x0: float) -> void:
	var pl := Game.p(n)
	var col: Color = U.GOLD_L if n == 1 else Color("#ff9a8a")
	top_bar.draw_rect(Rect2(x0, 10, 22, 22), U.DARK)
	top_bar.draw_rect(Rect2(x0 + 3, 13, 16, 16), col)
	top_bar.draw_string(U.PIX, Vector2(x0 + 7, 27), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, U.DARK)
	var x := x0 + 30
	_icon(top_bar, "coin", Vector2(x, 8), 2)
	x += 32
	var ms := str(Game.cash(n))
	top_bar.draw_string(U.PIX, Vector2(x + 2, 30), ms, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, U.DARK)
	top_bar.draw_string(U.PIX, Vector2(x, 28), ms, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, U.GOLD_L)
	x = x0 + 150
	var done: bool = pl["tandyr"]
	var f := 1.0 if done else clampf(float(Game.cash(n)) / Game.goal, 0.0, 1.0)
	var fr := int(t * 3.0) % 2 if f >= 1.0 else 0
	top_bar.draw_texture_rect_region(GOLDT, Rect2(x, 6, 28, 30), Rect2(fr * 28, 0, 28, 30))
	U.draw_bar(top_bar, f, U.GOLD, Rect2(x + 34, 12, 130, 18))
	var gs := "куплен!" if done else "%d/%d" % [Game.cash(n), Game.goal]
	top_bar.draw_string(U.BOLD, Vector2(x + 172, 27), gs, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, U.GOLD_L if done else U.CREAM)
	var st: String
	if Game.raiding(n):
		st = "разбойники!"
	elif Game.traveling(n):
		var tr: Dictionary = pl["travel"]
		st = "→ %s %d%%" % [D.CITIES[tr["to"]]["name"], int(float(tr["t"]) * 100)]
	else:
		st = String(D.CITIES[pl["city"]]["name"])
	top_bar.draw_string(U.BOLD, Vector2(x0 + 400, 27), st, HORIZONTAL_ALIGNMENT_LEFT, 140, 14, Color("#ffb0a0") if Game.raiding(n) else U.CREAM)


func _draw_log(lb: Control) -> void:
	lb.draw_rect(Rect2(Vector2.ZERO, lb.size), U.DARK.lerp(U.BROWN, 0.2))
	lb.draw_rect(Rect2(0, 0, lb.size.x, 3), U.DARK)
	_icon(lb, "scroll", Vector2(10, 9), 1)
	if Game.log_lines.is_empty():
		return
	var e: Dictionary = Game.log_lines[0]
	var chip := Rect2(30, 6, 74, 20)
	lb.draw_rect(chip, U.DARK)
	lb.draw_rect(chip.grow(-2), Color("#5a3a26"))
	lb.draw_string(U.PIX, chip.position + Vector2(6, 14), "ДЕНЬ %d" % e["day"], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, U.GOLD_L)


func _show_final() -> void:
	if halves.is_empty():
		return
	screen = "final"
	msel = 0
	Sfx.music("final")
	Sfx.ambience(0, ""); Sfx.ambience(1, "")
	U.clear(overlay)
	final_fx = Control.new()
	final_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	final_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	final_fx.draw.connect(_draw_final)
	overlay.add_child(final_fx)
	var p := U.panel("panel", 18)
	overlay.add_child(p)
	var v := U.vbox(6)
	p.add_child(v)
	var t1 := U.pix("ОБА АЛТЫН ТАНДЫРА КУПЛЕНЫ!", 32, U.CRIMSON.darkened(0.2))
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t1)
	var t2 := U.label("Два купца прославились на весь Шёлковый путь", 16, U.INK_L)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t2)
	var lv := 0
	for c in D.CITY_ORDER:
		lv += Game.city_level(c)
	v.add_child(U.label("Дней: %d · сделок: %d · поездок: %d · выручка: %d · обменов: %d · нападений: %d · рост городов: %d ступеней" % [Game.day, Game.stats["trades"], Game.stats["trips"], Game.stats["profit"], Game.stats["swaps"], Game.stats["raids"], lv], 14, U.INK, U.BOLD))
	v.add_child(U.label("Что вы узнали, пока торговали:", 15, U.INK, U.BOLD))
	for fct in D.FINAL_FACTS:
		var l := U.label("• " + fct, 14, U.INK, null, true)
		l.custom_minimum_size.x = 700
		v.add_child(l)
	var r := U.row(true, 8)
	var lb := U.pix("E / Enter — в главное меню", 16, U.INK)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_child(lb)
	v.add_child(r)
	p.resized.connect(func(): p.position = Vector2((size.x - p.size.x) / 2, size.y - p.size.y - 20).floor())
	p.reset_size()
	p.call_deferred("reset_size")
	get_tree().paused = true


# ---------- рисование фона и финала ----------
func _draw_bg() -> void:
	var sc := 3.0
	var off := ((size - Vector2(MENU_BG.get_size()) * sc) / 2).floor()
	bg.draw_texture_rect(MENU_BG, Rect2(off, Vector2(MENU_BG.get_size()) * sc), false)
	# караван идёт по дюне
	for i in 5:
		var x := fmod(t * 36.0 + i * 120.0, size.x + 600) - 300
		var y := 556.0 + sin(x * 0.009) * 10.0
		var f := int(t * 6.0 + i) % 4
		if i == 4:
			bg.draw_texture_rect_region(P1, Rect2(Vector2(x + 30, y - 66), Vector2(48, 72)), Rect2(f * 16, 48, 16, 24))
		else:
			bg.draw_texture_rect_region(CAMEL, Rect2(Vector2(x - 51, y - 81), Vector2(102, 84)), Rect2(f * 34, 28, 34, 28))


func _draw_final() -> void:
	var w := size.x
	final_fx.draw_rect(Rect2(Vector2.ZERO, size), Color(0.17, 0.08, 0.04, 0.6))
	var c := Vector2(w / 2, 170)
	for i in 16:
		var a := TAU * i / 16.0 + t * 0.25
		final_fx.draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a), sin(a)) * 700, c + Vector2(cos(a + 0.13), sin(a + 0.13)) * 700]), Color(1, 0.8, 0.4, 0.09))
	var fr := int(t * 3.0) % 2
	final_fx.draw_texture_rect_region(GOLDT, Rect2(c - Vector2(84, 110), Vector2(168, 180)), Rect2(fr * 28, 0, 28, 30))
	for k: int in [-1, 1]:
		var sx: float = c.x + k * 170
		final_fx.draw_texture_rect_region(P1 if k < 0 else P2, Rect2(Vector2(sx - 36, c.y - 40), Vector2(72, 108)), Rect2((int(t * 4.0) % 2) * 16 * 2, 0, 16, 24))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 90:
		var x := fmod(rng.randf() * w + sin(t + i) * 20.0, w)
		var y := fmod(rng.randf() * 720.0 + t * rng.randf_range(40, 110), 720.0)
		var col: Color = [U.GOLD_L, U.CRIMSON, U.SAFFRON, U.CREAM][i % 4]
		final_fx.draw_rect(Rect2(Vector2(x, y).floor(), Vector2(6, 6)), col)


# ---------- кадр и ввод ----------
func _process(delta: float) -> void:
	t += delta
	if bg.visible:
		bg.queue_redraw()
	if final_fx and is_instance_valid(final_fx):
		final_fx.queue_redraw()
	if screen == "intro":
		return
	if screen == "game":
		if top_bar:
			top_bar.queue_redraw()
		# музыка: если оба в пути — дорожная, иначе городская
		if Game.traveling(1) and Game.traveling(2):
			Sfx.music("travel")
		else:
			Sfx.music("city")
		if Input.is_action_just_pressed("pause"):
			screen = "pause"; msel = 0
			get_tree().paused = true
			Sfx.play("open")
			_render_menu()
		return
	_menu_input(delta)


func _any(acts: Array, just := true) -> bool:
	for a in acts:
		if just and Input.is_action_just_pressed(a):
			return true
		if not just and Input.is_action_pressed(a):
			return true
	return false


func _menu_input(delta: float) -> void:
	var items := _menu_items()
	if items.is_empty():
		return
	if _any(["p1_up", "p2_up", "ui_up"]):
		msel = wrapi(msel - 1, 0, items.size()); Sfx.play("click"); _render_menu()
	elif _any(["p1_down", "p2_down", "ui_down"]):
		msel = wrapi(msel + 1, 0, items.size()); Sfx.play("click"); _render_menu()
	var lr := 0
	if _any(["p1_left", "p2_left", "ui_left"]): lr = -1
	elif _any(["p1_right", "p2_right", "ui_right"]): lr = 1
	var id: String = items[msel][1]
	if lr != 0 and (id.begins_with("vol:") or id == "fullscreen"):
		if id == "fullscreen":
			_choose(id, 0)
		else:
			_choose(id, lr)
	elif _any(["p1_use", "p2_use", "ui_accept"]):
		_choose(id, 0)
	elif Input.is_action_just_pressed("pause"):
		match screen:
			"pause": _resume()
			"settings", "howto": _choose("back", 0)
