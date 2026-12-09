extends RefCounted

const Config = preload("res://scripts/data/match_config.gd")
const Bomb = preload("res://scripts/rules/bomb_rules.gd")
const Ring = preload("res://scripts/rules/seat_ring.gd")
const Items = preload("res://scripts/rules/item_rules.gd")
const State = preload("res://scripts/rules/match_state.gd")
const Rules = preload("res://scripts/rules/match_rules.gd")

const ITEM_COST := 0.55
const NEXT_TURN_WEIGHT := 0.72
const OUTCOME_VALUE := 8.0
const FORECAST_ITEMS := 3
const FORECAST_STATES := 20

static func decision_rng(match_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([match_seed, &"npc_decisions"])
	return rng

static func plan_event(rules: Rules, view: Dictionary, traits: Array[Vector4i], rng: RandomNumberGenerator,
		holder_reading: int, closing: bool, human_seats: Array[int] = [0]) -> Dictionary:
	var holder_action: Dictionary = {}
	var reaction: Dictionary = {}
	for seat in range(1, view.health.size()):
		if human_seats.has(seat) or view.health[seat] <= 0 or view.asleep[seat] > 0:
			continue
		var profile := traits[seat - 1]
		if seat == view.holder:
			if not closing:
				holder_action = choose(view, holder_reading, profile, rng)
				if holder_action.is_empty() and rules.can_npc_discard():
					holder_action = _choose_discard(rules, view, seat)
			continue
		var action := _choose_reaction(rules, view, seat, profile, closing)
		if not action.is_empty() and (reaction.is_empty() or action.priority > reaction.priority):
			reaction = action
	return {"holder": holder_action, "reaction": reaction}

static func _choose_discard(rules: Rules, view: Dictionary, seat: int) -> Dictionary:
	var inventory: Array = view.inventories[seat].slice(0, Rules.SLOT_COUNT)
	if inventory.size() - inventory.count(&"") < maxi(2, view.inventory_limit - 1):
		return {}
	var best_slot := -1
	var best_score := 0
	for index in inventory.size():
		var item: StringName = inventory[index]
		if item == &"":
			continue
		var score := maxi(0, inventory.count(item) - 2)
		if not rules.is_item_allowed(seat, item):
			score += 10
		if score > best_score:
			best_score = score
			best_slot = index
	return {} if best_slot < 0 else {"discard_slot": best_slot}

static func _choose_reaction(rules: Rules, view: Dictionary, seat: int, traits: Vector4i, closing: bool) -> Dictionary:
	if rules.can_place_ward(seat) and not view.healing and not view.protected:
		var amount: int = view.blast_multiplier
		var hp: int = view.health[seat]
		var risk := _mean_risk(_risk_samples(view, -1))
		var saves_seat := hp == amount
		if hp >= amount and (closing or saves_seat) and _would_ward(risk, traits):
			var health: Array[int] = []
			health.assign(view.health)
			if Items.blast_targets(health, view.landing, view.deflected).has(seat):
				return {"item": Items.WARD, "seat": seat, "priority": 3.0 if saves_seat else 2.0}
	return {} if closing else _choose_clip(rules, view, seat, traits)

static func _choose_clip(rules: Rules, view: Dictionary, seat: int, traits: Vector4i) -> Dictionary:
	var options := rules.gift_options(seat, Items.CLIP)
	if options.is_empty():
		return {}
	var target := rules.gift_recipient(seat, Items.CLIP)
	if Config.side_for(view.mode, target, view.landlord) != Config.side_for(view.mode, seat, view.landlord):
		return {}
	var inventory: Array = view.inventories[seat]
	var teammate: Array = view.inventories[target]
	var state := _project(view)
	var preview := Rules.new()
	preview.configure_turn_preview(view)
	var samples := _risk_samples(view, -1)
	var search := _forecast_context(view, seat, traits)
	var risks := Vector3.ZERO
	for sample in samples:
		var safe := (1.0 - sample.x) * sample.z
		risks += Vector3(sample.x * sample.z, safe * sample.y, safe * (1.0 - sample.y) * sample.w)
	risks.z /= maxf(0.00001, 1.0 - risks.x - risks.y)
	risks.y /= maxf(0.00001, 1.0 - risks.x)
	var baseline := _forecast(state, search, risks, view.protected, _lookahead_turns(view) + 1)
	var offered: Array[StringName] = []
	var best: Dictionary = {}
	var best_score := 0.0
	for slot in options:
		var item: StringName = inventory[slot]
		if item in offered:
			continue
		offered.append(item)
		var gifted := preview.preview_gift(state, seat, Items.CLIP, slot)
		if gifted == null:
			continue
		var score := float(inventory.count(item) - 1) * 0.35 - ITEM_COST
		if not teammate.has(item) and view.health[target] <= 2 and item in [Items.WATER, Items.WARD, Items.HEAL]:
			score += 0.55 + traits.z / 200.0
		score += _forecast(gifted, search, risks, view.protected, _lookahead_turns(view) + 1) - baseline
		if score > best_score:
			best_score = score
			best = {"item": Items.CLIP, "seat": seat, "gift_slot": slot, "priority": 1.0}
	return best

static func choose(view: Dictionary, reading: int, traits: Vector4i = Config.DEFAULT_NPC_TRAITS,
		rng: RandomNumberGenerator = null) -> Dictionary:
	var state := _project(view)
	var preview := Rules.new()
	preview.configure_turn_preview(view)
	var samples := _risk_samples(view, reading)
	var search := _forecast_context(view, state.holder, traits)
	search.merge({"preview": preview, "samples": samples, "living": state.living_count(), "memo": {},
		"team_support": state.inventories[state.holder].has(Items.POT),
		"inspection_cost": lerpf(0.55, 1.25, traits.w / 100.0), "public_risk": _mean_risk(_risk_samples(view, -1))})
	var scored: Array[Dictionary] = []
	var baseline := _pass_values(state, search, false)[0]
	for action in preview.preview_holder_actions(state):
		var values := _action_values(state, action, search, false)
		if values.is_empty():
			continue
		var score := values[0] - baseline
		if score > 0.00001:
			scored.append({"action": action, "score": score})
	if scored.is_empty():
		return {}
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	if rng != null and scored.size() > 1:
		var similar := 1
		while similar < scored.size() and scored[similar].score >= scored[0].score * 0.75:
			similar += 1
		if similar > 1 and rng.randf() < 0.65 * (1.0 - traits.x / 100.0):
			return scored[rng.randi_range(1, similar - 1)].action
	return scored[0].action

static func _search_turn(state: State, search: Dictionary, include_readings: bool) -> PackedFloat64Array:
	var key := _forecast_key(state)
	key.append(include_readings)
	var memo: Dictionary = search.memo
	if memo.has(key):
		return memo[key]
	var best := _pass_values(state, search, include_readings)
	for action in search.preview.preview_holder_actions(state):
		var values := _action_values(state, action, search, include_readings)
		for index in values.size():
			best[index] = maxf(best[index], values[index])
	memo[key] = best
	return best

static func _action_values(state: State, action: Dictionary, search: Dictionary,
		include_readings: bool) -> PackedFloat64Array:
	var effect: StringName = action.get("stolen", action.item)
	if search.living == 2 and ((effect == Items.WATER and state.sleep_pending > 0)
			or (effect == Items.SLEEP and state.water_next)):
		return PackedFloat64Array()
	if effect == Items.INSPECT and (search.view.protected or search.samples.size() == 1):
		return PackedFloat64Array()
	var preview: Rules = search.preview
	var branch := preview.preview_holder_action(state, action)
	if branch.is_empty():
		return PackedFloat64Array()
	var cost := _action_cost(state, action, branch, search)
	if effect == Items.INSPECT:
		var known := _search_turn(branch.state, search, true)
		var expected: float = -cost * search.inspection_cost
		for index in search.samples.size():
			expected += search.samples[index].z * known[index + 1]
		# A holder who already knows the reading cannot benefit from a second inspection.
		return PackedFloat64Array([expected])
	var scores := _search_turn(branch.state, search, include_readings).duplicate()
	for index in scores.size():
		scores[index] -= cost
	return scores

static func _action_cost(state: State, action: Dictionary, branch: Dictionary, search: Dictionary) -> float:
	var cost := ITEM_COST
	if action.get("stolen", action.item) == Items.DOUBLE and search.view.bomb == Bomb.CHANCE and search.view.ticks == 0:
		cost = 0.85
	elif state.inventories[state.holder].count(action.item) >= 3:
		cost -= 0.12
	if action.item == Items.GLOVE:
		var ally := _ally(state, search.view, action.target, state.holder)
		if ally:
			return cost + 0.30
		return cost if action.stolen == Items.WARD else cost - 0.12
	if action.item == Items.POT:
		var gift: Dictionary = branch.gift
		if not _ally(state, search.view, gift.target, state.holder):
			return ITEM_COST + 0.5
		var own: Array = state.inventories[state.holder]
		var other: Array = state.inventories[gift.target]
		if other.has(gift.gift) or gift.gift in [Items.POT, Items.CLIP]:
			return ITEM_COST
		var reserve := 0.20 * (own.count(gift.gift) - 1)
		var need := 0.5 if state.health[gift.target] <= 2 and gift.gift in [Items.WATER, Items.WARD, Items.HEAL] else 0.0
		return ITEM_COST - minf(0.85, (reserve + need) * (1.0 + search.weights.y))
	return cost

static func _project(view: Dictionary) -> State:
	var state := State.new()
	state.health.assign(view.health)
	state.asleep.assign(view.asleep)
	state.holder = view.holder
	state.landlord = view.landlord
	state.direction = view.direction
	state.extra_steps = view.extra_steps
	state.glue = view.glued
	state.water_next = view.water_next
	state.blast_multiplier = view.blast_multiplier
	state.deflected = view.deflected
	state.sleep_pending = view.sleep_pending
	state.healing = view.healing
	state.recovery_blocked = view.recovery_blocked
	state.wards.assign(view.wards)
	state.ward_used_this_turn = view.ward_used
	state.inventories.assign(view.inventories.duplicate(true))
	state.turn_id = view.turn_id
	state.outcome = view.outcome
	return state

static func _landing(state: State) -> int:
	return state.holder if state.glue else Ring.path(state.health, state.holder, state.direction, 1 + state.extra_steps).back()

static func _forecast_context(view: Dictionary, perspective: int, traits: Vector4i) -> Dictionary:
	var rules := Rules.new()
	rules.configure_turn_preview(view)
	return {"view": view, "perspective": perspective,
		"traits": traits, "weights": _weights(view, traits), "forecast_rules": rules, "forecasts": {}}

static func _weights(view: Dictionary, traits: Vector4i) -> Vector3:
	return Vector3(lerpf(0.45, 2.65, traits.y / 100.0),
		traits.z / 100.0 if view.mode != Config.Mode.DUEL else 0.0,
		lerpf(3.8, 0.85, traits.w / 100.0))

static func _forecast_key(state: State, immediate_only := false) -> Array:
	var key: Array = [state.holder, state.direction, state.extra_steps, state.glue, state.water_next,
		state.blast_multiplier, state.deflected, state.sleep_pending, state.healing, state.recovery_blocked,
		state.asleep, state.wards, state.ward_used_this_turn]
	# The ordinary slots are interchangeable in search. The special slot is distinct.
	var holder_has_glove: bool = state.inventories[state.holder].has(Items.GLOVE)
	for seat in state.inventories.size():
		var slots: Array = state.inventories[seat]
		if immediate_only and seat != state.holder and not holder_has_glove:
			key.append(slots.has(Items.WARD))
			continue
		var inventory := slots.slice(0, Rules.SLOT_COUNT)
		inventory.sort()
		key.append(inventory)
		key.append(slots[Rules.SLOT_COUNT] if slots.size() > Rules.SLOT_COUNT else &"")
	return key

static func _lookahead_turns(view: Dictionary) -> int:
	return 2 if view.mode != Config.Mode.DUEL else 1

static func _would_ward(risk: float, traits: Vector4i) -> bool:
	return risk >= lerpf(0.20, 0.55, traits.w / 100.0)

static func _forecast_ward(state: State, search: Dictionary, landing: int, risk: float) -> State:
	if risk <= 0.0 or state.healing or state.ward_used_this_turn:
		return state
	var rules: Rules = search.forecast_rules
	var selected := -1
	var priority := 0
	var targets := Items.blast_targets(state.health, landing, state.deflected)
	for seat in state.health.size():
		if seat == state.holder or not targets.has(seat) or state.asleep[seat] > 0 or state.wards[seat]:
			continue
		var hp := state.health[seat]
		var rank := 2 if hp == state.blast_multiplier else 1
		if hp >= state.blast_multiplier and rank > priority and state.inventories[seat].has(Items.WARD):
			if _would_ward(risk, search.traits):
				selected = seat
				priority = rank
	return rules.preview_ward(state, selected) if selected >= 0 else state

static func _forecast(state: State, search: Dictionary, risks: Vector3, protected: bool, turns: int) -> float:
	if turns == 1 and (protected or risks.x <= 0.0):
		return 0.0
	var key := _forecast_key(state, turns == 1)
	key.append_array([risks, protected, turns])
	var memo: Dictionary = search.forecasts
	if memo.has(key):
		return memo[key]
	var risk := 0.0 if protected else risks.x
	var rules: Rules = search.forecast_rules
	var view: Dictionary = search.view
	var actor := state.holder
	var weights: Vector3 = search.weights
	var candidates: Array[Dictionary] = [{"state": state, "cost": 0.0, "depth": 0}]
	var seen := {_forecast_key(state, turns == 1): true}
	var best := state
	var best_cost := 0.0
	var best_value := -INF
	var cursor := 0
	while cursor < candidates.size():
		var candidate := candidates[cursor]
		cursor += 1
		var branch: State = candidate.state
		var landing := _landing(branch)
		var defended := _forecast_ward(branch, search, landing, risk)
		var value := risk * _blast_value(defended, view, landing, weights, actor) - float(candidate.cost)
		if turns > 1 and risk < 1.0 and not branch.water_next and risks.y > 0.0:
			var next := rules.preview_safe_handoff(defended, landing)
			value += (1.0 - risk) * risks.y * NEXT_TURN_WEIGHT * _blast_value(next, view, _landing(next), weights, actor)
		if value > best_value:
			best_value = value
			best = defended
			best_cost = candidate.cost
		if candidate.depth >= FORECAST_ITEMS or candidates.size() >= FORECAST_STATES:
			continue
		for action in rules.preview_holder_actions(branch, false):
			var effect: StringName = action.get("stolen", action.item)
			if effect == Items.INSPECT or (turns == 1 and effect in [Items.SLEEP, Items.WATER]):
				continue
			var result := rules.preview_holder_action(branch, action)
			if result.is_empty():
				continue
			var next_key := _forecast_key(result.state, turns == 1)
			if seen.has(next_key):
				continue
			seen[next_key] = true
			candidates.append({"state": result.state, "cost": float(candidate.cost) + ITEM_COST,
				"depth": int(candidate.depth) + 1})
			if candidates.size() == FORECAST_STATES:
				break
	var landing := _landing(best)
	var perspective: int = search.perspective
	var score := risk * _blast_value(best, view, landing, search.weights, perspective)
	if _ally(state, view, actor, perspective):
		score -= best_cost
	if turns > 1 and risk < 1.0 and (risks.y > 0.0 or risks.z > 0.0):
		var next := rules.preview_safe_handoff(best, landing)
		var following := risks.z
		if view.bomb == Bomb.TIMED and best.water_next:
			following = risks.y + (1.0 - risks.y) * following
		score += (1.0 - risk) * NEXT_TURN_WEIGHT * _forecast(next, search, Vector3(risks.y, following, 0.0),
			best.water_next, turns - 1)
	memo[key] = score
	return score

static func _pass_values(state: State, search: Dictionary, include_readings: bool) -> PackedFloat64Array:
	var view: Dictionary = search.view
	var weights: Vector3 = search.weights
	var landing := _landing(state)
	var defended := _forecast_ward(state, search, landing, search.public_risk)
	var now := _blast_value(defended, view, landing, weights, state.holder)
	var sleep_cost := 0.30 * state.sleep_pending
	var values := PackedFloat64Array([0.0])
	var rules: Rules = search.forecast_rules
	var turns := _lookahead_turns(view) if search.team_support else 1
	var future: State
	var future_values: Dictionary[Vector2, float] = {}
	for sample: Vector4 in search.samples:
		var value := sample.x * now - sleep_cost
		if sample.x < 1.0 and (sample.y > 0.0 or (turns > 1 and sample.w > 0.0)):
			if future == null:
				future = rules.preview_safe_handoff(defended, landing)
			var risks := Vector2(sample.y, sample.w)
			if view.bomb == Bomb.TIMED and state.water_next:
				risks.y = sample.y + (1.0 - sample.y) * sample.w
			if not future_values.has(risks):
				future_values[risks] = _forecast(future, search, Vector3(risks.x, risks.y, 0.0), state.water_next, turns)
			value += (1.0 - sample.x) * NEXT_TURN_WEIGHT * future_values[risks]
		values[0] += sample.z * value
		if include_readings:
			values.append(value)
	return values

static func _blast_value(state: State, view: Dictionary, landing: int, weights: Vector3, perspective: int) -> float:
	var amount := state.blast_multiplier
	var score := 0.0
	var eliminated := false
	var targets := Items.blast_targets(state.health, landing, state.deflected)
	for target in targets:
		score += _impact(state, view, target, amount, state.healing, weights, perspective)
		if not state.healing and state.asleep[target] == 0 and state.health[target] <= amount - int(state.wards[target]):
			eliminated = true
	if eliminated:
		var alive := Vector2i.ZERO
		for seat in state.health.size():
			var damage := amount - int(state.wards[seat]) if targets.has(seat) and state.asleep[seat] == 0 else 0
			if state.health[seat] > damage:
				alive[int(not _ally(state, view, seat, perspective))] += 1
		if alive.x == 0 or alive.y == 0:
			return OUTCOME_VALUE * signi(alive.x - alive.y)
		if not state.recovery_blocked:
			score += _recovery_value(state, view, targets, amount, perspective)
	return score

static func _recovery_value(state: State, view: Dictionary, targets: Array[int], amount: int, perspective: int) -> float:
	var score := 0.0
	var surviving_sides: Array[int] = []
	for seat in range(state.health.size()):
		var hit := targets.has(seat) and state.asleep[seat] == 0
		var hp := state.health[seat] - (amount - int(state.wards[seat]) if hit else 0)
		if hp <= 0:
			continue
		var side := _side(state, view, seat)
		if not surviving_sides.has(side):
			surviving_sides.append(side)
		var restored := mini(1 if state.landlord < 0 else 2, view.health_limits[seat] - hp)
		score += restored * (1.0 if _ally(state, view, seat, perspective) else -0.75)
	return score if surviving_sides.size() > 1 else 0.0

static func _impact(state: State, view: Dictionary, seat: int, amount: int, healing: bool,
		weights: Vector3, perspective := -1) -> float:
	if perspective < 0:
		perspective = state.holder
	var hp := state.health[seat]
	var mercy := weights.y if hp == 1 else 0.0
	if healing:
		var restored := mini(amount, view.health_limits[seat] - hp)
		if _ally(state, view, seat, perspective):
			return restored * (2.2 + (mercy * 2.0 if seat != perspective else 0.0))
		return restored * -0.85
	if state.asleep[seat] > 0:
		return 0.0
	amount -= int(state.wards[seat])
	var damage := mini(hp, amount) + (3.5 if hp <= amount else 0.0)
	if seat == perspective:
		return -damage * weights.z
	if _ally(state, view, seat, perspective):
		return -damage * (2.5 + mercy * 2.0)
	return damage * weights.x

static func _side(state: State, view: Dictionary, seat: int) -> int:
	var mode: int = Config.Mode.LANDLORD if state.landlord >= 0 else view.opening_mode
	return Config.side_for(mode, seat, state.landlord)

static func _ally(state: State, view: Dictionary, seat: int, perspective: int) -> bool:
	return _side(state, view, seat) == _side(state, view, perspective)

static func _mean_risk(samples: Array[Vector4]) -> float:
	var risk := 0.0
	for sample in samples:
		risk += sample.x * sample.z
	return risk

static func _risk_samples(view: Dictionary, reading: int) -> Array[Vector4]:
	var samples: Array[Vector4] = []
	if view.bomb == Bomb.CHANCE:
		var upcoming := (Bomb.MIN_LATER_PROBABILITY + Bomb.MAX_LATER_PROBABILITY) / 200.0
		if view.protected or reading >= 0 or view.ticks == 0:
			var current := 0 if view.protected else (reading if reading >= 0 else Bomb.INITIAL_PROBABILITY)
			samples.append(Vector4(current / 100.0, upcoming, 1.0, upcoming))
		else:
			for current in range(Bomb.MIN_LATER_PROBABILITY, Bomb.MAX_LATER_PROBABILITY + 1):
				samples.append(Vector4(current / 100.0, upcoming, 1.0, upcoming))
	else:
		var turn: int = view.ticks + 1
		var first: int = maxi(turn, view.living + view.fuse_delay)
		var last: int = first if view.fuse_delay > 0 else maxi(first, 2 * view.living)
		var results := Vector2i.ZERO
		var next_due := 0
		var following_due := 0
		for fuse in range(first, last + 1):
			var due := fuse + int(view.protected and fuse == turn)
			var due_now := int(due == turn)
			if reading < 0 or reading == 100 * due_now:
				results[due_now] += 1
				next_due += int(due == turn + 1)
				following_due += int(due == turn + 2)
		# A 0% reading groups all of the still-possible future fuse lengths.
		if results.x > 0:
			var later := results.x - next_due
			samples.append(Vector4(0.0, float(next_due) / results.x, results.x,
				float(following_due) / later if later > 0 else 0.0))
		if results.y > 0:
			samples.append(Vector4(1.0, 0.0, results.y, 0.0))
		if samples.is_empty():
			samples.append(Vector4(float(reading == 100 and not view.protected), 0.0, 1.0, 0.0))
	var total := 0.0
	for sample in samples:
		total += sample.z
	for index in samples.size():
		samples[index].z /= total
	return samples
