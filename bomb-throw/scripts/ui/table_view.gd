extends Control

signal restart_requested
signal mode_change_requested
signal cash_out_requested
signal opening_choice(index: int)
signal observation_requested
signal discard_requested
signal resume_turn_requested
signal ward_requested
signal mode_confirmed
signal clip_recipient_requested(seat: int)
signal leave_spectating_requested

const WorkshopSkin = preload("res://scripts/ui/workshop_skin.gd")
const MobileLayout = preload("res://scripts/ui/mobile_layout.gd")
const ItemDefinition = preload("res://scripts/data/item_definition.gd")
const Config = preload("res://scripts/data/match_config.gd")
const Bomb = preload("res://scripts/rules/bomb_rules.gd")
const Items = preload("res://scripts/rules/item_rules.gd")
const Rules = preload("res://scripts/rules/match_rules.gd")
@onready var _bottom: VBoxContainer = $Bottom

var _mode: Config.Mode
var _landlord := -1
var _turn: Label
var _activity_panel: PanelContainer
var _risk: Label
var _reading: Label
var _activity: Label
var _player_identity: Label
var _player_status: Label
var _prize_total: Label
var _prize: Label
var _selection: Label
var _description: Label
var _detail_button: Button
var _detail_body: Label
var _item_panel: PanelContainer
var _item_icon: TextureRect
var _item_context: Label
var _clip_recipients: HBoxContainer
var _info_tween: Tween
var _action: Button
var _items: Dictionary = {}
var _finished: bool = false
var _note_timer: Timer
var _intro: PanelContainer
var _intro_title: Label
var _intro_detail: Label
var _confirm: Button
var _menu: Button
var _cash_out: Button
var _leave_spectating: Button
var _spectating := false
var _choices: HBoxContainer
var _observe: Button
var _discard: Button
var _resume_turn: Button
var _ward: Button
var _mobile := false
var _mobile_top: VBoxContainer
var _lan_match := false
var _lan_names: Array[String] = []
var _notice_button: Button
var _notice_wait: Label
var _mode_banner: PanelContainer

func _ready() -> void:
	_mobile = MobileLayout.active()
	resized.connect(_position_hud)
	theme = WorkshopSkin.create()
	_mobile_top = VBoxContainer.new()
	_mobile_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mobile_top)
	_activity_panel = PanelContainer.new()
	_activity_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_parent().add_child(_activity_panel)
	if _mobile:
		_compact_plate(_activity_panel)
	var feedback := VBoxContainer.new()
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_activity_panel.add_child(feedback)
	_reading = _label(feedback, "", 16, Color("#efbd7f"))
	_reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reading.hide()
	_activity = _label(feedback, "", 16, Color("#eadbbb"))
	_activity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_activity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_item_panel()
	_build_round_intro()
	_build_status_strip()
	_bottom.visibility_changed.connect(func() -> void: _mobile_top.visible = _bottom.visible)
	_position_hud()
	_note_timer = Timer.new()
	_note_timer.one_shot = true
	_note_timer.timeout.connect(func() -> void: note(""))
	add_child(_note_timer)
	for resource in preload("res://scripts/data/item_catalog.gd").ALL:
		var definition: ItemDefinition = resource
		_items[definition.id] = definition

func show_mode_banner(title: String, message: String) -> void:
	hide_mode_banner()
	_mode_banner = PanelContainer.new()
	_mode_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mode_banner)
	_mode_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_mode_banner.offset_left = -240
	_mode_banner.offset_right = 240
	_mode_banner.offset_top = -80
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_banner.add_child(rows)
	var heading := _label(rows, title, 34, Color("#ffdc9e"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var detail := _label(rows, message, 18, Color("#e0dcc9"))
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_wait = _label(rows, "", 15, Color("#d1b57e"))
	_notice_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_wait.hide()
	_notice_button = _strip_button(rows, "确定", func() -> void: mode_confirmed.emit())
	_notice_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_notice_button.custom_minimum_size.x = 126
	_notice_button.show()
	_notice_button.grab_focus()

func notice_progress(confirmed: bool, count: int, total: int, seconds: int) -> void:
	_notice_button.disabled = confirmed
	_notice_button.text = "已确定" if confirmed else "确定"
	_notice_wait.text = "已确认 %d / %d" % [count, total]
	if seconds >= 0:
		_notice_wait.text += "　·　%d 秒后继续" % seconds
	_notice_wait.show()

func hide_mode_banner() -> void:
	if is_instance_valid(_mode_banner):
		_mode_banner.hide()
		_mode_banner.queue_free()
		_mode_banner = null

func _position_hud() -> void:
	var bounds := MobileLayout.safe_rect(self)
	if _mobile:
		_bottom.offset_left = maxf(0.0, bounds.position.x - size.x * _bottom.anchor_left)
		_bottom.offset_right = minf(0.0, bounds.end.x - size.x * _bottom.anchor_right)
		_bottom.offset_bottom = bounds.end.y - size.y
		_intro.offset_bottom = bounds.end.y - size.y - 16.0
	var width := minf(740.0, maxf(200.0, bounds.size.x - 260.0))
	_mobile_top.position = Vector2(bounds.get_center().x - width * 0.5, bounds.position.y)
	_mobile_top.size.x = width

func _feedback_parent() -> VBoxContainer:
	return _mobile_top if _mobile else _bottom

func _compact_plate(plate: PanelContainer) -> void:
	var frame := plate.get_theme_stylebox("panel").duplicate() as StyleBox
	frame.content_margin_top = 4
	frame.content_margin_bottom = 4
	frame.content_margin_left = 16
	frame.content_margin_right = 16
	plate.add_theme_stylebox_override("panel", frame)

func _build_status_strip() -> void:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_child(plate)
	if _mobile:
		_compact_plate(plate)
	var strip := HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 12)
	plate.add_child(strip)
	var summary := VBoxContainer.new()
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	summary.custom_minimum_size.x = 142 if _mobile else 160
	if _mobile:
		summary.add_theme_constant_override("separation", 0)
	strip.add_child(summary)
	_player_identity = _label(summary, "", 15, WorkshopSkin.PAPER)
	_player_identity.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_player_status = _label(summary, "", 15 if _mobile else 18, Color("#d4e5ce"))
	_prize_total = _label(summary, "", 15, Color("#f5cf88"))
	_prize = _label(summary, "", 14, Color("#d6c7a7"))
	_prize.hide()
	var numbers := VBoxContainer.new()
	numbers.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	numbers.alignment = BoxContainer.ALIGNMENT_CENTER
	numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _mobile:
		numbers.add_theme_constant_override("separation", 0)
	strip.add_child(numbers)
	_turn = _label(numbers, "", 17 if _mobile else 20, Color("#f0e3bd"))
	_turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_risk = _label(numbers, "", 14, Color("#d8d5bd"))
	_risk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_risk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var controls := HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_END
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(controls)
	_ward = _quick_slot(controls, "护符", func() -> void: ward_requested.emit())
	_observe = _strip_button(controls, "不观察对手行动", func() -> void: observation_requested.emit())
	_observe.custom_minimum_size.x = 132
	if _mobile:
		_observe.custom_minimum_size.x = 86
	_resume_turn = _strip_button(controls, "返回行动", func() -> void: resume_turn_requested.emit())
	_action = _strip_button(controls, "再来一局", func() -> void: restart_requested.emit())
	_menu = _strip_button(controls, "更换玩法", func() -> void: mode_change_requested.emit())
	_cash_out = _strip_button(controls, "带钱离场", func() -> void: cash_out_requested.emit())
	_leave_spectating = _strip_button(controls, "退出对局", func() -> void: leave_spectating_requested.emit())

func _strip_button(row: Container, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.theme_type_variation = &"CompactButton"
	if _mobile:
		button.custom_minimum_size.y = MobileLayout.BUTTON_HEIGHT
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	row.add_child(button)
	button.hide()
	return button

func _quick_slot(row: HBoxContainer, label: String, callback: Callable) -> Button:
	var button := _strip_button(row, "", callback)
	button.custom_minimum_size = Vector2(52, MobileLayout.BUTTON_HEIGHT) if _mobile else Vector2(42, 38)
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 27)
	button.tooltip_text = label
	return button

func show_ward_control(visible_now: bool, inventory: Array, ward_enabled: bool) -> void:
	_ward.visible = visible_now and (not _mobile or inventory.has(Items.WARD))
	_ward.icon = _items[Items.WARD].icon if inventory.has(Items.WARD) else null
	_ward.disabled = not ward_enabled

func _build_item_panel() -> void:
	_item_panel = PanelContainer.new()
	_item_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_parent().add_child(_item_panel)
	if _mobile:
		_compact_plate(_item_panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	_item_panel.add_child(row)
	_item_icon = TextureRect.new()
	_item_icon.custom_minimum_size = Vector2(36, 34) if _mobile else Vector2(52, 47)
	_item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_item_icon)
	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 2)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 12)
	copy.add_child(heading)
	_selection = _label(heading, "", 18 if _mobile else 21, Color("#ffe4ad"))
	_selection.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item_context = _label(heading, "", 13, Color("#b5c0ab"))
	_item_context.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail_button = Button.new()
	_detail_button.text = "详细描述"
	if _mobile:
		_detail_button.custom_minimum_size.y = MobileLayout.BUTTON_HEIGHT
	_detail_button.theme_type_variation = &"CompactButton"
	_detail_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_detail_button.pressed.connect(_toggle_item_details)
	heading.add_child(_detail_button)
	_discard = Button.new()
	_discard.text = "丢弃"
	if _mobile:
		_discard.custom_minimum_size.y = MobileLayout.BUTTON_HEIGHT
	_discard.theme_type_variation = &"CompactButton"
	_discard.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_discard.pressed.connect(func() -> void: discard_requested.emit())
	heading.add_child(_discard)
	_discard.hide()
	_description = _label(copy, "", 16, Color("#e0dcc9"))
	_detail_body = _label(copy, "", 15, Color("#c5cdc1"))
	_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_body.add_theme_constant_override("line_spacing", 5)
	_detail_body.hide()
	_clip_recipients = HBoxContainer.new()
	_clip_recipients.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip_recipients.hide()
	copy.add_child(_clip_recipients)
	copy.add_theme_constant_override("separation", 0 if _mobile else 6)
	_selection.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_selection.hide()
	_item_panel.hide()

func _build_round_intro() -> void:
	_intro = PanelContainer.new()
	add_child(_intro)
	_intro.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_intro.offset_left = -235
	_intro.offset_right = 235
	_intro.offset_top = -181
	_intro.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_intro.offset_bottom = -28
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	_intro.add_child(rows)
	_intro_title = _label(rows, "", 25, Color("#ffe4ad"))
	_intro_detail = _label(rows, "", 16, Color("#e0dcc9"))
	_intro_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm = Button.new()
	_confirm.text = "确定"
	_confirm.custom_minimum_size = Vector2(130, MobileLayout.BUTTON_HEIGHT if _mobile else 34)
	_confirm.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_confirm.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	rows.add_child(_confirm)
	_choices = HBoxContainer.new()
	_choices.alignment = BoxContainer.ALIGNMENT_CENTER
	_choices.add_theme_constant_override("separation", 10)
	rows.add_child(_choices)
	_choices.hide()
	_intro.hide()

func choose_opening(title: String, detail: String, options: Array) -> int:
	_bottom.hide()
	_confirm.hide()
	_intro_title.text = title
	_intro_detail.text = detail
	for index in options.size():
		var button := Button.new()
		button.text = options[index]
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.custom_minimum_size = Vector2(100, MobileLayout.BUTTON_HEIGHT if _mobile else 36)
		button.pressed.connect(func() -> void: opening_choice.emit(index))
		_choices.add_child(button)
	_choices.show()
	_intro.show()
	_choices.get_child(0).grab_focus()
	var choice: int = await opening_choice
	_intro.hide()
	_choices.hide()
	for button in _choices.get_children():
		_choices.remove_child(button)
		button.queue_free()
	_confirm.show()
	_bottom.show()
	return choice

func confirm_round(view: Dictionary) -> void:
	_bottom.hide()
	_intro_title.text = "定时炸弹" if view.bomb == &"timed" else "概率炸弹"
	var risk := _timed_range(view) if view.bomb == &"timed" else (
		"本回合爆炸概率 %d%%。\n之后每回合独立抽取 %d%%～%d%%。" % [
			Bomb.INITIAL_PROBABILITY, Bomb.MIN_LATER_PROBABILITY, Bomb.MAX_LATER_PROBABILITY])
	_intro_detail.text = "第 %d 轮 · %s起手\n%s" % [view.round, seat_name(view.holder), risk]
	_intro.show()
	_confirm.grab_focus()
	await _confirm.pressed
	_intro.hide()
	_bottom.show()

func definitions() -> Dictionary:
	return _items

func show_prize_total(amount: int) -> void:
	_prize_total.text = "累计奖金  %d" % amount

func set_lan_match() -> void:
	_lan_match = true
	_observe.hide()
	_action.text = "返回房间"
	_menu.text = "离开房间"

func set_lan_names(names: Array) -> void:
	_lan_names.assign(names)

func show_prize(amount: int) -> void:
	_prize.text = "本局胜利奖金  %d" % amount

func show_payout(prize: int, next_prize: int) -> void:
	note("本局奖金 +%d" % prize if prize > 0 else "本局奖金 0")
	_prize.text = "下局赢可得  %d" % next_prize

func hide_for_departure() -> void:
	_bottom.hide()

func show_state(view: Dictionary, locked: bool, reading: int) -> void:
	var finished: bool = view.outcome != &""
	_mode = view.mode
	_landlord = view.landlord
	_finished = finished
	_turn.text = result_text(view) if finished else "当前是第 %d 回合" % (view.ticks + 1)
	var identity: String = _lan_names[0] if not _lan_names.is_empty() else "你"
	var role := Config.role_label(view, 0)
	_player_identity.text = identity + (" · " + role if role else "")
	_player_identity.tooltip_text = _player_identity.text
	var hp: int = view.health[0]
	_spectating = hp <= 0 and not finished
	_leave_spectating.visible = _spectating
	_player_status.text = "生命 %d/%d" % [hp, view.health_limits[0]] if hp > 0 else ("已出局" if finished else "出局 · 观战中")
	_player_status.modulate = Color("#ffb398") if hp == 1 else Color.WHITE
	if hp > 0 and view.asleep[0] > 0:
		_player_status.text += " · 假死"
	_risk.visible = not finished and view.ticks == 0
	if _risk.visible:
		_risk.text = ("定时炸弹 · " + _timed_range(view) if view.bomb == &"timed"
			else "概率炸弹 · 本回合爆炸概率 %d%%" % Bomb.INITIAL_PROBABILITY)
		if _mobile:
			_risk.text = ("定时 · 第 %d～%d 回合可能爆炸" % [view.living + view.fuse_delay, view.living * 2 + view.fuse_delay]
				if view.bomb == &"timed" else "概率 · 爆炸率 %d%%" % Bomb.INITIAL_PROBABILITY)
	_reading.visible = reading >= 0 and not finished
	if _reading.visible:
		_reading.text = "本回合的爆炸概率为 %d%%。" % reading
	else:
		_reading.text = ""
	_update_feedback()
	_prize.visible = finished and not _lan_match
	_action.visible = finished
	_action.disabled = locked or not finished
	_menu.visible = finished or (_spectating and not _lan_match)
	_menu.disabled = locked and not _spectating
	_cash_out.visible = finished and not _lan_match
	_cash_out.disabled = locked

func _timed_range(view: Dictionary) -> String:
	var first: int = view.living + view.fuse_delay
	var last: int = view.living * 2 + view.fuse_delay
	return "本轮第 %d～%d 回合结束时可能爆炸" % [first, last]

func result_text(view: Dictionary) -> String:
	if view.outcome == &"draw":
		return "平局"
	if view.landlord >= 0:
		var won: bool = view.outcome == &"won"
		var landlord_won: bool = (view.landlord == 0) == won
		return "地主获胜" if landlord_won else "平民阵营获胜"
	if view.get("opening_mode", view.mode) == Config.Mode.TEAM:
		return "你方获胜" if view.outcome == &"won" else "对方获胜"
	return "你赢了" if view.outcome == &"won" else "你已出局"

func note(message: String) -> void:
	_activity.text = message
	_activity.visible = not message.is_empty()
	if _activity.visible:
		_note_timer.start(3.6)
	else:
		_note_timer.stop()
	_update_feedback()

func _update_feedback() -> void:
	_activity_panel.visible = _reading.visible or (not _activity.text.is_empty() and not _item_panel.visible)
	_activity.visible = not _activity.text.is_empty() and not _item_panel.visible
	if not _mobile:
		var parent := _mobile_top if _item_panel.visible and _activity_panel.visible else _bottom
		if _activity_panel.get_parent() != parent:
			_activity_panel.reparent(parent, false)
			parent.move_child(_activity_panel, 0)

func seat_name(seat: int) -> String:
	if seat in range(_lan_names.size()):
		return _lan_names[seat]
	if _landlord >= 0 and seat != 0:
		return "地主" if seat == _landlord else "平民 %d" % seat
	return Config.seat_label(_mode, seat)

func show_discard_controls(can_switch: bool, fixed_view: bool, can_discard: bool,
		can_resume: bool) -> void:
	_observe.visible = not _finished and not _spectating
	_observe.disabled = not can_switch
	_observe.text = "恢复观察" if fixed_view else ("固定视角" if _mobile else "不观察对手行动")
	_discard.visible = can_discard and _item_panel.visible
	_resume_turn.visible = can_resume

func show_item_definition(item: ItemDefinition, context := "", message := "") -> void:
	show_item_info(item.label, item.short_description(message), item.icon, context, item.detailed_description)

func show_clip_recipients(seats: Array, view: Dictionary) -> void:
	for seat in range(1, view.health.size()):
		if view.health[seat] <= 0:
			continue
		var slots: Array = view.inventories[seat].slice(0, Rules.SLOT_COUNT)
		var full: bool = slots.size() - slots.count(&"") >= view.inventory_limit
		if not full and seat not in seats:
			continue
		var name := seat_name(seat)
		var caption := name + "（没空位）" if full else name
		var button := _strip_button(_clip_recipients, caption, func() -> void:
			clip_recipient_requested.emit(seat))
		button.disabled = full
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = caption if full else "送给%s" % name
		button.show()
	_clip_recipients.show()

func show_item_info(title: String, description: String = "", icon: Texture2D = null,
		context: String = "", details: String = "") -> void:
	_clip_recipients.hide()
	for button in _clip_recipients.get_children():
		_clip_recipients.remove_child(button)
		button.queue_free()
	var entering := not _item_panel.visible and not title.is_empty()
	if _info_tween and title.is_empty():
		_info_tween.kill()
	_selection.text = title
	_item_context.text = context
	_discard.hide()
	_item_context.visible = not context.is_empty()
	_description.text = description
	_detail_body.text = details
	_detail_button.visible = not details.is_empty()
	_set_item_details(false)
	_item_icon.texture = icon
	_item_icon.visible = icon != null
	_description.visible = not description.is_empty()
	_selection.visible = not title.is_empty()
	_item_panel.visible = _selection.visible
	_update_feedback()
	if entering:
		_item_panel.modulate.a = 0.55
		_info_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_info_tween.tween_property(_item_panel, "modulate:a", 1.0, 0.13)

func _toggle_item_details() -> void:
	_set_item_details(not _detail_body.visible)

func _set_item_details(expanded: bool) -> void:
	_detail_body.visible = expanded
	_detail_button.text = "收起描述" if expanded else "详细描述"

func _label(parent: Control, value: String, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Color("#15191b"))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label
