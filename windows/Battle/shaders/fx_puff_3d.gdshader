shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled;

// Smooth 2D billboard soft smoke / dust puff (non-pixel source)
// INSTANCE_CUSTOM = vec4(rot_rad, life_u, 0.0, 0.0)

uniform float u_softness = 1.0;

varying vec4 v_col;
varying float v_rot;
varying float v_u;

void vertex() {
	v_col = COLOR;
	v_rot = INSTANCE_CUSTOM.x;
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

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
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
	if (alpha < 0.015) {
		discard;
	}

	float shade = clamp(0.84 + p.y * 0.18, 0.68, 1.05);
	ALBEDO = clamp(v_col.rgb * shade, vec3(0.0), vec3(1.0));
	ALPHA = clamp(alpha, 0.0, 1.0);
}
