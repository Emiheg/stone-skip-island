extends Node2D

const StoneSkipSimulatorScript := preload("res://scripts/stone_skip_simulator.gd")
const HORIZON_DISTANCE := 900.0
const DEFAULT_MAX_BOUNCES := 1000
const PANEL_WIDTH := 310.0
const ANIMATION_POINTS_PER_SECOND := 180.0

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
var scale_factor := 1.0
var origin := Vector2.ZERO
var animation_progress := 0.0
var is_animating := false

func _ready() -> void:
	_build_ui()
	get_viewport().size_changed.connect(_sync_layout)
	_run_simulation()

func _process(delta: float) -> void:
	if not is_animating or result.is_empty():
		return

	var path: Array = result["path"]
	animation_progress += ANIMATION_POINTS_PER_SECOND * delta
	if animation_progress >= path.size() - 1:
		animation_progress = path.size() - 1
		is_animating = false
	queue_redraw()

func _draw() -> void:
	_draw_environment()
	_draw_tilt_previews()
	_draw_horizon()
	_draw_path()
	_draw_events()

func _build_ui() -> void:
	panel_container = PanelContainer.new()
	panel_container.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	panel_container.size = Vector2(PANEL_WIDTH, get_viewport_rect().size.y)
	add_child(panel_container)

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

	_add_slider(layout, "Throw Power", "throw_power", 1.0, 100.0, throw_power, 1.0)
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

	var reroll_button := Button.new()
	reroll_button.text = "Animate"
	reroll_button.pressed.connect(func() -> void:
		_run_simulation(true)
	)
	button_row.add_child(reroll_button)

	var reset_button := Button.new()
	reset_button.text = "Reset"
	reset_button.pressed.connect(_reset_defaults)
	button_row.add_child(reset_button)

	summary_label = Label.new()
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(summary_label)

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
		_run_simulation()
	)

func _run_simulation(play_animation := false) -> void:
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
	if play_animation:
		animation_progress = 0.0
		is_animating = true
	else:
		animation_progress = result["path"].size() - 1
		is_animating = false
	_update_summary()
	queue_redraw()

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
	if panel_container != null:
		panel_container.size = Vector2(PANEL_WIDTH, get_viewport_rect().size.y)
	queue_redraw()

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

func _draw_environment() -> void:
	var viewport_size := get_viewport_rect().size
	var sim_rect := Rect2(PANEL_WIDTH, 0.0, viewport_size.x - PANEL_WIDTH, viewport_size.y)
	draw_rect(sim_rect, Color(0.08, 0.13, 0.18))
	draw_rect(Rect2(PANEL_WIDTH, viewport_size.y * 0.18, sim_rect.size.x, viewport_size.y * 0.82), Color(0.03, 0.22, 0.28))

	var water_top := viewport_size.y * 0.18
	for line_index in range(8):
		var y := water_top + float(line_index + 1) * (viewport_size.y - water_top) / 9.0
		draw_line(Vector2(PANEL_WIDTH + 20.0, y), Vector2(viewport_size.x - 20.0, y), Color(0.24, 0.54, 0.58, 0.24), 1.0)

func _draw_horizon() -> void:
	_update_projection()
	var viewport_size := get_viewport_rect().size
	var horizon_screen := _to_screen(Vector2(HORIZON_DISTANCE, 0.0))
	# Horizon is horizontal across the simulation area in vertical mapping
	draw_line(Vector2(PANEL_WIDTH, horizon_screen.y), Vector2(viewport_size.x, horizon_screen.y), Color(0.95, 0.78, 0.32, 0.65), 2.0)

func _draw_path() -> void:
	if result.is_empty():
		return

	var path: Array = result["path"]
	if path.size() < 2:
		return

	var visible_index := _get_visible_path_index()
	var previous := _to_screen(path[0])
	for point_index in range(1, visible_index + 1):
		var current := _to_screen(path[point_index])
		var color := Color(0.92, 0.96, 1.0, 0.72)
		if path[point_index].x >= HORIZON_DISTANCE:
			color = Color(1.0, 0.74, 0.24, 0.85)
		draw_line(previous, current, color, 2.0)
		previous = current

func _draw_events() -> void:
	if result.is_empty():
		return

	var visible_index := _get_visible_path_index()
	for event in result["events"]:
		if event["path_index"] > visible_index:
			continue

		var screen_position := _to_screen(event["position"])
		var radius: float = clampf(event["ripple_strength"] * 1.6, 4.0, 40.0)
		var event_color := Color(0.42, 0.8, 1.0, 0.55)
		if event["type"] == "plump":
			event_color = Color(0.98, 0.37, 0.32, 0.75)
		elif event["reached_horizon"]:
			event_color = Color(1.0, 0.88, 0.28, 0.9)

		draw_arc(screen_position, radius, 0.0, TAU, 32, event_color, 2.0)
		draw_circle(screen_position, 2.5, event_color)

func _draw_tilt_previews() -> void:
	var viewport_size := get_viewport_rect().size
	var box_size := Vector2(190.0, 92.0)
	var start_x := PANEL_WIDTH + 24.0
	var top_y := 14.0
	var second_x := start_x + box_size.x + 14.0
	var third_x := second_x + box_size.x + 14.0

	if third_x + box_size.x > viewport_size.x - 20.0:
		box_size.x = maxf(120.0, (viewport_size.x - start_x - 52.0) / 3.0)
		second_x = start_x + box_size.x + 14.0
		third_x = second_x + box_size.x + 14.0

	_draw_single_tilt_preview(Rect2(Vector2(start_x, top_y), box_size), "Front tilt", front_tilt_deg, Color(0.97, 0.82, 0.34))
	_draw_single_tilt_preview(Rect2(Vector2(second_x, top_y), box_size), "Side tilt", side_tilt_deg, Color(0.42, 0.83, 1.0))
	_draw_trajectory_preview(Rect2(Vector2(third_x, top_y), box_size))

func _draw_single_tilt_preview(rect: Rect2, title: String, angle_deg: float, stone_color: Color) -> void:
	draw_rect(rect, Color(0.04, 0.07, 0.09, 0.88), true)
	draw_rect(rect, Color(0.32, 0.52, 0.56, 0.75), false, 1.0)

	var font := ThemeDB.fallback_font
	draw_string(font, rect.position + Vector2(10.0, 20.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.86, 0.94, 0.96))
	draw_string(font, rect.position + Vector2(rect.size.x - 58.0, 20.0), "%.1f deg" % angle_deg, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(0.82, 0.9, 0.92))

	var water_y := rect.position.y + rect.size.y - 24.0
	var water_start := Vector2(rect.position.x + 16.0, water_y)
	var water_end := Vector2(rect.position.x + rect.size.x - 16.0, water_y)
	draw_line(water_start, water_end, Color(0.38, 0.74, 0.82, 0.88), 2.0)

	var center := Vector2(rect.position.x + rect.size.x * 0.5, water_y - 18.0)
	var half_length := minf(54.0, rect.size.x * 0.28)
	var angle := deg_to_rad(angle_deg)
	var direction := Vector2(cos(angle), sin(angle))
	var normal := Vector2(-direction.y, direction.x)
	var p1 := center - direction * half_length
	var p2 := center + direction * half_length
	draw_line(p1, p2, stone_color, 5.0)
	draw_line(center - normal * 9.0, center + normal * 9.0, Color(1.0, 1.0, 1.0, 0.42), 1.0)

func _draw_trajectory_preview(rect: Rect2) -> void:
	draw_rect(rect, Color(0.04, 0.07, 0.09, 0.88), true)
	draw_rect(rect, Color(0.32, 0.52, 0.56, 0.75), false, 1.0)

	var font := ThemeDB.fallback_font
	draw_string(font, rect.position + Vector2(10.0, 20.0), "First flight", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.86, 0.94, 0.96))

	var water_y := rect.position.y + rect.size.y - 20.0
	draw_line(Vector2(rect.position.x + 12.0, water_y), Vector2(rect.position.x + rect.size.x - 12.0, water_y), Color(0.38, 0.74, 0.82, 0.88), 2.0)

	var launch_angle := deg_to_rad(launch_angle_deg)
	var speed: float = StoneSkipSimulatorScript._calculate_speed(throw_power, weight)
	var forward_speed := maxf(0.1, speed * cos(launch_angle))
	var vertical_speed := speed * sin(launch_angle)
	var height := maxf(0.0, start_height)
	var gravity: float = StoneSkipSimulatorScript.GRAVITY
	var discriminant := vertical_speed * vertical_speed + 2.0 * gravity * height
	var flight_time := (vertical_speed + sqrt(discriminant)) / gravity
	var distance := forward_speed * flight_time
	var max_height := height
	if vertical_speed > 0.0:
		max_height = height + vertical_speed * vertical_speed / (2.0 * gravity)

	var usable_width := rect.size.x - 30.0
	var usable_height := rect.size.y - 42.0
	var x_scale := usable_width / maxf(1.0, distance)
	var y_scale := usable_height / maxf(1.0, max_height)
	var previous := Vector2(rect.position.x + 15.0, water_y - height * y_scale)

	for sample_index in range(1, 25):
		var t := float(sample_index) / 24.0
		var time := flight_time * t
		var x := forward_speed * time
		var y := height + vertical_speed * time - 0.5 * gravity * time * time
		var current := Vector2(rect.position.x + 15.0 + x * x_scale, water_y - maxf(0.0, y) * y_scale)
		draw_line(previous, current, Color(1.0, 0.8, 0.32, 0.9), 2.0)
		previous = current

	draw_circle(Vector2(rect.position.x + 15.0, water_y - height * y_scale), 3.0, Color(0.95, 0.95, 0.95))
	draw_circle(Vector2(rect.position.x + 15.0 + distance * x_scale, water_y), 3.0, Color(0.42, 0.83, 1.0))

func _update_projection() -> void:
	var viewport_size := get_viewport_rect().size
	var draw_size := Vector2(maxf(1.0, viewport_size.x - PANEL_WIDTH - 44.0), maxf(1.0, viewport_size.y - 64.0))
	var events: Array = result.get("events", [])
	var max_x := HORIZON_DISTANCE
	var max_abs_y := 80.0

	for event in events:
		max_x = maxf(max_x, event["position"].x)
		max_abs_y = maxf(max_abs_y, absf(event["position"].y))

	# For vertical view, map forward distance (x) to vertical screen space
	scale_factor = minf(draw_size.y / max_x, draw_size.x / (max_abs_y * 2.0))
	# place origin at bottom-center of the simulation area
	origin = Vector2(PANEL_WIDTH + 24.0 + draw_size.x * 0.5, viewport_size.y - 24.0)

func _to_screen(sim_position: Vector2) -> Vector2:
	# Vertical mapping: forward distance (x) -> vertical, height (y) -> horizontal
	return origin + Vector2(sim_position.y, -sim_position.x) * scale_factor

func _get_visible_path_index() -> int:
	if result.is_empty():
		return 0
	return clampi(int(animation_progress), 1, result["path"].size() - 1)

func _format_slider_value(value: float, step: float) -> String:
	if step >= 1.0:
		return str(int(value))
	return "%.2f" % value
