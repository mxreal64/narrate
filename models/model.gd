extends Node3D
## Base class. Ask for color roles, never hardcode colors.
## update() must depend only on its arguments, or seeking breaks.

func build(_color: Callable) -> void:
	pass

func update(_time: float, _state: int) -> void:
	pass

func mesh(m: Mesh, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mi.mesh = m
	mi.material_override = mat
	add_child(mi)
	return mi
