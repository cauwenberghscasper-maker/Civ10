extends RefCounted
class_name UI
## Avontuurlijke UI-stijl: donker hout, perkament, koperen randen. Grote knoppen voor duimen.

const WOOD := Color("2a1f18")
const WOOD2 := Color("3b2c21")
const PARCH := Color("efe3c8")
const INK := Color("2b2118")
const BRASS := Color("c9a25a")
const GOLD := Color("f2c14e")
const PROD := Color("e08a4a")
const SCI := Color("6fb7e8")
const CULT := Color("c27ae0")
const GOOD := Color("8fcf6a")
const BAD := Color("e8645a")

static var theme: Theme
static var title_font: Font
static var body_font: Font
static var bold_font: Font


static func build_theme() -> Theme:
	if theme:
		return theme
	title_font = load("res://assets/fonts/cinzel-700.woff2")
	body_font = load("res://assets/fonts/nunito-600.woff2")
	bold_font = load("res://assets/fonts/nunito-800.woff2")
	theme = Theme.new()
	theme.default_font = body_font
	theme.default_font_size = 18
	var panel := box(Color(WOOD, 0.94), BRASS, 2, 14)
	panel.content_margin_left = 16
	panel.content_margin_right = 16
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	panel.shadow_color = Color(0, 0, 0, 0.45)
	panel.shadow_size = 10
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "Panel", panel)
	var bn := box(WOOD2, Color(BRASS, 0.7), 2, 10)
	var bh := box(Color("4a382a"), BRASS, 2, 10)
	var bp := box(Color("5a4330"), GOLD, 2, 10)
	var bd := box(Color(WOOD2, 0.5), Color(BRASS, 0.25), 2, 10)
	for b in [bn, bh, bp, bd]:
		b.content_margin_left = 14
		b.content_margin_right = 14
		b.content_margin_top = 8
		b.content_margin_bottom = 8
	theme.set_stylebox("normal", "Button", bn)
	theme.set_stylebox("hover", "Button", bh)
	theme.set_stylebox("pressed", "Button", bp)
	theme.set_stylebox("disabled", "Button", bd)
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_color", "Button", PARCH)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", GOLD)
	theme.set_color("font_disabled_color", "Button", Color(PARCH, 0.4))
	theme.set_font("font", "Button", bold_font)
	theme.set_color("font_color", "Label", PARCH)
	var le := box(Color("1d1611"), BRASS, 2, 10)
	le.content_margin_left = 12
	le.content_margin_right = 12
	theme.set_stylebox("normal", "LineEdit", le)
	theme.set_stylebox("focus", "LineEdit", le)
	theme.set_color("font_color", "LineEdit", PARCH)
	theme.set_font_size("font_size", "LineEdit", 28)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(BRASS, 0.5)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	theme.set_stylebox("grabber", "VScrollBar", sb)
	var pb_bg := box(Color("1d1611"), Color(BRASS, 0.5), 1, 6)
	var pb_fill := box(GOOD, Color(0, 0, 0, 0), 0, 6)
	theme.set_stylebox("background", "ProgressBar", pb_bg)
	theme.set_stylebox("fill", "ProgressBar", pb_fill)
	theme.set_stylebox("grabber_highlight", "VScrollBar", sb)
	return theme


static func box(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	return s


static func label(text: String, size := 18, col := PARCH, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if font:
		l.add_theme_font_override("font", font)
	return l


static func title(text: String, size := 30) -> Label:
	var l := label(text, size, GOLD, title_font)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 4)
	return l


static func button(text: String, cb: Callable, min_w := 0, h := 52) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, h)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(func():
		Sfx.play("ui")
		cb.call())
	return b


static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func panel() -> PanelContainer:
	return PanelContainer.new()


static func clear(n: Node) -> void:
	for c in n.get_children():
		c.queue_free()
