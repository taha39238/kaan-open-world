shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform float ab_intensity = 0.0;
uniform float mil_intensity = 0.5;
uniform float flicker_seed = 0.0;

void fragment() {
	// Custom SurfaceTool cone maps UV.y exactly 0.0 (nozzle) -> 1.0 (plume tip)
	float along = clamp(UV.y, 0.0, 1.0);
	float t = TIME * 38.0 + flicker_seed;

	float diamonds = pow(max(0.0, sin(along * 24.0 - t * 0.42)), 3.0) * smoothstep(0.95, 0.25, along);
	float tail_fade = smoothstep(1.0, 0.15, along);
	float core_fade = pow(clamp(1.0 - along, 0.0, 1.0), 1.7) * tail_fade;
	float edge_noise = 0.86 + 0.14 * sin(UV.x * 18.0 + t) * cos(along * 18.0 - t);

	// Rich amber-orange-blue plasma without HDR white blowout
	vec3 col_core = vec3(0.55, 0.78, 1.0);
	vec3 col_mid = vec3(1.0, 0.46, 0.10);
	vec3 col_tip = vec3(0.85, 0.18, 0.03);

	vec3 plume_col = mix(col_core, col_mid, smoothstep(0.04, 0.42, along));
	plume_col = mix(plume_col, col_tip, smoothstep(0.38, 0.92, along));
	plume_col += vec3(1.0, 0.72, 0.35) * diamonds * 0.95 * ab_intensity;

	float mil_glow = mil_intensity * 0.22 * exp(-along * 4.5) * tail_fade;
	float ab_glow = ab_intensity * (0.78 * core_fade + 0.65 * diamonds * core_fade);
	float alpha = clamp((mil_glow + ab_glow) * edge_noise, 0.0, 0.92);

	ALBEDO = plume_col * (0.85 + ab_intensity * 0.95);
	ALPHA = alpha;
}
