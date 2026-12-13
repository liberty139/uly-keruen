extends RefCounted
## Помощники интерфейса в пиксельном стиле: рамки-«пергамент», пиксельный шрифт, полоски, значки товаров.

const FONT := preload("res://assets/fonts/NotoSans-Regular.ttf")
const BOLD := preload("res://assets/fonts/NotoSans-Bold.ttf")
const PIX := preload("res://assets/fonts/PressStart2P.ttf")
const TITLE := PIX
const ICONS := preload("res://assets/sprites/icons.png")
const ICON_NAMES := ["silk", "spice", "metal", "ceramic", "wool", "leather", "grain", "horse", "camel", "coin", "tandyr", "map", "weight", "box", "sun", "scroll", "star", "star_off", "pin"]

const PAPER := Color("#f6e2b8")
const PAPER_D := Color("#efd6a6")
const INK := Color("#2b1812")
const INK_L := Color("#7a5236")
const SEL := Color("#f6c873")
const GOOD := Color("#3f6f1f")
const BAD := Color("#a8322a")
const CREAM := Color("#fff1d6")
const GOLD := Color("#e8a93a")
const GOLD_L := Color("#ffd27a")
const CRIMSON := Color("#b8323a")
const SAFFRON := Color("#f09a2c")
const DARK := Color("#2b1812")
const BROWN := Color("#6b4026")


static func theme() -> Theme:
	var pf: FontFile = PIX
	pf.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	pf.hinting = TextServer.HINTING_NONE
	pf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 15
	t.set_color("font_color", "Label", INK)
	return t


static func frame(name: String, pad := 12) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/%s.png" % name)
	sb.set_texture_margin_all(9)
	sb.set_content_margin_all(pad)
	return sb


static func panel(kind := "panel", pad := 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", frame(kind, pad))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


static func label(text: String, size := 15, col := INK, font: Font = null, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if font:
		l.add_theme_font_override("font", font)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Пиксельная надпись (размер кратен 8 — так буквы чёткие).
static func pix(text: String, size := 16, col := INK, wrap := false) -> Label:
	var l := label(text, size, col, PIX, wrap)
	l.add_theme_constant_override("line_spacing", int(size / 2))
	return l


static func vbox(sep := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func row(selected: bool, pad := 6) -> PanelContainer:
	var p := PanelContainer.new()
	if selected:
		p.add_theme_stylebox_override("panel", frame("row_sel", pad))
	else:
		var sb := StyleBoxEmpty.new()
		sb.set_content_margin_all(pad)
		p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


## Пиксельная полоска прогресса.
static func bar(frac: float, col: Color, w := 160.0, h := 12.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): draw_bar(c, frac, col))
	return c


static func draw_bar(c: CanvasItem, frac: float, col: Color, r := Rect2()) -> void:
	var rect := r if r.size != Vector2.ZERO else Rect2(Vector2.ZERO, (c as Control).size)
	c.draw_rect(rect, DARK)
	c.draw_rect(rect.grow(-3), Color("#5a3a26"))
	var f := clampf(frac, 0.0, 1.0)
	if f > 0.0:
		var fr := Rect2(rect.position + Vector2(3, 3), Vector2(maxf((rect.size.x - 6) * f, 3), rect.size.y - 6))
		c.draw_rect(fr, col)
		c.draw_rect(Rect2(fr.position, Vector2(fr.size.x, 3)), col.lightened(0.35))


## Значок товара из атласа, увеличенный в scale раз.
static func gicon(name: String, scale := 2) -> TextureRect:
	var at := AtlasTexture.new()
	at.atlas = ICONS
	at.region = Rect2(maxi(0, ICON_NAMES.find(name)) * 14, 0, 14, 14)
	var tr := TextureRect.new()
	tr.texture = at
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.custom_minimum_size = Vector2(14, 14) * scale
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func spacer(w := 0.0, h := 0.0, expand := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
