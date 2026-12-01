// Slime / Bog Toad squash, stretch, hop, and hit-flash recoil (pid 20).

void anim_apply_slime(
	float phase,
	float swing,
	float flash,
	float mv,
	float idle_w,
	inout vec3 v
) {
	float hop_raw = abs(sin(phase * 0.5));
	float hop = hop_raw * mv;
	float lng = sin(clamp(swing, 0.0, 1.0) * 3.14159);
	float hit_sq = sin(clamp(flash, 0.0, 1.0) * 3.14159) * 0.16;
	float idle_breath = sin(phase) * 0.065 * idle_w;
	float sy = 1.0 + (hop_raw - 0.35) * 0.34 * mv + idle_breath - hit_sq;
	float sxz = 1.0 / sqrt(max(sy, 0.4));
	v.x *= sxz;
	v.z *= sxz;
	v.y *= sy;
	v.x += sin(phase * 0.5) * 0.022 * v.y * idle_w;
	v.y += hop * 0.30 + lng * 0.14;
	v.z += lng * 0.22 - hit_sq * 0.30;
}
