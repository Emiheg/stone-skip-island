class_name Stone
extends MeshInstance3D

const DEFAULT_RADIUS := 1.4
const DEFAULT_THICKNESS := 0.35

var surface_material := StandardMaterial3D.new()

func _init() -> void:
	_configure_material()

func _ready() -> void:
	mesh = _create_mesh()
	material_override = surface_material

func _configure_material() -> void:
	surface_material.albedo_color = Color(0.82, 0.84, 0.88)
	surface_material.roughness = 0.55

func _create_mesh() -> CylinderMesh:
	var disc := CylinderMesh.new()
	disc.top_radius = DEFAULT_RADIUS
	disc.bottom_radius = DEFAULT_RADIUS
	disc.height = DEFAULT_THICKNESS
	return disc

func apply_throw_preview(local_height: float, front_tilt_deg: float, side_tilt_deg: float) -> void:
	position = Vector3(0.0, local_height, 0.0)
	rotation_degrees = _tilt_rotation_degrees(front_tilt_deg, side_tilt_deg)

func set_simulation_position(sim_position: Vector3, front_tilt_deg: float = 0.0, side_tilt_deg: float = 0.0) -> void:
	position = sim_position
	rotation_degrees = _tilt_rotation_degrees(front_tilt_deg, side_tilt_deg)

static func _tilt_rotation_degrees(front_tilt_deg: float, side_tilt_deg: float) -> Vector3:
	# Disc lies flat on XZ with forward along +X. Front tilt pitches in the X-Y plane.
	return Vector3(side_tilt_deg, 0.0, -front_tilt_deg)
