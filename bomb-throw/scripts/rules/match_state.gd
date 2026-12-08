extends RefCounted

var health: Array[int] = []
var inventories: Array[Array] = []
var outcome: StringName = &""
var round_number: int = 0
var turn_id: int = 0
var starter: int = 0
var holder: int = 0
var landlord: int = -1
var direction: int = 1
var extra_steps: int = 0
var glue: bool = false
var asleep: Array[int] = []
var water_next: bool = false
var blast_multiplier := 1
var deflected: bool = false
var sleep_pending: int = 0
var healing: bool = false
var recovery_blocked: bool = false
var wards: Array[bool] = []
var ward_used_this_turn := false

func copy_turn() -> RefCounted:
	var copy = get_script().new()
	copy.health = health
	copy.asleep = asleep
	copy.wards = wards
	copy.inventories = inventories.duplicate(true)
	copy.outcome = outcome
	copy.turn_id = turn_id
	copy.holder = holder
	copy.landlord = landlord
	copy.direction = direction
	copy.extra_steps = extra_steps
	copy.glue = glue
	copy.water_next = water_next
	copy.blast_multiplier = blast_multiplier
	copy.deflected = deflected
	copy.sleep_pending = sleep_pending
	copy.healing = healing
	copy.recovery_blocked = recovery_blocked
	return copy

func clear_turn_effects() -> void:
	glue = false
	water_next = false
	blast_multiplier = 1
	deflected = false
	sleep_pending = 0
	healing = false
	recovery_blocked = false
	ward_used_this_turn = false

func living_count() -> int:
	var total: int = 0
	for hp in health:
		if hp > 0:
			total += 1
	return total
