shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// GPU Procedural Skeletal Rigging Shader for Battle Units
// Each unit is 1 MultiMesh instance (100% baked geometry per archetype).
// Vertex CUSTOM0 = vec4(pivot.x, pivot.y, pivot.z, part_id)
// INSTANCE_CUSTOM = vec4(phase, swing, flash, mv)

uniform sampler2DArray u_tex_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D u_albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool u_use_albedo_tex = false;
uniform vec3 u_anim_move = vec3(1.0, 1.0, 1.0);
uniform vec3 u_anim_atk = vec3(0.40, 0.65, 1.0);
uniform vec4 u_flash_style = vec4(1.0, 0.8, 0.55, 0.55);
uniform sampler2D u_anim_lut : filter_linear, repeat_disable;

varying float v_flash;

#include "res://windows/Battle/shaders/unit_anim/anim_common.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_humanoid.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_slime.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_serpent.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_creatures.gdshaderinc"

void vertex() {
	float phase = INSTANCE_CUSTOM.r;
	float swing = INSTANCE_CUSTOM.g;
	float flash_raw = clamp(INSTANCE_CUSTOM.b, 0.0, 1.0);
	float mv_raw = INSTANCE_CUSTOM.a;
	float cast_u = max(0.0, mv_raw - 2.0);
	float mv_lin = clamp(mv_raw > 1.5 ? 0.0 : mv_raw, 0.0, 1.0);

	float cyc_u = fract(phase * ANIM_INV_TAU);
	vec4 loco = sample_anim_lut(u_anim_lut, cyc_u, ANIM_LUT_ROW_LOCO);
	float breath_raw = sample_anim_lut(u_anim_lut, cyc_u, ANIM_LUT_ROW_FX).r;
	vec4 flash_fx = sample_anim_lut(u_anim_lut, flash_raw, ANIM_LUT_ROW_FX);
	float mv = sample_anim_lut(u_anim_lut, mv_lin, ANIM_LUT_ROW_FX).a;
	float idle_w = (1.0 - mv) * u_anim_move.z;
	float move_amp = u_anim_move.x;
	v_flash = flash_fx.b;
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
	vec3 vcol_lin = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	if (u_use_albedo_tex) {
		vec3 tex_col = texture(u_albedo_tex, UV).rgb * vcol_lin;
		ALBEDO = tex_col;
		EMISSION = tex_col * 0.22;
		ROUGHNESS = 0.80;
	} else {
		vec4 tex_a = texture(u_tex_a, vec3(UV, 0.0));
		ALBEDO = vcol_lin * tex_a.rgb * 2.0;
		ROUGHNESS = clamp(0.84 * (1.15 - 0.3 * tex_a.a), 0.1, 1.0);
	}
	METALLIC = 0.0;
	float emissive_w = clamp((1.0 - COLOR.a) * 2.0, 0.0, 1.0);
	if (emissive_w > 0.01) {
		EMISSION += vcol_lin * emissive_w * 1.85;
	}
	if (v_flash > 0.01) {
		EMISSION += u_flash_style.rgb * v_flash * u_flash_style.a;
	}
}
