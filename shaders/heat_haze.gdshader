shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float heat_strength = 0.014;

void fragment() {
	float u_edge = abs(UV.x * 2.0 - 1.0);
	float edge_fade = smoothstep(1.0, 0.16, u_edge) * smoothstep(0.0, 0.18, UV.y) * smoothstep(1.0, 0.22, UV.y);
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float view_fade = smoothstep(0.10, 0.55, ndv);
	float mask = edge_fade * view_fade;

	vec2 n1 = texture(noise_tex, vec2(UV.x * 1.8, UV.y * 2.2 - TIME * 6.5)).rg - vec2(0.5);
	vec2 n2 = texture(noise_tex, vec2(UV.x * 3.4 + 0.31, UV.y * 4.0 - TIME * 11.0)).rg - vec2(0.5);
	vec2 offset = (n1 + n2 * 0.55) * heat_strength * mask;

	vec3 refracted = texture(screen_tex, clamp(SCREEN_UV + offset, vec2(0.002), vec2(0.998))).rgb;
	ALBEDO = refracted;
	ALPHA = clamp(mask * 0.78, 0.0, 0.85);
}
