shader_type canvas_item;

// Living Realms v10.0.0 — Luminous Inward-Glow Empire Frontier Shader.
// Zero screen copies (GLES3 Compatibility safe).
// Input owner_tex (768x768 RGBA8, filter_nearest):
//   RGB = kingdom border color, A = (kingdom_id + 1) / 255.0 (0.0 = unclaimed).
// Renders crisp outer dark ink (d: 0.00..0.11), bright metallic kingdom accent rim
// (d: 0.08..0.24), and smooth exponential feathered inward glow (exp(-t * 3.1) * 0.42)
// fading cleanly to 0.0 deep inside the empire so painted biomes stay vivid!
uniform float map_size = 768.0;
uniform float show_borders = 1.0;
uniform float inner_glow_strength = 0.42;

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

			float d = 3.0;
			if (b_n > 0.5) d = min(d, f.y);
			if (b_s > 0.5) d = min(d, 1.0 - f.y);
			if (b_w > 0.5) d = min(d, f.x);
			if (b_e > 0.5) d = min(d, 1.0 - f.x);

			// 2-tile lookahead extends exponential inward glow smoothly (~16px at 8px/tile)
			float n2 = step(0.002, abs(id_at(TEXTURE, cell + vec2(0.0, -2.0), texel) - id));
			float s2 = step(0.002, abs(id_at(TEXTURE, cell + vec2(0.0,  2.0), texel) - id));
			float w2 = step(0.002, abs(id_at(TEXTURE, cell + vec2(-2.0, 0.0), texel) - id));
			float e2 = step(0.002, abs(id_at(TEXTURE, cell + vec2( 2.0, 0.0), texel) - id));
			if (b_n < 0.5 && n2 > 0.5) d = min(d, 1.0 + f.y);
			if (b_s < 0.5 && s2 > 0.5) d = min(d, 1.0 + (1.0 - f.y));
			if (b_w < 0.5 && w2 > 0.5) d = min(d, 1.0 + f.x);
			if (b_e < 0.5 && e2 > 0.5) d = min(d, 1.0 + (1.0 - f.x));

			// Convex rounded corners
			float corner_r = 0.44;
			if (b_n > 0.5 && b_w > 0.5 && f.x < corner_r && f.y < corner_r) {
				d = corner_r - length(vec2(corner_r - f.x, corner_r - f.y));
			} else if (b_n > 0.5 && b_e > 0.5 && (1.0 - f.x) < corner_r && f.y < corner_r) {
				d = corner_r - length(vec2(f.x - (1.0 - corner_r), corner_r - f.y));
			} else if (b_s > 0.5 && b_w > 0.5 && f.x < corner_r && (1.0 - f.y) < corner_r) {
				d = corner_r - length(vec2(corner_r - f.x, f.y - (1.0 - corner_r)));
			} else if (b_s > 0.5 && b_e > 0.5 && (1.0 - f.x) < corner_r && (1.0 - f.y) < corner_r) {
				d = corner_r - length(vec2(f.x - (1.0 - corner_r), f.y - (1.0 - corner_r)));
			}

			// Concave diagonal inner rounding
			if (b_nw > 0.5 && b_n < 0.5 && b_w < 0.5) d = min(d, length(vec2(f.x, f.y)));
			if (b_ne > 0.5 && b_n < 0.5 && b_e < 0.5) d = min(d, length(vec2(1.0 - f.x, f.y)));
			if (b_sw > 0.5 && b_s < 0.5 && b_w < 0.5) d = min(d, length(vec2(f.x, 1.0 - f.y)));
			if (b_se > 0.5 && b_s < 0.5 && b_e < 0.5) d = min(d, length(vec2(1.0 - f.x, 1.0 - f.y)));

			if (d < 0.0 || d >= 2.0) {
				COLOR = vec4(0.0);
			} else {
				// Crisp outer ink (0..0.11) + luminous metallic rim (0.08..0.24) + exp inward glow
				float outer_ink = 1.0 - smoothstep(0.06, 0.115, d);
				float accent_rim = smoothstep(0.06, 0.105, d) * (1.0 - smoothstep(0.18, 0.255, d));
				float t = clamp(d / 1.95, 0.0, 1.0);
				float glow_tail = 1.0 - smoothstep(0.76, 1.0, t);
				float inward_glow = exp(-t * 3.1) * inner_glow_strength * glow_tail;

				vec3 ink_col = vec3(0.05, 0.04, 0.07);
				vec3 rim_col = mix(me.rgb, vec3(1.0, 0.96, 0.86), 0.34);
				vec3 glow_col = mix(me.rgb, vec3(1.0, 0.94, 0.80), 0.12);

				float a_ink = outer_ink * 0.84;
				float a_rim = accent_rim * 0.92;
				float out_a = clamp(max(max(a_ink, a_rim), inward_glow), 0.0, 0.94);

				vec3 out_rgb = mix(glow_col, rim_col, clamp(accent_rim * 1.15, 0.0, 1.0));
				out_rgb = mix(out_rgb, ink_col, clamp(outer_ink * 0.95, 0.0, 1.0));

				float aa_edge = smoothstep(0.0, 0.04, d);
				COLOR = vec4(out_rgb, out_a * aa_edge);
			}
		}
	}
}
