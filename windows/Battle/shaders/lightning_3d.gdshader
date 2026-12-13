shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

varying vec4 v_col;
varying float v_life;
varying float v_seed;
varying float v_length;
varying float v_span;

void vertex() {
	v_col = COLOR;
	v_life = INSTANCE_CUSTOM.x;
	v_seed = INSTANCE_CUSTOM.y * 43.0 + INSTANCE_CUSTOM.z * 17.0;
	// 在观察空间展开窄带，避免俯视时电弧沿镜头方向变细。
	vec3 delta = -MODELVIEW_MATRIX[2].xyz;
	v_length = max(length(delta.xy), 0.001);
	vec2 dir = delta.xy / v_length;
	v_span = clamp(v_length * 0.24, 0.44, 1.48);
	vec3 pos = MODELVIEW_MATRIX[3].xyz + delta * VERTEX.x;
	pos.xy += vec2(-dir.y, dir.x) * VERTEX.y * (2.0 * v_span);
	POSITION = PROJECTION_MATRIX * vec4(pos, 1.0);
}

float bend(float index, float steps, float seed) {
	if (index <= 0.0 || index >= steps) {
		return 0.0;
	}
	float strength = fract(sin(index * 37.9 + seed) * 1371.63);
	float envelope = 0.44 + 0.56 * sin(PI * index / steps);
	return ((strength - 0.5) * 0.49 + (mod(index, 2.0) - 0.5) * 0.16) * envelope;
}

void fragment() {
	float t = v_life;
	float seed = v_seed;
	float steps = clamp(floor(v_length * 2.1), 5.0, 22.0);
	float x = UV.x * steps;
	float y = 1.0 - UV.y * 2.0;
	float i = floor(x);
	float a = bend(i, steps, seed);
	float b = bend(i + 1.0, steps, seed);
	float corner = 0.19 + 0.62 * fract(sin(seed + i) * 731.7);
	float kink = smoothstep(0.11, 0.55, abs(a - b));
	float u_main = fract(x);
	float elbow = clamp((u_main - corner) * 5.6 + 0.5, 0.0, 1.0);
	float ramp = mix(u_main, elbow, 0.56 * kink);
	float d = abs(y - mix(a, b, ramp)) * v_span;
	float slope = (b - a) * v_span * steps / v_length;
	d *= inversesqrt(1.0 + min(1.5, slope * slope));

	// 主干保持连通，分叉随电流减弱先行收回。
	float pulse = 1.0 - smoothstep(0.16, 1.0, t);
	float width = mix(0.034, 0.049, 1.0 - UV.x) * (0.48 + 0.52 * pulse);
	width *= 0.90 + 0.34 * abs(u_main - corner);
	float edge = d / width;
	for (int k = 0; k < 2; k++) {
		float root = floor(steps * (0.24 + 0.37 * float(k)));
		float u = (x - root) / 2.25;
		if (u > 0.0 && u < pulse) {
			float start = bend(root, steps, seed);
			float branch = start + sign(start) * (0.53 * u + 0.29 * abs(fract(u * 1.8) - 0.5) - 0.145);
			edge = min(edge, abs(y - branch) * v_span / (width * 0.69 * (1.0 - u)));
		}
	}
	if (edge >= 4.5) {
		discard;
	}
	// 白芯外只留很薄的蓝晕，普通透明混合避免多道电弧把重叠区域加白。
	float core = 1.0 - smoothstep(0.67, 1.12, edge);
	float glow = 0.36 * (1.0 - smoothstep(0.72, 4.5, edge));
	ALBEDO = mix(v_col.rgb, vec3(1.08, 1.25, 1.46), core);
	ALPHA = v_col.a * max(core, glow) * (1.0 - smoothstep(0.44, 1.0, t));
}
