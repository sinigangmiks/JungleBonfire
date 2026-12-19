shader_type canvas_item;

// Subtle drifting NW->SE cloud shadows across the 5120x5120 continent.
// Zero screen copies; keeps sunlit landscapes vivid (alpha capped at 0.13!).
uniform float cloud_strength = 1.0;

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
	vec2 drift = vec2(TIME * 0.011, TIME * 0.0065);
	vec2 p = (UV + drift) * 6.5;
	float n = vnoise(p) * 0.58;
	n += vnoise(p * 2.15 + vec2(13.7, -8.3) + drift * 0.8) * 0.28;
	n += vnoise(p * 4.30 + vec2(-5.2, 21.1)) * 0.14;
	float cloud = smoothstep(0.50, 0.80, n);
	float alpha = cloud * 0.13 * clamp(cloud_strength, 0.0, 1.0);
	COLOR = vec4(0.06, 0.10, 0.19, alpha);
}
