// Bavarian countryside: patchwork of fields with furrows, meadows near the airport.
shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/noise.gdshaderinc"
uniform float wet = 0.0;
uniform vec4 airfield = vec4(-4400.0, 4600.0, -2300.0, 2300.0); // x min/max, map y min/max
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	vec2 p = vec2(wp.x, -wp.z);
	float dist = length(wp - CAMERA_POSITION_WORLD);
	// rotated field grid with jittered sizes
	mat2 r = mat2(vec2(0.966, 0.259), vec2(-0.259, 0.966));
	vec2 q = r * p;
	vec2 cs = vec2(260.0, 140.0);
	vec2 cell = floor(q / cs + vec2(fbm3(q * 0.002) * 0.6));
	float k = h21(cell);
	vec3 crops[6] = vec3[6](vec3(0.30,0.40,0.16), vec3(0.47,0.45,0.22), vec3(0.22,0.33,0.13),
		vec3(0.42,0.33,0.22), vec3(0.36,0.45,0.18), vec3(0.55,0.50,0.30));
	vec3 c = crops[int(k * 5.99)];
	// furrows on arable fields (fade with distance)
	vec2 f = fract(q / cs);
	float dir = step(0.5, h21(cell + 7.0));
	float fur = sin((dir > 0.5 ? q.x : q.y) * 2.4) * 0.5 + 0.5;
	c *= 1.0 - 0.10 * fur * step(0.45, k) * (1.0 - smoothstep(300.0, 1500.0, dist));
	// hedges/tracks between fields
	vec2 e = min(f, 1.0 - f) * cs;
	c = mix(c, vec3(0.18, 0.24, 0.11), (1.0 - smoothstep(1.5, 4.0, min(e.x, e.y))) * 0.6);
	// large scale variation
	c *= 0.82 + 0.36 * fbm(p * 0.0007);
	c *= 0.9 + 0.2 * vn(p * 0.08);
	// airport grass inside the fence
	float inside = step(airfield.x, p.x) * step(p.x, airfield.y) * step(airfield.z, p.y) * step(p.y, airfield.w);
	vec3 grass = vec3(0.29, 0.38, 0.17) * (0.85 + 0.3 * fbm(p * 0.03)) * (0.92 + 0.16 * vn(p * 1.3));
	grass *= 1.0 - 0.06 * step(0.5, fract(p.x / 24.0)); // mowing stripes
	c = mix(c, grass, inside);
	ALBEDO = c * (1.0 - 0.25 * wet);
	ROUGHNESS = mix(0.95, 0.6, wet);
	SPECULAR = 0.3;
}
