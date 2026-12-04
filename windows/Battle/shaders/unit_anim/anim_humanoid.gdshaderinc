#include "res://windows/Battle/shaders/unit_anim/anim_common.gdshaderinc"

// Humanoid (pid 1..5), Wraith float (pid 6), and springy Ahoge sway (pid 7).

void anim_apply_humanoid(
	float pid,
	vec3 piv,
	float phase,
	float swing,
	float mv,
	float cast_u,
	float idle_w,
	vec3 atk,
	inout vec3 v,
	inout vec3 n
) {
	float bob = abs(sin(phase)) * 0.075 * mv;
	float leg_a = sin(phase) * 0.60 * mv;
	float arm_a = -sin(phase) * 0.52 * mv;

	if (pid < 1.5) {
		// Left leg
		vec3 p = v - piv;
		v = rot_x(p, leg_a) + piv;
		n = rot_x(n, leg_a);
	} else if (pid < 2.5) {
		// Right leg
		vec3 p = v - piv;
		v = rot_x(p, -leg_a) + piv;
		n = rot_x(n, -leg_a);
	} else if (pid < 3.5) {
		// Torso + Head
		vec3 p = v - piv;
		p = rot_y(p, atk.y);
		n = rot_y(n, atk.y);
		v = p + piv + vec3(0.0, 0.0, atk.z * 0.38);
	} else if (pid < 4.5) {
		// Left arm
		float la = -arm_a * 0.72;
		if (cast_u > 0.01) {
			la = mix(la, -2.35, clamp(cast_u, 0.0, 1.0));
		}
		vec3 p = v - piv;
		p = rot_x(p, la);
		n = rot_x(n, la);
		v = p + piv;
		vec3 tp = v - vec3(0.0, 0.56, 0.0);
		v = rot_y(tp, atk.y) + vec3(0.0, 0.56, atk.z * 0.38);
		n = rot_y(n, atk.y);
	} else {
		// Right arm + Weapon
		float ra = (swing > 0.01) ? atk.x : arm_a;
		if (cast_u > 0.01) {
			ra = mix(ra, -2.55, clamp(cast_u, 0.0, 1.0));
		}
		vec3 p = v - piv;
		p = rot_x(p, ra);
		n = rot_x(n, ra);
		v = p + piv;
		vec3 tp = v - vec3(0.0, 0.56, 0.0);
		v = rot_y(tp, atk.y) + vec3(0.0, 0.56, atk.z * 0.38);
		n = rot_y(n, atk.y);
	}
	float breath = sin(phase) * 0.025 * idle_w;
	v.y += bob + (pid >= 2.5 ? breath : 0.0);
}

void anim_apply_ahoge(
	vec3 piv,
	float phase,
	float mv,
	float idle_w,
	inout vec3 v,
	inout vec3 n
) {
	vec3 ap = v - piv;
	float tip_w = clamp((v.y - piv.y) / 0.16, 0.0, 1.0);
	float sway_x = (sin(phase * 1.35) * 0.28 + sin(phase * 2.7 + 0.8) * 0.09) * tip_w;
	float sway_z = cos(phase * 1.15) * 0.07 * tip_w;
	ap = rot_z(ap, sway_z);
	ap = rot_x(ap, sway_x);
	n = rot_z(n, sway_z);
	n = rot_x(n, sway_x);
	float bob = abs(sin(phase)) * 0.075 * mv;
	float breath = sin(phase) * 0.025 * idle_w;
	v = ap + piv + vec3(0.0, bob + breath, 0.0);
}

void anim_apply_wraith(
	float phase,
	inout vec3 v,
	inout vec3 n
) {
	float tw = phase * 0.65;
	float tilt = sin(tw * 1.3) * 0.06;
	v = rot_z(v, tilt);
	n = rot_z(n, tilt);
	v.y += sin(tw * 2.1) * 0.07;
}

void anim_apply_pendant(
	vec3 piv,
	float phase,
	float mv,
	float idle_w,
	inout vec3 v,
	inout vec3 n
) {
	vec3 ap = v - piv;
	float t = clamp((piv.y - v.y) / 0.45, 0.0, 1.0);
	float tip_w = t * t;
	float sway_x = sin(phase - 0.55) * (0.10 * idle_w + 0.24 * mv) * tip_w;
	float sway_z = cos(phase * 0.5 + piv.x * 4.5) * 0.065 * idle_w * tip_w;
	ap = rot_z(ap, sway_z);
	ap = rot_x(ap, sway_x);
	n = rot_z(n, sway_z);
	n = rot_x(n, sway_x);
	float bob = abs(sin(phase)) * 0.075 * mv;
	float breath = sin(phase) * 0.025 * idle_w;
	v = ap + piv + vec3(0.0, bob + breath, 0.0);
}
