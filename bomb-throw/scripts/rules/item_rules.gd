extends RefCounted

const State = preload("res://scripts/rules/match_state.gd")
const Ring = preload("res://scripts/rules/seat_ring.gd")
const REVERSE: StringName = &"reverse_direction"
const BOOST: StringName = &"increase_steps"
const GLUE: StringName = &"hold_position"
const INSPECT: StringName = &"inspect_bomb"
const WATER: StringName = &"water_bottle"
const DOUBLE: StringName = &"double_damage"
const DEFLECT: StringName = &"deflect_blast"
const SLEEP: StringName = &"sleeping_pill"
const GLOVE: StringName = &"magic_glove"
const HEAL: StringName = &"heal_blast"
const BLOCK: StringName = &"block_recovery"
const WARD: StringName = &"ward"
const POT: StringName = &"small_pot"
const CLIP: StringName = &"chip_clip"

static func can_apply(state: State, item: StringName) -> bool:
	match item:
		WATER:
			return not state.water_next
		DEFLECT:
			return not state.deflected
		HEAL:
			return not state.healing
		BLOCK:
			return not state.recovery_blocked
		SLEEP:
			return state.sleep_pending == 0
		REVERSE, BOOST, GLUE, INSPECT, DOUBLE:
			return true
	return false

static func apply(state: State, item: StringName) -> void:
	match item:
		REVERSE:
			state.direction *= -1
		BOOST:
			state.extra_steps += 1
		GLUE:
			state.glue = true
		WATER:
			state.water_next = true
		DOUBLE:
			state.blast_amount += 1
		DEFLECT:
			state.deflected = true
		SLEEP:
			state.sleep_pending += 1
		HEAL:
			state.healing = true
		BLOCK:
			state.recovery_blocked = true

static func blast_targets(health: Array[int], landing: int, deflected: bool) -> Array[int]:
	if not deflected:
		return [landing]
	var left: int = Ring.path(health, landing, -1, 1)[0]
	var right: int = Ring.path(health, landing, 1, 1)[0]
	if left == right:
		return [left]
	return [left, right]
