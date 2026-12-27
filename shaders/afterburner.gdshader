shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform float ab_intensity = 0.0;
uniform float mil_intensity = 0.5;
uniform float flicker_seed = 0.0;
uniform float layer_mode = 0.0; // 0.0 = inner shock-diamond core, 1.0 = outer fiery plasma sheath

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float t = TIME * 42.0 + flicker_seed;

	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(ndv, mix(2.35, 2.75, layer_mode));

	// Soft lengthwise taper so plume enters cleanly from nozzle and dissolves naturally
	float length_taper = smoothstep(0.0, 0.10, along) * pow(clamp(1.0 - along, 0.0, 1.0), 1.45);

	// Elongated warm amber-gold Mach shock diamonds along exhaust axis
	float wave = max(0.0, sin(along * 24.0 - t * 0.30));
	float diamonds = pow(wave, 3.8) * smoothstep(0.04, 0.18, along) * smoothstep(0.95, 0.20, along);
	float diamond_halos = pow(wave, 2.0) * smoothstep(0.92, 0.14, along);

	float edge_turb = 0.84 + 0.16 * sin(UV.x * 22.0 + t) * cos(along * 16.0 - t * 0.85);
	float sheath_flicker = 0.80 + 0.20 * sin(along * 28.0 - t * 1.05 + UV.x * 10.0);

	// Inner layer: translucent blue-violet throat -> warm amber-gold Mach diamonds
	// Outer layer: translucent fiery amber-orange plasma sheath
	vec3 throat_violet = vec3(0.34, 0.52, 1.15);
	vec3 core_amber    = vec3(1.05, 0.62, 0.22);
	vec3 tip_orange    = vec3(0.72, 0.20, 0.05);

	vec3 plume_col = mix(throat_violet, core_amber, smoothstep(0.08, 0.34, along));
	if (layer_mode > 0.5) {
		plume_col = mix(vec3(0.92, 0.44, 0.12), tip_orange, smoothstep(0.20, 0.88, along)) * sheath_flicker;
	} else {
		plume_col = mix(plume_col, tip_orange, smoothstep(0.50, 0.94, along));
		plume_col += vec3(1.35, 0.92, 0.42) * diamonds * ab_intensity;
		plume_col += vec3(0.85, 0.46, 0.14) * diamond_halos * 0.30 * ab_intensity;
	}

	float mil_glow = mil_intensity * 0.14 * exp(-along * 4.5) * smoothstep(0.0, 0.05, along) * (1.0 - layer_mode * 0.82);
	float ab_glow = ab_intensity * mix(
		0.34 * length_taper + 0.54 * diamonds * length_taper,
		0.22 * length_taper * sheath_flicker,
		layer_mode
	);
	float alpha = clamp((mil_glow + ab_glow) * edge_turb * fresnel, 0.0, 0.78);

	ALBEDO = plume_col * (0.42 + ab_intensity * 0.38);
	ALPHA = alpha;
}
