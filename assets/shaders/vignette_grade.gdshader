shader_type canvas_item;

// Zero-screen-copy cinematic edge vignette + unified weather/era color grade.
uniform float vignette_strength = 0.30;
uniform vec4 grade_tint = vec4(1.0, 1.0, 1.0, 0.0);
uniform float era_warmth = 0.0;

void fragment() {
	if (vignette_strength <= 0.01 && grade_tint.a <= 0.005) {
		discard;
	}
	vec2 centered = UV - vec2(0.5, 0.5);
	float aspect_dist = length(centered * vec2(1.18, 1.0));
	float vig = smoothstep(0.36, 0.88, aspect_dist) * clamp(vignette_strength, 0.0, 0.65);

	// Era warmth shifts subtle warm-top / cool-bottom balance (-1.0 cool .. +1.0 warm)
	float w = clamp(era_warmth, -1.0, 1.0);
	vec3 base_top = vec3(0.98, 0.84, 0.56);
	vec3 base_bot = vec3(0.04, 0.07, 0.14);
	vec3 warm_top = mix(base_top, vec3(1.0, 0.78, 0.42), max(w, 0.0));
	warm_top = mix(warm_top, vec3(0.62, 0.78, 0.98), max(-w, 0.0));
	vec3 cool_bot = mix(base_bot, vec3(0.16, 0.09, 0.05), max(w, 0.0));
	cool_bot = mix(cool_bot, vec3(0.02, 0.06, 0.18), max(-w, 0.0));
	vec3 vig_col = vec3(0.03, 0.05, 0.09);

	float top_a = (1.0 - smoothstep(0.0, 0.38, UV.y)) * clamp(0.035 + w * 0.022, 0.014, 0.062);
	float bot_a = smoothstep(0.66, 1.0, UV.y) * clamp(0.055 - w * 0.016, 0.028, 0.078);

	// Unified global weather + era color-grade tint (zero screen copies)
	float grade_a = clamp(grade_tint.a, 0.0, 0.28);
	vec3 grade_col = clamp(grade_tint.rgb, vec3(0.0), vec3(1.0));

	float sum_a = vig + top_a + bot_a + grade_a;
	float total_a = clamp(sum_a, 0.0, 0.62);

	vec3 col = vig_col;
	if (sum_a > 0.001) {
		col = (vig_col * vig + warm_top * top_a + cool_bot * bot_a + grade_col * grade_a) / sum_a;
	}
	COLOR = vec4(col, total_a);
}
