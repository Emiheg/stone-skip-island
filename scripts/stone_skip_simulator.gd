class_name StoneSkipSimulator
extends RefCounted

const GRAVITY := 28.0
const MIN_SKIP_SPEED := 8.0
const MAX_DRAW_SAMPLES_PER_FLIGHT := 8
const SIDE_PLUMP_DEG := 40.0
const SIDE_TILT_RECOVERY_START_DEG := 30.0

static func simulate(params: Dictionary) -> Dictionary:
	var throw_power: float = params.get("throw_power", 800.0)
	var weight: float = params.get("weight", 2.0)
	var speed := _calculate_speed(throw_power, weight)
	var start_height: float = params.get("start_height", 6.0)
	var launch_angle_deg: float = params.get("launch_angle_deg", 8.0)
	var front_tilt_deg: float = params.get("front_tilt_deg", 4.0)
	var current_side_tilt_deg: float = params.get("side_tilt_deg", 0.0)
	var spin: float = params.get("spin", 0.6)
	var max_bounces: int = params.get("max_bounces", 500)
	var horizon_distance: float = params.get("horizon_distance", 900.0)

	var launch_angle := deg_to_rad(launch_angle_deg)
	var front_tilt := deg_to_rad(front_tilt_deg)
	var side_tilt := deg_to_rad(current_side_tilt_deg)
	var weight_factor := clampf(weight, 0.35, 10.0)

	var position := Vector2.ZERO
	var forward_speed := maxf(0.1, speed * cos(launch_angle))
	var side_speed := speed * sin(side_tilt) * 0.22
	var vertical_speed := speed * sin(launch_angle)
	var stability := clampf(0.55 + spin * 0.25 + cos(front_tilt) * 0.2, 0.05, 1.4)

	var path: Array[Vector2] = [position]
	var events: Array[Dictionary] = []
	var final_reason := "max_bounces"
	var plump_reason := ""
	var reached_horizon := false
	var height := maxf(0.0, start_height)

	for bounce_index in range(max_bounces):
		var flight_time := _time_to_water(height, vertical_speed)
		if flight_time <= 0.0:
			final_reason = "invalid_flight"
			break

		var start_position := position
		var side_tilt_before_flight := current_side_tilt_deg
		current_side_tilt_deg = _increase_side_tilt_in_air(current_side_tilt_deg, flight_time, weight_factor)
		side_tilt = deg_to_rad(current_side_tilt_deg)
		position = _append_flight_samples(path, start_position, forward_speed, side_speed, side_tilt_before_flight, current_side_tilt_deg, flight_time)

		var impact_vertical_speed := vertical_speed - GRAVITY * flight_time
		var impact_speed := absf(impact_vertical_speed)
		var impact_angle_deg := rad_to_deg(atan2(impact_speed, forward_speed))
		var entry_angle_deg := impact_angle_deg + front_tilt_deg
		var skim_quality := _get_skim_quality(forward_speed, impact_speed, front_tilt, stability, entry_angle_deg)
		var ripple_strength := clampf((impact_speed * 0.16 + forward_speed * 0.05) * skim_quality * (0.78 + weight_factor * 0.18), 0.2, 28.0)

		var event := {
			"type": "bounce",
			"index": bounce_index + 1,
			"position": position,
			"path_index": path.size() - 1,
			"forward_speed": forward_speed,
			"side_speed": side_speed,
			"impact_speed": impact_speed,
			"impact_angle_deg": impact_angle_deg,
			"entry_angle_deg": entry_angle_deg,
			"side_tilt_deg": current_side_tilt_deg,
			"skim_quality": skim_quality,
			"ripple_strength": ripple_strength,
			"reached_horizon": false,
		}

		if position.x >= horizon_distance and not reached_horizon:
			reached_horizon = true
			event["reached_horizon"] = true

		plump_reason = _get_plump_reason(forward_speed, impact_speed, skim_quality, entry_angle_deg, front_tilt_deg, impact_angle_deg, current_side_tilt_deg)
		if not plump_reason.is_empty():
			event["type"] = "plump"
			event["plump_reason"] = plump_reason
			events.append(event)
			final_reason = "plump"
			break

		events.append(event)

		var side_tilt_loss := absf(sin(side_tilt)) * 0.07
		var speed_loss := clampf(0.08 + impact_speed * 0.012 + side_tilt_loss - skim_quality * 0.035, 0.035, 0.38)
		var side_push := sin(side_tilt) * (0.24 + spin * 0.14)
		forward_speed *= 1.0 - speed_loss
		side_speed = side_speed * 0.93 + side_push
		vertical_speed = maxf(0.55, impact_speed * clampf(0.22 + skim_quality * 0.16, 0.16, 0.58))
		stability = clampf(stability * 0.992 + spin * 0.002 - absf(side_tilt) * 0.001, 0.02, 1.6)
		current_side_tilt_deg = _adjust_side_tilt_on_bounce(current_side_tilt_deg)
		side_tilt = deg_to_rad(current_side_tilt_deg)
		height = 0.0

		if forward_speed < MIN_SKIP_SPEED:
			final_reason = "speed_lost"
			break

		if reached_horizon and events.size() >= max_bounces:
			final_reason = "horizon_chain"

	return {
		"path": path,
		"events": events,
		"calculated_speed": speed,
		"final_reason": final_reason,
		"plump_reason": plump_reason,
		"reached_horizon": reached_horizon,
	}

static func _calculate_speed(throw_power: float, weight: float) -> float:
	var safe_weight := clampf(weight, 0.35, 10.0)
	return maxf(0.1, throw_power / (10.0 + safe_weight * 4.0))

static func _time_to_water(height: float, vertical_speed: float) -> float:
	var discriminant := vertical_speed * vertical_speed + 2.0 * GRAVITY * height
	return maxf(0.0, (vertical_speed + sqrt(discriminant)) / GRAVITY)

static func _append_flight_samples(path: Array[Vector2], start_position: Vector2, forward_speed: float, side_speed: float, start_side_tilt_deg: float, end_side_tilt_deg: float, flight_time: float) -> Vector2:
	var end_position := start_position
	for sample_index in range(1, MAX_DRAW_SAMPLES_PER_FLIGHT + 1):
		var t := float(sample_index) / float(MAX_DRAW_SAMPLES_PER_FLIGHT)
		var time := flight_time * t
		var side_tilt_deg := lerpf(start_side_tilt_deg, end_side_tilt_deg, t)
		var side_curve := forward_speed * sin(deg_to_rad(side_tilt_deg)) * 0.09 * time * t
		end_position = start_position + Vector2(forward_speed * time, side_speed * time + side_curve)
		path.append(end_position)
	return end_position

static func _get_skim_quality(forward_speed: float, impact_speed: float, front_tilt: float, stability: float, entry_angle_deg: float) -> float:
	var speed_factor := clampf(forward_speed / 65.0, 0.0, 1.8)
	var impact_penalty := clampf(impact_speed / 26.0, 0.0, 2.2)
	var tilt_bonus := clampf(1.0 - absf(rad_to_deg(front_tilt) - 5.0) / 22.0, 0.0, 1.0)
	var entry_bonus := clampf(1.0 - absf(entry_angle_deg - 8.0) / 24.0, 0.0, 1.0)
	var front_down_penalty := clampf((entry_angle_deg - 18.0) / 22.0, 0.0, 1.4)
	return clampf(speed_factor * 0.65 + tilt_bonus * 0.28 + entry_bonus * 0.62 + stability * 0.35 - impact_penalty * 0.42 - front_down_penalty, 0.0, 2.0)

static func _get_plump_reason(forward_speed: float, impact_speed: float, skim_quality: float, entry_angle_deg: float, front_tilt_deg: float, impact_angle_deg: float, side_tilt_deg: float) -> String:
	var reasons: Array[String] = []

	if front_tilt_deg > impact_angle_deg:
		reasons.append("front tilt exceeds impact angle")
	if absf(side_tilt_deg) > SIDE_PLUMP_DEG:
		reasons.append("side tilt exceeds 40 degrees")
	if forward_speed < MIN_SKIP_SPEED:
		reasons.append("too little forward speed")
	if impact_speed > 34.0:
		reasons.append("impact is too hard")
	if entry_angle_deg > 30.0:
		reasons.append("entry angle is too steep")
	if skim_quality < 0.42:
		reasons.append("skim quality is too low")

	return ", ".join(reasons)

static func _increase_side_tilt_in_air(side_tilt_deg: float, flight_time: float, weight: float) -> float:
	var tilt_amount := absf(side_tilt_deg)
	if tilt_amount <= 0.01:
		return side_tilt_deg

	var direction := signf(side_tilt_deg)
	var instability := pow(tilt_amount / SIDE_PLUMP_DEG, 1.35)
	var weight_resistance := 1.0 / sqrt(weight)
	var increase := instability * flight_time * 12.0 * weight_resistance
	return clampf(side_tilt_deg + direction * increase, -55.0, 55.0)

static func _adjust_side_tilt_on_bounce(side_tilt_deg: float) -> float:
	var tilt_amount := absf(side_tilt_deg)
	if tilt_amount < SIDE_TILT_RECOVERY_START_DEG or tilt_amount > SIDE_PLUMP_DEG:
		return side_tilt_deg

	var recovery_strength := inverse_lerp(SIDE_TILT_RECOVERY_START_DEG, SIDE_PLUMP_DEG, tilt_amount)
	return side_tilt_deg * lerpf(0.88, 0.58, recovery_strength)
