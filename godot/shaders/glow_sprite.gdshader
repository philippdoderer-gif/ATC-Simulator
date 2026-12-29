// Additive light halo billboard (landing lights, strobes, runway lights seen far away).
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float intensity = 1.0;
void vertex(){
	float dist = length(MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD);
	float s = length(MODEL_MATRIX[0].xyz) * max(1.0, dist * 0.0012);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment(){
	float d = length(UV - 0.5) * 2.0;
	float g = exp(-d * d * 6.0) + 0.25 * exp(-d * 2.5);
	float rays = 0.15 * pow(max(1.0 - abs(UV.y - 0.5) * 30.0, 0.0), 2.0) * (1.0 - d);
	ALBEDO = color.rgb * (g + rays) * intensity * (1.0 - smoothstep(0.85, 1.0, d));
}
