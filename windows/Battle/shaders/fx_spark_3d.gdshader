shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled;

// Smooth 2D billboard soft-glow / 4-point star spark (non-pixel source)

uniform float u_star_sharp = 0.45;
uniform float u_softness = 1.0;

varying vec4 v_col;

void vertex() {
	v_col = COLOR;
	vec3 world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 cam_fwd = INV_VIEW_MATRIX[2].xyz;
	vec3 pos = world_pos
		+ cam_right * (VERTEX.x * sc)
		+ cam_up * (VERTEX.y * sc)
		+ cam_fwd * 0.14;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}

	float soft_k = clamp(u_softness, 0.35, 2.5);
	float orb = exp(-r * r * (4.2 / soft_k)) * (1.0 - smoothstep(0.75, 1.0, r));

	float ax = abs(p.x);
	float ay = abs(p.y);
	float ray_h = exp(-ay * (9.0 / soft_k)) * (1.0 - smoothstep(0.0, 0.98, ax));
	float ray_v = exp(-ax * (9.0 / soft_k)) * (1.0 - smoothstep(0.0, 0.98, ay));
	float star = clamp(max(ray_h, ray_v) + orb * 0.65, 0.0, 1.0);

	float shape = mix(orb, star, clamp(u_star_sharp, 0.0, 1.0));
	float alpha = shape * clamp(v_col.a, 0.0, 1.0);
	if (alpha < 0.015) {
		discard;
	}

	float peak = max(max(v_col.r, max(v_col.g, v_col.b)), 1.0);
	vec3 base_col = clamp(v_col.rgb / peak, vec3(0.0), vec3(1.0));
	vec3 core_col = mix(base_col, vec3(1.0, 0.99, 0.94), 0.85);
	float core_mask = smoothstep(0.42, 0.88, shape);

	ALBEDO = mix(base_col, core_col, core_mask);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
