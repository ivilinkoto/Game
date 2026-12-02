extends RefCounted
## Общият стил на интерфейса: шрифт (Exo 2), цветове, „стъклени“ панели и скосени бутони.
## Всички екрани ползват това – така играта изглежда като едно цяло.

const ACCENT := Color(1.0, 0.62, 0.16)          # оранжево
const ACCENT2 := Color(1.0, 0.36, 0.18)         # към червено (за преливане)
const TEAL := Color(0.2, 0.85, 0.76)
const GOOD := Color(0.42, 0.93, 0.55)
const WARN := Color(1.0, 0.74, 0.25)
const BAD := Color(1.0, 0.36, 0.32)
const TEXT := Color(0.96, 0.97, 1.0)
const MUTED := Color(0.62, 0.68, 0.77)
const GLASS := Color(0.035, 0.05, 0.075, 0.8)
const GLASS_HI := Color(0.06, 0.085, 0.12, 0.92)
const LINE := Color(1, 1, 1, 0.09)
const SKEW := 0.22                               # наклон на бутоните и етикетите

static var _fonts := {}


## Шрифт с дадена дебелина (400 нормален … 900 най-плътен); italic – наклонен (за заглавия и цифри)
static func font(weight := 500, italic := false) -> Font:
	var key := "%d%s" % [weight, "i" if italic else ""]
	if not _fonts.has(key):
		var base: FontFile = load("res://assets/fonts/Exo2-Italic.ttf" if italic else "res://assets/fonts/Exo2.ttf")
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[key] = fv
	return _fonts[key]


## Шрифтът по подразбиране за цялата игра (вкл. текстовете, рисувани в _draw)
static func install() -> void:
	ThemeDB.fallback_font = font(600)


static func glass(radius := 18, color := GLASS, border := LINE, margin := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.border_width_top = 2                       # по-светъл горен ръб – като стъкло
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	sb.anti_aliasing = true
	sb.content_margin_left = margin + 4
	sb.content_margin_right = margin + 4
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb


## Скосен „етикет“ (чип) – за ранг, заплащане и др.
static func chip(color: Color, margin := 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(6)
	sb.skew = Vector2(SKEW, 0)
	sb.anti_aliasing = true
	sb.content_margin_left = margin + 8
	sb.content_margin_right = margin + 8
	sb.content_margin_top = margin * 0.5
	sb.content_margin_bottom = margin * 0.5
	return sb


static func label(size: int, color := TEXT, weight := 600, italic := false, shadow := true) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font(weight, italic))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Голям скосен бутон. primary = оранжев (главно действие), иначе тъмно стъкло.
static func button(text: String, primary := true, size := Vector2(240, 64), font_size := 26) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_override("font", font(800, true))
	b.add_theme_font_size_override("font_size", font_size)
	var base := ACCENT if primary else Color(0.12, 0.16, 0.22, 0.92)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var c := base
		match st:
			"hover", "focus":
				c = base.lightened(0.1)
			"pressed":
				c = base.darkened(0.18)
			"disabled":
				c = Color(0.2, 0.23, 0.27, 0.9)
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(10)
		sb.skew = Vector2(SKEW, 0)
		sb.anti_aliasing = true
		if primary:
			sb.border_color = ACCENT2
			sb.border_width_bottom = 4                 # „дебелина“ – изглежда релефно
		else:
			sb.border_color = Color(1, 1, 1, 0.14)
			sb.set_border_width_all(1)
		sb.shadow_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.35) if primary and st != "disabled" else Color(0, 0, 0, 0.3)
		sb.shadow_size = 12 if primary else 6
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		b.add_theme_stylebox_override(st, sb)
	var fc := Color(0.1, 0.06, 0.02) if primary else TEXT
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.4))
	return b


## Поле за писане
static func edit(placeholder: String, size := Vector2(460, 60)) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.custom_minimum_size = size
	e.add_theme_font_override("font", font(600))
	e.add_theme_font_size_override("font_size", 26)
	e.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.35))
	e.add_theme_color_override("caret_color", ACCENT)
	e.add_theme_color_override("selection_color", Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.35))
	for st in ["normal", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.06 if st == "normal" else 0.1)
		sb.set_corner_radius_all(12)
		sb.border_color = Color(1, 1, 1, 0.1) if st == "normal" else ACCENT
		sb.set_border_width_all(0)
		sb.border_width_bottom = 2
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		e.add_theme_stylebox_override(st, sb)
	return e


## Цвят по стойност 0..1 (1 = добре)
## Цвят на значката с ранга (като в профила)
static func rank_color(level: int) -> Color:
	if level >= 5:
		return Color(0.85, 0.62, 0.12)          # основател – златно
	if level >= 2:
		return Color(0.75, 0.2, 0.2)
	if level >= 1:
		return Color(0.2, 0.45, 0.8)
	return Color(0.25, 0.3, 0.36)


static func level_color(v: float) -> Color:
	if v > 0.5:
		return GOOD
	if v > 0.2:
		return WARN
	return BAD


## Малка рисувана иконка (шрифтът няма такива символи): "user", "lock", "gear", "close", "target", "dot"
static func icon(kind: String, size := 24.0, color := Color(1, 1, 1, 0.6)) -> Control:
	var c := IconDraw.new()
	c.kind = kind
	c.color = color
	c.custom_minimum_size = Vector2(size, size)
	c.size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


class IconDraw extends Control:
	var kind := ""
	var color := Color.WHITE

	func _draw() -> void:
		var s := minf(size.x, size.y)
		var c := size / 2.0
		var w := maxf(1.5, s * 0.09)
		match kind:
			"user":
				draw_circle(c + Vector2(0, -s * 0.17), s * 0.19, color)
				draw_arc(c + Vector2(0, s * 0.42), s * 0.36, PI, TAU, 20, color, s * 0.13, true)
			"lock":
				draw_arc(c + Vector2(0, -s * 0.08), s * 0.2, PI, TAU, 16, color, w * 1.3, true)
				draw_line(c + Vector2(-s * 0.2, -s * 0.08), c + Vector2(-s * 0.2, s * 0.02), color, w * 1.3)
				draw_line(c + Vector2(s * 0.2, -s * 0.08), c + Vector2(s * 0.2, s * 0.02), color, w * 1.3)
				draw_rect(Rect2(c + Vector2(-s * 0.32, 0), Vector2(s * 0.64, s * 0.42)), color)
			"gear":
				for k in 8:
					var a := TAU * k / 8.0
					draw_line(c + Vector2(cos(a), sin(a)) * s * 0.2, c + Vector2(cos(a), sin(a)) * s * 0.42, color, s * 0.14)
				draw_circle(c, s * 0.3, color)
				draw_circle(c, s * 0.12, Color(0, 0, 0, 0.6))
			"close":
				draw_line(c - Vector2(s, s) * 0.28, c + Vector2(s, s) * 0.28, color, w * 1.4, true)
				draw_line(c + Vector2(-s, s) * 0.28, c + Vector2(s, -s) * 0.28, color, w * 1.4, true)
			"target":
				draw_arc(c, s * 0.3, 0, TAU, 24, color, w * 1.2, true)
				draw_circle(c, s * 0.1, color)
				for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					draw_line(c + d * s * 0.3, c + d * s * 0.46, color, w * 1.2)
			"plus", "minus":
				draw_line(c - Vector2(s * 0.28, 0), c + Vector2(s * 0.28, 0), color, w * 1.4)
				if kind == "plus":
					draw_line(c - Vector2(0, s * 0.28), c + Vector2(0, s * 0.28), color, w * 1.4)
			"dot":
				draw_circle(c, s * 0.3, color)
			"pin":                       # GPS: карфица
				draw_circle(c + Vector2(0, -s * 0.12), s * 0.26, color)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.22, -s * 0.02), c + Vector2(s * 0.22, -s * 0.02), c + Vector2(0, s * 0.44)]), color)
				draw_circle(c + Vector2(0, -s * 0.12), s * 0.1, Color(0, 0, 0, 0.7))
			"list":                      # легенда
				for k in 3:
					var y := c.y + (k - 1) * s * 0.26
					draw_circle(Vector2(c.x - s * 0.28, y), s * 0.07, color)
					draw_line(Vector2(c.x - s * 0.14, y), Vector2(c.x + s * 0.36, y), color, w * 1.2)
			"mic", "mic_off":            # микрофон
				draw_line(c + Vector2(0, -s * 0.3), c + Vector2(0, s * 0.02), color, s * 0.24)
				draw_circle(c + Vector2(0, -s * 0.3), s * 0.12, color)
				draw_circle(c + Vector2(0, s * 0.02), s * 0.12, color)
				draw_arc(c + Vector2(0, -s * 0.02), s * 0.24, 0.0, PI, 14, color, w, true)
				draw_line(c + Vector2(0, s * 0.22), c + Vector2(0, s * 0.38), color, w)
				draw_line(c + Vector2(-s * 0.14, s * 0.38), c + Vector2(s * 0.14, s * 0.38), color, w)
				if kind == "mic_off":
					draw_line(c + Vector2(-s * 0.36, -s * 0.36), c + Vector2(s * 0.36, s * 0.36), Color(1, 0.35, 0.3), w * 1.4, true)
			"sound", "mute":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.38, -s * 0.12), c + Vector2(-s * 0.2, -s * 0.12),
					c + Vector2(s * 0.02, -s * 0.34), c + Vector2(s * 0.02, s * 0.34), c + Vector2(-s * 0.2, s * 0.12),
					c + Vector2(-s * 0.38, s * 0.12)]), color)
				if kind == "sound":
					draw_arc(c + Vector2(s * 0.04, 0), s * 0.18, -0.9, 0.9, 10, color, w, true)
					draw_arc(c + Vector2(s * 0.04, 0), s * 0.34, -0.9, 0.9, 12, color, w, true)
				else:
					draw_line(c + Vector2(s * 0.14, -s * 0.16), c + Vector2(s * 0.42, s * 0.16), color, w * 1.2, true)
					draw_line(c + Vector2(s * 0.14, s * 0.16), c + Vector2(s * 0.42, -s * 0.16), color, w * 1.2, true)
