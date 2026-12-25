extends SyntaxHighlighter

const VERBS := ["show", "text", "move", "scale", "color", "hide", "clear", "wait", "hold", "scene", "camera",
	"focus", "highlight", "line", "arrow", "group", "define", "repeat", "end", "then", "on", "theme",
	"image", "code", "bars", "mark", "music", "sound", "blink"]
const PLAIN := Color("e8e4da")
const ACTION := Color("9aa5b1")

var _tokens := RegEx.create_from_string("\"[^\"]*\"|\\{\\w+\\}|\\$\\w+|-?\\d[\\d.,-]*|\\w+")

func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var s := get_text_edit().get_line(line)
	var st := s.strip_edges()
	if st.begins_with("//"):
		return {0: {"color": Color("6b7280")}}
	if st.begins_with("#") or st == "---":
		return {0: {"color": Color("e0b453")}}
	var action := st.begins_with(">")
	var base := ACTION if action else PLAIN
	var out := {0: {"color": base}}
	for m in _tokens.search_all(s):
		var w := m.get_string()
		var c := base
		if w.begins_with("{") or w.begins_with("$"):
			c = Color("d98cc3")
		elif action and w.begins_with("\""):
			c = Color("8fbf7f")
		elif action and (w[0].is_valid_int() or w[0] == "-"):
			c = Color("e39a6b")
		elif action and w in VERBS:
			c = Color("6cb0f0")
		if c != base:
			out[m.get_start()] = {"color": c}
			out[m.get_end()] = {"color": base}
	return out
