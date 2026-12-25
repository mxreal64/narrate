extends SubViewportContainer
## Draws the video at any time t. No await or tweens, so seeking is free.

const Parser = preload("res://core/parser.gd")
const Evaluator = preload("res://core/evaluator.gd")
const Registry = preload("res://core/registry.gd")
const Compiler = preload("res://core/compiler.gd")

var beats: Array[Dictionary] = []
var total := 0.0
var t := 0.0
var warning := ""
var problems := PackedStringArray()
var cfg := ConfigFile.new()
var _vp := SubViewport.new()
var _env := Environment.new()
var _cam := Camera3D.new()
var _label := Label.new()
var _doc: Compiler
var _shapes := Registry.scan("res://shapes")
var _nodes: Array[Node] = []
var _sounds: Array = []  # [start, player, started]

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
	problems = _doc.errors.duplicate()
	if theme_error != "":
		problems.insert(0, theme_error.strip_edges())
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	for o in _doc.objects:
		_nodes.append(_make_link(o) if not o.ends.is_empty() else (_make_2d(o) if o.dim == "2d" else _make(o)))
	_vp.move_child(_label, -1)
	for s in _sounds:
		s[1].queue_free()
	_sounds.clear()
	for e in _doc.audio:
		var ap := AudioStreamPlayer.new()
		ap.stream = _stream(e.path, e.loop)
		ap.volume_db = e.db
		add_child(ap)
		_sounds.append([e.start, ap, false])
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
		for end in o.ends:
			var e: Dictionary = _doc.objects[end]
			n.visible = n.visible and t >= e.born and t < e.died
		if not n.visible:
			continue
		var p: Vector3 = Evaluator.value(o.tracks.pos, o.pos, t)
		var k := maxf(0.001, Evaluator.value(o.tracks.size, o.size, t))
		var c: Color = Evaluator.value(o.tracks.color, o.color, t)
		c.a = Evaluator.value(o.tracks.alpha, 0.0, t)
		var pulse := 0.0
		for h in o.pulses:
			if t > h[0] and t < h[0] + h[1]:
				pulse = sin(PI * (t - h[0]) / h[1])
		k *= 1.0 + 0.35 * pulse
		c = c.lerp(Color(color("text"), c.a), pulse * 0.6)
		if not o.ends.is_empty():
			_place_link(n, o, c)
			continue
		if n is Node2D:
			n.position = Vector2(960 + p.x * 180, 450 - p.y * 180)
			n.scale = Vector2(1, k) if o.shape == "bar" else Vector2.ONE * k
			if o.shape == "code":
				_show_mark(n, o)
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
	var look: Vector3 = Evaluator.value(_doc.camera.look, Vector3.ZERO, t)
	_cam.position = look + Vector3(sin(angle) * dist, dist * 0.25, cos(angle) * dist)
	_cam.look_at(look)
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
		mi.mesh = _shapes[o.shape].make()
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		node = mi
	node.visible = false
	_vp.add_child(node)
	return node

func _make_2d(o: Dictionary) -> Node2D:
	var node := Node2D.new()
	if o.shape == "image":
		var sprite := Sprite2D.new()
		var img := Image.load_from_file(o.words)
		if img:
			sprite.texture = ImageTexture.create_from_image(img)
			sprite.scale = Vector2.ONE * (400.0 / img.get_height())
		node.add_child(sprite)
	elif o.shape == "code":
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["monospace"])
		var source := FileAccess.get_file_as_string(o.words).strip_edges(false, true)
		var box := font.get_multiline_string_size(source, HORIZONTAL_ALIGNMENT_LEFT, -1, 32)
		var bg := ColorRect.new()
		bg.color = Color(1, 1, 1, 0.18)
		bg.visible = false
		node.add_child(bg)
		var label := Label.new()
		label.text = source
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 32)
		label.add_theme_constant_override("line_spacing", 0)
		label.position = -box / 2.0
		node.add_child(label)
		node.set_meta("line_height", font.get_height(32))
		node.set_meta("box", box)
	elif o.shape == "bar":
		var bar := Polygon2D.new()
		bar.polygon = PackedVector2Array([Vector2(-60, 0), Vector2(60, 0), Vector2(60, -500), Vector2(-60, -500)])
		node.add_child(bar)
	elif o.shape == "text":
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
		poly.polygon = _shapes[o.shape].make()
		node.add_child(poly)
	node.visible = false
	_vp.add_child(node)
	return node

func _make_link(o: Dictionary) -> Node:
	var node: Node
	if o.dim == "2d":
		node = Node2D.new()
		node.add_child(Line2D.new())
		var head := Polygon2D.new()
		head.polygon = PackedVector2Array([Vector2(0, 0), Vector2(-34, -20), Vector2(-34, 20)])
		head.visible = o.shape == "arrow"
		node.add_child(head)
	else:
		node = Node3D.new()
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.05
		shaft.bottom_radius = 0.05
		shaft.height = 1.0
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.18
		cone.height = 0.36
		for m in [shaft, cone]:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = mat
			node.add_child(mi)
		node.get_child(1).visible = o.shape == "arrow"
	_vp.add_child(node)
	return node

func _end(id: int) -> Vector3:
	var o: Dictionary = _doc.objects[id]
	return Evaluator.value(o.tracks.pos, o.pos, t)

func _place_link(n, o: Dictionary, c: Color) -> void:
	var a := _end(o.ends[0])
	var b := _end(o.ends[1])
	var gap := b - a
	n.visible = gap.length() > 1.3
	if not n.visible:
		return
	var dir := gap.normalized()
	a += dir * 0.6
	b -= dir * 0.6
	if o.dim == "2d":
		var from := Vector2(960 + a.x * 180, 450 - a.y * 180)
		var to := Vector2(960 + b.x * 180, 450 - b.y * 180)
		var line: Line2D = n.get_child(0)
		line.width = 10.0
		line.points = PackedVector2Array([from, to.move_toward(from, 24.0 if o.shape == "arrow" else 0.0)])
		n.get_child(1).position = to
		n.get_child(1).rotation = (to - from).angle()
		n.modulate = c
	else:
		var length := a.distance_to(b)
		n.position = (a + b) / 2.0
		n.quaternion = Quaternion(Vector3.UP, dir)
		n.get_child(0).scale.y = length
		n.get_child(1).position.y = length / 2.0
		n.get_child(0).material_override.albedo_color = c

func _show_mark(n, o: Dictionary) -> void:
	var bg: ColorRect = n.get_child(0)
	bg.visible = false
	for m in o.marks:
		if t >= m[0]:
			var h: float = n.get_meta("line_height")
			var box: Vector2 = n.get_meta("box")
			bg.position = -box / 2.0 + Vector2(-12, (m[1] - 1) * h)
			bg.size = Vector2(box.x + 24, (m[2] - m[1] + 1) * h)
			bg.visible = true

func _stream(path: String, loop: bool) -> AudioStream:
	var s: AudioStream
	match path.get_extension().to_lower():
		"ogg":
			s = AudioStreamOggVorbis.load_from_file(path)
		"mp3":
			s = AudioStreamMP3.load_from_file(path)
		"wav":
			return AudioStreamWAV.load_from_file(path)
	if s:
		s.set("loop", loop)
	return s

## Call after seek. Passing false stops everything, so the next true resyncs.
func sync_audio(on: bool) -> void:
	for s in _sounds:
		var ap: AudioStreamPlayer = s[1]
		if not on:
			ap.stop()
			s[2] = false
		elif not s[2] and t >= s[0] and ap.stream:
			var offset: float = t - s[0]
			var length: float = ap.stream.get_length()
			if ap.stream.get("loop"):
				ap.play(fposmod(offset, length))
			elif offset < length:
				ap.play(offset)
			s[2] = true
