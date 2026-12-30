// Roof coverings. UV = metres on the roof plane (x along the eaves, y up the slope), UV2.x = covering:
// 0 bitumen / gravel flat roof, 1 clay or concrete tiles, 2 standing-seam metal, 3 slate, 4 green roof, 5 parking deck
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
uniform float wet = 0.0;
uniform float night = 0.0;
uniform sampler2D tiles_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tiles_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slate_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slate_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float use_tex = 0.0;
varying vec3 wn;
void vertex() { wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }

float band(float x, float a, float b, float w) {
	return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x));
}

void fragment() {
	int kind = int(UV2.x + 0.5);
	vec2 u = UV;
	vec3 c = COLOR.rgb;
	float aa = max(fwidth(u.x), fwidth(u.y)) * 1.5 + 0.004;
	float far = smoothstep(0.06, 0.5, aa);
	float rough = 0.9, metal = 0.0;
	vec3 alb = c;
	if (kind == 0) {
		float patch = fbm(u * 0.08 + COLOR.a * 11.0);
		alb = c * (0.82 + 0.3 * patch) * (0.95 + 0.05 * vn(u * 3.0));
		// membrane seams every 1 m
		alb *= 1.0 - 0.06 * (1.0 - band(fract(u.x), 0.02, 0.98, aa)) * (1.0 - far);
	} else if (kind == 1 || kind == 3) {
		float rowh = (kind == 1) ? 0.34 : 0.25;
		float row = floor(u.y / rowh);
		float fx = fract((u.x + mod(row, 2.0) * 0.15) / 0.3);
		float fy = fract(u.y / rowh);
		float shade = mix(0.72, 1.06, smoothstep(0.0, 0.85, fy));
		float id = h21(vec2(floor((u.x + mod(row, 2.0) * 0.15) / 0.3), row));
		alb = c * mix(shade * (0.85 + 0.25 * id) * (1.0 - 0.2 * (1.0 - band(fx, 0.03, 0.97, aa / 0.3))), 0.93, far);
		alb *= 0.85 + 0.2 * fbm(u * 0.3 + COLOR.a * 5.0);   // moss / weathering
		rough = 0.75;
	} else if (kind == 2) {
		float seam = 1.0 - band(fract(u.x / 0.6), 0.04, 0.96, aa / 0.6);
		alb = c * (0.92 + 0.08 * vn(vec2(floor(u.x / 0.6), 0.0) * 5.0)) * (1.0 - 0.15 * seam * (1.0 - far));
		metal = 0.6;
		rough = 0.4;
	} else if (kind == 4) {
		alb = mix(vec3(0.30, 0.36, 0.18), vec3(0.45, 0.42, 0.25), fbm(u * 0.5));
	} else if (kind == 5) {
		// parking deck: asphalt, white bay lines every 2.5 m in rows of 5 m
		alb = vec3(0.24, 0.24, 0.25) * (0.9 + 0.2 * vn(u * 2.0));
		float line = (1.0 - band(fract(u.x / 2.5), 0.02, 0.98, aa / 2.5)) * band(fract(u.y / 16.0), 0.05, 0.36, aa / 16.0);
		alb = mix(alb, vec3(0.85), line * (1.0 - far));
		rough = 0.8;
	}
	vec3 nt = vec3(0.0, 0.0, 1.0);
	if (use_tex > 0.5 && far < 0.95 && (kind == 0 || kind == 1 || kind == 3)) {
		vec3 tc;
		if (kind == 1) { tc = texture(tiles_d, u / 2.0).rgb; nt = texture(tiles_n, u / 2.0).rgb * 2.0 - 1.0; }
		else if (kind == 3) { tc = texture(slate_d, u / 2.0).rgb; nt = texture(slate_n, u / 2.0).rgb * 2.0 - 1.0; }
		else { tc = texture(gravel_d, u / 3.0).rgb; nt = texture(gravel_n, u / 3.0).rgb * 2.0 - 1.0; }
		vec3 tinted = c * tc / max(dot(tc, vec3(0.333)), 0.05);
		alb = mix(mix(tinted, alb, far), alb, 0.25);
		nt = mix(nt, vec3(0.0, 0.0, 1.0), far);
		// roof plane frame: x along the eaves (horizontal), y up the slope
		vec3 tx = normalize(cross(vec3(0.0, 1.0, 0.0), wn) + vec3(1e-5));
		if (abs(wn.y) > 0.98) tx = vec3(1.0, 0.0, 0.0);
		vec3 ty = normalize(cross(wn, tx));
		vec3 nw = normalize(tx * nt.x + ty * nt.y + wn * max(nt.z, 0.2));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	}
	ALBEDO = alb;
	METALLIC = metal;
	ROUGHNESS = mix(rough, 0.25, wet);
	SPECULAR = 0.45;
}
