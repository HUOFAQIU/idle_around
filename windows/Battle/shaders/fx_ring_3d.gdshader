shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled;

// Smooth 2D ground-plane expanding ring / shockwave VFX (non-pixel source)
// INSTANCE_CUSTOM = vec4(life_u, width, rise_y, angle_seed)

uniform float u_width_scale = 1.0;
uniform float u_wobble = 0.6;
uniform float u_softness = 1.0;

varying vec4 v_col;
varying float v_u;
varying float v_width;
varying float v_seed;

void vertex() {
	v_col = COLOR;
	v_u = clamp(INSTANCE_CUSTOM.r, 0.0, 1.0);
	v_width = max(INSTANCE_CUSTOM.g * u_width_scale, 0.02);
	v_seed = INSTANCE_CUSTOM.a;
	float ease_u = 1.0 - pow(1.0 - v_u, 2.0);
	VERTEX.y += INSTANCE_CUSTOM.b * ease_u;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}

	float ang = atan(p.y, p.x);
	float ease_u = 1.0 - pow(1.0 - v_u, 2.2);
	float wave = sin(ang * 8.0 + v_seed) * 0.55 + sin(ang * 14.0 - v_seed * 1.6) * 0.45;
	float wobble = wave * (0.014 + 0.018 * v_u) * u_wobble;

	float edge = mix(0.18, 0.88, ease_u) + wobble;
	float half_w = v_width * mix(0.86, 0.28, v_u);
	float soft = max(half_w * 0.65, 0.025) * clamp(u_softness, 0.25, 2.5);

	float d = abs(r - edge);
	float ring_mask = 1.0 - smoothstep(half_w * 0.35, half_w + soft, d);
	float core_mask = 1.0 - smoothstep(0.0, max(half_w * 0.55, 0.015), d);
	float inner_trail = smoothstep(max(edge - half_w * 2.8, 0.0), edge, r) * (1.0 - smoothstep(edge, edge + half_w * 0.6, r)) * 0.28;

	float fade_in = smoothstep(0.0, 0.08, v_u);
	float fade_out = pow(1.0 - v_u, 1.35);
	float edge_clip = 1.0 - smoothstep(0.92, 1.0, r);
	float alpha = clamp((ring_mask + inner_trail) * v_col.a * fade_in * fade_out * edge_clip, 0.0, 1.0);
	if (alpha < 0.015) {
		discard;
	}

	float peak = max(max(v_col.r, max(v_col.g, v_col.b)), 1.0);
	vec3 base_col = clamp(v_col.rgb / peak, vec3(0.0), vec3(1.0));
	vec3 core_col = mix(base_col, vec3(1.0, 0.99, 0.94), 0.72);
	vec3 col = mix(base_col, core_col, core_mask * (1.0 - v_u * 0.45));

	ALBEDO = col;
	ALPHA = alpha;
}
