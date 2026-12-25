extends RefCounted
## Renders in a second Godot process, then converts to MP4 with ffmpeg.

var stage := ""
var _pid := -1
var _root := ProjectSettings.globalize_path("res://")

func start() -> void:
	DirAccess.remove_absolute(_root.path_join("out.progress"))
	_pid = OS.create_process(OS.get_executable_path(), ["--path", _root, "--write-movie",
		_root.path_join("out.avi"), "--fixed-fps", "60", "--", "--render"])
	stage = "render"

func cancel() -> void:
	if stage != "":
		OS.kill(_pid)
		stage = ""

## Returns a status line. Call while stage is not empty.
func poll() -> String:
	var done := FileAccess.get_file_as_string("res://out.progress").to_float()
	if OS.is_process_running(_pid):
		return "rendering %d%%" % int(done * 100) if stage == "render" else "encoding MP4..."
	if stage == "render":
		if done < 1.0:
			stage = ""
			return "render stopped early"
		_pid = OS.create_process("ffmpeg", ["-y", "-i", _root.path_join("out.avi"), "-c:v", "libx264",
			"-crf", "20", "-pix_fmt", "yuv420p", "-c:a", "aac", "-movflags", "+faststart", _root.path_join("out.mp4")])
		stage = "encode"
		return "encoding MP4..."
	stage = ""
	return "saved out.mp4" if OS.get_process_exit_code(_pid) == 0 else "ffmpeg failed; out.avi is saved"
