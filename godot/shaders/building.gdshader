// Facades from UV (x = metres along the wall, y = metres up). Roof where the normal points up.
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
uniform vec3 wall : source_color = vec3(0.78, 0.78, 0.76);
uniform vec3 roof : source_color = vec3(0.50, 0.51, 0.52);
uniform float curtain = 0.0;    // 1 = full glass facade (terminals)
uniform float night = 0.0;
uniform float wet = 0.0;
varying vec3 wn;
varying vec3 wp;
void vertex(){ wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	if (wn.y > 0.6) {
		vec2 p = wp.xz;
		ALBEDO = roof * (0.85 + 0.3 * fbm(p * 0.05)) * (0.9 + 0.1 * vn(p * 2.0));
		ROUGHNESS = mix(0.85, 0.3, wet);
		SPECULAR = 0.4;
	} else {
		vec2 u = UV;
		float fh = 3.8;
		float bay = mix(3.2, 1.6, curtain);
		vec2 cell = vec2(floor(u.x / bay), floor(u.y / fh));
		vec2 f = vec2(fract(u.x / bay), fract(u.y / fh));
		float win = step(0.14, f.x) * step(f.x, 0.86) * step(0.30, f.y) * step(f.y, 0.85);
		float cw = step(0.05, f.x) * step(0.10, f.y) * step(f.y, 0.93);
		win = mix(win, cw, curtain) * step(0.8, u.y);
		float bands = 0.92 + 0.08 * vn(vec2(u.x * 0.02, u.y * 0.15));
		vec3 glass = mix(vec3(0.07, 0.11, 0.15), vec3(0.16, 0.25, 0.32), curtain) * bands;
		vec3 c = mix(wall * (0.93 + 0.07 * vn(u * 0.2)), glass, win);
		ALBEDO = c;
		METALLIC = win * 0.85;
		ROUGHNESS = mix(0.75, 0.08, win);
		SPECULAR = mix(0.5, 0.6, win);
		// terminals glow evenly from inside; offices have some lit rooms (whole floors in groups)
		float room = h21(vec2(floor(cell.x / 4.0), cell.y) + 3.7);
		float lit = mix(step(0.62, room), 0.85 + 0.15 * room, curtain) * win;
		EMISSION = vec3(1.0, 0.84, 0.62) * lit * night * mix(0.55, 0.35, curtain);
	}
}
