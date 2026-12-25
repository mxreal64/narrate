extends RefCounted
## Text -> statements. Syntax only: no timing, no names, no theme values.

static func parse(src: String) -> Dictionary:
	var out: Array[Dictionary] = []
	var theme := "plain"
	var buf := PackedStringArray()
	var start := 0
	var tokens := RegEx.create_from_string("\"[^\"]*\"|\\S+")
	var lines := src.replace("\r\n", "\n").split("\n")
	lines.append("")
	for i in lines.size():
		var s := lines[i].strip_edges()
		if s.begins_with("//"):
			continue
		if s == "" or s == "---" or s.begins_with("# ") or s.begins_with(">"):
			if not buf.is_empty():
				out.append({"kind": "text", "text": "\n".join(buf), "line": start})
				buf = PackedStringArray()
		else:
			if buf.is_empty():
				start = i
			buf.append(s)
			continue
		if s == "---":
			out.append({"kind": "scene", "line": i})
		elif s.begins_with("# "):
			out.append({"kind": "title", "text": s.substr(2), "line": i})
		elif s.begins_with(">"):
			var a := s.substr(1).strip_edges()
			var cue := ""
			if a.begins_with("on "):
				var colon := a.find(":")
				cue = a.substr(3).strip_edges() if colon < 0 else a.substr(3, colon - 3).strip_edges()
				a = "" if colon < 0 else a.substr(colon + 1)
			var w: Array[String] = []
			for m in tokens.search_all(a):
				w.append(m.get_string())
			if w.size() > 1 and w[0] == "theme":
				theme = w[1]
			else:
				out.append({"kind": "action", "words": w, "cue": cue, "line": i})
	return {"theme": theme, "statements": out}
