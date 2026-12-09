extends RefCounted

const Config = preload("res://scripts/data/match_config.gd")
const State = preload("res://scripts/rules/match_state.gd")
const Ring = preload("res://scripts/rules/seat_ring.gd")
const Bomb = preload("res://scripts/rules/bomb_rules.gd")
const Items = preload("res://scripts/rules/item_rules.gd")
const PLAYER: int = 0
const SLOT_COUNT: int = 8
const EMPTY_SLOT: StringName = &""
const HEALTH_LIMIT := 6
const PROMOTED_LANDLORD_HEALTH_LIMIT := 8

var _state: State
var _bomb: Bomb
var _config: Config
var _match_id: int
var _slot_versions: Dictionary[Vector2i, int] = {}
var _last_npc_discard_turn := -1
var _bomb_rng := RandomNumberGenerator.new()
var _deal_rng := RandomNumberGenerator.new()
var _last_phase: Config.Mode = Config.Mode.TEAM

func start(config: Config, match_id: int, match_seed: int, landlord: int = 0) -> Dictionary:
	_config = config
	_match_id = match_id
	_slot_versions.clear()
	_last_npc_discard_turn = -1
	var seed_source := RandomNumberGenerator.new()
	seed_source.seed = match_seed
	_bomb_rng.seed = seed_source.randi()
	_deal_rng.seed = seed_source.randi()
	_state = State.new()
	_bomb = Bomb.new()
	if config.mode == Config.Mode.LANDLORD:
		_state.landlord = landlord
		_state.starter = landlord
	for seat in range(config.seat_count()):
		_state.health.append(config.initial_health(seat, _state.landlord))
		_state.asleep.append(0)
		_state.wards.append(false)
		var slots: Array[StringName] = []
		slots.resize(SLOT_COUNT)
		slots.fill(EMPTY_SLOT)
		if seat == _state.landlord:
			slots.append(Items.BLOCK if config.item_enabled(Config.Mode.LANDLORD, true, Items.BLOCK) else EMPTY_SLOT)
		_state.inventories.append(slots)
	_last_phase = _phase()
	return _start_round(false)

func snapshot() -> Dictionary:
	var health_limits: Array[int] = []
	for seat in _state.health.size():
		health_limits.append(_health_limit(seat))
	return {
		"match_id": _match_id, "turn_id": _state.turn_id, "round": _state.round_number,
		"holder": _state.holder, "direction": _state.direction, "outcome": _state.outcome,
		"health": _state.health.duplicate(), "inventories": _state.inventories.duplicate(true),
		"landing": _landing(), "glued": _state.glue, "extra_steps": _state.extra_steps,
		"bomb": _bomb.kind, "ticks": _bomb.ticks, "living": _bomb.living_at_start,
		"fuse_delay": _bomb.delays,
		"asleep": _state.asleep.duplicate(), "legal_items": _legal_items(),
		"water_next": _state.water_next, "protected": _bomb.protected,
		"blast_amount": _state.blast_amount, "deflected": _state.deflected,
		"healing": _state.healing, "recovery_blocked": _state.recovery_blocked,
		"sleep_pending": _state.sleep_pending, "max_health": health_limits.max(),
		"mode": _phase(), "landlord": _state.landlord, "health_limits": health_limits,
		"landlord_potion": _config.item_enabled(Config.Mode.LANDLORD, true, Items.BLOCK), "opening_mode": _config.mode, "inventory_limit": _config.inventory_limit,
		"item_overrides": _config.item_overrides.duplicate(true),
		"wards": _state.wards.duplicate(), "ward_used": _state.ward_used_this_turn,
		"stolen_clip_slot": _state.stolen_clip_slot,
	}

# Only the designated replacement host receives the referee's hidden state.
func checkpoint() -> Dictionary:
	var state := {}
	for field in ["health", "inventories", "outcome", "round_number", "turn_id", "starter", "holder",
			"landlord", "direction", "extra_steps", "glue", "asleep", "water_next", "blast_amount", "deflected",
			"sleep_pending", "healing", "recovery_blocked", "wards", "ward_used_this_turn", "stolen_clip_slot"]:
		state[field] = _state.get(field)
	var bomb := {}
	for field in ["kind", "ticks", "living_at_start", "protected", "delays", "_fuse", "_probability"]:
		bomb[field] = _bomb.get(field)
	return {"state": state, "bomb": bomb, "versions": _slot_versions, "last_discard": _last_npc_discard_turn,
		"bomb_rng": _bomb_rng.state, "deal_rng": _deal_rng.state, "match_id": _match_id}

func restore_checkpoint(config: Config, data: Dictionary) -> void:
	_config = config
	_match_id = data.match_id
	_state = State.new()
	for field: String in data.state:
		_state.set(field, data.state[field])
	_bomb = Bomb.new()
	for field: String in data.bomb:
		_bomb.set(field, data.bomb[field])
	_slot_versions.assign(data.versions)
	_last_npc_discard_turn = data.last_discard
	_bomb_rng.state = data.bomb_rng
	_deal_rng.state = data.deal_rng
	_last_phase = _phase()

func _phase() -> Config.Mode:
	var living := _state.living_count()
	if living <= 2:
		return Config.Mode.DUEL
	return Config.Mode.LANDLORD if _state.landlord >= 0 else _config.mode

func _side(seat: int) -> int:
	return Config.side_for(Config.Mode.LANDLORD if _state.landlord >= 0 else _config.mode, seat, _state.landlord)

func _health_limit(seat: int) -> int:
	if _config.mode == Config.Mode.TEAM and seat == _state.landlord:
		return PROMOTED_LANDLORD_HEALTH_LIMIT
	return _config.health_cap()

func can_place_ward(actor: int) -> bool:
	return (_state.outcome == &"" and actor >= 0 and actor < _state.health.size()
		and _state.health[actor] > 0 and _state.asleep[actor] == 0 and actor != _state.holder
		and not _state.ward_used_this_turn and not _state.wards[actor]
		and _state.inventories[actor].has(Items.WARD))

func place_ward(match_id: int, turn_id: int, actor: int) -> Dictionary:
	if match_id != _match_id or turn_id != _state.turn_id or not can_place_ward(actor):
		return {}
	var slot: int = _state.inventories[actor].find(Items.WARD)
	_write_slot(actor, slot, EMPTY_SLOT)
	_state.wards[actor] = true
	_state.ward_used_this_turn = true
	return {"seat": actor, "source_slot": slot}

func gift_options(actor: int, tool: StringName) -> Array[int]:
	var options: Array[int] = []
	if tool == Items.CLIP:
		var choices := clip_options(actor)
		var target := _preferred_clip_recipient(actor, choices)
		for slot: int in choices:
			if target in choices[slot]:
				options.append(slot)
		return options
	if _state.outcome != &"" or actor < 0 or actor >= _state.health.size() or _state.health[actor] <= 0 or _state.asleep[actor] > 0:
		return options
	var inventory: Array = _state.inventories[actor]
	var target := gift_recipient(actor, tool)
	if not inventory.has(tool) or target < 0:
		return options
	for index in mini(inventory.size(), SLOT_COUNT):
		var item: StringName = inventory[index]
		if item != EMPTY_SLOT and item != tool and _allowed_item(target, item):
			options.append(index)
	return options

func gift_recipient(actor: int, tool: StringName) -> int:
	if tool == Items.CLIP:
		return _preferred_clip_recipient(actor, clip_options(actor))
	if tool != Items.POT or actor != _state.holder or not _allowed_item(actor, tool):
		return -1
	for step in range(1, _state.health.size()):
		var seat := posmod(actor + step * _state.direction, _state.health.size())
		if _state.health[seat] <= 0 or _side(seat) != _side(actor):
			continue
		var slots: Array = _state.inventories[seat].slice(0, SLOT_COUNT)
		if slots.size() - slots.count(EMPTY_SLOT) < _config.inventory_limit:
			return seat
	return -1

func clip_options(actor: int) -> Dictionary:
	var choices := {}
	if _state.outcome != &"" or actor not in range(_state.health.size()) or _state.health[actor] <= 0 or _state.asleep[actor] > 0:
		return choices
	if actor != _state.holder:
		return choices
	var inventory: Array = _state.inventories[actor]
	if not inventory.has(Items.CLIP) or (_state.stolen_clip_slot < 0 and not _allowed_item(actor, Items.CLIP)):
		return choices
	var recipients: Array[int] = []
	for seat in _state.health.size():
		if seat == actor or _state.health[seat] <= 0:
			continue
		var slots: Array = _state.inventories[seat].slice(0, SLOT_COUNT)
		if slots.size() - slots.count(EMPTY_SLOT) < _config.inventory_limit:
			recipients.append(seat)
	for slot in mini(inventory.size(), SLOT_COUNT):
		var item: StringName = inventory[slot]
		if item == EMPTY_SLOT or item == Items.CLIP:
			continue
		var targets := recipients.filter(func(seat: int) -> bool:
			if item == Items.WATER and seat == _state.landlord:
				return true
			return Config.item_restriction(_phase(), seat == _state.landlord, item).is_empty())
		if not targets.is_empty():
			choices[slot] = targets
	return choices

func _preferred_clip_recipient(actor: int, choices: Dictionary) -> int:
	var first := -1
	for targets: Array in choices.values():
		for seat: int in targets:
			if _side(actor) == _side(seat):
				return seat
			if first == -1:
				first = seat
	return first

func gift_item(match_id: int, turn_id: int, actor: int, tool: StringName, gift_slot: int,
		chosen_seat: int = -1, tool_slot: int = -1) -> Dictionary:
	if match_id != _match_id or turn_id != _state.turn_id:
		return {}
	var target: int
	if tool == Items.CLIP:
		if _state.stolen_clip_slot >= 0:
			tool_slot = _state.stolen_clip_slot
		var choices := clip_options(actor)
		target = chosen_seat if chosen_seat >= 0 else _preferred_clip_recipient(actor, choices)
		if target not in choices.get(gift_slot, []):
			return {}
	else:
		if not gift_options(actor, tool).has(gift_slot):
			return {}
		target = gift_recipient(actor, tool)
	var source_slot := _find_item(_state.inventories[actor], tool, tool_slot)
	if source_slot < 0:
		return {}
	var item: StringName = _state.inventories[actor][gift_slot]
	var target_slot: int = _state.inventories[target].find(EMPTY_SLOT)
	if target_slot < 0:
		target_slot = _state.inventories[target].size()
	_write_slot(actor, source_slot, EMPTY_SLOT)
	_write_slot(actor, gift_slot, EMPTY_SLOT)
	_write_slot(target, target_slot, item)
	return {"seat": actor, "source_slot": source_slot, "item": tool, "gift": item,
		"gift_slot": gift_slot, "target": target, "target_slot": target_slot}

func use_item(match_id: int, turn_id: int, actor: int, item: StringName,
		target: int = -1, stolen: StringName = &"", source_slot: int = -1,
		target_slot: int = -1) -> Dictionary:
	if item == EMPTY_SLOT or not _accepts(match_id, turn_id, actor) or _state.asleep[actor] > 0:
		return {}
	var inventory: Array = _state.inventories[actor]
	var item_index: int = _find_item(inventory, item, source_slot)
	if item_index < 0:
		return {}
	var effect: StringName = item
	var event := {"kind": &"used", "seat": actor, "item": item, "source_slot": item_index}
	if item == Items.GLOVE:
		if not _allowed_item(actor, item):
			return {}
		var stolen_index := _stealable_slot(actor, target, stolen, target_slot)
		if stolen_index < 0:
			return {}
		_write_slot(target, stolen_index, EMPTY_SLOT)
		effect = stolen
		event["target"] = target
		event["stolen"] = stolen
		event["target_slot"] = stolen_index
	elif not _can_apply(actor, item):
		return {}
	if effect not in [Items.WARD, Items.CLIP]:
		Items.apply(_state, effect)
	if effect == Items.CLIP:
		_write_slot(actor, item_index, Items.CLIP)
		_state.stolen_clip_slot = item_index
		if clip_options(actor).is_empty():
			_write_slot(actor, item_index, EMPTY_SLOT)
			event["destroyed"] = true
		else:
			event["gift_ready"] = true
	else:
		_write_slot(actor, item_index, EMPTY_SLOT)
	var result := {"event": event}
	if effect == Items.INSPECT:
		result["private_reading"] = _bomb.inspect()
	return result

func slot_version(slot: Vector2i) -> int:
	return _slot_versions.get(slot, 0)

func discard_status(match_id: int, slot: Vector2i, item: StringName, version: int, actor: int = PLAYER) -> StringName:
	if (_state == null or match_id != _match_id or _state.outcome != &"" or actor not in range(_state.health.size())
			or _state.health[actor] <= 0 or _state.asleep[actor] > 0):
		return &"closed"
	if slot.x != actor or slot.y < 0 or slot.y >= SLOT_COUNT or item == EMPTY_SLOT:
		return &"invalid"
	var inventory: Array = _state.inventories[actor]
	var current: StringName = inventory[slot.y] if slot.y < inventory.size() else EMPTY_SLOT
	if current == EMPTY_SLOT:
		return &"empty"
	if current != item or slot_version(slot) != version:
		return &"replaced"
	return &"ok"

func discard_item(match_id: int, slot: Vector2i, item: StringName, version: int, actor: int = PLAYER) -> bool:
	if discard_status(match_id, slot, item, version, actor) != &"ok":
		return false
	_write_slot(slot.x, slot.y, EMPTY_SLOT)
	return true

func _write_slot(seat: int, index: int, item: StringName) -> void:
	if seat == _state.holder and index == _state.stolen_clip_slot and item != Items.CLIP:
		_state.stolen_clip_slot = -1
	var inventory: Array = _state.inventories[seat]
	if index == inventory.size():
		inventory.append(item)
	else:
		inventory[index] = item
	var slot := Vector2i(seat, index)
	_slot_versions[slot] = slot_version(slot) + 1

func discard_npc_item(match_id: int, turn_id: int, actor: int, slot: int) -> Dictionary:
	if actor <= PLAYER or not _accepts(match_id, turn_id, actor) or _state.asleep[actor] > 0:
		return {}
	var inventory: Array = _state.inventories[actor]
	if turn_id == _last_npc_discard_turn or slot < 0 or slot >= mini(SLOT_COUNT, inventory.size()):
		return {}
	var item: StringName = inventory[slot]
	if item == EMPTY_SLOT:
		return {}
	_write_slot(actor, slot, EMPTY_SLOT)
	_last_npc_discard_turn = turn_id
	return {"kind": &"discard", "seat": actor, "slot": slot, "item": item}

func can_npc_discard() -> bool:
	return _last_npc_discard_turn != _state.turn_id

func _find_item(inventory: Array, item: StringName, slot: int) -> int:
	if slot == -1:
		return inventory.find(item)
	return slot if slot >= 0 and slot < inventory.size() and inventory[slot] == item else -1

func end_turn(match_id: int, turn_id: int, actor: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if not _accepts(match_id, turn_id, actor):
		return events
	if _state.stolen_clip_slot >= 0:
		_write_slot(actor, _state.stolen_clip_slot, EMPTY_SLOT)
	var skipped: bool = _state.asleep[actor] > 0
	if skipped:
		events.append({"kind": &"skipped", "seat": actor})
	var route: Array[int] = _route()
	var landing: int = actor if route.is_empty() else route.back()
	events.append({"kind": &"motion", "from": actor, "landing": landing, "path": route})
	var delays_before := _bomb.delays
	var exploded: bool = _bomb.resolve(_bomb_rng)
	var eliminated: bool = false
	if exploded:
		_state.extra_steps = 0
		var blast: Dictionary = _resolve_blast(landing)
		eliminated = blast.eliminated
		events.append(blast)
	var sleep_starts := not exploded and _state.sleep_pending > 0 and _state.health[actor] > 0
	var block_recovery: bool = eliminated and _state.recovery_blocked
	_bomb.protected = not exploded and _state.water_next
	_state.finish_handoff(actor, landing)
	if sleep_starts:
		events.append({"kind": &"asleep", "seat": actor})
	if not exploded:
		events.append({"kind": &"safe", "seat": landing, "delayed": _bomb.delays > delays_before})
		return events

	_state.outcome = _outcome()
	if _state.outcome != &"":
		events.append({"kind": &"finished", "outcome": _state.outcome})
	else:
		var promoted := _promote_landlord()
		events.append(_start_round(eliminated and not block_recovery, block_recovery, promoted))
	return events

func forfeit(seat: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if _state.outcome != &"" or seat not in range(_state.health.size()) or _state.health[seat] <= 0:
		return events
	if _state.stolen_clip_slot >= 0:
		_write_slot(_state.holder, _state.stolen_clip_slot, EMPTY_SLOT)
	_state.health[seat] = 0
	_state.asleep[seat] = 0
	var blocked := _state.recovery_blocked
	_state.clear_turn_effects()
	events.append({"kind": &"forfeit", "seat": seat})
	_state.outcome = _outcome()
	if _state.outcome != &"":
		events.append({"kind": &"finished", "outcome": _state.outcome})
	else:
		var promoted := _promote_landlord()
		_state.extra_steps = 0
		events.append(_start_round(not blocked, blocked, promoted))
	return events

func _promote_landlord() -> int:
	var landlord := next_landlord(_state.health, _config.mode, _state.landlord)
	if landlord < 0:
		return -1
	_state.landlord = landlord
	_state.health[landlord] = promoted_landlord_health(_state.health[landlord])
	_write_slot(landlord, SLOT_COUNT, Items.BLOCK if _config.item_enabled(Config.Mode.LANDLORD, true, Items.BLOCK) else EMPTY_SLOT)
	return landlord

static func next_landlord(health: Array[int], opening_mode: int, landlord: int) -> int:
	if opening_mode != Config.Mode.TEAM or landlord >= 0 or health.size() != 4 or health.count(0) != 1:
		return -1
	return (health.find(0) + 2) % 4

static func promoted_landlord_health(hp: int) -> int:
	return mini(PROMOTED_LANDLORD_HEALTH_LIMIT, hp * 2)

static func opening_recovery(landlord: int, promoted: int, seat: int) -> int:
	if promoted >= 0:
		return int(seat != promoted)
	return 1 if landlord < 0 else 2

func _outcome() -> StringName:
	return outcome_for(PLAYER)

func outcome_for(seat: int) -> StringName:
	var player_side := _side(seat)
	var friendly_alive := false
	var opposing_alive := false
	for other in _state.health.size():
		if _state.health[other] <= 0:
			continue
		if _side(other) == player_side:
			friendly_alive = true
		else:
			opposing_alive = true
	if friendly_alive and opposing_alive:
		return &""
	if friendly_alive:
		return &"won"
	return &"lost" if opposing_alive else &"draw"

func _resolve_blast(landing: int) -> Dictionary:
	var amount := _state.blast_amount
	var affected: Array[Dictionary] = []
	var eliminated: bool = false
	for target in Items.blast_targets(_state.health, landing, _state.deflected):
		var old_health: int = _state.health[target]
		var immune: bool = not _state.healing and _state.asleep[target] > 0
		if _state.healing:
			_state.health[target] = mini(_health_limit(target), old_health + amount)
		elif not immune:
			_state.health[target] = maxi(0, old_health - amount + int(_state.wards[target]))
		var died: bool = _state.health[target] == 0
		eliminated = eliminated or died
		affected.append({"seat": target, "health": _state.health[target],
			"delta": _state.health[target] - old_health, "immune": immune,
			"warded": not _state.healing and not immune and _state.wards[target], "eliminated": died})
	return {"kind": &"blast", "seat": landing, "affected": affected,
		"eliminated": eliminated, "healing": _state.healing, "blast_amount": _state.blast_amount}

func _stealable_slot(actor: int, target: int, item: StringName, slot: int = -1) -> int:
	if (target < 0 or target >= _state.health.size() or target == actor
			or _state.health[target] <= 0):
		return -1
	if item != Items.CLIP and item != Items.WARD and not _can_apply(actor, item):
		return -1
	if item == Items.CLIP and _state.stolen_clip_slot >= 0:
		return -1
	var index := _find_item(_state.inventories[target], item, slot)
	return index if index < SLOT_COUNT else -1

func _allowed_item(actor: int, item: StringName) -> bool:
	if item == Items.BLOCK and actor == _state.landlord and _state.inventories[actor].size() > SLOT_COUNT and _state.inventories[actor][SLOT_COUNT] == Items.BLOCK:
		return true
	# 三人地主不发水瓶，但拿到后可以使用。
	if item == Items.WATER and _phase() == Config.Mode.LANDLORD and actor == _state.landlord:
		return true
	return _config.item_enabled(_phase(), actor == _state.landlord, item)

func _can_apply(actor: int, item: StringName) -> bool:
	return _allowed_item(actor, item) and Items.can_apply(_state, item)

func is_item_allowed(actor: int, item: StringName) -> bool:
	return _allowed_item(actor, item)

func _legal_items() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var actor: int = _state.holder
	if _state.outcome != &"" or _state.asleep[actor] > 0:
		return options
	var inventory: Array = _state.inventories[actor]
	for item in inventory:
		var action := {"item": item}
		if item != EMPTY_SLOT and _can_apply(actor, item) and not options.has(action):
			options.append(action)
	if _allowed_item(actor, Items.GLOVE) and inventory.has(Items.GLOVE):
		for target in range(_state.health.size()):
			for item in _state.inventories[target]:
				var action := {"item": Items.GLOVE, "target": target, "stolen": item}
				if _stealable_slot(actor, target, item) >= 0 and not options.has(action):
					options.append(action)
	return options

func configure_turn_preview(view: Dictionary) -> void:
	_config = Config.new()
	_config.mode = view.opening_mode
	_config.item_overrides = view.get("item_overrides", {})
	_config.maximum_hp = view.health_limits[1 if view.landlord == PLAYER else PLAYER]
	_config.inventory_limit = view.inventory_limit
	_match_id = view.match_id
	# The search receives its risk distribution separately from the live bomb.
	_bomb = Bomb.new()

func preview_holder_actions(state: State, allow_transfers := true) -> Array[Dictionary]:
	_state = state
	var options := _legal_items()
	if not allow_transfers:
		return options
	var offered: Array[StringName] = []
	for slot in gift_options(state.holder, Items.POT):
		var item: StringName = state.inventories[state.holder][slot]
		if not offered.has(item):
			options.append({"item": Items.POT, "seat": state.holder, "gift_slot": slot})
			offered.append(item)
	var clip_choices := clip_options(state.holder)
	var offered_gifts: Array = []
	for slot: int in clip_choices:
		var item: StringName = state.inventories[state.holder][slot]
		for recipient: int in clip_choices[slot]:
			var gift := [item, recipient]
			if not offered_gifts.has(gift):
				options.append({"item": Items.CLIP, "seat": state.holder, "gift_slot": slot, "recipient": recipient})
				offered_gifts.append(gift)
	return options

func preview_holder_action(state: State, action: Dictionary) -> Dictionary:
	_state = state.copy_turn()
	var actor: int = state.holder
	if action.item in [Items.POT, Items.CLIP]:
		var gift := gift_item(_match_id, state.turn_id, actor, action.item, action.gift_slot, action.get("recipient", -1))
		return {"state": _state, "gift": gift} if not gift.is_empty() else {}
	var used := use_item(_match_id, state.turn_id, actor, action.item, action.get("target", -1),
		action.get("stolen", EMPTY_SLOT))
	return {"state": _state} if not used.is_empty() else {}

func preview_ward(state: State, actor: int) -> State:
	_state = state.copy_turn()
	_state.wards = state.wards.duplicate()
	if place_ward(_match_id, state.turn_id, actor).is_empty():
		return state
	return _state

func preview_safe_handoff(state: State, landing: int) -> State:
	var next: State = state.copy_turn(false)
	if next.stolen_clip_slot >= 0:
		next.inventories = state.inventories.duplicate(true)
		next.inventories[state.holder][next.stolen_clip_slot] = EMPTY_SLOT
		next.stolen_clip_slot = -1
	next.asleep = state.asleep.duplicate()
	next.wards = state.wards.duplicate()
	next.finish_handoff(state.holder, landing)
	return next

func _accepts(match_id: int, turn_id: int, actor: int) -> bool:
	return (_state.outcome == &"" and match_id == _match_id
		and turn_id == _state.turn_id and actor == _state.holder)

func _route() -> Array[int]:
	var steps: int = 0 if _state.glue else 1 + _state.extra_steps
	return Ring.path(_state.health, _state.holder, _state.direction, steps)

func _landing() -> int:
	if _state.outcome != &"":
		return _state.holder
	var route: Array[int] = _route()
	return _state.holder if route.is_empty() else route.back()

func _start_round(heal: bool, blocked: bool = false, promoted: int = -1) -> Dictionary:
	var switched := _state.round_number > 0 and _phase() != _last_phase
	if _config.mode == Config.Mode.DUEL and _config.solo_duel_player_starts_rounds and _state.health[PLAYER] > 0:
		_state.starter = PLAYER
	elif _state.round_number > 0:
		_state.starter = Ring.path(_state.health, _state.starter, 1, 1)[0]
	_state.round_number += 1
	_state.holder = _state.starter
	_state.direction = 1
	_state.asleep.fill(0)
	_state.wards.fill(false)
	var deal: int = _deal_rng.randi_range(_config.minimum_deal, _config.maximum_deal)
	var added: Array[int] = []
	var healed: Array[int] = []
	var restored: Array[int] = []
	for seat in range(_state.health.size()):
		var count: int = 0
		var before := _state.health[seat]
		if _state.health[seat] > 0:
			var limit := _health_limit(seat)
			if heal and before < limit:
				_state.health[seat] = mini(limit, before + opening_recovery(_state.landlord, promoted, seat))
			if _state.health[seat] > before:
				healed.append(seat)
			count = _deal_to(seat, deal + int(seat == _state.landlord), _round_pool(seat), switched)
		added.append(count)
		restored.append(_state.health[seat] - before)
	var type: StringName = Bomb.TIMED
	if _config.bomb_selection == Config.BombSelection.CHANCE or (
			_config.bomb_selection == Config.BombSelection.MIXED and not _config.timed_only
			and _state.round_number % 2 == 0):
		type = Bomb.CHANCE
	_bomb.start(type, _state.living_count(), _bomb_rng)
	_last_phase = _phase()
	return {"kind": &"round", "round": _state.round_number, "seat": _state.holder,
		"dealt": added, "healed": healed, "restored": restored, "recovery_due": heal or blocked,
		"recovery_blocked": blocked, "bomb": type, "promoted": promoted}

func _round_pool(seat: int = PLAYER) -> Array[StringName]:
	var pool: Array[StringName] = []
	var phase := _phase()
	var landlord := seat == _state.landlord
	var candidates := _config.item_pool.duplicate()
	var changes: Dictionary = _config.item_overrides.get(Config.pool_key(phase, landlord), {})
	for id: StringName in changes:
		if changes[id] and not candidates.has(id):
			candidates.append(id)
	for item: StringName in candidates:
		if item == Items.BLOCK and phase == Config.Mode.LANDLORD and landlord:
			continue
		if _config.item_enabled(phase, landlord, item, true):
			pool.append(item)
	return pool

func _deal_to(seat: int, requested: int, pool: Array[StringName], replace_old: bool) -> int:
	var inventory: Array = _state.inventories[seat]
	var ordinary := inventory.slice(0, SLOT_COUNT)
	if replace_old:
		for slot in range(ordinary.size()):
			if ordinary[slot] != EMPTY_SLOT and not _config.item_enabled(_phase(), seat == _state.landlord, ordinary[slot]):
				_write_slot(seat, slot, EMPTY_SLOT if pool.is_empty() else _draw_item(pool, inventory))
	if pool.is_empty():
		return 0
	var capacity := _config.inventory_limit - (ordinary.size() - ordinary.count(EMPTY_SLOT))
	var count := 0
	for slot in range(SLOT_COUNT):
		if count >= mini(requested, capacity):
			break
		if slot < inventory.size() and inventory[slot] != EMPTY_SLOT:
			continue
		var item := _draw_item(pool, inventory)
		_write_slot(seat, slot, item)
		count += 1
	return count

func _draw_item(pool: Array[StringName], inventory: Array) -> StringName:
	var weights := PackedFloat32Array()
	for item in pool:
		weights.append(pow(0.5, maxi(0, inventory.count(item) - 1)))
	return pool[_deal_rng.rand_weighted(weights)]
