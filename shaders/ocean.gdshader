shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform sampler2D splat_tex : filter_linear_mipmap, repeat_disable;
uniform float world_size = 32000.0;
uniform vec3 sun_dir = vec3(-0.4, 0.5, -0.6);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform float wind_speed = 1.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float wave_height(vec2 p, float t) {
	float h = 0.0;
	h += noise2(p * 0.032 + vec2(t * 0.42, t * 0.28)) * 0.50;
	h += noise2(p * 0.085 + vec2(-t * 0.55, t * 0.35)) * 0.28;
	h += noise2(p * 0.240 + vec2(t * 0.72, -t * 0.61)) * 0.14;
	h += noise2(p * 0.750 + vec2(-t * 1.15, -t * 0.90)) * 0.08;
	return h;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wind_speed;
	vec2 p = v_world_pos.xz;
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);

	// Distance-attenuated wave normal to keep distant ocean shimmer-free
	float normal_fade = 1.0 - smoothstep(2500.0, 18000.0, cam_dist);
	float eps = mix(0.6, 4.0, smoothstep(400.0, 8000.0, cam_dist));
	float h0 = wave_height(p, t);
	float hx = wave_height(p + vec2(eps, 0.0), t);
	float hz = wave_height(p + vec2(0.0, eps), t);
	vec3 wave_n = normalize(vec3((h0 - hx) * 1.8 * normal_fade, 1.0, (h0 - hz) * 1.8 * normal_fade));

	// Transform world-space wave normal into view space cleanly
	NORMAL = normalize((VIEW_MATRIX * vec4(wave_n, 0.0)).xyz);

	// Terrain depth lookup inside [-16km, +16km]
	vec2 terrain_uv = (p / world_size) + 0.5;
	float in_bounds = step(0.002, terrain_uv.x) * step(terrain_uv.x, 0.998)
		* step(0.002, terrain_uv.y) * step(terrain_uv.y, 0.998);
	float water_depth = mix(1.0, texture(splat_tex, clamp(terrain_uv, 0.0, 1.0)).a, in_bounds);

	// Mediterranean shallow turquoise -> deep cobalt navy
	vec3 shallow_col = vec3(0.04, 0.34, 0.38);
	vec3 mid_col = vec3(0.015, 0.14, 0.24);
	vec3 deep_col = vec3(0.008, 0.045, 0.11);
	vec3 water_col = mix(shallow_col, mid_col, smoothstep(0.0, 0.28, water_depth));
	water_col = mix(water_col, deep_col, smoothstep(0.22, 0.85, water_depth));

	// Animated shoreline surf foam where depth is very shallow
	float shore_band = (1.0 - smoothstep(0.01, 0.13, water_depth)) * in_bounds;
	float surf_wave = sin(water_depth * 85.0 - t * 2.6 + noise2(p * 0.06) * 4.5);
	float foam = shore_band * smoothstep(0.2, 0.85, surf_wave) * 0.65;
	// Subtle whitecaps in wind offshore
	float whitecap = smoothstep(0.77, 0.92, h0) * 0.22 * normal_fade;
	water_col = mix(water_col, vec3(0.84, 0.90, 0.94), clamp(foam + whitecap, 0.0, 0.85));

	// Fresnel reflection brightness boost
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fresnel = pow(1.0 - clamp(dot(wave_n, view_dir), 0.0, 1.0), 4.0);
	float sun_up = clamp(sun_dir.y * 2.2 + 0.15, 0.02, 1.0);
	vec3 sky_refl = mix(vec3(0.04, 0.08, 0.16), vec3(0.32, 0.56, 0.82), sun_up) * sun_color;
	water_col = mix(water_col, sky_refl, fresnel * 0.55);

	ALBEDO = water_col;
	ROUGHNESS = mix(0.06, 0.22, clamp(foam + whitecap + (1.0 - normal_fade) * 0.18, 0.0, 1.0));
	METALLIC = 0.08;
	SPECULAR = 0.85;
}
