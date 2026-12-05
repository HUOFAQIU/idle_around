shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, unshaded;

// Pass 1: depth-only prepass for translucent 3D spirit meshes (eliminates internal polygon overlap)
uniform float u_alpha : hint_range(0.0, 1.0) = 0.85;
uniform float u_dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float u_lunge : hint_range(0.0, 1.0) = 0.0;
uniform float u_anim_phase = 0.0;
uniform float u_anim_swing : hint_range(0.0, 1.0) = 0.0;
uniform float u_anim_move : hint_range(0.0, 1.0) = 0.0;
uniform float u_time = 0.0;

varying vec3 v_local_pos;

#include "res://windows/Battle/shaders/soul_spirit_common.gdshaderinc"

void vertex() {
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	spirit_apply_vertex(CUSTOM0, u_anim_phase, u_anim_swing, u_anim_move, u_lunge, u_time, v, n);
	v_local_pos = v;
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
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
