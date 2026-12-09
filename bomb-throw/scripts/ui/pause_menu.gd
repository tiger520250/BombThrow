extends CanvasLayer

const WorkshopSkin = preload("res://scripts/ui/workshop_skin.gd")
const MobileLayout = preload("res://scripts/ui/mobile_layout.gd")
const POINTING_CURSOR_PATH := "res://assets/ui/branding/cursor_hand.png"
const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
const VOLUME_LABELS := ["总音量", "音乐", "音效"]
const MAX_VOLUME := 150
const SPEEDS := [0.5, 1.0, 1.5, 2.0]
const SPEED_LABELS := ["0.5×", "1×", "1.5×", "2×"]
const GOLD := Color("#e4bd83")
const MUTED := Color("#bac5bc")

var _settings_path := "user://settings.cfg"
var _volumes: Array[int] = [100, 100, 100]
var _bus_defaults: Array[float] = []
var _speed_index := 1
var _match_active := false
var _local_network := false
var _settings_dirty := false
var _overlay: ColorRect
var _title: Label
var _return_hint: Label
var _continue_button: Button
var _home_button: Button
var _quit_button: Button
var _fullscreen_button: Button
var _speed_buttons: Array[Button] = []
var _volume_sliders: Array[HSlider] = []
var _volume_values: Array[Label] = []
var _previous_focus: Control
var _previous_cursor := Input.CURSOR_ARROW
var _mobile_button: Button
var _mobile := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_mobile = MobileLayout.active()
	if OS.has_feature("pc") and DisplayServer.get_name() != "headless" and ResourceLoader.exists(POINTING_CURSOR_PATH):
		Input.set_custom_mouse_cursor(load(POINTING_CURSOR_PATH), Input.CURSOR_POINTING_HAND, Vector2(5, 3))
	if _mobile:
		get_window().content_scale_size = MobileLayout.DESIGN_SIZE
		get_tree().auto_accept_quit = false
		get_tree().quit_on_go_back = false
		_mobile_button = _button(self, "暂停", _toggle_menu)
		_mobile_button.theme = WorkshopSkin.create()
		_mobile_button.size = Vector2(78, MobileLayout.BUTTON_HEIGHT)
		get_viewport().size_changed.connect(_position_mobile_button)
		_position_mobile_button()
	for bus_name in BUSES:
		var bus := AudioServer.get_bus_index(bus_name)
		_bus_defaults.append(AudioServer.get_bus_volume_db(bus) if bus >= 0 else 0.0)
	_load_settings()
	_build_menu()

func set_match_active(active: bool, local_network: bool = false) -> void:
	_match_active = active
	_local_network = local_network
	for button in _speed_buttons:
		button.disabled = local_network
	if _mobile_button != null:
		_mobile_button.text = "暂停" if active and not local_network else "设置"
	Engine.time_scale = SPEEDS[_speed_index] if active and not local_network else 1.0

func dismiss() -> void:
	if _overlay.visible:
		_close_menu(false)

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if event.keycode != KEY_ESCAPE and event.physical_keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if not event.echo:
		_toggle_menu()

func _position_mobile_button() -> void:
	var bounds := MobileLayout.safe_rect(_mobile_button)
	_mobile_button.position = Vector2(bounds.end.x - _mobile_button.size.x, bounds.position.y)

func _toggle_menu() -> void:
	if get_tree().current_scene == null:
		return
	if _overlay.visible:
		_close_menu()
	else:
		_open_menu()

func _open_menu() -> void:
	var scene := get_tree().current_scene
	if scene.has_method(&"prepare_pause"):
		scene.prepare_pause()
	_previous_focus = get_viewport().gui_get_focus_owner()
	_previous_cursor = Input.get_current_cursor_shape()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	_title.text = "游戏暂停" if _match_active and not _local_network else "设置"
	_update_display_caption()
	_return_hint.visible = _match_active
	_return_hint.text = "返回主菜单会离开房间。" if _local_network else "返回主菜单会结束当前局，保留已结算的奖金。"
	get_tree().paused = not _local_network
	_overlay.show()
	if _mobile_button != null:
		_mobile_button.hide()
	_continue_button.grab_focus()

func _close_menu(restore_focus: bool = true) -> void:
	_save_settings()
	_overlay.hide()
	if _mobile_button != null:
		_mobile_button.show()
	get_tree().paused = false
	Input.set_default_cursor_shape(_previous_cursor if restore_focus else Input.CURSOR_ARROW)
	if restore_focus and is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	_previous_focus = null

func _return_home() -> void:
	var scene := get_tree().current_scene
	_close_menu(false)
	if is_instance_valid(scene) and scene.has_method(&"return_to_main_menu"):
		scene.return_to_main_menu()

func _quit() -> void:
	_save_settings()
	get_tree().quit()

func _toggle_fullscreen() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED if _is_fullscreen() else Window.MODE_FULLSCREEN
	_update_display_caption()

func _is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]

func _update_display_caption() -> void:
	_fullscreen_button.text = "切换为窗口" if _is_fullscreen() else "切换为全屏"

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_settings()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _mobile:
		_toggle_menu()
	elif what == NOTIFICATION_APPLICATION_PAUSED and _mobile and _match_active and not get_tree().paused:
		_open_menu()

func _load_settings() -> void:
	var settings := ConfigFile.new()
	settings.load(_settings_path)
	for index in BUSES.size():
		_volumes[index] = clampi(int(settings.get_value("audio", String(BUSES[index]), 100)), 0, MAX_VOLUME)
		_apply_volume(index)
	_speed_index = clampi(int(settings.get_value("gameplay", "speed_index", 1)), 0, SPEEDS.size() - 1)

func _save_settings() -> void:
	if not _settings_dirty:
		return
	var settings := ConfigFile.new()
	for index in BUSES.size():
		settings.set_value("audio", String(BUSES[index]), _volumes[index])
	settings.set_value("gameplay", "speed_index", _speed_index)
	_settings_dirty = settings.save(_settings_path) != OK

func _set_volume(value: float, index: int) -> void:
	_volumes[index] = int(value)
	_volume_values[index].text = "%d%%" % _volumes[index]
	_apply_volume(index)
	_settings_dirty = true

func _apply_volume(index: int) -> void:
	var bus := AudioServer.get_bus_index(BUSES[index])
	if bus < 0:
		return
	var volume := _volumes[index]
	AudioServer.set_bus_mute(bus, volume == 0)
	AudioServer.set_bus_volume_db(bus, _bus_defaults[index] + linear_to_db(maxi(1, volume) / 100.0))

func _set_speed(index: int) -> void:
	_speed_index = index
	_sync_speed_buttons()
	set_match_active(_match_active, _local_network)
	_settings_dirty = true

func _sync_speed_buttons() -> void:
	for index in _speed_buttons.size():
		var button := _speed_buttons[index]
		button.set_pressed_no_signal(index == _speed_index)
		button.theme_type_variation = &"BombChoice" if index == _speed_index else &"CompactButton"

func _build_menu() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(0.012, 0.019, 0.016, 0.72)
	_overlay.theme = WorkshopSkin.create()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 454
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 13)
	panel.add_child(rows)
	_title = _label(rows, "", 27, WorkshopSkin.PAPER)
	for index in BUSES.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		rows.add_child(row)
		_label(row, VOLUME_LABELS[index], 16, WorkshopSkin.PAPER).custom_minimum_size.x = 56
		var slider := HSlider.new()
		slider.max_value = MAX_VOLUME
		slider.step = 1
		slider.custom_minimum_size.y = 38 if _mobile else 23
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.set_value_no_signal(_volumes[index])
		slider.value_changed.connect(_set_volume.bind(index))
		row.add_child(slider)
		_volume_sliders.append(slider)
		var value := _label(row, "%d%%" % _volumes[index], 15, MUTED)
		value.custom_minimum_size.x = 46
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_volume_values.append(value)
	_label(rows, "游戏速度", 16, GOLD)
	var speeds := HBoxContainer.new()
	speeds.add_theme_constant_override("separation", 8)
	rows.add_child(speeds)
	for index in SPEEDS.size():
		var button := _button(speeds, SPEED_LABELS[index], _set_speed.bind(index))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		_speed_buttons.append(button)
	_sync_speed_buttons()
	_fullscreen_button = _button(rows, "切换为窗口", _toggle_fullscreen)
	_fullscreen_button.visible = not _mobile
	_continue_button = _button(rows, "继续", _close_menu)
	_continue_button.theme_type_variation = &"BombChoice"
	_continue_button.custom_minimum_size.y = MobileLayout.BUTTON_HEIGHT if _mobile else 44
	_return_hint = _label(rows, "返回主菜单会结束当前局，保留已结算的奖金。", 13, MUTED)
	_return_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 8)
	rows.add_child(navigation)
	_quit_button = _button(navigation, "退出游戏", _quit)
	_home_button = _button(navigation, "返回主菜单", _return_home)
	_home_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var focus_order: Array[Control] = []
	focus_order.append_array(_volume_sliders)
	focus_order.append_array(_speed_buttons)
	if not _mobile:
		focus_order.append(_fullscreen_button)
	focus_order.append_array([_continue_button, _quit_button, _home_button])
	for index in focus_order.size():
		focus_order[index].focus_next = focus_order[index].get_path_to(focus_order[(index + 1) % focus_order.size()])
		focus_order[index].focus_previous = focus_order[index].get_path_to(focus_order[index - 1])
	_overlay.hide()

func _label(parent: Control, value: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label

func _button(parent: Node, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = MobileLayout.BUTTON_HEIGHT if _mobile else 34
	button.theme_type_variation = &"CompactButton"
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button
