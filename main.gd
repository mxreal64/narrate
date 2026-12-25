extends Control

const Player = preload("res://core/player.gd")
const PATH := "res://script.txt"

var player := Player.new()
var editor := CodeEdit.new()
var slider := HSlider.new()
var status := Label.new()
var playing := false
var pending := Timer.new()
var rendering := false

func _ready() -> void:
	rendering = "--render" in OS.get_cmdline_user_args()
	var src := FileAccess.get_file_as_string(PATH)
	if rendering:
		add_child(player)
		player.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		player.load_script(src)
		playing = true
		return
	var split := HSplitContainer.new()
	add_child(split)
	split.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	editor.custom_minimum_size.x = 460
	editor.gutters_draw_line_numbers = true
	editor.text = src
	split.add_child(editor)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	split.add_child(right)
	player.size_flags_vertical = SIZE_EXPAND_FILL
	var frame := AspectRatioContainer.new()
	frame.ratio = 16.0 / 9.0
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(frame)
	frame.add_child(player)
	slider.step = 0.01
	right.add_child(slider)
	var bar := HBoxContainer.new()
	right.add_child(bar)
	for item in [["Play / Pause", _toggle], ["Save", _save], ["Render", _render]]:
		var button := Button.new()
		button.text = item[0]
		button.pressed.connect(item[1])
		bar.add_child(button)
	bar.add_child(status)
	pending.one_shot = true
	pending.wait_time = 0.25
	add_child(pending)
	pending.timeout.connect(_reload)
	editor.text_changed.connect(func() -> void: pending.start())
	editor.caret_changed.connect(_jump_to_caret)
	slider.value_changed.connect(func(v: float) -> void: player.sync_audio(false); player.seek(v))
	_reload()

func _process(delta: float) -> void:
	if playing:
		player.seek(minf(player.t + delta, player.total))
		player.sync_audio(true)
		if player.t >= player.total:
			playing = false
			if rendering:
				get_tree().quit()
	if not playing:
		player.sync_audio(false)
	if not rendering:
		slider.set_value_no_signal(player.t)
		status.text = "%.1f / %.1f s  %s" % [player.t, player.total, player.warning]

func _reload() -> void:
	player.load_script(editor.text)
	slider.max_value = player.total

func _jump_to_caret() -> void:
	if playing:
		return
	var line := editor.get_caret_line()
	for b in player.beats:
		if b.line >= line:
			# show the beat fully typed
			player.seek(b.start + maxf(0.0, b.dur - 0.8))
			return

func _toggle() -> void:
	if player.t >= player.total:
		player.t = 0.0
	playing = not playing

func _save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(editor.text)

func _render() -> void:
	_save()
	var root := ProjectSettings.globalize_path("res://")
	OS.create_process(OS.get_executable_path(), ["--path", root, "--write-movie",
		root.path_join("out.avi"), "--resolution", "1920x1080", "--fixed-fps", "60", "--", "--render"])
