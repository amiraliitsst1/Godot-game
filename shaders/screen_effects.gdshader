shader_type spatial;
// One pass over the finished picture: speed blur at the edges of the screen
// (the car and the road ahead stay sharp) and light shafts from the sun.
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float blur = 0.0;
uniform float rays = 0.0;
uniform vec2 car_uv = vec2(0.5, 0.65);
uniform vec2 sun_uv = vec2(0.3, 0.2);
uniform vec3 ray_color : source_color = vec3(1.0, 0.86, 0.6);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	// Zero around the car and the middle of the road, full at the edges.
	float edge = smoothstep(0.30, 0.62, length((SCREEN_UV - vec2(0.5, 0.62)) * vec2(1.0, 1.15))) * blur;
	// Never on the player's car, wherever the camera shows it.
	edge *= smoothstep(0.20, 0.36, length((SCREEN_UV - car_uv) * vec2(1.0, 1.25)));
	float light = 0.0;
	if (rays > 0.001) {
		vec2 to_sun = sun_uv - SCREEN_UV;
		float reach = 1.0 - smoothstep(0.05, 0.85, length(to_sun * vec2(1.6, 1.0)));
		if (reach > 0.0) {
			// Only open sky near the sun sends light; cars and hills cut it.
			float jitter = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
			for (int i = 0; i < 20; i++) {
				vec2 at = SCREEN_UV + to_sun * ((float(i) + jitter) / 20.0);
				if (at.x > 0.0 && at.x < 1.0 && at.y > 0.0 && at.y < 1.0 && textureLod(depth, at, 0.0).r < 0.000001) {
					light += 1.0 - smoothstep(0.0, 0.3, length((at - sun_uv) * vec2(1.6, 1.0)));
				}
			}
			light = light / 20.0 * reach * rays;
		}
	}
	if (edge < 0.01 && light < 0.002) {
		discard;
	}
	vec3 color = textureLod(screen, SCREEN_UV, 0.0).rgb;
	if (edge >= 0.01) {
		vec2 step_uv = (SCREEN_UV - vec2(0.5, 0.45)) * edge * 0.016;
		// A shifting start per pixel hides the separate copies.
		float shift = fract(sin(dot(FRAGCOORD.xy, vec2(39.346, 11.135))) * 24634.6345);
		for (int i = 0; i < 7; i++) {
			color += textureLod(screen, SCREEN_UV - step_uv * (float(i) + shift) * 0.7, 0.0).rgb;
		}
		color /= 8.0;
	}
	ALBEDO = color + ray_color * light;
	ALPHA = 1.0;
}
