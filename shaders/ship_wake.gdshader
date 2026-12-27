shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform float speed_uv : hint_range(0.05, 1.0) = 0.24;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.17 + vec2(3.1, 1.7));
	v += 0.15 * vnoise(p * 4.43 - vec2(1.9, 5.2));
	return v;
}

void fragment() {
	float y = clamp(UV.y, 0.0, 1.0);
	float lat = clamp(abs(UV.x - 0.5) * 2.0, 0.0, 1.0);

	// Soft longitudinal and lateral envelope — zero visible quad edges
	float stern_in = smoothstep(0.0, 0.035, y);
	float aft_fade = pow(max(0.0, 1.0 - smoothstep(0.06, 1.0, y)), 1.55);
	float edge_fade = 1.0 - smoothstep(0.62, 0.98, lat);

	// Central turbulent prop wash + twin Kelvin V-arms
	float prop_wash = exp(-lat * lat * 9.5) * (1.0 - smoothstep(0.10, 0.92, y));
	float arm_center = mix(0.36, 0.72, y);
	float arm_width = mix(0.16, 0.24, y);
	float kelvin_arm = exp(-pow((lat - arm_center) / max(arm_width, 0.05), 2.0));

	// Churning sea-foam pattern scrolling astern
	vec2 flow_uv = vec2((UV.x - 0.5) * 9.0, y * 16.0 - TIME * speed_uv * 6.5);
	float n1 = fbm(flow_uv);
	float n2 = fbm(flow_uv * 2.1 + vec2(0.0, -TIME * speed_uv * 3.0));
	float foam_tex = smoothstep(0.28, 0.80, n1 * 0.65 + n2 * 0.35 + (1.0 - y) * 0.20);

	float pattern = prop_wash * (0.55 + 0.45 * foam_tex) + kelvin_arm * (0.35 + 0.65 * foam_tex) * 0.62;
	float alpha = pattern * stern_in * aft_fade * edge_fade * 0.62;

	vec3 aerated_sea = vec3(0.56, 0.76, 0.83);
	vec3 sunlit_foam = vec3(0.92, 0.95, 0.97);
	ALBEDO = mix(aerated_sea, sunlit_foam, clamp(foam_tex * 0.85 + prop_wash * 0.35, 0.0, 1.0));
	ALPHA = clamp(alpha, 0.0, 0.62);
}
