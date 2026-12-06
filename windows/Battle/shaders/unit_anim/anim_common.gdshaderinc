// Common rotation helpers & LUT curve sampler shared by unit animation modules.

const float ANIM_LUT_U_SCALE = 63.0 / 64.0;
const float ANIM_LUT_U_BIAS = 0.5 / 64.0;
const float ANIM_LUT_ROW_ATK = 0.125;
const float ANIM_LUT_ROW_LOCO = 0.375;
const float ANIM_LUT_ROW_FX = 0.625;
const float ANIM_INV_TAU = 0.15915494309189535;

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

vec4 sample_anim_lut(sampler2D lut, float u, float row_v) {
	float uc = clamp(u, 0.0, 1.0) * ANIM_LUT_U_SCALE + ANIM_LUT_U_BIAS;
	return textureLod(lut, vec2(uc, row_v), 0.0);
}
