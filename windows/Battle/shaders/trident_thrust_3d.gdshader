shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

varying vec4 v_col;
varying float v_life;
varying float v_aspect;
varying float v_melt;

void vertex() {
	v_col = COLOR;
	v_life = INSTANCE_CUSTOM.x;
	v_aspect = INSTANCE_CUSTOM.y;
	v_melt = 0.0;
	if (UV2.x > 0.0) {
		// 冰锥沿刃身退去的方向依次升起，保留真实高度和尖端倾角。
		float start = 0.095 + 0.25 * UV.y;
		float end = 0.58 + 0.27 * UV.y + UV2.x;
		v_melt = smoothstep(end - 0.35, end, v_life);
		float scale = UV2.x * smoothstep(start, start + 0.105, v_life) * (1.0 - v_melt);
		vec3 axis_size = vec3(length(MODEL_MATRIX[0].xyz), 1.0, length(MODEL_MATRIX[2].xyz));
		VERTEX = vec3(UV.x - 0.5, -0.39, UV.y - 0.5) + VERTEX * scale / axis_size;
	}
}

void fragment() {
	// 前 56% 完成原有突刺动作，剩余时间只保留冰锥。
	float t = min(v_life / 0.56, 1.0);
	float head = 1.0 - pow(1.0 - min(t / 0.30, 1.0), 2.0);
	float tail = smoothstep(0.16, 0.83, t);
	float fracture = smoothstep(0.36, 0.96, t);
	vec3 ice = v_col.rgb;
	vec3 glint = vec3(0.85, 1.21, 1.37);
	vec3 color = vec3(0.0);
	float alpha = 0.0;

	// 中锋先出，侧刃稍短。用横向宽度作单位，限制长距离穿刺的晶尖长度。
	if (UV2.x > 0.0) {
		color = mix(ice, glint, UV2.y);
		alpha = 1.0 - v_melt;
	} else for (int lane = -1; lane <= 1; lane++) {
		float side = float(lane);
		float size = 1.0 - 0.25 * abs(side);
		float tip = head * (1.0 - 0.15 * abs(side));
		float behind = (tip - UV.y) * min(v_aspect, 5.5);
		float x = UV.x - 0.5 - side * (0.24 + 0.05 * UV.y);
		float shaft = 0.021 + 0.036 * UV.y;
		float width = min(behind * 0.47, max(shaft, 0.27 - behind * 0.33));
		width *= size * (1.0 - fracture) * smoothstep(tail, tail + 0.09, UV.y);
		if (abs(x) < width) {
			alpha = 1.0;
			bool facet = x < -width * 0.49 || (behind < 0.39 + x * 1.55 && abs(x) < 0.012);
			color = facet ? glint : ice;
		}
	}
	if (alpha == 0.0) {
		discard;
	}
	ALBEDO = color;
	ALPHA = alpha * v_col.a;
}
