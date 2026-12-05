shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Procedural window unit for the city facades. One box per window still gives
// real depth against the wall; this shader adds the recessed frame, mullions,
// blinds, and a varied interior glow without adding geometry.

uniform vec3 pane_color : source_color = vec3(1.0, 0.78, 0.52);
uniform float pane_energy = 1.4;
uniform vec3 frame_color : source_color = vec3(0.13, 0.14, 0.16);
uniform float frame_width = 0.075;
uniform float blinds_strength = 0.55;
uniform float shopfront = 0.0;
uniform float night_variation = 1.0;

// Driven by WorldClock: interior lights dim through dawn and switch back on
// at dusk without rebuilding the shared material.
global uniform float world_window_glow : hint_range(0.0, 1.0) = 1.0;

varying vec3 instance_origin;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	// MODEL_MATRIX includes the MultiMesh instance transform, so every window
	// gets a stable seed without per-instance vertex data.
	instance_origin = MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec2 uv = UV;
	float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float frame = 1.0 - smoothstep(frame_width, frame_width + 0.018, edge);

	float mullion = 0.0;
	if (shopfront < 0.5) {
		mullion = max(
			1.0 - smoothstep(0.012, 0.030, abs(uv.x - 0.5)),
			1.0 - smoothstep(0.008, 0.020, abs(uv.y - 0.72))
		);
	} else {
		// Shopfronts get a centre mullion, a transom, and a dark kickplate so
		// each bay reads as glazing instead of one flat lit panel.
		mullion = max(
			1.0 - smoothstep(0.008, 0.020, abs(uv.x - 0.5)),
			1.0 - smoothstep(0.006, 0.016, abs(uv.y - 0.78))
		);
	}
	float kick = shopfront * (1.0 - smoothstep(0.10, 0.13, uv.y));
	frame = max(frame, kick);
	float pane = (1.0 - frame) * (1.0 - mullion);

	float seed = hash21(instance_origin.xz * 0.37 + vec2(instance_origin.y * 0.11));
	float brightness = mix(0.50, 1.0, seed) * night_variation;
	float blind_height = mix(0.20, 0.84, hash21(instance_origin.xz * 1.7 + 9.1));
	float slats = smoothstep(0.42, 0.58, fract(uv.y * 30.0));
	float blinds = (
		1.0 - smoothstep(blind_height - 0.015, blind_height + 0.015, uv.y)
	) * slats * blinds_strength * (1.0 - shopfront);
	float ceiling = smoothstep(0.55, 1.0, uv.y) * 0.24;
	float curtain = (
		smoothstep(0.05, 0.5, abs(uv.x - 0.5))
		* 0.16
		* step(0.55, seed)
	);
	float interior = max(0.0, 0.58 + ceiling - curtain) * brightness;
	vec3 interior_color = pane_color * interior;
	float emission = pane * pane_energy * (1.0 - blinds * 0.78);
	// By day the glass is mostly reflection, not interior light. A few rooms
	// keep a faint glow; the rest read as dark panes under the sky.
	float day_floor = mix(0.035, 0.07, 1.0 - shopfront);
	emission *= mix(day_floor, 1.0, world_window_glow);

	// Glass is not a black hole in daylight. Upper panes pick up a faint cool
	// sky sheen; shopfronts reflect more of the street and read as glazing.
	vec3 glass = mix(
		vec3(0.022, 0.030, 0.042),
		vec3(0.032, 0.041, 0.055),
		shopfront
	);
	ALBEDO = mix(frame_color, glass, pane);
	METALLIC = mix(0.0, mix(0.18, 0.40, shopfront), pane);
	ROUGHNESS = mix(0.58, mix(0.16, 0.12, shopfront), pane);
	// Shop ceilings are usually lit during trading hours; a small warm fill
	// keeps the glazing from reading as flat grey in daylight.
	float shop_day = pane * shopfront * (1.0 - world_window_glow);
	EMISSION = interior_color * emission;
	EMISSION += shop_day * pane_color * 0.018;
	EMISSION += pane * glass * (1.0 - world_window_glow) * 0.10;
	AO = mix(0.58, 1.0, pane);
	AO_LIGHT_AFFECT = 0.30;
}
