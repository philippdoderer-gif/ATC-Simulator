// Sky: day/dusk/night gradient, sun with Mie halo, drifting fbm cloud layer, stars.
shader_type sky;
render_mode use_quarter_res_pass;
#include "res://shaders/noise.gdshaderinc"
uniform float coverage : hint_range(0.0, 1.0) = 0.3;
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform vec2 drift = vec2(0.0);
uniform vec3 haze_tint : source_color = vec3(1.0);
uniform vec3 sun_dir = vec3(0.0, 0.5, 0.8);
uniform vec3 sun_col : source_color = vec3(1.0);
// photographed sky (HDRI, Poly Haven CC0), turned so its sun lines up with the real sun
uniform sampler2D hdri : filter_linear_mipmap, repeat_enable;
uniform float hdri_mix = 0.0;
uniform float hdri_gamma = 2.2;   // the Compatibility renderer samples it already linearised
const float HDRI_SUN_U = 0.5947;
const float HDRI_ROWS = 528.0 / 1024.0;   // the PNG holds the upper half (+16 rows)
vec3 photo_sky(vec3 d, vec3 s) {
	float u = 0.5 + atan(d.x, -d.z) / 6.2831853 - (0.5 + atan(s.x, -s.z) / 6.2831853) + HDRI_SUN_U;
	float v = acos(clamp(max(d.y, 0.003), -1.0, 1.0)) / 3.14159265 / HDRI_ROWS;
	vec3 c = texture(hdri, vec2(u, v)).rgb;
	return pow(c, vec3(hdri_gamma)) * 2.0;
}

vec3 base_sky(vec3 d, vec3 s){
	float se = s.y;
	float day = smoothstep(-0.10, 0.22, se);
	float glow = 1.0 - smoothstep(0.0, 0.32, abs(se - 0.02));
	float up = clamp(d.y, 0.0, 1.0);
	vec3 zen = mix(vec3(0.002, 0.004, 0.012), vec3(0.10, 0.25, 0.62), day);
	vec3 hor = mix(vec3(0.010, 0.016, 0.034), vec3(0.58, 0.70, 0.86), day);
	float toward = pow(max(dot(normalize(vec3(d.x, 0.0, d.z)), normalize(vec3(s.x, 0.0, s.z))), 0.0), 3.0);
	hor = mix(hor, vec3(1.05, 0.52, 0.24), glow * (0.35 + 0.65 * toward));
	zen = mix(zen, vec3(0.22, 0.24, 0.42), glow * 0.45);
	vec3 c = mix(hor, zen, pow(up, 0.55));
	float mu = max(dot(d, s), 0.0);
	c += vec3(1.0, 0.85, 0.6) * (pow(mu, 8.0) * 0.12 + pow(mu, 600.0) * 0.9) * smoothstep(-0.08, 0.05, se);
	return c * haze_tint;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 s = normalize(sun_dir);
	float se = s.y;
	float day = smoothstep(-0.10, 0.22, se);
	vec3 c = base_sky(d, s);
	if (d.y < 0.0) {
		c = mix(c, c * 0.55, clamp(-d.y * 6.0, 0.0, 1.0));
	} else if (!AT_CUBEMAP_PASS) {
		// sun disk
		float mu = dot(d, s);
		c += sun_col * smoothstep(0.999965, 0.999985, mu) * 30.0 * (1.0 - overcast) * step(0.0, s.y);
		// stars
		vec2 sp = d.xz / (d.y + 0.25) * 300.0;
		float st = step(0.9965, h21(floor(sp))) * (1.0 - day) * smoothstep(0.05, 0.3, d.y) * (1.0 - coverage);
		c += vec3(st) * 0.9;
	}
	if (d.y > -0.02) {
		vec2 uv = d.xz / (max(d.y, 0.0) + 0.06) * 0.9 + drift;
		float n = fbm(uv * 1.4) * 0.75 + fbm(uv * 5.3 + 3.1) * 0.25;
		float cov = clamp(coverage + overcast * 0.6, 0.0, 1.0);
		float cl = smoothstep(0.64 - cov * 0.42, 0.76 - cov * 0.42, n) * smoothstep(-0.02, 0.10, d.y);
		float thick = smoothstep(0.35, 1.0, n);
		vec3 lit = mix(vec3(0.03, 0.035, 0.05), vec3(1.0, 0.98, 0.95), day);
		lit = mix(lit, vec3(1.0, 0.62, 0.38), (1.0 - smoothstep(0.0, 0.3, abs(se - 0.03))) * 0.8);
		vec3 shade = lit * mix(0.95, 0.45, thick + overcast * 0.3);
		float silver = pow(max(dot(d, s), 0.0), 20.0) * (1.0 - thick) * 1.5;
		c = mix(c, shade + lit * silver, cl * 0.95);
	}
	// photographed sky by day: tinted for low sun, darkened toward dusk
	if (hdri_mix > 0.0 && d.y > -0.02) {
		vec3 ph = photo_sky(d, s) * 0.72;
		float low = 1.0 - smoothstep(0.05, 0.45, se);
		ph *= mix(vec3(1.0), vec3(1.25, 0.82, 0.62), low * 0.8);
		float k = hdri_mix * smoothstep(0.02, 0.18, se) * smoothstep(-0.02, 0.06, d.y);
		vec3 sd = vec3(0.0);
		if (!AT_CUBEMAP_PASS) {
			float mu = dot(d, s);
			sd = sun_col * smoothstep(0.999965, 0.999985, mu) * 30.0 + vec3(1.0, 0.85, 0.6) * pow(max(mu, 0.0), 600.0) * 0.9;
		}
		c = mix(c, ph + sd, k);
	}
	// overcast: flat grey deck
	vec3 grey = mix(vec3(0.02, 0.022, 0.028), vec3(0.62, 0.64, 0.67), day) * haze_tint;
	c = mix(c, grey * (0.85 + 0.15 * clamp(d.y * 3.0, 0.0, 1.0)), overcast);
	COLOR = c;
}
