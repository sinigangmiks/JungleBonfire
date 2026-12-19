shader_type canvas_item;

// Living Realms v9.0.0 — Razor-Thin Rounded Outer Frontier Border Shader.
// Zero interior fill, zero inner glow, zero screen copies (GLES3 Compatibility safe).
// Input owner_tex (320x320 RGBA8, filter_nearest):
//   RGB = kingdom border color, A = (kingdom_id + 1) / 255.0 (0.0 = unclaimed).
// Draws ONLY a slim rounded outer dark-ink casing + kingdom accent line strictly at d < 0.24,
// remaining 100% transparent everywhere inside empires so pure painted biomes shine!
uniform float map_size = 320.0;
uniform float inner_wash_alpha = 0.0;
uniform float show_borders = 1.0;

float id_at(sampler2D tex, vec2 cell, vec2 texel) {
	if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= map_size || cell.y >= map_size) {
		return 0.0;
	}
	return texture(tex, (cell + 0.5) * texel).a;
}

void fragment() {
	if (show_borders < 0.5) {
		COLOR = vec4(0.0);
	} else {
		vec2 texel = vec2(1.0 / map_size);
		vec2 gpos = UV * map_size;
		vec2 cell = floor(gpos);
		vec2 f = fract(gpos);

		vec4 me = texture(TEXTURE, (cell + 0.5) * texel);
		float id = me.a;
		if (id < 0.002) {
			COLOR = vec4(0.0);
		} else {
			float n  = abs(id_at(TEXTURE, cell + vec2(0.0, -1.0), texel) - id);
			float s  = abs(id_at(TEXTURE, cell + vec2(0.0,  1.0), texel) - id);
			float w  = abs(id_at(TEXTURE, cell + vec2(-1.0, 0.0), texel) - id);
			float e  = abs(id_at(TEXTURE, cell + vec2( 1.0, 0.0), texel) - id);
			float nw = abs(id_at(TEXTURE, cell + vec2(-1.0, -1.0), texel) - id);
			float ne = abs(id_at(TEXTURE, cell + vec2( 1.0, -1.0), texel) - id);
			float sw = abs(id_at(TEXTURE, cell + vec2(-1.0,  1.0), texel) - id);
			float se = abs(id_at(TEXTURE, cell + vec2( 1.0,  1.0), texel) - id);

			float b_n = step(0.002, n);
			float b_s = step(0.002, s);
			float b_w = step(0.002, w);
			float b_e = step(0.002, e);
			float b_nw = step(0.002, nw);
			float b_ne = step(0.002, ne);
			float b_sw = step(0.002, sw);
			float b_se = step(0.002, se);

			float d = 2.0;
			if (b_n > 0.5) d = min(d, f.y);
			if (b_s > 0.5) d = min(d, 1.0 - f.y);
			if (b_w > 0.5) d = min(d, f.x);
			if (b_e > 0.5) d = min(d, 1.0 - f.x);

			// Convex rounded corners
			float corner_r = 0.42;
			if (b_n > 0.5 && b_w > 0.5 && f.x < corner_r && f.y < corner_r) {
				d = corner_r - length(vec2(corner_r - f.x, corner_r - f.y));
			} else if (b_n > 0.5 && b_e > 0.5 && (1.0 - f.x) < corner_r && f.y < corner_r) {
				d = corner_r - length(vec2(f.x - (1.0 - corner_r), corner_r - f.y));
			} else if (b_s > 0.5 && b_w > 0.5 && f.x < corner_r && (1.0 - f.y) < corner_r) {
				d = corner_r - length(vec2(corner_r - f.x, f.y - (1.0 - corner_r)));
			} else if (b_s > 0.5 && b_e > 0.5 && (1.0 - f.x) < corner_r && (1.0 - f.y) < corner_r) {
				d = corner_r - length(vec2(f.x - (1.0 - corner_r), f.y - (1.0 - corner_r)));
			}

			// Concave diagonal corner rounding
			if (b_nw > 0.5 && b_n < 0.5 && b_w < 0.5) d = min(d, length(vec2(f.x, f.y)));
			if (b_ne > 0.5 && b_n < 0.5 && b_e < 0.5) d = min(d, length(vec2(1.0 - f.x, f.y)));
			if (b_sw > 0.5 && b_s < 0.5 && b_w < 0.5) d = min(d, length(vec2(f.x, 1.0 - f.y)));
			if (b_se > 0.5 && b_s < 0.5 && b_e < 0.5) d = min(d, length(vec2(1.0 - f.x, 1.0 - f.y)));

			if (d < 0.0 || d >= 0.24) {
				COLOR = vec4(0.0);
			} else {
				// Slim crisp outer frontier edge ONLY (zero interior wash!)
				float outer_ink = 1.0 - smoothstep(0.055, 0.105, d);
				float accent_line = smoothstep(0.05, 0.095, d) * (1.0 - smoothstep(0.17, 0.235, d));

				vec3 ink_col = vec3(0.06, 0.05, 0.08);
				vec3 rim_col = mix(me.rgb, vec3(1.0, 0.98, 0.92), 0.26);

				float a_ink = outer_ink * 0.80;
				float a_rim = accent_line * 0.88;
				float out_a = clamp(max(a_ink, a_rim), 0.0, 0.90);
				vec3 out_rgb = mix(rim_col, ink_col, clamp(outer_ink * 0.95, 0.0, 1.0));
				float aa_edge = smoothstep(0.0, 0.038, d);
				COLOR = vec4(out_rgb, out_a * aa_edge);
			}
		}
	}
}
