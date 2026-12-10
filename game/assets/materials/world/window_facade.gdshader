shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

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
// When 1, INSTANCE_CUSTOM.x selects one of the four facade window presets
// (warm, cool, dark, shopfront), so a whole city cell uses one batch and one
// material instead of four MultiMeshes.
uniform float variant_mode = 0.0;

// Driven by WorldClock: interior lights dim through dawn and switch back on
// at dusk without rebuilding the shared material.
global uniform float world_window_glow : hint_range(0.0, 1.0) = 1.0;

varying vec3 instance_origin;
varying vec4 instance_custom_v;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	// MODEL_MATRIX includes the MultiMesh instance transform, so every window
	// gets a stable seed without per-instance vertex data.
	instance_origin = MODEL_MATRIX[3].xyz;
	instance_custom_v = INSTANCE_CUSTOM;
}

void fragment() {
	// Per-instance facade presets. Colours are the sRGB variants converted to
	// linear so they match the values a source_color uniform produces.
	float variant = variant_mode * instance_custom_v.x;
	vec3 pane_color_v = pane_color;
	float pane_energy_v = pane_energy;
	float blind_strength_v = blinds_strength;
	float shopfront_v = shopfront;
	float frame_width_v = frame_width;
	if (variant_mode > 0.5) {
		if (variant < 0.5) {
			pane_color_v = vec3(1.0, 0.683, 0.348);
			pane_energy_v = 1.35;
			blind_strength_v = 0.60;
			shopfront_v = 0.0;
		} else if (variant < 1.5) {
			pane_color_v = vec3(0.392, 0.686, 1.0);
			pane_energy_v = 1.15;
			blind_strength_v = 0.52;
			shopfront_v = 0.0;
		} else if (variant < 2.5) {
			pane_color_v = vec3(0.0040, 0.0090, 0.0176);
			pane_energy_v = 0.02;
			blind_strength_v = 0.30;
			shopfront_v = 0.0;
		} else {
			pane_color_v = vec3(1.0, 0.630, 0.323);
			pane_energy_v = 0.68;
			blind_strength_v = 0.0;
			shopfront_v = 1.0;
			frame_width_v = 0.038;
		}
	}

	vec2 uv = UV;
	float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	float frame = 1.0 - smoothstep(frame_width_v, frame_width_v + 0.018, edge);

	float mullion = 0.0;
	if (shopfront_v < 0.5) {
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
	float kick = shopfront_v * (1.0 - smoothstep(0.10, 0.13, uv.y));
	frame = max(frame, kick);
	float pane = (1.0 - frame) * (1.0 - mullion);

	float seed = hash21(instance_origin.xz * 0.37 + vec2(instance_origin.y * 0.11));
	float brightness = mix(0.50, 1.0, seed) * night_variation;
	float blind_height = mix(0.20, 0.84, hash21(instance_origin.xz * 1.7 + 9.1));
	float slats = smoothstep(0.42, 0.58, fract(uv.y * 30.0));
	float blinds = (
		1.0 - smoothstep(blind_height - 0.015, blind_height + 0.015, uv.y)
	) * slats * blind_strength_v * (1.0 - shopfront_v);
	float ceiling = smoothstep(0.55, 1.0, uv.y) * 0.24;
	float curtain = (
		smoothstep(0.05, 0.5, abs(uv.x - 0.5))
		* 0.16
		* step(0.55, seed)
	);
	float interior = max(0.0, 0.58 + ceiling - curtain) * brightness;
	// A soft display shelf breaks the flat lit panel on trading shopfronts.
	float shelf = shopfront_v * (
		smoothstep(0.30, 0.36, uv.y) * (1.0 - smoothstep(0.42, 0.48, uv.y))
	);
	vec3 interior_color = pane_color_v * interior * (
		1.0 - shopfront_v * 0.35 + shelf * 0.9
	);
	float emission = pane * pane_energy_v * (1.0 - blinds * 0.78);
	// By day the glass is mostly reflection, not interior light. A few rooms
	// keep a faint glow; the rest read as dark panes under the sky.
	float day_floor = mix(0.035, 0.07, 1.0 - shopfront_v);
	// Shop lighting follows trading hours: dark glazing through the day, full
	// warm display light after dusk. Residential rooms keep their faint day glow.
	float shop_energy = mix(
		0.015, 1.0, smoothstep(0.25, 0.85, world_window_glow)
	);
	float energy_scale = mix(day_floor, 1.0, world_window_glow);
	energy_scale = mix(energy_scale, shop_energy, shopfront_v);
	// A few shops trade with the lights on through the day. Hashing the bay
	// keeps the same window lit while its neighbours stay dark glass.
	energy_scale = max(energy_scale, shopfront_v * step(0.84, seed) * 0.14);
	emission *= energy_scale;

	// Glass is not a black hole in daylight. Upper panes pick up a faint cool
	// sky sheen; shopfronts reflect more of the street and read as glazing.
	vec3 glass = mix(
		vec3(0.022, 0.030, 0.042),
		vec3(0.032, 0.041, 0.055),
		shopfront_v
	);
	ALBEDO = mix(frame_color, glass, pane);
	METALLIC = mix(0.0, mix(0.18, 0.40, shopfront_v), pane);
	ROUGHNESS = mix(0.58, mix(0.16, 0.12, shopfront_v), pane);
	// Shop ceilings are usually lit during trading hours; a small warm fill
	// keeps the glazing from reading as flat grey in daylight.
	float shop_day = pane * shopfront_v * (1.0 - world_window_glow);
	EMISSION = interior_color * emission;
	EMISSION += shop_day * pane_color_v * 0.006;
	EMISSION += pane * glass * (1.0 - world_window_glow) * 0.10;
	AO = mix(0.58, 1.0, pane);
	AO_LIGHT_AFFECT = 0.30;
}
