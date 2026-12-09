extends Control

const MobileLayout = preload("res://scripts/ui/mobile_layout.gd")

signal cancel_requested
signal landed_in_bin
signal closed

const CABINET_SIZE := Vector2(970, 610)
const CABINET_MAX_SCALE := 0.90
const SCREEN_RECT := Rect2(325, 176, 345, 194)
const SCREEN_SIZE := Vector2(384, 216)
const GOAL := 7
const PLAYER_X := 84.0
const RADIUS := 9.0
const BOMB_RADIUS := 13.0
const BOMB_GAP := 74.0
const HIGH_PASS := 76.0
const LOW_PASS := 140.0
const FIRST_GATE := 238.0
const SPACING := 154.0
const SPEED := 122.0
const GRAVITY := 335.0
const JUMP := -122.0
const BIN_TIME := 0.85
const ART := {
	"cabinet": preload("res://assets/ui/discard_minigame/cabinet.png"),
	"background": preload("res://assets/ui/discard_minigame/background.png"),
	"bomb": preload("res://assets/ui/discard_minigame/bomb.png"),
	"bin": preload("res://assets/ui/discard_minigame/bin.png"),
	"bin_lip": preload("res://assets/ui/discard_minigame/bin_lip.png"),
}

enum Phase { READY, FLYING, CRASHED, BIN, CLOSING }

var passed := 0
var route: Array[float] = []
var phase := Phase.READY
var _body: Control
var _screen: Control
var _hint: Label
var _clock: Label
var _retry: Button
var _cancel: Button
var _icon: Texture2D
var _slide := 1.0
var _motion: Tween
var _offset := 0.0
var _y := 108.0
var _velocity := 0.0
var _first_group := 0
var _bin_elapsed := 0.0
var _entry_y := 108.0
var _ready_to_play := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = preload("res://scripts/ui/workshop_skin.gd").create()
	_body = Control.new()
	_body.size = CABINET_SIZE
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_body.draw.connect(_draw_cabinet)
	_screen = Control.new()
	_screen.position = SCREEN_RECT.position
	_screen.size = SCREEN_RECT.size
	_screen.clip_contents = true
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_screen.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_body.add_child(_screen)
	_screen.draw.connect(_draw_screen)
	_screen.gui_input.connect(_screen_input)
	if MobileLayout.active():
		gui_input.connect(_on_cabinet_tap)
	_clock = _label(Rect2(321, 119, 350, 28), 19, Color("#ffd789"))
	_hint = _label(Rect2(330, 293, 333, 65), 19, Color("#fff1c9"))
	_retry = _button("重试", Rect2(259, 470, 138, 41), _retry_route)
	_cancel = _button("取消丢弃", Rect2(529, 470, 171, 41), func() -> void: cancel_requested.emit())
	resized.connect(_position_body)
	hide()

func _label(area: Rect2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = area.position
	label.size = area.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#191710"))
	label.add_theme_constant_override("outline_size", 6)
	_body.add_child(label)
	return label

func _button(caption: String, area: Rect2, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.position = area.position
	button.size = area.size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	_body.add_child(button)
	return button

func open(icon: Texture2D, previous_route: Array[float], progress: int, pace: float) -> void:
	if _motion:
		_motion.kill()
	_icon = icon
	route = previous_route.duplicate()
	if route.is_empty():
		var first_is_high := randi_range(0, 1) == 0
		for group in GOAL:
			var high := (group % 2 == 0) == first_is_high
			route.append(HIGH_PASS if high else LOW_PASS)
	set_action_time(-1)
	_prepare(progress)
	_cancel.disabled = false
	show()
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	_ready_to_play = false
	if pace < 0.05:
		_set_slide(0.0)
		_finish_opening()
	else:
		_set_slide(1.0)
		_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_method(_set_slide, 1.0, 0.0, 0.48 * pace)
		_motion.tween_callback(_finish_opening)

func _finish_opening() -> void:
	_ready_to_play = true
	if passed == GOAL:
		_begin_bin()

func close(pace: float, immediate: bool = false) -> void:
	if not visible:
		return
	phase = Phase.CLOSING
	_ready_to_play = false
	_retry.hide()
	_cancel.disabled = true
	if _motion:
		_motion.kill()
	if immediate or pace < 0.05:
		_hide_cabinet()
		return
	_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_motion.tween_method(_set_slide, _slide, 1.0, 0.36 * pace)
	_motion.tween_callback(_hide_cabinet)

func set_action_time(seconds: int, unlimited := false) -> void:
	_clock.text = "轮到你了 · 不限时" if unlimited else (
		"轮到你了 · 剩余 %d 秒" % seconds if seconds >= 0 else "")
	_update_buttons()

func _hide_cabinet() -> void:
	hide()
	closed.emit()

func _set_slide(value: float) -> void:
	_slide = value
	_position_body()
	queue_redraw()

func _position_body() -> void:
	var fit := minf(1.0, minf(size.x / CABINET_SIZE.x, size.y / CABINET_SIZE.y)) * CABINET_MAX_SCALE
	_body.scale = Vector2.ONE * fit
	var fitted := CABINET_SIZE * fit
	_body.position = (size - fitted) * 0.5 + Vector2.DOWN * (size.y + fitted.y) * 0.5 * _slide

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.016, 0.021, 0.018, (1.0 - _slide) * 0.45))

func _prepare(progress: int) -> void:
	passed = progress
	_first_group = progress
	_offset = 0.0
	_y = 108.0
	_velocity = 0.0
	phase = Phase.READY
	_hint.text = "点击屏幕开始" if progress < GOAL else ""
	_update_buttons()
	_screen.queue_redraw()

func _retry_route() -> void:
	_prepare(passed)

func _update_buttons() -> void:
	_retry.visible = phase == Phase.CRASHED
	_cancel.text = "返回行动" if not _clock.text.is_empty() else (
		"返回牌桌" if phase == Phase.CRASHED else "取消丢弃")

func _screen_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_screen.accept_event()
		_jump()

func _on_cabinet_tap(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_jump()

func _input(event: InputEvent) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_jump()

func _jump() -> void:
	if not _ready_to_play or phase not in [Phase.READY, Phase.FLYING]:
		return
	phase = Phase.FLYING
	_hint.text = ""
	_velocity = JUMP

func _physics_process(delta: float) -> void:
	if not visible or not _ready_to_play:
		return
	match phase:
		Phase.FLYING:
			# Smaller steps keep collisions consistent at the 2× table speed.
			var steps := maxi(1, ceili(delta * 120.0))
			for step in steps:
				_fly(delta / steps)
				if phase != Phase.FLYING:
					break
		Phase.BIN:
			_bin_elapsed = minf(_bin_elapsed + delta, BIN_TIME)
			if _bin_elapsed >= BIN_TIME:
				_ready_to_play = false
				landed_in_bin.emit()
	_screen.queue_redraw()

func _fly(delta: float) -> void:
	_velocity += GRAVITY * delta
	_y += _velocity * delta
	_offset += SPEED * delta
	if _y - RADIUS <= 0.0 or _y + RADIUS >= SCREEN_SIZE.y:
		_crash()
		return
	for group in range(passed, GOAL):
		var x := _gate_x(group)
		if x - BOMB_RADIUS > PLAYER_X + RADIUS:
			break
		if x + BOMB_RADIUS < PLAYER_X - RADIUS:
			passed += 1
			continue
		for bomb in _bomb_centers(group):
			if Vector2(PLAYER_X, _y).distance_squared_to(bomb) < pow(RADIUS + BOMB_RADIUS, 2.0):
				_crash()
				return
	if passed == GOAL:
		_begin_bin()

func _gate_x(group: int) -> float:
	return FIRST_GATE + (group - _first_group) * SPACING - _offset

func _bomb_centers(group: int) -> Array[Vector2]:
	var x := _gate_x(group)
	var upper := route[group] - BOMB_GAP * 0.5
	var lower := route[group] + BOMB_GAP * 0.5
	var centers: Array[Vector2] = []
	for side in [-1.0, 1.0]:
		var y: float = upper if side < 0.0 else lower
		while y > -BOMB_RADIUS and y < SCREEN_SIZE.y + BOMB_RADIUS:
			centers.append(Vector2(x, y))
			y += side * (BOMB_RADIUS * 2.0 + 1.0)
	return centers

func _crash() -> void:
	phase = Phase.CRASHED
	_hint.text = ""
	_update_buttons()

func _begin_bin() -> void:
	phase = Phase.BIN
	_entry_y = _y
	_bin_elapsed = 0.0
	_hint.text = ""

func _draw_cabinet() -> void:
	_body.draw_texture_rect(ART.cabinet, Rect2(Vector2.ZERO, CABINET_SIZE), false)

func _draw_screen() -> void:
	_screen.draw_set_transform(Vector2.ZERO, 0.0, _screen.size / SCREEN_SIZE)
	_screen.draw_texture_rect(ART.background, Rect2(Vector2.ZERO, SCREEN_SIZE), false)
	for y in range(0, int(SCREEN_SIZE.y), 4):
		_screen.draw_line(Vector2(0, y), Vector2(SCREEN_SIZE.x, y), Color(0, 0, 0, 0.10))
	if phase == Phase.BIN or (phase == Phase.CLOSING and passed == GOAL and _bin_elapsed > 0.0):
		_draw_bin()
	else:
		if phase != Phase.CRASHED:
			for group in range(passed, GOAL):
				var x := _gate_x(group)
				if x > SCREEN_SIZE.x:
					break
				_draw_gate(group)
		_draw_icon(Vector2(PLAYER_X, _y), 25.0)
	if phase == Phase.CRASHED:
		_screen.draw_rect(Rect2(Vector2.ZERO, SCREEN_SIZE), Color(0.18, 0.04, 0.025, 0.52))

func _draw_gate(group: int) -> void:
	for point in _bomb_centers(group):
		_screen.draw_texture_rect(ART.bomb, Rect2(point - Vector2(13, 20), Vector2(26, 33)), false)

func _draw_icon(point: Vector2, width: float) -> void:
	if _icon:
		var dimensions := _icon.get_size()
		var scaled := dimensions * width / maxf(dimensions.x, dimensions.y)
		_screen.draw_texture_rect(_icon, Rect2((point - scaled * 0.5).round(), scaled.round()), false)

func _draw_bin() -> void:
	var fraction := _bin_elapsed / BIN_TIME
	var center := lerpf(413.0, 257.0, smoothstep(0.0, 0.64, fraction))
	var box := Rect2(center - 29.0, 153.0, 58.0, 57.0)
	_screen.draw_texture_rect(ART.bin, box, false)
	var point := Vector2(lerpf(PLAYER_X, center, smoothstep(0.0, 0.73, fraction)),
		lerpf(_entry_y, 187.0, smoothstep(0.34, 1.0, fraction)))
	if fraction < 1.0:
		_draw_icon(point, lerpf(25.0, 17.0, fraction))
	var front := Rect2(box.position + Vector2(2, 25), Vector2(box.size.x - 4, 30))
	_screen.draw_texture_rect(ART.bin_lip, front, false)
