extends Control

signal return_to_table_requested

const Config = preload("res://scripts/data/match_config.gd")
const Challenge = preload("res://scripts/data/challenge_session.gd")
const Stage = preload("res://scripts/match/table_stage.gd")
const WorkshopSkin = preload("res://scripts/ui/workshop_skin.gd")
const MobileLayout = preload("res://scripts/ui/mobile_layout.gd")
const LanSession = preload("res://scripts/network/lan_duel.gd")
const MATCH_SCENE = preload("res://scenes/match/match.tscn")
const DEFAULT_CONFIG = preload("res://resources/match/prototype_match.tres")
const MENU_MUSIC = preload("res://assets/audio/music/workshop_menu.ogg")
const GOLD := Color("#e4bd83")
const MUTED := Color("#bdc8bd")
const MODES := ["2v2 团体赛", "斗地主", "1v1"]
const SEATS := ["4 人", "3 人", "2 人"]
const TRAIT_LABELS := ["理智倾向", "进攻倾向", "仁慈倾向", "冒险倾向"]
const TRAIT_HINTS := ["数值越高，越稳定地选择收益最高的动作。",
	"数值越高，越愿意花道具增加对手的损失。",
	"2v2 中，数值越高，越愿意救治只剩 1 点生命的队友。",
	"数值越高，越愿意承担自伤风险，也更愿意保留放大镜。"]

@onready var _stage: Stage = get_node_or_null("Workshop")
@onready var _music: AudioStreamPlayer = $Music
@onready var _lan: LanSession = get_node("/root/LanDuel")
var _page := VBoxContainer.new()
var _mode: Config.Mode
const TableSettings = preload("res://scripts/ui/table_settings.gd")
var _solo_config: Config = DEFAULT_CONFIG.duplicate()
var _rule_panel: TableSettings
var _settings_button: Button
var _mode_buttons: Array[Button] = []
var _start_button: Button
var _personality_button: Button
var _back_button: Button
var _traits: Array[Vector4i] = []
var _custom: Array[bool] = []
var _roll_rng := RandomNumberGenerator.new()
var _traits_overlay: ColorRect
var _trait_seat: int
var _trait_tabs: Array[Button] = []
var _trait_sliders: Array[HSlider] = []
var _trait_values: Array[Label] = []
var _trait_status: Label
var _roll_random_button: Button
var _starting := false
var _mobile := false
var challenge: Challenge
var background_match: Node3D
var departure_amount: int = -1
var show_lan := false
var _lan_page := false
var _lan_name: LineEdit
var _lan_address: LineEdit
var _lan_status: Label
var _lan_mode: OptionButton
var _lan_identity: HBoxContainer
var _lan_avatars: OptionButton
var _lan_save: Button
var _lan_roster: Label
var _lan_choices: HBoxContainer
var _lan_choice_buttons: Array[Button] = []
var _lan_host: Button
var _lan_join: Button
var _lan_ready: Button
var _lan_start: Button
var _lan_addresses: Label

func _ready() -> void:
	_mobile = MobileLayout.active()
	if background_match == null:
		get_node("/root/PauseMenu").set_match_active(false)
	else:
		$Workshop.free()
		_stage = background_match.get_node("TableStage")
		mouse_filter = Control.MOUSE_FILTER_STOP
		$Shade.hide()
	theme = WorkshopSkin.create()
	_style_menu()
	if background_match == null and DisplayServer.get_name() != "headless":
		var soundtrack: AudioStreamOggVorbis = MENU_MUSIC.duplicate()
		soundtrack.loop = true
		_music.stream = soundtrack
		_music.play()
	_roll_rng.randomize()
	_page.add_theme_constant_override("separation", 13)
	%MenuColumn.add_child(_page)
	if _mobile:
		resized.connect(_position_mobile_menu)
		_position_mobile_menu()
	_lan.room_changed.connect(_update_lan_room)
	_lan.match_opened.connect(_open_lan_match)
	if show_lan or _lan.room_peer != null:
		_show_lan()
	else:
		_show_modes()

func _position_mobile_menu() -> void:
	var bounds := MobileLayout.safe_rect(self)
	var column: VBoxContainer = %MenuColumn
	column.anchor_left = 0
	column.anchor_right = 0
	column.offset_left = bounds.position.x + 14.0
	column.offset_right = column.offset_left + clampf(bounds.size.x * 0.33, 300.0, 390.0)
	$MenuShade.anchor_right = 0.52

func _show_modes() -> void:
	_lan_page = false
	_clear_page()
	if background_match == null:
		_stage.show_menu_preview([], &"timed")
	if challenge != null:
		_title("更换玩法", 38, WorkshopSkin.PAPER)
	else:
		_title("BombThrow", 46, WorkshopSkin.PAPER)
	for index in MODES.size():
		var choice := _button("%s   ·   %s" % [MODES[index], SEATS[index]], _show_config.bind(index))
		_mode_buttons.append(choice)
		if index == 0:
			choice.grab_focus()
	if challenge != null:
		_show_challenge_prize()
		if background_match != null:
			_secondary("返回牌桌", func() -> void: return_to_table_requested.emit(), _page)
		_secondary("带钱离场", _cash_out, _page)
	else:
		if departure_amount >= 0:
			_title("本次带走 %d" % departure_amount, 17, GOLD)
		_button("局域网联机", _show_lan)
		_secondary("退出游戏", get_tree().quit, _page)

func _show_lan() -> void:
	_clear_page()
	_lan_page = true
	_stage.show_menu_preview([], &"timed")
	_title("局域网联机", 33, WorkshopSkin.PAPER)
	_lan_name = LineEdit.new()
	_lan_name.placeholder_text = "玩家昵称"
	_lan_name.text = _lan.nickname
	_lan_name.max_length = LanSession.NAME_LIMIT
	_lan_name.custom_minimum_size.y = 39
	_lan_identity = HBoxContainer.new()
	_page.add_child(_lan_identity)
	_lan_identity.add_child(_lan_name)
	_lan_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_name.text_submitted.connect(func(_value: String) -> void: _save_lan_profile())
	_lan_save = _secondary("改名", _save_lan_profile, _lan_identity)
	_lan_avatars = OptionButton.new()
	_lan_avatars.fit_to_longest_item = false
	for avatar in LanSession.AVATAR_NAMES.size():
		_lan_avatars.add_item(LanSession.AVATAR_NAMES[avatar])
	_lan_avatars.tooltip_text = "选择其他玩家看到的角色形象"
	_lan_avatars.item_selected.connect(func(avatar: int) -> void: _lan.change_profile(_lan.roster[_lan.local_seat].name, avatar))
	_page.add_child(_lan_avatars)
	_lan_address = LineEdit.new()
	_lan_address.placeholder_text = "房主 IP 地址"
	_lan_address.custom_minimum_size.y = 39
	_lan_address.text_submitted.connect(func(_value: String) -> void: _join_lan())
	_page.add_child(_lan_address)
	var connections := HBoxContainer.new()
	_page.add_child(connections)
	_lan_host = _secondary("创建房间", _host_lan, connections)
	_lan_join = _secondary("加入房间", _join_lan, connections)
	_lan_addresses = _label(_page, "", 16)
	_lan_addresses.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lan_mode = OptionButton.new()
	_lan_mode.custom_minimum_size.y = 38
	for label in MODES:
		_lan_mode.add_item(label)
	_lan_mode.item_selected.connect(_lan.set_mode)
	_page.add_child(_lan_mode)
	_settings_button = _button("对局规则", _open_rules)
	_lan_roster = _label(_page, "", 15)
	_lan_roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lan_status = _label(_page, "", 16)
	_lan_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lan_ready = _button("准备", _lan.toggle_ready)
	_lan_start = _button("开始对局", _lan.start_match)
	_lan_choices = HBoxContainer.new()
	_page.add_child(_lan_choices)
	_lan_choice_buttons.clear()
	for index in 3:
		_lan_choice_buttons.append(_secondary("", _lan.choose_opening.bind(index), _lan_choices))
	_secondary("返回主菜单", _leave_lan, _page)
	_update_lan_room()

func _save_lan_profile() -> void:
	if not _lan.roster.is_empty():
		_lan.change_profile(_lan_name.text, _lan.roster[_lan.local_seat].avatar)

func _host_lan() -> void:
	_lan.set_nickname(_lan_name.text)
	if _lan.create_room() != OK:
		_update_lan_room()
		_lan_status.text = "建房失败。请检查 UDP %d 是否已被占用。" % LanSession.PORT
		_lan_status.show()

func _join_lan() -> void:
	_lan.set_nickname(_lan_name.text)
	if _lan.join_room(_lan_address.text.strip_edges()) != OK:
		_update_lan_room()
		_lan_status.text = "请输入有效的房主 IP 地址。"
		_lan_status.show()

func _update_lan_room() -> void:
	if not _lan_page:
		return
	var connected := _lan.room_peer != null
	var room_visible := _lan.hosting or _lan.joined
	var choosing := _lan.opening_phase != &""
	_lan_identity.visible = not choosing and (not connected or room_visible)
	_lan_save.visible = room_visible
	_lan_avatars.visible = room_visible and not choosing
	if room_visible:
		var own: Dictionary = _lan.roster[_lan.local_seat]
		_lan_avatars.select(own.avatar)
		for i in LanSession.AVATAR_NAMES.size():
			_lan_avatars.set_item_disabled(i, not _lan.avatar_available(i, _lan.local_seat))
		if not _lan_name.has_focus():
			_lan_name.text = own.name
	_lan_address.visible = not connected
	_lan_host.visible = not connected
	_lan_join.visible = not connected
	_lan_addresses.visible = _lan.hosting and not choosing
	if _lan.hosting:
		var addresses := PackedStringArray()
		for address in IP.get_local_addresses():
			if not ":" in address and not address.begins_with("127.") and not address.begins_with("169.254."):
				addresses.append(_lan.address_label(address))
		_lan_addresses.text = "房主 IP  %s" % " / ".join(addresses)
	_lan_mode.visible = room_visible and not choosing
	_lan_mode.disabled = not _lan.hosting
	_lan_mode.select(_lan.mode)
	for index in MODES.size():
		_lan_mode.set_item_disabled(index, _lan.roster.size() > [4, 3, 2][index])
	_settings_button.visible = room_visible and not choosing
	_settings_button.text = "对局规则" if _lan.hosting else "查看规则"
	if is_instance_valid(_rule_panel):
		if not room_visible or choosing:
			_close_rules()
		elif not _lan.hosting and (_rule_panel.draft.mode != _lan.mode or _rule_panel.draft.table_settings() != _lan.room_config.table_settings()):
			_close_rules()
			_open_rules()
	_update_lan_roster(room_visible)
	_lan_status.text = _lan.opening_text if choosing else _lan.status
	_lan_status.visible = not _lan_status.text.is_empty()
	_lan_ready.visible = _lan.joined and not _lan.hosting and not choosing
	if _lan_ready.visible:
		_lan_ready.text = "取消准备" if _lan.roster[_lan.local_seat].ready else "准备"
	_lan_start.visible = _lan.hosting and not choosing
	_lan_start.disabled = not _lan.can_start()
	_lan_choices.visible = _lan.opening_phase in [&"claim", &"gesture"]
	var options := ["不抢", "抢地主"] if _lan.opening_phase == &"claim" else ["石头", "布", "剪刀"]
	for index in _lan_choice_buttons.size():
		var choice := _lan_choice_buttons[index]
		choice.visible = index < options.size()
		choice.disabled = not _lan.can_choose
		if choice.visible:
			choice.text = options[index]

func _update_lan_roster(room_visible: bool) -> void:
	_lan_roster.visible = room_visible
	var rows := PackedStringArray()
	for seat in _lan.seat_count():
		var line := "%d 席" % (seat + 1)
		if _lan.mode == Config.Mode.TEAM:
			line += " · %s队" % ("甲" if seat % 2 == 0 else "乙")
		if seat < _lan.roster.size():
			var player := _lan.roster[seat]
			var marker := "房主" if seat == 0 else ("已准备" if player.ready else "未准备")
			line += "  %s · %s · %s" % [player.name, LanSession.AVATAR_NAMES[player.avatar], marker]
		else:
			line += "  " + ("等待玩家" if _lan.mode == Config.Mode.DUEL else "空位 · NPC 补齐")
		rows.append(line)
	_lan_roster.text = "\n".join(rows)

func _leave_lan() -> void:
	_lan.close()
	_show_modes()

func _open_lan_match() -> void:
	if _starting:
		return
	_starting = true
	get_node("/root/PauseMenu").dismiss()
	var match_scene := MATCH_SCENE.instantiate()
	match_scene.config = _lan.room_config.duplicate(true)
	match_scene.config.mode = _lan.mode
	match_scene.lan_match = true
	get_tree().change_scene_to_node(match_scene)

func _show_config(mode: Config.Mode) -> void:
	_mode = mode
	_traits.clear()
	_custom.clear()
	var config: Config = _solo_config.duplicate(true)
	config.mode = mode
	for index in range(config.seat_count() - 1):
		_traits.append(Config.roll_npc_traits(_roll_rng))
		_custom.append(false)
	_clear_page()
	_title(MODES[mode], 42, WorkshopSkin.PAPER)
	_solo_config = config
	_settings_button = _button("对局规则", _open_rules)
	_preview_bomb(_solo_config.bomb_selection)
	_show_challenge_prize()
	_start_button = _button("开始对局", _start)
	_start_button.theme_type_variation = &"MenuPrimary"
	_start_button.custom_minimum_size.y = 56
	_start_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 8)
	_page.add_child(tools)
	_personality_button = _secondary("NPC 性格" if mode == Config.Mode.TEAM else "对手性格", _open_traits, tools)
	_back_button = _secondary("返回选桌" if challenge != null else "返回首页", _show_modes, tools)
	_start_button.grab_focus()

func _show_challenge_prize() -> void:
	var amount := challenge.total if challenge != null else 0
	var prize := challenge.next_prize() if challenge != null else Challenge.FIRST_PRIZE
	var ledger := HBoxContainer.new()
	ledger.add_theme_constant_override("separation", 12)
	_page.add_child(ledger)
	var total := VBoxContainer.new()
	total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger.add_child(total)
	_label(total, "累计奖金", 13).add_theme_color_override("font_color", MUTED)
	_label(total, str(amount), 21)
	var next := VBoxContainer.new()
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ledger.add_child(next)
	_label(next, "本局胜利奖金", 13).add_theme_color_override("font_color", MUTED)
	_label(next, str(prize), 21).add_theme_color_override("font_color", GOLD)
	if challenge != null:
		_stage.show_prize_total(amount)

func _cash_out() -> void:
	if challenge == null or _starting:
		return
	_starting = true
	_page.hide()
	await _stage.slide_payout(challenge.total, 1.0)
	await _stage.dim_room(1.0)
	_open_home_after_payout()

func _open_home_after_payout() -> void:
	var home_scene: PackedScene = load(scene_file_path)
	var home := home_scene.instantiate()
	home.departure_amount = challenge.total
	get_tree().change_scene_to_node(home)

func return_to_main_menu() -> void:
	if _starting:
		_open_home_after_payout()
		return
	_close_rules()
	if _traits_overlay != null:
		_close_traits()
	_show_modes()

func _open_rules() -> void:
	if is_instance_valid(_rule_panel):
		return
	var settings: Config = _lan.room_config.duplicate(true) if _lan_page else _solo_config
	settings.mode = _lan.mode if _lan_page else _mode
	_rule_panel = TableSettings.new()
	add_child(_rule_panel)
	_page.hide()
	_rule_panel.applied.connect(_apply_rules)
	_rule_panel.dismissed.connect(_close_rules)
	if not _lan_page:
		_rule_panel.bomb_preview.connect(_preview_bomb)
	_rule_panel.open(settings, not _lan_page or _lan.hosting, not _lan_page)

func _apply_rules(config: Config) -> void:
	if _lan_page:
		_lan.set_table_settings(config)
	else:
		_solo_config = config
	_close_rules()

func _close_rules() -> void:
	if not is_instance_valid(_rule_panel):
		return
	_rule_panel.hide()
	_rule_panel.queue_free()
	_rule_panel = null
	_page.show()
	if not _lan_page:
		_preview_bomb(_solo_config.bomb_selection)
	if _settings_button.is_visible_in_tree():
		_settings_button.grab_focus()

func _preview_bomb(selection: int) -> void:
	if background_match != null:
		return
	var seats: Array[int] = [0, 1, 2, 3]
	match _mode:
		Config.Mode.LANDLORD:
			seats.assign([0, 1, 3])
		Config.Mode.DUEL:
			seats.assign([0, 2])
	_stage.show_menu_preview(seats, &"chance" if selection == Config.BombSelection.CHANCE else &"timed")

func _start() -> void:
	if _starting:
		return
	_starting = true
	_music.stop()
	var config: Config = _solo_config.duplicate(true)
	config.mode = _mode
	config.npc_traits = _traits.duplicate()
	config.npc_custom = _custom.duplicate()
	var match_scene := MATCH_SCENE.instantiate()
	match_scene.config = config
	match_scene.challenge = challenge if challenge != null else Challenge.new()
	var tree := get_tree()
	tree.root.add_child(match_scene)
	tree.current_scene = match_scene
	if background_match != null:
		background_match.queue_free()
	else:
		queue_free()

func _open_traits() -> void:
	if _traits_overlay != null:
		return
	_page.hide()
	_traits_overlay = ColorRect.new()
	_traits_overlay.color = Color(0.02, 0.035, 0.025, 0.54)
	add_child(_traits_overlay)
	_traits_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_traits_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 460
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	panel.add_child(rows)
	_label(rows, "对手性格", 25)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	rows.add_child(tabs)
	for index in _traits.size():
		var tab := _button(Config.seat_label(_mode, index + 1), _select_trait_seat.bind(index), tabs)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_trait_tabs.append(tab)
	for axis in TRAIT_LABELS.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		rows.add_child(row)
		_label(row, TRAIT_LABELS[axis], 16)
		var slider := HSlider.new()
		slider.max_value = 100
		slider.step = 1
		if _mobile:
			slider.custom_minimum_size.y = 36
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.tooltip_text = TRAIT_HINTS[axis]
		slider.value_changed.connect(_change_trait.bind(axis))
		row.add_child(slider)
		_trait_sliders.append(slider)
		var value := _label(row, "", 16)
		value.custom_minimum_size.x = 30
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_trait_values.append(value)
	_trait_status = _label(rows, "", 14)
	_trait_status.add_theme_color_override("font_color", GOLD)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	rows.add_child(actions)
	_button("重掷本席", _reroll_trait_seat, actions)
	_roll_random_button = _button("重掷随机席", _reroll_random_traits, actions)
	_button("完成", _close_traits, actions)
	_select_trait_seat(0)
	_trait_tabs[0].grab_focus()

func _close_traits() -> void:
	var overlay := _traits_overlay
	_traits_overlay = null
	remove_child(overlay)
	overlay.queue_free()
	_trait_tabs.clear()
	_trait_sliders.clear()
	_trait_values.clear()
	_page.show()
	_personality_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if _traits_overlay != null and event.is_action_pressed(&"ui_cancel"):
		_close_traits()
		get_viewport().set_input_as_handled()

func _select_trait_seat(index: int) -> void:
	_trait_seat = index
	for seat in _trait_tabs.size():
		_trait_tabs[seat].theme_type_variation = &"BombChoice" if seat == index else &""
	for axis in _trait_sliders.size():
		var value := _traits[index][axis]
		_trait_sliders[axis].set_value_no_signal(value)
		_trait_values[axis].text = str(value)
	_update_trait_status()

func _change_trait(value: float, axis: int) -> void:
	var traits := _traits[_trait_seat]
	traits[axis] = int(value)
	_traits[_trait_seat] = traits
	_custom[_trait_seat] = true
	_trait_values[axis].text = str(int(value))
	_update_trait_status()

func _update_trait_status() -> void:
	_trait_status.text = "自定义" if _custom[_trait_seat] else "随机"
	if _mode != Config.Mode.TEAM:
		_trait_status.text += " · 本模式仁慈倾向不生效"
	_roll_random_button.disabled = not _custom.has(false)

func _reroll_trait_seat() -> void:
	_traits[_trait_seat] = Config.roll_npc_traits(_roll_rng)
	_custom[_trait_seat] = false
	_select_trait_seat(_trait_seat)

func _reroll_random_traits() -> void:
	for index in _traits.size():
		if not _custom[index]:
			_traits[index] = Config.roll_npc_traits(_roll_rng)
	_select_trait_seat(_trait_seat)

func _clear_page() -> void:
	_mode_buttons.clear()
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()

func _style_menu() -> void:
	var choice_idle := StyleBoxEmpty.new()
	choice_idle.content_margin_left = 13
	choice_idle.content_margin_right = 13
	choice_idle.content_margin_top = 5
	choice_idle.content_margin_bottom = 5
	var choice_hover := theme.get_stylebox("normal", "CompactButton").duplicate() as StyleBoxTexture
	choice_hover.modulate_color.a = 0.82
	var choice_selected := theme.get_stylebox("pressed", "CompactButton").duplicate() as StyleBoxTexture
	choice_selected.modulate_color = Color("#e4d5a4")
	theme.set_type_variation("MenuOption", "CompactButton")
	theme.set_font_size("font_size", "MenuOption", 16)
	theme.set_stylebox("normal", "MenuOption", choice_idle)
	theme.set_stylebox("hover", "MenuOption", choice_hover)
	theme.set_stylebox("pressed", "MenuOption", choice_selected)
	theme.set_stylebox("hover_pressed", "MenuOption", choice_hover)
	theme.set_color("font_pressed_color", "MenuOption", GOLD)
	theme.set_color("font_hover_pressed_color", "MenuOption", GOLD)
	theme.set_type_variation("MenuPrimary", "BombChoice")
	theme.set_font_size("font_size", "MenuPrimary", 22)
	theme.set_color("font_color", "MenuPrimary", Color("#fff0c7"))

func _secondary(text: String, action: Callable, parent: Control) -> Button:
	var button := _button(text, action, parent)
	button.theme_type_variation = &"CompactButton"
	button.custom_minimum_size.y = MobileLayout.BUTTON_HEIGHT if _mobile else 34
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_color_override("font_color", MUTED)
	if parent is HBoxContainer:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return button

func _title(value: String, size: int, tint: Color) -> void:
	_label(_page, value, size).add_theme_color_override("font_color", tint)

func _label(parent: Control, value: String, size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", WorkshopSkin.PAPER)
	parent.add_child(label)
	return label

func _button(value: String, action: Callable, parent: Control = null) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 48
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	(_page if parent == null else parent).add_child(button)
	return button
