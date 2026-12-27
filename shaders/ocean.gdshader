shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform sampler2D splat_tex : filter_linear_mipmap, repeat_disable;
uniform float world_size = 32000.0;
uniform vec3 sun_dir = vec3(-0.4, 0.5, -0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform float wind_speed = 1.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float wave_height(vec2 p, float t) {
	float h = 0.0;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	vec2 p1 = p * 0.032 + vec2(t * 0.42, t * 0.28);
	vec2 p2 = (rot * p) * 0.082 + vec2(-t * 0.55, t * 0.35);
	vec2 p3 = (rot * rot * p) * 0.215 + vec2(t * 0.72, -t * 0.61);
	vec2 p4 = p * 0.620 + vec2(-t * 1.05, -t * 0.85);
	h += noise2(p1) * 0.48;
	h += noise2(p2) * 0.28;
	h += noise2(p3) * 0.16;
	h += noise2(p4) * 0.08;
	return h;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wind_speed;
	vec2 p = v_world_pos.xz;
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);

	float normal_fade = 1.0 - smoothstep(2500.0, 19000.0, cam_dist);
	float eps = mix(0.55, 3.8, smoothstep(400.0, 8000.0, cam_dist));
	float h0 = wave_height(p, t);
	float hx = wave_height(p + vec2(eps, 0.0), t);
	float hz = wave_height(p + vec2(0.0, eps), t);
	vec3 wave_n = normalize(vec3((h0 - hx) * 1.85 * normal_fade, 1.0, (h0 - hz) * 1.85 * normal_fade));

	NORMAL = normalize((VIEW_MATRIX * vec4(wave_n, 0.0)).xyz);

	vec2 terrain_uv = (p / world_size) + 0.5;
	float in_bounds = step(0.002, terrain_uv.x) * step(terrain_uv.x, 0.998)
		* step(0.002, terrain_uv.y) * step(terrain_uv.y, 0.998);
	float water_depth = mix(1.0, texture(splat_tex, clamp(terrain_uv, 0.0, 1.0)).a, in_bounds);

	// Antalya Turquoise coastal shallows -> rich sapphire Mediterranean offshore
	vec3 shallow_col = vec3(0.03, 0.44, 0.50);
	vec3 mid_col = vec3(0.014, 0.17, 0.30);
	vec3 deep_col = vec3(0.01, 0.085, 0.22);
	vec3 water_col = mix(shallow_col, mid_col, smoothstep(0.0, 0.26, water_depth));
	water_col = mix(water_col, deep_col, smoothstep(0.20, 0.82, water_depth));

	// Smooth animated surf foam + wind whitecaps (softened shoreline edge, zero puddle cutouts)
	float shore_band = smoothstep(0.002, 0.035, water_depth) * (1.0 - smoothstep(0.035, 0.135, water_depth)) * in_bounds;
	float surf_wave = sin(water_depth * 64.0 - t * 2.3 + noise2(p * 0.055) * 4.2);
	float foam = shore_band * smoothstep(0.26, 0.86, surf_wave) * 0.48;
	float whitecap = smoothstep(0.78, 0.92, h0) * 0.20 * normal_fade;
	water_col = mix(water_col, vec3(0.86, 0.92, 0.96), clamp(foam + whitecap, 0.0, 0.82));

	// Fresnel sky reflection + Crisp sparkling sun specular path
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fresnel = pow(1.0 - clamp(dot(wave_n, view_dir), 0.0, 1.0), 4.0);
	float sun_up = clamp(sun_dir.y * 2.4 + 0.12, 0.02, 1.0);
	vec3 sky_refl = mix(vec3(0.04, 0.09, 0.18), vec3(0.32, 0.58, 0.88), sun_up) * sun_color;
	water_col = mix(water_col, sky_refl, fresnel * 0.52);

	vec3 refl_sun = reflect(-normalize(sun_dir), wave_n);
	float sun_glint = pow(max(dot(refl_sun, view_dir), 0.0), 180.0) * 2.4 * sun_up * (0.35 + 0.65 * normal_fade);

	ALBEDO = water_col;
	EMISSION = sun_color * sun_glint * 0.55;
	ROUGHNESS = mix(0.05, 0.20, clamp(foam + whitecap + (1.0 - normal_fade) * 0.16, 0.0, 1.0));
	METALLIC = 0.08;
	SPECULAR = 0.92;
}
