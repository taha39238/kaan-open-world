shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform float vapor_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float scroll_speed = 5.2;
uniform float side_sign = 1.0;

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
		p = rot * p * 2.06 + vec2(7.1, 3.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float t = TIME * scroll_speed;
	vec2 flow_uv = vec2(UV.x * 5.8 + side_sign * 1.3, UV.y * 9.5 - t);
	float n1 = fbm(flow_uv);
	float n2 = fbm(flow_uv * 2.25 + vec2(sin(UV.y * 4.5) * 0.45, -t * 0.72));

	float lead_in = smoothstep(0.01, 0.18, UV.y);
	float trail_out = 1.0 - smoothstep(0.56, 0.99, UV.y);
	float root_fade = smoothstep(0.0, 0.13, UV.x);
	float tip_fade = 1.0 - smoothstep(0.62, 0.98, UV.x);

	// Strong turbulent LEX vortex filament + feathered condensation sheet across dorsal wings
	float core_streak = exp(-pow((UV.x - mix(0.22, 0.46, UV.y)) / 0.23, 2.0));
	float sheet_fill = root_fade * tip_fade * (0.48 + 0.72 * core_streak);

	float turb = smoothstep(0.18, 0.74, n1 * 0.62 + n2 * 0.38);
	float grazing = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 0.38);
	float alpha = sheet_fill * lead_in * trail_out * (0.42 + 0.68 * turb) * grazing * vapor_intensity * 0.88;

	ALBEDO = mix(vec3(0.92, 0.96, 1.0), vec3(1.12, 1.15, 1.18), turb * 0.65 + core_streak * 0.35);
	ALPHA = clamp(alpha, 0.0, 0.90);
}
