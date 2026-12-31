shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform float ab_intensity : hint_range(0.0, 1.2) = 0.0;
uniform float mil_intensity : hint_range(0.0, 1.0) = 0.5;
uniform float ignite_flash : hint_range(0.0, 1.0) = 0.0;
uniform float daylight_factor : hint_range(0.0, 1.0) = 1.0;
uniform float flicker_seed = 0.0;

varying float v_rear_vis;

void vertex() {
	vec3 exhaust_dir = normalize(MODEL_MATRIX[2].xyz);
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	float rear_dot = dot(to_cam, exhaust_dir);
	v_rear_vis = smoothstep(-0.25, 0.35, rear_dot) * 0.58 + 0.42;

	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * sx, 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * sy, 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * sz, 0.0),
		MODEL_MATRIX[3]
	);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);

	float core = exp(-r * r * 18.0);
	float aura = exp(-r * r * 4.2) * 0.36;
	float streak = exp(-abs(p.y) * 11.0) * exp(-p.x * p.x * 2.8) * 0.22;
	float mask = (core + aura + streak) * smoothstep(1.0, 0.45, r);

	float flicker = 0.90 + 0.10 * sin(TIME * 52.0 + flicker_seed);
	vec3 col = vec3(2.1, 1.15, 0.38) * core
		+ vec3(1.5, 0.48, 0.08) * aura
		+ vec3(0.32, 0.58, 1.65) * exp(-r * r * 10.0) * 0.35
		+ vec3(1.8, 0.72, 0.18) * streak;

	float strength = (ab_intensity * 0.42 + ignite_flash * 0.32) * mix(0.68, 0.95, daylight_factor) * v_rear_vis;
	ALBEDO = clamp(col * strength * flicker, vec3(0.0), vec3(5.0));
	ALPHA = clamp(mask * strength, 0.0, 0.65);
}
