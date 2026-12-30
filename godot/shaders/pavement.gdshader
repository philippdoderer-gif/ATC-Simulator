// World-space concrete / asphalt with slab joints, stains, puddles when wet.
shader_type spatial;
render_mode diffuse_burley;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 base : source_color = vec3(0.62, 0.61, 0.58);
uniform float joint = 7.5;
uniform float var_amount = 0.10;
uniform float stains = 0.25;
uniform float wet = 0.0;
// photo PBR detail (Poly Haven, CC0): albedo, normal (OpenGL), AO/rough/metal
uniform sampler2D tex_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_scale = 4.0;      // metres per texture tile
uniform float use_tex = 0.0;
// planar reflection (rain): texture of a mirrored camera and its view-projection matrix
uniform sampler2D refl_tex : source_color, filter_linear, repeat_disable;
uniform mat4 refl_vp;
uniform float refl_on = 0.0;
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
	float rough = mix(0.92, 0.80, n2);
	float ao = 1.0;
	vec3 nt = vec3(0.0, 0.0, 1.0);
	if (use_tex > 0.5) {
		// two scales, rotated against each other, blended by noise: no visible tiling
		vec2 ua = p / tex_scale;
		vec2 ub = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p / (tex_scale * 2.7) + 0.37;
		float m = smoothstep(0.35, 0.65, fbm(p * 0.015));
		vec3 da = texture(tex_diff, ua).rgb, db = texture(tex_diff, ub).rgb;
		vec3 aa = texture(tex_arm, ua).rgb, ab = texture(tex_arm, ub).rgb;
		vec3 na = texture(tex_nor, ua).rgb * 2.0 - 1.0, nb = texture(tex_nor, ub).rgb * 2.0 - 1.0;
		vec3 d = mix(da, db, m);
		vec3 arm = mix(aa, ab, m);
		nt = normalize(mix(na, nb, m));
		// only the brightness pattern of the photo is used (relative to its mean), the colour stays ours
		float lum = dot(d, vec3(0.333));
		float mean = dot(textureLod(tex_diff, vec2(0.5), 12.0).rgb, vec3(0.333));
		c *= mix(1.0, clamp(lum / max(mean, 0.05), 0.4, 1.8), detail * 0.8);
		rough = mix(rough, max(arm.g, 0.72), detail);
		ao = mix(1.0, arm.r, detail);
	}
	ALBEDO = c * (1.0 - 0.38 * wet);
	ROUGHNESS = mix(rough, 0.32, wet);
	ROUGHNESS = mix(ROUGHNESS, 0.06, puddle);
	SPECULAR = 0.5;
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
	float e = 0.15;
	float hx = vn(p * 3.0 + vec2(e, 0.0)) - vn(p * 3.0 - vec2(e, 0.0));
	float hz = vn(p * 3.0 + vec2(0.0, e)) - vn(p * 3.0 - vec2(0.0, e));
	float flat_ = 1.0 - puddle;
	vec3 nw = normalize(vec3(-hx * 0.35 * detail * flat_ + nt.x * detail * flat_, 1.0, -hz * 0.35 * detail * flat_ - nt.y * detail * flat_));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	// planar reflection on wet pavement, distorted slightly by the surface normal
	if (refl_on > 0.5 && wet > 0.0) {
		vec4 rc = refl_vp * vec4(wp, 1.0);
		vec2 ruv = vec2(rc.x / rc.w * 0.5 + 0.5, 0.5 - rc.y / rc.w * 0.5) + nw.xz * 0.02;
		if (rc.w > 0.0 && ruv.x > 0.0 && ruv.x < 1.0 && ruv.y > 0.0 && ruv.y < 1.0) {
			vec3 rv = texture(refl_tex, ruv).rgb;
			float nv = clamp(dot(normalize(CAMERA_POSITION_WORLD - wp), vec3(0.0, 1.0, 0.0)), 0.0, 1.0);
			float fres = 0.04 + 0.96 * pow(1.0 - nv, 5.0);
			float k = wet * mix(0.35, 1.0, puddle) * fres;
			EMISSION = rv * k;
			ALBEDO *= 1.0 - k;
		}
	}
}
