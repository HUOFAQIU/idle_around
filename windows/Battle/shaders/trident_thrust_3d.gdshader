shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

varying vec4 v_col;
varying vec4 v_custom;

void vertex() {
	v_col = COLOR;
	v_custom = INSTANCE_CUSTOM;
}

float prong_beam(vec2 uv, float cx, float max_len, float half_w, float head_y, float tail_y) {
	float tip = head_y * max_len;
	float start_y = tail_y * max_len;
	if (uv.y > tip + 0.06 || uv.y < start_y - 0.08) {
		return 0.0;
	}
	float dist_from_tip = max(tip - uv.y, 0.0);
	float len_norm = clamp((uv.y - start_y) / max(tip - start_y, 0.001), 0.0, 1.0);
	float dx = abs(uv.x - cx);

	// Sharp barbed spearhead flare right behind the tip
	float head_zone = smoothstep(0.0, 0.07, dist_from_tip) * (1.0 - smoothstep(0.07, 0.22, dist_from_tip));
	float taper_tip = smoothstep(0.0, 0.09, tip - uv.y);
	float width_here = half_w * mix(0.28, 1.0, len_norm) * taper_tip + half_w * 1.15 * head_zone;
	float blade = 1.0 - smoothstep(width_here * 0.22, max(width_here, 0.002), dx);

	float head_mask = 1.0 - smoothstep(tip - 0.02, tip + 0.015, uv.y);
	float tail_mask = smoothstep(start_y - 0.02, start_y + 0.16, uv.y);
	return blade * head_mask * tail_mask;
}

void fragment() {
	float u = clamp(v_custom.r, 0.0, 1.0);
	float aspect = max(v_custom.g, 1.0);

	// Fast forward pierce (0..0.34), sharp fade-out chase (0.34..1.0)
	float stab = clamp(u / 0.34, 0.0, 1.0);
	float head_y = mix(0.12, 1.0, pow(stab, 0.52));
	float tail_y = pow(clamp((u - 0.16) / 0.84, 0.0, 1.0), 1.35);
	float fade = 1.0 - smoothstep(0.55, 1.0, u);
	float width_shrink = mix(1.0, 0.42, smoothstep(0.32, 1.0, u));

	vec2 uv = UV;
	float p_center = prong_beam(uv, 0.50, 1.00, 0.068 * width_shrink, head_y, tail_y);
	float p_left   = prong_beam(uv, 0.23, 0.84, 0.048 * width_shrink, head_y, tail_y);
	float p_right  = prong_beam(uv, 0.77, 0.84, 0.048 * width_shrink, head_y, tail_y);

	float prongs = max(p_center, max(p_left, p_right));
	float core = pow(prongs, 2.4);

	// Compressed V-chevron frost shockwave breaking off the thrust shaft
	float cx = abs(uv.x - 0.50);
	float ring_y = head_y * 0.62 - cx * 0.32;
	float ring_band = exp(-abs(uv.y - ring_y) * (22.0 + aspect * 2.0))
		* smoothstep(0.46, 0.06, cx)
		* smoothstep(0.0, 0.18, u)
		* (1.0 - smoothstep(0.38, 0.82, u));

	float streak = 0.88 + 0.12 * sin(uv.y * 28.0 - u * 24.0);
	float alpha = clamp((prongs * 0.92 + ring_band * 0.55) * fade * streak, 0.0, 1.0);
	if (alpha < 0.02) {
		discard;
	}

	vec3 ice_col = v_col.rgb;
	vec3 hot_col = vec3(0.92, 0.99, 1.0) * 2.4;
	ALBEDO = mix(ice_col * 1.65, hot_col, clamp(core * 0.85 + ring_band * 0.45, 0.0, 1.0));
	ALPHA = alpha;
}
