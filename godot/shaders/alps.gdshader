// Distant Alps: rock / forest / snow by height and slope, own aerial perspective.
shader_type spatial;
render_mode fog_disabled;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 haze : source_color = vec3(0.66, 0.76, 0.88);
uniform float haze_amount = 0.55;
uniform float snow_line = 2050.0;
uniform float height_scale = 3350.0;
varying float h;
varying vec3 wn;
varying vec3 wp;
void vertex(){ h = COLOR.r * height_scale; wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);
	float n = fbm(wp.xz * 0.002);
	vec3 rock = mix(vec3(0.33, 0.32, 0.31), vec3(0.45, 0.43, 0.40), n);
	vec3 forest = vec3(0.10, 0.15, 0.09);
	vec3 c = mix(forest, rock, smoothstep(900.0, 1500.0, h + n * 300.0));
	c = mix(vec3(0.20, 0.25, 0.14), c, smoothstep(150.0, 500.0, h));
	float snow = smoothstep(snow_line - 150.0, snow_line + 200.0, h + n * 400.0) * (1.0 - smoothstep(0.55, 0.8, slope));
	c = mix(c, vec3(0.95, 0.96, 0.98), snow);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	// aerial perspective: blend to the sky colour; the lit haze is added as emission
	float a = clamp(haze_amount, 0.0, 1.0);
	ALBEDO *= (1.0 - a);
	EMISSION = haze * a;
}
