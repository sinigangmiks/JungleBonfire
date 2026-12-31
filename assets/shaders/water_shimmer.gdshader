shader_type canvas_item;

// Zero-screen-copy GLES3 animated water shimmer, caustics, swells & rolling shoreline foam.
// water_mask_tex (320x320 RGBA8): R=shallow/river, G=deep, B=shore_proximity, A=water mask.
uniform sampler2D water_mask_tex : filter_linear, repeat_disable;
uniform sampler2D caustic_tex : filter_linear, repeat_enable;
uniform float caustic_scale = 110.0;
uniform float shimmer_strength = 1.0;
uniform vec2 map_aspect = vec2(2.0, 1.0);

void fragment() {
	if (shimmer_strength <= 0.01) {
		discard;
	}
	vec4 m = texture(water_mask_tex, UV);
	if (m.a <= 0.35) {
		discard;
	}
	float water_a = smoothstep(0.35, 0.72, m.a);

	float shallow = clamp(m.r, 0.0, 1.0);
	float deep = clamp(m.g, 0.0, 1.0);
	float shore = clamp(m.b, 0.0, 1.0);

	// Dual counter-scrolling caustic layers (isotropic UV on 2:1 maps, GLES3 Compatibility safe)
	vec2 uv_iso = UV * map_aspect;
	vec2 uv_a = uv_iso * (caustic_scale * 0.5) + vec2(TIME * 0.045, TIME * 0.028);
	vec2 uv_b = uv_iso * (caustic_scale * 0.36) + vec2(-TIME * 0.031, TIME * 0.038);
	float c_a = dot(texture(caustic_tex, uv_a).rgb, vec3(0.25, 0.55, 0.20));
	float c_b = dot(texture(caustic_tex, uv_b).rgb, vec3(0.25, 0.55, 0.20));
	float caustics = smoothstep(0.52, 0.92, (c_a + c_b) * 0.55);

	// Lean mobile-friendly organic wave swell, broken crest & caustic-driven sparkle (no straight iso zebra bands!)
	float wave_warp = (c_a - 0.5) * 3.8 + (c_b - 0.5) * 2.6;
	float swell = 0.5 + 0.5 * sin(uv_iso.x * 36.0 + uv_iso.y * 54.0 + wave_warp - TIME * 1.15);
	float crest_ridge = smoothstep(0.80, 0.99, swell) * smoothstep(0.42, 0.85, c_a) * (0.28 + 0.62 * deep);
	float sun_band = smoothstep(0.68, 0.98, 0.5 + 0.5 * sin(uv_iso.x * 11.0 + uv_iso.y * 7.0 + wave_warp * 0.7 - TIME * 0.35));
	float glint = smoothstep(0.76, 0.96, c_a * c_b * 1.48) * (0.45 + 0.55 * shallow) * (0.50 + 0.75 * sun_band);

	// Rolling animated shoreline white surf foam + crisp wet-edge crest
	float surf_phase = sin(shore * 20.0 + (uv_iso.x * 18.0 - uv_iso.y * 28.0) + TIME * 2.25);
	float rolling_foam = smoothstep(0.32, 0.88, shore) * smoothstep(0.28, 0.88, surf_phase);
	float edge_crest = smoothstep(0.32, 0.52, m.a) * (1.0 - smoothstep(0.60, 0.92, m.a));
	float foam = clamp(rolling_foam * 0.72 + edge_crest * 0.58, 0.0, 1.0);

	vec3 caustic_col = mix(vec3(0.28, 0.76, 0.86), vec3(0.52, 0.92, 0.90), shallow);
	vec3 deep_swell_col = vec3(0.04, 0.14, 0.25);
	vec3 foam_col = vec3(0.88, 0.96, 0.98);
	vec3 glint_col = vec3(0.95, 0.99, 1.0);

	vec3 out_rgb = caustic_col;
	float out_a = 0.0;

	// Subtle deep-ocean swell shadow/highlight + crest rim
	float deep_amt = deep * smoothstep(0.45, 0.95, swell) * 0.11;
	out_rgb = mix(out_rgb, deep_swell_col, deep_amt * 2.2);
	out_a += deep_amt;
	out_rgb = mix(out_rgb, vec3(0.54, 0.88, 0.96), crest_ridge * 0.38);
	out_a += crest_ridge * 0.09;

	// Turquoise shallow & river caustics
	float caus_amt = caustics * (0.10 + 0.18 * shallow);
	out_rgb = mix(out_rgb, caustic_col, caus_amt * 3.0);
	out_a += caus_amt;

	// Sparkling sunlight glints + gentle warm shimmer
	out_rgb = mix(out_rgb, glint_col, glint * 0.85);
	out_a += glint * 0.32;
	out_a += sun_band * c_b * deep * 0.035;

	// Rolling white shoreline surf foam
	out_rgb = mix(out_rgb, foam_col, foam * 0.92);
	out_a += foam * 0.48;

	COLOR = vec4(out_rgb, clamp(out_a * water_a * shimmer_strength, 0.0, 0.72));
}
