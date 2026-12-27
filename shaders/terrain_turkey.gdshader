shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform sampler2D satellite_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D splat_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D road_urban_tex : filter_linear_mipmap, repeat_disable;

uniform sampler2D scrub_detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D urban_detail_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform float world_size = 32000.0;
uniform float detail_strength = 0.48;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.58, 0.78, 0.96);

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

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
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
	vec3 road_urb = texture(road_urban_tex, uv).rgb;

	float rock = splat.r;
	float veg = splat.g;
	float sand_pad = splat.b;
	float road_raw = road_urb.r;
	float urban_parcel = road_urb.g;
	float gravel_shoulder = road_urb.b;

	float dist_cam = length(v_world_pos - CAMERA_POSITION_WORLD);
	float detail_fade = 1.0 - smoothstep(2200.0, 11500.0, dist_cam);
	float micro_fade = 1.0 - smoothstep(450.0, 3200.0, dist_cam);

	// Dual-scale (52m macro + 6.5m rotated micro) detail sampling
	vec2 uv_macro = v_world_pos.xz / 52.0;
	mat2 rot_uv = mat2(vec2(0.866, -0.500), vec2(0.500, 0.866));
	vec2 uv_micro = (rot_uv * v_world_pos.xz) / 6.5;

	vec3 scrub_mac = texture(scrub_detail_tex, uv_macro).rgb;
	vec3 scrub_mic = texture(scrub_detail_tex, uv_micro).rgb;
	vec3 scrub_det = mix(scrub_mac, scrub_mac * 0.52 + scrub_mic * 0.58, micro_fade);

	vec3 rock_mac = texture(rock_detail_tex, uv_macro).rgb;
	vec3 rock_mic = texture(rock_detail_tex, uv_micro).rgb;
	vec3 rock_det = mix(rock_mac, rock_mac * 0.50 + rock_mic * 0.60, micro_fade);

	float n_fine = fbm(v_world_pos.xz * 0.065);
	float n_micro = noise2(v_world_pos.xz * 0.35);

	vec3 urb_mac = texture(urban_detail_tex, uv_macro).rgb;
	vec3 urb_mic = texture(urban_detail_tex, uv_micro).rgb;
	// Avoid giant 52m tile grid seams by blending smooth aggregate fbm at macro scale and tile paving at 6.5m micro
	vec3 urb_det = mix(vec3(0.52 + 0.18 * n_fine), urb_mic, micro_fade * 0.75);

	// Triplanar geological strata on steep Taurus limestone walls (smooth multi-scale layers, zero sandpaper grain)
	vec3 w_abs = pow(abs(v_world_normal), vec3(4.0));
	w_abs /= max(0.001, w_abs.x + w_abs.y + w_abs.z);
	float strata_x = fbm(vec2(v_world_pos.z * 0.022, v_world_pos.y * 0.095));
	float strata_z = fbm(vec2(v_world_pos.x * 0.022, v_world_pos.y * 0.095));
	float strata_y = fbm(v_world_pos.xz * 0.038);
	float n_strata = strata_x * w_abs.x + strata_y * w_abs.y + strata_z * w_abs.z;

	vec3 rock_col = mix(vec3(0.42, 0.40, 0.37), vec3(0.70, 0.67, 0.61), n_strata) * (0.80 + 0.36 * rock_mac);
	vec3 veg_col = mix(vec3(0.11, 0.21, 0.08), vec3(0.24, 0.33, 0.14), n_fine) * (0.64 + 0.72 * scrub_det);
	vec3 pad_col = mix(vec3(0.38, 0.37, 0.35), vec3(0.50, 0.49, 0.46), n_micro) * (0.74 + 0.48 * urb_det);

	vec3 detail_albedo = sat;
	// Remove Esri cyan shallow-water bleed on smoothed dry coastal slopes below 5.2m
	float shore_fix = (1.0 - smoothstep(0.9, 5.2, v_world_pos.y)) * smoothstep(0.02, 0.14, sat.b - sat.r * 0.95);
	detail_albedo = mix(detail_albedo, mix(vec3(0.58, 0.54, 0.45), vec3(0.72, 0.67, 0.58), n_micro) * (0.78 + 0.42 * rock_det), clamp(shore_fix * 1.15, 0.0, 0.92));

	// Scrub / maquis / forest ground detail
	detail_albedo = mix(detail_albedo, detail_albedo * (0.65 + 0.72 * scrub_det) * 0.58 + veg_col * 0.42, veg * 0.62 * detail_fade);
	// Rocky limestone ridges & steep scree
	float steep = smoothstep(0.20, 0.60, rock);
	detail_albedo = mix(detail_albedo, detail_albedo * (0.62 + 0.68 * rock_det) * 0.42 + rock_col * 0.58, steep * detail_fade);
	// Airbase apron & coastal sand
	detail_albedo = mix(detail_albedo, detail_albedo * (0.72 + 0.54 * urb_det) * 0.68 + pad_col * 0.32, sand_pad * 0.48 * detail_fade);

	// Wet shoreline pebble & warm Mediterranean beach zone (-0.4m .. +2.4m)
	float shore_wet = smoothstep(-0.4, 0.25, v_world_pos.y) * (1.0 - smoothstep(1.1, 2.6, v_world_pos.y));
	vec3 shore_col = mix(vec3(0.42, 0.38, 0.31), vec3(0.62, 0.57, 0.48), smoothstep(0.3, 1.8, v_world_pos.y));
	detail_albedo = mix(detail_albedo, shore_col * (0.76 + 0.44 * rock_det), shore_wet * 0.52);

	// Kemer Urban Parcels / Gardens & Courtyard Paving (G channel)
	float parcel_t = smoothstep(0.08, 0.65, urban_parcel) * (1.0 - smoothstep(8000.0, 18000.0, dist_cam));
	vec3 garden_mix = mix(vec3(0.24, 0.32, 0.16) * (0.75 + 0.50 * scrub_det), vec3(0.56, 0.53, 0.46) * (0.75 + 0.50 * urb_det), smoothstep(0.32, 0.72, luma(urb_det) + (n_fine - 0.5) * 0.35));
	detail_albedo = mix(detail_albedo, garden_mix, parcel_t * 0.76);

	// Dry Gravel / Highway Shoulders (B channel)
	float gravel_t = smoothstep(0.12, 0.62, gravel_shoulder) * (1.0 - smoothstep(6500.0, 16000.0, dist_cam));
	vec3 gravel_col = vec3(0.54, 0.49, 0.41) * (0.72 + 0.56 * rock_det) * (0.85 + 0.30 * n_micro);
	detail_albedo = mix(detail_albedo, gravel_col, gravel_t * 0.78);

	// D400 Coastal Asphalt Highway & Kemer Urban Streets (R channel)
	float road_t = smoothstep(0.34, 0.54, road_raw) * (1.0 - smoothstep(9000.0, 21000.0, dist_cam));
	float asphalt_grain = 0.88 + 0.24 * noise2(v_world_pos.xz * 1.45);
	float tire_wear = 0.90 + 0.12 * sin(road_raw * 24.0);
	vec3 asphalt_col = vec3(0.135, 0.140, 0.148) * asphalt_grain * tire_wear;
	// Crisp faint white centerline along D400 main highway (R > 0.82)
	float center_mask = smoothstep(0.83, 0.94, road_raw) * smoothstep(0.72, 0.84, road_raw);
	float dash = smoothstep(-0.25, 0.35, sin((v_world_pos.x + v_world_pos.z) * 0.24));
	float centerline = center_mask * (0.35 + 0.65 * dash) * (1.0 - smoothstep(1400.0, 4800.0, dist_cam));
	asphalt_col = mix(asphalt_col, vec3(0.82, 0.81, 0.76), centerline * 0.58);
	detail_albedo = mix(detail_albedo, asphalt_col, road_t * 0.92);

	// Tahtali weathered Taurus karst limestone crest above 1520m (smooth stratified karst, zero harsh grain)
	float summit_t = smoothstep(1520.0, 2060.0, v_world_pos.y);
	float ridge_crag = smoothstep(0.20, 0.80, n_strata * 0.72 + n_fine * 0.28);
	vec3 rock_gentle = mix(rock_mac, rock_mic, micro_fade * 0.32);
	vec3 alpine_karst = mix(vec3(0.17, 0.165, 0.16), vec3(0.38, 0.36, 0.33), ridge_crag) * (0.86 + 0.24 * rock_gentle);
	detail_albedo = mix(detail_albedo, alpine_karst, summit_t * 0.88);

	// Dual-scale Micro-Normal Splatting (finite gradient over texture detail + procedural relief)
	float eps_uv = 0.028;
	float d_scr_0 = luma(scrub_mic);
	float d_scr_x = luma(texture(scrub_detail_tex, uv_micro + vec2(eps_uv, 0.0)).rgb);
	float d_scr_y = luma(texture(scrub_detail_tex, uv_micro + vec2(0.0, eps_uv)).rgb);

	float d_rck_0 = luma(rock_mic);
	float d_rck_x = luma(texture(rock_detail_tex, uv_micro + vec2(eps_uv, 0.0)).rgb);
	float d_rck_y = luma(texture(rock_detail_tex, uv_micro + vec2(0.0, eps_uv)).rgb);

	vec2 tex_grad = mix(vec2(d_scr_0 - d_scr_x, d_scr_0 - d_scr_y), vec2(d_rck_0 - d_rck_x, d_rck_0 - d_rck_y) * 0.35, clamp(steep + summit_t + gravel_t * 0.6, 0.0, 1.0));
	tex_grad *= (1.0 - road_t * 0.85) * micro_fade * 1.4;

	float eps = 1.25;
	float h0 = fbm(v_world_pos.xz * 0.085);
	float hx = fbm((v_world_pos.xz + vec2(eps, 0.0)) * 0.085);
	float hz = fbm((v_world_pos.xz + vec2(0.0, eps)) * 0.085);
	vec3 micro_n = normalize(vec3((h0 - hx) * 1.4 + tex_grad.x, (h0 - hz) * 1.4 + tex_grad.y, 1.0));
	vec3 tangent_n = base_n * 2.0 - 1.0;
	vec3 combined_n = normalize(mix(tangent_n, normalize(tangent_n + vec3(micro_n.xy * detail_strength * detail_fade, 0.0)), detail_fade));

	// Distant aerial-perspective haze blend toward horizon_color matching sky shader
	float aerial_t = smoothstep(11500.0, 35000.0, dist_cam);
	vec3 final_albedo = mix(detail_albedo, vec3(0.0), aerial_t * 0.82);

	ALBEDO = final_albedo;
	EMISSION = horizon_color * (aerial_t * 0.82);
	NORMAL_MAP = combined_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	float r_base = clamp(mix(0.88, 0.72, rock) - sand_pad * 0.08 + gravel_t * 0.08, 0.45, 0.95);
	float r_road = mix(r_base, 0.78, road_t);
	ROUGHNESS = mix(r_road, 0.38, shore_wet * 0.65);
	SPECULAR = mix(0.28, 0.55, shore_wet);
	METALLIC = 0.0;
}
