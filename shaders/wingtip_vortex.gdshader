shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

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

void fragment() {
	// Gaussian transverse condensation core (UV.x = 0..1 across width, UV.y = 0..1 head to tail)
	float dx = (UV.x - 0.5) * 2.0;
	float gauss = exp(-dx * dx * 3.2) * (1.0 - smoothstep(0.65, 1.0, abs(dx)));

	// Scrolling wispy vortex breakup
	float n1 = noise2(vec2(UV.x * 6.0, UV.y * 28.0 - TIME * 4.5));
	float n2 = noise2(vec2(UV.x * 12.0 + 3.1, UV.y * 54.0 - TIME * 7.2));
	float wisp = 0.68 + 0.32 * (n1 * 0.6 + n2 * 0.4);

	float alpha = clamp(gauss * wisp * COLOR.a, 0.0, 0.85);
	ALBEDO = COLOR.rgb;
	ALPHA = alpha;
}
