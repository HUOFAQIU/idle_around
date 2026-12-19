shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

// INSTANCE_CUSTOM = vec4(u, trail_strength, fade_alpha, spin_dir)

varying vec4 v_col;
varying vec4 v_custom;
varying vec2 v_uv;
varying vec2 v_part;

void vertex() {
	v_col = COLOR;
	v_custom = INSTANCE_CUSTOM;
	v_uv = UV;
	v_part = UV2;
}

void fragment() {
	if (v_part.x < 0.5) {
		vec2 p = v_uv * 2.0 - 1.0;
		float r = length(p);
		if (r < 0.34 || r > 0.96 || v_custom.y <= 0.02) {
			discard;
		}
		float blade_ang = 0.39;
		float ang = atan(p.y, p.x);
		float spin_dir = v_custom.w >= 0.0 ? 1.0 : -1.0;
		float behind = mod((ang - blade_ang) * spin_dir, TAU);
		float sweep = 3.55;
		if (behind > sweep) {
			discard;
		}
		float along = behind / sweep;
		float r_in = mix(0.42, 0.80, along);
		float r_out = mix(0.95, 0.88, along * along);
		if (r < r_in || r > r_out) {
			discard;
		}
		float a = (1.0 - smoothstep(0.55, 1.0, along)) * v_custom.y * v_col.a;
		if (a < 0.06) {
			discard;
		}
		vec3 glint = mix(v_col.rgb, vec3(1.55, 1.38, 0.98), 0.78);
		ALBEDO = r > mix(r_in, r_out, 0.64) ? glint : v_col.rgb;
		ALPHA = a;
	} else {
		float alpha = v_col.a * v_custom.z;
		if (alpha < 0.05) {
			discard;
		}
		vec3 col;
		if (v_part.y < 0.30) {
			col = vec3(0.44, 0.25, 0.14);
		} else if (v_part.y < 0.75) {
			col = mix(vec3(0.56, 0.62, 0.70), v_col.rgb, 0.32);
		} else {
			col = mix(v_col.rgb, vec3(1.55, 1.38, 1.0), 0.74);
		}
		ALBEDO = col;
		ALPHA = alpha;
	}
}
