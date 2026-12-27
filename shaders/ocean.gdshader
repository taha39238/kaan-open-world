shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform sampler2D splat_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float world_size = 32000.0;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.48, 0.66, 0.84);
uniform float wind_speed = 1.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Analytical C2-continuous quintic noise value + exact gradient (zero moire, zero Venetian-blind stripes!)
vec3 noise2_grad(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);

	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));

	float k1 = b - a;
	float k2 = c - a;
	float k3 = a - b - c + d;
	float val = a + k1 * u.x + k2 * u.y + k3 * u.x * u.y;
	vec2 g = du * vec2(k1 + k3 * u.y, k2 + k3 * u.x);
	return vec3(val, g.x, g.y);
}

void eval_ocean_waves(vec2 p, float t, float cam_dist, out float out_h, out vec2 out_grad) {
	float fade_med = 1.0 - smoothstep(1400.0, 9500.0, cam_dist);
	float fade_cap = 1.0 - smoothstep(180.0, 850.0, cam_dist);

	mat2 r1 = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	mat2 r2 = mat2(vec2(0.54, 0.84), vec2(-0.84, 0.54));

	// Octave 1 & 2: natural multi-directional Mediterranean swells
	float s1 = 0.028;
	vec3 n1 = noise2_grad(p * s1 + vec2(t * 0.35, t * 0.22));
	float s2 = 0.068;
	vec2 p2 = r1 * p;
	vec3 n2 = noise2_grad(p2 * s2 + vec2(-t * 0.48, t * 0.30));
	vec2 g2 = transpose(r1) * (n2.yz * s2);

	out_h = n1.x * 0.52 + n2.x * 0.28;
	out_grad = n1.yz * (s1 * 0.52) + g2 * 0.28;

	// Octave 3: mid-scale wind chop faded cleanly past 9.5km
	if (fade_med > 0.005) {
		float s3 = 0.165;
		vec2 p3 = r2 * p;
		vec3 n3 = noise2_grad(p3 * s3 + vec2(t * 0.62, -t * 0.52));
		vec2 g3 = transpose(r2) * (n3.yz * s3);
		out_h += n3.x * 0.14 * fade_med;
		out_grad += g3 * (0.14 * fade_med);
	}

	// Anisotropic high-frequency capillary ripples near camera (< 850m)
	if (cam_dist < 850.0 && fade_cap > 0.005) {
		float s4 = 0.52;
		vec2 p4 = vec2(p.x * 1.3, p.y * 0.85);
		vec3 n4 = noise2_grad(p4 * s4 + vec2(-t * 0.95, t * 0.72));
		vec2 g4 = vec2(n4.y * 1.3, n4.z * 0.85) * s4;

		float s5 = 1.28;
		vec2 p5 = r1 * vec2(p.x * 0.85, p.y * 1.35);
		vec3 n5 = noise2_grad(p5 * s5 + vec2(t * 1.25, -t * 1.05));
		vec2 g5 = (transpose(r1) * (n5.yz * s5)) * vec2(0.85, 1.35);

		out_h += (n4.x * 0.05 + n5.x * 0.025) * fade_cap;
		out_grad += (g4 * 0.05 + g5 * 0.025) * fade_cap;
	}
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wind_speed;
	vec2 p = v_world_pos.xz;
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);

	float h0 = 0.0;
	vec2 grad = vec2(0.0);
	eval_ocean_waves(p, t, cam_dist, h0, grad);

	float normal_fade = 1.0 - smoothstep(2200.0, 22000.0, cam_dist);
	float slope_gain = mix(3.3, 1.5, smoothstep(800.0, 12000.0, cam_dist)) * normal_fade;
	vec3 wave_n = normalize(vec3(-grad.x * slope_gain, 1.0, -grad.y * slope_gain));

	NORMAL = normalize((VIEW_MATRIX * vec4(wave_n, 0.0)).xyz);

	// Smooth feathered 32km edge transition eliminating square bounding seam
	vec2 terrain_uv = (p / world_size) + 0.5;
	float edge_x = min(terrain_uv.x, 1.0 - terrain_uv.x);
	float edge_y = min(terrain_uv.y, 1.0 - terrain_uv.y);
	float in_bounds = smoothstep(0.0, 0.08, min(edge_x, edge_y));
	float water_depth = mix(1.0, texture(splat_tex, clamp(terrain_uv, 0.0, 1.0)).a, in_bounds);

	// Antalya turquoise coastal shallows -> rich sapphire Mediterranean absorption
	vec3 shallow_col = vec3(0.02, 0.36, 0.44);
	vec3 mid_col = vec3(0.010, 0.130, 0.26);
	vec3 deep_col = vec3(0.006, 0.055, 0.15);
	vec3 water_col = mix(shallow_col, mid_col, smoothstep(0.0, 0.26, water_depth));
	water_col = mix(water_col, deep_col, smoothstep(0.20, 0.82, water_depth));

	// Smooth animated shoreline surf + near-field breaking crest foam (strictly faded past 650m!)
	float shore_band = smoothstep(0.002, 0.035, water_depth) * (1.0 - smoothstep(0.035, 0.135, water_depth)) * in_bounds;
	float surf_wave = sin(water_depth * 64.0 - t * 2.3 + sin(p.x * 0.035 + p.y * 0.042) * 2.8);
	float foam = shore_band * smoothstep(0.24, 0.86, surf_wave) * 0.46;

	float whitecap_fade = 1.0 - smoothstep(160.0, 650.0, cam_dist);
	float whitecap = smoothstep(0.72, 0.90, h0) * 0.22 * whitecap_fade;
	water_col = mix(water_col, vec3(0.88, 0.94, 0.98), clamp(foam + whitecap, 0.0, 0.80));

	// Physical Schlick Fresnel Sky Reflection (never black at sunset!)
	vec3 s_dir = normalize(sun_dir);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(wave_n, view_dir), 0.0, 1.0), 5.0);
	float sun_up = clamp(s_dir.y * 2.8 + 0.14, 0.05, 1.0);
	float golden_warm = clamp(1.0 - s_dir.y * 2.4, 0.0, 1.0) * smoothstep(-0.06, 0.10, s_dir.y);
	vec3 sky_refl = mix(horizon_color * 0.82, horizon_color * 1.10, fresnel);
	water_col = mix(water_col, sky_refl, fresnel * (0.56 + 0.22 * golden_warm));

	// Broad Dual-Lobe Golden GGX Sun-Path Specular Reflection
	vec3 refl_sun = reflect(-s_dir, wave_n);
	float spec_align = max(dot(refl_sun, view_dir), 0.0);
	vec3 half_v = normalize(s_dir + view_dir);
	float half_align = max(dot(wave_n, half_v), 0.0);

	float core_glint = pow(spec_align, 220.0) * 4.8;
	float road_lobe = pow(spec_align, 14.0) * 1.05 + pow(half_align, 22.0) * 0.65;
	float glint_atten = (0.38 + 0.62 * normal_fade) * sun_up;

	vec3 core_col = mix(sun_color, vec3(1.0, 0.95, 0.82), 0.45);
	vec3 road_col = mix(sun_color, vec3(1.0, 0.72, 0.32), 0.52 + 0.42 * golden_warm);
	vec3 sun_path = (core_col * core_glint + road_col * road_lobe) * glint_atten;

	// Seamless Horizon Sky Blend converging 1:1 to mediterranean_sky.gdshader horizon_color
	float horizon_blend = smoothstep(14000.0, 74000.0, cam_dist);
	vec3 final_col = mix(water_col, vec3(0.0), horizon_blend);
	vec3 final_emis = sun_path * (1.0 - horizon_blend * 0.62) + horizon_color * horizon_blend;
	final_emis += sky_refl * fresnel * golden_warm * 0.28 * (1.0 - horizon_blend);

	ALBEDO = final_col;
	EMISSION = final_emis;
	float rough_near = mix(0.04, 0.20, clamp(foam + whitecap + (1.0 - normal_fade) * 0.14, 0.0, 1.0));
	ROUGHNESS = mix(rough_near, 0.95, horizon_blend);
	METALLIC = 0.06 * (1.0 - horizon_blend);
	SPECULAR = mix(0.92, 0.05, horizon_blend);
}
