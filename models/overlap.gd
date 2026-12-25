extends "res://models/model.gd"

var _a: MeshInstance3D
var _b: MeshInstance3D

func build(color: Callable) -> void:
	_a = mesh(SphereMesh.new(), color.call("accent"))
	_b = mesh(SphereMesh.new(), color.call("surface"))

func update(time: float, state: int) -> void:
	var gap := lerpf(3.0, 0.4 if state == 1 else 1.4, smoothstep(0.0, 2.0, time))
	_a.position.x = -gap / 2.0
	_b.position.x = gap / 2.0
