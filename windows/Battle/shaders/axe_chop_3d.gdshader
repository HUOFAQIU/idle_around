shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled;

// INSTANCE_CUSTOM = vec4(life_u, dir, tilt, scale)

varying float v_life;
varying float v_dir;
varying float v_tilt;
varying vec4 v_col;

void vertex() {
	v_life = INSTANCE_CUSTOM.x;
	v_dir = INSTANCE_CUSTOM.y;
	v_tilt = INSTANCE_CUSTOM.z;
	v_col = COLOR;
	float sc = max(INSTANCE_CUSTOM.w, 0.25);

	vec3 world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 cam_fwd = INV_VIEW_MATRIX[2].xyz;

	vec3 pos = world_pos
		+ cam_right * (VERTEX.x * sc)
		+ cam_up * (VERTEX.y * sc)
		+ cam_fwd * 0.30;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.x *= (v_dir < 0.0) ? -1.0 : 1.0;

	float ang = -0.58 + v_tilt;
	float ca = cos(ang);
	float sa = sin(ang);
	vec2 q = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca);

	float head = smoothstep(0.0, 0.22, v_life);
	float tail = smoothstep(0.24, 0.90, v_life);
	float x = q.x / 0.88;
	float along = x * 0.5 + 0.5;
	if (along < tail || along > head) {
		discard;
	}

	float y = q.y - 0.26 * (1.0 - x * x) + 0.10;
	float taper = min(1.0, min((head - along) * 4.2, (along - tail) * 3.0));
	float width = 0.165 * taper * (0.72 + 0.45 * along) * (1.0 - smoothstep(0.68, 0.98, v_life));
	float d_main = width - abs(y);

	float y2 = y - 0.13;
	float width2 = 0.026 * taper * (1.0 - smoothstep(0.55, 0.92, v_life));
	float d_outer = width2 - abs(y2);

	if (d_main <= 0.0 && d_outer <= 0.0) {
		discard;
	}

	vec3 tint = v_col.rgb;
	vec3 glint = mix(tint, vec3(1.52, 1.32, 0.88), 0.76);
	bool is_glint = d_outer > 0.0 || (d_main > 0.0 && y > width * 0.18);
	ALBEDO = is_glint ? glint : tint;
	ALPHA = v_col.a;
}
