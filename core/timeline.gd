extends RefCounted
## Gives every beat a start time and the scene state that holds during it.

static func build(beats: Array[Dictionary], cfg: ConfigFile) -> float:
	var cps: float = cfg.get_value("timing", "type_cps", 38.0)
	var wps: float = cfg.get_value("timing", "read_wps", 2.2)
	var t := 0.0
	var model := ""
	var state := 0
	var state_at := 0.0
	var scene := 0
	for b in beats:
		var wait := 0.0
		for c in b.cmds:
			match c[0]:
				"model":
					model = c[1]
					state = 0
					state_at = t + wait
				"state":
					state = int(c[1])
					state_at = t + wait
				"clear":
					model = ""
				"wait":
					wait += float(c[1])
		var text: String = b.text
		var dur := 2.0
		if b.type != "scene":
			dur = text.length() / cps + maxf(2.0, text.split(" ", false).size() / wps) + 0.7
		else:
			scene += 1
		b.merge({"start": t, "wait": wait, "dur": wait + dur, "model": model,
			"state": state, "state_at": state_at, "scene": scene}, true)
		t += wait + dur
	return t
