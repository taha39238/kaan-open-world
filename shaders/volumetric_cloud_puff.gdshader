shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.6);
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.96, 0.90);
uniform vec3 cloud_shadow_color : source_color = vec3(0.36, 0.46, 0.62);
uniform vec3 horizon_color : source_color = vec3(0.48, 0.66, 0.84);

varying vec3 v_world_pos;
varying vec3 v_view_pos;
varying vec4 v_inst_color;
varying vec4 v_inst_custom;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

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
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = rot * p * 2.07 + vec2(11.3, 7.9);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 cam_fwd = normalize(INV_VIEW_MATRIX[2].xyz);
	mat4 bb_model = mat4(
		vec4(cam_right * sx, 0.0),
		vec4(cam_up * sy, 0.0),
		vec4(cam_fwd, 0.0),
		MODEL_MATRIX[3]
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb_model;
	v_world_pos = (bb_model * vec4(VERTEX, 1.0)).xyz;
	v_view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_inst_color = COLOR;
	v_inst_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 0.99) {
		discard;
	}

	vec2 seed = v_inst_custom.xy * 17.3;
	vec2 warp = vec2(
		fbm(p * 1.85 + seed),
		fbm(p * 1.85 + seed + vec2(5.2, 1.3))
	) - 0.5;

	float n_base = fbm((p + warp * 0.36) * 2.2 + seed);
	float n_detail = fbm(p * 4.6 - seed * 1.35 + warp * 0.45);

	// Soft radial FBM alpha erosion + sheared flat condensation base for lower bank puffs
	float radial_erode = 1.0 - smoothstep(0.14, 0.94, r + (n_base - 0.5) * 0.66);
	float edge_kill = 1.0 - smoothstep(0.66, 0.96, r);
	float is_base = 1.0 - smoothstep(0.25, 0.50, v_inst_custom.z);
	float flat_bottom = mix(1.0, smoothstep(-0.68, -0.14, -p.y + (n_detail - 0.5) * 0.24), is_base);
	float density = smoothstep(0.08, 0.78, radial_erode * edge_kill * flat_bottom * (0.66 + 0.54 * n_detail));
	if (density <= 0.004) {
		discard;
	}

	// True soft-particle terrain depth fade so clouds wrap smoothly around Tahtali peaks
	float raw_d = texture(depth_tex, SCREEN_UV).x;
	float soft_depth = 1.0;
	if (raw_d > 0.00001) {
		vec4 scene_ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
		vec4 scene_view = INV_PROJECTION_MATRIX * scene_ndc;
		scene_view.xyz /= scene_view.w;
		float scene_dist = -scene_view.z;
		float frag_dist = -v_view_pos.z;
		soft_depth = smoothstep(0.0, 90.0, scene_dist - frag_dist);
	}
	if (soft_depth <= 0.004) {
		discard;
	}

	// Strong cool blue-grey underside shadows vs cream-white sunlit cauliflower domes
	float nx_b = fbm(p * 2.2 + seed + vec2(0.08, 0.0));
	float ny_b = fbm(p * 2.2 + seed + vec2(0.0, 0.08));
	vec3 local_n = normalize(vec3(
		p.x * 0.85 + (n_base - nx_b) * 2.6,
		-p.y * 0.95 + 0.28 + (ny_b - n_base) * 2.6,
		sqrt(max(0.06, 1.0 - min(0.92, r * r)))
	));
	vec3 sun_v = normalize((VIEW_MATRIX * vec4(normalize(sun_dir), 0.0)).xyz);
	float ndl = clamp(dot(local_n, sun_v) * 0.5 + 0.5, 0.0, 1.0);
	float vert_lit = clamp((-p.y * 0.5 + 0.5) * 0.58 + v_inst_custom.z * 0.58, 0.0, 1.0);
	float lit_t = smoothstep(0.14, 0.88, ndl * 0.42 + vert_lit * 0.58 + (n_detail - 0.5) * 0.20);

	vec3 col = mix(cloud_shadow_color, cloud_lit_color, lit_t) * v_inst_color.rgb;

	// Henyey-Greenstein silver-lining sun scatter
	vec3 view_dir = normalize(v_world_pos - CAMERA_POSITION_WORLD);
	float cos_th = dot(view_dir, normalize(sun_dir));
	float g = 0.65;
	float hg = (1.0 - g * g) / pow(max(0.04, 1.0 + g * g - 2.0 * g * cos_th), 1.5);
	float rim_thin = (1.0 - density) * smoothstep(0.02, 0.36, density);
	col += cloud_lit_color * clamp(hg * 0.14, 0.0, 1.35) * (0.45 + 1.15 * rim_thin);

	// Smooth camera proximity fade (zero donut punch-hole!) + aerial perspective
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float near_fade = smoothstep(45.0, 210.0, cam_dist);
	float far_fade = 1.0 - smoothstep(22000.0, 44000.0, cam_dist);
	float aerial_t = smoothstep(10000.0, 38000.0, cam_dist);
	col = mix(col, horizon_color, aerial_t * 0.76);

	ALBEDO = col;
	ALPHA = clamp(density * v_inst_color.a * v_inst_custom.w * soft_depth * near_fade * far_fade, 0.0, 0.90);
}
