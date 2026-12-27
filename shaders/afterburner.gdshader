shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform float ab_intensity = 0.0;
uniform float mil_intensity = 0.5;
uniform float flicker_seed = 0.0;
uniform float layer_mode = 0.0; // 0.0 = inner shock-diamond core, 1.0 = outer soft flame envelope

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float t = TIME * 40.0 + flicker_seed;

	// View-angle Fresnel falloff so silhouettes look soft and volumetric from every camera angle
	float fresnel = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), mix(0.70, 1.25, layer_mode));

	// 5 crisp pulsing Mach shock diamonds along exhaust axis
	float diamonds = pow(max(0.0, sin(along * 26.0 - t * 0.36)), 3.2) * smoothstep(0.92, 0.18, along);
	float tail_fade = smoothstep(1.0, 0.08, along);
	float core_fade = pow(clamp(1.0 - along, 0.0, 1.0), mix(1.8, 1.25, layer_mode)) * tail_fade;
	float edge_noise = 0.86 + 0.14 * sin(UV.x * 20.0 + t) * cos(along * 16.0 - t * 0.8);

	// Inner layer: blue-violet combustion root -> bright gold Mach diamonds
	// Outer layer: soft roaring fiery orange-amber plasma envelope
	vec3 col_core = mix(vec3(0.32, 0.62, 1.0), vec3(1.0, 0.50, 0.12), layer_mode);
	vec3 col_mid = mix(vec3(1.0, 0.44, 0.10), vec3(0.92, 0.30, 0.05), layer_mode);
	vec3 col_tip = vec3(0.75, 0.12, 0.02);

	vec3 plume_col = mix(col_core, col_mid, smoothstep(0.04, 0.36, along));
	plume_col = mix(plume_col, col_tip, smoothstep(0.32, 0.90, along));
	if (layer_mode < 0.5) {
		plume_col += vec3(1.0, 0.78, 0.35) * diamonds * 0.92 * ab_intensity;
	}

	float mil_glow = mil_intensity * 0.16 * exp(-along * 5.2) * tail_fade * (1.0 - layer_mode * 0.75);
	float ab_glow = ab_intensity * mix(0.58 * core_fade + 0.62 * diamonds * core_fade, 0.34 * core_fade, layer_mode);
	float alpha = clamp((mil_glow + ab_glow) * edge_noise * fresnel, 0.0, 0.84);

	ALBEDO = plume_col * (0.48 + ab_intensity * 0.36);
	ALPHA = alpha;
}
