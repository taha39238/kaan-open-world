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
	float du = max(fwidth(u), 0.002);
	float ds = max(fwidth(s), 0.04);
	float curb_aa = max(0.015, du * 1.4);
	float is_curb = (1.0 - smoothstep(0.095 - curb_aa, 0.095 + curb_aa, u)) + smoothstep(0.905 - curb_aa, 0.905 + curb_aa, u);
	is_curb = clamp(is_curb, 0.0, 1.0);

	float grain_fade = 1.0 - smoothstep(140.0, 850.0, dist_cam);
	float n_grain = (noise2(v_world_pos.xz * 1.8) * 0.65 * grain_fade + noise2(v_world_pos.xz * 0.25) * 0.35);
	vec3 asphalt = vec3(0.115, 0.120, 0.128) * (0.87 + 0.26 * n_grain);
	// Subtle twin lane tire tracks
	float lane_l = exp(-pow((u - 0.33) / 0.08, 2.0));
	float lane_r = exp(-pow((u - 0.67) / 0.08, 2.0));
	asphalt *= (1.0 - (lane_l + lane_r) * 0.10);

	// Derivative-antialiased solid white outer edge lines + dashed white centerline (zero jagged moire)
	float w_edge = 0.0085;
	float aa_u = max(0.004, du * 1.35);
	float aa_atten_u = clamp(w_edge / max(w_edge, du * 1.35), 0.0, 1.0);
	float edge_line = ((1.0 - smoothstep(w_edge - aa_u, w_edge + aa_u, abs(u - 0.155)))
		+ (1.0 - smoothstep(w_edge - aa_u, w_edge + aa_u, abs(u - 0.845)))) * aa_atten_u;

	float dash_dist = abs(fract(s / 14.0) - 0.5);
	float aa_s = clamp(ds / 14.0 * 1.4, 0.015, 0.24);
	float aa_atten_s = clamp(2.8 / max(2.8, ds), 0.0, 1.0);
	float dash = (1.0 - smoothstep(0.20 - aa_s, 0.20 + aa_s, dash_dist)) * aa_atten_s;
	float center_line = (1.0 - smoothstep(w_edge - aa_u, w_edge + aa_u, abs(u - 0.50))) * aa_atten_u * dash;
	float paint = clamp(edge_line + center_line, 0.0, 1.0) * (1.0 - smoothstep(1400.0, 4800.0, dist_cam));

	vec3 curb_col = vec3(0.56, 0.54, 0.49) * (0.86 + 0.24 * n_grain);
	vec3 road_col = mix(asphalt, vec3(0.86, 0.85, 0.80), paint * 0.78);
	vec3 col = mix(road_col, curb_col, is_curb);

	float aerial_t = smoothstep(11500.0, 35000.0, dist_cam);
	ALBEDO = mix(col, vec3(0.0), aerial_t * 0.82);
	EMISSION = horizon_color * (aerial_t * 0.82);
	ROUGHNESS = mix(0.78, 0.92, is_curb);
	SPECULAR = 0.25;
	METALLIC = 0.0;
}
