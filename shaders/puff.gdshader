shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Soft billboard puff for smoke and dust. It fades towards the road by height
// in the world, so it never has to read the depth buffer.

uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D sprite : source_color, filter_linear, repeat_disable;

varying float height;

void vertex() {
	mat4 facing = mat4(
		normalize(INV_VIEW_MATRIX[0]) * length(MODEL_MATRIX[0]),
		normalize(INV_VIEW_MATRIX[1]) * length(MODEL_MATRIX[1]),
		normalize(INV_VIEW_MATRIX[2]) * length(MODEL_MATRIX[2]),
		MODEL_MATRIX[3]);
	height = (facing * vec4(VERTEX, 1.0)).y;
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	ALBEDO = tint.rgb * COLOR.rgb;
	ALPHA = tint.a * COLOR.a * texture(sprite, UV).a * smoothstep(0.02, 0.6, height);
}
