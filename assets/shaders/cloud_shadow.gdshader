shader_type canvas_item;

// Subtle drifting NW->SE cloud shadows across the 5120x5120 continent.
// Zero screen copies; keeps sunlit landscapes vivid (alpha capped at 0.13!).
uniform float cloud_strength = 1.0;
uniform vec2 parallax_off = vec2(0.0, 0.0);
uniform vec2 wind_vec = vec2(0.013, 0.0075);
uniform float cloud_density = 0.50;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 drift = TIME * wind_vec;
	vec2 p = (UV + drift + parallax_off) * 6.5;
	float n = vnoise(p) * 0.58;
	n += vnoise(p * 2.15 + vec2(13.7, -8.3) + drift * 0.8) * 0.28;
	n += vnoise(p * 4.30 + vec2(-5.2, 21.1)) * 0.14;
	float cd = clamp(cloud_density, 0.15, 0.90);
	float cloud = smoothstep(cd, cd + 0.30, n);
	float rim = smoothstep(cd - 0.04, cd + 0.04, n) * (1.0 - smoothstep(cd + 0.04, cd + 0.14, n));
	float alpha = (cloud * 0.145 + rim * 0.035) * clamp(cloud_strength, 0.0, 1.0);
	vec3 col = mix(vec3(0.05, 0.09, 0.19), vec3(0.95, 0.90, 0.78), clamp(rim * 0.8, 0.0, 1.0));
	COLOR = vec4(col, alpha);
}
