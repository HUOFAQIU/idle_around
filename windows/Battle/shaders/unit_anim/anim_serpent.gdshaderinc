// Serpent (Snake, Fu): S-curve slither + coiled head lunge (pid 50).

void anim_apply_serpent(
	vec3 piv,
	float phase,
	float swing,
	float mv,
	vec3 anim_move,
	float breath_raw,
	float atk_lunge,
	inout vec3 v
) {
	float hw = clamp(piv.y, 0.0, 1.0);
	float slither = sin(phase * 1.15 - v.z * 4.2 * anim_move.y) * 0.085 * anim_move.x * mv;
	float sway = breath_raw * 0.035 * anim_move.z * hw * (1.0 - mv * 0.5);
	v.x += slither + sway;
	v.y += sin(phase * 1.2) * 0.022 * anim_move.z * hw;
	if (swing > 0.01) {
		v.z += atk_lunge * 1.65 * hw;
		v.y += max(atk_lunge, 0.0) * 0.55 * hw;
	}
}
