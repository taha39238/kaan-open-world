shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D satellite_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D splat_tex : filter_linear_mipmap, repeat_disable;

uniform float world_size = 32000.0;
uniform float detail_strength = 0.38;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p *= 2.07;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV;
	vec3 sat = texture(satellite_tex, uv).rgb;
	vec4 splat = texture(splat_tex, uv);
	vec3 base_n = texture(normal_tex, uv).xyz;

	float rock = splat.r;
	float veg = splat.g;
	float sand_pad = splat.b;

	// World-space micro-detail to avoid blurriness when flying 30m over ground
	float dist_cam = length(v_world_pos - CAMERA_POSITION_WORLD);
	float detail_fade = 1.0 - smoothstep(1800.0, 8500.0, dist_cam);

	float n_fine = fbm(v_world_pos.xz * 0.085);
	float n_strata = fbm(vec2(v_world_pos.x * 0.03 + v_world_pos.z * 0.03, v_world_pos.y * 0.22));
	float n_micro = noise2(v_world_pos.xz * 0.65);

	// Limestone cliff modulation vs pine/maquis foliage modulation
	vec3 rock_col = mix(vec3(0.42, 0.40, 0.36), vec3(0.68, 0.65, 0.58), n_strata);
	vec3 veg_col = mix(vec3(0.11, 0.19, 0.09), vec3(0.22, 0.29, 0.14), n_fine);
	vec3 pad_col = mix(vec3(0.36, 0.36, 0.35), vec3(0.46, 0.45, 0.42), n_micro);

	vec3 detail_albedo = sat;
	detail_albedo = mix(detail_albedo, detail_albedo * (0.78 + 0.44 * n_strata) * 0.6 + rock_col * 0.4, rock * 0.42 * detail_fade);
	detail_albedo = mix(detail_albedo, detail_albedo * (0.82 + 0.36 * n_fine) * 0.72 + veg_col * 0.28, veg * 0.35 * detail_fade);
	detail_albedo = mix(detail_albedo, detail_albedo * (0.88 + 0.24 * n_micro) * 0.75 + pad_col * 0.25, sand_pad * 0.28 * detail_fade);

	// Subtle altitude snow/pale limestone glint on highest Tahtali peaks (>1850m)
	float high_rock = smoothstep(1750.0, 2250.0, v_world_pos.y) * smoothstep(0.15, 0.65, rock);
	detail_albedo = mix(detail_albedo, vec3(0.76, 0.75, 0.73), high_rock * 0.35);

	// Detail normal perturbation
	float eps = 0.75;
	float h0 = fbm(v_world_pos.xz * 0.14);
	float hx = fbm((v_world_pos.xz + vec2(eps, 0.0)) * 0.14);
	float hz = fbm((v_world_pos.xz + vec2(0.0, eps)) * 0.14);
	vec3 micro_n = normalize(vec3((h0 - hx) * 2.2, (h0 - hz) * 2.2, 1.0));
	vec3 tangent_n = base_n * 2.0 - 1.0;
	vec3 combined_n = normalize(mix(tangent_n, normalize(tangent_n + vec3(micro_n.xy * detail_strength * detail_fade, 0.0)), detail_fade));

	ALBEDO = detail_albedo;
	NORMAL_MAP = combined_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = clamp(mix(0.90, 0.74, rock) - sand_pad * 0.08, 0.45, 0.96);
	SPECULAR = 0.25;
	METALLIC = 0.0;
}
