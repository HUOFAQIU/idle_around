shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled;

// INSTANCE_CUSTOM = vec4(rot_rad, life_u, poison, unused)

uniform float u_softness = 1.0;

varying vec4 v_col;
varying float v_rot;
varying float v_u;
varying float v_poison;

void vertex() {
	v_col = COLOR;
	v_rot = INSTANCE_CUSTOM.x;
	v_poison = INSTANCE_CUSTOM.z;
	v_u = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);

	vec3 world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 cam_fwd = INV_VIEW_MATRIX[2].xyz;
	vec3 pos = world_pos
		+ cam_right * (VERTEX.x * sc)
		+ cam_up * (VERTEX.y * sc)
		+ cam_fwd * 0.10;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}

vec4 dust(vec2 p) {
	float ca = cos(v_rot);
	float sa = sin(v_rot);
	vec2 q = vec2(p.x * ca - p.y * sa, p.x * sa + p.y * ca);

	float c0 = length(q - vec2(0.0, 0.04)) / 0.62;
	float c1 = length(q - vec2(-0.24, -0.10)) / 0.48;
	float c2 = length(q - vec2(0.24, -0.06)) / 0.46;
	float d = min(c0, min(c1, c2));

	float edge_soft = 0.28 * clamp(u_softness, 0.35, 2.2);
	float cloud = 1.0 - smoothstep(max(0.55 - edge_soft * 0.5, 0.12), 1.0, d);
	float fade_in = smoothstep(0.0, 0.14, v_u);
	float fade_out = pow(1.0 - v_u, 1.35);
	float alpha = cloud * v_col.a * fade_in * fade_out;

	float shade = clamp(0.84 + p.y * 0.18, 0.68, 1.05);
	return vec4(clamp(v_col.rgb * shade, vec3(0.0), vec3(1.0)), alpha);
}

vec4 poison_bubble(vec2 p) {
	// 液滴鼓起后分裂，亮面向左上方偏移。
	float burst = sqrt(smoothstep(0.66, 0.98, v_u));
	p.x += 0.10 * sin(v_rot + v_u * 7.0);
	p.y *= mix(0.72, 1.08, smoothstep(0.0, 0.5, v_u));
	if (burst > 0.0) {
		float a = v_rot + 0.4 * burst;
		p = abs(mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p);
		p -= vec2(0.49, 0.38) * (0.68 + 0.32 * burst);
		if (length(p) < 0.24 * (1.0 - burst)) {
			return v_col;
		}
		return vec4(0.0);
	}
	if (length(p - vec2(0.51, -0.43)) < 0.12) {
		return vec4(v_col.rgb, 0.89);
	}
	if (length(p) >= 0.54) {
		return vec4(0.0);
	}
	vec3 color = v_col.rgb;
	if (length(p + vec2(0.18, 0.24)) < 0.15) {
		color = mix(v_col.rgb, vec3(1.0, 1.12, 0.68), 0.80);
	}
	return vec4(color, v_col.a);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec4 pixel = v_poison > 0.5 ? poison_bubble(p) : dust(p);
	if (pixel.a < 0.015) {
		discard;
	}
	ALBEDO = pixel.rgb;
	ALPHA = pixel.a;
}
