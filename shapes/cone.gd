const DIM := "3d"

static func make() -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	return m
