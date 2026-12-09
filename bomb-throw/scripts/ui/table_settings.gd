extends ColorRect

signal applied(config)
signal dismissed
signal bomb_preview(selection: int)

const Config = preload("res://scripts/data/match_config.gd")
const Catalog = preload("res://scripts/data/item_catalog.gd")
const ItemDefinition = preload("res://scripts/data/item_definition.gd")
const Mobile = preload("res://scripts/ui/mobile_layout.gd")
const MODES := ["2v2 团体赛", "斗地主", "1v1"]
const PAPER := Color("#f2e8d3")
const GOLD := Color("#e0bd7b")
const MUTED := Color("#b9b6a4")

var draft: Config
var editable: bool
var phase: Config.Mode
var landlord := true
var bombs := OptionButton.new()
var turn_time := OptionButton.new()
var round_starter: OptionButton
var numbers: Dictionary = {}
var checks: Dictionary = {}
var panel := PanelContainer.new()
var rows := VBoxContainer.new()
var body := ScrollContainer.new()
var columns := HBoxContainer.new()
var grid := GridContainer.new()
var modes := HBoxContainer.new()
var roles := HBoxContainer.new()
var count := Label.new()
var markers: Dictionary = {}

func open(config: Config, can_edit: bool, solo := true) -> void:
	draft = config.duplicate(true)
	editable = can_edit
	phase = draft.mode
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Color(0.015, 0.022, 0.020, 0.77)
	add_child(panel)
	panel.add_child(rows)
	rows.add_theme_constant_override("separation", 10)
	var header := HBoxContainer.new()
	rows.add_child(header)
	_label(header, "对局规则" if editable else "本房间规则", 26, PAPER).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(header, "开局 · " + MODES[draft.mode], 15, GOLD)
	rows.add_child(HSeparator.new())
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.follow_focus = true
	rows.add_child(body)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	body.add_child(columns)
	var settings := VBoxContainer.new()
	settings.custom_minimum_size.x = 228
	settings.add_theme_constant_override("separation", 8)
	columns.add_child(settings)
	_label(settings, "开局设置", 20, GOLD)
	for text in ["两者都有", "仅定时炸弹", "仅概率炸弹"]:
		bombs.add_item(text)
	_row(settings, "炸弹类型").add_child(bombs)
	bombs.custom_minimum_size.x = 124
	bombs.disabled = not editable
	bombs.select(draft.bomb_selection)
	bombs.item_selected.connect(func(index: int) -> void:
		draft.bomb_selection = index as Config.BombSelection
		bomb_preview.emit(index))
	turn_time.add_item("15 秒")
	turn_time.add_item("不限时")
	turn_time.custom_minimum_size.x = 124
	turn_time.disabled = not editable
	turn_time.select(int(draft.unlimited_turn_time))
	turn_time.item_selected.connect(func(index: int) -> void:
		draft.unlimited_turn_time = index == 1)
	_row(settings, "行动时间").add_child(turn_time)
	if solo and draft.mode == Config.Mode.DUEL:
		round_starter = OptionButton.new()
		round_starter.add_item("轮流起手")
		round_starter.add_item("仅自己首轮")
		round_starter.tooltip_text = "每轮换上新炸弹时，都由你起手。"
		round_starter.disabled = not editable
		round_starter.select(int(draft.solo_duel_player_starts_rounds))
		round_starter.item_selected.connect(func(index: int) -> void:
			draft.solo_duel_player_starts_rounds = index == 1)
		_row(settings, "每轮起手").add_child(round_starter)
	_number(settings, "生命上限", &"maximum_hp", 1, 12)
	if draft.mode == Config.Mode.LANDLORD:
		_number(settings, "地主初始生命", &"landlord_hp", 1, 12)
		_number(settings, "平民初始生命", &"farmer_hp", 1, 12)
	else:
		_number(settings, "初始生命", &"starting_hp", 1, 12)
	settings.add_child(HSeparator.new())
	_number(settings, "每轮最少发放", &"minimum_deal", 0, 8)
	_number(settings, "每轮最多发放", &"maximum_deal", 0, 8)
	columns.add_child(VSeparator.new())
	var items := VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 8)
	columns.add_child(items)
	var heading := HBoxContainer.new()
	items.add_child(heading)
	_label(heading, "道具池", 20, GOLD).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.add_theme_color_override("font_color", MUTED)
	heading.add_child(count)
	items.add_child(modes)
	for index in MODES.size():
		_tab(modes, MODES[index], _select_phase.bind(index))
	items.add_child(roles)
	_tab(roles, "地主", _select_role.bind(true))
	_tab(roles, "平民", _select_role.bind(false))
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	items.add_child(grid)
	for item in Catalog.ALL:
		_item_button(item)
	_refresh_pool()
	rows.add_child(HSeparator.new())
	var actions := HBoxContainer.new()
	rows.add_child(actions)
	if editable:
		_action(actions, "恢复默认", _reset)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	_action(actions, "取消" if editable else "关闭", func() -> void: dismissed.emit())
	if editable:
		var apply := _action(actions, "应用规则", func() -> void: applied.emit(draft))
		apply.theme_type_variation = &"BombChoice"
	resized.connect(_layout)
	_layout()
	modes.get_child(phase).grab_focus()

func _layout() -> void:
	var bounds := Mobile.safe_rect(self)
	panel.size = Vector2(minf(920, bounds.size.x), minf(530, bounds.size.y))
	panel.position = (bounds.get_center() - panel.size * 0.5).round()
	grid.columns = 3 if panel.size.x >= 810 else 2

func _label(parent: Container, caption: String, size_px: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label

func _row(parent: Container, caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	_label(row, caption, 16, PAPER).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row

func _number(parent: Container, caption: String, field: StringName, low: int, high: int) -> void:
	var input := SpinBox.new()
	input.min_value = low
	input.max_value = high
	input.value = draft.get(field)
	input.editable = editable
	input.custom_minimum_size = Vector2(82, 38)
	input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	numbers[field] = input
	_row(parent, caption).add_child(input)
	input.value_changed.connect(_set_number.bind(field))

func _set_number(value: float, field: StringName) -> void:
	draft.set(field, int(value))
	match field:
		&"minimum_deal":
			if value > draft.maximum_deal:
				numbers.maximum_deal.value = value
		&"maximum_deal":
			if value < draft.minimum_deal:
				numbers.minimum_deal.value = value
		&"maximum_hp":
			for hp in [&"starting_hp", &"landlord_hp", &"farmer_hp"]:
				if numbers.has(hp) and draft.get(hp) > value:
					numbers[hp].value = value
		&"starting_hp", &"landlord_hp", &"farmer_hp":
			if value > draft.maximum_hp:
				numbers.maximum_hp.value = value

func _tab(parent: Container, caption: String, callback: Callable) -> void:
	var button := _action(parent, caption, callback)
	button.toggle_mode = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_toggle(button, true)

func _select_phase(index: int) -> void:
	phase = index as Config.Mode
	_refresh_pool()

func _select_role(is_landlord: bool) -> void:
	landlord = is_landlord
	_refresh_pool()

func _item_button(item: ItemDefinition) -> void:
	var button := Button.new()
	button.toggle_mode = true
	button.disabled = not editable
	button.custom_minimum_size.y = 44
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = item.short_description()
	button.accessibility_name = item.label
	_style_toggle(button, false)
	grid.add_child(button)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(line)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 9
	line.offset_right = -9
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(32, 32)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = item.icon
	line.add_child(icon)
	var name_label := _label(line, item.label, 15, PAPER)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	markers[item.id] = _label(line, "", 16, GOLD)
	checks[item.id] = button
	button.toggled.connect(_set_item.bind(item.id))

func _surface(fill: Color, edge: Color, thickness: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.border_width_bottom = thickness
	style.set_corner_radius_all(2)
	return style

func _style_toggle(button: Button, tab: bool) -> void:
	var plain := _surface(Color("#252b29"), Color("#4b5049"), 1)
	var selected := _surface(Color("#34463d"), GOLD if tab else Color("#718a75"), 2)
	button.add_theme_stylebox_override("normal", plain)
	button.add_theme_stylebox_override("disabled", plain)
	button.add_theme_stylebox_override("pressed", selected)
	button.add_theme_stylebox_override("hover_pressed", selected)
	button.add_theme_stylebox_override("hover", _surface(Color("#3b4138"), GOLD, 1))
	var focus := _surface(Color.TRANSPARENT, GOLD, 0)
	focus.set_border_width_all(1)
	button.add_theme_stylebox_override("focus", focus)

func _set_item(enabled: bool, id: StringName) -> void:
	draft.set_pool_item(phase, landlord, id, enabled)
	_refresh_pool()

func _refresh_pool() -> void:
	for index in modes.get_child_count():
		modes.get_child(index).set_pressed_no_signal(index == phase)
	roles.visible = phase == Config.Mode.LANDLORD
	roles.get_child(0).set_pressed_no_signal(landlord)
	roles.get_child(1).set_pressed_no_signal(not landlord)
	var enabled_count := 0
	for item in Catalog.ALL:
		var id: StringName = item.id
		var reason := Config.item_restriction(phase, landlord, id)
		var enabled := draft.item_enabled(phase, landlord, id, true)
		var button: Button = checks[id]
		button.disabled = not editable or not reason.is_empty()
		button.tooltip_text = item.short_description() if reason.is_empty() else reason
		button.set_pressed_no_signal(enabled)
		markers[id].text = "禁用" if not reason.is_empty() else ("✓" if enabled else "−")
		markers[id].modulate.a = 1.0 if enabled else 0.42
		checks[id].self_modulate.a = 1.0 if enabled else 0.78
		enabled_count += int(enabled)
	count.text = "已启用 %d / %d" % [enabled_count, checks.size()]

func _reset() -> void:
	draft.apply_table_settings(Config.new().table_settings())
	turn_time.select(int(draft.unlimited_turn_time))
	if round_starter != null:
		round_starter.select(0)
	bombs.select(draft.bomb_selection)
	bomb_preview.emit(draft.bomb_selection)
	for field: StringName in numbers:
		numbers[field].set_value_no_signal(draft.get(field))
	_refresh_pool()

func _action(parent: Container, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.theme_type_variation = &"CompactButton"
	button.custom_minimum_size.y = 42 if Mobile.active() else 36
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
