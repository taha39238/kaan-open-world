shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(-0.4, 0.4, -0.6);
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 cloud_shadow_color : source_color = vec3(0.38, 0.45, 0.58);
uniform float coverage = 0.44;
uniform float density_scale = 0.85;
uniform float layer_scale = 0.00018;
uniform vec2 wind_offset = vec2(0.0, 0.0);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (v_world_pos.xz * layer_scale + wind_offset) * 0.22;
	float n_main = texture(noise_tex, p).r;
	float c = smoothstep(1.0 - coverage, 1.0 - coverage + 0.34, n_main);

	vec2 sun_step = normalize(sun_dir.xz + vec2(0.0001, 0.0001)) * 0.032;
	float n_sun = texture(noise_tex, p + sun_step).r;
	float light_t = clamp(0.66 + (n_main - n_sun) * 3.2, 0.18, 1.0);

	vec3 view_dir = normalize(v_world_pos - CAMERA_POSITION_WORLD);
	float hg = pow(max(dot(view_dir, normalize(sun_dir)), 0.0), 8.0);
	vec3 col = mix(cloud_shadow_color, cloud_lit_color, light_t);
	col += cloud_lit_color * hg * 0.36;

	float cam_horiz = length(v_world_pos.xz - CAMERA_POSITION_WORLD.xz);
	float horizon_fade = 1.0 - smoothstep(18000.0, 42000.0, cam_horiz);

	ALBEDO = col;
	ALPHA = clamp(c * density_scale * horizon_fade, 0.0, 0.90);
}
