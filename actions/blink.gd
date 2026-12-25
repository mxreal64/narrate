## > blink NAME over 1
static func run(targets: Array, _words: Array, start: float, dur: float) -> void:
	for o in targets:
		for i in 4:
			o.tracks.alpha.append([start + i * dur / 4.0, dur / 4.0, float(i % 2)])
