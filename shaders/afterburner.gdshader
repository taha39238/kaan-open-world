shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform float ab_intensity = 0.0;
uniform float mil_intensity = 0.5;
uniform float flicker_seed = 0.0;

void fragment() {
	// UV.y = 0 at nozzle exit -> 1 at plume tip
	float along = clamp(UV.y, 0.0, 1.0);
	float t = TIME * 38.0 + flicker_seed;

	// High-frequency turbulent jet shear + 4 distinct Mach shock diamonds
	float diamonds = pow(max(0.0, sin(along * 25.0 - t * 0.45)), 3.0);
	float core_fade = pow(clamp(1.0 - along, 0.0, 1.0), 1.35);
	float edge_noise = 0.85 + 0.15 * sin(UV.x * 18.0 + t) * cos(along * 20.0 - t);

	// Inner white-blue plasma -> warm orange-amber exhaust
	vec3 col_core = vec3(0.75, 0.88, 1.0);
	vec3 col_mid = vec3(1.0, 0.56, 0.16);
	vec3 col_tip = vec3(0.95, 0.28, 0.05);

	vec3 plume_col = mix(col_core, col_mid, smoothstep(0.05, 0.55, along));
	plume_col = mix(plume_col, col_tip, smoothstep(0.45, 0.95, along));
	plume_col += vec3(0.95, 0.88, 0.72) * diamonds * 1.45 * ab_intensity;

	float mil_glow = mil_intensity * 0.22 * exp(-along * 5.0);
	float ab_glow = ab_intensity * (0.95 * core_fade + 0.85 * diamonds * core_fade);
	float alpha = clamp((mil_glow + ab_glow) * edge_noise, 0.0, 1.0);

	ALBEDO = plume_col * (1.2 + ab_intensity * 2.2);
	ALPHA = alpha;
}
