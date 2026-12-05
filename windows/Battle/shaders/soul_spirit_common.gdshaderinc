#include "res://windows/Battle/shaders/unit_anim/anim_common.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_humanoid.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_slime.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_serpent.gdshaderinc"
#include "res://windows/Battle/shaders/unit_anim/anim_creatures.gdshaderinc"

float spirit_hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float spirit_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = spirit_hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = spirit_hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = spirit_hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = spirit_hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = spirit_hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = spirit_hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = spirit_hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = spirit_hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

void spirit_apply_vertex(
	vec4 custom0,
	float phase,
	float swing,
	float mv,
	float lunge,
	float time_val,
	inout vec3 v,
	inout vec3 n
) {
	vec3 piv = custom0.xyz;
	float pid = floor(custom0.w + 0.5);
	float idle_w = 1.0 - clamp(mv, 0.0, 1.0);
	vec3 atk = eval_attack_curve(swing, vec3(0.36, 0.64, 1.15));

	if (pid >= 1.0 && pid <= 5.5) {
		anim_apply_humanoid(pid, piv, phase, swing, mv, 0.0, idle_w, atk, v, n);
	} else if (pid > 5.5 && pid < 6.5) {
		anim_apply_wraith(phase, v, n);
	} else if (pid > 6.5 && pid < 7.5) {
		anim_apply_ahoge(piv, phase, mv, idle_w, v, n);
	} else if (pid > 7.5 && pid < 8.5) {
		anim_apply_pendant(piv, phase, mv, idle_w, v, n);
	} else if (pid >= 11.0 && pid <= 13.5) {
		anim_apply_quadruped(pid, piv, phase, swing, mv, idle_w, v, n);
	} else if (pid > 19.5 && pid < 20.5) {
		anim_apply_slime(phase, swing, 0.0, mv, idle_w, v);
	} else if (pid >= 31.0 && pid <= 33.5) {
		anim_apply_flyer(pid, piv, phase, v, n);
	} else if (pid >= 41.0 && pid <= 43.5) {
		anim_apply_bug(pid, piv, phase, swing, mv, idle_w, v, n);
	} else if (pid > 49.5 && pid < 50.5) {
		anim_apply_serpent(piv, phase, swing, mv, vec3(1.0, 1.0, 1.0), atk.z, v);
	} else {
		float h = clamp(v.y, 0.0, 1.6);
		v.z += lunge * 0.16 * h;
		v.x += sin(time_val * 10.0 + v.y * 4.5) * 0.03 * (1.0 - clamp(v.y * 0.55, 0.0, 0.85));
	}

	// Subtle ethereal rise shimmer shared across all spirit meshes
	float wisp = sin(time_val * 11.0 + v.y * 5.2 + v.x * 3.1) * 0.014;
	v.x += wisp;
	v.z += cos(time_val * 9.5 + v.y * 4.6) * 0.012;
	n = normalize(n);
}

float spirit_dissolve_field(vec3 local_pos, float time_val) {
	float n = spirit_noise3(local_pos * 3.4 + vec3(0.0, -time_val * 2.4, 0.0)) * 0.65
		+ spirit_noise3(local_pos * 7.2 + vec3(1.7, -time_val * 4.2, -0.9)) * 0.35;
	float h_grad = clamp(local_pos.y * 0.52 + 0.12, 0.0, 1.0);
	return clamp(mix(h_grad, n, 0.55), 0.0, 1.0);
}
