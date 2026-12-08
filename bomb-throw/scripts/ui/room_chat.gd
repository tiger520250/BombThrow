extends CanvasLayer

const WorkshopSkin = preload("res://scripts/ui/workshop_skin.gd")
const Layout = preload("res://scripts/ui/mobile_layout.gd")

@onready var _lan := get_parent()
@onready var _toggle: Button = %Toggle
@onready var _panel: PanelContainer = %Panel
@onready var _history: RichTextLabel = %History
@onready var _draft: LineEdit = %Draft
@onready var _hint: Label = %Hint
@onready var _send: Button = %Send

var _unread := 0
var _keyboard_height := 0

func _ready() -> void:
	$Controls.theme = WorkshopSkin.create()
	_draft.max_length = _lan.CHAT_LIMIT
	_toggle.toggled.connect(_toggle_panel)
	_send.pressed.connect(_submit)
	_draft.text_submitted.connect(func(_value: String) -> void: _submit())
	_draft.text_changed.connect(func(value: String) -> void:
		_send.disabled = value.strip_edges().is_empty()
		_hint.hide())
	_send.disabled = true
	_lan.chat_changed.connect(_update_history)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_update_history(false)
	set_process(false)

func _toggle_panel(open: bool) -> void:
	_panel.visible = open
	_unread = 0
	_toggle.text = "聊天"
	_hint.hide()
	if open:
		_draft.grab_focus()
		_history.scroll_to_line(maxi(0, _history.get_line_count() - 1))
	else:
		_draft.release_focus()
	_keyboard_height = 0
	set_process(open and OS.has_feature("mobile"))
	_layout()

func _submit() -> void:
	var error: String = _lan.send_chat(_draft.text)
	if error.is_empty():
		_draft.clear()
		_send.disabled = true
		_hint.hide()
	else:
		_hint.text = error
		_hint.show()
	_draft.grab_focus()

func _update_history(new_message: bool) -> void:
	var lines: PackedStringArray = _lan.chat_history
	_history.text = "\n".join(lines) if not lines.is_empty() else "暂无消息"
	if not _panel.visible and new_message:
		_unread = mini(99, _unread + 1)
		_toggle.text = "聊天 (%d)" % _unread

func _input(event: InputEvent) -> void:
	if _panel.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		# Let the IME handle cancellation while composing.
		if not _draft.has_ime_text() and (_draft.has_focus() or _toggle.has_focus() or _send.has_focus()):
			_toggle.button_pressed = false
			get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	var height := DisplayServer.virtual_keyboard_get_height()
	if height != _keyboard_height:
		_keyboard_height = height
		_layout()

func _layout() -> void:
	var bounds := Layout.safe_rect($Controls)
	var button_height := Layout.BUTTON_HEIGHT if Layout.active() else 36
	var right := bounds.end.x
	var top := bounds.position.y
	var footer := bounds.end.y
	if _keyboard_height > 0:
		var bottom_pixel := DisplayServer.window_get_size().y - _keyboard_height
		var viewport_y := (get_viewport().get_screen_transform().affine_inverse() * Vector2(0, bottom_pixel)).y
		footer = minf(footer, viewport_y - Layout.EDGE)
	_toggle.size = Vector2(108, button_height)
	_toggle.position = Vector2(right - _toggle.size.x - (86 if Layout.active() else 0), top)
	top += button_height + 5
	var width := minf(375, bounds.size.x)
	_panel.position = Vector2(right - width, top)
	_panel.size = Vector2(width, clampf(footer - top, 90, 228))
	_send.custom_minimum_size.y = button_height
