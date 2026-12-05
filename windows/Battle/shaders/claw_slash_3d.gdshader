shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled;

// Smooth 2D billboard 3-claw slash VFX (non-pixel source, filtered by viewport post-process)
// INSTANCE_CUSTOM = vec4(life_u, dir, tilt, scale)

uniform float u_width_scale = 1.0;
uniform float u_softness = 1.0;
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

	float reveal = clamp(v_life / 0.22, 0.0, 1.0);
	reveal = 1.0 - (1.0 - reveal) * (1.0 - reveal);
	float tail_wipe = clamp((v_life - 0.34) / 0.66, 0.0, 1.0);
	float tail_ease = tail_wipe * tail_wipe;
	float fade = 1.0 - pow(clamp((v_life - 0.42) / 0.58, 0.0, 1.0), 1.5);

	float best_d = 99.0;
	float best_t = 0.0;
	float best_center = 0.0;

	for (int i = -1; i <= 1; i++) {
		float fi = float(i);
		float is_center = 1.0 - abs(fi);
		float half_len = mix(0.60, 0.84, is_center);
		float y_ofs = fi * 0.24;
		float nx = clamp(q.x / half_len, -1.0, 1.0);
		float arc = 0.14 * (1.0 - nx * nx);
		float cy = y_ofs + arc;

		float t = (q.x + half_len) / (2.0 * half_len);
		if (t < tail_ease - 0.12 || t > reveal + 0.08 || t > 1.08) {
			continue;
		}
		float tc = clamp(t, 0.0, 1.0);
		float profile = sin(tc * 3.14159265);
		float tip_bias = mix(0.82, 1.18, tc);
		float half_w = mix(0.044, 0.078, is_center) * max(u_width_scale, 0.25) * pow(max(profile, 0.0), 0.72) * tip_bias;
		float freeze_boost = (v_life >= 0.18 && v_life <= 0.44) ? 1.12 : 1.0;
		half_w *= freeze_boost;

		float d = abs(q.y - cy) - half_w;
		float head_d = (t - reveal) * half_len * 2.0;
		float tail_d = (tail_ease - t) * half_len * 1.4;
		d = max(d, max(head_d, tail_d));
		if (d < best_d) {
			best_d = d;
			best_t = tc;
			best_center = is_center;
		}
	}

	float aa = 0.022 * clamp(u_softness, 0.25, 2.5);
	float glow_w = 0.11 * clamp(u_softness, 0.25, 2.5);

	float core_mask = 1.0 - smoothstep(-0.015, aa * 0.75, best_d);
	float body_mask = 1.0 - smoothstep(0.0, aa * 1.8, best_d);
	float halo_mask = exp(-max(best_d, 0.0) / max(glow_w, 0.01)) * (1.0 - smoothstep(glow_w * 2.0, glow_w * 3.2, best_d));

	float alpha = max(body_mask, halo_mask * 0.58 * clamp(u_glow, 0.0, 2.0)) * fade;
	if (alpha < 0.015) {
		discard;
	}

	float peak = max(max(v_col.r, max(v_col.g, v_col.b)), 1.0);
	vec3 base_c = clamp(v_col.rgb / peak, vec3(0.05), vec3(1.0));
	vec3 hot_core = mix(base_c, vec3(1.0, 0.99, 0.95), 0.88);
	vec3 mid_col = mix(base_c, mix(base_c, vec3(1.0, 0.97, 0.90), 0.42), best_t * 0.65 + best_center * 0.35);
	vec3 halo_col = base_c * base_c * 0.92;

	vec3 col = mix(halo_col, mid_col, body_mask);
	col = mix(col, hot_core, core_mask * 0.92);

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
