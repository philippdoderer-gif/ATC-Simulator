// Forest canopy: bumpy dark-green crowns from world-space noise.
shader_type spatial;
render_mode diffuse_lambert_wrap;
#include "res://shaders/noise.gdshaderinc"
uniform float wet = 0.0;
varying vec3 wp;
varying vec3 wn;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; }
void fragment(){
	vec2 p = wp.xz;
	float crowns = vn(p * 0.22) * 0.6 + vn(p * 0.6) * 0.4;
	float mixk = fbm3(p * 0.004);
	vec3 conifer = vec3(0.07, 0.12, 0.06);
	vec3 broad = vec3(0.16, 0.20, 0.08);
	vec3 c = mix(conifer, broad, smoothstep(0.4, 0.7, mixk));
	c *= 0.65 + 0.7 * crowns;
	if (wn.y < 0.5) {
		// forest edge: trunks and shade
		c *= 0.55 + 0.25 * vn(vec2(p.x + p.y, wp.y) * vec2(0.8, 0.3));
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	float e = 0.6;
	float hx = vn((p + vec2(e, 0.0)) * 0.22) - vn((p - vec2(e, 0.0)) * 0.22);
	float hz = vn((p + vec2(0.0, e)) * 0.22) - vn((p - vec2(0.0, e)) * 0.22);
	if (wn.y > 0.5) {
		vec3 nw = normalize(vec3(-hx * 2.5, 1.0, -hz * 2.5));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
}
