shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

varying vec4 v_data;
varying vec4 v_color;

void vertex() {
	v_data = INSTANCE_CUSTOM;
	v_color = COLOR;
	VERTEX.y += v_data.z * smoothstep(0.0, 0.34, v_data.x);
}

float hash(float n) {
	return fract(sin(n * 71.723 + 14.65) * 4375.33);
}

void fragment() {
	float t = v_data.x;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float wave = 0.16 + 0.76 * (1.0 - pow(1.0 - t, 2.65));
	float offset = r - wave;
	if (r > 1.0 || r < 0.10 || offset > 0.22) {
		discard;
	}
	float a = atan(p.y, p.x) / TAU + 0.5;
	vec3 sand = v_color.rgb;
	vec3 color = sand;
	vec3 sun = sand + vec3(0.36, 0.48, 0.33);
	float alpha = 0.0;

	// 裂痕跟随冲击前沿展开，按不同长度收尖。
	float crack = a * 11.0 + v_data.w;
	float seed = hash(floor(crack));
	float reach = min(wave, 0.29 + 0.47 * seed);
	float zig = abs(fract(r * (4.0 + seed * 2.0) + seed) - 0.5);
	float line = fract(crack) - 0.28 - 0.36 * seed + (zig - 0.25) * 0.39;
	if (r > 0.12 + seed * 0.11 && r < reach && abs(line) < 0.048 * (1.0 - r / reach)) {
		alpha = 0.81 * (1.0 - smoothstep(0.28, 0.72, t));
	}
	if (offset < -0.34 && alpha == 0.0) {
		discard;
	}

	// 断开的土脊只在受光面保留一块浅色。
	float sector = a * 19.0 + v_data.w;
	float x = fract(sector) - 0.5;
	float h = hash(floor(sector));
	float g = hash(floor(sector) + 76.0);
	float y = offset + (h - 0.5) * 0.062 + x * (g - 0.5) * 0.098 - x * x * 0.035;
	float ridge = max(0.0, 0.62 - abs(x + 0.11) * 1.35) * (0.033 + 0.10 * g);
	float spur = a * 43.0 + 2.4;
	float height = hash(floor(spur));
	float fan = max(0.0, 1.0 - abs(fract(spur) - 0.36 + 0.7 * y) * 2.1);
	ridge = (ridge + fan * fan * (0.012 + height * height * 0.082)) * (1.0 - t);
	float back = ridge * (0.38 + 0.46 * h);
	if (y < ridge && y > -back && ridge > 0.006 && h > 0.06) {
		alpha = 0.96;
		if (y > ridge * 0.4 - 0.008) { color = sun; }
		if (fract(spur) > 0.45 && y > 0.026 && fan > 0.32) { color = sand; }
	}

	// 前沿飞石和内侧的断续残痕，中间留出角色轮廓。
	float stone = a * 33.0 + v_data.w;
	float size = hash(floor(stone));
	float side = fract(stone) - 0.5;
	float dist = offset - 0.066 - size * 0.094;
	if (abs(side - dist * 1.8) * 0.25 + abs(dist) * 0.92 < 0.05 * size && size > 0.42) {
		alpha = 0.93;
		color = dist > 0.008 ? sun : sand;
	}
	if (abs(y + 0.054 + g * 0.015 + x * 0.027) < 0.009 * (0.85 - x) && x < 0.22 && h > 0.29) {
		alpha = 0.74;
		color = sand;
	}
	float chip = a * 52.0 + v_data.w * 2.0;
	float b = hash(floor(chip) + 39.0);
	float dy = offset + 0.094 + hash(floor(chip) + 159.0) * 0.142;
	float dx = fract(chip) - 0.5 + dy * (b - 0.5) * 3.3;
	if (abs(dx) * 0.32 + abs(dy) * (0.66 + b) < (0.014 + b * 0.064) * (1.0 - t)) {
		color = dy > 0.024 ? sun : sand;
		alpha = 0.88;
	}
	if (alpha == 0.0) {
		discard;
	}
	ALBEDO = color;
	ALPHA = alpha * v_color.a * (1.0 - smoothstep(0.23 + h * 0.34, 0.90, t));
}
