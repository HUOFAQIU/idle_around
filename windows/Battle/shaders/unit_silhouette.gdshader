shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_back;

uniform vec3 u_anim_move = vec3(1.0, 1.0, 1.0);
uniform vec3 u_anim_atk = vec3(0.40, 0.65, 1.0);
uniform sampler2D u_anim_lut : filter_linear, repeat_disable;
uniform vec4 u_custom = vec4(0.0, 0.0, 0.0, 0.0);

#include "res://windows/Battle/shaders/unit_anim/anim_common.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_humanoid.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_slime.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_serpent.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_creatures.gdshaderinc"

void vertex() {
	float phase = u_custom.r;
	float swing = u_custom.g;
	float flash_raw = clamp(u_custom.b, 0.0, 1.0);
	float mv_raw = u_custom.a;
	float cast_u = max(0.0, mv_raw - 2.0);
	float mv_lin = clamp(mv_raw > 1.5 ? 0.0 : mv_raw, 0.0, 1.0);

	float cyc_u = fract(phase * ANIM_INV_TAU);
	vec4 loco = sample_anim_lut(u_anim_lut, cyc_u, ANIM_LUT_ROW_LOCO);
	float breath_raw = sample_anim_lut(u_anim_lut, cyc_u, ANIM_LUT_ROW_FX).r;
	vec4 flash_fx = sample_anim_lut(u_anim_lut, flash_raw, ANIM_LUT_ROW_FX);
	float mv = sample_anim_lut(u_anim_lut, mv_lin, ANIM_LUT_ROW_FX).a;
	float idle_w = (1.0 - mv) * u_anim_move.z;
	float move_amp = u_anim_move.x;
	float hit_recoil = flash_fx.g;

	vec3 piv = CUSTOM0.xyz;
	float pid = floor(CUSTOM0.w + 0.5);
	vec4 atk = vec4(0.0);
	if (swing > 0.01) {
		atk = sample_anim_lut(u_anim_lut, 1.0 - clamp(swing, 0.0, 1.0), ANIM_LUT_ROW_ATK) * u_anim_atk.z;
	}

	vec3 v = VERTEX;
	vec3 n = NORMAL;

	if (pid >= 1.0 && pid <= 5.5) {
		anim_apply_humanoid(pid, piv, swing, mv, cast_u, idle_w, move_amp, loco, breath_raw, atk.xyz, v, n);
	} else if (pid > 5.5 && pid < 6.5) {
		anim_apply_wraith(phase, v, n);
	} else if (pid > 6.5 && pid < 7.5) {
		anim_apply_ahoge(piv, phase, mv, idle_w, move_amp, loco.a, breath_raw, v, n);
	} else if (pid > 7.5 && pid < 8.5) {
		anim_apply_pendant(piv, phase, mv, idle_w, move_amp, loco.a, breath_raw, v, n);
	} else if (pid >= 11.0 && pid <= 13.5) {
		anim_apply_quadruped(pid, piv, mv, idle_w, move_amp, loco, breath_raw, atk.a, v, n);
	} else if (pid > 19.5 && pid < 20.5) {
		anim_apply_slime(phase, mv, idle_w, move_amp, loco, breath_raw, hit_recoil, atk.a, v);
	} else if (pid >= 31.0 && pid <= 33.5) {
		anim_apply_flyer(pid, piv, phase, move_amp, loco.b, v, n);
	} else if (pid >= 41.0 && pid <= 43.5) {
		anim_apply_bug(pid, piv, phase, mv, idle_w, move_amp, breath_raw, atk.a, v, n);
	} else if (pid > 49.5 && pid < 50.5) {
		anim_apply_serpent(piv, phase, swing, mv, u_anim_move, breath_raw, atk.z, v);
	}

	VERTEX = v;
	NORMAL = normalize(n);
}

void fragment() {
	ALBEDO = vec3(1.0);
	ALPHA = 1.0;
}
