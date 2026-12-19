shader_type canvas_item;

// Zero-screen-copy cinematic edge vignette + subtle warm-top / cool-bottom tint.
uniform float vignette_strength = 0.30;

void fragment() {
	vec2 centered = UV - vec2(0.5, 0.5);
	float aspect_dist = length(centered * vec2(1.18, 1.0));
	float vig = smoothstep(0.36, 0.88, aspect_dist) * clamp(vignette_strength, 0.0, 0.65);

	// Pure alpha blend: subtle sunlit warm zenith vs cool grounded horizon edge
	vec3 warm_top = vec3(0.98, 0.84, 0.56);
	vec3 cool_bot = vec3(0.04, 0.07, 0.14);
	vec3 vig_col = vec3(0.03, 0.05, 0.09);

	float top_a = (1.0 - smoothstep(0.0, 0.38, UV.y)) * 0.035;
	float bot_a = smoothstep(0.66, 1.0, UV.y) * 0.055;
	float total_a = clamp(vig + top_a + bot_a, 0.0, 0.55);

	vec3 col = vig_col;
	if (total_a > 0.001) {
		col = (vig_col * vig + warm_top * top_a + cool_bot * bot_a) / (vig + top_a + bot_a);
	}
	COLOR = vec4(col, total_a);
}
