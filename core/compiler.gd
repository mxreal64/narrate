extends RefCounted
## Script -> beats (narration) + objects (keyframed). Everything gets absolute times.

const PLACES := {"center": Vector3.ZERO, "left": Vector3(-3, 0, 0), "right": Vector3(3, 0, 0),
	"top": Vector3(0, 2.5, 0), "bottom": Vector3(0, -1, 0), "back": Vector3(0, 0, -3), "front": Vector3(0, 0, 3)}
const SHAPES := ["sphere", "box", "cylinder", "capsule", "torus"]
const SHAPES_2D := ["circle", "rect"]

var beats: Array[Dictionary] = []
var objects: Array[Dictionary] = []
var camera := {"angle": [], "zoom": []}
var errors := PackedStringArray()
var total := 0.0
var _cfg: ConfigFile
var _live := {}
var _dim := "3d"
var _cues := {}   # name -> time, for the current beat
var _used := {}
var _marker := RegEx.create_from_string("\\{(\\w+)\\}")
var _last_start := 0.0
var _last_end := 0.0

func compile(statements: Array, cfg: ConfigFile) -> void:
	_cfg = cfg
	for st in statements:
		match st.kind:
			"text", "title":
				_beat(st.kind, st.text, st.line)
			"scene":
				_clear(_last_end)
				_last_end += 1.0
				_beat("scene", "", st.line)
			"action":
				var w: Array[String] = st.words.duplicate()
				if st.cue == "":
					_action(w, st.line)
				else:
					_on(st.cue, w, st.line)
	if _last_end > total:
		_beat("actions", "", 1000000)
	_check_cues()

func _beat(type: String, text: String, line: int) -> void:
	_check_cues()
	var cps := float(_cfg.get_value("timing", "type_cps", 38.0))
	var m := _marker.search(text)
	while m:
		_cues[m.get_string(1)] = [total + m.get_start() / cps, line]
		text = text.erase(m.get_start(), m.get_string().length())
		m = _marker.search(text)
	var read := 0.0
	if text != "":
		read = text.length() / float(_cfg.get_value("timing", "type_cps", 38.0)) \
			+ maxf(2.0, text.split(" ", false).size() / float(_cfg.get_value("timing", "read_wps", 2.2))) + 0.7
	var end := maxf(total + read, _last_end)
	beats.append({"type": type, "text": text, "line": line, "start": total, "dur": end - total})
	total = end
	_last_start = end
	_last_end = end

func _check_cues() -> void:
	for name in _cues:
		if not _used.has(name):
			_fail(_cues[name][1], "cue {%s} has no 'on %s:' action" % [name, name])
	_cues.clear()
	_used.clear()

## Run when typing reaches {name} in the paragraph above
func _on(name: String, w: Array[String], line: int) -> void:
	if not _cues.has(name):
		return _fail(line, "no cue {%s} in the paragraph above" % name)
	_used[name] = true
	_last_start = _cues[name][0]
	_last_end = _last_start
	_action(w, line)
	total = maxf(total, _last_end)
	beats[-1].dur = total - beats[-1].start
	_last_start = total
	_last_end = total

func _num(s: String, line: int, minimum := -INF) -> float:
	var v := s.trim_suffix("s")
	if not v.is_valid_float() or v.to_float() < minimum:
		_fail(line, "bad number '%s'" % s)
		return maxf(0.0, minimum)
	return v.to_float()

func _action(w: Array[String], line: int) -> void:
	var start := _last_start
	if not w.is_empty() and w[0] == "then":
		w.pop_front()
		start = _last_end
	var dur := 1.0
	var at := w.find("over")
	if at >= 0 and at + 1 < w.size():
		dur = _num(w[at + 1], line, 0.01)
		w = w.slice(0, at)
	if w.is_empty():
		return
	var verb := w[0]
	var name := w[1] if w.size() > 1 else ""
	match verb:
		"wait":
			_last_end = maxf(_last_end, start) + _num(name, line, 0.0)
			_last_start = _last_end
			return
		"hold":
			if not beats.is_empty():
				var extra := _num(name, line, 0.0)
				total += extra
				beats[-1].dur += extra
				_last_start = total
				_last_end = total
			return
		"scene":
			if name not in ["2d", "3d"]:
				return _fail(line, "expected: scene 2d, or scene 3d")
			_dim = name
			return
		"clear":
			_clear(start)
		"show", "text":
			var shape := "text" if verb == "text" else _after(w, "as", "circle" if _dim == "2d" else "sphere")
			if w.size() < 2 or (verb == "show" and shape not in (SHAPES_2D if _dim == "2d" else SHAPES)) or (verb == "text" and w.size() < 3):
				return _fail(line, "expected: show NAME as SHAPE, or text NAME \"words\"")
			if _live.has(name):
				return _fail(line, "'%s' is already on screen" % name)
			var o := {"shape": shape, "dim": _dim, "born": start, "died": INF,
				"words": w[2].trim_prefix("\"").trim_suffix("\"") if verb == "text" else "",
				"pos": _place(w, "at", line), "color": _color(_after(w, "in", "text" if verb == "text" else "accent"), line),
				"size": _num(_after(w, "size", "1"), line, 0.0), "tracks": {"pos": [], "color": [], "size": [], "alpha": []}}
			o.tracks.alpha.append([start, dur, 1.0])
			objects.append(o)
			_live[name] = o
		"camera":
			if w.size() < 3 or name not in ["orbit", "zoom"]:
				return _fail(line, "expected: camera orbit DEGREES, or camera zoom DISTANCE")
			camera["angle" if name == "orbit" else "zoom"].append([start, dur,
				deg_to_rad(_num(w[2], line)) if name == "orbit" else _num(w[2], line, 0.1)])
		"move", "scale", "color", "hide":
			if not _live.has(name):
				return _fail(line, "nothing called '%s' is on screen" % name)
			var tr: Dictionary = _live[name].tracks
			if verb == "move":
				var to := _place(w, "to", line)
				tr.pos.append([start, dur, to])
			elif verb == "scale":
				tr.size.append([start, dur, _num(_after(w, "to", "1"), line, 0.0)])
			elif verb == "color":
				tr.color.append([start, dur, _color(w[-1], line)])
			else:
				tr.alpha.append([start, dur, 0.0])
				_live[name].died = start + dur
				_live.erase(name)
		_:
			return _fail(line, "unknown action '%s'" % verb)
	_last_start = start
	_last_end = maxf(_last_end, start + dur)

func _clear(start: float) -> void:
	for o in _live.values():
		o.tracks.alpha.append([start, 0.7, 0.0])
		o.died = start + 0.7
	_live.clear()

func _after(w: Array[String], key: String, fallback: String) -> String:
	var i := w.find(key, 2)
	return w[i + 1] if i >= 0 and i + 1 < w.size() else fallback

## "left", "2,1,0", "above NAME" or "below NAME"
func _place(w: Array[String], key: String, line: int) -> Vector3:
	var p := _after(w, key, "center")
	if PLACES.has(p):
		return PLACES[p]
	if p == "above" or p == "below":
		var other := _after(w, p, "")
		if _live.has(other):
			var o: Dictionary = _live[other]
			var base: Vector3 = o.pos if o.tracks.pos.is_empty() else o.tracks.pos[-1][2]
			return base + Vector3(0, 1.5 if p == "above" else -1.5, 0)
	var n := p.split(",")
	if n.size() >= 2:
		return Vector3(_num(n[0], line), _num(n[1], line), _num(n[2], line) if n.size() > 2 else 0.0)
	_fail(line, "unknown place '%s'" % p)
	return Vector3.ZERO

func _color(role: String, line: int) -> Color:
	if not _cfg.has_section_key("colors", role):
		_fail(line, "unknown color '%s'" % role)
	return _cfg.get_value("colors", role, Color.MAGENTA)

func _fail(line: int, message: String) -> void:
	errors.append("line %d: %s" % [line + 1, message])
