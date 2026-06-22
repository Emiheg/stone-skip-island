shader_type sky;

uniform sampler2D reveal_mask : filter_linear, repeat_disable;
uniform vec3 blue_top_color : source_color = vec3(0.04, 0.1, 0.28);
uniform vec3 blue_horizon_color : source_color = vec3(0.08, 0.18, 0.42);
uniform vec3 yellow_top_color : source_color = vec3(1.0, 0.95, 0.35);
uniform vec3 yellow_horizon_color : source_color = vec3(1.0, 0.88, 0.15);

vec2 direction_to_uv(vec3 dir) {
	dir = normalize(dir);
	float yaw = atan(dir.x, dir.z);
	float pitch = asin(clamp(dir.y, -1.0, 1.0));
	return vec2(yaw / TAU + 0.5, pitch / 3.14159265 + 0.5);
}

vec3 direction_to_color(vec3 dir, vec3 top_color, vec3 horizon_color) {
	dir = normalize(dir);
	float sky_t = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
	return mix(horizon_color, top_color, pow(sky_t, 0.65));
}

void sky() {
	vec2 uv = direction_to_uv(EYEDIR);
	float reveal = texture(reveal_mask, uv).r;
	vec3 blue = direction_to_color(EYEDIR, blue_top_color, blue_horizon_color);
	vec3 yellow = direction_to_color(EYEDIR, yellow_top_color, yellow_horizon_color);
	COLOR = mix(blue, yellow, reveal);
}
