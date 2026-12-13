extends Control
## HUD игрока в пиксельном стиле: портрет, город и уровень базара, вес и место, верблюды и груз,
## подсказка действия рядом с торговцем и «кнопки» управления внизу.

const D := preload("res://scripts/data.gd")
const U := preload("res://scripts/ui.gd")
const ICONS := preload("res://assets/sprites/icons.png")
const VOL_COL := Color("#4f9a8a")

var half: Control
var who := 1
var keys: Array = []
var use_key := "E"
var t := 0.0
var _panel: StyleBoxTexture
var _dark: StyleBoxTexture
var _cap: StyleBoxTexture
var _gold: StyleBoxTexture
var _portrait: Texture2D


func setup(h: Control, n: int) -> void:
	half = h
	who = n
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_panel = U.frame("panel", 0)
	_dark = U.frame("panel_dark", 0)
	_cap = U.frame("row", 0)
	_gold = U.frame("gold", 0)
	_portrait = load("res://assets/sprites/ch_p%d.png" % n)
	if n == 1:
		use_key = "E"
		keys = [["WASD", "идти"], ["E", "говорить"], ["Tab", "караван"], ["M", "карта"], ["Q", "дневник"], ["R", "обмен"]]
	else:
		use_key = "Enter"
		keys = [["Стрелки", "идти"], ["Enter", "говорить"], ["П.Shift", "караван"], ["P", "карта"], ["O", "дневник"], ["L", "обмен"]]


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func pcol() -> Color:
	return Color("#f09a2c") if who == 1 else Color("#c0353e")


func icon(name: String, pos: Vector2, scale := 1) -> void:
	var i := maxi(0, U.ICON_NAMES.find(name))
	draw_texture_rect_region(ICONS, Rect2(pos, Vector2(14, 14) * scale), Rect2(i * 14, 0, 14, 14))


func text(s: String, pos: Vector2, size: int, col: Color, font: Font = null, outline := 0) -> float:
	var f: Font = font if font else U.BOLD
	if outline > 0:
		draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, U.DARK)
	draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _draw() -> void:
	if half == null or Game.players.is_empty():
		return
	_badge()
	var tr := Game.traveling(who)
	if String(half.win) == "" and not tr:
		_hints()
		var near: Dictionary = half.world.near
		if not near.is_empty():
			_prompt(String(near["label"]))


# ---------- плашка игрока ----------
func _badge() -> void:
	var pl := Game.p(who)
	var tr := Game.traveling(who)
	var r := Rect2(6, 6, 318, 118)
	draw_style_box(_panel, r)
	# портрет
	var pr := Rect2(16, 16, 66, 66)
	draw_rect(pr, U.DARK)
	draw_rect(pr.grow(-3), pcol().darkened(0.5))
	draw_rect(Rect2(pr.position + Vector2(3, 3), Vector2(60, 24)), pcol().darkened(0.32))
	draw_rect(Rect2(pr.position + Vector2(3, 3), Vector2(60, 3)), pcol().darkened(0.15))
	draw_texture_rect_region(_portrait, Rect2(pr.position + Vector2(5, 7), Vector2(56, 56)), Rect2(1, 0, 14, 14))
	# табличка «ИГРОК N»
	var chip := Rect2(16, 88, 66, 24)
	draw_rect(chip, U.DARK)
	draw_rect(chip.grow(-3), pcol())
	draw_rect(Rect2(chip.position + Vector2(3, 3), Vector2(60, 3)), pcol().lightened(0.3))
	draw_string(U.PIX, chip.position + Vector2(4, 17), "ИГРОК %d" % who, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, U.DARK)
	# город / дорога
	var x0 := 94.0
	if tr:
		var trv: Dictionary = pl["travel"]
		text("В ПУТИ", Vector2(x0, 36), 16, U.CRIMSON.darkened(0.2), U.PIX)
		var d := mini(int(float(trv["t"]) * int(trv["days"])) + 1, int(trv["days"]))
		icon("pin", Vector2(x0, 42))
		text("%s · день %d из %d" % [D.CITIES[trv["to"]]["name"], d, trv["days"]], Vector2(x0 + 18, 54), 12, U.INK_L)
	else:
		var c: String = pl["city"]
		text(String(D.CITIES[c]["name"]).to_upper(), Vector2(x0, 36), 16, U.INK, U.PIX)
		var sub := String(D.CITIES[c]["ru"])
		if sub == String(D.CITIES[c]["name"]):
			sub = "город на Шёлковом пути"
		var w := text(sub, Vector2(x0, 54), 12, U.INK_L)
		var lv := Game.city_level(c)
		for i in 3:
			icon("star" if i <= lv else "star_off", Vector2(x0 + w + 8 + i * 15, 42))
	# деньги, прочность каравана, место в сумах
	icon("coin", Vector2(x0, 61))
	var mw := text(str(Game.cash(who)), Vector2(x0 + 18, 74), 13, U.INK)
	var hp: int = int(pl["hp"])
	var mh := Game.max_hp(who)
	var hx := x0 + 18 + mw + 14
	text("прочность", Vector2(hx, 74), 12, U.INK_L)
	hx += U.BOLD.get_string_size("прочность", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6
	for i in mh:
		var hr := Rect2(hx + i * 13, 63, 10, 11)
		draw_rect(hr, U.DARK)
		draw_rect(hr.grow(-2), U.CRIMSON if i < hp else Color("#c9b08a"))
	var fu := float(Game.used(who)) / maxf(Game.cap(who), 1.0)
	icon("box", Vector2(x0, 81))
	U.draw_bar(self, fu, U.CRIMSON if fu > 0.9 else VOL_COL, Rect2(x0 + 18, 81, 128, 15))
	text("%d/%d ед." % [Game.used(who), Game.cap(who)], Vector2(x0 + 152, 94), 12, U.INK)
	# верблюды и груз
	icon("camel", Vector2(x0, 100))
	var cx := x0 + 17 + text("×%d" % pl["camels"], Vector2(x0 + 17, 112), 13, U.INK) + 10
	draw_rect(Rect2(cx - 6, 101, 2, 12), U.INK_L.lightened(0.3))
	var any := false
	for g in D.GOOD_ORDER:
		var n: int = pl["cargo"][g]
		if n <= 0:
			continue
		if cx > r.end.x - 34:
			text("…", Vector2(cx, 112), 13, U.INK_L)
			break
		any = true
		icon(g, Vector2(cx, 100))
		cx += 15 + text(str(n), Vector2(cx + 15, 112), 12, U.INK) + 7
	if not any:
		text("груза нет", Vector2(cx, 112), 12, U.INK_L)


# ---------- подсказки ----------
func _keycap(k: String, pos: Vector2, gold := false) -> float:
	var w := U.BOLD.get_string_size(k, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16
	var r := Rect2(pos, Vector2(maxf(w, 26), 24))
	draw_style_box(_gold if gold else _cap, r)
	draw_rect(Rect2(r.position + Vector2(3, r.size.y - 5), Vector2(r.size.x - 6, 2)), Color(0, 0, 0, 0.18))
	draw_string(U.BOLD, r.position + Vector2((r.size.x - w + 16) / 2, 16), k, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, U.DARK)
	return r.size.x


func _hints() -> void:
	var x := 10.0
	var y := size.y - 32
	for kv in keys:
		x += _keycap(kv[0], Vector2(x, y)) + 4
		x += text(kv[1], Vector2(x, y + 17), 12, U.CREAM, U.BOLD, 4) + 8


func _prompt(label: String) -> void:
	var lw := U.BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var kw := U.BOLD.get_string_size(use_key, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16
	var w := maxf(kw, 26) + lw + 34
	var bob := roundf(sin(t * 5.0) * 2.0)
	var r := Rect2(Vector2(roundf((size.x - w) / 2), size.y - 84 + bob), Vector2(w, 40))
	draw_style_box(_dark, r)
	var k := _keycap(use_key, r.position + Vector2(10, 8), true)
	text(label, r.position + Vector2(10 + k + 10, 25), 14, U.GOLD_L)
	# стрелочка вниз
	var c := Vector2(roundf(r.get_center().x), r.end.y)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-7, -3), c + Vector2(7, -3), c + Vector2(0, 5)]), U.DARK)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -3), c + Vector2(4, -3), c + Vector2(0, 1)]), Color("#4a2c1c"))
