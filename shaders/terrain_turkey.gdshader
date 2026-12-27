shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_disabled;

uniform sampler2D satellite_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D splat_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D road_urban_tex : filter_linear_mipmap, repeat_disable;

uniform sampler2D scrub_detail_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_detail_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D urban_detail_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D scrub_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float world_size = 32000.0;
uniform float detail_strength = 0.48;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.58, 0.78, 0.96);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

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
	float detail_fade = 1.0 - smoothstep(1400.0, 5200.0, dist_cam);
	float micro_fade = 1.0 - smoothstep(260.0, 1250.0, dist_cam);

	vec3 scrub_mac = vec3(0.42);
	vec3 scrub_det = vec3(0.42);
	vec3 rock_mac = vec3(0.52);
	vec3 rock_mic = vec3(0.52);
	vec3 rock_det = vec3(0.52);
	vec3 urb_det = vec3(0.56);
	float n_fine = 0.5;
	float n_micro = 0.5;
	float n_strata = 0.5;

	vec3 tangent_n = base_n * 2.0 - 1.0;
	vec3 combined_n = tangent_n;

	float road_t = smoothstep(0.34, 0.54, road_raw) * (1.0 - smoothstep(9000.0, 21000.0, dist_cam));
	float steep = smoothstep(0.20, 0.60, rock);
	float summit_t = smoothstep(1520.0, 2060.0, v_world_pos.y);

	// Skip micro textures, strata lookups, and normal splatting past 7.5km
	if (detail_fade > 0.01) {
		vec2 uv_macro = v_world_pos.xz / 52.0;
		scrub_mac = texture(scrub_detail_tex, uv_macro).rgb;
		rock_mac = texture(rock_detail_tex, uv_macro).rgb;
		vec4 nz = texture(noise_tex, v_world_pos.xz * 0.0018);
		n_fine = nz.r;
		n_micro = nz.g;
		n_strata = nz.b;

		vec3 scrub_mic = scrub_mac;
		rock_mic = rock_mac;
		vec3 urb_mic = vec3(0.52 + 0.18 * n_fine);

		if (micro_fade > 0.02) {
			mat2 rot_uv = mat2(vec2(0.866, -0.500), vec2(0.500, 0.866));
			vec2 uv_micro = (rot_uv * v_world_pos.xz) / 6.5;
			scrub_mic = texture(scrub_detail_tex, uv_micro).rgb;
			rock_mic = texture(rock_detail_tex, uv_micro).rgb;
			urb_mic = texture(urban_detail_tex, uv_micro).rgb;

			float rock_n_w = clamp(steep + summit_t + gravel_shoulder * 0.6, 0.0, 1.0);
			vec3 n_samp = (rock_n_w > 0.35)
				? texture(rock_normal_tex, uv_micro).xyz
				: texture(scrub_normal_tex, uv_micro).xyz;
			vec2 micro_xy = (n_samp.xy * 2.0 - 1.0) * mix(0.85, 0.95, step(0.35, rock_n_w));
			micro_xy *= (1.0 - road_t * 0.85) * micro_fade;
			combined_n = normalize(mix(tangent_n, normalize(tangent_n + vec3(micro_xy * detail_strength, 0.0)), detail_fade));
		}

		scrub_det = mix(scrub_mac, scrub_mac * 0.52 + scrub_mic * 0.58, micro_fade);
		rock_det = mix(rock_mac, rock_mac * 0.50 + rock_mic * 0.60, micro_fade);
		urb_det = mix(vec3(0.52 + 0.18 * n_fine), urb_mic, micro_fade * 0.75);
	}

	vec3 rock_col = mix(vec3(0.42, 0.39, 0.35), vec3(0.70, 0.66, 0.59), n_strata) * (0.80 + 0.36 * rock_mac);
	vec3 veg_col = mix(vec3(0.09, 0.16, 0.06), vec3(0.20, 0.25, 0.11), n_fine) * (0.64 + 0.72 * scrub_det);
	vec3 pad_col = mix(vec3(0.38, 0.37, 0.35), vec3(0.50, 0.49, 0.46), n_micro) * (0.74 + 0.48 * urb_det);

	// Re-grade over-saturated neon coastal greens toward authentic Mediterranean olive-pine & warm limestone earth
	float green_ex = max(0.0, sat.g - max(sat.r, sat.b));
	vec3 olive_sat = vec3(sat.r * 1.08 + green_ex * 0.22, sat.g * 0.84, sat.b * 0.86);
	vec3 detail_albedo = mix(sat, olive_sat, smoothstep(0.01, 0.12, green_ex) * 0.78);
	detail_albedo = mix(detail_albedo, detail_albedo * vec3(1.03, 0.98, 0.91), (1.0 - veg) * 0.28);

	// Remove Esri cyan shallow-water bleed on smoothed dry coastal slopes below 5.2m
	float shore_fix = (1.0 - smoothstep(0.9, 5.2, v_world_pos.y)) * smoothstep(0.02, 0.14, sat.b - sat.r * 0.95);
	detail_albedo = mix(detail_albedo, mix(vec3(0.58, 0.54, 0.45), vec3(0.72, 0.67, 0.58), n_micro) * (0.78 + 0.42 * rock_det), clamp(shore_fix * 1.15, 0.0, 0.92));

	// Scrub / maquis / forest ground detail
	detail_albedo = mix(detail_albedo, detail_albedo * (0.65 + 0.72 * scrub_det) * 0.58 + veg_col * 0.42, veg * 0.62 * detail_fade);
	// Rocky limestone ridges & steep scree
	detail_albedo = mix(detail_albedo, detail_albedo * (0.62 + 0.68 * rock_det) * 0.42 + rock_col * 0.58, steep * detail_fade);
	// Airbase apron & coastal sand
	detail_albedo = mix(detail_albedo, detail_albedo * (0.72 + 0.54 * urb_det) * 0.68 + pad_col * 0.32, sand_pad * 0.48 * detail_fade);

	// Wet shoreline pebble & warm Mediterranean beach zone (-0.4m .. +2.4m)
	float shore_wet = smoothstep(-0.4, 0.25, v_world_pos.y) * (1.0 - smoothstep(1.1, 2.6, v_world_pos.y));
	vec3 shore_col = mix(vec3(0.42, 0.38, 0.31), vec3(0.62, 0.57, 0.48), smoothstep(0.3, 1.8, v_world_pos.y));
	detail_albedo = mix(detail_albedo, shore_col * (0.76 + 0.44 * rock_det), shore_wet * 0.52);

	// Kemer Urban Parcels / Gardens & Courtyard Paving (G channel)
	float parcel_t = smoothstep(0.08, 0.65, urban_parcel) * (1.0 - smoothstep(8000.0, 18000.0, dist_cam));
	vec3 garden_mix = mix(vec3(0.11, 0.17, 0.08) * (0.72 + 0.56 * scrub_det), vec3(0.46, 0.43, 0.38) * (0.74 + 0.52 * urb_det), smoothstep(0.32, 0.72, luma(urb_det) + (n_fine - 0.5) * 0.35));
	detail_albedo = mix(detail_albedo, garden_mix, parcel_t * 0.78);

	// Dry Gravel / Highway Shoulders (B channel)
	float gravel_t = smoothstep(0.12, 0.62, gravel_shoulder) * (1.0 - smoothstep(6500.0, 16000.0, dist_cam));
	vec3 gravel_col = vec3(0.54, 0.49, 0.41) * (0.72 + 0.56 * rock_det) * (0.85 + 0.30 * n_micro);
	detail_albedo = mix(detail_albedo, gravel_col, gravel_t * 0.78);

	// D400 Coastal Asphalt Highway & Kemer Urban Streets (R channel)
	float asphalt_grain = 0.88 + 0.24 * n_micro;
	float tire_wear = 0.90 + 0.12 * sin(road_raw * 24.0);
	vec3 asphalt_col = vec3(0.135, 0.140, 0.148) * asphalt_grain * tire_wear;
	float center_mask = smoothstep(0.83, 0.94, road_raw) * smoothstep(0.72, 0.84, road_raw);
	float dash = smoothstep(-0.25, 0.35, sin((v_world_pos.x + v_world_pos.z) * 0.24));
	float centerline = center_mask * (0.35 + 0.65 * dash) * (1.0 - smoothstep(1400.0, 4800.0, dist_cam));
	asphalt_col = mix(asphalt_col, vec3(0.82, 0.81, 0.76), centerline * 0.58);
	detail_albedo = mix(detail_albedo, asphalt_col, road_t * 0.92);

	// Tahtali weathered Taurus karst limestone crest above 1520m
	float ridge_crag = smoothstep(0.20, 0.80, n_strata * 0.72 + n_fine * 0.28);
	vec3 rock_gentle = mix(rock_mac, rock_mic, micro_fade * 0.32);
	vec3 alpine_karst = mix(vec3(0.17, 0.165, 0.16), vec3(0.38, 0.36, 0.33), ridge_crag) * (0.86 + 0.24 * rock_gentle);
	detail_albedo = mix(detail_albedo, alpine_karst, summit_t * 0.88);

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
	METALLIC = 0.0;
}
