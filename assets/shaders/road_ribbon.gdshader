shader_type canvas_item;

// Living Realms v11.0.0 — Single-Draw-Call Textured Road Ribbon Shader (GLES3 safe, 0 screen reads).
// Atlas texture: res://assets/tiles/roads/v11_road_atlas.png (64x160 RGBA8, 5 horizontal seamless rows x 64x32):
//   row 0 = Ashveil, row 1 = Sylvan, row 2 = Ironkin, row 3 = Blight/Orcs/Ruins, row 4 = Humans
// Vertex COLOR packing:
//   COLOR.r = float(row_idx) * 0.2   (0.0, 0.2, 0.4, 0.6, 0.8)
//   COLOR.g = subtle brightness/grain multiplier (0.72..1.15; 1.0 = neutral)
//   COLOR.b = reserved (1.0)
//   COLOR.a = ribbon opacity (0.0..1.0 for smooth end-cap fade)
uniform sampler2D road_atlas : repeat_enable, filter_nearest;

void fragment() {
	float row_v = clamp(COLOR.r, 0.0, 0.8);
	// Inset UV.y slightly inside the 0.2 row slice so Nearest sampling never bleeds across rows.
	float local_v = clamp(UV.y, 0.02, 0.98) * 0.2;
	vec2 atlas_uv = vec2(UV.x, row_v + local_v);
	vec4 tex = texture(road_atlas, atlas_uv);
	float shade = clamp(COLOR.g, 0.72, 1.15);
	COLOR = vec4(tex.rgb * shade, tex.a * COLOR.a);
}
