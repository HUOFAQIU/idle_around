// Common rotation helpers & procedural attack curve shared by unit animation modules.

vec3 rot_x(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x, p.y * c - p.z * s, p.y * s + p.z * c);
}

vec3 rot_y(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c);
}

vec3 rot_z(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x * c - p.y * s, p.x * s + p.y * c, p.z);
}

// Returns vec3(atk_arm, atk_twist, atk_lunge)
vec3 eval_attack_curve(float swing, vec3 anim_atk) {
	if (swing <= 0.01) {
		return vec3(0.0);
	}
	float wu = max(anim_atk.x, 0.05);
	float st = max(anim_atk.y, wu + 0.05);
	float lg = anim_atk.z;
	float atk_u = 1.0 - clamp(swing, 0.0, 1.0);
	if (atk_u < wu) {
		float w = atk_u / wu;
		float ew = w * w * (3.0 - 2.0 * w);
		return vec3(-2.15 * ew * lg, -0.40 * ew * lg, -0.08 * ew * lg);
	} else if (atk_u < st) {
		float w = (atk_u - wu) / (st - wu);
		float ew = 1.0 - pow(1.0 - w, 3.0);
		return vec3(
			mix(-2.15, 0.80, ew) * lg,
			mix(-0.40, 0.50, ew) * lg,
			mix(-0.08, 0.22, ew) * lg
		);
	} else {
		float w = (atk_u - st) / max(1.0 - st, 0.05);
		return vec3(
			mix(0.80, 0.0, w) * lg,
			mix(0.50, 0.0, w) * lg,
			mix(0.22, 0.0, w) * lg
		);
	}
}
