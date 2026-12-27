shader_type sky;

uniform vec3 sun_dir = vec3(0.4, 0.5, 0.6);
uniform vec3 moon_dir = vec3(0.45, 0.42, -0.78);
uniform vec3 zenith_color : source_color = vec3(0.09, 0.27, 0.72);
uniform vec3 mid_sky_color : source_color = vec3(0.26, 0.51, 0.84);
uniform vec3 horizon_color : source_color = vec3(0.48, 0.66, 0.84);
uniform vec3 sun_glow_color : source_color = vec3(1.0, 0.86, 0.64);
uniform float twilight_factor : hint_range(0.0, 1.0) = 0.0;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float mie_strength = 0.72;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float star_layer(vec2 uv, float scale, float density_thresh) {
	vec2 gv = uv * scale;
	vec2 id = floor(gv);
	vec2 f = fract(gv) - 0.5;
	float h = hash21(id);
	if (h < density_thresh) {
		return 0.0;
	}
	vec2 off = vec2(hash21(id + 13.7), hash21(id + 47.3)) - 0.5;
	float d = length(f - off * 0.65);
	float size = mix(0.035, 0.095, (h - density_thresh) / max(0.001, 1.0 - density_thresh));
	float core = smoothstep(size, 0.0, d);
	float twinkle = 0.76 + 0.24 * sin(TIME * (1.8 + h * 3.2) + h * 53.0);
	return core * core * twinkle;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	// Smooth vertical atmospheric Rayleigh gradient (zero black upper sky)
	float t_mid = smoothstep(0.0, 0.22, up);
	float t_zen = smoothstep(0.14, 0.82, up);
	vec3 sky_col = mix(horizon_color, mid_sky_color, t_mid);
	sky_col = mix(sky_col, zenith_color, t_zen);

	// Solar Mie scattering + golden-rose dawn/sunset horizon belt
	vec3 s_dir = normalize(sun_dir);
	float cos_sun = clamp(dot(dir, s_dir), -1.0, 1.0);
	float sun_vis = smoothstep(-0.08, 0.05, s_dir.y);
	float sun_azim = pow(max(0.0, cos_sun * 0.5 + 0.5), 2.5);

	float belt = exp(-up * 6.0) * (0.38 + 0.62 * sun_azim) * twilight_factor;
	sky_col = mix(sky_col, sun_glow_color * 1.10, clamp(belt * 0.68, 0.0, 0.82));

	float g_mie = 0.89;
	float hg = (1.0 - g_mie * g_mie) / pow(max(0.025, 1.0 + g_mie * g_mie - 2.0 * g_mie * cos_sun), 1.5);
	float broad_halo = pow(max(0.0, cos_sun), 8.0) * 0.26 + pow(max(0.0, cos_sun), 48.0) * 0.55;
	sky_col += sun_glow_color * (broad_halo + clamp(hg * 0.026, 0.0, 1.65)) * mie_strength * sun_vis * (1.0 - night_factor);

	// Crisp HDR Solar Disk (angular scale ~2.3x)
	float sun_ang = acos(cos_sun);
	float sun_disk = 1.0 - smoothstep(0.016, 0.025, sun_ang);
	sky_col += sun_glow_color * sun_disk * 14.0 * sun_vis * (1.0 - night_factor);

	// Night Starfield + Glowing Moon Disk & Halo
	if (night_factor > 0.01) {
		vec3 ad = abs(dir);
		vec2 s_uv = (ad.y > ad.x && ad.y > ad.z)
			? dir.xz / max(0.001, ad.y)
			: ((ad.x > ad.z) ? dir.zy / max(0.001, ad.x) : dir.xy / max(0.001, ad.z));

		float s1 = star_layer(s_uv, 130.0, 0.965);
		float s2 = star_layer(s_uv + vec2(3.7, 9.1), 215.0, 0.978) * 0.65;
		float stars_mask = night_factor * smoothstep(0.03, 0.24, up);
		sky_col += vec3(0.86, 0.92, 1.0) * (s1 + s2) * 1.45 * stars_mask;

		vec3 m_dir = normalize(moon_dir);
		float cos_moon = clamp(dot(dir, m_dir), -1.0, 1.0);
		float moon_ang = acos(cos_moon);
		float moon_disk = 1.0 - smoothstep(0.016, 0.021, moon_ang);
		float moon_halo = pow(max(0.0, cos_moon), 14.0) * 0.18 + pow(max(0.0, cos_moon), 110.0) * 0.58;
		float moon_vis = smoothstep(-0.02, 0.06, m_dir.y) * night_factor;
		sky_col += vec3(0.78, 0.86, 1.0) * (moon_disk * 4.2 + moon_halo) * moon_vis;
	}

	// Below-horizon hemisphere (for sky reflection cubemap) seamlessly matches horizon_color at y=0
	if (dir.y < 0.0) {
		vec3 lower_col = mix(horizon_color, horizon_color * 0.42, smoothstep(0.0, -0.35, dir.y));
		sky_col = lower_col;
	}

	COLOR = sky_col;
}
