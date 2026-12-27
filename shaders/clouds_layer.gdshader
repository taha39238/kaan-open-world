shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 sun_dir = vec3(-0.4, 0.4, -0.6);
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 cloud_shadow_color : source_color = vec3(0.38, 0.45, 0.58);
uniform float coverage = 0.44;
uniform float density_scale = 0.85;
uniform float layer_scale = 0.00018;
uniform vec2 wind_offset = vec2(0.0, 0.0);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Quintic C2-continuous value noise (zero square grid seams!)
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 5; i++) {
		v += a * noise2(p);
		p = rot * p * 2.04 + vec2(13.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz * layer_scale + wind_offset;
	float n = fbm(p);
	float c = smoothstep(1.0 - coverage, 1.0 - coverage + 0.34, n);

	vec2 sun_step = normalize(sun_dir.xz + vec2(0.0001, 0.0001)) * 0.14;
	float n_sun = fbm(p + sun_step);
	float light_t = clamp(0.66 + (n - n_sun) * 2.8, 0.18, 1.0);

	vec3 view_dir = normalize(v_world_pos - CAMERA_POSITION_WORLD);
	float hg = pow(max(dot(view_dir, normalize(sun_dir)), 0.0), 8.0);
	vec3 col = mix(cloud_shadow_color, cloud_lit_color, light_t);
	col += cloud_lit_color * hg * 0.36;

	float cam_horiz = length(v_world_pos.xz - CAMERA_POSITION_WORLD.xz);
	float horizon_fade = 1.0 - smoothstep(18000.0, 42000.0, cam_horiz);

	ALBEDO = col;
	ALPHA = clamp(c * density_scale * horizon_fade, 0.0, 0.90);
}
