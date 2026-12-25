extends RefCounted
## Pure: a track, a start value and a time give one value.

static func value(track: Array, initial: Variant, t: float) -> Variant:
	var v: Variant = initial
	for k in track:
		if t > k[0]:
			v = lerp(v, k[2], smoothstep(0.0, 1.0, clampf((t - k[0]) / k[1], 0.0, 1.0)))
	return v
