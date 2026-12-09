extends Resource

enum Mode { TEAM, LANDLORD, DUEL }
enum BombSelection { MIXED, TIMED, CHANCE }

const DEFAULT_NPC_TRAITS := Vector4i(50, 50, 50, 50)
const Items = preload("res://scripts/rules/item_rules.gd")

const DUEL_POOL: Array[StringName] = [
	&"water_bottle", &"hold_position", &"inspect_bomb", &"double_damage",
	&"sleeping_pill", &"magic_glove", &"heal_blast", &"ward",
]

@export_range(1, 12) var starting_hp := 4
@export_range(1, 12) var maximum_hp := 6
@export var item_overrides: Dictionary = {}
@export_range(1, 12) var farmer_hp := 3
@export_range(1, 12) var landlord_hp := 6
@export var landlord_potion := true
@export var mode: Mode = Mode.TEAM
@export var unlimited_turn_time := false
@export var solo_duel_player_starts_rounds := false
@export var bomb_selection: BombSelection = BombSelection.MIXED
@export_range(0, 8) var minimum_deal: int = 3
@export_range(0, 8) var maximum_deal: int = 6
@export_range(1, 8) var inventory_limit: int = 8
@export var item_pool: Array[StringName] = [
	&"reverse_direction", &"increase_steps", &"hold_position", &"inspect_bomb",
	&"water_bottle", &"double_damage", &"deflect_blast", &"sleeping_pill",
	&"magic_glove", &"heal_blast", &"ward", &"small_pot", &"chip_clip",
]
@export var timed_only: bool = false
@export var npc_traits: Array[Vector4i] = []
@export var npc_custom: Array[bool] = []

static func roll_npc_traits(rng: RandomNumberGenerator) -> Vector4i:
	return Vector4i(rng.randi_range(20, 80), rng.randi_range(20, 80),
		rng.randi_range(20, 80), rng.randi_range(20, 80))

func traits_for_match(match_seed: int, use_preview: bool = false) -> Array[Vector4i]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([match_seed, &"npc_traits"])
	var traits: Array[Vector4i] = []
	for index in range(seat_count() - 1):
		var custom := index < npc_custom.size() and npc_custom[index]
		if index < npc_traits.size() and (use_preview or custom):
			traits.append(npc_traits[index].clamp(Vector4i.ZERO, Vector4i.ONE * 100))
		else:
			traits.append(roll_npc_traits(rng))
	return traits

func seat_count() -> int:
	match mode:
		Mode.LANDLORD:
			return 3
		Mode.DUEL:
			return 2
	return 4

static func side_for(mode: Mode, seat: int, landlord: int) -> int:
	match mode:
		Mode.TEAM:
			return seat % 2
		Mode.LANDLORD:
			return int(seat == landlord)
	return seat

static func seat_label(mode: Mode, seat: int) -> String:
	if seat == 0:
		return "你"
	if mode == Mode.TEAM and side_for(mode, seat, -1) == side_for(mode, 0, -1):
		return "队友"
	return "对手 %d" % seat

static func role_label(view: Dictionary, seat: int) -> String:
	if view.landlord >= 0:
		return "地主" if seat == view.landlord else "平民"
	if view.mode == Mode.TEAM:
		return "我方" if seat % 2 == 0 else "对方"
	return ""

func initial_health(seat: int, landlord: int) -> int:
	if mode == Mode.LANDLORD:
		return mini(maximum_hp, landlord_hp if seat == landlord else farmer_hp)
	return mini(maximum_hp, starting_hp)

func health_cap() -> int:
	return maximum_hp

static func pool_key(phase: Mode, landlord: bool) -> String:
	if phase == Mode.LANDLORD:
		return "landlord" if landlord else "farmer"
	return "team" if phase == Mode.TEAM else "duel"

static func item_restriction(phase: Mode, landlord: bool, item: StringName) -> String:
	if phase == Mode.LANDLORD and landlord and item == Items.WATER:
		return "三人阶段不向地主发放水瓶。进入 1v1 后按残局道具池开放。"
	return ""

func default_item(phase: Mode, landlord: bool, item: StringName) -> bool:
	if not item_restriction(phase, landlord, item).is_empty():
		return false
	if item == Items.BLOCK:
		return phase == Mode.LANDLORD and landlord and landlord_potion
	if phase == Mode.DUEL:
		return item in DUEL_POOL
	if phase == Mode.TEAM:
		return item not in [Items.REVERSE, Items.DEFLECT, Items.SLEEP, Items.HEAL, Items.POT]
	if item in [Items.DEFLECT, Items.POT]:
		return not landlord
	if item == Items.GLOVE:
		return landlord
	return item not in [Items.SLEEP, Items.CLIP]

func item_enabled(phase: Mode, landlord: bool, item: StringName, for_deal := false) -> bool:
	if not item_restriction(phase, landlord, item).is_empty():
		return false
	var changes: Dictionary = item_overrides.get(pool_key(phase, landlord), {})
	if changes.has(item):
		return changes[item]
	return default_item(phase, landlord, item) and (not for_deal or item == Items.BLOCK or item in item_pool)

func set_pool_item(phase: Mode, landlord: bool, item: StringName, enabled: bool) -> void:
	var key := pool_key(phase, landlord)
	var changes: Dictionary = item_overrides.get(key, {})
	var standard := default_item(phase, landlord, item) and (item == Items.BLOCK or item in item_pool)
	if enabled == standard or not item_restriction(phase, landlord, item).is_empty():
		changes.erase(item)
	else:
		changes[item] = enabled
	if changes.is_empty():
		item_overrides.erase(key)
	else:
		item_overrides[key] = changes

func table_settings() -> Dictionary:
	return {"bombs": int(bomb_selection), "hp": starting_hp, "farmer_hp": farmer_hp,
		"landlord_hp": landlord_hp, "min": minimum_deal, "max": maximum_deal,
		"items": item_pool.duplicate(), "potion": landlord_potion, "cap": maximum_hp,
		"pools": item_overrides.duplicate(true), "unlimited_turn_time": unlimited_turn_time,
		"solo_duel_player_starts_rounds": solo_duel_player_starts_rounds}

func apply_table_settings(values: Dictionary) -> void:
	unlimited_turn_time = values.get("unlimited_turn_time", false) == true
	solo_duel_player_starts_rounds = values.get("solo_duel_player_starts_rounds", false)
	bomb_selection = clampi(values.bombs, 0, 2) as BombSelection
	starting_hp = clampi(values.hp, 1, 12)
	farmer_hp = clampi(values.farmer_hp, 1, 12)
	landlord_hp = clampi(values.landlord_hp, 1, 12)
	maximum_hp = clampi(values.get("cap", maxi(6, maxi(starting_hp, maxi(farmer_hp, landlord_hp)))), 1, 12)
	item_overrides = values.get("pools", {}).duplicate(true)
	minimum_deal = clampi(values.min, 0, 8)
	maximum_deal = clampi(values.max, minimum_deal, 8)
	item_pool.assign(values.items)
	landlord_potion = values.potion
