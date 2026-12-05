shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

// Pass 2: translucent 3D spirit shading paired with soul_spirit_depth.gdshader prepass
uniform vec4 u_spirit_color : source_color = vec4(0.18, 0.92, 0.82, 1.0);
uniform vec4 u_rim_color : source_color = vec4(0.76, 1.0, 0.96, 1.0);
uniform vec4 u_eye_color : source_color = vec4(1.0, 0.28, 0.14, 1.0);
uniform float u_alpha : hint_range(0.0, 1.0) = 0.85;
uniform float u_dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float u_lunge : hint_range(0.0, 1.0) = 0.0;
uniform float u_anim_phase = 0.0;
uniform float u_anim_swing : hint_range(0.0, 1.0) = 0.0;
uniform float u_anim_move : hint_range(0.0, 1.0) = 0.0;
uniform float u_time = 0.0;

varying vec3 v_local_pos;
varying vec3 v_world_normal;

#include "res://windows/Battle/shaders/soul_spirit_common.gdshaderinc"

void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	spirit_apply_vertex(CUSTOM0, u_anim_phase, u_anim_swing, u_anim_move, u_lunge, u_time, v, n);
	v_local_pos = v;
	v_world_normal = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	VERTEX = v;
	NORMAL = n;
}

void fragment() {
	if (u_alpha < 0.03) {
		discard;
	}
	float field = spirit_dissolve_field(v_local_pos, u_time);
	if (u_dissolve > 0.001 && field < u_dissolve) {
		discard;
	}
	float edge_band = (u_dissolve > 0.001)
		? (1.0 - smoothstep(u_dissolve, u_dissolve + 0.16, field))
		: 0.0;

	vec3 n_view = normalize(NORMAL);
	vec3 v_view = normalize(VIEW);
	float ndv = clamp(abs(dot(n_view, v_view)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 1.65);

	// Preserve subtle 3D form via vertex luminance + soft top-down contour
	float v_luma = clamp(dot(COLOR.rgb, vec3(0.299, 0.587, 0.114)), 0.25, 1.0);
	float top_shade = clamp(v_world_normal.y * 0.28 + 0.80, 0.58, 1.12);
	float energy_wave = 0.90 + 0.20 * sin(v_local_pos.y * 8.5 - u_time * 12.0);
	float form = mix(0.76, 1.15, v_luma) * top_shade * energy_wave;

	float emissive_w = clamp((1.0 - COLOR.a) * 2.0, 0.0, 1.0);
	vec3 core_col = u_spirit_color.rgb * form * 1.15;
	vec3 col = mix(core_col, u_rim_color.rgb * 1.55, clamp(fresnel * 0.95 + edge_band * 0.78, 0.0, 1.0));
	col += u_rim_color.rgb * (edge_band * 1.35 + u_lunge * fresnel * 0.55);
	col = mix(col, u_eye_color.rgb * 2.3, emissive_w);

	float body_alpha = mix(0.30, 0.92, fresnel);
	float alpha = clamp((body_alpha + emissive_w * 0.55 + edge_band * 0.45) * u_alpha, 0.0, 1.0);
	ALBEDO = col * (1.28 + fresnel * 0.72);
	ALPHA = alpha;
}
