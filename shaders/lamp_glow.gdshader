// A lit car lamp: the light comes from bulbs inside the housing, so it is
// brightest around them and fades toward the edge of the lens, where the
// original lamp texture still shows through the translucent cover.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec3 lamp_color : source_color = vec3(0.8, 0.4, 0.05);
uniform vec3 core_color : source_color = vec3(1.0, 0.7, 0.25);
uniform float energy = 1.0;
// 0..1, ramped up when a lamp is switched on, like a warming filament.
uniform float warm = 1.0;
// Bulb positions in model space.
uniform vec3 bulbs[4];
uniform float radius = 0.2;
// How much the lit cover hides the lens texture far from the bulb.
uniform float edge_alpha = 0.4;

varying vec3 model_position;

void vertex() {
	model_position = VERTEX;
}

void fragment() {
	float nearest = 100.0;
	for (int i = 0; i < 4; i++) {
		nearest = min(nearest, distance(model_position, bulbs[i]));
	}
	float k = exp(-pow(nearest / radius, 2.0) * 1.6);
	// Faint ribbing of the lens.
	float ribs = 0.93 + 0.07 * sin(model_position.x * 230.0) * sin(model_position.y * 230.0);
	float edge = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	ALBEDO = mix(lamp_color, core_color, k * k * 0.85) * energy * ribs;
	ALPHA = mix(edge_alpha, 0.90, k) * (1.0 - 0.25 * edge) * warm;
}
