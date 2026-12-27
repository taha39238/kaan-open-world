shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D puff_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;
uniform vec3 sun_dir = vec3(0.4, 0.5, 0.6);
uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.96, 0.90);
uniform vec3 cloud_shadow_color : source_color = vec3(0.36, 0.46, 0.62);
uniform vec3 horizon_color : source_color = vec3(0.48, 0.66, 0.84);

varying vec3 v_world_pos;
varying vec3 v_view_pos;
varying vec4 v_inst_color;
varying vec4 v_inst_custom;

void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 cam_fwd = normalize(INV_VIEW_MATRIX[2].xyz);
	mat4 bb_model = mat4(
		vec4(cam_right * sx, 0.0),
		vec4(cam_up * sy, 0.0),
		vec4(cam_fwd, 0.0),
		MODEL_MATRIX[3]
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb_model;
	v_world_pos = (bb_model * vec4(VERTEX, 1.0)).xyz;
	v_view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_inst_color = COLOR;
	v_inst_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 0.98) {
		discard;
	}

	// Sample selected 2x2 atlas quadrant with subtle per-puff rotation and horizontal mirror
	float q_idx = floor(clamp(v_inst_custom.x, 0.0, 3.0) + 0.5);
	vec2 q_base = vec2(mod(q_idx, 2.0), floor(q_idx * 0.5)) * 0.5;
	float mir = v_inst_custom.y < 0.0 ? -1.0 : 1.0;
	float ang = v_inst_custom.y;
	float ca = cos(ang);
	float sa = sin(ang);
	vec2 pm = vec2(p.x * mir, p.y);
	vec2 p_rot = vec2(pm.x * ca - pm.y * sa, pm.x * sa + pm.y * ca);
	vec2 atlas_uv = q_base + vec2(0.25) + p_rot * 0.235;

	vec4 puff = texture(puff_atlas, atlas_uv);
	float billow_dens = puff.r * smoothstep(0.02, 0.85, puff.a);
	float norm_x = (puff.g - 0.5) * 2.0 * mir;
	float dome_shade = puff.b;
	float rim_wisp = clamp((1.0 - puff.a) * smoothstep(0.04, 0.45, puff.r) * 2.2, 0.0, 1.0);

	// Soft radial edge kill + sheared flat condensation base for lower bank puffs (zero quad edges)
	float edge_kill = 1.0 - smoothstep(0.64, 0.95, r);
	float is_base = 1.0 - smoothstep(0.25, 0.50, v_inst_custom.z);
	float flat_bottom = mix(1.0, smoothstep(-0.70, -0.14, -p.y + (puff.r - 0.5) * 0.20), is_base);
	float density = smoothstep(0.05, 0.76, billow_dens * edge_kill * flat_bottom);
	if (density <= 0.004) {
		discard;
	}

	// True soft-particle terrain depth fade so clouds wrap smoothly around Tahtali peaks
	float raw_d = texture(depth_tex, SCREEN_UV).x;
	float soft_depth = 1.0;
	if (raw_d > 0.00001) {
		vec4 scene_ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
		vec4 scene_view = INV_PROJECTION_MATRIX * scene_ndc;
		scene_view.xyz /= scene_view.w;
		float scene_dist = -scene_view.z;
		float frag_dist = -v_view_pos.z;
		soft_depth = smoothstep(0.0, 95.0, scene_dist - frag_dist);
	}
	if (soft_depth <= 0.004) {
		discard;
	}

	// Baked directional puff dome lighting: underside shadows vs sunlit cauliflower tops
	vec3 local_n = normalize(vec3(
		p.x * 0.74 + norm_x * 0.62,
		-p.y * 0.80 + 0.24 + (dome_shade - 0.5) * 0.62,
		sqrt(max(0.08, 1.0 - min(0.92, r * r)))
	));
	vec3 sun_v = normalize((VIEW_MATRIX * vec4(normalize(sun_dir), 0.0)).xyz);
	float ndl = clamp(dot(local_n, sun_v) * 0.5 + 0.5, 0.0, 1.0);
	float vert_lit = clamp(dome_shade * 0.50 + (-p.y * 0.5 + 0.5) * 0.28 + v_inst_custom.z * 0.44, 0.0, 1.0);
	float lit_t = smoothstep(0.14, 0.88, ndl * 0.40 + vert_lit * 0.60);

	vec3 col = mix(cloud_shadow_color, cloud_lit_color, lit_t) * v_inst_color.rgb;

	// Henyey-Greenstein silver-lining sun scatter + wispy rim
	vec3 view_dir = normalize(v_world_pos - CAMERA_POSITION_WORLD);
	float cos_th = dot(view_dir, normalize(sun_dir));
	float g = 0.65;
	float hg = (1.0 - g * g) / pow(max(0.04, 1.0 + g * g - 2.0 * g * cos_th), 1.5);
	float rim_thin = clamp((1.0 - density) * smoothstep(0.02, 0.38, density) + rim_wisp * 0.32, 0.0, 1.25);
	col += cloud_lit_color * clamp(hg * 0.14, 0.0, 1.35) * (0.42 + 1.12 * rim_thin);

	// Smooth camera proximity fade + aerial perspective
	float cam_dist = length(v_world_pos - CAMERA_POSITION_WORLD);
	float near_fade = smoothstep(45.0, 210.0, cam_dist);
	float far_fade = 1.0 - smoothstep(22000.0, 44000.0, cam_dist);
	float aerial_t = smoothstep(10000.0, 38000.0, cam_dist);
	col = mix(col, horizon_color, aerial_t * 0.76);

	ALBEDO = col;
	ALPHA = clamp(density * v_inst_color.a * v_inst_custom.w * soft_depth * near_fade * far_fade, 0.0, 0.90);
}
