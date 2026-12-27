shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D satellite_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D splat_tex : filter_linear_mipmap, repeat_disable;

uniform float world_size = 32000.0;
uniform float detail_strength = 0.42;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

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
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = rot * p * 2.05;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = UV;
	vec3 sat = texture(satellite_tex, uv).rgb;
	vec4 splat = texture(splat_tex, uv);
	vec3 base_n = texture(normal_tex, uv).xyz;

	float rock = splat.r;
	float veg = splat.g;
	float sand_pad = splat.b;

	float dist_cam = length(v_world_pos - CAMERA_POSITION_WORLD);
	float detail_fade = 1.0 - smoothstep(2200.0, 10500.0, dist_cam);

	// Triplanar geological strata on steep Taurus limestone walls (no stretched pixels!)
	vec3 w_abs = pow(abs(v_world_normal), vec3(4.0));
	w_abs /= max(0.001, w_abs.x + w_abs.y + w_abs.z);
	float strata_x = fbm(vec2(v_world_pos.z * 0.035, v_world_pos.y * 0.16));
	float strata_z = fbm(vec2(v_world_pos.x * 0.035, v_world_pos.y * 0.16));
	float strata_y = fbm(v_world_pos.xz * 0.055);
	float n_strata = strata_x * w_abs.x + strata_y * w_abs.y + strata_z * w_abs.z;

	float n_fine = fbm(v_world_pos.xz * 0.095);
	float n_micro = noise2(v_world_pos.xz * 0.72);

	vec3 rock_col = mix(vec3(0.46, 0.44, 0.40), vec3(0.74, 0.71, 0.65), n_strata);
	vec3 veg_col = mix(vec3(0.10, 0.21, 0.08), vec3(0.24, 0.34, 0.14), n_fine);
	vec3 pad_col = mix(vec3(0.40, 0.39, 0.37), vec3(0.50, 0.49, 0.46), n_micro);

	vec3 detail_albedo = sat;
	// Remove Esri cyan shallow-water bleed on smoothed dry coastal slopes below 5.2m
	float shore_fix = (1.0 - smoothstep(0.9, 5.2, v_world_pos.y)) * smoothstep(0.02, 0.14, sat.b - sat.r * 0.95);
	detail_albedo = mix(detail_albedo, mix(vec3(0.58, 0.54, 0.45), vec3(0.72, 0.67, 0.58), n_micro), clamp(shore_fix * 1.15, 0.0, 0.92));

	float steep = smoothstep(0.22, 0.62, rock);
	detail_albedo = mix(detail_albedo, detail_albedo * (0.76 + 0.46 * n_strata) * 0.48 + rock_col * 0.52, steep * detail_fade);
	detail_albedo = mix(detail_albedo, detail_albedo * (0.82 + 0.38 * n_fine) * 0.72 + veg_col * 0.28, veg * 0.38 * detail_fade);
	detail_albedo = mix(detail_albedo, detail_albedo * (0.90 + 0.20 * n_micro) * 0.76 + pad_col * 0.24, sand_pad * 0.28 * detail_fade);

	// Wet shoreline pebble & warm Mediterranean beach zone (-0.4m .. +2.4m)
	float shore_wet = smoothstep(-0.4, 0.25, v_world_pos.y) * (1.0 - smoothstep(1.1, 2.6, v_world_pos.y));
	vec3 shore_col = mix(vec3(0.42, 0.38, 0.31), vec3(0.62, 0.57, 0.48), smoothstep(0.3, 1.8, v_world_pos.y));
	detail_albedo = mix(detail_albedo, shore_col, shore_wet * 0.48);

	// Tahtali weathered Taurus karst limestone crest above 1520m (physical 0.14..0.36 albedo prevents AgX midday blow-out)
	float summit_t = smoothstep(1520.0, 2060.0, v_world_pos.y);
	float ridge_crag = smoothstep(0.18, 0.78, n_strata * 0.68 + n_fine * 0.32);
	vec3 alpine_karst = mix(vec3(0.14, 0.135, 0.13), vec3(0.36, 0.34, 0.31), ridge_crag) * (0.82 + 0.36 * n_micro);
	detail_albedo = mix(detail_albedo, alpine_karst, summit_t * 0.90);

	// Detail normal perturbation
	float eps = 0.75;
	float h0 = fbm(v_world_pos.xz * 0.14);
	float hx = fbm((v_world_pos.xz + vec2(eps, 0.0)) * 0.14);
	float hz = fbm((v_world_pos.xz + vec2(0.0, eps)) * 0.14);
	vec3 micro_n = normalize(vec3((h0 - hx) * 2.4, (h0 - hz) * 2.4, 1.0));
	vec3 tangent_n = base_n * 2.0 - 1.0;
	vec3 combined_n = normalize(mix(tangent_n, normalize(tangent_n + vec3(micro_n.xy * detail_strength * detail_fade, 0.0)), detail_fade));

	ALBEDO = detail_albedo;
	NORMAL_MAP = combined_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	float r_base = clamp(mix(0.88, 0.72, rock) - sand_pad * 0.08, 0.45, 0.95);
	ROUGHNESS = mix(r_base, 0.38, shore_wet * 0.65);
	SPECULAR = mix(0.28, 0.55, shore_wet);
	METALLIC = 0.0;
}
