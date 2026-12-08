extends RefCounted

const FIRST_PRIZE := 400
const PRIZE_STEP := 100

var total: int = 0
var wins: int = 0
var shadow_witnessed: bool = false
var _current_match: int = 0
var _settled: bool = false

func next_prize() -> int:
	return FIRST_PRIZE + wins * PRIZE_STEP

func begin_match() -> int:
	_current_match += 1
	_settled = false
	return _current_match

func settle(match_id: int, outcome: StringName) -> int:
	if match_id <= 0 or match_id != _current_match or _settled:
		return -1
	if outcome not in [&"won", &"lost", &"draw"]:
		return -1
	_settled = true
	if outcome != &"won":
		return 0
	var prize := next_prize()
	total += prize
	wins += 1
	return prize
