shader_type canvas_item;

// Zero-screen-copy GLES3 animated water shimmer, caustics, swells & rolling shoreline foam.
// water_mask_tex (320x320 RGBA8): R=shallow/river, G=deep, B=shore_proximity, A=water mask.
uniform sampler2D water_mask_tex : filter_linear, repeat_disable;
uniform sampler2D caustic_tex : filter_linear, repeat_enable;
uniform float caustic_scale = 110.0;
uniform float shimmer_strength = 1.0;

void fragment() {
	vec4 m = texture(water_mask_tex, UV);
	float water_a = smoothstep(0.35, 0.72, m.a);
	if (water_a <= 0.004) {
		COLOR = vec4(0.0);
	} else {
		float shallow = clamp(m.r, 0.0, 1.0);
		float deep = clamp(m.g, 0.0, 1.0);
		float shore = clamp(m.b, 0.0, 1.0);

		// Dual counter-scrolling caustic layers (GLES3 Compatibility safe)
		vec2 uv_a = UV * caustic_scale + vec2(TIME * 0.045, TIME * 0.028);
		vec2 uv_b = UV * (caustic_scale * 0.72) + vec2(-TIME * 0.031, TIME * 0.038);
		float c_a = dot(texture(caustic_tex, uv_a).rgb, vec3(0.25, 0.55, 0.20));
		float c_b = dot(texture(caustic_tex, uv_b).rgb, vec3(0.25, 0.55, 0.20));
		float caustics = smoothstep(0.52, 0.92, (c_a + c_b) * 0.55);

		// Analytical soft ocean swells + 3D layered crest highlights + diagonal sun-glint sweep
		float swell = 0.5 + 0.5 * sin(UV.x * 165.0 + UV.y * 92.0 - TIME * 1.15 + sin(UV.y * 220.0 + TIME * 0.6) * 0.9);
		float crest_ridge = smoothstep(0.76, 0.98, swell) * (0.30 + 0.70 * deep);
		float sun_band = smoothstep(0.72, 0.98, sin(UV.x * 38.0 - UV.y * 24.0 - TIME * 0.42));
		float glint_wave = sin(UV.x * 420.0 - TIME * 2.1 + UV.y * 260.0) * sin(UV.y * 380.0 + TIME * 1.7 - UV.x * 140.0);
		float glint = smoothstep(0.80, 0.98, glint_wave) * (0.45 + 0.55 * shallow) * (0.55 + 0.85 * sun_band);

		// Rolling animated shoreline white surf foam + crisp wet-edge crest
		float wobble = sin(UV.x * 260.0 + UV.y * 210.0 + TIME * 0.9) * 0.14;
		float surf_phase = sin((shore + wobble) * 20.0 + TIME * 2.25);
		float rolling_foam = smoothstep(0.32, 0.88, shore) * smoothstep(0.28, 0.88, surf_phase);
		float edge_crest = smoothstep(0.32, 0.52, m.a) * (1.0 - smoothstep(0.60, 0.92, m.a));
		float foam = clamp(rolling_foam * 0.72 + edge_crest * 0.58, 0.0, 1.0);

		vec3 caustic_col = mix(vec3(0.28, 0.76, 0.86), vec3(0.52, 0.92, 0.90), shallow);
		vec3 deep_swell_col = vec3(0.04, 0.14, 0.25);
		vec3 foam_col = vec3(0.88, 0.96, 0.98);
		vec3 glint_col = vec3(0.95, 0.99, 1.0);

		vec3 out_rgb = caustic_col;
		float out_a = 0.0;

		// Subtle deep-ocean swell shadow/highlight + 3D crest rim
		float deep_amt = deep * smoothstep(0.45, 0.95, swell) * 0.16;
		out_rgb = mix(out_rgb, deep_swell_col, deep_amt * 2.4);
		out_a += deep_amt;
		out_rgb = mix(out_rgb, vec3(0.54, 0.88, 0.96), crest_ridge * 0.45);
		out_a += crest_ridge * 0.14;

		// Turquoise shallow & river caustics
		float caus_amt = caustics * (0.09 + 0.18 * shallow);
		out_rgb = mix(out_rgb, caustic_col, caus_amt * 3.0);
		out_a += caus_amt;

		// Sparkling sunlight glints + warm diagonal sun shimmer
		out_rgb = mix(out_rgb, glint_col, glint * 0.88);
		out_a += glint * 0.38;
		out_a += sun_band * deep * 0.06;

		// Rolling white shoreline surf foam
		out_rgb = mix(out_rgb, foam_col, foam * 0.92);
		out_a += foam * 0.48;

		COLOR = vec4(out_rgb, clamp(out_a * water_a * shimmer_strength, 0.0, 0.72));
	}
}
