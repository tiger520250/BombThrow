extends RefCounted

const TIMED: StringName = &"timed"
const CHANCE: StringName = &"chance"
const INITIAL_PROBABILITY := 30
const MIN_LATER_PROBABILITY := 50
const MAX_LATER_PROBABILITY := 100

var kind: StringName = TIMED
var ticks: int = 0
var living_at_start: int = 0
var protected: bool = false
var delays: int = 0
var _fuse: int = 0
var _probability: int = INITIAL_PROBABILITY

func start(type: StringName, living: int, rng: RandomNumberGenerator) -> void:
	kind = type
	living_at_start = living
	ticks = 0
	protected = false
	delays = 0
	_probability = INITIAL_PROBABILITY
	if kind == TIMED:
		_fuse = rng.randi_range(living, living * 2)

func inspect() -> int:
	if protected:
		return 0
	if kind == TIMED:
		return 100 if ticks + 1 >= _fuse else 0
	return _probability

func resolve(rng: RandomNumberGenerator) -> bool:
	ticks += 1
	var was_protected := protected
	protected = false
	if kind == TIMED:
		if was_protected and ticks >= _fuse:
			_fuse += 1
			delays += 1
			return false
		return ticks >= _fuse
	var exploded: bool = rng.randi_range(0, 99) < (0 if was_protected else _probability)
	if not exploded:
		_probability = rng.randi_range(MIN_LATER_PROBABILITY, MAX_LATER_PROBABILITY)
	return exploded
