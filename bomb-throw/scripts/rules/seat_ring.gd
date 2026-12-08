extends RefCounted

static func path(health: Array[int], from: int, direction: int, steps: int) -> Array[int]:
	var route: Array[int] = []
	var seat: int = from
	for step in range(steps):
		for offset in range(health.size()):
			seat = posmod(seat + direction, health.size())
			if health[seat] > 0:
				route.append(seat)
				break
	return route
