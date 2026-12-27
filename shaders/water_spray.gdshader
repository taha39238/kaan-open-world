shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform float age_fade = 1.0;
uniform vec3 spray_color : source_color = vec3(0.86, 0.94, 0.98);

void fragment() {
	// UV.x across ribbon width (0..1), UV.y along trail length (0=newest, 1=oldest)
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float edge_soft = pow(clamp(edge, 0.0, 1.0), 1.4);
	// Two bright foam/dust arms near edges of V-wake + frothy inner mist
	float wake_arms = smoothstep(0.15, 0.55, abs(UV.x * 2.0 - 1.0)) * (1.0 - smoothstep(0.75, 1.0, abs(UV.x * 2.0 - 1.0)));
	float len_fade = (1.0 - UV.y) * smoothstep(0.0, 0.012, UV.y);
	float noise_mod = 0.72 + 0.28 * sin(UV.y * 42.0 - TIME * 12.0) * cos(UV.x * 19.0);
	float alpha = clamp((edge_soft * 0.42 + wake_arms * 0.78) * len_fade * noise_mod * age_fade, 0.0, 0.92);
	ALBEDO = spray_color;
	ALPHA = alpha;
}
