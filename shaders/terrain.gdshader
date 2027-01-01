shader_type spatial;
// Ground beside the road: sand, dry grass, rock and roadside gravel blended
// by world position, height and slope.
render_mode cull_back;

uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;
uniform vec3 grass_tint : source_color = vec3(0.26, 0.46, 0.20);
uniform vec3 rock_color : source_color = vec3(0.45, 0.36, 0.29);

varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	// The pattern repeats every 840 m in z, like the terrain itself.
	vec2 ground = vec2(world.x, mod(world.z, 840.0));
	vec3 base = texture(sand, ground / 12.0).rgb;
	float detail = texture(variation, ground / 7.0).r;
	float patches = texture(variation, ground / 84.0).r;
	float away = abs(world.x);
	vec3 color = base * (0.86 + 0.28 * detail);

	float grass = clamp(smoothstep(0.30, 0.55, patches) + 0.55, 0.0, 1.0) * smoothstep(8.6, 12.0, away) * (1.0 - smoothstep(55.0, 130.0, away) * 0.55);
	color = mix(color, grass_tint * (0.7 + 0.65 * detail), grass * 0.88);

	float slope = 1.0 - normalize(world_normal).y;
	float rock = clamp(smoothstep(0.04, 0.16, slope) + smoothstep(14.0, 30.0, world.y), 0.0, 1.0);
	float strata = texture(variation, vec2(world.y / 9.0, patches)).r;
	color = mix(color, rock_color * (0.65 + 0.45 * strata + 0.25 * detail), rock);

	float gravel = 1.0 - smoothstep(9.0, 10.6, away);
	color = mix(color, vec3(dot(base, vec3(0.3, 0.55, 0.15))) * (0.35 + 0.8 * detail), gravel * 0.75);

	ALBEDO = color;
	ROUGHNESS = 1.0;
	SPECULAR = 0.08;
}
