shader_type canvas_item;
render_mode unshaded;

uniform vec2 u_tex_size = vec2(960.0, 540.0);
uniform vec2 u_sub = vec2(0.0, 0.0);
uniform bool u_post_pixel = true;
uniform vec4 u_outline_color : source_color = vec4(1.0, 0.96, 0.78, 0.95);

float sample_mask(sampler2D tex, vec2 texel_coord, vec2 tex_sz) {
	if (
		texel_coord.x < 0.0
		|| texel_coord.y < 0.0
		|| texel_coord.x >= tex_sz.x
		|| texel_coord.y >= tex_sz.y
	) {
		return 0.0;
	}
	vec2 uv = (texel_coord + vec2(0.5)) / tex_sz;
	return texture(tex, uv).a;
}

void fragment() {
	vec2 tex_sz = max(u_tex_size, vec2(1.0));
	vec2 sub = u_post_pixel ? u_sub : vec2(0.0);
	vec2 tc = floor(UV * tex_sz + sub);

	float center = sample_mask(TEXTURE, tc, tex_sz);
	if (center >= 0.5) {
		COLOR = vec4(0.0);
	} else {
		float nb = max(
			max(
				sample_mask(TEXTURE, tc + vec2(1.0, 0.0), tex_sz),
				sample_mask(TEXTURE, tc + vec2(-1.0, 0.0), tex_sz)
			),
			max(
				sample_mask(TEXTURE, tc + vec2(0.0, 1.0), tex_sz),
				sample_mask(TEXTURE, tc + vec2(0.0, -1.0), tex_sz)
			)
		);
		COLOR = nb >= 0.5 ? u_outline_color : vec4(0.0);
	}
}
