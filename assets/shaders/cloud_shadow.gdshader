shader_type canvas_item;

// Subtle drifting NW->SE cloud shadows across the continent.
// Zero screen copies; keeps sunlit landscapes vivid (alpha capped ~0.14!).
uniform float cloud_strength = 1.0;
uniform vec2 parallax_off = vec2(0.0, 0.0);
uniform vec2 wind_vec = vec2(0.013, 0.0075);
uniform float cloud_density = 0.50;
uniform float world_scale = 1.0;
uniform vec2 map_aspect = vec2(2.0, 1.0);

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
	float cs = clamp(cloud_strength, 0.0, 1.0);
	if (cs <= 0.005) {
		discard;
	}
	vec2 drift = TIME * wind_vec;
	vec2 p = (UV * map_aspect + drift + parallax_off) * (3.4 * clamp(world_scale, 0.45, 1.5));
	// Single cheap value-noise pass for mobile fill-rate budgets + subtle crisp rim
	float n = vnoise(p);
	float cd = clamp(cloud_density, 0.15, 0.90);
	float cloud = smoothstep(cd, cd + 0.28, n);
	float rim = smoothstep(cd - 0.04, cd + 0.03, n) * (1.0 - smoothstep(cd + 0.03, cd + 0.12, n));
	float alpha = (cloud * 0.135 + rim * 0.036) * cs;
	if (alpha <= 0.002) {
		discard;
	}
	vec3 col = mix(vec3(0.05, 0.09, 0.19), vec3(0.95, 0.90, 0.78), clamp(rim * 0.85, 0.0, 1.0));
	COLOR = vec4(col, alpha);
}
