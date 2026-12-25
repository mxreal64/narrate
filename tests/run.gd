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

	c = build("> define dot n x\n> show $n at $x,0\n> end\n> dot a -2\n> then dot b 2")
	check(c.errors.is_empty() and c.objects.size() == 2 and c.objects[1].born > 0.0, "define: " + str(c.errors))
	c = build("> repeat 3\n> show s$i at $i,0\n> end")
	check(c.errors.is_empty() and c.objects.size() == 3, "repeat: " + str(c.errors))
	check(build("> repeat 2\n> show a").errors.size() == 1, "missing end")
	check(build("> define f\n> f\n> end\n> f").errors.size() == 1, "recursion stops")
	c = build("> scene 2d\n> show t as triangle\n> blink t")
	check(c.errors.is_empty(), "registry: " + str(c.errors))

	c = build("> bars b 2,4\n> code k \"code/hash.py\"\n> mark k 2-3")
	check(c.errors.is_empty() and c.objects.size() == 3, "media: " + str(c.errors))
	check(is_equal_approx(c.objects[0].size, 0.5) and c.objects[2].marks.size() == 1, "bar height and mark")
	check(build("> image x \"images/none.png\"\n> sound \"audio/none.ogg\"").errors.size() == 2, "missing files")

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

	for file in ["res://main.gd", "res://editor/highlighter.gd", "res://editor/timeline.gd", "res://editor/exporter.gd"]:
		check(load(file).can_instantiate(), "loads: " + file)
	var app: Control = load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	app.editor.text = "> fly a"
	app._reload()
	check(app.errors.item_count == 1, "error list")

	print("all tests passed" if failed == 0 else "%d failed" % failed)
	quit(1 if failed else 0)
