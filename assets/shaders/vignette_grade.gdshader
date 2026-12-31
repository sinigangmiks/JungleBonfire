shader_type canvas_item;

// Zero-screen-copy cinematic edge vignette + unified weather/era color grade + Atlas parchment edge tone.
uniform float vignette_strength = 0.30;
uniform vec4 grade_tint = vec4(1.0, 1.0, 1.0, 0.0);
uniform float era_warmth = 0.0;
uniform float parchment_mix = 0.0;

void fragment() {
	float pm = clamp(parchment_mix, 0.0, 1.0);
	if (vignette_strength <= 0.01 && grade_tint.a <= 0.005 && pm <= 0.005) {
		discard;
	}
	vec2 centered = UV - vec2(0.5, 0.5);
	float aspect_dist = length(centered * vec2(1.18, 1.0));
	float vig = smoothstep(0.36, 0.88, aspect_dist) * clamp(vignette_strength, 0.0, 0.65);

	// Era warmth shifts subtle warm-top / cool-bottom balance (-1.0 cool .. +1.0 warm)
	float w = clamp(era_warmth, -1.0, 1.0);
	vec3 base_top = vec3(1.00, 0.85, 0.54);
	vec3 base_bot = vec3(0.06, 0.045, 0.035);
	vec3 warm_top = mix(base_top, vec3(1.0, 0.78, 0.40), max(w, 0.0));
	warm_top = mix(warm_top, vec3(0.64, 0.78, 0.96), max(-w, 0.0));
	vec3 cool_bot = mix(base_bot, vec3(0.14, 0.08, 0.045), max(w, 0.0));
	cool_bot = mix(cool_bot, vec3(0.03, 0.055, 0.14), max(-w, 0.0));
	vec3 vig_col = mix(vec3(0.055, 0.040, 0.030), vec3(0.18, 0.12, 0.065), pm);

	// Subtle aged parchment rim wash when at Atlas zoom
	float parch_rim = smoothstep(0.42, 0.92, aspect_dist) * pm * 0.24;
	vec3 parch_col = vec3(0.76, 0.64, 0.44);
	float parch_outer = smoothstep(0.66, 1.02, aspect_dist) * pm * 0.22;

	float top_a = (1.0 - smoothstep(0.0, 0.38, UV.y)) * clamp(0.035 + w * 0.022, 0.014, 0.062);
	float bot_a = smoothstep(0.66, 1.0, UV.y) * clamp(0.055 - w * 0.016, 0.028, 0.078);

	// Unified global weather + era color-grade tint (zero screen copies)
	float grade_a = clamp(grade_tint.a, 0.0, 0.28) * (1.0 - pm * 0.45);
	vec3 grade_col = clamp(grade_tint.rgb, vec3(0.0), vec3(1.0));

	float sum_a = vig + parch_outer + parch_rim + top_a + bot_a + grade_a;
	if (sum_a <= 0.002) {
		discard;
	}
	float total_a = clamp(sum_a, 0.0, 0.66);

	vec3 col = (vig_col * (vig + parch_outer) + parch_col * parch_rim + warm_top * top_a + cool_bot * bot_a + grade_col * grade_a) / sum_a;
	COLOR = vec4(col, total_a);
}
