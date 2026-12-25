extends SceneTree
## godot --headless --path . -s tests/run.gd

const Parser = preload("res://core/parser.gd")
const Compiler = preload("res://core/compiler.gd")
const Player = preload("res://core/player.gd")

var failed := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL: " + what)

func build(src: String) -> Compiler:
	var cfg := ConfigFile.new()
	cfg.load("res://themes/plain/theme.cfg")
	var c := Compiler.new()
	c.compile(Parser.parse(src).statements, cfg)
	return c

func snapshot(p: Player) -> String:
	var out := [p._label.text, p._label.visible_characters, p._cam.position]
	for n in p._nodes:
		out.append([n.visible, n.position, n.scale] if n.visible else false)
	return str(out)

func _initialize() -> void:
	await process_frame
	var sample := FileAccess.get_file_as_string("res://script.txt")
	check(build(sample).errors.is_empty(), "sample compiles: " + str(build(sample).errors))
	check(Parser.parse("> theme archive").theme == "archive", "theme")

	var c := build("> show a\n> then move a to right over 2s")
	check(is_equal_approx(c.objects[0].tracks.pos[0][0], 1.0), "then")

	c = build("ab {x}cd\n> on x: show a")
	check(c.errors.is_empty() and c.beats[0].text == "ab cd", "cue is hidden")
	check(c.objects.size() == 1 and is_equal_approx(c.objects[0].born, 3.0 / 38.0), "cue time")

	check(is_equal_approx(build("Hi.\n> hold 2").total - build("Hi.").total, 2.0), "hold")

	for bad in ["> wait abc", "> show a in purple", "> show a\n> show a", "> move ghost to left",
			"hi {x} there", "> show a at nowhere", "> show a size big", "> on y: show a", "> fly a"]:
		var errors := build(bad).errors
		check(errors.size() == 1, "one error for %s, got %s" % [bad, errors])

	var hashmap := FileAccess.get_file_as_string("res://examples/hashmap.txt")
	c = build(hashmap)
	check(c.errors.is_empty(), "hashmap: " + str(c.errors))
	check(c.objects.size() == 11, "8 slots, key, hash, arrow")
	check(build("> show r as row of 3 boxes\n> move r[3] to left").errors.size() == 1, "bad index")

	var p := Player.new()
	p.size = Vector2(640, 360)
	root.add_child(p)
	p.load_script(sample)
	for time in [0.5, 4.0, p.total * 0.5, p.total - 0.1]:
		p.seek(time)
		var direct := snapshot(p)
		p.seek(p.total)
		p.seek(0.0)
		p.seek(time)
		check(snapshot(p) == direct, "scrub %.1f" % time)

	p.load_script(hashmap)
	p.seek(p.total - 1.0)
	var later := snapshot(p)
	p.seek(0.0)
	p.seek(p.total - 1.0)
	check(snapshot(p) == later, "scrub hashmap")

	print("all tests passed" if failed == 0 else "%d failed" % failed)
	quit(1 if failed else 0)
