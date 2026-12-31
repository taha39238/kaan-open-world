shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float ab_intensity : hint_range(0.0, 1.2) = 0.0;
uniform float mil_intensity : hint_range(0.0, 1.0) = 0.5;
uniform float ignite_flash : hint_range(0.0, 1.0) = 0.0;
uniform float daylight_factor : hint_range(0.0, 1.0) = 1.0;
uniform float flicker_seed = 0.0;
uniform float layer_mode = 0.0; // 0=inner core, 1=outer sheath, 2=axial fins, 3=3D shock diamonds

varying vec3 v_axis_view;

void vertex() {
	v_axis_view = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	if (layer_mode < 1.5) {
		float flutter = sin(UV.y * 28.0 - TIME * 56.0 + flicker_seed) * smoothstep(0.05, 0.42, UV.y);
		float radial_scale = 1.0 + (0.025 + 0.048 * layer_mode) * flutter * ab_intensity;
		VERTEX.xy *= radial_scale;
	} else if (layer_mode >= 2.5) {
		VERTEX.z += sin(TIME * 48.0 + flicker_seed + UV.y * 20.0) * 0.045 * smoothstep(0.08, 0.30, UV.y) * ab_intensity;
	}
}

void fragment() {
	float along = clamp(UV.y, 0.0, 1.0);
	float t = TIME * 52.0 + flicker_seed;

	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float axis_align = clamp(abs(dot(normalize(VIEW), normalize(v_axis_view))), 0.0, 1.0);
	float rear_blend = smoothstep(0.55, 0.90, axis_align);

	vec4 n_fast = texture(noise_tex, vec2(UV.x * 2.4 + flicker_seed * 0.17, along * 1.8 - TIME * 8.4));
	vec4 n_detail = texture(noise_tex, vec2(UV.x * 5.0 - flicker_seed * 0.23, along * 3.4 - TIME * 14.5));
	float turb = mix(n_fast.r, n_detail.g, 0.48);
	float turb_sharp = pow(clamp(turb * 1.15, 0.0, 1.0), 1.55);
	float flicker = 0.90 + 0.10 * sin(t * 1.25 + along * 8.0) * (0.75 + 0.5 * n_detail.a);

	float hdr_gain = mix(0.76, 1.18, daylight_factor) * (1.0 + ignite_flash * 0.45);

	// Calibrated F110 plasma palette (cuts cleanly over bright daylight sky without pink/salmon shift)
	vec3 col_violet  = vec3(0.28, 0.72, 3.25);
	vec3 col_core_w  = vec3(3.60, 2.55, 1.12);
	vec3 col_gold    = vec3(2.85, 1.38, 0.16);
	vec3 col_orange  = vec3(2.55, 0.86, 0.06);
	vec3 col_crimson = vec3(1.55, 0.26, 0.02);

	vec3 plume_col = vec3(0.0);
	float alpha = 0.0;

	if (layer_mode < 0.5) {
		// Layer 0: Inner Supersonic Core Cone
		float tip_mod = 0.45 + 0.85 * turb_sharp;
		float taper = smoothstep(0.0, 0.05, along) * pow(clamp(1.0 - along, 0.0, 1.0), 1.20) * mix(1.0, tip_mod, smoothstep(0.32, 0.95, along));
		float cell = max(0.0, sin(along * 34.0 - t * 0.22));
		float d_wave = pow(cell, 4.2) * smoothstep(0.04, 0.14, along) * smoothstep(0.92, 0.20, along);
		float view_f = mix(pow(ndv, 1.25), 0.32 + 0.55 * pow(ndv, 0.55), rear_blend);

		plume_col = mix(col_violet, col_gold, smoothstep(0.05, 0.20, along));
		plume_col = mix(plume_col, col_orange, smoothstep(0.28, 0.66, along));
		plume_col = mix(plume_col, col_crimson, smoothstep(0.68, 0.98, along));
		plume_col += col_core_w * d_wave * 0.75 * ab_intensity;

		// Subtle recessed warm glow inside nozzle at dry MIL power
		float mil_glow = mil_intensity * 0.14 * exp(-along * 7.5) * smoothstep(0.0, 0.04, along);
		float ab_glow = ab_intensity * (0.44 * taper + 0.48 * d_wave * taper);
		alpha = (mil_glow + ab_glow) * view_f;
	} else if (layer_mode < 1.5) {
		// Layer 1: Outer Turbulent Fiery Plasma Sheath
		float frayed_end = clamp(1.0 - smoothstep(0.36 + turb_sharp * 0.42, 0.98, along), 0.0, 1.0);
		float taper = smoothstep(0.0, 0.08, along) * frayed_end * (0.40 + 0.95 * turb_sharp);
		float view_f = mix(pow(ndv, 1.55), 0.26 + 0.52 * pow(ndv, 0.65), rear_blend);

		plume_col = mix(col_violet * 0.55, col_orange, smoothstep(0.02, 0.16, along));
		plume_col = mix(plume_col, col_crimson, smoothstep(0.50, 0.96, along));

		alpha = ab_intensity * 0.44 * taper * view_f;
	} else if (layer_mode < 2.5) {
		// Layer 2: 3 Crossed Volumetric Axial Flame Fins (translucent fiery ribbons + centerline spine)
		float radial = abs(UV.x * 2.0 - 1.0);
		float core_r = exp(-radial * radial * 6.8);
		float sheath_r = smoothstep(1.0, 0.18, radial) * (0.28 + 0.92 * turb_sharp);
		float cell = max(0.0, sin(along * 34.0 - t * 0.22));
		float d_core = pow(cell, 4.4) * exp(-radial * radial * 11.0) * smoothstep(0.04, 0.14, along) * smoothstep(0.90, 0.22, along);
		float fin_vis = smoothstep(0.12, 0.62, ndv);
		float taper = smoothstep(0.0, 0.06, along) * pow(clamp(1.0 - along, 0.0, 1.0), 1.24);

		vec3 axis_col = mix(col_violet * 0.95, col_gold * 1.10, smoothstep(0.05, 0.22, along));
		axis_col = mix(axis_col, col_orange, smoothstep(0.32, 0.78, along));
		plume_col = mix(col_crimson, axis_col, core_r) + col_core_w * 0.85 * d_core;

		float mil_fin = mil_intensity * 0.08 * exp(-along * 7.0) * core_r;
		float ab_fin = ab_intensity * (0.30 * core_r + 0.20 * sheath_r + 0.55 * d_core) * taper;
		alpha = (mil_fin + ab_fin) * fin_vis;
	} else {
		// Layer 3: 6 Sculpted 3D Biconic Mach Shock Diamonds + Throat Combustion Core (soft volumetric rim falloff)
		float rim_soft = smoothstep(0.06, 0.72, ndv) * pow(ndv, 0.55);
		float shape = pow(smoothstep(0.0, 0.62, UV.x), 1.35) * rim_soft;
		float decay = pow(clamp(1.0 - along * 0.84, 0.08, 1.0), 1.10);

		if (along < 0.08) {
			plume_col = mix(col_violet * 1.05, col_core_w * 0.95, pow(UV.x, 1.8));
			// Visible throat dome ONLY when afterburner is lighting up (dry MIL stays subtle)
			alpha = ab_intensity * 0.72 * shape * (0.86 + 0.14 * n_detail.r);
		} else {
			vec3 d_col = mix(col_core_w * 1.15, col_gold * 1.10, smoothstep(0.12, 0.56, along));
			d_col = mix(d_col, col_orange, smoothstep(0.56, 0.92, along));
			plume_col = d_col;
			alpha = ab_intensity * 0.84 * decay * shape * (0.86 + 0.14 * n_detail.r);
		}
	}

	ALBEDO = clamp(plume_col * hdr_gain * flicker, vec3(0.0), vec3(6.5));
	ALPHA = clamp(alpha, 0.0, 0.90);
}
