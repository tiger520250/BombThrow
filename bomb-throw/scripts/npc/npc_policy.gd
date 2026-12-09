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

static func choose_clip_gift(rules: Rules, seat: int) -> Dictionary:
	var choices := rules.clip_options(seat)
	if choices.is_empty():
		return {}
	var view := rules.snapshot()
	var best := {}
	var best_score := -1e9
	for slot: int in choices:
		var item: StringName = view.inventories[seat][slot]
		var value := 0.8
		match item:
			Items.WARD:
				value = 3.0
			Items.WATER:
				value = 2.4
			Items.HEAL:
				value = 2.2
			Items.INSPECT:
				value = 1.6
			Items.DOUBLE:
				value = 1.4
			Items.BOOST:
				value = 1.3
			Items.SLEEP:
				value = 1.2
			Items.REVERSE:
				value = 1.1
			Items.GLUE:
				value = 1.0
		for target: int in choices[slot]:
			var score := value
			if Config.side_for(view.mode, seat, view.landlord) == Config.side_for(view.mode, target, view.landlord):
				score += 0.8
			if target == (seat + 1) % view.health.size():
				score += 0.15
			if score > best_score:
				best_score = score
				best = {"slot": slot, "target": target}
	return best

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
		var amount: int = view.blast_amount
		var hp: int = view.health[seat]
		var risk := _mean_risk(_risk_samples(view, -1))
		var saves_seat := hp == amount
		if hp >= amount and (closing or saves_seat) and risk >= lerpf(0.20, 0.55, traits.w / 100.0):
			var health: Array[int] = []
			health.assign(view.health)
			if Items.blast_targets(health, view.landing, view.deflected).has(seat):
				return {"item": Items.WARD, "seat": seat, "priority": 3.0 if saves_seat else 2.0}
	return {}

static func choose(view: Dictionary, reading: int, traits: Vector4i = Config.DEFAULT_NPC_TRAITS,
		rng: RandomNumberGenerator = null) -> Dictionary:
	var state := _project(view)
	var weights := Vector3(lerpf(0.45, 2.65, traits.y / 100.0),
		traits.z / 100.0 if view.mode != Config.Mode.DUEL else 0.0,
		lerpf(3.8, 0.85, traits.w / 100.0))
	var preview := Rules.new()
	preview.configure_turn_preview(view)
	var samples := _risk_samples(view, reading)
	var search := {"view": view, "preview": preview, "samples": samples, "weights": weights,
		"living": state.living_count(), "memo": {},
		"inspection_cost": lerpf(0.55, 1.25, traits.w / 100.0)}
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
	var key: Array = [include_readings, state.direction, state.extra_steps, state.glue, state.water_next,
		state.blast_amount, state.deflected, state.sleep_pending, state.healing, state.recovery_blocked]
	# Slot order does not affect any continuation's score. Real actions still use the live slots.
	for slots in state.inventories:
		var inventory := slots.duplicate()
		inventory.sort()
		key.append(inventory)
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
		var ally := _ally(state, search.view.mode, action.target)
		if action.stolen == Items.WARD and not ally:
			var targets := Items.blast_targets(state.health, _landing(state), state.deflected)
			var denies_ward: bool = targets.has(action.target) and not state.healing and not search.view.ward_used
			return cost - _mean_risk(search.samples) * (1.1 if denies_ward else 0.0)
		return cost + (0.30 if ally else -0.12)
	if action.item in [Items.POT, Items.CLIP]:
		var gift: Dictionary = branch.gift
		if not _ally(state, search.view.mode, gift.target):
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
	state.stolen_clip_slot = view.get("stolen_clip_slot", -1)
	state.landlord = view.landlord
	state.direction = view.direction
	state.extra_steps = view.extra_steps
	state.glue = view.glued
	state.water_next = view.water_next
	state.blast_amount = view.blast_amount
	state.deflected = view.deflected
	state.sleep_pending = view.sleep_pending
	state.healing = view.healing
	state.recovery_blocked = view.recovery_blocked
	state.wards.assign(view.wards)
	state.inventories.assign(view.inventories.duplicate(true))
	state.turn_id = view.turn_id
	state.outcome = view.outcome
	return state

static func _landing(state: State) -> int:
	return state.holder if state.glue else Ring.path(state.health, state.holder, state.direction, 1 + state.extra_steps).back()

static func _pass_values(state: State, search: Dictionary, include_readings: bool) -> PackedFloat64Array:
	var view: Dictionary = search.view
	var weights: Vector3 = search.weights
	var landing := _landing(state)
	var now := _blast_value(state, view, landing, weights)
	var carry_steps := state.extra_steps if state.glue else 0
	var next_landing: int = Ring.path(state.health, landing, state.direction, 1 + carry_steps).back()
	var next_value := 0.0
	if not state.water_next and state.sleep_turns_next(next_landing, state.holder) == 0:
		next_value = _damage_value(state, view, next_landing, 1, weights)
	var sleep_cost := 0.30 * state.sleep_pending
	var values := PackedFloat64Array([0.0])
	for sample: Vector3 in search.samples:
		# The next holder can still use items, so discount this default path.
		var value := sample.x * now + (1.0 - sample.x) * sample.y * NEXT_TURN_WEIGHT * next_value - sleep_cost
		values[0] += sample.z * value
		if include_readings:
			values.append(value)
	return values

static func _blast_value(state: State, view: Dictionary, landing: int, weights: Vector3) -> float:
	var amount := state.blast_amount
	var score := 0.0
	var eliminated := false
	var targets := Items.blast_targets(state.health, landing, state.deflected)
	for target in targets:
		score += _impact(state, view, target, amount, state.healing, weights)
		if not state.healing and state.asleep[target] == 0 and state.health[target] <= amount - int(state.wards[target]):
			eliminated = true
	if eliminated:
		var alive := Vector2i.ZERO
		var remaining_health := state.health.duplicate()
		for seat in state.health.size():
			var damage := amount - int(state.wards[seat]) if targets.has(seat) and state.asleep[seat] == 0 else 0
			remaining_health[seat] = maxi(0, state.health[seat] - damage)
			if remaining_health[seat] > 0:
				alive[int(not _ally(state, view.mode, seat))] += 1
		if alive.x == 0 or alive.y == 0:
			return OUTCOME_VALUE * signi(alive.x - alive.y)
		score += _recovery_value(state, view, remaining_health)
	return score

static func _recovery_value(state: State, view: Dictionary, remaining_health: Array[int]) -> float:
	var promoted := Rules.next_landlord(remaining_health, view.opening_mode, state.landlord)
	var score := 0.0
	for seat in remaining_health.size():
		var hp := remaining_health[seat]
		if hp <= 0:
			continue
		var restored := 0
		if seat == promoted:
			restored = Rules.promoted_landlord_health(hp) - hp
		elif not state.recovery_blocked:
			restored = mini(Rules.opening_recovery(state.landlord, promoted, seat), view.health_limits[seat] - hp)
		score += restored * (1.0 if _ally(state, view.mode, seat) else -0.75)
	return score

static func _impact(state: State, view: Dictionary, seat: int, amount: int, healing: bool, weights: Vector3) -> float:
	var hp := state.health[seat]
	if healing:
		var restored := mini(amount, view.health_limits[seat] - hp)
		if _ally(state, view.mode, seat):
			var mercy := weights.y if hp == 1 else 0.0
			return restored * (2.2 + (mercy * 2.0 if seat != state.holder else 0.0))
		return restored * -0.85
	if state.asleep[seat] > 0:
		return 0.0
	return _damage_value(state, view, seat, amount - int(state.wards[seat]), weights)

static func _damage_value(state: State, view: Dictionary, seat: int, amount: int, weights: Vector3) -> float:
	var hp := state.health[seat]
	var mercy := weights.y if hp == 1 else 0.0
	var damage := mini(hp, amount) + (3.5 if hp <= amount else 0.0)
	if seat == state.holder:
		return -damage * weights.z
	if _ally(state, view.mode, seat):
		return -damage * (2.5 + mercy * 2.0)
	return damage * weights.x

static func _ally(state: State, mode: Config.Mode, seat: int) -> bool:
	return Config.side_for(mode, seat, state.landlord) == Config.side_for(mode, state.holder, state.landlord)

static func _mean_risk(samples: Array[Vector3]) -> float:
	var risk := 0.0
	for sample in samples:
		risk += sample.x * sample.z
	return risk

static func _risk_samples(view: Dictionary, reading: int) -> Array[Vector3]:
	var samples: Array[Vector3] = []
	if view.bomb == Bomb.CHANCE:
		var upcoming := (Bomb.MIN_LATER_PROBABILITY + Bomb.MAX_LATER_PROBABILITY) / 200.0
		if view.protected or reading >= 0 or view.ticks == 0:
			var current := 0 if view.protected else (reading if reading >= 0 else Bomb.INITIAL_PROBABILITY)
			samples.append(Vector3(current / 100.0, upcoming, 1.0))
		else:
			for current in range(Bomb.MIN_LATER_PROBABILITY, Bomb.MAX_LATER_PROBABILITY + 1):
				samples.append(Vector3(current / 100.0, upcoming, 1.0))
	else:
		var turn: int = view.ticks + 1
		var first: int = maxi(turn, view.living + view.fuse_delay)
		var last: int = first if view.fuse_delay > 0 else maxi(first, 2 * view.living)
		var results := Vector2i.ZERO
		var next_due := 0
		for fuse in range(first, last + 1):
			var due := fuse + int(view.protected and fuse == turn)
			var due_now := int(due == turn)
			if reading < 0 or reading == 100 * due_now:
				results[due_now] += 1
				next_due += int(due == turn + 1)
		# A 0% reading groups all of the still-possible future fuse lengths.
		if results.x > 0:
			samples.append(Vector3(0.0, float(next_due) / results.x, results.x))
		if results.y > 0:
			samples.append(Vector3(1.0, 0.0, results.y))
		if samples.is_empty():
			samples.append(Vector3(float(reading == 100 and not view.protected), 0.0, 1.0))
	var total := 0.0
	for sample in samples:
		total += sample.z
	for index in samples.size():
		samples[index].z /= total
	return samples
