extends RefCounted

const NORMAL = preload("res://assets/ui/workshop/button.png")
const HOVER = preload("res://assets/ui/workshop/hover.png")
const PRESSED = preload("res://assets/ui/workshop/pressed.png")
const SELECTED = preload("res://assets/ui/workshop/selected.png")
const DISABLED = preload("res://assets/ui/workshop/disabled.png")
const PANEL = preload("res://assets/ui/workshop/panel.png")
const PAPER := Color("#f3e8d4")

static func create() -> Theme:
	var theme := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC"])
	theme.default_font = font
	var normal := _box(NORMAL, Vector2(18, 11), Vector2(23, 6))
	var hover := _box(HOVER, Vector2(18, 11), Vector2(23, 6))
	var pressed := _box(PRESSED, Vector2(18, 11), Vector2(23, 6))
	var selected := _box(SELECTED, Vector2(18, 11), Vector2(23, 6))
	var focus := _box(HOVER, Vector2(18, 6), Vector2.ZERO)
	focus.draw_center = false
	focus.modulate_color.a = 0.62
	focus.set_expand_margin_all(3.0)
	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("hover_pressed", "Button", pressed)
	theme.set_stylebox("disabled", "Button", _box(DISABLED, Vector2(18, 11), Vector2(23, 6)))
	theme.set_stylebox("focus", "Button", focus)
	theme.set_type_variation("BombChoice", "Button")
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		theme.set_stylebox(state, "BombChoice", selected)
	theme.set_stylebox("panel", "PanelContainer", _box(PANEL, Vector2(35, 13), Vector2(27, 12)))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Button", PAPER)
	theme.set_color("font_disabled_color", "Button", Color("#a29b88"))
	theme.set_font_size("font_size", "Button", 17)
	theme.set_type_variation("CompactButton", "Button")
	theme.set_font_size("font_size", "CompactButton", 14)
	theme.set_stylebox("normal", "CompactButton", _box(NORMAL, Vector2(13, 8), Vector2(12, 4)))
	theme.set_stylebox("hover", "CompactButton", _box(HOVER, Vector2(13, 8), Vector2(12, 4)))
	theme.set_stylebox("pressed", "CompactButton", _box(PRESSED, Vector2(13, 8), Vector2(12, 4)))
	theme.set_stylebox("disabled", "CompactButton", _box(DISABLED, Vector2(13, 8), Vector2(12, 4)))
	return theme

static func _box(texture: Texture2D, edge: Vector2, padding: Vector2) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var across: bool = side == SIDE_LEFT or side == SIDE_RIGHT
		box.set_texture_margin(side, edge.x if across else edge.y)
		box.set_content_margin(side, padding.x if across else padding.y)
	return box
