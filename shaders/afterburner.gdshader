shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform float ab_intensity = 0.0;
uniform float mil_intensity = 0.5;
uniform float flicker_seed = 0.0;
uniform float layer_mode = 0.0; // 0.0 = inner HDR Mach shock-diamond core, 1.0 = outer fiery turbulent sheath

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float t = TIME * 44.0 + flicker_seed;

	float fresnel = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), mix(0.65, 1.30, layer_mode));

	// 5 crisp HDR Mach shock diamonds along exhaust axis
	float wave = max(0.0, sin(along * 29.0 - t * 0.34));
	float diamonds = pow(wave, 5.8) * smoothstep(0.02, 0.14, along) * smoothstep(0.94, 0.22, along);
	float diamond_halos = pow(wave, 2.4) * smoothstep(0.92, 0.12, along);

	float tail_fade = smoothstep(1.0, 0.06, along);
	float core_fade = pow(clamp(1.0 - along, 0.0, 1.0), mix(1.55, 1.15, layer_mode)) * tail_fade;
	float edge_turb = 0.82 + 0.18 * sin(UV.x * 24.0 + t) * cos(along * 18.0 - t * 0.9);
	float sheath_flicker = 0.78 + 0.22 * sin(along * 32.0 - t * 1.1 + UV.x * 12.0);

	// Inner layer: intense blue-violet turbine root -> crisp HDR white-gold Mach shock diamonds
	// Outer layer: fiery orange-amber turbulent plasma sheath
	vec3 root_blue = vec3(0.32, 0.64, 1.25);
	vec3 core_gold = vec3(1.15, 0.62, 0.18);
	vec3 tip_red   = vec3(0.82, 0.16, 0.03);

	vec3 plume_col = mix(root_blue, core_gold, smoothstep(0.03, 0.26, along));
	if (layer_mode > 0.5) {
		plume_col = mix(vec3(1.0, 0.48, 0.10), tip_red, smoothstep(0.18, 0.86, along)) * sheath_flicker;
	} else {
		plume_col = mix(plume_col, tip_red, smoothstep(0.45, 0.92, along));
		// Blazing HDR white-gold Mach diamond centers
		plume_col += vec3(2.2, 1.75, 0.95) * diamonds * ab_intensity;
		plume_col += vec3(1.1, 0.65, 0.20) * diamond_halos * 0.45 * ab_intensity;
	}

	float mil_glow = mil_intensity * 0.18 * exp(-along * 5.0) * tail_fade * (1.0 - layer_mode * 0.78);
	float ab_glow = ab_intensity * mix(
		0.52 * core_fade + 0.88 * diamonds * tail_fade,
		0.36 * core_fade * sheath_flicker,
		layer_mode
	);
	float alpha = clamp((mil_glow + ab_glow) * edge_turb * fresnel, 0.0, 0.92);

	ALBEDO = plume_col * (0.55 + ab_intensity * 0.55);
	ALPHA = alpha;
}
