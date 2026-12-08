extends Resource

enum Mode { TEAM, LANDLORD, DUEL }
enum BombSelection { MIXED, TIMED, CHANCE }

const DEFAULT_NPC_TRAITS := Vector4i(50, 50, 50, 50)

const DUEL_POOL: Array[StringName] = [
	&"water_bottle", &"hold_position", &"inspect_bomb", &"double_damage",
	&"sleeping_pill", &"magic_glove", &"heal_blast", &"ward",
]

@export var mode: Mode = Mode.TEAM
@export var bomb_selection: BombSelection = BombSelection.MIXED
@export_range(0, 8) var minimum_deal: int = 3
@export_range(0, 8) var maximum_deal: int = 6
@export_range(1, 8) var inventory_limit: int = 8
@export var item_pool: Array[StringName] = [
	&"reverse_direction", &"increase_steps", &"hold_position", &"inspect_bomb",
	&"water_bottle", &"double_damage", &"deflect_blast", &"sleeping_pill",
	&"magic_glove", &"heal_blast", &"ward", &"small_pot", &"chip_clip",
]
@export var chip_clip_enabled := false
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

func initial_health(seat: int, landlord: int) -> int:
	if mode == Mode.LANDLORD:
		return 6 if seat == landlord else 3
	return 4
