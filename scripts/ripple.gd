class_name Ripple
extends Node3D

const SEGMENTS := 64
const WATER_OFFSET := 0.08

var ring_material := StandardMaterial3D.new()
var _ring_mesh: MeshInstance3D

func _init() -> void:
	_configure_material()
	_ring_mesh = MeshInstance3D.new()
	add_child(_ring_mesh)

func _configure_material() -> void:
	ring_material.albedo_color = Color(0.42, 0.8, 1.0, 0.55)
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED

func setup(world_position: Vector3, radius: float, event_type: String, reached_horizon: bool, preserve_height: bool = false) -> void:
	if preserve_height:
		position = world_position
	else:
		position = Vector3(world_position.x, WATER_OFFSET, world_position.z)
	_apply_color(event_type, reached_horizon)
	_ring_mesh.mesh = _create_circle_mesh(radius)
	_ring_mesh.material_override = ring_material

func _apply_color(event_type: String, reached_horizon: bool) -> void:
	if event_type == "plump":
		ring_material.albedo_color = Color(0.98, 0.37, 0.32, 0.75)
	elif reached_horizon:
		ring_material.albedo_color = Color(1.0, 0.88, 0.28, 0.9)
	else:
		ring_material.albedo_color = Color(0.42, 0.8, 1.0, 0.55)

func _create_circle_mesh(radius: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	for segment_index in range(SEGMENTS):
		var angle := TAU * float(segment_index) / float(SEGMENTS)
		vertices.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
	vertices.append(vertices[0])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP, arrays)
	return mesh
