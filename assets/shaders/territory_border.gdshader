shader_type canvas_item;

// Living Realms v15.2.0 — Luminous Inward-Glow Empire Frontier Shader.
// Zero screen copies (GLES3 Compatibility safe).
// Input owner_tex (map_w x map_h RGBA8, filter_nearest):
//   RGB = kingdom border color, A = (kingdom_id + 1) / 255.0 (0.0 = unclaimed).
// Renders crisp outer dark ink (d: 0.00..0.115), bright metallic kingdom accent rim
// (d: 0.06..0.255), and steeper exponential feathered inward glow so painted biomes
// (forests, deserts, rivers) stay vibrant and readable!
uniform vec2 map_size_v = vec2(512.0, 256.0);
uniform float show_borders = 1.0;
uniform float inner_glow_strength = 0.34;
uniform float atlas_boost = 0.0;
uniform sampler2D frontier_mask : filter_nearest, repeat_disable;
uniform float use_frontier_mask = 0.0;

bool in_grid(vec2 cell) {
	return cell.x >= 0.0 && cell.y >= 0.0 && cell.x < map_size_v.x && cell.y < map_size_v.y;
}

void fragment() {
	if (show_borders < 0.5) {
		discard;
	}
	vec2 texel = vec2(1.0 / max(map_size_v.x, 1.0), 1.0 / max(map_size_v.y, 1.0));
	vec2 gpos = UV * map_size_v;
	vec2 cell = floor(gpos);
	vec2 f = fract(gpos);
	vec2 center_uv = (cell + 0.5) * texel;

	if (use_frontier_mask > 0.5 && texture(frontier_mask, center_uv).r < 0.5) {
		discard;
	}

	vec4 me = texture(TEXTURE, center_uv);
	float id = me.a;
	if (id < 0.002) {
		discard;
	}

	// Built-in TEXTURE is only in scope inside fragment() on Godot 4.8 GLES3.
	vec2 cn = cell + vec2(0.0, -1.0);
	vec2 cs = cell + vec2(0.0,  1.0);
	vec2 cw = cell + vec2(-1.0, 0.0);
	vec2 ce = cell + vec2( 1.0, 0.0);
	float b_n = step(0.002, abs((in_grid(cn) ? texture(TEXTURE, (cn + 0.5) * texel).a : 0.0) - id));
	float b_s = step(0.002, abs((in_grid(cs) ? texture(TEXTURE, (cs + 0.5) * texel).a : 0.0) - id));
	float b_w = step(0.002, abs((in_grid(cw) ? texture(TEXTURE, (cw + 0.5) * texel).a : 0.0) - id));
	float b_e = step(0.002, abs((in_grid(ce) ? texture(TEXTURE, (ce + 0.5) * texel).a : 0.0) - id));

	float d = 3.0;
	if (b_n > 0.5) {
		d = min(d, f.y);
	}
	if (b_s > 0.5) {
		d = min(d, 1.0 - f.y);
	}
	if (b_w > 0.5) {
		d = min(d, f.x);
	}
	if (b_e > 0.5) {
		d = min(d, 1.0 - f.x);
	}

	// Only fetch distance-2 cardinals when no immediate cardinal edge already puts d <= 1.0!
	if (d > 1.0) {
		vec2 cn2 = cell + vec2(0.0, -2.0);
		if (step(0.002, abs((in_grid(cn2) ? texture(TEXTURE, (cn2 + 0.5) * texel).a : 0.0) - id)) > 0.5) {
			d = min(d, 1.0 + f.y);
		}
		vec2 cs2 = cell + vec2(0.0, 2.0);
		if (step(0.002, abs((in_grid(cs2) ? texture(TEXTURE, (cs2 + 0.5) * texel).a : 0.0) - id)) > 0.5) {
			d = min(d, 1.0 + (1.0 - f.y));
		}
		vec2 cw2 = cell + vec2(-2.0, 0.0);
		if (step(0.002, abs((in_grid(cw2) ? texture(TEXTURE, (cw2 + 0.5) * texel).a : 0.0) - id)) > 0.5) {
			d = min(d, 1.0 + f.x);
		}
		vec2 ce2 = cell + vec2(2.0, 0.0);
		if (step(0.002, abs((in_grid(ce2) ? texture(TEXTURE, (ce2 + 0.5) * texel).a : 0.0) - id)) > 0.5) {
			d = min(d, 1.0 + (1.0 - f.x));
		}
	}

	// Convex rounded corners
	float corner_r = 0.48;
	if (b_n > 0.5 && b_w > 0.5 && f.x < corner_r && f.y < corner_r) {
		d = corner_r - length(vec2(corner_r - f.x, corner_r - f.y));
	} else if (b_n > 0.5 && b_e > 0.5 && (1.0 - f.x) < corner_r && f.y < corner_r) {
		d = corner_r - length(vec2(f.x - (1.0 - corner_r), corner_r - f.y));
	} else if (b_s > 0.5 && b_w > 0.5 && f.x < corner_r && (1.0 - f.y) < corner_r) {
		d = corner_r - length(vec2(corner_r - f.x, f.y - (1.0 - corner_r)));
	} else if (b_s > 0.5 && b_e > 0.5 && (1.0 - f.x) < corner_r && (1.0 - f.y) < corner_r) {
		d = corner_r - length(vec2(f.x - (1.0 - corner_r), f.y - (1.0 - corner_r)));
	}

	// Concave diagonal inner rounding (skip when already inside opaque outer rim d < 0.25!)
	if (d >= 0.25) {
		if (b_n < 0.5 && b_w < 0.5) {
			vec2 cnw = cell + vec2(-1.0, -1.0);
			if (step(0.002, abs((in_grid(cnw) ? texture(TEXTURE, (cnw + 0.5) * texel).a : 0.0) - id)) > 0.5) {
				d = min(d, length(vec2(f.x, f.y)));
			}
		}
		if (b_n < 0.5 && b_e < 0.5) {
			vec2 cne = cell + vec2(1.0, -1.0);
			if (step(0.002, abs((in_grid(cne) ? texture(TEXTURE, (cne + 0.5) * texel).a : 0.0) - id)) > 0.5) {
				d = min(d, length(vec2(1.0 - f.x, f.y)));
			}
		}
		if (b_s < 0.5 && b_w < 0.5) {
			vec2 csw = cell + vec2(-1.0, 1.0);
			if (step(0.002, abs((in_grid(csw) ? texture(TEXTURE, (csw + 0.5) * texel).a : 0.0) - id)) > 0.5) {
				d = min(d, length(vec2(f.x, 1.0 - f.y)));
			}
		}
		if (b_s < 0.5 && b_e < 0.5) {
			vec2 cse = cell + vec2(1.0, 1.0);
			if (step(0.002, abs((in_grid(cse) ? texture(TEXTURE, (cse + 0.5) * texel).a : 0.0) - id)) > 0.5) {
				d = min(d, length(vec2(1.0 - f.x, 1.0 - f.y)));
			}
		}
	}

	if (d < 0.0 || d >= 2.0) {
		discard;
	}

	// Crisp outer ink + luminous metallic rim + steeper exp inward glow (keeps interior vivid)
	float ab = clamp(atlas_boost, 0.0, 1.0);
	float ink_end = mix(0.115, 0.145, ab);
	float rim_end = mix(0.245, 0.30, ab);
	float outer_ink = 1.0 - smoothstep(0.055, ink_end, d);
	float accent_rim = smoothstep(0.055, ink_end - 0.012, d) * (1.0 - smoothstep(rim_end - 0.065, rim_end, d));
	float t = clamp(d / 1.92, 0.0, 1.0);
	float glow_tail = 1.0 - smoothstep(0.68, 1.0, t);
	float eff_glow = inner_glow_strength * mix(1.0, 0.88, ab);
	float inward_glow = exp(-t * 3.85) * eff_glow * glow_tail;

	vec3 ink_col = vec3(0.06, 0.045, 0.06);
	vec3 rim_col = mix(me.rgb, vec3(1.0, 0.95, 0.82), mix(0.36, 0.44, ab));
	vec3 glow_col = mix(me.rgb, vec3(1.0, 0.94, 0.80), 0.10);

	float a_ink = outer_ink * mix(0.86, 0.94, ab);
	float a_rim = accent_rim * mix(0.90, 0.96, ab);
	float out_a = clamp(max(max(a_ink, a_rim), inward_glow), 0.0, 0.96);

	vec3 out_rgb = mix(glow_col, rim_col, clamp(accent_rim * 1.18, 0.0, 1.0));
	out_rgb = mix(out_rgb, ink_col, clamp(outer_ink * 0.95, 0.0, 1.0));

	float aa_edge = smoothstep(0.0, 0.038, d);
	COLOR = vec4(out_rgb, out_a * aa_edge);
}
