// Scratches, scuffs and bare primer around the impact places of CarDamage.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

uniform mat4 to_car;
uniform vec4 spots[10]; // xyz = place in car space, w = strength
uniform int spot_count = 0;

varying vec3 car_pos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	car_pos = (to_car * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float damage = 0.0;
	for (int i = 0; i < spot_count; i++) {
		float radius = 0.35 + 0.65 * spots[i].w;
		float falloff = 1.0 - smoothstep(0.35, 1.0, distance(car_pos, spots[i].xyz) / radius);
		damage = max(damage, falloff * (0.45 + 0.55 * spots[i].w));
	}
	if (damage <= 0.01) {
		discard;
	}
	// Thin streaks, mostly horizontal, like paint scraped by another car.
	float streak_noise = noise(car_pos * vec3(5.0, 70.0, 5.0));
	float streaks = (1.0 - smoothstep(0.008, 0.028, abs(streak_noise - 0.5)))
		* step(0.52, noise(car_pos * 6.0));
	float scuff = smoothstep(0.45, 0.95, noise(car_pos * 9.0));
	float primer = smoothstep(0.76, 0.8, noise(car_pos * 40.0)) * smoothstep(0.65, 0.95, damage);

	ALBEDO = mix(vec3(0.07, 0.07, 0.075), vec3(0.35, 0.34, 0.33), primer);
	ALPHA = clamp(max(streaks, max(scuff * 0.35, primer)) * damage * 1.1, 0.0, 0.95);
	ROUGHNESS = 0.75;
}
