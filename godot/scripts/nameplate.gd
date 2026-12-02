extends Sprite3D
## Табелка с името над играч: стъклена плочка с оранжева рамка (като интерфейса),
## името и значка с ранга в цветовете от профила. Докато говори – зелена рамка и „●“.
## Рисува се веднъж в малък SubViewport (само когато нещо се промени) и стои с еднакъв
## размер на екрана, колкото и далеч да е играчът.

const UI := preload("res://scripts/ui_theme.gd")
const Accounts := preload("res://scripts/accounts.gd")

var vp: SubViewport
var panel: PanelContainer
var name_l: Label
var dot: Label
var chip: PanelContainer
var chip_l: Label
var style: StyleBoxFlat
var chip_style: StyleBoxFlat
var nick := ""
var level := 0
var speaking := false


func _ready() -> void:
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.size = Vector2i(600, 72)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var root := Control.new()
	root.size = Vector2(600, 72)
	vp.add_child(root)
	panel = PanelContainer.new()
	style = StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.045, 0.07, 0.86)
	style.set_corner_radius_all(14)
	style.border_color = UI.ACCENT
	style.set_border_width_all(3)
	style.content_margin_left = 14
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	style.skew = Vector2(UI.SKEW * 0.5, 0)
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	dot = UI.label(26, Color(0.45, 1.0, 0.55), 900, false, false)
	dot.text = "●"
	row.add_child(dot)
	name_l = UI.label(28, UI.TEXT, 800, false, false)
	row.add_child(name_l)
	chip = PanelContainer.new()
	chip_style = StyleBoxFlat.new()
	chip_style.set_corner_radius_all(7)
	chip_style.content_margin_left = 9
	chip_style.content_margin_right = 9
	chip_style.content_margin_top = 1
	chip_style.content_margin_bottom = 1
	chip_style.skew = Vector2(UI.SKEW, 0)
	chip.add_theme_stylebox_override("panel", chip_style)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip_l = UI.label(17, Color.WHITE, 800, true, false)
	chip.add_child(chip_l)
	row.add_child(chip)
	texture = vp.get_texture()
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true
	fixed_size = true
	pixel_size = 0.0017
	render_priority = 10
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visibility_range_end = 250.0
	_redraw()


func setup(p_nick: String, p_level: int) -> void:
	nick = p_nick
	level = p_level
	if vp != null:
		_redraw()


func set_level(l: int) -> void:
	if l != level:
		level = l
		_redraw()


func set_speaking(on: bool) -> void:
	if on != speaking:
		speaking = on
		_redraw()


func _redraw() -> void:
	name_l.text = nick
	dot.visible = speaking
	style.border_color = Color(0.45, 1.0, 0.55) if speaking else UI.ACCENT
	chip_l.text = Accounts.rank_name(level)
	chip_style.bg_color = UI.rank_color(level)
	# плочката – колкото е съдържанието, центрирана в изгледа
	panel.reset_size()
	var sz := panel.get_combined_minimum_size()
	panel.size = sz
	panel.position = Vector2((vp.size.x - sz.x) / 2.0, (vp.size.y - sz.y) / 2.0)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
