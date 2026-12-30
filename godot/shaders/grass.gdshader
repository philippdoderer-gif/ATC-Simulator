// Instanced grass tufts: wind sway, colour variation from noise, translucency (subsurface + backlight).
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 base : source_color = vec3(0.30, 0.42, 0.16);
uniform vec3 dry : source_color = vec3(0.55, 0.52, 0.30);
uniform float wind = 1.0;
uniform float wet = 0.0;
uniform float fade_start = 500.0;
uniform float fade_end = 1100.0;
varying vec3 wp;
varying float tip;
void vertex() {
	tip = UV.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = dot(w.xz, vec2(0.11, 0.07));
	float gust = vn(w.xz * 0.02 + TIME * vec2(0.15, 0.05));
	float sway = (sin(TIME * 1.7 + ph) * 0.5 + 0.5) * (0.4 + gust) * wind * tip * tip;
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * vec3(0.18, 0.0, 0.10)) * sway;
	// shrink into the ground with distance so tufts disappear without popping
	float d = length(w - CAMERA_POSITION_WORLD);
	VERTEX.y *= 1.0 - smoothstep(fade_start, fade_end, d);
	wp = w;
}
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;   // blades are lit the same from both sides
	float n = fbm(wp.xz * 0.03);
	vec3 c = mix(base, dry, smoothstep(0.45, 0.75, n)) * (0.85 + 0.3 * h21(floor(wp.xz * 2.0)));
	c *= mix(0.6, 1.0, tip);               // self-shadowing toward the root
	ALBEDO = c * (1.0 - 0.3 * wet);
	ROUGHNESS = mix(0.85, 0.45, wet);
	SPECULAR = 0.3;
	AO = mix(0.6, 1.0, tip);
	AO_LIGHT_AFFECT = 0.5;
	SSS_STRENGTH = 0.35;
	BACKLIGHT = c * 0.6;
}
