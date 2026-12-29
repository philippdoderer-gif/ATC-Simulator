// World-space concrete / asphalt with slab joints, stains, puddles when wet.
shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 base : source_color = vec3(0.62, 0.61, 0.58);
uniform float joint = 7.5;
uniform float var_amount = 0.10;
uniform float stains = 0.25;
uniform float wet = 0.0;
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	vec2 p = wp.xz;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	float detail = 1.0 - smoothstep(200.0, 2500.0, dist);
	float n1 = fbm(p * 0.02);
	float n2 = vn(p * 0.9);
	float n3 = vn(p * 7.0);
	vec3 c = base * (1.0 - var_amount + 2.0 * var_amount * n1) * (0.94 + 0.06 * n2 * detail + 0.05 * n3 * detail);
	if (joint > 0.0) {
		vec2 cell = floor(p / joint);
		c *= 0.95 + 0.10 * h21(cell);
		vec2 f = abs(fract(p / joint) - 0.5) * joint;
		float ed = joint * 0.5 - max(f.x, f.y);
		c *= 1.0 - 0.35 * (1.0 - smoothstep(0.03, 0.10 + dist * 0.0004, ed)) * detail;
	}
	float st = smoothstep(0.58, 0.8, fbm(p * 0.07 + 3.0));
	c *= 1.0 - stains * st;
	float puddle = smoothstep(0.52, 0.64, fbm(p * 0.025 + 7.0)) * wet;
	ALBEDO = c * (1.0 - 0.38 * wet);
	ROUGHNESS = mix(mix(0.92, 0.80, n2), 0.32, wet);
	ROUGHNESS = mix(ROUGHNESS, 0.10, puddle);
	SPECULAR = 0.5;
	float e = 0.15;
	float hx = vn(p * 3.0 + vec2(e, 0.0)) - vn(p * 3.0 - vec2(e, 0.0));
	float hz = vn(p * 3.0 + vec2(0.0, e)) - vn(p * 3.0 - vec2(0.0, e));
	vec3 nw = normalize(vec3(-hx * 0.35 * detail * (1.0 - puddle), 1.0, -hz * 0.35 * detail * (1.0 - puddle)));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
