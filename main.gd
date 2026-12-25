extends Control

const Player = preload("res://core/player.gd")
const Highlighter = preload("res://editor/highlighter.gd")
const Timeline = preload("res://editor/timeline.gd")
const Exporter = preload("res://editor/exporter.gd")
const PATH := "res://script.txt"

var player := Player.new()
var editor := CodeEdit.new()
var timeline := Timeline.new()
var errors := ItemList.new()
var status := Label.new()
var exporter := Exporter.new()
var pending := Timer.new()
var playing := false
var rendering := false
var message := ""
var _frames := 0

func _ready() -> void:
	var path := PATH
	for a in OS.get_cmdline_user_args():
		if a == "--render":
			rendering = true
		elif a.begins_with("--file="):
			path = a.substr(7)
	var src := FileAccess.get_file_as_string(path)
	if rendering:
		add_child(player)
		player.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		player.load_script(src)
		playing = true
		return
	var split := HSplitContainer.new()
	add_child(split)
	split.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	editor.custom_minimum_size.x = 640
	editor.gutters_draw_line_numbers = true
	editor.syntax_highlighter = Highlighter.new()
	editor.code_completion_enabled = true
	editor.add_theme_font_size_override("font_size", 22)
	editor.text = src
	split.add_child(editor)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	split.add_child(right)
	var frame := AspectRatioContainer.new()
	frame.ratio = 16.0 / 9.0
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(frame)
	frame.add_child(player)
	right.add_child(timeline)
	var bar := HBoxContainer.new()
	right.add_child(bar)
	for item in [["Play / Pause", _toggle], ["Play from line", _play_here], ["Save", _save],
			["Copy chapters", _copy_chapters], ["Render", _render], ["Cancel", _cancel]]:
		var button := Button.new()
		button.text = item[0]
		button.pressed.connect(item[1])
		bar.add_child(button)
	bar.add_child(status)
	errors.custom_minimum_size.y = 120
	right.add_child(errors)
	errors.item_selected.connect(_go_to_error)
	pending.one_shot = true
	pending.wait_time = 0.25
	add_child(pending)
	pending.timeout.connect(_reload)
	editor.text_changed.connect(_typed)
	editor.code_completion_requested.connect(_complete)
	editor.caret_changed.connect(_jump_to_caret)
	timeline.picked.connect(_seek)
	_reload()

func _process(delta: float) -> void:
	if playing:
		player.seek(minf(player.t + delta, player.total))
		player.sync_audio(true)
		if player.t >= player.total:
			playing = false
	if rendering:
		_frames += 1
		if _frames % 30 == 0 or not playing:
			var f := FileAccess.open("res://out.progress", FileAccess.WRITE)
			if f:
				f.store_string(str(player.t / maxf(player.total, 0.001) if playing else 1.0))
				f.close()
		if not playing:
			get_tree().quit()
		return
	if not playing:
		player.sync_audio(false)
	if exporter.stage != "":
		message = exporter.poll()
	timeline.time = player.t
	timeline.queue_redraw()
	status.text = "%s / %s  %s" % [_clock(player.t), _clock(player.total), message]

func _clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]

func _typed() -> void:
	pending.start()
	var line := editor.get_line(editor.get_caret_line())
	var col := editor.get_caret_column()
	if line.begins_with(">") and col > 0 and line[col - 1] != " ":
		editor.request_code_completion()

func _complete() -> void:
	var words: Array = Highlighter.VERBS.duplicate()
	words.append_array(["sphere", "box", "circle", "rect", "triangle", "accent", "surface", "danger"])
	var names := RegEx.create_from_string("(?m)^>\\s*(?:then )?(?:show|text|bars|code|image) (\\w+)")
	for m in names.search_all(editor.text):
		if m.get_string(1) not in words:
			words.append(m.get_string(1))
	for w in words:
		editor.add_code_completion_option(CodeEdit.KIND_PLAIN_TEXT, w, w)
	editor.update_code_completion_options(true)

func _reload() -> void:
	player.sync_audio(false)
	player.load_script(editor.text)
	timeline.beats = player.beats
	timeline.total = player.total
	errors.clear()
	for problem in player.problems:
		errors.add_item(problem)
	errors.visible = not player.problems.is_empty()

func _seek(time: float) -> void:
	player.sync_audio(false)
	player.seek(time)

func _go_to_error(index: int) -> void:
	var text := errors.get_item_text(index)
	if text.begins_with("line "):
		editor.set_caret_line(text.substr(5).to_int() - 1)
		editor.center_viewport_to_caret()
		editor.grab_focus()

func _beat_at_caret() -> Dictionary:
	for b in player.beats:
		if b.line >= editor.get_caret_line():
			return b
	return {}

func _jump_to_caret() -> void:
	var b := _beat_at_caret()
	if not playing and not b.is_empty():
		player.seek(b.start + maxf(0.0, b.dur - 0.8))

func _play_here() -> void:
	var b := _beat_at_caret()
	if not b.is_empty():
		_seek(b.start)
		playing = true

func _toggle() -> void:
	if player.t >= player.total:
		_seek(0.0)
	playing = not playing

func _save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(editor.text)

func _copy_chapters() -> void:
	var out := PackedStringArray()
	for b in player.beats:
		if b.type == "title":
			out.append("%s %s" % [_clock(b.start), b.text.capitalize()])
	if not out.is_empty() and not out[0].begins_with("0:00 "):
		out.insert(0, "0:00 Intro")
	DisplayServer.clipboard_set("\n".join(out))
	message = "chapters copied"

func _render() -> void:
	if exporter.stage == "":
		playing = false
		_save()
		exporter.start()

func _cancel() -> void:
	exporter.cancel()
	message = "cancelled"
