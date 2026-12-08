extends Control

const Config = preload("res://scripts/data/match_config.gd")
const Challenge = preload("res://scripts/data/challenge_session.gd")
const Stage = preload("res://scripts/match/table_stage.gd")
const WorkshopSkin = preload("res://scripts/ui/workshop_skin.gd")
const MobileLayout = preload("res://scripts/ui/mobile_layout.gd")
const MATCH_SCENE = preload("res://scenes/match/match.tscn")
const DEFAULT_CONFIG = preload("res://resources/match/prototype_match.tres")
const MENU_MUSIC = preload("res://assets/audio/music/workshop_menu.ogg")
const GOLD := Color("#e4bd83")
const MUTED := Color("#bdc8bd")
const MODES := ["2v2 团体赛", "斗地主", "1v1"]
const SEATS := ["4 人", "3 人", "2 人"]
const BOMBS := ["两者都有", "仅定时", "仅概率"]
const TRAIT_LABELS := ["理智倾向", "进攻倾向", "仁慈倾向", "冒险倾向"]
const TRAIT_HINTS := ["数值越高，越稳定地选择收益最高的动作。",
	"数值越高，越愿意花道具增加对手的损失。",
	"2v2 中，数值越高，越愿意救治只剩 1 点生命的队友。",
	"数值越高，越愿意承担自伤风险，也更愿意保留放大镜。"]

@onready var _stage: Stage = $Workshop
@onready var _music: AudioStreamPlayer = $Music
var _page := VBoxContainer.new()
var _mode: Config.Mode
var _clip_toggle: CheckButton
var _bomb_selection: Config.BombSelection = Config.BombSelection.MIXED
var _bomb_buttons: Array[Button] = []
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
var departure_amount: int = -1

func _ready() -> void:
	_mobile = MobileLayout.active()
	get_node("/root/PauseMenu").set_match_active(false)
	theme = WorkshopSkin.create()
	_style_menu()
	if DisplayServer.get_name() != "headless":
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
	_clear_page()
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
		_secondary("带钱离场", _cash_out, _page)
	else:
		if departure_amount >= 0:
			_title("本次带走 %d" % departure_amount, 17, GOLD)
		_secondary("退出游戏", get_tree().quit, _page)

func _show_config(mode: Config.Mode) -> void:
	_mode = mode
	_traits.clear()
	_custom.clear()
	var config: Config = DEFAULT_CONFIG.duplicate()
	config.mode = mode
	for index in range(config.seat_count() - 1):
		_traits.append(Config.roll_npc_traits(_roll_rng))
		_custom.append(false)
	_clear_page()
	_title(MODES[mode], 42, WorkshopSkin.PAPER)
	if mode == Config.Mode.TEAM:
		_label(_page, "对面是队友 · 每人 4 点生命", 15).add_theme_color_override("font_color", MUTED)
	var settings := PanelContainer.new()
	_page.add_child(settings)
	var options := VBoxContainer.new()
	options.add_theme_constant_override("separation", 4)
	settings.add_child(options)
	_label(options, "炸弹类型", 15).add_theme_color_override("font_color", GOLD)
	var bomb_choices: BoxContainer = options
	if _mobile:
		bomb_choices = HBoxContainer.new()
		options.add_child(bomb_choices)
	for index in BOMBS.size():
		var choice := _button(BOMBS[index], _select_bomb.bind(index), bomb_choices)
		choice.custom_minimum_size.y = MobileLayout.BUTTON_HEIGHT if _mobile else 32
		if _mobile:
			choice.alignment = HORIZONTAL_ALIGNMENT_CENTER
			choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.theme_type_variation = &"MenuOption"
		choice.toggle_mode = true
		_bomb_buttons.append(choice)
	_select_bomb(Config.BombSelection.MIXED)
	_clip_toggle = null
	if mode == Config.Mode.TEAM:
		_clip_toggle = CheckButton.new()
		_clip_toggle.text = "试用筹码夹"
		if _mobile:
			_clip_toggle.custom_minimum_size.y = MobileLayout.BUTTON_HEIGHT
		_page.add_child(_clip_toggle)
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
	if _traits_overlay != null:
		_close_traits()
	_show_modes()

func _select_bomb(selection: Config.BombSelection) -> void:
	_bomb_selection = selection
	for index in BOMBS.size():
		var selected := index == selection
		_bomb_buttons[index].set_pressed_no_signal(selected)
		_bomb_buttons[index].text = ("●   " if selected else "○   ") + BOMBS[index]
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
	var config: Config = DEFAULT_CONFIG.duplicate()
	config.mode = _mode
	config.bomb_selection = _bomb_selection
	config.chip_clip_enabled = _clip_toggle != null and _clip_toggle.button_pressed
	config.npc_traits = _traits.duplicate()
	config.npc_custom = _custom.duplicate()
	var match_scene := MATCH_SCENE.instantiate()
	match_scene.config = config
	match_scene.challenge = challenge if challenge != null else Challenge.new()
	var tree := get_tree()
	tree.root.add_child(match_scene)
	tree.current_scene = match_scene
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
	_bomb_buttons.clear()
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
