extends RefCounted

enum Gesture { ROCK, PAPER, SCISSORS }

const GESTURE_NAMES := ["石头", "布", "剪刀"]

static func candidates(claims: Array[bool]) -> Array[int]:
	var seats: Array[int] = []
	for seat in claims.size():
		if claims[seat]:
			seats.append(seat)
	if seats.is_empty():
		seats.assign(range(claims.size()))
	return seats

static func advance(choices: Dictionary[int, int]) -> Array[int]:
	var survivors: Array[int] = []
	var gestures := choices.values()
	for seat: int in choices:
		var loses_to := (choices[seat] + 1) % GESTURE_NAMES.size()
		if not gestures.has(loses_to):
			survivors.append(seat)
	if survivors.is_empty():
		survivors.assign(choices.keys())
	return survivors
