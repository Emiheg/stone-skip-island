class_name HorizonSkyDrawer
extends Node3D

const MASK_WIDTH := 4096
const MASK_HEIGHT := 2048
const UPWARD_SCALE := 0.14
const LATERAL_SCALE := 0.28
const PATH_BRUSH_UV := 0.00000012
const RIPPLE_BRUSH_UV := 0.0018
const RIPPLE_SIZE_SCALE := 0.1

var _mask_image: Image
var _mask_texture: ImageTexture
var _sky_manager: SkyManager

func _ready() -> void:
	_mask_image = Image.create(MASK_WIDTH, MASK_HEIGHT, false, Image.FORMAT_RF)
	_mask_texture = ImageTexture.create_from_image(_mask_image)
	_fill_mask(0.0)

func setup(sky_manager: SkyManager) -> void:
	_sky_manager = sky_manager
	_sky_manager.set_reveal_mask(_mask_texture)

func get_mask_texture() -> ImageTexture:
	return _mask_texture

func clear() -> void:
	_fill_mask(0.0)
	_push_mask()

func update_from_simulation(
	result: Dictionary,
	visible_path_index: int,
	horizon_path_index: int,
	horizon_distance: float,
	camera: Camera3D,
) -> void:
	if result.is_empty() or horizon_path_index < 0 or visible_path_index < horizon_path_index:
		clear()
		return

	_fill_mask(0.0)

	var path: Array = result["path"]
	var cross_point: Vector3 = path[horizon_path_index]
	var sky_points: Array[Vector3] = []

	for point_index in range(horizon_path_index, visible_path_index + 1):
		sky_points.append(_sim_to_sky(path[point_index], cross_point, horizon_distance, camera))

	for point_index in range(sky_points.size() - 1):
		_paint_line_on_mask(camera, sky_points[point_index], sky_points[point_index + 1], PATH_BRUSH_UV)

	for event in result["events"]:
		if event["path_index"] > visible_path_index:
			continue
		if event["path_index"] < horizon_path_index:
			continue

		var event_position: Vector3 = event["position"]
		if event_position.x < horizon_distance:
			continue

		var sky_position := _sim_to_sky(event_position, cross_point, horizon_distance, camera)
		var ripple_radius: float = clampf(event["ripple_strength"] * 0.35, 1.5, 14.0)
		var uv_radius := _world_radius_to_uv_radius(ripple_radius, sky_position, camera) * RIPPLE_SIZE_SCALE
		_paint_disc_on_mask(camera, sky_position, maxf(RIPPLE_BRUSH_UV, uv_radius))

	_push_mask()

func _push_mask() -> void:
	_mask_texture.update(_mask_image)
	if _sky_manager != null:
		_sky_manager.set_reveal_mask(_mask_texture)

func _fill_mask(value: float) -> void:
	_mask_image.fill(Color(value, value, value, 1.0))

func _world_direction_to_uv(world_point: Vector3, camera: Camera3D) -> Vector2:
	var direction := (world_point - camera.global_position).normalized()
	var yaw := atan2(direction.x, direction.z)
	var pitch := asin(clampf(direction.y, -1.0, 1.0))
	return Vector2(yaw / TAU + 0.5, pitch / PI + 0.5)

func _world_radius_to_uv_radius(world_radius: float, world_point: Vector3, camera: Camera3D) -> float:
	var distance := maxf(1.0, camera.global_position.distance_to(world_point))
	return world_radius / distance * 0.55

func _paint_line_on_mask(camera: Camera3D, from: Vector3, to: Vector3, brush_uv: float) -> void:
	var from_uv := _world_direction_to_uv(from, camera)
	var to_uv := _world_direction_to_uv(to, camera)
	if absf(from_uv.x - to_uv.x) > 0.5:
		var mid_high := Vector3(from.lerp(to, 0.5).x, from.lerp(to, 0.5).y + 0.01, from.lerp(to, 0.5).z)
		_paint_line_on_mask(camera, from, mid_high, brush_uv)
		_paint_line_on_mask(camera, mid_high, to, brush_uv)
		return

	var steps := maxi(8, int(from_uv.distance_to(to_uv) * float(MASK_WIDTH) * 2.0))
	for step_index in range(steps + 1):
		var t := float(step_index) / float(steps)
		var uv := from_uv.lerp(to_uv, t)
		_paint_disc_uv(uv, brush_uv)

func _paint_disc_on_mask(camera: Camera3D, world_point: Vector3, brush_uv: float) -> void:
	_paint_disc_uv(_world_direction_to_uv(world_point, camera), brush_uv)

func _paint_disc_uv(center_uv: Vector2, radius_uv: float) -> void:
	var pixel_center := Vector2i(
		int(clampf(center_uv.x * float(MASK_WIDTH), 0.0, float(MASK_WIDTH - 1))),
		int(clampf(center_uv.y * float(MASK_HEIGHT), 0.0, float(MASK_HEIGHT - 1))),
	)
	var pixel_radius := maxi(1, int(radius_uv * float(MASK_WIDTH)))
	for offset_y in range(-pixel_radius, pixel_radius + 1):
		for offset_x in range(-pixel_radius, pixel_radius + 1):
			if offset_x * offset_x + offset_y * offset_y > pixel_radius * pixel_radius:
				continue
			var pixel := pixel_center + Vector2i(offset_x, offset_y)
			if pixel.x < 0 or pixel.y < 0 or pixel.x >= MASK_WIDTH or pixel.y >= MASK_HEIGHT:
				continue
			_mask_image.set_pixel(pixel.x, pixel.y, Color(1.0, 1.0, 1.0))

func _sim_to_sky(sim_position: Vector3, cross_point: Vector3, horizon_distance: float, camera: Camera3D) -> Vector3:
	var forward_beyond := sim_position.x - horizon_distance
	var lateral := sim_position.z - cross_point.z
	var anchor := Vector3(horizon_distance, cross_point.y, cross_point.z)

	var cam_basis := camera.global_transform.basis
	var cam_up := cam_basis.y.normalized()
	var cam_right := cam_basis.x.normalized()
	var cam_forward := (-cam_basis.z).normalized()

	return (
		anchor
		+ cam_up * forward_beyond * UPWARD_SCALE
		+ cam_right * lateral * LATERAL_SCALE
		+ cam_forward * forward_beyond * 0.04
	)
