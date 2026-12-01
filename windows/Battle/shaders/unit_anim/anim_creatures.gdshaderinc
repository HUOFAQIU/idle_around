#include "res://windows/Battle/shaders/unit_anim/anim_common.gdshaderinc"

// Quadruped (pid 11..13), Flyer (pid 31..33), and Bug / Spider (pid 41..43).

void anim_apply_quadruped(
	float pid,
	vec3 piv,
	float phase,
	float swing,
	float mv,
	float idle_w,
	inout vec3 v,
	inout vec3 n
) {
	float bob = abs(sin(phase)) * 0.045 * mv;
	float lng = sin(clamp(swing, 0.0, 1.0) * 3.14159);
	if (pid < 11.5) {
		float a = sin(phase) * 0.72 * mv;
		v = rot_x(v - piv, a) + piv;
		n = rot_x(n, a);
	} else if (pid < 12.5) {
		float a = -sin(phase) * 0.72 * mv;
		v = rot_x(v - piv, a) + piv;
		n = rot_x(n, a);
	}
	v.y *= 1.0 + sin(phase) * 0.03 * idle_w;
	v.y += bob + lng * 0.14;
	v.z += lng * 0.28;
}

void anim_apply_flyer(
	float pid,
	vec3 piv,
	float phase,
	inout vec3 v,
	inout vec3 n
) {
	float flap = sin(phase) * 0.78;
	if (pid < 31.5) {
		v = rot_z(v - piv, flap) + piv;
		n = rot_z(n, flap);
	} else if (pid < 32.5) {
		v = rot_z(v - piv, -flap) + piv;
		n = rot_z(n, -flap);
	}
	v.y += sin(phase * 0.5) * 0.08;
}

void anim_apply_bug(
	float pid,
	vec3 piv,
	float phase,
	float swing,
	float mv,
	float idle_w,
	inout vec3 v,
	inout vec3 n
) {
	float a = sin(phase * 1.6) * 0.36 * mv;
	float lng = sin(clamp(swing, 0.0, 1.0) * 3.14159);
	if (pid < 41.5) {
		v = rot_y(v - piv, a) + piv;
		n = rot_y(n, a);
	} else if (pid < 42.5) {
		v = rot_y(v - piv, -a) + piv;
		n = rot_y(n, -a);
	}
	v.y *= 1.0 + sin(phase) * 0.03 * idle_w;
	v.y += lng * 0.12;
	v.z += lng * 0.24;
}
