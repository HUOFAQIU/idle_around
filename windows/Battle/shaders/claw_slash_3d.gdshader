shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled;

// INSTANCE_CUSTOM = vec4(life_u, dir, tilt, scale)

uniform float u_width_scale = 1.0;
uniform float u_glow = 1.0;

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
		+ cam_fwd * 0.28;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.x *= (v_dir < 0.0) ? -1.0 : 1.0;

	float ang = -0.74 + v_tilt;
	float ca = cos(ang);
	float sa = sin(ang);
	vec2 q = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca);

	// 三爪错开出锋，定形后从根部依次收走。
	float edge = -1.0;
	float face = 0.0;
	for (int i = -1; i <= 1; i++) {
		float lane = float(i);
		float center = 1.0 - abs(lane);
		float time = v_life - 0.055 * (lane + 1.0);
		float head = smoothstep(0.0, 0.21, time);
		float tail = smoothstep(0.33, 0.89, time);
		float x = q.x / (0.72 + center * 0.23) + 0.07 * lane;
		float along = x * 0.5 + 0.5;
		if (along < tail || along > head) {
			continue;
		}
		float y = q.y - lane * (0.275 + 0.04 * x) - 0.18 * (1.0 - x * x) + 0.09;
		float taper = min(1.0, min((head - along) * 4.0, (along - tail) * 3.2));
		float width = (0.055 + center * 0.036) * u_width_scale * taper;
		width *= 0.78 + 0.35 * along;
		if (y > 0.0 && along < 0.42) {
			width *= smoothstep(0.0, 0.42, along);
		}
		width *= 1.0 - smoothstep(0.63, 0.96, v_life);
		float d = width - abs(y);
		if (d > edge) {
			edge = d;
			face = y / max(width, 0.001);
		}
	}
	if (edge <= 0.0) {
		discard;
	}
	vec3 tint = v_col.rgb;
	vec3 glint = mix(tint, vec3(1.35, 1.12, 0.76), clamp(u_glow * 0.85, 0.0, 1.0));
	ALBEDO = face < -0.15 ? glint : tint;
	ALPHA = v_col.a;
}
