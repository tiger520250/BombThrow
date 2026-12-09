extends SceneTree
# Run with Godot --headless --path bomb-throw --script res://tests/rules/test_match_rules.gd.

const Rules = preload("res://scripts/rules/match_rules.gd")
const Config = preload("res://scripts/data/match_config.gd")
const Challenge = preload("res://scripts/data/challenge_session.gd")
const Items = preload("res://scripts/rules/item_rules.gd")
const Npc = preload("res://scripts/npc/npc_policy.gd")
const Match = preload("res://scripts/match/match_controller.gd")
const LandlordSelection = preload("res://scripts/rules/landlord_selection.gd")
const Discard = preload("res://scripts/ui/discard_minigame.gd")

var _failures: int = 0
var _checks: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--capture-window":
			root.mode = Window.MODE_WINDOWED
			root.size = Vector2i(1024, 768)
		elif arg == "--capture-wide":
			root.mode = Window.MODE_WINDOWED
			root.size = Vector2i(1280, 720)
	_test_timed_round()
	_test_round_boundaries()
	_test_item_combo()
	_test_deal()
	_test_probability()
	_test_water()
	_test_blast_effects()
	_test_stamp_stacking()
	_test_sleep_and_theft()
	_test_sleep_expires_for_every_seat()
	_test_stolen_clip_use()
	_test_discard_rules()
	_test_discard_routes()
	_test_modes()
	_test_landlord_water()
	_test_solo_duel_round_starter()
	_test_custom_rule_pools()
	_test_balance_actions()
	_test_npc_strategy()
	_test_npc_transfer_forecast()
	_test_npc_forecast_uses_own_traits()
	_test_challenge_session()
	await _test_main_scene()
	await _test_spectator_controls()
	await _test_fixed_opponent_camera()
	await _test_mode_menu()
	await _test_unlimited_turns()
	await _test_pause_menu()
	print("BombThrow: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)

func _test_unlimited_turns() -> void:
	var menu_scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	current_scene = menu
	menu._mode_buttons[Config.Mode.DUEL].pressed.emit()
	menu._settings_button.pressed.emit()
	var panel = menu._rule_panel
	_check(panel.turn_time.selected == 0 and panel.turn_time.get_item_text(1) == "不限时",
		"table rules default to timed turns and offer unlimited time")
	panel.turn_time.select(1)
	panel.turn_time.item_selected.emit(1)
	panel.draft.bomb_selection = Config.BombSelection.TIMED
	panel.applied.emit(panel.draft)
	menu._start_button.pressed.emit()
	var table := current_scene as Match
	table.pace = 0.005
	while table._locked:
		if table._view._intro.visible:
			if table._view._choices.visible:
				table._view._choices.get_child(0).pressed.emit()
			else:
				table._view._confirm.pressed.emit()
		await process_frame
	var turn: int = table._snapshot.turn_id
	table._process(60.0)
	_check(table.config.unlimited_turn_time and table._snapshot.turn_id == turn
		and table._stage._counter_time.text == "你 · 不限时" and table._can_press_turn_button(),
		"an unlimited turn stays open after the regular timeout")
	table._rules._write_slot(0, 0, Items.GLUE)
	table._rules._write_slot(0, 1, Items.INSPECT)
	table._snapshot = table._rules.snapshot()
	table._refresh()
	_click_table(table, Vector2i(0, 0))
	_click_table(table, Vector2i(0, 0))
	table._process(60.0)
	_check(table._snapshot.glued and table._snapshot.turn_id == turn
		and table._stage._counter_time.text == "你 · 不限时", "using an item keeps the turn unlimited")
	_click_table(table, Vector2i(0, 1))
	table._view._discard.pressed.emit()
	_check(table._cabinet.visible and table._cabinet._clock.text == "轮到你了 · 不限时"
		and table._cabinet._cancel.text == "返回行动", "the discard cabinet shows the unlimited player turn")
	table._cancel_discard()
	_press_turn_button(table)
	while table._locked:
		await process_frame
	_check(table._snapshot.turn_id == turn + 1 and table._can_press_turn_button(),
		"manual handoff resolves once and a new unlimited turn opens")
	table.queue_free()
	await process_frame

func _test_pause_menu() -> void:
	var settings_menu = root.get_node("PauseMenu")
	var old_path: String = settings_menu._settings_path
	var old_volumes: Array[int] = settings_menu._volumes.duplicate()
	var old_speed: int = settings_menu._speed_index
	var test_path := "user://pause-test-%d.cfg" % OS.get_process_id()
	settings_menu._settings_path = test_path
	var menu_scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	current_scene = menu
	menu._mode_buttons[Config.Mode.DUEL].pressed.emit()
	_press_escape()
	_check(paused and settings_menu._overlay.visible and settings_menu._title.text == "设置",
		"escape opens settings over mode configuration")
	_check(settings_menu._quit_button.get_index() < settings_menu._home_button.get_index()
		and settings_menu._continue_button.get_node(settings_menu._continue_button.focus_next) == settings_menu._quit_button,
		"exit appears before return to menu in both layout and keyboard order")
	for slider: HSlider in settings_menu._volume_sliders:
		_check(slider.min_value == 0 and slider.max_value == 150, "volume supports the full 0–150% range")
	settings_menu._volume_sliders[0].value = 70
	settings_menu._volume_sliders[1].value = 150
	settings_menu._volume_sliders[2].value = 0
	settings_menu._speed_buttons[3].pressed.emit()
	var master := AudioServer.get_bus_index(&"Master")
	var music := AudioServer.get_bus_index(&"Music")
	var effects := AudioServer.get_bus_index(&"SFX")
	_check(is_equal_approx(settings_menu._bus_defaults[0], linear_to_db(1.3))
		and is_equal_approx(AudioServer.get_bus_volume_db(master),
		settings_menu._bus_defaults[0] + linear_to_db(0.7))
		and is_equal_approx(AudioServer.get_bus_volume_db(music),
		settings_menu._bus_defaults[1] + linear_to_db(1.5))
		and AudioServer.is_bus_mute(effects), "volume sliders change the three audio buses")
	_check(is_equal_approx(Engine.time_scale, 1.0), "changing speed leaves menu animation at normal pace")
	_press_escape()
	_check(not paused and not settings_menu._overlay.visible and menu._start_button.has_focus(),
		"escape resumes and restores the focused control")
	var settings := ConfigFile.new()
	_check(settings.load(test_path) == OK and settings.get_value("audio", "Music", -1) == 150
		and settings.get_value("gameplay", "speed_index", -1) == 3, "settings are saved on resuming")
	settings_menu._load_settings()
	_check(settings_menu._volumes[1] == 150, "volume settings above 100% survive loading")
	menu._start_button.pressed.emit()
	var match_scene := current_scene as Match
	_check(match_scene != null and is_equal_approx(Engine.time_scale, 2.0), "match uses the selected speed")
	var deadline := Time.get_ticks_msec() + 10000
	while match_scene._locked and Time.get_ticks_msec() < deadline:
		var hud := match_scene._view
		if hud._intro.visible:
			if hud._choices.visible:
				hud._choices.get_child(0).pressed.emit()
			else:
				hud._confirm.pressed.emit()
		await process_frame
	_check(not match_scene._locked, "match reaches the player turn")
	_check(match_scene._stage._counter_time.text.begins_with("你 · ")
		and match_scene._action_time > 0.0, "R39 the normal player turn starts the table clock")
	_press_escape()
	var remaining := match_scene._action_time
	await create_timer(0.12, true, false, true).timeout
	_check(is_equal_approx(remaining, match_scene._action_time), "R39 Esc also stops the active turn clock")
	_press_escape()
	_press_turn_button(match_scene)
	_press_escape()
	var wheel_angle := match_scene._stage._wheel.rotation.y
	var ticks: int = match_scene._snapshot.ticks
	var timer_observed: Array[bool] = [false]
	var wait_for_game := create_timer(0.05, false)
	wait_for_game.timeout.connect(func() -> void: timer_observed[0] = true)
	await create_timer(0.25, true, false, true).timeout
	_check(paused and settings_menu._title.text == "游戏暂停" and match_scene._locked
		and match_scene._snapshot.ticks == ticks
		and is_equal_approx(match_scene._stage._wheel.rotation.y, wheel_angle) and not timer_observed[0],
		"escape freezes the table tween and gameplay timers during settlement")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--pause-capture="):
				root.get_texture().get_image().save_png(arg.trim_prefix("--pause-capture="))
	settings_menu._speed_buttons[0].pressed.emit()
	_check(is_equal_approx(Engine.time_scale, 0.5), "a paused match takes the new speed immediately")
	settings_menu._continue_button.pressed.emit()
	await wait_for_game.timeout
	_check(not paused and timer_observed[0], "continue resumes the frozen gameplay timer")
	_press_escape()
	var challenge: Challenge = match_scene.challenge
	settings_menu._home_button.pressed.emit()
	await scene_changed
	_check(not paused and not settings_menu._overlay.visible and current_scene.challenge == challenge
		and current_scene.challenge.total == 0 and is_equal_approx(Engine.time_scale, 1.0),
		"return home interrupts the match and carries the challenge without crediting an unfinished round")
	settings_menu._settings_path = old_path
	settings_menu._volumes.assign(old_volumes)
	for index in old_volumes.size():
		settings_menu._apply_volume(index)
	settings_menu._speed_index = old_speed
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

func _press_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)

func _test_challenge_session() -> void:
	var challenge := Challenge.new()
	var first := challenge.begin_match()
	_check(challenge.total == 0 and challenge.next_prize() == 400, "a new challenge starts with the opening prize")
	_check(challenge.settle(first, &"") == -1 and challenge.total == 0, "an unfinished match does not pay")
	_check(challenge.settle(first, &"won") == 400 and challenge.settle(first, &"won") == -1,
		"a win pays once even if settlement is dispatched again")
	var second := challenge.begin_match()
	_check(challenge.settle(first, &"won") == -1, "an earlier match cannot pay again")
	_check(challenge.settle(second, &"lost") == 0 and challenge.total == 400 and challenge.next_prize() == 500,
		"a loss preserves the accumulated prize and the next stake")
	_check(challenge.settle(challenge.begin_match(), &"draw") == 0 and challenge.total == 400,
		"a draw preserves past winnings")
	_check(challenge.settle(challenge.begin_match(), &"won") == 500
		and challenge.total == 900 and challenge.next_prize() == 600, "the next win raises both total and stake")

func _test_timed_round() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.timed_only = true
	config.item_pool.clear()
	rules.start(config, 1, 27)
	var initial: Dictionary = rules.snapshot()
	_check(initial.health == [4, 4, 4, 4] and initial.holder == 0 and initial.bomb == &"timed", "R06 initial state")
	var round_seen: int = 1
	var starter: int = 0
	for turn in range(120):
		var view: Dictionary = rules.snapshot()
		var events: Array[Dictionary] = rules.end_turn(1, view.turn_id, view.holder)
		_check(events[0].kind == &"motion" and events[0].landing == view.landing, "R01 preview matches motion")
		if events[1].kind == &"safe":
			_check(rules.snapshot().holder == view.landing, "R01 safe seat takes over")
			continue
		var hit: Dictionary = events[1].affected[0]
		_check(hit.seat == view.landing and hit.health == view.health[view.landing] - 1, "R01 only landing takes damage")
		_check(view.ticks + 1 >= view.living and view.ticks + 1 <= view.living * 2, "R06 legal fuse length")
		if events[2].kind == &"finished":
			_check(rules.end_turn(1, rules.snapshot().turn_id, view.landing).is_empty(), "R05 finished match rejects commands")
			_check(round_seen > 1, "R02 through R04 completed multiple rounds")
			return
		var new_view: Dictionary = rules.snapshot()
		for offset in range(1, 5):
			var seat: int = (starter + offset) % 4
			if new_view.health[seat] > 0:
				starter = seat
				break
		_check(events[2].seat == starter, "R02 rotates from the previous round starter")
		for seat in range(4):
			var old_health: int = hit.health if seat == view.landing else view.health[seat]
			var before_recovery := mini(8, 2 * old_health) if seat == events[2].promoted else old_health
			_check(new_view.health[seat] == before_recovery + events[2].restored[seat]
				and new_view.health[seat] <= new_view.health_limits[seat]
				and (events[1].eliminated or new_view.health[seat] == old_health), "R03/R04 healing depends on elimination")
		_check(new_view.round == view.round + 1 and new_view.direction == 1, "R02 new round resets direction")
		round_seen += 1
	_check(false, "R05 match must conclude")

func _test_round_boundaries() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.timed_only = true
	config.item_pool.clear()
	rules.start(config, 1, 27)
	rules._state.starter = 1
	rules._state.holder = 1
	rules._state.health.assign([2, 3, 1, 1])
	rules._bomb._fuse = 1
	var events: Array[Dictionary] = rules.end_turn(1, 0, 1)
	var view: Dictionary = rules.snapshot()
	_check(events[1].seat == 2 and events[1].eliminated, "R03 eliminates the landing seat")
	_check(view.holder == 3 and view.health == [4, 4, 0, 2] and view.landlord == 0
		and view.health_limits == [8, 6, 6, 6] and events[2].restored == [0, 1, 0, 1],
		"R02/R03 promotion doubles the new landlord, heals civilians once and rotates the starter")
	rules._state.holder = 3
	rules._state.health[0] = 7
	rules._state.healing = true
	rules._state.blast_amount = 2
	rules._bomb._fuse = 1
	rules.end_turn(1, view.turn_id, 3)
	_check(rules.snapshot().health[0] == 8, "R26 healing uses the promoted landlord's cap")
	rules.start(config, 1, 27)
	rules._state.health.assign([2, 1, 6, 5])
	rules._state.recovery_blocked = true
	events = rules.forfeit(1)
	view = rules.snapshot()
	_check(view.health == [2, 0, 6, 8] and view.health_limits == [6, 6, 6, 8]
		and events.back().healed.is_empty(), "promotion after a forfeit caps doubled health even when recovery is blocked")
	for living in range(2, 5):
		var lengths: Dictionary = {}
		for seed in range(120):
			rules.start(config, 1, seed)
			for seat in range(living, 4):
				rules._state.health[seat] = 0
			rules._start_round(false)
			lengths[rules._bomb._fuse] = true
		_check(lengths.has(living) and lengths.has(living * 2)
			and lengths.size() == living + 1, "R06 fuse inclusive range for %d seats" % living)

func _test_item_combo() -> void:
	var rules := Rules.new()
	var config := Config.new()
	for order in [[Items.BOOST, Items.GLUE], [Items.GLUE, Items.BOOST]]:
		rules.start(config, 2, 9)
		rules._state.inventories[0] = [Items.INSPECT, Items.REVERSE, Items.REVERSE, Items.BOOST, Items.GLUE]
		var reading: Dictionary = rules.use_item(2, 0, 0, Items.INSPECT)
		_check(reading.private_reading == 0 and not reading.event.has("private_reading"), "R30 timed private reading")
		_check(not rules.snapshot().has("private_reading") and not rules.snapshot().has("fuse"), "R12 public view excludes private reading")
		rules.use_item(2, 0, 0, Items.REVERSE)
		rules.use_item(2, 0, 0, Items.REVERSE)
		_check(rules.snapshot().direction == 1, "R10 two reversals cancel")
		for item in order:
			rules.use_item(2, 0, 0, item)
		var motion: Array[Dictionary] = rules.end_turn(2, 0, 0)
		_check(motion[0].path.is_empty() and rules.snapshot().extra_steps == 1, "R13 glue wins and preserves boost")
		_check(rules.end_turn(2, 0, 0).is_empty() and rules.use_item(1, 1, 0, Items.BOOST).is_empty(), "R10 stale commands rejected")
		motion = rules.end_turn(2, 1, 0)
		_check(motion[0].path == [1, 2] and rules.snapshot().extra_steps == 0, "R13 boost spent on real movement")
	rules.start(config, 2, 9)
	rules._state.health.assign([1, 0, 1, 0])
	rules._state.extra_steps = 1
	var looped: Array[Dictionary] = rules.end_turn(2, 0, 0)
	_check(looped[0].path == [2, 0] and rules.snapshot().extra_steps == 0 and rules.snapshot().ticks == 1, "R08/R09 skips seats and consumes boost on a loop")
	rules.start(config, 2, 9)
	rules._state.inventories[0] = [Items.BOOST, Items.BOOST]
	rules.use_item(2, 0, 0, Items.BOOST)
	rules.use_item(2, 0, 0, Items.BOOST)
	var boosted: Array[Dictionary] = rules.end_turn(2, 0, 0)
	_check(boosted[0].path == [1, 2, 3] and rules.snapshot().extra_steps == 0, "R09 two boosts add two steps")
	rules.start(config, 2, 9)
	rules._state.inventories[0] = [Items.GLUE, Items.BOOST]
	rules.use_item(2, 0, 0, Items.BOOST)
	rules.use_item(2, 0, 0, Items.GLUE)
	rules._bomb._fuse = 1
	var blast: Array[Dictionary] = rules.end_turn(2, 0, 0)
	_check(blast[1].seat == 0 and rules.snapshot().extra_steps == 0, "R13 blast clears remaining boost")

func _test_deal() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.minimum_deal = 5
	config.maximum_deal = 5
	config.item_pool.assign([Items.BOOST])
	rules.start(config, 3, 12)
	rules._state.inventories[0] = []
	rules._state.inventories[1] = [Items.INSPECT, Items.BOOST, Items.BOOST, Items.BOOST, Items.BOOST, Items.BOOST, Items.BOOST]
	rules._state.inventories[2] = [Items.BOOST, Items.BOOST, Items.BOOST, Items.BOOST, Items.BOOST, Items.BOOST, Items.BOOST, Items.BOOST]
	var event: Dictionary = rules._start_round(false)
	var view: Dictionary = rules.snapshot()
	_check(event.dealt == [5, 1, 0, 3], "R11 shared allowance clamped per inventory")
	_check(view.inventories[1][0] == Items.INSPECT and view.inventories[1].size() == 8, "R11 keeps old items")
	var pool: Array[StringName] = [Items.WATER, Items.GLUE]
	for copies in [1, 2, 3, 4]:
		var inventory: Array = []
		inventory.resize(copies)
		inventory.fill(Items.WATER)
		var water_draws := 0
		var draws := 10000
		rules._deal_rng.seed = 812
		for draw in draws:
			water_draws += int(rules._draw_item(pool, inventory) == Items.WATER)
		var weight := pow(0.5, copies - 1)
		_check(absf(float(water_draws) / draws - weight / (1.0 + weight)) < 0.02,
			"each additional held copy halves the next draw weight")

func _test_probability() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.bomb_selection = Config.BombSelection.CHANCE
	rules.start(config, 4, 12)
	var bomb := rules._bomb
	rules._state.inventories[0] = [Items.INSPECT, Items.INSPECT]
	for slot in 2:
		var reading := rules.use_item(4, 0, 0, Items.INSPECT, -1, &"", slot)
		_check(reading.get("private_reading") == 30 and not reading.event.has("private_reading"),
			"R07 repeated inspection reads the locked 30 percent privately")
	var rng := RandomNumberGenerator.new()
	var endpoints: Dictionary = {}
	var draws: Dictionary = {}
	for seed in range(1000):
		rng.seed = seed
		var value := rng.randi_range(0, 99)
		if value in [29, 30]:
			endpoints[value] = seed
		bomb.start(&"chance", 4, rng)
		bomb.protected = true
		_check(not bomb.resolve(rng) and bomb.inspect() >= 50 and bomb.inspect() <= 100,
			"protected turns still draw the next probability")
		draws[bomb.inspect()] = true
	_check(draws.size() == 51, "R07 every later integer probability is reachable")
	bomb.start(&"chance", 4, rng)
	rng.seed = endpoints[29]
	_check(bomb.resolve(rng), "R07 roll 29 explodes")
	bomb.start(&"chance", 4, rng)
	rng.seed = endpoints[30]
	_check(not bomb.resolve(rng), "R07 roll 30 survives")

func _test_water() -> void:
	var rules := Rules.new()
	rules.start(Config.new(), 5, 7)
	rules._state.inventories[0] = [Items.WATER, Items.WATER]
	rules._state.inventories[1] = [Items.INSPECT]
	rules._bomb._fuse = 2
	_check(not rules.use_item(5, 0, 0, Items.WATER).is_empty(), "R16 timed bomb accepts water")
	_check(rules.use_item(5, 0, 0, Items.WATER).is_empty(), "R16 timed water can only be used once per turn")
	_check(not rules.snapshot().protected and rules.snapshot().water_next, "R16 water starts next turn")
	rules.end_turn(5, 0, 0)
	var timed_reading := rules.use_item(5, 1, 1, Items.INSPECT)
	_check(timed_reading.private_reading == 0 and not rules.snapshot().has("fuse"),
		"R30 protected timed reading is private")
	var delayed := rules.end_turn(5, 1, 1)
	_check(delayed[1].kind == &"safe" and delayed[1].delayed and rules.snapshot().fuse_delay == 1,
		"R16 timed water postpones a due explosion by one turn")
	_check(rules.end_turn(5, 2, 2)[1].kind == &"blast", "R16 delayed timed bomb explodes on the next turn")
	rules.start(Config.new(), 5, 7)
	rules._state.inventories[0] = [Items.GLOVE]
	rules._state.inventories[1] = [Items.WATER]
	rules._bomb._fuse = 3
	_check(not rules.use_item(5, 0, 0, Items.GLOVE, 1, Items.WATER).is_empty(), "R16 glove can steal timed water")
	rules.end_turn(5, 0, 0)
	var early := rules.end_turn(5, 1, 1)
	_check(not early[1].delayed and not rules.snapshot().protected
		and rules.end_turn(5, 2, 2)[1].kind == &"blast", "R16 early timed protection expires without a delay")
	rules.start(Config.new(), 5, 7)
	rules._state.inventories[0] = [Items.WATER]
	rules._bomb._fuse = 1
	rules.use_item(5, 0, 0, Items.WATER)
	_check(rules.end_turn(5, 0, 0)[1].kind == &"blast" and not rules.snapshot().protected
		and not rules.snapshot().water_next, "R16 current timed explosion clears scheduled water")
	rules.start(Config.new(), 5, 7)
	rules._start_round(false)
	rules._state.inventories[1] = [Items.WATER, Items.WATER]
	rules._state.inventories[2] = [Items.INSPECT]
	rules._bomb._probability = 0
	rules.use_item(5, 0, 1, Items.WATER)
	_check(rules.use_item(5, 0, 1, Items.WATER).is_empty(), "R16 water cannot stack on one check")
	rules.end_turn(5, 0, 1)
	rules._bomb._probability = 100
	var reading: Dictionary = rules.use_item(5, 1, 2, Items.INSPECT)
	_check(reading.get("private_reading") == 0, "R16 magnifier sees protection")
	var safe: Array[Dictionary] = rules.end_turn(5, 1, 2)
	_check(safe[1].kind == &"safe" and rules.snapshot().ticks == 2, "R16 protection advances fuse without exploding")
	var blast: Array[Dictionary] = rules.end_turn(5, 2, 3)
	_check(blast[1].kind == &"blast", "R16 protection expires after one check")
	rules.start(Config.new(), 5, 7)
	rules._start_round(false)
	rules._state.inventories[1] = [Items.WATER]
	rules.use_item(5, 0, 1, Items.WATER)
	rules._bomb._probability = 100
	rules.end_turn(5, 0, 1)
	_check(not rules.snapshot().protected and not rules.snapshot().water_next, "R16 current explosion clears scheduled water")

func _test_blast_effects() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.mode = Config.Mode.LANDLORD
	rules.start(config, 6, 7, 1)
	rules._state.health.assign([2, 1, 2])
	rules._state.holder = 0
	rules._state.inventories[0] = [Items.DOUBLE, Items.DEFLECT]
	for item in rules.snapshot().inventories[0]:
		rules.use_item(6, 0, 0, item)
	rules._bomb._fuse = 1
	var events: Array[Dictionary] = rules.end_turn(6, 0, 0)
	_check(events[1].blast_amount == 2 and events[1].affected.size() == 2 and events[1].affected[0].delta == -2
		and events[1].affected[1].delta == -2, "R17 deflection applies doubled damage to both neighbors")
	_check(rules.snapshot().outcome == &"lost" and rules.snapshot().health == [0, 1, 0],
		"R17 resolve both targets before deciding outcome")
	config.mode = Config.Mode.LANDLORD
	rules.start(config, 6, 7, 0)
	rules._state.health.assign([2, 1, 1])
	rules.use_item(6, 0, 0, Items.BLOCK, -1, &"", 8)
	rules._bomb._fuse = 1
	events = rules.end_turn(6, 0, 0)
	_check(events[2].recovery_due and events[2].recovery_blocked and events[2].healed.is_empty()
		and rules.snapshot().health == [2, 0, 1], "R18 potion blocks only next opening recovery")
	config.mode = Config.Mode.DUEL
	rules.start(config, 6, 7)
	rules._state.health.assign([5, 1])
	rules._state.deflected = true
	rules._state.inventories[0] = [Items.HEAL, Items.DOUBLE]
	for item in rules.snapshot().inventories[0]:
		rules.use_item(6, 0, 0, item)
	rules._bomb._fuse = 1
	events = rules.end_turn(6, 0, 0)
	_check(events[1].healing and events[1].blast_amount == 2 and events[1].affected.size() == 1
		and events[1].affected[0].seat == 0 and events[1].affected[0].delta == 1,
		"R17 healing caps HP and deduplicates neighbors at two seats")
	_check(rules.snapshot().round == 2 and not rules.snapshot().healing, "R17 healing blast still ends the round")

func _test_stamp_stacking() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.mode = Config.Mode.DUEL
	config.maximum_hp = 12
	rules.start(config, 16, 7)
	rules._state.health.assign([12, 12])
	rules._state.inventories[0] = [Items.DOUBLE, Items.DOUBLE, Items.DOUBLE]
	for multiplier in [2, 3, 4]:
		_check(not rules.use_item(16, 0, 0, Items.DOUBLE).is_empty()
			and rules.snapshot().blast_amount == multiplier, "stamp increases blast amount to %d" % multiplier)
	rules._bomb._fuse = 1
	var events := rules.end_turn(16, 0, 0)
	_check(events[1].blast_amount == 4 and events[1].affected[0].delta == -4,
		"three stamps apply four damage")
	_check(rules.snapshot().blast_amount == 1, "stamp multiplier clears after an explosion")
	rules.start(config, 17, 7)
	rules._state.health.assign([12, 3])
	rules._state.inventories[0] = [Items.DOUBLE, Items.DOUBLE, Items.HEAL]
	for item in [Items.DOUBLE, Items.HEAL, Items.DOUBLE]:
		rules.use_item(17, 0, 0, item)
	rules._bomb._fuse = 1
	events = rules.end_turn(17, 0, 0)
	_check(events[1].healing and events[1].affected[0].delta == 3, "two stamps apply three healing")
	rules.start(config, 18, 7)
	rules._state.inventories[0] = [Items.DOUBLE, Items.DOUBLE]
	rules.use_item(18, 0, 0, Items.DOUBLE)
	rules.use_item(18, 0, 0, Items.DOUBLE)
	rules._bomb._fuse = 9
	rules.end_turn(18, 0, 0)
	_check(rules.snapshot().blast_amount == 1, "stamp multiplier clears after a safe handoff")

func _test_sleep_and_theft() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.mode = Config.Mode.DUEL
	rules.start(config, 7, 7)
	rules._state.inventories[0] = [Items.GLOVE, Items.GLOVE, Items.SLEEP, Items.SLEEP, Items.GLUE]
	rules._state.inventories[1] = [Items.GLOVE, Items.INSPECT, Items.HEAL]
	_check(rules.use_item(7, 0, 0, Items.GLOVE, 1, Items.GLOVE).is_empty(),
		"R19 gloves cannot take another glove")
	_check(rules.use_item(7, 0, 0, Items.GLOVE, 1, Items.REVERSE).is_empty()
		and rules.snapshot().inventories[0].count(Items.GLOVE) == 2, "R19 invalid targets leave both inventories unchanged")
	var result: Dictionary = rules.use_item(7, 0, 0, Items.GLOVE, 1, Items.INSPECT)
	_check(result.has("private_reading") and not result.event.has("private_reading")
		and not rules.snapshot().inventories[1].has(Items.INSPECT), "R19 stolen magnifier is used privately")
	rules.use_item(7, 0, 0, Items.GLOVE, 1, Items.HEAL)
	_check(rules.snapshot().healing and rules.snapshot().inventories[1] == [Items.GLOVE, &"", &""],
		"R19 stolen effects are applied to the thief immediately")
	rules.use_item(7, 0, 0, Items.SLEEP)
	_check(rules.use_item(7, 0, 0, Items.SLEEP).is_empty()
		and rules.snapshot().inventories[0].count(Items.SLEEP) == 1, "R20 sleep does not stack")
	rules.use_item(7, 0, 0, Items.GLUE)
	rules._bomb._fuse = 2
	rules.end_turn(7, 0, 0)
	_check(rules.snapshot().asleep[0] == 1 and rules.snapshot().legal_items.is_empty(),
		"R20 sleep prevents action when the user still holds the bomb")
	var events: Array[Dictionary] = rules.end_turn(7, 1, 0)
	_check(events[0].kind == &"skipped" and events[1].landing == 1 and events[2].affected[0].delta == -1,
		"R20 sleeping holder auto-passes and the awake target takes damage")
	_check(rules.snapshot().asleep == [0, 0], "R20 sleep expires after the automatic handoff")

func _test_sleep_expires_for_every_seat() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.mode = Config.Mode.DUEL
	config.bomb_selection = Config.BombSelection.TIMED
	for fuse in [3, 1]:
		rules.start(config, 8, 7)
		rules._state.inventories[0] = [Items.SLEEP, Items.WARD]
		rules._state.inventories[1] = [Items.GLUE]
		rules._bomb._fuse = fuse
		_check(not rules.use_item(8, 0, 0, Items.SLEEP).is_empty()
			and rules.snapshot().asleep == [0, 0], "R20 using sleep schedules immunity for the next turn")
		var opening := rules.end_turn(8, 0, 0)
		if fuse == 3:
			_check(rules.snapshot().asleep == [1, 0] and rules.snapshot().holder == 1,
				"R20 a safe handoff gives the next turn immunity")
			_check(not rules.can_place_ward(0) and rules.discard_status(8, Vector2i(0, 1), Items.WARD, 0) == &"closed",
				"R20 a sleeping non-holder cannot place a ward or discard")
			_check(not rules.use_item(8, 1, 1, Items.GLUE).is_empty(), "opponent glues the bomb in place")
			rules.end_turn(8, 1, 1)
			_check(rules.snapshot().holder == 1 and rules.snapshot().asleep == [0, 0]
				and rules.can_place_ward(0), "R20 sleep expires on a turn where the user never holds the bomb")
			var events := rules.end_turn(8, 2, 1)
			_check(not events[1].affected[0].immune and events[1].affected[0].delta == -1,
				"R20 the former sleeper takes damage on the third turn")
		else:
			_check(opening.back().kind == &"round" and opening.size() == 3
				and rules.snapshot().asleep == [0, 0] and rules.snapshot().holder == 1,
				"R20 replacing the bomb clears sleep without announcing a sleep activation")
			_check(not rules.place_ward(8, 1, 0).is_empty(), "R20 the former sleeper can place a ward on the new bomb's first turn")
			rules._bomb._fuse = 1
			var events := rules.end_turn(8, 1, 1)
			_check(events[1].affected[0].warded and not events[1].affected[0].immune
				and events[1].affected[0].delta == 0, "R20 the ward blocks damage on the first new turn")
	rules.start(config, 8, 7)
	rules._state.inventories[0] = [Items.SLEEP]
	rules._bomb._fuse = 2
	rules.use_item(8, 0, 0, Items.SLEEP)
	rules.end_turn(8, 0, 0)
	var protected_turn := rules.end_turn(8, 1, 1)
	_check(protected_turn[1].affected[0].immune and rules.snapshot().asleep == [0, 0],
		"R20 sleep covers the blast on the next turn of the same bomb and clears on replacement")

func _test_stolen_clip_use() -> void:
	var config := Config.new()
	config.mode = Config.Mode.TEAM
	var rules := Rules.new()
	rules.start(config, 7, 7)
	rules._state.inventories[0] = [Items.GLOVE, Items.DOUBLE]
	rules._state.inventories[1] = [Items.CLIP]
	var result: Dictionary = rules.use_item(7, 0, 0, Items.GLOVE, 1, Items.CLIP)
	_check(result.event.get("gift_ready", false) and not result.event.get("destroyed", false)
		and rules.snapshot().inventories[0][0] == Items.CLIP
		and rules.clip_options(0).get(1, []).has(1),
		"a stolen clip enters the glove slot only to be used at once")
	var gift: Dictionary = rules.gift_item(7, 0, 0, Items.CLIP, 1, 1)
	_check(gift.get("gift") == Items.DOUBLE and rules.snapshot().inventories[0][0] == Rules.EMPTY_SLOT
		and rules.snapshot().inventories[1].has(Items.DOUBLE),
		"the stolen clip is consumed by its immediate gift")
	rules.start(config, 7, 8)
	rules._state.inventories[0] = [Items.GLOVE]
	rules._state.inventories[1] = [Items.CLIP]
	result = rules.use_item(7, 0, 0, Items.GLOVE, 1, Items.CLIP)
	_check(result.event.get("destroyed", false) and rules.snapshot().inventories[0][0] == Rules.EMPTY_SLOT
		and rules.snapshot().inventories[1][0] == Rules.EMPTY_SLOT,
		"a stolen clip with no gift is destroyed on the spot")

func _test_solo_duel_round_starter() -> void:
	var config := Config.new()
	config.mode = Config.Mode.DUEL
	var rules := Rules.new()
	_check(rules.start(config, 1, 42).seat == 0 and rules._start_round(false).seat == 1,
		"duel alternates round starters by default")
	config.solo_duel_player_starts_rounds = true
	var copy := Config.new()
	copy.mode = Config.Mode.DUEL
	copy.apply_table_settings(config.table_settings())
	_check(rules.start(copy, 1, 42).seat == 0 and rules._start_round(false).seat == 0
		and rules._start_round(false).seat == 0, "solo duel option starts each new bomb with the player")

func _test_modes() -> void:
	var landlord := Config.new()
	landlord.mode = Config.Mode.LANDLORD
	landlord.minimum_deal = 5
	landlord.maximum_deal = 5
	var rules := Rules.new()
	var opening := rules.start(landlord, 1, 25, 1)
	var view := rules.snapshot()
	_check(view.health == [3, 6, 3] and view.holder == 1 and view.living == 3,
		"R23 landlord starts with six HP and holds the first bomb")
	_check(opening.dealt == [5, 6, 5] and view.inventories[1][8] == Items.BLOCK
		and not view.inventories[0].has(Items.BLOCK) and not view.inventories[2].has(Items.BLOCK),
		"R23 special bottle has a separate slot and ordinary allocation")
	_check(not rules.use_item(1, view.turn_id, 1, Items.BLOCK, -1, &"", 8).is_empty(),
		"R23 special slot can be used through the normal rules")
	rules._state.inventories[1] = [Items.INSPECT, Items.INSPECT, Items.INSPECT, Items.INSPECT,
		Items.INSPECT, Items.INSPECT, Items.INSPECT, &"", &""]
	rules._state.health.assign([0, 3, 1])
	var following := rules._start_round(true)
	view = rules.snapshot()
	_check(following.dealt[1] == 1 and view.inventories[1][8] == &"" and view.holder == 2,
		"R23 special slot stays empty, ordinary capacity and starter rotation apply")
	_check(view.health == [0, 5, 3] and rules._outcome() == &"",
		"R24/R26 the civilian can spectate and living seats recover two within their limits")
	rules._state.health.assign([0, 0, 3])
	_check(rules._outcome() == &"won", "R24 eliminated civilian can win with the team")
	rules._state.health.assign([0, 5, 0])
	_check(rules._outcome() == &"lost", "R24 landlord wins when both civilians are out")
	rules._state.health.assign([0, 0, 0])
	_check(rules._outcome() == &"draw", "R24 both sides eliminated is a draw")
	_check(LandlordSelection.candidates([false, false, false]) == [0, 1, 2]
		and LandlordSelection.candidates([false, true, false]) == [1]
		and LandlordSelection.candidates([true, false, true]) == [0, 2],
		"R27 only claimants compete unless nobody claims")
	_check(LandlordSelection.advance({0: 0, 1: 1, 2: 2}) == [0, 1, 2]
		and LandlordSelection.advance({0: 0, 1: 0, 2: 0}) == [0, 1, 2]
		and LandlordSelection.advance({0: 0, 1: 1, 2: 1}) == [1, 2]
		and LandlordSelection.advance({1: 1, 2: 2}) == [2],
		"R27 guesses repeat ties and advance all winners until only one remains")

	var team := Config.new()
	team.item_pool.append(Items.BLOCK)
	rules.start(team, 1, 25)
	view = rules.snapshot()
	_check(view.health == [4, 4, 4, 4] and view.health_limits == [6, 6, 6, 6], "2v2 starts at four HP per seat")
	_check(not rules._round_pool().has(Items.BLOCK) and rules._round_pool().has(Items.WARD) and not rules._round_pool().has(Items.DEFLECT), "2v2 keeps its four-seat pool without potion")
	rules._state.inventories[0] = [Items.GLOVE, Items.BLOCK]
	rules._state.inventories[2] = [Items.INSPECT]
	_check(not rules.use_item(1, 0, 0, Items.GLOVE, 2, Items.INSPECT).is_empty()
		and rules.use_item(1, 0, 0, Items.BLOCK).is_empty(), "2v2 allows stealing from teammates and rejects potion use")
	rules._state.health.assign([0, 1, 2, 1])
	_check(rules._outcome() == &"", "2v2 player can spectate while the teammate lives")
	rules._state.health.assign([0, 0, 2, 0])
	_check(rules._outcome() == &"won", "2v2 teammate can still win the match")
	rules._state.health.assign([0, 0, 0, 2])
	_check(rules._outcome() == &"lost", "2v2 opponent wins when both teammates are out")
	rules._state.health.assign([2, 0, 0, 2])
	rules._state.inventories[0] = [Items.BLOCK, Items.INSPECT, Items.REVERSE, Items.WATER,
		Items.BOOST, Items.GLUE, Items.DEFLECT, Items.SLEEP]
	rules._state.inventories[3] = [Items.BOOST]
	following = rules._start_round(false)
	view = rules.snapshot()
	_check(following.dealt[0] == 0 and view.inventories[0][1] == Items.INSPECT
		and view.inventories[0][3] == Items.WATER and view.inventories[0][5] == Items.GLUE
		and view.inventories[0][7] == Items.SLEEP,
		"R28 a full inventory replaces only disallowed slots")
	for seat in [0, 3]:
		_check(view.inventories[seat].all(func(item: StringName) -> bool:
			return item == &"" or Config.DUEL_POOL.has(item)), "R28 every surviving slot uses the duel pool")

	var duel := Config.new()
	duel.mode = Config.Mode.DUEL
	for setting: Config.BombSelection in Config.BombSelection.values():
		duel.bomb_selection = setting
		rules.start(duel, 1, 25)
		_check(rules.snapshot().health == [4, 4] and rules.snapshot().living == 2, "R25 both duel seats start at four HP")
		for round_index in range(1, 5):
			view = rules.snapshot()
			var chance := setting == Config.BombSelection.CHANCE or (
				setting == Config.BombSelection.MIXED and round_index % 2 == 0)
			_check(view.bomb == (&"chance" if chance else &"timed"), "R29 the selected bomb rule applies every round")
			for inventory: Array in view.inventories:
				_check(inventory.all(func(item: StringName) -> bool:
					return item == &"" or Config.DUEL_POOL.has(item)), "R25 duel deal excludes all four banned items")
			rules._start_round(false)

func _test_landlord_water() -> void:
	var config := Config.new()
	config.mode = Config.Mode.LANDLORD
	config.item_pool.assign([Items.WATER, Items.GLUE])
	config.minimum_deal = 2
	config.maximum_deal = 2
	# An older custom rule may still explicitly enable water.
	config.item_overrides = {"landlord": {Items.WATER: true}}
	config.set_pool_item(Config.Mode.LANDLORD, false, Items.CLIP, true)
	config.set_pool_item(Config.Mode.LANDLORD, false, Items.GLOVE, true)
	var rules := Rules.new()
	rules.start(config, 12, 42, 0)
	_check(rules._round_pool(0) == [Items.GLUE] and rules._round_pool(1).has(Items.WATER),
		"the three-seat landlord can't deal water, while farmers can")
	rules._write_slot(0, 0, Items.WATER)
	rules._write_slot(0, 1, Items.GLOVE)
	rules._write_slot(1, 0, Items.WATER)
	_check(not rules.use_item(12, 0, 0, Items.WATER).is_empty(),
		"the three-seat landlord can use water")
	rules._state.water_next = false
	_check(not rules.use_item(12, 0, 0, Items.GLOVE, 1, Items.WATER).is_empty(),
		"the three-seat landlord can steal water with a glove")
	rules._write_slot(1, 0, Items.GLOVE)
	rules._write_slot(2, 0, Items.WATER)
	rules._state.water_next = false
	rules._state.holder = 1
	_check(not rules.use_item(12, rules.snapshot().turn_id, 1, Items.GLOVE, 2, Items.WATER).is_empty(),
		"a farmer can steal from a teammate in the landlord phase")
	rules._write_slot(0, 0, Rules.EMPTY_SLOT)
	rules._state.holder = 1
	rules._write_slot(1, 0, Items.CLIP)
	rules._write_slot(1, 1, Items.WATER)
	_check(rules.clip_options(1).get(1, []).has(0),
		"a farmer can stuff water into the landlord's slot with the chip clip")
	var stuffed: Dictionary = rules.gift_item(12, 0, 1, Items.CLIP, 1, 0)
	_check(stuffed.get("gift") == Items.WATER and stuffed.get("target") == 0
		and rules.snapshot().inventories[0].has(Items.WATER),
		"the chip clip moves water into the landlord's inventory")
	rules._start_round(false)
	_check(rules.snapshot().inventories[0].has(Items.WATER), "a landlord's water stays through a normal new round")
	rules.forfeit(2)
	_check(rules.snapshot().mode == Config.Mode.DUEL and rules._round_pool(0).has(Items.WATER),
		"water returns to the landlord's configured duel pool")
	rules._state.holder = 0
	rules._write_slot(0, 0, Items.WATER)
	_check(not rules.use_item(12, rules.snapshot().turn_id, 0, Items.WATER).is_empty(),
		"the landlord can use water in the duel")

func _test_custom_rule_pools() -> void:
	var config := Config.new()
	config.mode = Config.Mode.DUEL
	config.maximum_hp = 3
	config.unlimited_turn_time = true
	config.item_pool.assign([Items.POT, Items.CLIP, Items.BLOCK, Items.REVERSE])
	config.minimum_deal = 1
	config.maximum_deal = 1
	config.set_pool_item(Config.Mode.DUEL, false, Items.BLOCK, true)
	config.set_pool_item(Config.Mode.DUEL, false, Items.POT, true)
	config.set_pool_item(Config.Mode.DUEL, false, Items.CLIP, true)
	config.set_pool_item(Config.Mode.DUEL, false, Items.REVERSE, true)
	config.set_pool_item(Config.Mode.LANDLORD, false, Items.GLOVE, true)
	config.set_pool_item(Config.Mode.LANDLORD, true, Items.GLOVE, false)
	var copy := Config.new()
	copy.apply_table_settings(config.table_settings())
	copy.mode = config.mode
	_check(copy.table_settings() == config.table_settings() and copy.unlimited_turn_time,
		"custom rules and unlimited timing survive room synchronization")
	_check(copy.item_enabled(Config.Mode.LANDLORD, false, Items.GLOVE, true)
		and not copy.item_enabled(Config.Mode.LANDLORD, true, Items.GLOVE, true)
		and not copy.item_enabled(Config.Mode.TEAM, false, Items.REVERSE, true), "pools are independent by phase and role")
	var rules := Rules.new()
	rules.start(copy, 22, 31)
	_check(rules.snapshot().health == [3, 3] and rules.snapshot().health_limits == [3, 3], "custom cap clamps starting health and reaches the HUD")
	_check(rules._round_pool(0).has(Items.BLOCK) and rules._round_pool(1).has(Items.REVERSE), "duel deals previously banned items")
	rules._write_slot(0, 0, Items.BLOCK)
	_check(not rules.use_item(22, 0, 0, Items.BLOCK).is_empty(), "custom potion works from an ordinary duel slot")
	rules._write_slot(0, 0, Items.POT)
	rules._write_slot(0, 1, Items.REVERSE)
	_check(rules.gift_item(22, 0, 0, Items.POT, 1).is_empty(), "duel pot has no teammate to gift")
	rules._write_slot(1, 0, Items.CLIP)
	rules._write_slot(1, 1, Items.REVERSE)
	_check(rules.clip_options(1).is_empty() and rules.gift_item(22, 0, 1, Items.CLIP, 1, 0).is_empty(),
		"the non-holder cannot use the clip")
	rules._write_slot(0, 2, Items.CLIP)
	rules._write_slot(0, 3, Items.REVERSE)
	_check(rules.clip_options(0).get(3) == [1]
		and rules.gift_item(22, 0, 0, Items.CLIP, 3, 1).get("target") == 1,
		"duel clip can give an item to the opponent while holding the bomb")
	rules._state.health.assign([2, 3])
	rules._start_round(true)
	_check(rules.snapshot().health == [3, 3], "round recovery obeys the configured cap")
	rules._state.holder = 0
	rules._write_slot(0, 0, Items.CLIP)
	rules._write_slot(0, 1, Items.WARD)
	var search_actions := rules.preview_holder_actions(rules._state)
	_check(search_actions.any(func(action: Dictionary) -> bool: return action.item == Items.CLIP),
		"holder search offers the chip clip as a transfer")
	var branch := rules.preview_holder_action(rules._state, {"item": Items.CLIP, "gift_slot": 1})
	_check(branch.get("gift", {}).get("target") == 1,
		"holder search previews the chip clip transfer")

func _test_balance_actions() -> void:
	var config := Config.new()
	config.timed_only = true
	config.minimum_deal = 0
	config.maximum_deal = 0
	var rules := Rules.new()
	rules.start(config, 11, 31)
	rules._write_slot(0, 0, Items.CLIP)
	rules._write_slot(0, 1, Items.INSPECT)
	rules._write_slot(1, 0, Items.CLIP)
	rules._write_slot(1, 1, Items.INSPECT)
	_check(rules.clip_options(1).is_empty() and rules.gift_item(11, 0, 1, Items.CLIP, 1, 2).is_empty()
		and rules.snapshot().inventories[1][0] == Items.CLIP, "the non-holder cannot use the clip")
	rules._state.inventories[3].fill(Items.INSPECT)
	_check(rules.gift_item(11, 0, 0, Items.CLIP, 1, 3).is_empty()
		and rules.snapshot().inventories[0][0] == Items.CLIP,
		"clip rejects a full seat without consuming the tool")
	_check(rules.gift_item(11, 0, 0, Items.CLIP, 1, 1).get("target") == 1,
		"the holder can choose to send to an opponent")
	rules._write_slot(1, 0, Items.WARD)
	rules._write_slot(2, 0, Items.WARD)
	_check(not rules.place_ward(11, 0, 1).is_empty() and rules.place_ward(11, 0, 2).is_empty(),
		"only one seat can place a ward in a turn")
	rules._state.blast_amount = 2
	rules._bomb._fuse = 1
	var events := rules.end_turn(11, 0, 0)
	_check(events[1].affected[0].delta == -1 and events[1].affected[0].warded and not rules.snapshot().wards.has(true),
		"ward absorbs one point of damage and clears after the turn")
	rules.start(config, 11, 31)
	rules._write_slot(2, 0, Items.WARD)
	rules._write_slot(2, 1, Items.WARD)
	rules._bomb._fuse = 2
	rules.place_ward(11, 0, 2)
	rules.end_turn(11, 0, 0)
	_check(not rules.snapshot().wards[2] and rules.can_place_ward(2),
		"ward also expires on a safe handoff and can be placed again")
	events = rules.end_turn(11, 1, 1)
	_check(events[1].affected[0].delta == -1 and not events[1].affected[0].warded,
		"an expired ward cannot absorb damage on a later turn")
	rules.start(config, 11, 31)
	rules._state.health.assign([4, 1, 3, 2])
	rules._write_slot(0, 0, Items.GLOVE)
	rules._write_slot(3, 0, Items.WATER)
	rules._bomb._fuse = 1
	events = rules.end_turn(11, 0, 0)
	var view := rules.snapshot()
	_check(events.back().promoted == 3 and view.mode == Config.Mode.LANDLORD and view.landlord == 3
		and view.holder == 2 and view.health == [5, 0, 4, 4], "2v2 changes phase in place with the promotion health rules")
	_check(view.inventories[3][8] == Items.BLOCK and events.back().dealt[3] == 1
		and not view.inventories[3].has(Items.WATER)
		and view.inventories[0][0] != Items.GLOVE, "promotion grants the special slot and swaps former teammate gloves")
	rules._write_slot(2, 0, Items.POT)
	rules._write_slot(2, 1, Items.WATER)
	rules._write_slot(0, 1, &"")
	_check(rules.gift_item(11, 1, 2, Items.POT, 1).get("target") == 0, "a civilian NPC can send a pot gift")
	rules._write_slot(3, 0, Items.WATER)
	rules._state.holder = 3
	rules._bomb._fuse = 2
	rules.end_turn(11, rules.snapshot().turn_id, 0)
	_check(rules.snapshot().inventories[3].has(Items.WATER),
		"a landlord keeps water through a normal new round")
	rules._state.health[2] = 1
	rules._state.holder = 0
	rules._bomb._fuse = 1
	events = rules.end_turn(11, 1, 0)
	view = rules.snapshot()
	_check(view.mode == Config.Mode.DUEL and view.landlord == 3 and view.inventories[3][8] == Items.BLOCK
		and view.health_limits == [6, 6, 6, 8]
		and rules._round_pool(0).has(Items.GLOVE) and rules._round_pool(3).has(Items.GLOVE),
		"duel pool applies to both seats while the landlord keeps the special bottle")

func _test_mode_menu() -> void:
	var old := current_scene
	var menu_scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	if old != null:
		old.queue_free()
	await process_frame
	for mode: Config.Mode in Config.Mode.values():
		var menu := menu_scene.instantiate()
		root.add_child(menu)
		current_scene = menu
		if DisplayServer.get_name() != "headless":
			var soundtrack: AudioStreamOggVorbis = menu._music.stream
			_check(menu._music.playing and soundtrack != null and soundtrack.loop and menu._music.bus == &"Music",
				"menu music plays and loops on the Music bus")
			if mode == Config.Mode.TEAM:
				var bus := AudioServer.get_bus_index(&"Music")
				var capture := AudioEffectCapture.new()
				var effect_index := AudioServer.get_bus_effect_count(bus)
				AudioServer.add_bus_effect(bus, capture)
				await create_timer(0.35).timeout
				_check(_capture_has_signal(capture), "menu music reaches the mixer")
				AudioServer.remove_bus_effect(bus, effect_index)
		_check(not menu._stage._cells[0][0].visible and not menu._stage._portraits[1].visible
			and menu._stage._preview.visible and not menu._stage._carrier.visible, "R22 home has only the display bomb on the table")
		if DisplayServer.get_name() != "headless" and mode == Config.Mode.TEAM:
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--home-capture="):
					root.get_texture().get_image().save_png(arg.trim_prefix("--home-capture="))
		menu._mode_buttons[mode].pressed.emit()
		menu._settings_button.pressed.emit()
		_check(menu._rule_panel.bombs.item_count == 3 and menu._rule_panel.draft.bomb_selection == Config.BombSelection.MIXED,
			"R22 each mode opens a configuration screen with three bomb choices")
		var starter_picker: OptionButton = menu._rule_panel.round_starter
		_check((starter_picker != null) == (mode == Config.Mode.DUEL), "only solo duel exposes the round starter picker")
		if starter_picker != null:
			starter_picker.select(1)
			starter_picker.item_selected.emit(1)
			_check(menu._rule_panel.draft.solo_duel_player_starts_rounds, "round starter selection updates the draft")
		if mode == Config.Mode.LANDLORD:
			var water: Button = menu._rule_panel.checks[Items.WATER]
			_check(water.disabled and not water.button_pressed and water.tooltip_text.contains("不向地主发放"),
				"rules panel explains why the three-seat landlord cannot select water")
			menu._rule_panel._select_phase(Config.Mode.DUEL)
			_check(not water.disabled and water.button_pressed, "the water option stays available in the duel pool")
		var expected_seats: Array = [[0, 1, 2, 3], [0, 1, 3], [0, 2]][mode]
		for seat in range(4):
			for index in Rules.SLOT_COUNT:
				var cell: Node3D = menu._stage._cells[seat][index]
				_check(cell.visible == expected_seats.has(seat), "R22 preview only shows the chosen mode's slots")
		menu._rule_panel.bombs.item_selected.emit(Config.BombSelection.TIMED)
		var material := menu._stage._preview_bomb.material_override as ShaderMaterial
		_check(material.get_shader_parameter("art") == menu._stage.TIMED_TEXTURE, "R22 timed preview uses the clock art")
		menu._rule_panel.bombs.item_selected.emit(Config.BombSelection.CHANCE)
		_check(material.get_shader_parameter("art") == menu._stage.CHANCE_TEXTURE, "R22 chance preview uses the dice art")
		_check(menu._rule_panel.draft.bomb_selection == Config.BombSelection.CHANCE, "selected bomb in draft")
		menu._rule_panel.numbers.maximum_deal.value = 2
		_check(menu._rule_panel.draft.minimum_deal == 2, "deal bounds stay ordered")
		menu._rule_panel.dismissed.emit()
		_check(menu._solo_config.bomb_selection == Config.BombSelection.MIXED and menu._solo_config.minimum_deal == 3, "cancel preserves rules")
		_check(menu._start_button.theme_type_variation == &"MenuPrimary"
			and menu._start_button.custom_minimum_size.y > menu._back_button.custom_minimum_size.y,
			"start is the primary control in the configuration")
		if DisplayServer.get_name() != "headless" and mode == Config.Mode.TEAM:
			await create_timer(0.30).timeout
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--menu-capture="):
					root.get_texture().get_image().save_png(arg.trim_prefix("--menu-capture="))
		if DisplayServer.get_name() != "headless" and mode == Config.Mode.DUEL:
			await create_timer(0.28).timeout
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--duel-menu-capture="):
					root.get_texture().get_image().save_png(arg.trim_prefix("--duel-menu-capture="))
		menu._back_button.pressed.emit()
		_check(not menu._stage._cells[0][0].visible and material.get_shader_parameter("art") == menu._stage.TIMED_TEXTURE,
			"R22 returning home clears the seats and resets the display bomb")
		menu._mode_buttons[mode].pressed.emit()
		menu._settings_button.pressed.emit()
		menu._rule_panel.bombs.item_selected.emit(Config.BombSelection.CHANCE)
		menu._rule_panel.applied.emit(menu._rule_panel.draft)
		menu._personality_button.pressed.emit()
		_check(menu._trait_tabs.size() == 3 - mode and menu._trait_sliders.size() == 4,
			"NPC settings show one tab per opponent and four parameters")
		menu._trait_sliders[0].value = 100
		_check(menu._custom[0] and menu._traits[0].x == 100, "editing marks the opponent as custom")
		menu._reroll_trait_seat()
		_check(not menu._custom[0] and menu._traits[0].x in range(20, 81), "single reroll restores random status")
		menu._trait_sliders[1].value = 0
		var custom_traits: Vector4i = menu._traits[0]
		menu._reroll_random_traits()
		_check(menu._traits[0] == custom_traits, "bulk reroll preserves settings edited by the player")
		if DisplayServer.get_name() != "headless" and mode == Config.Mode.TEAM:
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--npc-capture="):
					root.get_texture().get_image().save_png(arg.trim_prefix("--npc-capture="))
		menu._close_traits()
		menu._settings_button.pressed.emit()
		menu._rule_panel.bombs.item_selected.emit(Config.BombSelection.TIMED)
		menu._rule_panel.bombs.item_selected.emit(Config.BombSelection.CHANCE)
		menu._rule_panel.applied.emit(menu._rule_panel.draft)
		var preview: Array[Vector4i] = menu._traits.duplicate()
		menu._start_button.pressed.emit()
		_check(not menu._music.playing, "menu soundtrack stops before match music takes over")
		var match_scene := current_scene as Match
		_check(match_scene != null and match_scene.config.mode == mode
			and match_scene.config.bomb_selection == Config.BombSelection.CHANCE,
			"R22 start button launches the chosen mode and bomb rule")
		_check(match_scene._npc_traits == preview and match_scene.config.npc_custom[0],
			"first game uses the previewed opponents, including after changing bomb type")
		match_scene.pace = 0.005
		var deadline := Time.get_ticks_msec() + 12000
		var choice := 0
		while match_scene._locked and Time.get_ticks_msec() < deadline:
			var hud := match_scene._view
			if is_instance_valid(hud._mode_banner):
				hud._notice_button.pressed.emit()
			elif hud._intro.visible:
				if hud._choices.visible:
					var button: Button = hud._choices.get_child(choice % hud._choices.get_child_count())
					choice += 1
					button.pressed.emit()
				else:
					hud._confirm.pressed.emit()
			await process_frame
		_check(not match_scene._locked and match_scene._snapshot.bomb == &"chance",
			"R22 the configured match opens and releases input")
		_check(match_scene._stage._cells.size() == match_scene.config.seat_count()
			and match_scene._stage._portraits.size() == match_scene.config.seat_count() - 1,
			"R22 only participating seats are drawn")
		if mode == Config.Mode.LANDLORD:
			var owner: int = match_scene._snapshot.landlord
			_check(match_scene._stage._special_slots[owner].visible
				and match_scene._stage._special_slots.filter(func(slot: Node3D) -> bool: return slot.visible).size() == 1,
				"R23 exactly one special slot is visible at the landlord")
			for landlord in match_scene.config.seat_count():
				var filled := match_scene._rules.snapshot()
				filled.landlord = landlord
				for seat in filled.inventories.size():
					filled.inventories[seat].resize(Rules.SLOT_COUNT)
					filled.inventories[seat].fill(Items.INSPECT)
				filled.inventories[landlord].append(Items.BLOCK)
				match_scene._stage.show_state(filled, match_scene._definitions, 0.0)
				_check_full_table_icons(match_scene, "landlord at seat %d" % landlord)
		match_scene._snapshot.outcome = &"won"
		match_scene._refresh()
		await match_scene._settle_challenge(&"won")
		_check(match_scene._view._menu.visible and match_scene._view._cash_out.visible
			and match_scene.challenge.total == 400, "settlement offers to switch modes or collect the prize")
		match_scene._view._action.pressed.emit()
		deadline = Time.get_ticks_msec() + 8000
		while match_scene._locked and Time.get_ticks_msec() < deadline:
			if is_instance_valid(match_scene._view._mode_banner):
				match_scene._view._notice_button.pressed.emit()
			await process_frame
		_check(not match_scene._locked and match_scene.config.mode == mode
			and match_scene._snapshot.bomb == &"chance", "R22 restart retains both selections")
		_check(match_scene._npc_traits[0] == custom_traits, "restart retains the custom opponent")
		if preview.size() > 1:
			_check(match_scene._npc_traits.slice(1) != preview.slice(1), "restart rerolls random opponents")
		match_scene._snapshot.outcome = &"won"
		match_scene._refresh()
		_check(match_scene.challenge.total == 400, "restarting retains the running total")
		var carried: Challenge = match_scene.challenge
		var previous_table := match_scene._stage
		var previous_camera := match_scene._stage._camera.global_transform
		match_scene._view._menu.pressed.emit()
		await process_frame
		menu = match_scene._mode_picker.get_child(0)
		_check(current_scene == match_scene and menu._stage == previous_table and menu.challenge == carried
			and previous_table._camera.global_transform == previous_camera
			and menu._stage._counter_digits.text == "000400", "mode picker carries the same prize counter")
		var changed_mode: Config.Mode = ((mode + 1) % 3) as Config.Mode
		menu._mode_buttons[changed_mode].pressed.emit()
		if changed_mode == Config.Mode.LANDLORD:
			# Keep the match open until this test supplies its own settlement.
			menu._solo_config.farmer_hp = 12
			menu._solo_config.landlord_hp = 12
			menu._solo_config.maximum_hp = 12
			menu._solo_config.minimum_deal = 0
			menu._solo_config.maximum_deal = 0
		menu._start_button.pressed.emit()
		match_scene = current_scene as Match
		match_scene.pace = 0.005
		deadline = Time.get_ticks_msec() + 12000
		while match_scene._locked and Time.get_ticks_msec() < deadline:
			var hud := match_scene._view
			if is_instance_valid(hud._mode_banner):
				hud._notice_button.pressed.emit()
			elif hud._intro.visible:
				if hud._choices.visible:
					hud._choices.get_child(0).pressed.emit()
				else:
					hud._confirm.pressed.emit()
			await process_frame
		_check(not match_scene._locked and match_scene.config.mode == changed_mode
			and match_scene.challenge.total == 400 and match_scene._view._prize.text.contains("500"),
			"the changed mode starts a fresh match with the carried prize tier")
		match_scene._snapshot.outcome = &"won"
		match_scene._refresh()
		await match_scene._settle_challenge(&"won")
		_check(match_scene.challenge.total == 900 and match_scene._stage._counter_digits.text == "000900",
			"another mode pays the next tier and updates the table counter")
		var render_departure := DisplayServer.get_name() != "headless" and mode == Config.Mode.TEAM
		if render_departure:
			match_scene.pace = 0.5
		match_scene._view._cash_out.pressed.emit()
		if render_departure:
			deadline = Time.get_ticks_msec() + 8000
			while not match_scene._view._intro.visible and Time.get_ticks_msec() < deadline:
				await process_frame
			_check(match_scene._view._intro.visible and match_scene._view._intro_detail.text.contains("900")
				and not match_scene._stage.get_node("Workshop/Lamp/Diffuser").visible,
				"departure displays the receipt after the lamp goes out")
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--departure-capture="):
					root.get_texture().get_image().save_png(arg.trim_prefix("--departure-capture="))
			match_scene._view._choices.get_child(0).pressed.emit()
		await scene_changed
		menu = current_scene
		_check(menu.departure_amount == 900 and menu.challenge == null
			and not menu._stage._prize_counter.visible, "leaving shows the payout and clears the challenge")
		current_scene.queue_free()
		await process_frame

func _test_discard_rules() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.mode = Config.Mode.LANDLORD
	rules.start(config, 1, 91, 0)
	var special := Vector2i(0, Rules.SLOT_COUNT)
	_check(not rules.discard_item(1, special, Items.BLOCK, rules.slot_version(special)),
		"R36 discard rejects the landlord special slot")
	rules._state.holder = 1
	rules._write_slot(1, 0, Items.GLOVE)
	_check(not rules.use_item(1, 0, 1, Items.GLOVE, 0, Items.BLOCK, 0, special.y).has("event")
		and not rules.use_item(1, 0, 1, Items.GLOVE, 0, Items.BLOCK).has("event")
		and rules.snapshot().inventories[1][0] == Items.GLOVE,
		"R36 explicit and automatic hand targets reject the special slot")
	rules._state.health[2] = 0
	rules._write_slot(0, 0, Items.WATER)
	rules._write_slot(0, 1, Items.WATER)
	var slot := Vector2i(0, 0)
	var version := rules.slot_version(slot)
	_check(rules.use_item(1, 0, 1, Items.GLOVE, 0, Items.WATER, 0, 0).has("event"),
		"R36 glove can take from an ordinary landlord slot")
	_check(rules.discard_status(1, slot, Items.WATER, version) == &"empty",
		"R32 a stolen item invalidates the original selection")
	rules._write_slot(0, 0, Items.WATER)
	_check(not rules.discard_item(1, slot, Items.WATER, version), "R32 identical replacement survives a stale discard")
	version = rules.slot_version(slot)
	_check(rules.discard_item(1, slot, Items.WATER, version) and not rules.discard_item(1, slot, Items.WATER, version)
		and rules.snapshot().inventories[0][1] == Items.WATER and rules.snapshot().ticks == 0,
		"R32 discard is single-use and leaves the other item and bomb intact")
	rules._state.holder = 0
	rules._bomb.ticks = rules._bomb._fuse - 1
	rules._write_slot(0, 0, Items.INSPECT)
	var inspect := rules.use_item(1, 0, 0, Items.INSPECT, -1, &"", 0)
	_check(inspect.get("private_reading") == 100 and not inspect.event.has("private_reading"),
		"R30 timed bomb shows 100 percent privately on the due turn")
	_check(rules.use_item(1, 0, 0, Items.BLOCK, -1, &"", special.y).has("event"),
		"R36 landlord can use their own special item")
	rules.start(config, 2, 91, 1)
	rules._state.inventories[1] = [Items.WARD, Items.WARD, Items.WARD, Items.WARD,
		Items.WARD, Items.WARD, Items.WARD, Items.DOUBLE, Items.BLOCK]
	rules._state.health[2] = 2
	rules._bomb.ticks = 2
	var profiles: Array[Vector4i] = [Vector4i(100, 100, 50, 50), Config.DEFAULT_NPC_TRAITS]
	var rng := Npc.decision_rng(91)
	var plan := Npc.plan_event(rules, rules.snapshot(), profiles, rng, 100, false)
	_check(plan.holder.get("item") == Items.DOUBLE, "a full landlord inventory still prioritizes a profitable item")
	_check(rules.discard_npc_item(2, 0, 1, Rules.SLOT_COUNT).is_empty(), "NPC cannot discard the special slot")
	rules._state.health[2] = 6
	rules._state.inventories[1][7] = Items.WARD
	plan = Npc.plan_event(rules, rules.snapshot(), profiles, rng, 0, false)
	var discarded := rules.discard_npc_item(2, 0, 1, plan.holder.get("discard_slot", -1))
	_check(discarded.get("kind") == &"discard" and discarded.get("item") == Items.WARD,
		"a full landlord can discard a redundant item and emit a discard event")
	_check(rules.discard_npc_item(2, 0, 1, 1).is_empty(), "NPC can discard only once per turn")

func _test_discard_routes() -> void:
	var cabinet := Discard.new()
	root.add_child(cabinet)
	cabinet.open(null, [], 3, 0.0)
	cabinet._crash()
	_check(cabinet.passed == 3, "a crash preserves the groups already cleared")
	cabinet._retry_route()
	_check(cabinet.phase == Discard.Phase.READY and cabinet._first_group == 3,
		"retry restarts immediately before the next uncleared group")
	for first_is_high: bool in [true, false]:
		var route: Array[float] = []
		for group in Discard.GOAL:
			var high := (group % 2 == 0) == first_is_high
			route.append(Discard.HIGH_PASS if high else Discard.LOW_PASS)
		for speed in [0.5, 1.0, 1.5, 2.0]:
			var step: float = speed / Engine.physics_ticks_per_second
			for progress in range(Discard.GOAL):
				cabinet.open(null, route, progress, 0.0)
				cabinet._jump()
				for frame in ceili(13.0 / step):
					if cabinet.phase != Discard.Phase.FLYING:
						break
					if cabinet._y > route[cabinet.passed] + 10.0 and cabinet._velocity > 0.0:
						cabinet._jump()
					cabinet._physics_process(step)
				_check(cabinet.phase == Discard.Phase.BIN and cabinet.passed == Discard.GOAL,
					"discard route starting %s is passable from group %d at %s×" % [
						"high" if first_is_high else "low", progress + 1, speed])
	cabinet.free()

func _test_discard_scene(match_scene: Match) -> void:
	var rules := match_scene._rules
	rules.start(match_scene.config, match_scene._match_id, 221)
	rules._write_slot(0, 0, Items.WATER)
	rules._write_slot(0, 1, Items.WATER)
	rules._state.holder = 1
	match_scene._snapshot = rules.snapshot()
	match_scene._npc_action = true
	match_scene._locked = true
	match_scene._refresh()
	_check(match_scene._view._observe.visible, "R31 an NPC action exposes the observation control")
	match_scene._view._observe.pressed.emit()
	await process_frame
	_click_table(match_scene, Vector2i(0, 0))
	_check(match_scene._view._discard.visible, "R31 clicking an ordinary slot exposes discard")
	match_scene._view._discard.pressed.emit()
	var cabinet := match_scene._cabinet
	_check(cabinet.visible and cabinet.phase == Discard.Phase.READY, "R31 discard opens the cabinet")
	_check(cabinet._hint.text == "点击屏幕开始", "discard cabinet shows its opening prompt")
	var hud := match_scene._view
	var chance_view := rules.snapshot()
	chance_view.bomb = &"chance"
	hud.show_state(chance_view, false, -1)
	_check(hud._risk.visible and hud._risk.text.contains("30%"), "R37 probability bomb displays the actual first-turn risk")
	chance_view.ticks = 1
	hud.show_state(chance_view, false, 29)
	_check(not hud._risk.visible and hud._turn.text.contains("第 2 回合") and hud._reading.text.contains("29%"),
		"R37 later turns keep the turn number and any private reading")
	match_scene._refresh()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--discard-capture="):
				root.get_texture().get_image().save_png(arg.trim_prefix("--discard-capture="))
	cabinet.passed = 3
	_press_escape()
	_check(paused and not cabinet.visible and match_scene._resume_progress == 3,
		"R35 escape closes the cabinet, saves progress and pauses the table")
	_press_escape()
	_click_table(match_scene, Vector2i(0, 1))
	match_scene._view._discard.pressed.emit()
	_check(cabinet.visible and cabinet.passed == 3, "R33 a duplicate item resumes the same route")
	cabinet._jump()
	_check(cabinet._hint.text.is_empty(), "discard cabinet clears the opening prompt in flight")
	for frame in range(120 * 13):
		if cabinet.phase == Discard.Phase.FLYING and cabinet._y > cabinet.route[cabinet.passed] + 10.0 and cabinet._velocity > 0.0:
			cabinet._jump()
		cabinet._physics_process(1.0 / 120.0)
		if not cabinet.visible or cabinet.phase == Discard.Phase.CRASHED:
			break
	_check(not cabinet.visible and rules.snapshot().inventories[0][0] == Items.WATER
		and rules.snapshot().inventories[0][1] == &""
		and match_scene._stage._slot_skins[0][1].modulate.a == 1.0
		and match_scene._stage._slot_skins[0][1].texture == match_scene._stage.SLOT_ART,
		"R32 a full flight removes only the chosen item and leaves the slot visible")
	if cabinet.visible:
		match_scene._close_discard(false, true)
	rules._write_slot(0, 1, Items.GLUE)
	match_scene._snapshot = rules.snapshot()
	match_scene._refresh()
	_check(match_scene._stage._tokens[0][1].visible
		and match_scene._stage._slot_skins[0][1].modulate.a == 1.0,
		"R32 a replacement rises into the visible slot")
	match_scene._return_to_action()
	match_scene._npc_action = false
	match_scene._locked = false

func _test_fixed_opponent_camera() -> void:
	var table: Match = preload("res://scenes/match/match.tscn").instantiate()
	var previous := current_scene
	table.config = Config.new()
	table.config.mode = Config.Mode.DUEL
	table.pace = 0.005
	root.add_child(table)
	current_scene = table
	while table._locked:
		await process_frame
	var stage := table._stage
	table._rules._state.holder = 1
	table._snapshot = table._rules.snapshot()
	table._npc_action = true
	table._toggle_observation()
	table._npc_action = false
	# An opponent explodes in place and starts the next round.
	table._rules._state.glue = true
	table._rules._bomb._fuse = 1
	table._snapshot = table._rules.snapshot()
	table.pace = 0.055
	var pose := stage._camera.global_transform
	var moved := [false]
	var observe := func() -> void:
		if not stage._camera.global_transform.is_equal_approx(pose):
			moved[0] = true
	process_frame.connect(observe)
	await stage.play_ward(1, 0, table._definitions[Items.WARD].icon, table.pace)
	await stage.play_motion(1, [0, 1], 1, table.pace)
	await table._resolve_turn()
	process_frame.disconnect(observe)
	_check(not moved[0] and not stage._watch_npc and table._snapshot.round == 2
		and table._snapshot.holder == 1 and table._snapshot.health[1] == 3,
		"fixed camera survives ward, handoff, blast, and next bomb while the opponent acts")
	current_scene = previous
	table.queue_free()
	await process_frame

func _test_spectator_controls() -> void:
	var table: Match = preload("res://scenes/match/match.tscn").instantiate()
	var previous := current_scene
	table.pace = 0.005
	root.add_child(table)
	current_scene = table
	while table._locked:
		await process_frame
	# Put the player at one HP and explode in place while three NPCs are alive.
	table._rules._state.health[0] = 1
	table._rules._state.glue = true
	table._rules._bomb._fuse = 1
	table._snapshot = table._rules.snapshot()
	table._refresh()
	table._on_turn()
	var deadline := Time.get_ticks_msec() + 5000
	while not is_instance_valid(table._view._mode_banner) and Time.get_ticks_msec() < deadline:
		await process_frame
	var hud := table._view
	var has_banner := is_instance_valid(hud._mode_banner) and hud._notice_button.is_visible_in_tree()
	_check(has_banner and hud._leave_spectating.is_visible_in_tree(), "spectator sees both continue and exit controls")
	if has_banner:
		await process_frame
		_click_position(hud._notice_button.get_global_rect().get_center())
		_check(not is_instance_valid(hud._mode_banner), "mouse confirms a mode banner after the player dies")
	if table._snapshot.outcome == &"":
		var camera := table._stage._camera.global_transform
		var turn: int = table._snapshot.turn_id
		_click_position(hud._menu.get_global_rect().get_center())
		var opened := is_instance_valid(table._mode_picker)
		_check(opened and table._stage._camera_frozen, "spectator can open a fixed-camera mode picker during play")
		deadline = Time.get_ticks_msec() + 5000
		while table._snapshot.turn_id <= turn and Time.get_ticks_msec() < deadline:
			await process_frame
		_check(table._snapshot.turn_id > turn and table._stage._camera.global_transform.is_equal_approx(camera),
			"NPC play advances behind the mode picker without moving the camera")
		if opened:
			table._close_mode_picker()
	var spectator_view := table._snapshot.duplicate()
	spectator_view.outcome = &""
	hud.show_state(spectator_view, true, -1)
	hud._leave_spectating.pressed.emit()
	if current_scene == null:
		await scene_changed
	_check(current_scene != table and current_scene.scene_file_path.ends_with("/main_menu.tscn"),
		"exit works for a spectator even while the table input is locked")
	if is_instance_valid(previous):
		previous.queue_free()

func _test_main_scene() -> void:
	var scene := preload("res://scenes/match/match.tscn")
	var match_scene: Match = scene.instantiate()
	root.add_child(match_scene)
	current_scene = match_scene
	if DisplayServer.get_name() != "headless":
		while not match_scene._view._intro.visible:
			await process_frame
		_check(match_scene._view._intro_title.text == "午夜赌桌", "the first table opens with the midnight story")
		await RenderingServer.frame_post_draw
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--story-capture="):
				root.get_texture().get_image().save_png(arg.trim_prefix("--story-capture="))
		match_scene._view._choices.get_child(0).pressed.emit()
		while not match_scene._view._intro.visible:
			await process_frame
		_check(match_scene._locked and match_scene._view._confirm.has_focus(),
			"round introduction awaits an explicit confirmation")
		_check(not root.get_camera_3d().global_transform.is_equal_approx(match_scene._stage._camera_home),
			"round introduction uses the bomb close-up")
		await RenderingServer.frame_post_draw
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--intro-capture="):
				root.get_texture().get_image().save_png(arg.trim_prefix("--intro-capture="))
		match_scene._view._confirm.pressed.emit()
	while match_scene._locked:
		await process_frame
	match_scene.pace = 0.005
	if DisplayServer.get_name() != "headless":
		await _test_audio_buses(match_scene)
	var camera: Camera3D = root.get_camera_3d()
	_check(camera != null and camera.get_parent().name == &"PlayerEye", "first-person camera renders to the main viewport")
	_check(match_scene._stage._portraits.size() == 3 and not match_scene._stage._portraits.has(0),
		"first-person scene only draws opponent portraits")
	await _test_table_mechanics(match_scene)
	await _test_presentation(match_scene)
	await _test_glove_consumes_live_slots(match_scene)
	await _test_item_performances(match_scene)
	await _test_item_details(match_scene)
	await _test_discard_scene(match_scene)
	await _test_ward_button_window(match_scene)
	await _test_npc_reacts_to_item(match_scene)
	await _test_clip_recipient_choice(match_scene)
	match_scene._rules._state.holder = 0
	match_scene._rules._state.inventories[0] = [Items.GLUE, Items.INSPECT, Items.GLUE, Items.GLOVE]
	match_scene._rules._state.inventories[1] = [Items.INSPECT, Items.BOOST, Items.INSPECT]
	match_scene._rules._state.inventories[2] = []
	match_scene._rules._state.inventories[3] = []
	match_scene._snapshot = match_scene._rules.snapshot()
	match_scene._refresh()
	for seat in range(4):
		_check(match_scene._stage._cells[seat].size() == 9 and not match_scene._stage._cells[seat][8].visible, "R21 eight visible cells at seat %d" % seat)
		for index in range(8):
			var cell: Node3D = match_scene._stage._cells[seat][index]
			var projected: Vector2 = camera.unproject_position(cell.global_position)
			_check(match_scene._stage.pick_slot(projected) == Vector2i(seat, index), "R21 pick resolves correctly")
	var view = match_scene._view
	var upright: Sprite3D = match_scene._stage._tokens[0][2]
	var upper_part: Vector2 = camera.unproject_position(upright.global_position + Vector3.UP * 0.13)
	var hover := InputEventMouseMotion.new()
	hover.position = upper_part
	root.push_input(hover, true)
	_check(match_scene._hovered_slot == Vector2i(0, 2), "R21 hover hits the upper half of an upright item")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = upper_part
	press.pressed = true
	root.push_input(press, true)
	_check(view._item_panel.visible and view._description.visible, "R21 upright item opens bottom details")
	press = press.duplicate()
	press.button_index = MOUSE_BUTTON_RIGHT
	root.push_input(press, true)
	_check(not view._item_panel.visible and match_scene._snapshot.direction == 1, "R21 right click cancels without use")
	_click_table(match_scene, Vector2i(0, 2))
	_check(view._selection.visible and view._selection.text.contains("胶水")
		and match_scene._snapshot.direction == 1, "R21 first click inspects only")
	_click_table(match_scene, Vector2i(0, 0))
	_check(match_scene._snapshot.direction == 1 and match_scene._selected_slot == Vector2i(0, 0),
		"R21 different duplicate slot requires its own confirmation")
	_click_table(match_scene, Vector2i(0, 2))
	_click_table(match_scene, Vector2i(0, 2))
	_check(match_scene._snapshot.glued and not view._selection.visible
		and match_scene._snapshot.inventories[0] == [Items.GLUE, Items.INSPECT, &"", Items.GLOVE],
		"R21 confirmation uses the clicked copy")
	_click_table(match_scene, Vector2i(1, 2))
	_click_table(match_scene, Vector2i(1, 2))
	_check(view._selection.text.contains("放大镜") and match_scene._snapshot.inventories[1].size() == 3,
		"R21 opponent items are inspectable")
	_click_table(match_scene, Vector2i(0, 3))
	_click_table(match_scene, Vector2i(0, 3))
	_check(match_scene._glove_targets.size() == 3, "R19 glove highlights legal table targets")
	_click_table(match_scene, Vector2i(1, 2))
	_check(match_scene._steal_slot == Vector2i(1, 2)
		and match_scene._snapshot.inventories[1][2] == Items.INSPECT
		and match_scene._snapshot.inventories[0][3] == Items.GLOVE, "R19 first target click only locks the item")
	_click_table(match_scene, Vector2i(1, 0))
	_check(match_scene._steal_slot == Vector2i(1, 0)
		and match_scene._snapshot.inventories[1][0] == Items.INSPECT, "R19 changing targets requires a new confirmation")
	_click_table(match_scene, Vector2i(1, 2))
	_click_table(match_scene, Vector2i(1, 2))
	_check(not view._reading.text.is_empty() and not view._selection.visible
		and match_scene._snapshot.inventories[1] == [Items.INSPECT, Items.BOOST, &""]
		and match_scene._snapshot.inventories[0][3] == &"",
		"R19 glove uses the clicked target and applies its effect")
	var win_seed: int = -1
	var loss_seed: int = -1
	for seed in range(200):
		var outcome: StringName = _simulate(seed, match_scene.config)
		if outcome == &"won":
			win_seed = seed
		elif outcome == &"lost":
			loss_seed = seed
		if win_seed >= 0 and loss_seed >= 0:
			break
	_check(win_seed >= 0 and loss_seed >= 0, "R14/R15 find win and loss seeds")
	if win_seed < 0 or loss_seed < 0:
		return
	var screenshot: String = ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			screenshot = arg.trim_prefix("--capture=")
	match_scene._start(42)
	var item_pool: Array[StringName] = match_scene.config.item_pool
	for seat in range(4):
		var inventory: Array = match_scene._rules._state.inventories[seat]
		inventory.clear()
		for index in range(Rules.SLOT_COUNT):
			inventory.append(item_pool[(seat * 3 + index) % item_pool.size()])
	match_scene._snapshot = match_scene._rules.snapshot()
	match_scene._refresh()
	_check_full_table_icons(match_scene, "four-player match")
	if not screenshot.is_empty():
		_click_table(match_scene, Vector2i(0, 3))
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(screenshot) == OK, "first-person camera capture")
	var total_prize := 0
	var prize_tier := 400
	for seed in [win_seed, loss_seed, win_seed]:
		var expected: StringName = _simulate(seed, match_scene.config)
		match_scene._start(seed)
		if match_scene._snapshot.inventories[0].has(Items.INSPECT):
			var slot := Vector2i(0, match_scene._snapshot.inventories[0].find(Items.INSPECT))
			_click_table(match_scene, slot)
			_click_table(match_scene, slot)
			_check(not view._reading.text.is_empty(), "R15 player sees own reading")
		for turn in range(120):
			if match_scene._snapshot.outcome != &"":
				break
			_press_turn_button(match_scene)
			_check(not match_scene._stage._turn_enabled, "R15 table button locks during resolution")
			if match_scene._locked:
				_click_table(match_scene, Vector2i(0, 0))
				_check(not view._selection.visible, "R21 settlement ignores table clicks")
			while match_scene._locked:
				if is_instance_valid(view._mode_banner):
					view._notice_button.pressed.emit()
				await process_frame
		_check(match_scene._snapshot.outcome == expected, "R15 normal UI flow ends in %s (seed %d)" % [expected, seed])
		if expected == &"won":
			total_prize += prize_tier
			prize_tier += 100
		_check(match_scene.challenge.total == total_prize and match_scene.challenge.next_prize() == prize_tier,
			"live settlement pays the right total and tier")
		var formerly_eliminated := 0
		for seat: int in match_scene._stage._portraits:
			if match_scene._snapshot.health[seat] == 0:
				formerly_eliminated += 1
				_check(match_scene._stage._guest_shadows[seat].visible
					and not match_scene._stage._portraits[seat].visible, "an eliminated opponent leaves a silhouette")
		if formerly_eliminated > 0:
			_check(match_scene.challenge.shadow_witnessed, "the first shadow has played")
		if DisplayServer.get_name() != "headless" and total_prize == 900:
			await RenderingServer.frame_post_draw
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--payout-capture="):
					root.get_texture().get_image().save_png(arg.trim_prefix("--payout-capture="))
		_check(view._action.text == "再来一局" and not view._action.disabled, "R15 restart is available")
		view._action.pressed.emit()
		_check(match_scene._snapshot.round == 1 and match_scene._snapshot.health == [4, 4, 4, 4], "R14 normal restart clears state")
		_check(not match_scene._stage._guest_shadows[1].visible and match_scene._stage._portraits[1].visible,
			"a new match seats living guests again")
	print("Main scene verified with victory seed %d and defeat seed %d" % [win_seed, loss_seed])

func _test_clip_recipient_choice(match_scene: Match) -> void:
	var rules := match_scene._rules
	rules.start(match_scene.config, match_scene._match_id, 42)
	rules._state.inventories[0] = [Items.GLOVE, Items.DOUBLE, Items.INSPECT, Items.INSPECT,
		Items.INSPECT, Items.INSPECT, Items.INSPECT, Items.INSPECT]
	rules._state.inventories[1] = [Items.CLIP]
	rules._state.inventories[2] = []
	rules._state.health[3] = 0
	match_scene._snapshot = rules.snapshot()
	match_scene._action_time = 15
	match_scene._refresh()
	var hud := match_scene._view
	_click_table(match_scene, Vector2i(0, 0))
	_click_table(match_scene, Vector2i(0, 0))
	_check(match_scene._glove_targets.has(Vector2i(1, 0)), "glove highlights a clip as a legal target")
	_click_table(match_scene, Vector2i(1, 0))
	_check(rules.snapshot().inventories[1][0] == Items.CLIP, "first clip target click only confirms the selection")
	_click_table(match_scene, Vector2i(1, 0))
	while match_scene._locked:
		await process_frame
	_check(match_scene._gift_tool == Items.CLIP and match_scene._glove_targets.has(Vector2i(0, 1)),
		"a stolen clip immediately opens the gift picker")
	_check(rules.snapshot().inventories[0].size() == 8 and rules.snapshot().inventories[0][0] == Items.CLIP
		and rules.snapshot().inventories[1] == [&""]
		and match_scene._stage._tokens[0][0].texture == hud.definitions()[Items.CLIP].icon,
		"a full inventory retains the stolen clip in the glove slot")
	_click_table(match_scene, Vector2i(0, 1))
	_check(hud._clip_recipients.is_visible_in_tree() and hud._clip_recipients.get_child_count() == 2
		and rules.snapshot().inventories[0].slice(0, 2) == [Items.CLIP, Items.DOUBLE],
		"clip lists both a teammate and an opponent before consuming anything")
	await process_frame
	match_scene.pace = 0.08
	_click_position(hud._clip_recipients.get_child(0).get_global_rect().get_center())
	_check(match_scene._locked, "clip transfer locks input during its animation")
	while match_scene._locked:
		await process_frame
	_check(rules.snapshot().inventories[1] == [Items.DOUBLE] and rules.snapshot().inventories[2].is_empty()
		and rules.snapshot().inventories[0].slice(0, 2) == [&"", &""],
		"selecting the opponent sends the gift to the chosen seat only")
	match_scene.pace = 0.005
	rules._write_slot(0, 0, Items.CLIP)
	rules._write_slot(0, 2, Items.CLIP)
	match_scene._snapshot = rules.snapshot()
	match_scene._refresh()
	_click_table(match_scene, Vector2i(0, 2))
	_check(match_scene._gift_tool == &"", "first table click inspects the clip")
	_click_table(match_scene, Vector2i(0, 2))
	_click_table(match_scene, Vector2i(0, 3))
	hud._clip_recipients.get_child(1).pressed.emit()
	_check(rules.snapshot().inventories[0][0] == Items.CLIP and rules.snapshot().inventories[0][2] == &""
		and rules.snapshot().inventories[2] == [Items.INSPECT], "the selected table clip sends to the teammate")
	match_scene._start(42)
	while match_scene._locked:
		await process_frame

func _test_ward_button_window(match_scene: Match) -> void:
	var rules := match_scene._rules
	rules.start(match_scene.config, match_scene._match_id, 42)
	rules._state.holder = 3
	rules._bomb._fuse = 8
	rules._write_slot(0, 0, Items.WARD)
	rules._write_slot(0, 1, Items.WARD)
	match_scene._snapshot = rules.snapshot()
	match_scene._refresh()
	match_scene.pace = 0.5
	match_scene._resolve_turn()
	await create_timer(0.36).timeout
	_check(match_scene._button_starting and match_scene._view._ward.visible and not match_scene._view._ward.disabled,
		"the ward quick slot is available during button startup")
	match_scene._view._ward.pressed.emit()
	_check(rules.snapshot().wards[0] and rules.snapshot().inventories[0].count(Items.WARD) >= 1
		and not match_scene._queued_ward.is_empty(), "ward commits before the press and queues its animation")
	while match_scene._button_starting:
		await process_frame
	match_scene._request_ward()
	_check(not match_scene._view._ward.visible and rules.snapshot().inventories[0][1] == Items.WARD,
		"the ward quick slot closes when the button presses")
	while match_scene._resolving:
		await process_frame
	_check(rules.snapshot().holder == 0 and not rules.snapshot().wards[0]
		and not match_scene._stage._ward_marks[0].visible,
		"a safe handoff clears the placed ward and its table marker")
	match_scene.pace = 0.005
	match_scene._start(42)

func _test_npc_reacts_to_item(match_scene: Match) -> void:
	var rules := match_scene._rules
	var event_config: Config = match_scene.config.duplicate()
	event_config.item_pool = []
	rules.start(event_config, match_scene._match_id, 42)
	rules._state.health.assign([4, 4, 1, 4])
	for seat in range(1, 4):
		rules._state.inventories[seat].fill(&"")
	rules._write_slot(0, 0, Items.BOOST)
	rules._write_slot(2, 0, Items.WARD)
	rules._bomb.kind = &"chance"
	rules._bomb.ticks = 1
	rules._bomb._probability = 100
	match_scene._npc_traits[1] = Vector4i(100, 50, 50, 0)
	match_scene._snapshot = rules.snapshot()
	match_scene._refresh()
	var triggers: Array[StringName] = []
	var observe_event := func(trigger: StringName) -> void: triggers.append(trigger)
	match_scene.npc_decisions_updated.connect(observe_event)
	_check(not match_scene._snapshot.wards[2] and match_scene._snapshot.landing == 1,
		"the NPC keeps its ward while another seat is at risk")
	_click_table(match_scene, Vector2i(0, 0))
	_click_table(match_scene, Vector2i(0, 0))
	_check(match_scene._snapshot.landing == 2 and match_scene._snapshot.wards[2]
		and triggers == [&"item", &"item"], "changing landing triggers a ward response and each item is evaluated once")
	await match_scene._resolve_turn()
	_check(triggers == [&"item", &"item", &"button_starting", &"blast", &"round"],
		"button, blast and new round trigger separate decisions: %s" % [triggers])
	triggers.clear()
	rules._bomb.kind = &"timed"
	rules._bomb._fuse = 8
	match_scene._snapshot = rules.snapshot()
	await match_scene._resolve_turn()
	_check(triggers == [&"button_starting", &"handoff"],
		"a safe handoff triggers one decision for the receiving turn: %s" % [triggers])
	match_scene.npc_decisions_updated.disconnect(observe_event)
	match_scene._start(42)

func _test_item_details(match_scene: Match) -> void:
	var hud := match_scene._view
	for definition in hud.definitions().values():
		_check(not definition.description.is_empty() and not definition.detailed_description.is_empty()
			and not definition.stacking_note.is_empty(),
			"item has short, detailed and stacking copy: %s" % definition.id)
	match_scene._rules._state.inventories[0] = [Items.DEFLECT]
	match_scene._rules._state.inventories[1] = [Items.WATER]
	match_scene._snapshot = match_scene._rules.snapshot()
	match_scene._refresh()
	_click_table(match_scene, Vector2i(0, 0))
	await process_frame
	_check(hud._detail_button.visible and not hud._detail_body.visible
		and hud._description.text == hud.definitions()[Items.DEFLECT].short_description()
		and hud._description.text.contains("不叠加"),
		"selecting the deflector shows its short description and an expandable control")
	var click := InputEventMouseButton.new()
	click.position = hud._detail_button.get_global_rect().get_center()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click, true)
	click = click.duplicate()
	click.pressed = false
	root.push_input(click, true)
	_check(hud._detail_body.visible and hud._detail_body.text.contains("对手 2")
		and hud._detail_button.text == "收起描述" and match_scene._selected_slot == Vector2i(0, 0)
		and not match_scene._snapshot.deflected and match_scene._snapshot.inventories[0][0] == Items.DEFLECT,
		"clicking the detail control shows the example without consuming the selected item")
	if DisplayServer.get_name() != "headless":
		await create_timer(0.15).timeout
		await RenderingServer.frame_post_draw
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--details-capture="):
				root.get_texture().get_image().save_png(arg.trim_prefix("--details-capture="))
	hud._detail_button.pressed.emit()
	_check(not hud._detail_body.visible and hud._detail_button.text == "详细描述",
		"the same control collapses the details")
	hud._detail_button.pressed.emit()
	_click_table(match_scene, Vector2i(1, 0))
	_check(hud._selection.text == "水瓶" and not hud._detail_body.visible,
		"changing selection collapses the previous details")
	match_scene._clear_selection()

func _test_presentation(match_scene: Match) -> void:
	var stage := match_scene._stage
	for kind: StringName in [&"timed", &"chance"]:
		stage.retire_bomb()
		_check(not stage._bomb.visible, "previous bomb clears before the next reveal")
		stage.reveal_bomb(kind, 1.0)
		_check(stage._bomb_appearing and stage._bomb.modulate.a == 0.0
			and stage._bomb.position.y < stage.BOMB_HEIGHT, "bomb starts low and fades in from the carrier")
		await create_timer(0.58).timeout
		var expected: Texture2D = stage.TIMED_TEXTURE if kind == &"timed" else stage.CHANCE_TEXTURE
		_check(stage._bomb.visible and not stage._bomb_appearing and stage._bomb.texture == expected
			and is_equal_approx(stage._bomb.position.y, stage.BOMB_HEIGHT),
			"bomb reveal settles the correct texture on its carrier")

	match_scene._rules._state.inventories[0] = [Items.GLUE, Items.GLUE]
	match_scene._rules._state.inventories[1] = [Items.INSPECT]
	match_scene._snapshot = match_scene._rules.snapshot()
	match_scene._refresh()
	var portrait: Sprite3D = stage._portraits[1]
	var rest := portrait.position
	var finished := [false]
	_perform_test_item(stage, finished)
	await create_timer(0.16).timeout
	_check(portrait.position.is_equal_approx(rest), "NPC portrait stays at its seat during item use")
	while not finished[0]:
		await process_frame
	_check(portrait.position.is_equal_approx(rest), "NPC portrait keeps its original position after item use")
	await stage.restore_camera(0.15)
	match_scene.pace = 1.0
	match_scene._action_time = match_scene.TURN_TIME
	_click_table(match_scene, Vector2i(0, 0))
	_click_table(match_scene, Vector2i(0, 0))
	_check(match_scene._locked and match_scene._snapshot.inventories[0] == [&"", Items.GLUE],
		"player item animation locks input after a single accepted use")
	await create_timer(1.55).timeout
	_check(not root.get_camera_3d().global_transform.is_equal_approx(stage._camera_home),
		"item action frames the hands and the selected prop")
	_check(not match_scene._view._item_panel.visible, "item playback leaves the description and gesture captions closed")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--item-capture="):
				root.get_texture().get_image().save_png(arg.trim_prefix("--item-capture="))
	_click_table(match_scene, Vector2i(0, 0))
	_click_table(match_scene, Vector2i(0, 0))
	_check(match_scene._snapshot.inventories[0] == [&"", Items.GLUE], "repeated clicks during use do not consume the next copy")
	while match_scene._locked:
		await process_frame
	_check(match_scene._view._activity.text == "本回合炸弹留在原位" and not match_scene._view._detail_button.visible,
		"item impact shows only the resolved effect")
	_check(root.get_camera_3d().global_transform.is_equal_approx(stage._camera_home),
		"item action restores the first-person camera")
	_check(stage._turn_enabled, "player can end the turn after the use animation")
	_check(match_scene._action_time > 4.8 and match_scene._action_time <= Match.AFTER_ITEM_TIME,
		"successful item use starts a fresh five-second action window after its animation")
	match_scene.pace = 0.005
	match_scene._start(42)

func _test_glove_consumes_live_slots(match_scene: Match) -> void:
	var stage := match_scene._stage
	var inventories: Array = match_scene._rules._state.inventories
	for seat in inventories.size():
		var inventory: Array = inventories[seat]
		inventory.resize(Rules.SLOT_COUNT)
		inventory.fill(Items.REVERSE if seat == 0 else Items.INSPECT)
	inventories[0][0] = Items.GLOVE
	match_scene._snapshot = match_scene._rules.snapshot()
	match_scene._refresh()
	match_scene.pace = 0.20
	_click_table(match_scene, Vector2i(0, 0))
	_click_table(match_scene, Vector2i(0, 0))
	var camera := root.get_camera_3d()
	for seat in range(1, inventories.size()):
		for index in range(Rules.SLOT_COUNT):
			var token: Sprite3D = stage._tokens[seat][index]
			var slot := Vector2i(seat, index)
			_check(match_scene._glove_targets.has(slot)
				and match_scene._pick_table_slot(camera.unproject_position(token.global_position)) == slot,
				"glove highlights inventory at %s" % [slot])
	if DisplayServer.get_name() != "headless":
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--glove-capture="):
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(arg.trim_prefix("--glove-capture="))
	var far_token: Sprite3D = stage._tokens[3][7]
	_click_position(camera.unproject_position(far_token.global_position))
	_check(not match_scene._locked and stage._slot_lock == Vector2i(3, 7),
		"glove target shows its confirmation before starting playback")
	_click_position(camera.unproject_position(far_token.global_position))
	_check(match_scene._locked, "glove plays through the normal input lock")
	var deadline := Time.get_ticks_msec() + 5000
	while match_scene._locked and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not match_scene._locked and stage._turn_enabled,
		"glove recovers input after the slot clears its texture")
	_check(stage._tokens[0][0].texture == null and stage._tokens[3][7].texture == null
		and stage._tokens[0][1].texture != null and stage._tokens[3][6].texture != null,
		"glove clears only the two consumed sprites")
	_check(match_scene._snapshot.inventories[0].count(Items.REVERSE) == Rules.SLOT_COUNT - 1
		and match_scene._snapshot.inventories[3][7] == &""
		and match_scene._snapshot.inventories[3].count(Items.INSPECT) == Rules.SLOT_COUNT - 1
		and match_scene._view._reading.visible, "glove applies the selected duplicate and shows the private result")
	_check(root.get_camera_3d().global_transform.is_equal_approx(stage._camera_home),
		"glove restores the camera after the stolen item finishes")
	match_scene.pace = 0.005
	match_scene._start(42)

func _test_item_performances(match_scene: Match) -> void:
	var stage := match_scene._stage
	var view := match_scene._rules.snapshot()
	var presentation_items := match_scene.config.item_pool.duplicate()
	presentation_items.append(Items.BLOCK)
	for item in presentation_items:
		var source := Vector2i(0, 1)
		var target := Vector2i(-1, -1)
		var event := {"seat": 0, "item": item}
		view.inventories[0] = [&"", item]
		if item == Items.GLOVE:
			target = Vector2i(1, 0)
			event["stolen"] = Items.WATER
			view.inventories[1] = [Items.WATER]
		stage.show_state(view, match_scene._definitions, 0.0)
		var touches: Array[Vector2i] = []
		var cues: Array[StringName] = []
		var impacts: Array[bool] = []
		await stage.play_item_action(event, source, target, 0.065, touches.append, cues.append,
			func() -> void: impacts.append(true))
		var expected_slots := [source, target] if item == Items.GLOVE else [source]
		var expected_cues := [item, Items.WATER] if item == Items.GLOVE else [item]
		_check(touches == expected_slots and cues == expected_cues and impacts.size() == 1,
			"item animation reaches its events exactly once: %s" % item)
		_check(root.get_camera_3d().global_transform.is_equal_approx(stage._camera_home),
			"item animation returns to the table: %s" % item)

func _perform_test_item(stage: Node3D, finished: Array) -> void:
	await stage.play_item_action({"seat": 1, "item": Items.INSPECT},
		Vector2i(1, 0), Vector2i(-1, -1), 1.0,
		func(_slot: Vector2i) -> void: pass,
		func(_item: StringName) -> void: pass,
		func() -> void: pass)
	finished[0] = true

func _test_table_mechanics(match_scene: Match) -> void:
	var stage := match_scene._stage
	_check(stage._seat_dividers.get_child_count() == 4 and not stage._table.has_node("SeatRails"),
		"four continuous corner dividers and no stationary tracks between seats")
	for divider: Sprite3D in stage._seat_dividers.get_children():
		var half_length := divider.texture.get_width() * divider.pixel_size * 0.5
		var endpoint := divider.position + divider.basis.x * half_length
		var disk_center: Vector3 = stage.DISK_CENTER
		_check(is_equal_approx(Vector2(endpoint.x - disk_center.x, endpoint.z - disk_center.z).length(),
			stage.DISK_RIM_RADIUS), "each corner divider reaches the turntable rim")
	_check(stage._dock_rail.get_parent() == stage._wheel and is_equal_approx(
		stage._dock_rail.position.z + stage._dock_rail.scale.z, stage._stop_radius(0) + 0.12),
		"the single rail reaches the opening holder")
	var slot := Vector2i(0, 0)
	var piston: Node3D = stage._pistons[0][0]
	var token: Sprite3D = stage._tokens[0][0]
	var view := match_scene._rules.snapshot()
	view.inventories[0] = []
	stage.show_state(view, match_scene._definitions, 0.0)
	_check(not token.visible and piston.position.y < 0.0, "empty table pocket rests below felt")
	view.inventories[0] = [Items.REVERSE]
	stage.show_state(view, match_scene._definitions, 1.0)
	_check(not token.visible and piston.position.y < -0.4, "dealt item starts below the table")
	await stage._inventory_moves[slot].finished
	_check(token.visible and is_zero_approx(piston.position.y), "piston delivers an upright item to the felt")
	stage.consume_slot(slot)
	stage.show_state(view, match_scene._definitions, 1.0)
	_check(token.visible and stage._inventory_moves.has(slot), "using a copy lowers the piston even with an identical replacement")
	await stage._inventory_moves[slot].finished
	_check(token.visible and is_zero_approx(piston.position.y), "replacement rises after the consumed copy")
	view.inventories[0] = []
	stage.show_state(view, match_scene._definitions, 1.0)
	await stage._inventory_moves[slot].finished
	_check(not token.visible and piston.position.y < 0.0, "used item leaves an empty pocket")

	await stage.play_motion(0, [1, 2], 1, 0.2)
	_check(stage._wheel_seat == 2 and is_equal_approx(absf(stage._wheel.rotation.y), PI),
		"forward wheel follows both steps")
	var at_rest: Vector3 = stage._bomb.global_position
	await stage.play_motion(2, [], -1, 0.2)
	_check(stage._bomb.global_position.is_equal_approx(at_rest), "glue leaves the wheel and bomb in place")
	stage.play_motion(2, [0], -1, 1.0)
	await create_timer(0.18).timeout
	_check(stage._carrier.position.z < stage._stop_radius(2) and stage._wheel_seat == 2,
		"the bomb retracts into the turntable before rotating")
	await create_timer(0.50).timeout
	_check(stage._bomb.global_position.x < -0.2, "reverse wheel passes the skipped seat on the correct side")
	await create_timer(1.27).timeout
	_check(stage._wheel_seat == 0 and is_equal_approx(stage._carrier.position.z, stage._stop_radius(0)),
		"the shuttle delivers the bomb directly in front of the receiving seat")
	stage.press_turn_button(0, 1.0, func() -> void: pass)
	await create_timer(0.38).timeout
	_check(stage._turn_buttons[0].texture == stage.TURN_BUTTON and not root.get_camera_3d().global_transform.is_equal_approx(stage._camera_home),
		"the button enters close-up before it presses")
	await create_timer(0.69).timeout
	_check(stage._turn_buttons[0].texture == stage.TURN_BUTTON_DOWN, "the button presses after one second")
	await create_timer(0.90).timeout
	await stage.focus_holder(1, 0.5)
	_check(not root.get_camera_3d().global_transform.is_equal_approx(stage._camera_home),
		"an idle NPC holding the bomb gets its own framing")
	if DisplayServer.get_name() != "headless":
		await stage.focus_holder(3, 0.5)
		stage.show_action_time("对手 3 · 12 秒")
		var counter_center := root.get_camera_3d().unproject_position(stage._counter_time.global_position)
		_check(root.get_visible_rect().grow(-56).has_point(counter_center),
			"R38 right-side NPC framing keeps the action clock on screen")
		await RenderingServer.frame_post_draw
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--holder-capture="):
				root.get_texture().get_image().save_png(arg.trim_prefix("--holder-capture="))
	await stage.restore_camera(0.20)

func _test_audio_buses(match_scene: Match) -> void:
	var music_bus: int = AudioServer.get_bus_index(&"Music")
	var sfx_bus: int = AudioServer.get_bus_index(&"SFX")
	_check(music_bus >= 0 and sfx_bus >= 0, "separate music and effects buses")
	if music_bus < 0 or sfx_bus < 0:
		return
	var music_capture := AudioEffectCapture.new()
	var sfx_capture := AudioEffectCapture.new()
	AudioServer.add_bus_effect(music_bus, music_capture)
	AudioServer.add_bus_effect(sfx_bus, sfx_capture)
	var music: AudioStreamPlayer = match_scene._audio.get_node("Music")
	var stream := music.stream as AudioStreamOggVorbis
	_check(music.playing and stream != null and stream.loop, "score plays and loops")
	match_scene._audio.select_item(Items.REVERSE)
	match_scene._audio.use_item(Items.INSPECT, true)
	await create_timer(0.30).timeout
	_check(_capture_has_signal(music_capture), "music reaches its mixer bus")
	_check(_capture_has_signal(sfx_capture), "effects reach their mixer bus")
	AudioServer.remove_bus_effect(music_bus, AudioServer.get_bus_effect_count(music_bus) - 1)
	AudioServer.remove_bus_effect(sfx_bus, AudioServer.get_bus_effect_count(sfx_bus) - 1)

func _capture_has_signal(capture: AudioEffectCapture) -> bool:
	var frames := capture.get_buffer(capture.get_frames_available())
	for frame in frames:
		if absf(frame.x) > 0.001 or absf(frame.y) > 0.001:
			return true
	return false

func _check_full_table_icons(match_scene: Match, label: String) -> void:
	var stage := match_scene._stage
	var camera := root.get_camera_3d()
	var icon_bounds: Dictionary[Vector2i, Rect2] = {}
	for seat in stage._tokens.size():
		for index in stage._tokens[seat].size():
			var token: Sprite3D = stage._tokens[seat][index]
			if not token.is_visible_in_tree():
				continue
			var slot := Vector2i(seat, index)
			var half_size := token.get_item_rect().size * token.pixel_size * 0.5
			var center := token.global_position
			var bounds := Rect2(camera.unproject_position(center), Vector2.ZERO)
			for x: float in [-half_size.x, half_size.x]:
				bounds = bounds.expand(camera.unproject_position(center + Vector3(x, -half_size.y, 0)))
				bounds = bounds.expand(camera.unproject_position(center + Vector3(x, half_size.y + stage.SELECTED_LIFT, 0)))
			for other in icon_bounds:
				_check(not bounds.intersects(icon_bounds[other]), "%s icons %s and %s do not overlap" % [label, slot, other])
			icon_bounds[slot] = bounds
			var pointer := camera.unproject_position(center)
			_check(stage.pick_slot(pointer) == slot and not stage.point_at_turn_button(pointer),
				"%s visible icon %s picks its own slot" % [label, slot])

func _click_table(match_scene: Match, slot: Vector2i) -> void:
	var cell: Node3D = match_scene._stage._cells[slot.x][slot.y]
	_click_position(root.get_camera_3d().unproject_position(cell.global_position))

func _press_turn_button(match_scene: Match) -> void:
	var button := match_scene._stage._turn_buttons[0]
	_click_position(root.get_camera_3d().unproject_position(button.global_position))

func _click_position(at: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = at
	click.pressed = true
	root.push_input(click, true)
	click = click.duplicate()
	click.pressed = false
	root.push_input(click, true)

func _test_npc_strategy() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.mode = Config.Mode.DUEL
	config.bomb_selection = Config.BombSelection.CHANCE
	rules.start(config, 1, 47)
	rules._state.holder = 1
	rules._state.health.assign([2, 4])
	rules._state.inventories[0].fill(&"")
	rules._state.inventories[1] = [Items.DOUBLE, Items.INSPECT]
	var aggressive := Vector4i(0, 100, 0, 100)
	var rational := Vector4i(100, 100, 0, 50)
	rules._state.health[0] = 3
	_check(Npc.choose(rules.snapshot(), -1, aggressive).is_empty(),
		"NPC saves stamp for an opening check that only adds ordinary damage")
	rules._state.health[0] = 2
	_check(Npc.choose(rules.snapshot(), -1, rational).get("item") == Items.DOUBLE,
		"NPC can use an opening stamp when it creates a knockout chance")
	rules._bomb.ticks = 1
	_check(Npc.choose(rules.snapshot(), 95, rational).get("item") == Items.DOUBLE,
		"the stamp secures a likely knockout")
	rules._state.asleep[0] = 1
	_check(Npc.choose(rules.snapshot(), 95, rational).is_empty(), "immune target gives no stamp benefit")
	rules._state.asleep[0] = 0
	rules._state.healing = true
	rules._state.health[0] = 4
	_check(Npc.choose(rules.snapshot(), 95, rational).is_empty(), "full-health target gives no healing benefit")
	rules._state.healing = false
	rules._bomb.protected = true
	_check(Npc.choose(rules.snapshot(), -1, rational).is_empty(), "protected turn preserves the stamp")
	rules._bomb.protected = false
	rules._bomb.ticks = 0
	rules._state.health[1] = 1
	var cautious := Vector4i(100, 50, 0, 0)
	rules._state.inventories[1] = [Items.WATER, Items.SLEEP]
	_check(Npc.choose(rules.snapshot(), -1, cautious).get("item") == Items.WATER,
		"NPC can prefer water when both protect a likely return hit")
	rules._state.inventories[1] = [Items.SLEEP]
	_check(Npc.choose(rules.snapshot(), -1, cautious).get("item") == Items.SLEEP,
		"NPC can choose sleep to cover a likely return hit")
	rules._state.inventories[1] = [Items.GLOVE]
	rules._state.inventories[0] = [Items.SLEEP, Items.WATER]
	rules._state.water_next = true
	_check(Npc.choose(rules.snapshot(), -1, cautious).is_empty(), "scheduled water excludes stolen sleep")
	rules._state.water_next = false
	rules._state.sleep_pending = 1
	_check(Npc.choose(rules.snapshot(), -1, cautious).is_empty(), "pending sleep excludes stolen water")
	rules._state.sleep_pending = 0
	rules._state.inventories[1] = [Items.WATER, Items.SLEEP]
	rules._bomb.ticks = 4
	_check(Npc.choose(rules.snapshot(), 100, cautious).is_empty(), "NPC saves both defenses when bomb explodes now")
	rules._state.health[0] = 3
	rules._state.inventories[1] = [Items.DOUBLE]
	var bold := Vector4i(100, 100, 0, 100)
	var passive := Vector4i(100, 0, 0, 100)
	_check(Npc.choose(rules.snapshot(), 30, bold).get("item") == Items.DOUBLE
		and Npc.choose(rules.snapshot(), 30, passive).is_empty(), "aggression raises the value of extra damage")
	rules._state.health[0] = 2
	rules._state.inventories[1] = [Items.DOUBLE, Items.INSPECT]
	rules._bomb.kind = &"timed"
	rules._bomb.ticks = 1
	var careful_reader := Vector4i(100, 0, 0, 0)
	var timed_samples := Npc._risk_samples(rules.snapshot(), -1)
	_check(timed_samples.size() == 2 and timed_samples[0].x == 0.0
		and is_equal_approx(timed_samples[0].y, 0.5),
		"the same zero-percent reading groups all matching fuse lengths")
	_check(Npc.choose(rules.snapshot(), -1, careful_reader).get("item") == Items.INSPECT
		and Npc.choose(rules.snapshot(), -1, passive).get("item") != Items.INSPECT,
		"caution favors useful private information")
	rules._bomb.kind = &"chance"
	rules._state.inventories[1] = [Items.WATER, Items.SLEEP, Items.DOUBLE]
	rules._bomb.ticks = 1
	var options := rules.snapshot()
	var impulsive := Vector4i(0, 100, 0, 0)
	var deliberate := Vector4i(100, 100, 0, 0)
	var best := Npc.choose(options, 35, deliberate)
	var different := false
	var reproducible := true
	for seed in range(12):
		var action := Npc.choose(options, 35, impulsive, Npc.decision_rng(seed))
		different = different or action != best
		reproducible = reproducible and action == Npc.choose(options, 35, impulsive, Npc.decision_rng(seed))
	_check(different and reproducible, "low rationality can choose another useful action reproducibly")
	config.mode = Config.Mode.TEAM
	rules.start(config, 1, 47)
	rules._state.holder = 1
	rules._state.health.assign([1, 2, 2, 2])
	rules._state.holder = 2
	rules._state.deflected = true
	rules._state.inventories[2] = [Items.HEAL]
	rules._bomb.ticks = 5
	var projected := Npc._project(rules.snapshot())
	_check(Npc._impact(projected, rules.snapshot(), 0, 1, true, Vector3(1, 1, 1))
		> Npc._impact(projected, rules.snapshot(), 0, 1, true, Vector3(1, 0, 1)), "mercy increases healing value for a low-health teammate")
	_check(Npc._impact(projected, rules.snapshot(), 1, 1, true, Vector3(1, 1, 1)) < 0,
		"2v2 policy sees healing the enemy as a cost")
	rules._state.holder = 1
	rules._state.deflected = false
	rules._state.health.assign([1, 4, 4, 0])
	rules._state.landlord = 0
	rules._state.inventories[1] = [Items.DEFLECT]
	var bold_self_hit := Npc._impact(Npc._project(rules.snapshot()), rules.snapshot(), 1, 1, false, Vector3(1, 0, 0.85))
	var cautious_self_hit := Npc._impact(Npc._project(rules.snapshot()), rules.snapshot(), 1, 1, false, Vector3(1, 0, 3.8))
	_check(bold_self_hit > cautious_self_hit, "risk tolerance reduces the penalty for self-harm")
	rules._state.health[3] = 0
	rules._state.health[2] = 0
	rules._state.water_next = true
	rules._state.inventories[1] = [Items.SLEEP]
	_check(Npc.choose(rules.snapshot(), -1, cautious).is_empty(), "2v2 final two also avoid redundant defense")
	_check(config.traits_for_match(47) == config.traits_for_match(47), "seeded profiles are reproducible")

	rules.start(config, 1, 47)
	rules._state.holder = 1
	rules._state.health.assign([2, 4, 4, 4])
	for seat in [0, 2, 3]:
		rules._state.inventories[seat].fill(&"")
	rules._state.inventories[1] = [Items.BOOST, Items.DOUBLE]
	_check(Npc.choose(rules.snapshot(), 100, passive).is_empty(),
		"one boost cannot reach the vulnerable opponent and ordinary extra damage does not pay off")
	rules._state.inventories[1] = [Items.BOOST, Items.BOOST, Items.DOUBLE]
	rules._bomb.ticks = 1
	var initial_view := rules.snapshot()
	_check(Npc.choose(initial_view, 100, passive).is_empty(),
		"a passive NPC saves the combo when eliminating an opponent would give their teammate eight HP")
	var action := Npc.choose(initial_view, 100, rational)
	_check(rules.snapshot() == initial_view, "searching all item orders leaves the live match unchanged")
	var used_count := 0
	for step in 3:
		if action.is_empty():
			break
		var used := rules.use_item(1, initial_view.turn_id, 1, action.item)
		_check(not used.is_empty(), "each step selected by the search is legal on the live table")
		used_count += 1
		action = Npc.choose(rules.snapshot(), 100, rational)
	_check(used_count == 3 and action.is_empty() and rules.snapshot().landing == 0 and rules.snapshot().blast_amount == 2,
		"the NPC can use two separate boosts and a stamp to reach and finish a vulnerable opponent")

	config.item_pool = []
	rules.start(config, 1, 47)
	rules._state.health[3] = 2
	rules._write_slot(1, 0, Items.CLIP)
	rules._write_slot(1, 1, Items.WARD)
	var traits: Array[Vector4i] = [Vector4i(100, 100, 50, 50), rational, rational]
	var rng := Npc.decision_rng(47)
	var plan := Npc.plan_event(rules, rules.snapshot(), traits, rng, -1, false)
	_check(plan.reaction.get("item") != Items.CLIP, "the non-holder cannot use the clip")
	plan = Npc.plan_event(rules, rules.snapshot(), traits, rng, -1, true)
	_check(plan.reaction.is_empty(), "the non-holder cannot start a clip transfer when the turn is closing")

func _test_npc_transfer_forecast() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.bomb_selection = Config.BombSelection.CHANCE
	config.minimum_deal = 0
	config.maximum_deal = 0
	config.set_pool_item(Config.Mode.TEAM, false, Items.POT, true)
	var giver := Vector4i(100, 100, 100, 50)
	var teammate := Vector4i(100, 100, 0, 0)
	var traits: Array[Vector4i] = [giver, teammate, teammate]
	rules.start(config, 1, 47)
	rules._state.holder = 1
	rules._state.health.assign([4, 4, 2, 4])
	rules._state.inventories[1] = [Items.CLIP, Items.BOOST]
	rules._state.inventories[3] = [Items.BOOST, Items.DOUBLE, &""]
	rules._state.extra_steps = 1
	var view := rules.snapshot()
	var plan := Npc.plan_event(rules, view, traits, Npc.decision_rng(10), 0, false)
	_check(plan.holder.get("item") == Items.CLIP and plan.holder.get("gift_slot") == 1 and plan.holder.get("recipient") == 3
		and rules.snapshot() == view, "clip spots a teammate's extra-boost and stamp combo without touching the live table")
	rules._write_slot(2, 0, Items.WARD)
	plan = Npc.plan_event(rules, rules.snapshot(), traits, Npc.decision_rng(10), 0, false)
	_check(plan.holder.get("item") != Items.CLIP, "an enemy ward that stops the combo makes the clip transfer unprofitable")
	rules._write_slot(2, 0, &"")
	rules._state.inventories[1] = [Items.POT, Items.BOOST]
	var action := Npc.choose(rules.snapshot(), 0, giver)
	_check(action.get("item") == Items.POT and action.get("gift_slot") == 1,
		"pot gives a second boost to the teammate who can combine it with a stamp")
	config.mode = Config.Mode.DUEL
	rules.start(config, 1, 47)
	rules._state.holder = 1
	rules._state.health.assign([4, 2])
	rules._state.inventories[1] = [Items.WATER]
	var bold := Vector4i(100, 100, 0, 100)
	_check(Npc.choose(rules.snapshot(), 0, bold).is_empty(), "bold NPC accepts ordinary return damage")
	rules._write_slot(0, 0, Items.DOUBLE)
	_check(Npc.choose(rules.snapshot(), 0, bold).get("item") == Items.WATER,
		"NPC protects against the enemy's lethal stamp on the next turn")

func _test_npc_forecast_uses_own_traits() -> void:
	var rules := Rules.new()
	var config := Config.new()
	config.bomb_selection = Config.BombSelection.CHANCE
	config.minimum_deal = 0
	config.maximum_deal = 0
	rules.start(config, 1, 47)
	rules._state.holder = 1
	rules._state.health[2] = 1
	rules._write_slot(1, 0, Items.DOUBLE)
	rules._write_slot(2, 0, Items.WARD)
	var cautious := Vector4i(100, 100, 0, 0)
	var bold := Vector4i(100, 100, 0, 100)
	var profiles: Array[Vector4i] = [cautious, cautious, bold]
	var view := rules.snapshot()
	var cautious_defender := Npc.plan_event(rules, view, profiles, Npc.decision_rng(10), -1, false)
	profiles[1] = bold
	var bold_defender := Npc.plan_event(rules, view, profiles, Npc.decision_rng(10), -1, false)
	_check(cautious_defender.holder == bold_defender.holder,
		"changing a defender's private traits leaves the holder's decision unchanged")
	_check(cautious_defender.reaction.get("item") == Items.WARD and bold_defender.reaction.is_empty(),
		"the defender's actual decision still uses their own traits")
	var state := Npc._project(view)
	var defender_risk := Npc._mean_risk(Npc._risk_samples(view, -1))
	var cautious_forecast := Npc._forecast_context(view, 1, cautious)
	var bold_forecast := Npc._forecast_context(view, 1, bold)
	_check(Npc._forecast_ward(state, cautious_forecast, 2, defender_risk).wards[2]
		and not Npc._forecast_ward(state, bold_forecast, 2, defender_risk).wards[2],
		"the forecast uses the decision maker's own defensive threshold")

func _simulate(match_seed: int, config: Config) -> StringName:
	var rules := Rules.new()
	rules.start(config, 8, match_seed)
	var traits := config.traits_for_match(match_seed)
	var rng := Npc.decision_rng(match_seed)
	for turn in range(240):
		var view: Dictionary = rules.snapshot()
		var actor: int = view.holder
		var reading: int = -1
		var plan := _simulate_npc_event(rules, traits, rng, reading, false)
		if turn == 0 and actor == 0 and view.inventories[0].has(Items.INSPECT):
			rules.use_item(8, view.turn_id, actor, Items.INSPECT)
			plan = _simulate_npc_event(rules, traits, rng, reading, false)
		while not plan.holder.is_empty():
			var action: Dictionary = plan.holder
			if action.has("discard_slot"):
				if rules.discard_npc_item(8, view.turn_id, actor, action.discard_slot).is_empty():
					break
			elif action.item in [Items.POT, Items.CLIP]:
				if rules.gift_item(8, view.turn_id, actor, action.item, action.gift_slot, action.get("recipient", -1)).is_empty():
					break
			else:
				var used := rules.use_item(8, view.turn_id, actor, action.item, action.get("target", -1), action.get("stolen", &""))
				if used.is_empty():
					break
				reading = used.get("private_reading", reading)
			plan = _simulate_npc_event(rules, traits, rng, reading, false)
		_simulate_npc_event(rules, traits, rng, reading, true)
		rules.end_turn(8, view.turn_id, actor)
		var outcome: StringName = rules.snapshot().outcome
		if outcome != &"":
			return outcome
	return &""

func _simulate_npc_event(rules: Rules, traits: Array[Vector4i], rng: RandomNumberGenerator,
		reading: int, closing: bool) -> Dictionary:
	while true:
		var view := rules.snapshot()
		var plan := Npc.plan_event(rules, view, traits, rng, reading, closing)
		var action: Dictionary = plan.reaction
		if action.is_empty():
			return plan
		if action.item == Items.WARD:
			rules.place_ward(view.match_id, view.turn_id, action.seat)
		else:
			rules.gift_item(view.match_id, view.turn_id, action.seat, action.item, action.gift_slot)
	return {}

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)
