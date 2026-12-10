shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Procedural shop sign: painted metal in daylight, internally lit lettering
// after dusk. One material per sign colour still batches cleanly because the
// letter pattern is seeded from the instance origin.

uniform vec3 sign_color : source_color = vec3(0.36, 0.12, 0.10);
uniform float frame_width = 0.055;
uniform float night_glow = 1.35;
// When 1, INSTANCE_CUSTOM.rgb carries the board colour, so every sign in a
// cell shares one material and one draw call.
uniform float use_instance_color = 0.0;

global uniform float world_window_glow : hint_range(0.0, 1.0) = 1.0;

varying vec3 instance_origin;
varying vec3 instance_tint;

float hash21(vec2 p) {
	p = fract(p * vec2(127.31, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void vertex() {
	instance_origin = MODEL_MATRIX[3].xyz;
	instance_tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 base_color = mix(sign_color, instance_tint, use_instance_color);
	vec2 uv = UV;
	float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float frame = 1.0 - smoothstep(frame_width, frame_width + 0.014, edge);

	// A row of abstract letter blocks across the middle of the board. The
	// seed varies per instance so every sign has a different rhythm.
	float seed = hash21(instance_origin.xz * 0.73 + vec2(instance_origin.y * 0.19));
	float count = mix(3.0, 6.0, seed);
	vec2 cell = vec2(uv.x * count, uv.y);
	float index = floor(cell.x);
	float local = fract(cell.x);
	float glyph = step(0.16, local) * step(local, 0.84);
	glyph *= step(0.30, uv.y) * step(uv.y, 0.70);
	glyph *= step(0.22, hash21(vec2(index, seed * 37.0)));
	float accent = step(0.86, hash21(vec2(index + 11.0, seed * 53.0)));

	vec3 paint = base_color * mix(0.72, 1.08, uv.y);
	vec3 lettering = mix(vec3(1.0, 0.93, 0.78), vec3(0.72, 0.88, 1.0), accent);
	// Lettering is painted on the board, so it reads in daylight as well as
	// glowing after dusk. Emission alone made every sign a blank coloured slab
	// until the windows lit.
	vec3 face = mix(paint, lettering, glyph * 0.92);
	ALBEDO = mix(face, vec3(0.035, 0.038, 0.044), frame);
	ROUGHNESS = mix(0.42, 0.66, frame);
	METALLIC = mix(0.18, 0.05, frame);
	EMISSION = mix(lettering * glyph * night_glow, vec3(0.0), frame);
	EMISSION *= mix(0.10, 1.0, world_window_glow);
	EMISSION += paint * (1.0 - world_window_glow) * 0.22;
}
