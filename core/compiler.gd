extends RefCounted
## Script -> beats (narration) + objects (keyframed). Everything gets absolute times.

const PLACES := {"center": Vector3.ZERO, "left": Vector3(-3, 0, 0), "right": Vector3(3, 0, 0),
	"top": Vector3(0, 2.5, 0), "bottom": Vector3(0, -1, 0), "back": Vector3(0, 0, -3), "front": Vector3(0, 0, 3)}
const Expander = preload("res://core/expander.gd")
const Registry = preload("res://core/registry.gd")

var beats: Array[Dictionary] = []
var audio: Array[Dictionary] = []
var objects: Array[Dictionary] = []
var camera := {"angle": [], "zoom": [], "look": []}
var errors := PackedStringArray()
var total := 0.0
var _cfg: ConfigFile
var _live := {}
var _shapes := Registry.scan("res://shapes")
var _actions := Registry.scan("res://actions")
var _groups := {}
const LAYOUTS := ["row", "column", "ring", "grid"]
var _dim := "3d"
var _cues := {}   # name -> time, for the current beat
var _used := {}
var _marker := RegEx.create_from_string("\\{(\\w+)\\}")
var _last_start := 0.0
var _last_end := 0.0

func compile(statements: Array, cfg: ConfigFile) -> void:
	_cfg = cfg
	var expander := Expander.new()
	expander.expand(statements)
	errors.append_array(expander.errors)
	for st in expander.out:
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
	if verb == "show" and w.size() > 4 and w[3] == "text":
		verb = "text"
		var rewritten: Array[String] = ["text", name]
		rewritten.append_array(w.slice(4))
		w = rewritten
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
			if name == "" or (verb == "text" and w.size() < 3):
				return _fail(line, "expected: show NAME as SHAPE, or text NAME \"words\"")
			if _live.has(name) or not _targets(name).is_empty():
				return _fail(line, "'%s' is already on screen" % name)
			var shape := "text" if verb == "text" else _after(w, "as", "circle" if _dim == "2d" else "sphere")
			var layout := ""
			var count := 1
			if shape in LAYOUTS:
				layout = shape
				var of := w.find("of")
				if of < 0 or of + 2 >= w.size():
					return _fail(line, "expected: show NAME as %s of N SHAPES" % layout)
				count = int(_num(w[of + 1], line, 1))
				if count > 200:
					return _fail(line, "at most 200 items")
				shape = w[of + 2].trim_suffix("es") if w[of + 2] == "boxes" else w[of + 2].trim_suffix("s")
			if _dim == "2d":
				shape = {"box": "rect", "sphere": "circle"}.get(shape, shape)
			if verb == "show" and (not _shapes.has(shape) or _shapes[shape].DIM != _dim):
				return _fail(line, "unknown %s shape '%s'" % [_dim, shape])
			var center := _place(w, "at", line)
			var color := _color(_after(w, "in", "text" if verb == "text" else "accent"), line)
			var size := _num(_after(w, "size", "1"), line, 0.0)
			var words := w[2].trim_prefix("\"").trim_suffix("\"") if verb == "text" else ""
			var members: Array = []
			for i in count:
				var item := name if layout == "" else "%s[%d]" % [name, i]
				_live[item] = _add(shape, center + _offset(layout, i, count), color, size, words, start, dur)
				members.append(item)
			if layout != "":
				_groups[name] = members
		"image", "code":
			if w.size() < 3 or _live.has(name):
				return _fail(line, "expected: %s NEWNAME \"file\"" % verb)
			var path := _file(w[2], line)
			if path == "":
				return
			var tint := Color.WHITE if verb == "image" else _color(_after(w, "in", "text"), line)
			var media := _add(verb, _place(w, "at", line), tint, _num(_after(w, "size", "1"), line, 0.0), path, start, dur)
			media.dim = "2d"
			_live[name] = media
		"bars":
			if w.size() < 3 or not _targets(name).is_empty():
				return _fail(line, "expected: bars NEWNAME 3,8,5")
			var values := w[2].split(",")
			var top := 0.0
			for v in values:
				top = maxf(top, _num(v, line, 0.0))
			var base := _place(w, "at", line) if "at" in w else Vector3(0, -1.2, 0)
			var tint := _color(_after(w, "in", "accent"), line)
			var members: Array = []
			for i in values.size():
				var item := "%s[%d]" % [name, i]
				var bar := _add("bar", base + Vector3((i - (values.size() - 1) / 2.0), 0, 0), tint,
					values[i].to_float() / maxf(top, 0.001), "", start, dur)
				bar.dim = "2d"
				_live[item] = bar
				members.append(item)
			_groups[name] = members
		"mark":
			if not _live.has(name) or _live[name].shape != "code" or w.size() < 3:
				return _fail(line, "expected: mark CODENAME 2 or 2-4")
			var span := w[2].split("-")
			_live[name].marks.append([start, _num(span[0], line, 1), _num(span[-1], line, 1)])
		"music", "sound":
			var path := _file(name, line)
			if path != "":
				audio.append({"start": start, "path": path, "loop": verb == "music",
					"db": _num(_after(w, "volume", "0"), line)})
			return
		"line", "arrow":
			var a := _after(w, "from", "")
			var b := _after(w, "to", "")
			if name == "" or _live.has(name) or not _live.has(a) or not _live.has(b) or _live[a].dim != _live[b].dim:
				return _fail(line, "expected: %s NEWNAME from A to B, both on screen in one scene" % verb)
			var link := _add(verb, Vector3.ZERO, _color(_after(w, "in", "text"), line), 1.0, "", start, dur)
			link.dim = _live[a].dim
			link.ends = [_live[a].id, _live[b].id]
			_live[name] = link
		"group":
			var members: Array = []
			for item in w.slice(3):
				if not _live.has(item):
					return _fail(line, "nothing called '%s' is on screen" % item)
				members.append(item)
			if members.is_empty() or _live.has(name):
				return _fail(line, "expected: group NEWNAME as A B C")
			_groups[name] = members
		"camera", "focus":
			if verb == "focus":
				w.push_front("camera")
				name = "focus"
			if w.size() < 3 or name not in ["orbit", "zoom", "focus"]:
				return _fail(line, "expected: camera orbit N, camera zoom N, or focus NAME")
			if name == "focus":
				var found := _targets(w[2])
				if w[2] != "center" and (found.is_empty() or found[0].dim == "2d"):
					return _fail(line, "focus needs a 3D object, or center")
				camera.look.append([start, dur, _center(found)])
				camera.zoom.append([start, dur, 10.0 if w[2] == "center" else 5.0])
			elif name == "orbit":
				camera.angle.append([start, dur, deg_to_rad(_num(w[2], line))])
			else:
				camera.zoom.append([start, dur, _num(w[2], line, 0.1)])
		"move", "scale", "color", "hide", "highlight":
			var found := _targets(name)
			if found.is_empty():
				return _fail(line, "nothing called '%s' is on screen" % name)
			var shift := _place(w, "to", line) - _center(found) if verb == "move" else Vector3.ZERO
			var size := _num(_after(w, "to", "1"), line, 0.0) if verb == "scale" else 1.0
			var color := _color(w[-1], line) if verb == "color" else Color.WHITE
			for o in found:
				match verb:
					"move":
						o.tracks.pos.append([start, dur, _pos(o) + shift])
					"scale":
						o.tracks.size.append([start, dur, size])
					"color":
						o.tracks.color.append([start, dur, color])
					"highlight":
						o.pulses.append([start, dur])
					"hide":
						o.tracks.alpha.append([start, dur, 0.0])
						o.died = start + dur
			if verb == "hide":
				for item in _groups.get(name, [name]):
					_live.erase(item)
				_groups.erase(name)
		_:
			if _actions.has(verb):
				var found := _targets(name)
				if found.is_empty():
					return _fail(line, "nothing called '%s' is on screen" % name)
				_actions[verb].run(found, w, start, dur)
			else:
				return _fail(line, "unknown action '%s'" % verb)
	_last_start = start
	_last_end = maxf(_last_end, start + dur)

## A quoted path inside the project
func _file(word: String, line: int) -> String:
	var path := "res://" + word.trim_prefix("\"").trim_suffix("\"")
	if FileAccess.file_exists(path):
		return path
	_fail(line, "no file %s" % path)
	return ""

func _add(shape: String, pos: Vector3, color: Color, size: float, words: String, start: float, dur: float) -> Dictionary:
	var o := {"id": objects.size(), "shape": shape, "dim": _dim, "born": start, "died": INF, "words": words,
		"pos": pos, "color": color, "size": size, "ends": [], "pulses": [], "marks": [],
		"tracks": {"pos": [], "color": [], "size": [], "alpha": [[start, dur, 1.0]]}}
	objects.append(o)
	return o

func _offset(layout: String, i: int, n: int) -> Vector3:
	match layout:
		"row":
			return Vector3((i - (n - 1) / 2.0) * 1.2, 0, 0)
		"column":
			return Vector3(0, ((n - 1) / 2.0 - i) * 1.2, 0)
		"ring":
			var a := PI / 2.0 - TAU * i / n
			return Vector3(cos(a), sin(a), 0) * maxf(1.5, n * 1.2 / TAU)
		"grid":
			var cols := ceili(sqrt(n))
			var rows := ceili(n / float(cols))
			return Vector3(i % cols - (cols - 1) / 2.0, (rows - 1) / 2.0 - i / cols, 0) * 1.2
	return Vector3.ZERO

## Live objects behind a name, a group or NAME[i]
func _targets(name: String) -> Array:
	var out := []
	for item in _groups.get(name, [name]):
		if _live.has(item):
			out.append(_live[item])
	return out

func _pos(o: Dictionary) -> Vector3:
	return o.pos if o.tracks.pos.is_empty() else o.tracks.pos[-1][2]

func _center(found: Array) -> Vector3:
	var sum := Vector3.ZERO
	for o in found:
		sum += _pos(o)
	return sum / maxi(1, found.size())

func _clear(start: float) -> void:
	for o in _live.values():
		o.tracks.alpha.append([start, 0.7, 0.0])
		o.died = start + 0.7
	_live.clear()
	_groups.clear()

func _after(w: Array[String], key: String, fallback: String) -> String:
	var i := w.find(key, 2)
	return w[i + 1] if i >= 0 and i + 1 < w.size() else fallback

## "left", "2,1,0", "NAME", "above|below NAME", "left|right of NAME"
func _place(w: Array[String], key: String, line: int) -> Vector3:
	var j := w.find(key, 2)
	var i := j + 1 if j >= 0 else (2 if key == "to" else w.size())
	if i >= w.size():
		return Vector3.ZERO
	var p := w[i]
	var dirs := {"above": Vector3(0, 1.3, 0), "below": Vector3(0, -1.3, 0),
		"left": Vector3(-1.5, 0, 0), "right": Vector3(1.5, 0, 0)}
	var side := p in ["left", "right"] and i + 2 < w.size() and w[i + 1] == "of"
	if (p in ["above", "below"] and i + 1 < w.size()) or side:
		var other := _targets(w[i + 2 if side else i + 1])
		if not other.is_empty():
			return _center(other) + dirs[p]
	elif PLACES.has(p):
		return PLACES[p]
	elif not _targets(p).is_empty():
		return _center(_targets(p))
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
