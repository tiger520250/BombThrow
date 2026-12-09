extends Node3D

const MobileLayout = preload("res://scripts/ui/mobile_layout.gd")

signal npc_decisions_updated(trigger: StringName)

const Rules = preload("res://scripts/rules/match_rules.gd")
const Npc = preload("res://scripts/npc/npc_policy.gd")
const Config = preload("res://scripts/data/match_config.gd")
const Challenge = preload("res://scripts/data/challenge_session.gd")
const View = preload("res://scripts/ui/table_view.gd")
const Stage = preload("res://scripts/match/table_stage.gd")
const MatchAudio = preload("res://scripts/match/match_audio.gd")
const Items = preload("res://scripts/rules/item_rules.gd")
const LandlordSelection = preload("res://scripts/rules/landlord_selection.gd")
const LanSession = preload("res://scripts/network/lan_duel.gd")
const DiscardMinigame = preload("res://scripts/ui/discard_minigame.gd")
const NO_SLOT := Vector2i(-1, -1)
const TURN_TIME := 15.0
const AFTER_ITEM_TIME := 5.0
const NO_ACTION_TIME := -1.0
const UNLIMITED_TIME := -2.0

@export var config: Config = preload("res://resources/match/prototype_match.tres")
var challenge: Challenge
var lan_match := false

@onready var _view: View = $HUD/Interface
@onready var _stage: Stage = $TableStage
@onready var _audio: MatchAudio = $MatchAudio
@onready var _lan: LanSession = get_node("/root/LanDuel")

var pace: float = 1.0
var _rules := Rules.new()
var _match_id: int = 0
var _locked: bool = false
var _departing := false
var _mode_picker: CanvasLayer
var _reading: int = -1
var _npc_traits: Array[Vector4i] = []
var _npc_rng: RandomNumberGenerator
var _npc_reading := -1
var _npc_choice: Dictionary = {}
var _definitions: Dictionary
var _snapshot: Dictionary
var _selected_slot: Vector2i = NO_SLOT
var _hovered_slot: Vector2i = NO_SLOT
var _glove_targets: Array[Vector2i] = []
var _steal_slot := NO_SLOT
var _steal_item: StringName = &""
var _steal_version := 0
var _cabinet: DiscardMinigame
var _browsing := false
var _watch_opponents := true
var _npc_action := false
var _resolving := false
var _discard_blocked := true
var _selected_version := 0
var _discard_slot := NO_SLOT
var _discard_item: StringName = &""
var _discard_version := 0
var _resume_item: StringName = &""
var _resume_progress := 0
var _resume_route: Array[float] = []
var _action_time := NO_ACTION_TIME
var _playing_item := false
var _button_starting := false
var _ward_animating := false
var _queued_ward: Dictionary = {}
var _gift_tool: StringName = &""
var _clip_gift_slot := -1
var _clip_gift_version := 0
var _gift_source_slot := -1

func _enter_tree() -> void:
	var stage: Stage = $TableStage
	stage.configure(config.mode)
	if lan_match:
		stage.seat_avatars = get_node("/root/LanDuel").initial_avatars()

func _ready() -> void:
	get_node("/root/PauseMenu").set_match_active(true, lan_match)
	if challenge == null:
		challenge = Challenge.new()
	_view.restart_requested.connect(_restart)
	_view.mode_change_requested.connect(_change_mode)
	_view.leave_spectating_requested.connect(return_to_main_menu)
	_view.cash_out_requested.connect(_cash_out)
	_view.observation_requested.connect(_toggle_observation)
	_view.discard_requested.connect(_open_discard)
	_view.resume_turn_requested.connect(_return_to_action)
	_view.ward_requested.connect(_request_ward)
	_view.clip_recipient_requested.connect(_send_clip)
	_cabinet = DiscardMinigame.new()
	_cabinet.name = "DiscardMinigame"
	$HUD.add_child(_cabinet)
	_cabinet.cancel_requested.connect(_cancel_discard)
	_cabinet.landed_in_bin.connect(_commit_discard)
	_cabinet.closed.connect(_discard_closed)
	_definitions = _view.definitions()
	if lan_match:
		_view.set_lan_match()
		_lan.batch_available.connect(_play_lan_batch)
		_lan.turn_opened.connect(_open_lan_turn)
		_lan.lobby_opened.connect(_open_lan_lobby)
		_lan.connection_ended.connect(_lan_disconnected)
		_locked = true
		_play_lan_batch.call_deferred()
		return
	_restart()

func _lan_disconnected(_message: String) -> void:
	_open_lan_lobby()

func _open_lan_lobby() -> void:
	get_node("/root/PauseMenu").dismiss()
	var menu_scene: PackedScene = load("res://scenes/ui/main_menu.tscn")
	var menu := menu_scene.instantiate()
	menu.show_lan = true
	get_tree().change_scene_to_node(menu)

func _local_lan_view(server_view: Dictionary) -> Dictionary:
	var view := server_view.duplicate(true)
	for field in ["health", "inventories", "asleep", "health_limits", "wards", "names", "avatars"]:
		view[field] = _local_lan_array(server_view[field])
	for field in ["holder", "landing", "landlord", "pot_target"]:
		if view[field] >= 0:
			view[field] = _lan.display_seat(view[field])
	for slot: int in view.clip_choices:
		var seats: Array = view.clip_choices[slot]
		for index in seats.size():
			seats[index] = _lan.display_seat(seats[index])
		seats.sort()
	for action: Dictionary in view.legal_items:
		if action.has("target"):
			action.target = _lan.display_seat(action.target)
	return view

func _local_lan_array(values: Array) -> Array:
	var rotated := values.duplicate()
	for seat in values.size():
		rotated[seat] = values[_lan.server_seat(seat)]
	return rotated

func _local_lan_event(server_event: Dictionary) -> Dictionary:
	var event := server_event.duplicate(true)
	for field in ["seat", "from", "landing", "target", "promoted"]:
		if event.get(field, -1) >= 0:
			event[field] = _lan.display_seat(event[field])
	for field in ["path", "healed"]:
		if event.has(field):
			for index in event[field].size():
				event[field][index] = _lan.display_seat(event[field][index])
	if event.has("restored"):
		event.restored = _local_lan_array(event.restored)
	for affected: Dictionary in event.get("affected", []):
		affected.seat = _lan.display_seat(affected.seat)
	return event

func _play_lan_batch() -> void:
	var batch := _lan.take_batch()
	if batch.is_empty():
		return
	var sequence: int = batch.revision
	var next_view := _local_lan_view(batch.view)
	_view.set_lan_names(next_view.names)
	if _stage.seat_avatars != next_view.avatars:
		_stage.seat_avatars = next_view.avatars
		for seat in range(1, next_view.avatars.size()):
			_stage.set_expression(seat, Stage.PortraitMood.CALM)
	_locked = true
	_action_time = NO_ACTION_TIME
	_clear_selection()
	if not _snapshot.is_empty() and next_view.turn_id != _snapshot.turn_id:
		_reading = -1
	for server_event: Dictionary in batch.events:
		var event := _local_lan_event(server_event)
		match event.kind:
			&"used":
				_snapshot = next_view
				var actor: int = event.seat
				if actor != Rules.PLAYER:
					await _stage.focus_holder(actor, pace)
				await _animate_item({"event": event, "private_reading": batch.reading})
				_stage.set_expression(actor, Stage.PortraitMood.CALM)
				_action_time = NO_ACTION_TIME
			&"ward":
				_snapshot = next_view
				_queued_ward = event
				await _play_wards()
			&"gift":
				_snapshot = next_view
				await _show_gift(event)
			&"forfeit":
				_view.note("%s已离开牌桌，判定出局" % _view.seat_name(event.seat))
				_stage.set_expression(event.seat, Stage.PortraitMood.HURT)
				if event.seat != Rules.PLAYER:
					_stage.leave_shadow(event.seat, pace)
				_audio.play_cue(&"death_npc", -5.0)
				await _pause(0.55)
			&"discard":
				_stage.animate_discard(Vector2i(event.seat, event.slot), _definitions, pace)
				_view.note("%s丢弃了%s" % [_view.seat_name(event.seat), _definitions[event.item].label])
				await _pause(0.42)
			&"skipped":
				_view.note("%s 因假死跳过行动" % _view.seat_name(event.seat))
				await _pause(0.48)
			&"motion":
				_stage.set_expression(event.from, Stage.PortraitMood.CALM)
				_refresh_discard_controls()
				await _stage.press_turn_button(event.from, pace, _audio.play_cue.bind(&"select_hold_position", -5.0))
				_audio.play_cue(&"bomb_hold" if event.path.is_empty() else &"bomb_pass", -5.0)
				_view.note("炸弹传向%s" % _view.seat_name(event.landing))
				await _stage.play_motion(event.from, event.path, _snapshot.direction, pace)
			&"safe":
				_view.note("水瓶推迟了爆炸" if event.delayed else "炸弹没有爆炸")
			&"blast":
				_show_blast(event)
				await _play_reactions(event)
				_stage.retire_bomb()
			&"asleep":
				_view.note("%s进入假死，本回合免伤" % _view.seat_name(event.seat))
				await _pause(0.42)
			&"round":
				var previous_mode: int = _snapshot.get("mode", next_view.mode)
				_snapshot = next_view
				_match_id = _snapshot.match_id
				_stage.dock_for_round()
				_refresh(false)
				if previous_mode != _snapshot.mode:
					await _present_mode_change(event)
				_show_round(event)
				await _present_round(event)
	_snapshot = next_view
	if not _watch_opponents:
		_browsing = not _is_player_turn() or _cabinet.visible
	elif _browsing and _is_player_turn() and not _cabinet.visible:
		_return_to_action()
	_discard_blocked = _snapshot.outcome != &"" or _snapshot.health[0] <= 0
	_check_discard_target()
	if _snapshot.outcome == &"":
		await _stage.focus_holder(_snapshot.holder, pace)
	_set_prize_total(_lan.total)
	_refresh()
	_lan.acknowledge(sequence)

func _open_lan_turn() -> void:
	if _snapshot.outcome == &"" and _snapshot.holder != Rules.PLAYER:
		_stage.set_expression(_snapshot.holder, Stage.PortraitMood.THINKING)
	_locked = false
	_action_time = _lan_seconds_left()
	_refresh()
	if _is_player_turn() and _snapshot.stolen_clip_slot >= 0:
		_select_gift(Items.CLIP, _snapshot.stolen_clip_slot)

func _lan_seconds_left() -> float:
	if _lan.deadline == _lan.UNLIMITED_TURN:
		return UNLIMITED_TIME
	return maxf(0.0, (_lan.deadline - Time.get_ticks_msec()) / 1000.0) if _lan.deadline > 0 else NO_ACTION_TIME

func _set_action_time(seconds: float) -> void:
	_action_time = UNLIMITED_TIME if config.unlimited_turn_time else seconds

func _has_action_time() -> bool:
	return _action_time > 0.0 or _action_time == UNLIMITED_TIME

func _change_mode() -> void:
	if lan_match:
		return_to_main_menu()
		return
	if _mode_picker != null or _snapshot.is_empty():
		return
	if _snapshot.health[Rules.PLAYER] > 0 and (_locked or _snapshot.outcome == &""):
		return
	var menu_scene: PackedScene = load("res://scenes/ui/main_menu.tscn")
	var menu := menu_scene.instantiate()
	menu.challenge = challenge
	menu.background_match = self
	menu._solo_config = config.duplicate(true)
	menu.return_to_table_requested.connect(_close_mode_picker)
	_mode_picker = CanvasLayer.new()
	_mode_picker.layer = 2
	add_child(_mode_picker)
	_stage.freeze_camera(true)
	_view.hide()
	_mode_picker.add_child(menu)
	if is_instance_valid(_view._mode_banner):
		_view.mode_confirmed.emit()

func _close_mode_picker() -> void:
	_mode_picker.queue_free()
	_mode_picker = null
	_stage.freeze_camera(false)
	_view.show()

func _cash_out() -> void:
	if _locked or _snapshot.get("outcome", &"") == &"":
		return
	_locked = true
	_departing = true
	_view.hide_for_departure()
	await _stage.slide_payout(challenge.total, pace)
	await _stage.dim_room(pace)
	if DisplayServer.get_name() != "headless" and pace >= 0.05:
		await _view.choose_opening("带钱离场", "你带走了 %d。身后，工房的灯灭了。" % challenge.total,
			["返回首页"])
	_open_menu(null, challenge.total)

func return_to_main_menu() -> void:
	if lan_match:
		_lan.close()
		_open_lan_lobby()
		return
	if _departing:
		_open_menu(null, challenge.total)
		return
	if _snapshot.get("match_id", -1) == _match_id:
		challenge.settle(_match_id, _rules.snapshot().outcome)
	_open_menu(challenge)

func _open_menu(session: Challenge, departure_amount: int = -1) -> void:
	var menu_scene: PackedScene = load("res://scenes/ui/main_menu.tscn")
	var menu := menu_scene.instantiate()
	menu.challenge = session
	menu.departure_amount = departure_amount
	get_tree().change_scene_to_node(menu)

func _restart() -> void:
	if lan_match:
		_lan.rematch()
		return
	if _locked:
		return
	_start(int(randi()), _match_id == 0)

func _start(match_seed: int, use_preview: bool = false) -> void:
	_browsing = false
	_watch_opponents = true
	_discard_blocked = true
	_action_time = NO_ACTION_TIME
	_clear_discard_progress()
	_stage.dock_for_round()
	_stage.set_npc_observation(true, pace)
	_clear_selection()
	_match_id = challenge.begin_match()
	_reading = -1
	_npc_reading = -1
	_npc_choice.clear()
	_npc_traits = config.traits_for_match(match_seed, use_preview)
	_npc_rng = Npc.decision_rng(match_seed)
	_locked = true
	_stage.retire_bomb()
	_set_prize_total(challenge.total)
	_view.show_prize(challenge.next_prize())
	var interactive := DisplayServer.get_name() != "headless" and pace >= 0.05
	if _match_id == 1 and interactive:
		await _view.choose_opening("午夜赌桌",
			"工头：赢了拿 %d。打完这桌，想走就走。" % challenge.next_prize(), ["入座", "跳过"])
	var landlord := 0
	if config.mode == Config.Mode.LANDLORD:
		landlord = await _choose_landlord(match_seed)
	var round_event: Dictionary = _rules.start(config, _match_id, match_seed, landlord)
	_snapshot = _rules.snapshot()
	_refresh(false)
	_show_round(round_event)
	await _stage.return_guests(pace)
	await _present_round(round_event)
	_discard_blocked = false
	_think_npcs(&"round")
	await _run_until_player()
	_locked = false
	_refresh()

func _process(delta: float) -> void:
	if lan_match:
		var before := ceili(_action_time)
		_action_time = _lan_seconds_left()
		if before != ceili(_action_time):
			_refresh_discard_controls()
		return
	if _action_time < 0.0 or _playing_item:
		return
	var previous := ceili(_action_time)
	_action_time = maxf(0.0, _action_time - delta)
	if previous != ceili(_action_time):
		_refresh_discard_controls()
	if _action_time == 0.0 and not _locked and _is_player_turn():
		_on_turn(true)

func _can_browse() -> bool:
	return not _discard_blocked and not _snapshot.is_empty() and _snapshot.health[Rules.PLAYER] > 0

func _can_select_discard() -> bool:
	return (_can_browse() and _snapshot.asleep[Rules.PLAYER] == 0 and not _cabinet.visible
		and (_browsing or (_is_player_turn() and not _locked)))

func _is_ordinary_player_slot(slot: Vector2i) -> bool:
	return slot.x == Rules.PLAYER and slot.y >= 0 and slot.y < Rules.SLOT_COUNT

func _refresh_discard_controls() -> void:
	if _snapshot.is_empty():
		return
	var other_holds: bool = _snapshot.holder != Rules.PLAYER
	var has_time := _has_action_time()
	var unlimited := _action_time == UNLIMITED_TIME
	var seconds := ceili(_action_time)
	var caption := "结算中"
	if _snapshot.outcome != &"":
		caption = "本局结束"
	elif unlimited:
		caption = "%s · 不限时" % _view.seat_name(_snapshot.holder)
	elif _action_time >= 0.0:
		caption = "%s · %02d 秒" % [_view.seat_name(_snapshot.holder), seconds]
	_stage.show_action_time(caption)
	_stage.set_turn_button(_snapshot.holder if has_time else -1, _can_press_turn_button())
	_cabinet.set_action_time(-1 if other_holds else seconds, not other_holds and unlimited)
	if lan_match:
		var ward_ready: bool = not _locked and has_time and other_holds and (
			_snapshot.health[0] > 0 and not _snapshot.ward_used and not _snapshot.wards[0] and _snapshot.asleep[0] == 0
			and _snapshot.inventories[0].has(Items.WARD))
		_view.show_discard_controls(_can_browse() and other_holds and not _cabinet.visible, not _watch_opponents,
			_gift_tool == &"" and _can_select_discard() and _is_ordinary_player_slot(_selected_slot) and _item_at(_selected_slot) != &"",
			_browsing and not other_holds and not _cabinet.visible)
		_view.show_ward_control(not _cabinet.visible and _snapshot.outcome == &"" and other_holds,
			_snapshot.inventories[0], ward_ready)
		return
	var can_browse := _can_browse()
	var table_visible := not _cabinet.visible
	var opponent_turn := can_browse and other_holds
	_view.show_discard_controls(opponent_turn and table_visible and (_npc_action or _resolving), not _watch_opponents,
		_gift_tool == &"" and _can_select_discard() and _is_ordinary_player_slot(_selected_slot)
			and _item_at(_selected_slot) != &"" and _selected_version == _rules.slot_version(_selected_slot),
		can_browse and table_visible and _browsing and not opponent_turn and has_time)
	var ward_window := _ward_window()
	_view.show_ward_control(ward_window, _snapshot.inventories[0], ward_window and _rules.can_place_ward(0))

func _ward_window() -> bool:
	return not _discard_blocked and not _cabinet.visible and (_action_time != NO_ACTION_TIME or _button_starting)

func _request_ward() -> void:
	if lan_match:
		if not _locked and not _snapshot.is_empty():
			_lan.send_action(&"ward", _match_id, _snapshot.turn_id)
		return
	if _ward_window() and _place_ward(0):
		_think_npcs(&"item")
		if not _playing_item and not _button_starting:
			_play_wards()

func _place_ward(seat: int) -> bool:
	var event := _rules.place_ward(_match_id, _snapshot.turn_id, seat)
	if event.is_empty():
		return false
	_queued_ward = event
	_snapshot = _rules.snapshot()
	_check_discard_target()
	_refresh_discard_controls()
	return true

func _play_wards() -> void:
	while _ward_animating:
		await get_tree().process_frame
	if _queued_ward.is_empty():
		return
	_ward_animating = true
	var event := _queued_ward
	_queued_ward = {}
	_stage.remove_visible_item(Vector2i(event.seat, event.source_slot), _definitions, pace)
	_stage.show_wards(_snapshot.wards, _definitions[Items.WARD].icon)
	_view.note("本回合为%s抵消 1 点爆炸伤害" % ("你" if event.seat == Rules.PLAYER else _view.seat_name(event.seat)))
	_audio.use_item(Items.WARD, event.seat == 0)
	await _stage.play_ward(event.seat, event.source_slot, _definitions[Items.WARD].icon, pace)
	await _stage.focus_holder(_snapshot.holder, pace)
	_ward_animating = false
	_refresh_discard_controls()

func _think_npcs(trigger: StringName) -> void:
	if trigger == &"blast" or _snapshot.outcome != &"":
		_npc_choice.clear()
		npc_decisions_updated.emit(trigger)
		return
	var event := trigger
	while true:
		var plan := Npc.plan_event(_rules, _snapshot, _npc_traits, _npc_rng, _npc_reading, _button_starting)
		_npc_choice = plan.holder
		npc_decisions_updated.emit(event)
		var reaction: Dictionary = plan.reaction
		if reaction.is_empty():
			return
		if reaction.item == Items.WARD:
			if not _place_ward(reaction.seat):
				return
		else:
			var gift := _rules.gift_item(_match_id, _snapshot.turn_id, reaction.seat, reaction.item, reaction.gift_slot)
			if gift.is_empty():
				return
			_announce_gift(gift)
		event = &"item"

func _can_press_turn_button() -> bool:
	return (_has_action_time() and not _locked and not _browsing and not _cabinet.visible and not _ward_animating
		and _is_player_turn())

func _toggle_observation() -> void:
	if not (lan_match or _npc_action or _resolving) or not _can_browse() or _cabinet.visible or _snapshot.holder == Rules.PLAYER:
		return
	_watch_opponents = not _watch_opponents
	_browsing = not _watch_opponents
	_clear_selection()
	_stage.set_npc_observation(_watch_opponents, pace)
	_refresh_discard_controls()

func _return_to_action() -> void:
	_browsing = false
	if _watch_opponents:
		_stage.set_npc_observation(true, pace)
	_clear_selection()
	_refresh_discard_controls()

func _open_discard() -> void:
	if not _can_select_discard() or not _is_ordinary_player_slot(_selected_slot):
		return
	var item := _item_at(_selected_slot)
	if _discard_status(_selected_slot, item, _selected_version) != &"ok":
		_clear_selection()
		_view.note("原格的道具已被抢用或更换")
		return
	_discard_slot = _selected_slot
	_discard_item = item
	_discard_version = _selected_version
	if _resume_item != item:
		_clear_discard_progress()
	_clear_selection()
	_cabinet.open(_definitions[item].icon, _resume_route, _resume_progress, pace)
	_refresh_discard_controls()

func _clear_discard_progress() -> void:
	_resume_item = &""
	_resume_progress = 0
	_resume_route.clear()

func _cancel_discard() -> void:
	_close_discard(true)
	if _is_player_turn() and _has_action_time():
		_return_to_action()

func prepare_pause() -> void:
	if _cabinet.visible:
		_close_discard(true, true)
		if _is_player_turn() and _has_action_time():
			_return_to_action()

func _close_discard(save_progress: bool, immediate: bool = false) -> void:
	if _discard_slot != NO_SLOT:
		if save_progress:
			_resume_item = _discard_item
			_resume_progress = _cabinet.passed
			_resume_route = _cabinet.route.duplicate()
		else:
			_clear_discard_progress()
		_discard_slot = NO_SLOT
	if _cabinet.phase != DiscardMinigame.Phase.CLOSING or immediate:
		_cabinet.close(pace, immediate)

func _discard_status(slot: Vector2i, item: StringName, version: int) -> StringName:
	if not lan_match:
		return _rules.discard_status(_match_id, slot, item, version)
	if _snapshot.outcome != &"" or _snapshot.health[0] <= 0 or _snapshot.asleep[0] > 0 or not _is_ordinary_player_slot(slot):
		return &"closed"
	if _item_at(slot) == &"":
		return &"empty"
	return &"ok" if _item_at(slot) == item and _snapshot.slot_versions[slot.y] == version else &"replaced"

func _check_discard_target() -> void:
	if _discard_slot == NO_SLOT:
		return
	var status := _discard_status(_discard_slot, _discard_item, _discard_version)
	if status == &"ok":
		return
	_close_discard(false)
	_view.note("道具已被抢用" if status == &"empty" else "原格的道具已更换")

func _commit_discard() -> void:
	if _discard_blocked or _discard_slot == NO_SLOT:
		return
	_check_discard_target()
	if _discard_slot == NO_SLOT:
		return
	if lan_match:
		_lan.discard(_match_id, _discard_slot.y, _discard_item, _discard_version)
		_close_discard(false)
		return
	if _rules.discard_item(_match_id, _discard_slot, _discard_item, _discard_version):
		_stage.stage_discard(_discard_slot)
		if not _resolving or _button_starting:
			_snapshot = _rules.snapshot()
			_think_npcs(&"discard")
		_close_discard(false)
		if not _playing_item and not _resolving:
			_play_wards()
		if _is_player_turn() and _has_action_time():
			_return_to_action()

func _discard_closed() -> void:
	_stage.show_discard(_definitions, pace)
	_refresh_discard_controls()

func _choose_landlord(match_seed: int) -> int:
	var selection_rng := RandomNumberGenerator.new()
	selection_rng.seed = match_seed
	var claims: Array[bool] = [false, selection_rng.randi_range(0, 1) == 1,
		selection_rng.randi_range(0, 1) == 1]
	var interactive := DisplayServer.get_name() != "headless" and pace >= 0.05
	if interactive:
		claims[0] = await _view.choose_opening("抢地主", "地主在第一轮先持有炸弹。", ["不抢", "抢地主"]) == 1
	var seats := LandlordSelection.candidates(claims)
	while seats.size() > 1:
		var choices: Dictionary[int, int] = {}
		for seat in seats:
			choices[seat] = selection_rng.randi_range(0, 2)
		if interactive and seats.has(Rules.PLAYER):
			choices[Rules.PLAYER] = await _view.choose_opening("猜拳定地主",
				"无人抢地主，三人一起猜拳。" if not claims.has(true) else "选择抢地主的人进行猜拳。",
				LandlordSelection.GESTURE_NAMES)
		seats = LandlordSelection.advance(choices)
		if interactive:
			var results := PackedStringArray()
			for seat: int in choices:
				var name := "你" if seat == Rules.PLAYER else "对手 %d" % seat
				results.append("%s · %s" % [name, LandlordSelection.GESTURE_NAMES[choices[seat]]])
			await _view.choose_opening("猜拳结果", "   /   ".join(results), ["继续"])
	return seats[0]

func _input(event: InputEvent) -> void:
	if _mode_picker != null or not event is InputEventMouseMotion:
		return
	var over_button := _can_press_turn_button() and _stage.point_at_turn_button(event.position)
	_stage.hover_turn_button(over_button)
	if over_button:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
		return
	if (_locked and not _can_select_discard()) or _cabinet.visible:
		return
	var hovered := _pick_table_slot(event.position)
	if _item_at(hovered) == &"":
		hovered = NO_SLOT
	if hovered != _hovered_slot:
		_hovered_slot = hovered
		_update_slot_feedback()
	else:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hovered != NO_SLOT else Input.CURSOR_ARROW)

func _unhandled_input(event: InputEvent) -> void:
	if _mode_picker != null or (_locked and not _can_select_discard()) or _cabinet.visible:
		return
	if event.is_action_pressed(&"ui_cancel") and (_selected_slot != NO_SLOT or _gift_tool != &""):
		_clear_selection()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if _can_press_turn_button() and _stage.point_at_turn_button(event.position):
					_on_turn()
				else:
					_click_slot(_pick_table_slot(event.position, MobileLayout.active()))
				get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT:
				_clear_selection()
				get_viewport().set_input_as_handled()

func _pick_table_slot(point: Vector2, touch: bool = false) -> Vector2i:
	if not _glove_targets.is_empty():
		var target := _stage.pick_slot(point, _glove_targets, touch)
		if target != NO_SLOT:
			return target
	return _stage.pick_slot(point, [], touch)

func _click_slot(slot: Vector2i) -> void:
	var item: StringName = _item_at(slot)
	if _gift_tool != &"":
		if _is_ordinary_player_slot(slot) and _gift_options(_gift_tool).has(slot.y):
			if _gift_tool == Items.CLIP:
				_clip_gift_slot = slot.y
				_clip_gift_version = _snapshot.slot_versions[slot.y] if lan_match else _rules.slot_version(slot)
				_selected_slot = slot
				_update_slot_feedback()
				var clip = _definitions[Items.CLIP]
				_view.show_item_info(clip.label, "把%s送给谁？" % _definitions[item].label, clip.icon)
				_view.show_clip_recipients(_clip_choices()[slot.y], _snapshot)
			else:
				_send_gift(slot.y)
		else:
			_clear_selection()
		return
	if not _glove_targets.is_empty() and _glove_targets.has(slot):
		_confirm_steal(slot, item)
		return
	if item == &"":
		_clear_selection()
		return
	var player_turn: bool = _is_player_turn()
	var usable: bool = player_turn and _has_action_time() and not _browsing and not _locked and not _ward_animating and slot.x == Rules.PLAYER and (
		_can_use(item) or (item in [Items.POT, Items.CLIP] and not _gift_options(item).is_empty()))
	if _selected_slot == slot and usable and _glove_targets.is_empty():
		if item == Items.GLOVE:
			_select_glove_target()
		elif item in [Items.POT, Items.CLIP]:
			_select_gift(item, slot.y)
		else:
			_use_item(item, slot)
		return
	_glove_targets.clear()
	_steal_slot = NO_SLOT
	if _selected_slot != slot:
		_audio.select_item(item)
	_selected_slot = slot
	_selected_version = _snapshot.slot_versions[slot.y] if lan_match and _is_ordinary_player_slot(slot) else (0 if lan_match else _rules.slot_version(slot))
	_update_slot_feedback()
	var definition = _definitions[item]
	var status: String = ""
	if slot.x == Rules.PLAYER:
		if _browsing:
			status = " · 地主专用" if slot.y == Rules.SLOT_COUNT else ""
		elif usable:
			status = " · 再次点击瞄准" if item == Items.GLOVE else " · 再次点击使用"
		elif item == Items.WATER and player_turn and _snapshot.water_next:
			status = " · 本回合已用过水瓶"
		else:
			status = " · 当前不可用"
	_view.show_item_definition(definition, _view.seat_name(slot.x) + status)
	_refresh_discard_controls()

func _item_at(slot: Vector2i) -> StringName:
	if _snapshot.is_empty() or slot == NO_SLOT or _snapshot.health[slot.x] == 0:
		return &""
	var inventory: Array = _snapshot.inventories[slot.x]
	return inventory[slot.y] if slot.y < inventory.size() else &""

func _is_player_turn() -> bool:
	return not _snapshot.is_empty() and _snapshot.holder == Rules.PLAYER and _snapshot.asleep[Rules.PLAYER] == 0 and _snapshot.outcome == &""

func _gift_options(tool: StringName) -> Array:
	if tool == Items.CLIP:
		return _clip_choices().keys()
	if lan_match:
		return _snapshot.get("pot_options", [])
	return _rules.gift_options(0, tool)

func _clip_choices() -> Dictionary:
	return _snapshot.get("clip_choices", {}) if lan_match else _rules.clip_options(0)

func _select_gift(tool: StringName, source_slot: int) -> void:
	if not _is_player_turn() or _ward_animating or _resolving or not _has_action_time() or _cabinet.visible or _locked:
		return
	var options := _gift_options(tool)
	if options.is_empty():
		return
	_clear_selection()
	_gift_tool = tool
	_gift_source_slot = source_slot
	_selected_slot = Vector2i(0, source_slot)
	for index in options:
		_glove_targets.append(Vector2i(0, index))
	_update_slot_feedback()
	var definition = _definitions[tool]
	var prompt := "选择要送出的道具。"
	if tool == Items.POT:
		var target: int = _snapshot.pot_target if lan_match else _rules.gift_recipient(0, tool)
		prompt = "选择要送给%s的道具。" % _view.seat_name(target)
	_view.show_item_info(definition.label, prompt, definition.icon)
	_refresh_discard_controls()

func _send_clip(seat: int) -> void:
	if _gift_tool != Items.CLIP or _resolving or _ward_animating or not _has_action_time() or (lan_match and _locked):
		return
	if _clip_gift_slot < 0:
		return
	var version: int = _snapshot.slot_versions[_clip_gift_slot] if lan_match else _rules.slot_version(Vector2i(0, _clip_gift_slot))
	if version != _clip_gift_version:
		_clear_selection()
		_view.note("原格道具已更换，请重新选择。")
		return
	if seat in _clip_choices().get(_clip_gift_slot, []):
		_send_gift(_clip_gift_slot, seat)

func _send_gift(index: int, target: int = -1) -> void:
	if lan_match:
		var kind: StringName = &"pot" if _gift_tool == Items.POT else &"clip"
		var source := _gift_source_slot
		_clear_selection()
		_lan.send_action(kind, _match_id, _snapshot.turn_id, index, source, target)
		return
	var event := _rules.gift_item(_match_id, _snapshot.turn_id, 0, _gift_tool, index, target, _gift_source_slot)
	_clear_selection()
	if not event.is_empty():
		_locked = true
		_playing_item = true
		await _announce_gift(event)
		_playing_item = false
		_locked = false
		_refresh()
		_think_npcs(&"item")
		_play_wards()

func _announce_gift(event: Dictionary) -> void:
	_snapshot = _rules.snapshot()
	_check_discard_target()
	await _show_gift(event)
	_refresh()

func _show_gift(event: Dictionary) -> void:
	_view.note("%s已转交给%s" % [_definitions[event.gift].label, _view.seat_name(event.target)])
	var sound := _audio.use_item.bind(event.item, event.seat == 0)
	if event.item == Items.CLIP:
		await _stage.play_clip_transfer(event, _definitions[event.gift].icon, pace, _take_visual_item, sound)
	else:
		sound.call()

func _can_use(item: StringName) -> bool:
	for option in _snapshot.legal_items:
		if option.item == item:
			return true
	return false

func _select_glove_target() -> void:
	for option in _snapshot.legal_items:
		if option.item != Items.GLOVE:
			continue
		var inventory: Array = _snapshot.inventories[option.target]
		for index in range(mini(inventory.size(), Rules.SLOT_COUNT)):
			if inventory[index] == option.stolen:
				_glove_targets.append(Vector2i(option.target, index))
	_update_slot_feedback()
	var definition = _definitions[Items.GLOVE]
	_view.show_item_info(definition.label, "点两次高亮道具来抢用。", definition.icon)

func _confirm_steal(slot: Vector2i, item: StringName) -> void:
	if not _is_player_turn() or not _has_action_time() or _locked or _browsing or _ward_animating or (
			_item_at(_selected_slot) != Items.GLOVE or item == &""):
		_clear_selection()
		return
	var version := 0 if lan_match else _rules.slot_version(slot)
	if slot == _steal_slot and item == _steal_item and version == _steal_version:
		_use_item(Items.GLOVE, _selected_slot, slot)
		return
	_steal_slot = slot
	_steal_item = item
	_steal_version = version
	_audio.select_item(item)
	_update_slot_feedback()
	var definition = _definitions[item]
	_view.show_item_definition(definition, "已锁定 · 再点同一件抢用")

func _update_slot_feedback() -> void:
	var gift_source := Vector2i(0, _gift_source_slot) if _gift_tool != &"" else NO_SLOT
	_stage.highlight_slots(_selected_slot, _glove_targets, _hovered_slot,
		_gift_tool == &"" and not _glove_targets.is_empty(), _steal_slot, gift_source)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _hovered_slot != NO_SLOT
		else Input.CURSOR_ARROW)

func _clear_selection() -> void:
	_gift_tool = &""
	_gift_source_slot = -1
	_clip_gift_slot = -1
	_selected_slot = NO_SLOT
	_hovered_slot = NO_SLOT
	_glove_targets.clear()
	_steal_slot = NO_SLOT
	_update_slot_feedback()
	_view.show_item_info("")

func _use_item(item: StringName, source: Vector2i, target: Vector2i = NO_SLOT) -> void:
	if lan_match:
		_lan.send_action(&"use", _match_id, _snapshot.turn_id, source.y, target.y, target.x)
		_clear_selection()
		return
	var result: Dictionary = _rules.use_item(_match_id, _snapshot.turn_id, Rules.PLAYER, item,
		target.x, _item_at(target), source.y, target.y)
	if result.is_empty():
		_clear_selection()
		return
	_clear_selection()
	_locked = true
	_refresh_discard_controls()
	_view.show_state(_snapshot, true, _reading)
	_snapshot = _rules.snapshot()
	await _animate_item(result)
	_locked = false
	_refresh()
	if result.event.get("gift_ready", false) and _is_player_turn():
		_select_gift(Items.CLIP, result.event.source_slot)

func _animate_item(result: Dictionary) -> void:
	var event: Dictionary = result.event
	_stage.set_expression(event.seat, Stage.PortraitMood.WICKED)
	var source := Vector2i(event.seat, event.source_slot)
	var target := Vector2i(event.target, event.target_slot) if event.has("target") else NO_SLOT
	_playing_item = true
	await _stage.play_item_action(event, source, target, pace,
		_take_visual_item, _play_item_sound.bind(event.seat == Rules.PLAYER),
		_show_item_effect.bind(result))
	_playing_item = false
	await _play_wards()
	if not lan_match:
		_set_action_time(AFTER_ITEM_TIME)
	_refresh_discard_controls()

func _take_visual_item(slot: Vector2i) -> void:
	_stage.remove_visible_item(slot, _definitions, pace)

func _play_item_sound(item: StringName, player: bool) -> void:
	_audio.use_item(item, player)

func _on_turn(timed_out: bool = false) -> void:
	if _locked or not _is_player_turn() or (not timed_out and not _can_press_turn_button()):
		return
	if lan_match:
		_lan.send_action(&"pass", _match_id, _snapshot.turn_id)
		return
	_action_time = NO_ACTION_TIME
	_clear_selection()
	_locked = true
	_view.show_state(_snapshot, true, _reading)
	await _resolve_turn()
	await _run_until_player()
	_locked = false
	_refresh()

func _run_until_player() -> void:
	while _snapshot.outcome == &"":
		await _play_wards()
		if _snapshot.holder == Rules.PLAYER:
			if _snapshot.asleep[Rules.PLAYER] == 0:
				if _browsing and not _cabinet.visible:
					_return_to_action()
				_set_action_time(TURN_TIME)
				return
		elif _snapshot.asleep[_snapshot.holder] == 0:
			if not _watch_opponents:
				_browsing = true
			await _run_npc()
			await _resolve_turn()
			continue
		await _resolve_turn(false)

func _run_npc() -> void:
	_npc_action = true
	var seat: int = _snapshot.holder
	_stage.set_expression(seat, Stage.PortraitMood.THINKING)
	_refresh_discard_controls()
	_view.show_state(_snapshot, false, -1)
	await _stage.focus_holder(_snapshot.holder, pace)
	_set_action_time(TURN_TIME)
	_refresh_discard_controls()
	await _pause(0.75)
	while _has_action_time():
		await _play_wards()
		if not _has_action_time() or _npc_choice.is_empty():
			break
		var choice := _npc_choice
		_npc_choice = {}
		if choice.has("discard_slot"):
			var discarded := _rules.discard_npc_item(_match_id, _snapshot.turn_id, _snapshot.holder, choice.discard_slot)
			if discarded.is_empty():
				break
			_stage.animate_discard(Vector2i(discarded.seat, discarded.slot), _definitions, pace)
			_snapshot = _rules.snapshot()
			_view.note("%s丢弃了%s" % [_view.seat_name(discarded.seat), _definitions[discarded.item].label])
			_think_npcs(discarded.kind)
			await _pause(0.42)
			continue
		if choice.item in [Items.POT, Items.CLIP]:
			var gift := _rules.gift_item(_match_id, _snapshot.turn_id, _snapshot.holder, choice.item,
				choice.gift_slot, choice.get("recipient", -1))
			if gift.is_empty():
				break
			await _announce_gift(gift)
			_think_npcs(&"item")
			await _play_wards()
			continue
		var result: Dictionary = _rules.use_item(_match_id, _snapshot.turn_id, _snapshot.holder,
			choice.item, choice.get("target", -1), choice.get("stolen", &""))
		if result.is_empty():
			break
		_snapshot = _rules.snapshot()
		_check_discard_target()
		if _selected_slot != NO_SLOT and _selected_version != _rules.slot_version(_selected_slot):
			_clear_selection()
			_view.note("这件道具已被抢用")
		_refresh_discard_controls()
		await _animate_item(result)
		if result.event.get("gift_ready", false):
			var clip_gift := Npc.choose_clip_gift(_rules, seat, _npc_traits[seat - 1], _npc_reading)
			if not clip_gift.is_empty():
				var gift := _rules.gift_item(_match_id, _snapshot.turn_id, _snapshot.holder,
					Items.CLIP, clip_gift.slot, clip_gift.target)
				if not gift.is_empty():
					await _announce_gift(gift)
					_think_npcs(&"item")
					await _play_wards()
		await _pause(0.14)
	_npc_action = false
	_stage.set_expression(seat, Stage.PortraitMood.CALM)
	_refresh_discard_controls()

func _resolve_turn(press_button: bool = true) -> void:
	await _play_wards()
	_clear_selection()
	_resolving = true
	_button_starting = true
	_action_time = NO_ACTION_TIME
	_refresh_discard_controls()
	_view.show_state(_snapshot, true, -1)
	if not press_button:
		_view.note("假死 · 自动交棒")
	_think_npcs(&"button_starting")
	await _stage.press_turn_button(_snapshot.holder, pace, _audio.play_cue.bind(&"select_hold_position", -5.0), _on_button_pressed)
	await _play_wards()
	var events: Array[Dictionary] = _rules.end_turn(_match_id, _snapshot.turn_id, _snapshot.holder)
	_reading = -1
	_npc_reading = -1
	var next_trigger: StringName = &"finished"
	for event in events:
		if event.kind == &"blast":
			_discard_blocked = true
			_close_discard(true, true)
			break
	for event in events:
		match event.kind:
			&"skipped":
				_view.note("%s 因假死跳过行动" % _view.seat_name(event.seat))
				await _pause(0.48)
			&"motion":
				if event.from == event.landing:
					_view.note(("炸弹留在%s面前" if event.path.is_empty() else "炸弹绕回%s面前") % _view.seat_name(event.from))
					_audio.play_cue(&"bomb_hold", -5.0)
				else:
					_view.note("炸弹传向%s" % _view.seat_name(event.landing))
					_audio.play_cue(&"bomb_pass", -5.0)
				await _stage.play_motion(event.from, event.path, _snapshot.direction, pace)
			&"safe":
				next_trigger = &"handoff"
				_view.note("水瓶阻止了本次爆炸，炸弹将继续传递。" if event.delayed
					else "%s安全接手" % _view.seat_name(event.seat))
				await _pause(0.65 if event.delayed else 0.22)
			&"blast":
				_think_npcs(&"blast")
				_show_blast(event)
				await _play_reactions(event)
				_stage.retire_bomb()
			&"asleep":
				_view.note("%s进入假死，下个回合免伤" % _view.seat_name(event.seat))
				await _pause(0.42)
			&"round":
				next_trigger = &"round"
				if event.recovery_due:
					_audio.play_cue(&"round_blocked" if event.healed.is_empty() else &"round_recovery", -3.0)
					await _pause(0.52)
				_stage.dock_for_round()
				var previous_mode: Config.Mode = _snapshot.mode
				_snapshot = _rules.snapshot()
				_refresh(false)
				if _snapshot.mode != previous_mode:
					_audio.play_mode(_snapshot.mode)
					await _present_mode_change(event)
				_show_round(event)
				await _present_round(event)
			&"finished":
				_clear_discard_progress()
				_snapshot = _rules.snapshot()
				_refresh(false)
				await _settle_challenge(event.outcome)
	_snapshot = _rules.snapshot()
	_resolving = false
	_discard_blocked = _snapshot.outcome != &""
	if _snapshot.health[Rules.PLAYER] <= 0:
		_clear_discard_progress()
	_think_npcs(next_trigger)
	_refresh()

func _on_button_pressed() -> void:
	_button_starting = false
	_refresh_discard_controls()

func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds * pace, false).timeout

func _settle_challenge(outcome: StringName) -> void:
	var previous := challenge.total
	var prize := challenge.settle(_match_id, outcome)
	if prize < 0:
		return
	_view.show_payout(prize, challenge.next_prize())
	if prize > 0 and pace >= 0.05:
		_audio.play_cue(&"select_double_damage", -7.0)
		var count := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		count.tween_method(_set_prize_total, previous, challenge.total, 0.68 * pace)
		await count.finished
	_set_prize_total(challenge.total)

func _set_prize_total(amount: int) -> void:
	_view.show_prize_total(amount)
	_stage.show_prize_total(amount)

func _present_round(event: Dictionary) -> void:
	var presentation_pace := pace
	var player_starts := _is_player_turn()
	var show_close_up := _watch_opponents or player_starts
	if show_close_up and presentation_pace >= 0.05:
		await _stage.focus_new_bomb(presentation_pace, event.seat)
	await _stage.reveal_bomb(event.bomb, presentation_pace)
	show_close_up = _watch_opponents or player_starts
	if lan_match:
		await _pause(0.9)
	elif show_close_up and _snapshot.health[Rules.PLAYER] > 0 and presentation_pace >= 0.05 and DisplayServer.get_name() != "headless":
		await _view.confirm_round(_snapshot)
	if (_watch_opponents or player_starts) and presentation_pace >= 0.05:
		await _stage.restore_camera(presentation_pace)
	await _stage.deliver_first_bomb(event.seat, presentation_pace)

func _refresh(show_bomb: bool = true) -> void:
	_view.show_state(_snapshot, _locked, _reading)
	_stage.show_state(_snapshot, _definitions, pace, show_bomb)
	_stage.show_wards(_snapshot.wards, _definitions[Items.WARD].icon)
	var slots: Array[Vector2i] = []
	if _can_press_turn_button():
		var inventory: Array = _snapshot.inventories[Rules.PLAYER]
		for index in range(inventory.size()):
			if _can_use(inventory[index]) or (inventory[index] in [Items.POT, Items.CLIP] and not _gift_options(inventory[index]).is_empty()):
				slots.append(Vector2i(Rules.PLAYER, index))
	elif _can_select_discard():
		for index in range(mini(Rules.SLOT_COUNT, _snapshot.inventories[Rules.PLAYER].size())):
			if _item_at(Vector2i(Rules.PLAYER, index)) != &"":
				slots.append(Vector2i(Rules.PLAYER, index))
	_stage.set_available_slots(slots)
	_refresh_discard_controls()

func _show_item_effect(result: Dictionary) -> void:
	var event: Dictionary = result.event
	if event.seat == Rules.PLAYER:
		if not lan_match or result.get("private_reading", -1) >= 0:
			_reading = result.get("private_reading", _reading)
	else:
		_npc_reading = result.get("private_reading", _npc_reading)
	_refresh()
	var item: StringName = event.get("stolen", event.item)
	var effect := ""
	match item:
		Items.REVERSE:
			effect = "传递方向改为" + ("顺时针" if _snapshot.direction > 0 else "逆时针")
		Items.WATER:
			effect = ("若下回合原定爆炸，将推迟一回合" if _snapshot.bomb == &"timed"
				else "下一回合的爆炸概率为 0%")
		Items.BOOST:
			effect = "下次移动多走 %d 步" % _snapshot.extra_steps
		Items.GLUE:
			effect = "本回合炸弹留在原位"
		Items.INSPECT:
			if event.seat != Rules.PLAYER:
				effect = "查看本回合爆炸概率"
		Items.DOUBLE:
			effect = "本回合伤害或回血量 +%d" % (_snapshot.blast_amount - 1)
		Items.DEFLECT:
			var labels := PackedStringArray()
			for seat in Items.blast_targets(_snapshot.health, _snapshot.landing, true):
				labels.append(_view.seat_name(seat))
			var recipients := "、".join(labels)
			effect = "按当前落点，爆炸会为%s回血" % recipients if _snapshot.healing else (
				"按当前落点，爆炸会命中%s" % recipients)
		Items.SLEEP:
			effect = "若存活，下个回合进入假死并免伤"
		Items.HEAL:
			effect = "本回合爆炸改为回血"
		Items.BLOCK:
			effect = "本回合若有人出局，存活者下一轮开场不回血"
		Items.CLIP:
			effect = "无法转交，筹码夹已摧毁" if event.get("destroyed", false) else "抢到筹码夹，可立即转交道具"
		Items.WARD:
			effect = "%s的护符已摧毁" % _view.seat_name(event.target)
	_view.note(effect)
	_stage.show_item_impact(item, _snapshot, pace)
	if not lan_match:
		_think_npcs(&"item")

func _show_blast(event: Dictionary) -> void:
	var cue: StringName
	if event.healing:
		cue = &"blast_heal_double" if event.blast_amount > 1 else &"blast_heal"
	else:
		cue = &"blast_double" if event.blast_amount > 1 else &"blast_normal"
	_audio.play_cue(cue)
	var changes: PackedStringArray = []
	var tint := Color("#78e0ac") if event.healing else Color("#ff766b")
	for target in event.affected:
		var label: String = _view.seat_name(target.seat)
		if target.immune:
			changes.append("%s因假死免受伤害" % label)
		else:
			if target.delta > 0:
				changes.append("%s恢复 %d 点生命" % [label, target.delta])
				_stage.set_expression(target.seat, Stage.PortraitMood.HEALED)
			elif target.delta < 0:
				changes.append("%s扣除 %d 点生命" % [label, -target.delta])
				_stage.set_expression(target.seat, Stage.PortraitMood.HURT)
				if target.eliminated:
					changes.append("%s出局" % label)
			elif target.get("warded", false):
				changes.append("%s的护符挡住了伤害" % label)
			else:
				changes.append("%s的生命已满" % label)
			_stage.flash(target.seat, target.health, tint)
	_stage.play_blast(event.healing, event.blast_amount > 1, pace)
	_view.note("%s · %s" % ["治疗爆炸" if event.healing else "爆炸", "，".join(changes)])

func _play_reactions(event: Dictionary) -> void:
	if event.healing:
		await _pause(0.68)
		for target in event.affected:
			_stage.set_expression(target.seat, Stage.PortraitMood.CALM)
		return
	var hits: Array[StringName] = []
	var deaths: Array[StringName] = []
	for target in event.affected:
		if target.delta >= 0:
			continue
		var player: bool = target.seat == Rules.PLAYER
		var hit: StringName = &"hurt_player" if player else &"hurt_npc"
		if not hits.has(hit):
			hits.append(hit)
		if target.eliminated:
			var cue: StringName = &"death_player" if player else &"death_npc"
			if not deaths.has(cue):
				deaths.append(cue)
	await _pause(0.15)
	for cue in hits:
		_audio.play_cue(cue, -5.0)
	await _pause(0.17)
	for cue in deaths:
		_audio.play_cue(cue, -5.0)
	var opponent_eliminated := false
	for target in event.affected:
		if target.eliminated and target.seat != Rules.PLAYER:
			_stage.leave_shadow(target.seat, pace)
			opponent_eliminated = true
		elif target.delta < 0:
			_stage.set_expression(target.seat, Stage.PortraitMood.ANGRY)
	if opponent_eliminated and not challenge.shadow_witnessed:
		challenge.shadow_witnessed = true
		_view.note("椅子上只剩一道影子。")
	await _pause(0.40)

func _present_mode_change(event: Dictionary) -> void:
	if _mode_picker != null:
		return
	var title := "转入双人残局"
	var detail := "场上只剩两人，启用 1v1 道具池。"
	if _snapshot.mode == Config.Mode.LANDLORD:
		title = "转入斗地主"
		detail = "新地主是%s%s。" % [_stage.seat_display_name(_snapshot.landlord, _snapshot.get("names", [])), "，获得黑色药水" if _snapshot.landlord_potion else ""]
		detail += "\n地主当前生命翻倍，上限 %d。" % _snapshot.health_limits[_snapshot.landlord]
		detail += "黑色药水取消本次回血。" if event.recovery_blocked else "平民恢复 1 点生命。"
	_view.show_mode_banner(title, detail)
	if lan_match:
		var sequence := _lan.revision
		var confirm := _lan.confirm_mode_notice.bind(sequence)
		_view.mode_confirmed.connect(confirm)
		while _lan.active and _lan.mode_notice_revision == sequence:
			_lan.start_mode_notice_clock(sequence)
			var seconds := ceili(maxi(0, _lan.mode_notice_deadline - Time.get_ticks_msec()) / 1000.0) if _lan.mode_notice_deadline > 0 else -1
			_view.notice_progress(_lan.notice_confirmed, _lan.notice_count, _lan.notice_total, seconds)
			await get_tree().process_frame
		_view.mode_confirmed.disconnect(confirm)
	else:
		await _view.mode_confirmed
	_view.hide_mode_banner()

func _show_round(event: Dictionary) -> void:
	_audio.play_mode(_snapshot.mode)
	_audio.play_cue(&"round_timed" if event.bomb == &"timed" else &"round_chance", -5.0)
	var line: String = "第 %d 轮 · %s 持弹" % [event.round, _view.seat_name(event.seat)]
	if event.get("promoted", -1) >= 0:
		var promoted: String = _view.seat_name(event.promoted) if lan_match else Config.seat_label(Config.Mode.TEAM, event.promoted)
		line += " · %s成为地主%s" % [promoted, "，获得黑色药水" if _snapshot.landlord_potion else ""]
	for seat: int in event.healed:
		line += " · %s恢复 %d 点生命" % [_view.seat_name(seat), event.restored[seat]]
	if event.recovery_blocked:
		line += "   ·   黑色药水阻止本轮恢复"
	elif event.recovery_due and event.healed.is_empty():
		line += "   ·   存活席位生命已满"
	_view.note(line)
