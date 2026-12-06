// Slime / Bog Toad squash, stretch, hop, and hit-flash recoil (pid 20).

void anim_apply_slime(
	float phase,
	float mv,
	float idle_w,
	float move_amp,
	vec4 loco,
	float breath_raw,
	float hit_recoil,
	float atk_pounce,
	inout vec3 v
) {
	float hop = loco.r * mv * move_amp;
	float squash = loco.g * mv * move_amp;
	float hit_sq = hit_recoil * 0.16;
	float idle_breath = breath_raw * 0.065 * idle_w;
	float sy = 1.0 + squash + idle_breath - hit_sq;
	float sxz = 1.0 / sqrt(max(sy, 0.4));
	v.x *= sxz;
	v.z *= sxz;
	v.y *= sy;
	v.x += sin(phase * 0.5) * 0.022 * v.y * idle_w;
	v.y += hop * 0.30 + atk_pounce * 0.14;
	v.z += atk_pounce * 0.22 - hit_sq * 0.30;
}
