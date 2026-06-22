extends Node3D

const StoneSkipSimulatorScript := preload("res://scripts/stone_skip_simulator.gd")
const StoneScript := preload("res://scripts/stone.gd")
const RippleScript := preload("res://scripts/ripple.gd")
const HORIZON_DISTANCE := 900.0
const DEFAULT_MAX_BOUNCES := 1000
const PANEL_WIDTH := 310.0

var throw_power := 8.0
var weight := 2.0
var start_height := 3.0
var launch_angle_deg := 3.0
var front_tilt_deg := -1.0
var side_tilt_deg := 0.0
var spin := 5.0
var max_bounces := DEFAULT_MAX_BOUNCES

var result := {}
var sliders: Dictionary = {}
var summary_label: Label
var panel_container: PanelContainer
var preview_host: Control

var animation_progress := 0.0
var is_throwing := false
var active_stone: Stone
var preview_stone: Stone

const PREVIEW_PROPERTIES: Array[String] = [
	"start_height",
	"front_tilt_deg",
	"side_tilt_deg",
]

@onready var view_container: SubViewportContainer = $GameView/ViewContainer
@onready var subviewport: SubViewport = $GameView/ViewContainer/SubViewport
@onready var world: Node3D = $GameView/ViewContainer/SubViewport/World
@onready var world_environment: WorldEnvironment = $GameView/ViewContainer/SubViewport/World/WorldEnvironment
@onready var sky_manager: SkyManager = $GameView/ViewContainer/SubViewport/World/SkyManager
@onready var horizon_sky_drawer: HorizonSkyDrawer = $GameView/ViewContainer/SubViewport/World/HorizonSkyDrawer
@onready var camera: Camera3D = $GameView/ViewContainer/SubViewport/World/Camera3D
@onready var throw_origin: Node3D = $GameView/ViewContainer/SubViewport/World/ThrowOrigin
@onready var path_mesh: MeshInstance3D = $GameView/ViewContainer/SubViewport/World/PathMesh
@onready var event_container: Node3D = $GameView/ViewContainer/SubViewport/World/EventContainer
@onready var stone_container: Node3D = $GameView/ViewContainer/SubViewport/World/StoneContainer

func _ready() -> void:
	_setup_world()
	_setup_preview_stone()
	_build_ui()
	get_viewport().size_changed.connect(_sync_layout)
	_sync_layout()
	_run_simulation()

func _process(delta: float) -> void:
	if not is_throwing or result.is_empty() or active_stone == null:
		return

	var path: Array = result["path"]
	animation_progress += StoneSkipSimulatorScript.FPS * delta
	if animation_progress >= path.size() - 1:
		animation_progress = path.size() - 1
		is_throwing = false
		_on_throw_finished()

	_update_throw_visuals()

func _setup_world() -> void:
	camera.current = true

	if world_environment.environment == null:
		world_environment.environment = Environment.new()
	sky_manager.setup(world_environment.environment, horizon_sky_drawer.get_mask_texture())
	horizon_sky_drawer.setup(sky_manager)

	var path_material := StandardMaterial3D.new()
	path_material.albedo_color = Color(0.92, 0.96, 1.0, 0.85)
	path_material.emission_enabled = true
	path_material.emission = Color(0.45, 0.62, 0.82)
	path_material.emission_energy_multiplier = 0.35
	path_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	path_mesh.material_override = path_material

func _setup_preview_stone() -> void:
	preview_stone = StoneScript.new()
	preview_stone.name = "PreviewStone"
	preview_stone.surface_material.albedo_color = Color(0.72, 0.8, 0.88)
	throw_origin.add_child(preview_stone)
	_update_preview_stone()

func _build_ui() -> void:
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)

	panel_container = PanelContainer.new()
	panel_container.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	panel_container.size = Vector2(PANEL_WIDTH, _get_viewport_size().y)
	ui_layer.add_child(panel_container)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel_container.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	margin.add_child(layout)

	var title := Label.new()
	title.text = "Stone Skip Simulation"
	title.add_theme_font_size_override("font_size", 18)
	layout.add_child(title)

	_add_slider(layout, "Throw Power", "throw_power", 1.0, 500.0, throw_power, 1.0)
	_add_slider(layout, "Weight", "weight", 0.25, 10.0, weight, 0.1)
	_add_slider(layout, "Start Height", "start_height", 0.0, 40.0, start_height, 0.125)
	_add_slider(layout, "Launch Angle", "launch_angle_deg", -30.0, 25.0, launch_angle_deg, 0.5)
	_add_slider(layout, "Front Tilt", "front_tilt_deg", -20.0, 28.0, front_tilt_deg, 0.5)
	_add_slider(layout, "Side Tilt", "side_tilt_deg", -30.0, 30.0, side_tilt_deg, 0.5)
	_add_slider(layout, "Spin", "spin", 0.0, 40.0, spin, 0.05)
	_add_slider(layout, "Max Bounces", "max_bounces", 10.0, 3000.0, max_bounces, 10.0)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 8)
	layout.add_child(button_row)

	var throw_button := Button.new()
	throw_button.text = "Throw"
	throw_button.pressed.connect(_throw)
	button_row.add_child(throw_button)

	var reset_button := Button.new()
	reset_button.text = "Reset"
	reset_button.pressed.connect(_reset_defaults)
	button_row.add_child(reset_button)

	summary_label = Label.new()
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(summary_label)

	preview_host = Control.new()
	preview_host.custom_minimum_size = Vector2(0.0, 110.0)
	preview_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_host.draw.connect(_draw_tilt_previews)
	layout.add_child(preview_host)

func _add_slider(parent: VBoxContainer, label_text: String, property_name: String, min_value: float, max_value: float, value: float, step: float) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	parent.add_child(row)

	var label := Label.new()
	label.text = "%s: %s" % [label_text, _format_slider_value(value, step)]
	row.add_child(label)

	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)

	sliders[property_name] = {
		"slider": slider,
		"label": label,
		"title": label_text,
		"step": step,
	}
	slider.value_changed.connect(func(new_value: float) -> void:
		if property_name == "max_bounces":
			set(property_name, int(new_value))
		else:
			set(property_name, new_value)
		label.text = "%s: %s" % [label_text, _format_slider_value(new_value, step)]
		if property_name in PREVIEW_PROPERTIES:
			_update_preview_stone()
		_run_simulation()
	)

func _run_simulation() -> void:
	result = StoneSkipSimulatorScript.simulate({
		"throw_power": throw_power,
		"weight": weight,
		"start_height": start_height,
		"launch_angle_deg": launch_angle_deg,
		"front_tilt_deg": front_tilt_deg,
		"side_tilt_deg": side_tilt_deg,
		"spin": spin,
		"max_bounces": max_bounces,
		"horizon_distance": HORIZON_DISTANCE,
	})
	is_throwing = false
	_clear_stone()
	_clear_throw_visuals()
	_update_summary()
	_show_preview_stone()
	if preview_host != null:
		preview_host.queue_redraw()

func _throw() -> void:
	result = StoneSkipSimulatorScript.simulate({
		"throw_power": throw_power,
		"weight": weight,
		"start_height": start_height,
		"launch_angle_deg": launch_angle_deg,
		"front_tilt_deg": front_tilt_deg,
		"side_tilt_deg": side_tilt_deg,
		"spin": spin,
		"max_bounces": max_bounces,
		"horizon_distance": HORIZON_DISTANCE,
	})
	_update_summary()
	if preview_host != null:
		preview_host.queue_redraw()

	if result.is_empty() or result["path"].is_empty():
		return

	_clear_stone()
	_clear_throw_visuals()
	_hide_preview_stone()

	active_stone = StoneScript.new()
	stone_container.add_child(active_stone)
	active_stone.set_simulation_position(result["path"][0], front_tilt_deg, side_tilt_deg)

	animation_progress = 0.0
	is_throwing = true
	_update_throw_visuals()

func _clear_stone() -> void:
	if active_stone != null and is_instance_valid(active_stone):
		active_stone.queue_free()
	active_stone = null

func _clear_throw_visuals() -> void:
	path_mesh.mesh = null
	for child in event_container.get_children():
		child.queue_free()
	horizon_sky_drawer.clear()

func _update_preview_stone() -> void:
	if preview_stone == null or not is_instance_valid(preview_stone):
		return

	preview_stone.apply_throw_preview(maxf(0.0, start_height), front_tilt_deg, side_tilt_deg)
	preview_stone.visible = not is_throwing

func _hide_preview_stone() -> void:
	if preview_stone != null:
		preview_stone.visible = false

func _show_preview_stone() -> void:
	_update_preview_stone()

func _on_throw_finished() -> void:
	_clear_stone()
	_show_preview_stone()

func _reset_defaults() -> void:
	throw_power = 8.0
	weight = 2.0
	start_height = 6.0
	launch_angle_deg = 7.0
	front_tilt_deg = 5.0
	side_tilt_deg = 0.0
	spin = 0.7
	max_bounces = DEFAULT_MAX_BOUNCES
	for property_name in sliders:
		sliders[property_name]["slider"].value = get(property_name)
	_run_simulation()

func _sync_layout() -> void:
	var viewport_size := _get_viewport_size()
	var game_width := maxf(1.0, viewport_size.x - PANEL_WIDTH)
	var game_height := maxf(1.0, viewport_size.y)

	view_container.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view_container.offset_left = PANEL_WIDTH
	view_container.offset_top = 0.0
	view_container.offset_right = viewport_size.x
	view_container.offset_bottom = viewport_size.y
	subviewport.size = Vector2i(int(game_width), int(game_height))

	if panel_container != null:
		panel_container.size = Vector2(PANEL_WIDTH, viewport_size.y)
	if preview_host != null:
		preview_host.queue_redraw()

func _update_summary() -> void:
	if summary_label == null or result.is_empty():
		return

	var events: Array = result["events"]
	var bounces := 0
	for event in events:
		if event["type"] == "bounce":
			bounces += 1

	var last_distance := 0.0
	if not events.is_empty():
		last_distance = events.back()["position"].x

	var entry_text := ""
	if not events.is_empty():
		var first_event: Dictionary = events[0]
		entry_text = "\nFirst impact angle: %.1f deg\nFirst entry angle: %.1f deg\nFirst side tilt: %.1f deg" % [
			first_event["impact_angle_deg"],
			first_event["entry_angle_deg"],
			first_event["side_tilt_deg"],
		]

	var plump_text := ""
	if result["final_reason"] == "plump" and not result["plump_reason"].is_empty():
		plump_text = "\nPlump reason: %s" % result["plump_reason"]

	summary_label.text = "Result: %s\nSpeed: %.1f\nBounces: %d\nDistance: %.1f\nHorizon reached: %s%s%s" % [
		result["final_reason"],
		result["calculated_speed"],
		bounces,
		last_distance,
		"yes" if result["reached_horizon"] else "no",
		entry_text,
		plump_text,
	]

func _update_throw_visuals() -> void:
	var visible_index := _get_visible_path_index()
	var horizon_index := _get_horizon_path_index()
	var crossed_horizon := horizon_index >= 0 and visible_index >= horizon_index

	if crossed_horizon:
		horizon_sky_drawer.update_from_simulation(
			result, visible_index, horizon_index, HORIZON_DISTANCE, camera
		)
	else:
		horizon_sky_drawer.clear()

	_update_path_mesh(visible_index, horizon_index, crossed_horizon)
	_update_stone_position(crossed_horizon)
	_update_event_markers(visible_index, horizon_index, crossed_horizon)

func _get_horizon_path_index() -> int:
	if result.is_empty():
		return -1

	var path: Array = result["path"]
	for point_index in range(path.size()):
		if path[point_index].x >= HORIZON_DISTANCE:
			return point_index
	return -1

func _update_path_mesh(visible_index: int, horizon_index: int, crossed_horizon: bool) -> void:
	if result.is_empty():
		path_mesh.mesh = null
		return

	var path: Array = result["path"]
	if path.size() < 2:
		path_mesh.mesh = null
		return

	var end_index := visible_index
	if crossed_horizon and horizon_index >= 0:
		end_index = mini(visible_index, horizon_index)

	var vertices := PackedVector3Array()
	for point_index in range(end_index + 1):
		vertices.append(path[point_index])

	if vertices.size() < 2:
		path_mesh.mesh = null
		return

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP, arrays)
	path_mesh.mesh = mesh

func _update_stone_position(crossed_horizon: bool) -> void:
	if active_stone == null or result.is_empty() or result["path"].is_empty():
		return

	var path: Array = result["path"]
	var index := clampf(animation_progress, 0.0, path.size() - 1)
	var lower_index := int(floor(index))
	var upper_index := mini(lower_index + 1, path.size() - 1)
	var blend := index - lower_index
	var sim_position: Vector3 = path[lower_index].lerp(path[upper_index], blend)

	if crossed_horizon and sim_position.x >= HORIZON_DISTANCE:
		active_stone.visible = false
		return

	active_stone.visible = true
	active_stone.set_simulation_position(sim_position, front_tilt_deg, side_tilt_deg)

func _update_event_markers(visible_index: int, horizon_index: int, crossed_horizon: bool) -> void:
	for child in event_container.get_children():
		child.queue_free()

	if result.is_empty():
		return

	for event in result["events"]:
		if event["path_index"] > visible_index:
			continue
		if crossed_horizon and horizon_index >= 0 and event["path_index"] >= horizon_index:
			continue
		if event["position"].x >= HORIZON_DISTANCE:
			continue

		var radius: float = clampf(event["ripple_strength"] * 0.35, 1.5, 14.0)
		var ripple = RippleScript.new()
		ripple.setup(event["position"], radius, event["type"], event.get("reached_horizon", false))
		event_container.add_child(ripple)

func _draw_tilt_previews() -> void:
	if preview_host == null:
		return

	var host_size := preview_host.size
	var box_size := Vector2(minf(190.0, (host_size.x - 28.0) / 3.0), 92.0)
	var start_x := 0.0
	var top_y := 0.0
	var second_x := start_x + box_size.x + 14.0
	var third_x := second_x + box_size.x + 14.0

	_draw_single_tilt_preview(Rect2(Vector2(start_x, top_y), box_size), "Front tilt", front_tilt_deg, Color(0.97, 0.82, 0.34))
	_draw_single_tilt_preview(Rect2(Vector2(second_x, top_y), box_size), "Side tilt", side_tilt_deg, Color(0.42, 0.83, 1.0))
	_draw_trajectory_preview(Rect2(Vector2(third_x, top_y), box_size))

func _draw_single_tilt_preview(rect: Rect2, title: String, angle_deg: float, stone_color: Color) -> void:
	preview_host.draw_rect(rect, Color(0.04, 0.07, 0.09, 0.88), true)
	preview_host.draw_rect(rect, Color(0.32, 0.52, 0.56, 0.75), false, 1.0)

	var font := ThemeDB.fallback_font
	preview_host.draw_string(font, rect.position + Vector2(10.0, 20.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.86, 0.94, 0.96))
	preview_host.draw_string(font, rect.position + Vector2(rect.size.x - 58.0, 20.0), "%.1f deg" % angle_deg, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(0.82, 0.9, 0.92))

	var water_y := rect.position.y + rect.size.y - 24.0
	var water_start := Vector2(rect.position.x + 16.0, water_y)
	var water_end := Vector2(rect.position.x + rect.size.x - 16.0, water_y)
	preview_host.draw_line(water_start, water_end, Color(0.38, 0.74, 0.82, 0.88), 2.0)

	var center := Vector2(rect.position.x + rect.size.x * 0.5, water_y - 18.0)
	var half_length := minf(54.0, rect.size.x * 0.28)
	var angle := deg_to_rad(angle_deg)
	var direction := Vector2(cos(angle), sin(angle))
	var normal := Vector2(-direction.y, direction.x)
	var p1 := center - direction * half_length
	var p2 := center + direction * half_length
	preview_host.draw_line(p1, p2, stone_color, 5.0)
	preview_host.draw_line(center - normal * 9.0, center + normal * 9.0, Color(1.0, 1.0, 1.0, 0.42), 1.0)

func _draw_trajectory_preview(rect: Rect2) -> void:
	preview_host.draw_rect(rect, Color(0.04, 0.07, 0.09, 0.88), true)
	preview_host.draw_rect(rect, Color(0.32, 0.52, 0.56, 0.75), false, 1.0)

	var font := ThemeDB.fallback_font
	preview_host.draw_string(font, rect.position + Vector2(10.0, 20.0), "First flight", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.86, 0.94, 0.96))

	var water_y := rect.position.y + rect.size.y - 20.0
	preview_host.draw_line(Vector2(rect.position.x + 12.0, water_y), Vector2(rect.position.x + rect.size.x - 12.0, water_y), Color(0.38, 0.74, 0.82, 0.88), 2.0)

	var launch_angle := deg_to_rad(launch_angle_deg)
	var speed: float = StoneSkipSimulatorScript._calculate_speed(throw_power, weight)
	var forward_speed := maxf(0.1, speed * cos(launch_angle))
	var vertical_speed := speed * sin(launch_angle)
	var height := maxf(0.0, start_height)
	var flight_time := StoneSkipSimulatorScript._time_to_water(height, vertical_speed)
	var distance := forward_speed * flight_time
	var max_height := height
	if vertical_speed > 0.0:
		max_height = height + vertical_speed * vertical_speed / (2.0 * StoneSkipSimulatorScript.GRAVITY)

	var usable_width := rect.size.x - 30.0
	var usable_height := rect.size.y - 42.0
	var x_scale := usable_width / maxf(1.0, distance)
	var y_scale := usable_height / maxf(1.0, max_height)
	var previous := Vector2(rect.position.x + 15.0, water_y - height * y_scale)

	for sample_index in range(1, 25):
		var t := float(sample_index) / 24.0
		var time := flight_time * t
		var x := forward_speed * time
		var y := StoneSkipSimulatorScript._height_at_time(height, vertical_speed, time)
		var current := Vector2(rect.position.x + 15.0 + x * x_scale, water_y - maxf(0.0, y) * y_scale)
		preview_host.draw_line(previous, current, Color(1.0, 0.8, 0.32, 0.9), 2.0)
		previous = current

	preview_host.draw_circle(Vector2(rect.position.x + 15.0, water_y - height * y_scale), 3.0, Color(0.95, 0.95, 0.95))
	preview_host.draw_circle(Vector2(rect.position.x + 15.0 + distance * x_scale, water_y), 3.0, Color(0.42, 0.83, 1.0))

func _get_visible_path_index() -> int:
	if result.is_empty():
		return 0
	return clampi(int(animation_progress), 1, result["path"].size() - 1)

func _format_slider_value(value: float, step: float) -> String:
	if step >= 1.0:
		return str(int(value))
	return "%.2f" % value

func _get_viewport_size() -> Vector2:
	return get_viewport().get_visible_rect().size
