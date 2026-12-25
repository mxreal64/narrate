const DIM := "2d"

static func make() -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 48:
		points.append(Vector2.from_angle(TAU * i / 48.0) * 90.0)
	return points
