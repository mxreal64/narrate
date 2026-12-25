extends RefCounted
## Unrolls define and repeat into plain statements, before any timing.

const RESERVED := ["show", "text", "move", "scale", "color", "hide", "clear", "wait", "hold", "scene",
	"camera", "focus", "highlight", "line", "arrow", "group", "define", "repeat", "end", "then", "theme", "image", "code", "bars", "mark", "music", "sound"]
const LIMIT := 5000

var out: Array[Dictionary] = []
var errors := PackedStringArray()
var _defs := {}
var _var := RegEx.create_from_string("\\$(\\w+)")

func expand(statements: Array, vars := {}, depth := 0) -> void:
	var i := 0
	while i < statements.size() and out.size() < LIMIT:
		var st: Dictionary = statements[i].duplicate()
		i += 1
		for key in ["text", "cue"]:
			if st.has(key):
				st[key] = _fill(st[key], vars)
		if st.kind != "action":
			out.append(st)
			continue
		var w: Array[String] = []
		for word in st.words:
			w.append(_fill(word, vars))
		st.words = w
		var at := 1 if w.size() > 1 and w[0] == "then" else 0
		var verb := w[at] if not w.is_empty() else ""
		if verb == "define" or verb == "repeat":
			var close := _matching_end(statements, i)
			if close < 0:
				_fail(st, "'%s' has no 'end'" % verb)
				return
			var body := statements.slice(i, close)
			i = close + 1
			if verb == "define":
				if w.size() < 2 or w[1] in RESERVED:
					_fail(st, "bad name for define")
				else:
					_defs[w[1]] = {"params": w.slice(2), "body": body}
			elif w.size() < at + 2 or not w[at + 1].is_valid_int() or int(w[at + 1]) > 500:
				_fail(st, "expected: repeat N, with N up to 500")
			else:
				for n in int(w[at + 1]):
					var inner := vars.duplicate()
					inner["i"] = str(n)
					expand(body, inner, depth)
		elif _defs.has(verb):
			var def: Dictionary = _defs[verb]
			var args := w.slice(at + 1)
			if args.size() != def.params.size() or depth >= 16:
				_fail(st, "'%s' takes %d values, and cannot nest past 16" % [verb, def.params.size()])
				continue
			var inner := {}
			for n in args.size():
				inner[def.params[n]] = args[n]
			var first := out.size()
			expand(def.body, inner, depth + 1)
			if at == 1 and out.size() > first and out[first].kind == "action":
				out[first].words.push_front("then")
		elif verb == "end":
			_fail(st, "'end' without define or repeat")
		else:
			out.append(st)

func _matching_end(statements: Array, from: int) -> int:
	var level := 0
	for i in range(from, statements.size()):
		var w: Array = statements[i].get("words", [])
		if w.is_empty():
			continue
		var verb: String = w[1] if w.size() > 1 and w[0] == "then" else w[0]
		if verb in ["define", "repeat"]:
			level += 1
		elif verb == "end":
			if level == 0:
				return i
			level -= 1
	return -1

func _fill(s: String, vars: Dictionary) -> String:
	for m in _var.search_all(s):
		if vars.has(m.get_string(1)):
			s = s.replace(m.get_string(), vars[m.get_string(1)])
	return s

func _fail(st: Dictionary, message: String) -> void:
	errors.append("line %d: %s" % [st.line + 1, message])
