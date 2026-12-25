extends SubViewportContainer
## Draws the video at any time t. No await or tweens, so seeking is free.

const Parser = preload("res://core/parser.gd")
const Evaluator = preload("res://core/evaluator.gd")
const Compiler = preload("res://core/compiler.gd")

var beats: Array[Dictionary] = []
var total := 0.0
var t := 0.0
var warning := ""
var cfg := ConfigFile.new()
var _vp := SubViewport.new()
var _env := Environment.new()
var _cam := Camera3D.new()
var _label := Label.new()
var _doc: Compiler
var _nodes: Array[Node] = []

func _ready() -> void:
	stretch = true
	add_child(_vp)
	_vp.size_2d_override = Vector2i(1920, 1080)
	_vp.size_2d_override_stretch = true
	var we := WorldEnvironment.new()
	_env.background_mode = Environment.BG_COLOR
	we.environment = _env
	_vp.add_child(we)
	_vp.add_child(_cam)
	_vp.add_child(DirectionalLight3D.new())
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.offset_left = 40
	_label.offset_right = -40
	_label.offset_bottom = -40
	_vp.add_child(_label)

func load_script(src: String) -> void:
	var parsed := Parser.parse(src)
	cfg = ConfigFile.new()
	var theme_error := ""
	if cfg.load("res://themes/%s/theme.cfg" % parsed.theme) != OK:
		theme_error = "unknown theme '%s'\n" % parsed.theme
		cfg.load("res://themes/plain/theme.cfg")
	_doc = Compiler.new()
	_doc.compile(parsed.statements, cfg)
	beats = _doc.beats
	total = _doc.total
	warning = theme_error + "\n".join(_doc.errors.slice(0, 5))
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	for o in _doc.objects:
		_nodes.append(_make_2d(o) if o.dim == "2d" else _make(o))
	_vp.move_child(_label, -1)
	seek(minf(t, total))

func beat_at(time: float) -> int:
	for i in range(beats.size() - 1, -1, -1):
		if time >= beats[i].start:
			return i
	return 0

func color(role: String) -> Color:
	return cfg.get_value("colors", role, Color.WHITE)

func seek(time: float) -> void:
	t = time
	_env.background_color = color("background")
	for i in _nodes.size():
		var o: Dictionary = _doc.objects[i]
		var n = _nodes[i]
		n.visible = t >= o.born and t < o.died
		if not n.visible:
			continue
		var p: Vector3 = Evaluator.value(o.tracks.pos, o.pos, t)
		var k := maxf(0.001, Evaluator.value(o.tracks.size, o.size, t))
		var c: Color = Evaluator.value(o.tracks.color, o.color, t)
		c.a = Evaluator.value(o.tracks.alpha, 0.0, t)
		if n is Node2D:
			n.position = Vector2(960 + p.x * 180, 450 - p.y * 180)
			n.scale = Vector2.ONE * k
			n.modulate = c
			continue
		n.position = p
		n.scale = Vector3.ONE * k
		if n is Label3D:
			n.modulate = c
			n.outline_modulate.a = c.a
		else:
			(n as MeshInstance3D).material_override.albedo_color = c
	var angle: float = Evaluator.value(_doc.camera.angle, 0.0, t)
	var dist: float = Evaluator.value(_doc.camera.zoom, 10.0, t)
	_cam.position = Vector3(sin(angle) * dist, dist * 0.25, cos(angle) * dist)
	_cam.look_at(Vector3.ZERO)
	_label.text = ""
	if beats.is_empty():
		return
	var b: Dictionary = beats[beat_at(t)]
	_label.add_theme_color_override("font_color", color("text"))
	_label.add_theme_font_size_override("font_size",
		cfg.get_value("text", "title_size" if b.type == "title" else "size", 28) * 1.5)
	_label.text = b.text
	_label.visible_characters = int((t - b.start) * float(cfg.get_value("timing", "type_cps", 38.0)))
	_label.modulate.a = clampf((b.start + b.dur - t) / 0.7, 0.0, 1.0)

func _make(o: Dictionary) -> Node3D:
	var node: Node3D
	if o.shape == "text":
		var label := Label3D.new()
		label.text = o.words
		label.font_size = 96
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		node = label
	else:
		var mi := MeshInstance3D.new()
		var meshes := {"sphere": SphereMesh, "box": BoxMesh, "cylinder": CylinderMesh,
			"capsule": CapsuleMesh, "torus": TorusMesh}
		mi.mesh = meshes[o.shape].new()
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		node = mi
	node.visible = false
	_vp.add_child(node)
	return node

func _make_2d(o: Dictionary) -> Node2D:
	var node := Node2D.new()
	if o.shape == "text":
		var label := Label.new()
		label.text = o.words
		label.add_theme_font_size_override("font_size", 56)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.size = Vector2(1200, 100)
		label.position = -label.size / 2.0
		node.add_child(label)
	else:
		var poly := Polygon2D.new()
		var points := PackedVector2Array()
		if o.shape == "rect":
			points = PackedVector2Array([Vector2(-90, -90), Vector2(90, -90), Vector2(90, 90), Vector2(-90, 90)])
		else:
			for i in 48:
				points.append(Vector2.from_angle(TAU * i / 48.0) * 90.0)
		poly.polygon = points
		node.add_child(poly)
	node.visible = false
	_vp.add_child(node)
	return node
