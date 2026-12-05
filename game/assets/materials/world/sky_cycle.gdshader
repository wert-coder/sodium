shader_type sky;
render_mode use_debanding;

// Time-of-day sky: a tinted panorama carries the night city glow, while a
// procedural gradient, sun, moon, stars, and clouds take over through dawn and
// day. Weather drives cloud cover, desaturation, and lightning flashes.

uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_disable;
uniform float panorama_energy = 0.5;
uniform vec3 panorama_tint : source_color = vec3(1.0);
uniform float panorama_mix : hint_range(0.0, 1.0) = 0.9;
uniform vec3 zenith_color : source_color = vec3(0.015, 0.025, 0.065);
uniform vec3 horizon_color : source_color = vec3(0.09, 0.10, 0.16);
uniform vec3 ground_color : source_color = vec3(0.012, 0.012, 0.018);
uniform vec3 sun_color : source_color = vec3(1.0, 0.85, 0.68);
uniform vec3 sun_direction = vec3(0.0, -1.0, 0.0);
uniform float sun_energy = 0.0;
uniform vec3 moon_direction = vec3(0.0, 1.0, 0.0);
uniform float moon_energy = 0.0;
uniform float night_amount = 1.0;
uniform float star_amount = 1.0;
uniform float cloud_amount = 0.25;
uniform vec3 cloud_color : source_color = vec3(0.55, 0.60, 0.70);
uniform float flash = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	vec2 eased = local * local * (3.0 - 2.0 * local);
	float a = hash21(cell);
	float b = hash21(cell + vec2(1.0, 0.0));
	float c = hash21(cell + vec2(0.0, 1.0));
	float d = hash21(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, eased.x), mix(c, d, eased.x), eased.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float amplitude = 0.55;
	for (int octave = 0; octave < 5; octave++) {
		total += value_noise(p) * amplitude;
		p = p * 2.03 + vec2(17.7, 9.2);
		amplitude *= 0.48;
	}
	return total;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);

	// Panorama is equirectangular: longitude wraps at +/-PI, latitude runs from
	// the zenith to the nadir. The city HDRI gives the night sky its glow.
	float longitude = atan(dir.z, dir.x) / 6.2831853 + 0.5;
	float latitude = acos(clamp(dir.y, -1.0, 1.0)) / 3.14159265;
	vec3 pano = textureLod(panorama, vec2(longitude, latitude), 0.0).rgb;
	pano = pano * panorama_energy * panorama_tint;

	vec3 gradient = mix(horizon_color, zenith_color, pow(up, 0.55));
	if (dir.y < 0.0) {
		gradient = mix(horizon_color, ground_color, clamp(-dir.y * 3.5, 0.0, 1.0));
	}
	// The panorama is a city photograph. Keep it above the skyline band so a
	// player standing at the city edge sees open sky and hills rather than a
	// second, ghost city pasted on the horizon.
	float pano_weight = panorama_mix * smoothstep(0.30, 0.68, dir.y);
	vec3 color = mix(gradient, pano, pano_weight);

	// Sun disc and atmospheric glow.
	float sun_dot = clamp(dot(dir, normalize(sun_direction)), 0.0, 1.0);
	float disc = smoothstep(0.99955, 0.99992, sun_dot);
	float glow = pow(sun_dot, 96.0) * 0.32 + pow(sun_dot, 9.0) * 0.055;
	color += sun_color * sun_energy * (disc * 9.0 + glow);

	// Moon: a smaller, cooler disc on the opposite side of the sky.
	float moon_dot = clamp(dot(dir, normalize(moon_direction)), 0.0, 1.0);
	float moon_disc = smoothstep(0.99980, 0.99996, moon_dot);
	color += vec3(0.72, 0.82, 1.0) * moon_energy * (moon_disc * 4.0 + pow(moon_dot, 180.0) * 0.18);

	// Stars fade in with night and disappear under cloud cover.
	vec3 star_cell = floor(dir * 740.0);
	float star_seed = hash31(star_cell);
	float star = step(0.9965, star_seed);
	star *= 0.55 + 0.45 * sin(TIME * (0.7 + star_seed) + star_seed * 30.0);
	star *= smoothstep(0.0, 0.22, dir.y) * star_amount * night_amount;
	star *= 1.0 - cloud_amount * 0.75;
	color += vec3(0.72, 0.80, 1.0) * star * 0.55;

	// Layered cloud deck. The projection stretches layers toward the horizon,
	// which reads like a real overcast sky without a texture.
	if (dir.y > 0.004) {
		vec2 cloud_uv = dir.xz / (dir.y + 0.10);
		float cloud = fbm(cloud_uv * 0.62 + vec2(TIME * 0.0012, TIME * 0.0007));
		cloud += fbm(cloud_uv * 1.7 + vec2(31.0, 7.0)) * 0.35;
		float cover = smoothstep(0.62 - cloud_amount * 0.26, 0.92, cloud);
		float horizon_fade = smoothstep(0.0, 0.15, dir.y);
		color = mix(color, cloud_color, cover * cloud_amount * horizon_fade);
	}

	// Lightning lifts the whole dome, with a brighter flash inside the clouds.
	color += vec3(flash) * (0.55 + cloud_amount * 0.9);

	COLOR = color;
}
