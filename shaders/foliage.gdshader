shader_type spatial;
// Grass tufts and bushes: cut-out cards that sway a little in the wind.
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D leaves : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.04;

void vertex() {
	float phase = MODEL_MATRIX[3].z + INSTANCE_CUSTOM.x + float(INSTANCE_ID) * 0.73;
	float bend = (1.0 - UV.y) * sway;
	VERTEX.x += sin(TIME * 1.7 + phase) * bend;
	VERTEX.z += cos(TIME * 1.3 + phase) * bend * 0.6;
	// Lit like the ground, so no card turns black.
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec4 texel = texture(leaves, UV);
	ALBEDO = texel.rgb * COLOR.rgb * (0.7 + 0.45 * (1.0 - UV.y));
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = 1.0;
	// Both faces of a card are lit the same way.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
