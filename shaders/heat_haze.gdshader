shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float heat_strength = 0.012;

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float r = length(centered) * 2.0;
	float mask = smoothstep(1.0, 0.15, r);

	float t = TIME * 24.0;
	float wave_x = sin(UV.y * 28.0 - t) * cos(UV.x * 19.0 + t * 0.7);
	float wave_y = cos(UV.y * 34.0 - t * 1.15) * sin(UV.x * 23.0 - t * 0.5);
	vec2 offset = vec2(wave_x, wave_y) * heat_strength * mask;

	vec3 refracted = texture(screen_tex, clamp(SCREEN_UV + offset, vec2(0.002), vec2(0.998))).rgb;
	ALBEDO = refracted;
	ALPHA = mask * 0.72;
}
