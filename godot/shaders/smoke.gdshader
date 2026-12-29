shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.85, 0.85, 0.86);
void vertex(){
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz),0,0,0), vec4(0,length(MODEL_MATRIX[1].xyz),0,0), vec4(0,0,length(MODEL_MATRIX[2].xyz),0), vec4(0,0,0,1));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment(){
	vec2 p = UV - 0.5;
	float d = length(p) * 2.0;
	float n = fbm(UV * 4.0 + COLOR.g * 10.0);
	float a = (1.0 - smoothstep(0.3, 1.0, d + (n - 0.5) * 0.6)) * COLOR.a;
	ALBEDO = tint * (0.85 + 0.3 * n);
	ALPHA = a * 0.75;
}
