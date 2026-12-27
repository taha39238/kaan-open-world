shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec3 horizon_color : source_color = vec3(0.48, 0.66, 0.84);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV.x: 0..1 across road + embankment skirts; UV.y: arc length in meters
	float u = clamp(UV.x, 0.0, 1.0);
	float s = UV.y;
	float dist_cam = length(v_world_pos - CAMERA_POSITION_WORLD);

	// 0.00..0.10 & 0.90..1.00 = concrete curb & earth shoulder embankment
	float is_curb = (1.0 - smoothstep(0.08, 0.11, u)) + smoothstep(0.89, 0.92, u);
	is_curb = clamp(is_curb, 0.0, 1.0);

	float n_grain = noise2(v_world_pos.xz * 1.8) * 0.65 + noise2(v_world_pos.xz * 0.25) * 0.35;
	vec3 asphalt = vec3(0.115, 0.120, 0.128) * (0.85 + 0.30 * n_grain);
	// Subtle twin lane tire tracks
	float lane_l = exp(-pow((u - 0.33) / 0.08, 2.0));
	float lane_r = exp(-pow((u - 0.67) / 0.08, 2.0));
	asphalt *= (1.0 - (lane_l + lane_r) * 0.10);

	// Solid white outer edge lines (u ~ 0.15, 0.85) + dashed white centerline (u ~ 0.50)
	float edge_line = smoothstep(0.018, 0.006, abs(u - 0.155)) + smoothstep(0.018, 0.006, abs(u - 0.845));
	float dash = smoothstep(0.45, 0.55, fract(s / 14.0)) * (1.0 - smoothstep(0.92, 0.98, fract(s / 14.0)));
	float center_line = smoothstep(0.016, 0.005, abs(u - 0.50)) * dash;
	float paint = clamp(edge_line + center_line, 0.0, 1.0) * (1.0 - smoothstep(1800.0, 6500.0, dist_cam));

	vec3 curb_col = vec3(0.56, 0.54, 0.49) * (0.85 + 0.25 * n_grain);
	vec3 road_col = mix(asphalt, vec3(0.88, 0.87, 0.82), paint * 0.82);
	vec3 col = mix(road_col, curb_col, is_curb);

	float aerial_t = smoothstep(11500.0, 35000.0, dist_cam);
	ALBEDO = mix(col, vec3(0.0), aerial_t * 0.82);
	EMISSION = horizon_color * (aerial_t * 0.82);
	ROUGHNESS = mix(0.78, 0.92, is_curb);
	SPECULAR = 0.25;
	METALLIC = 0.0;
}
