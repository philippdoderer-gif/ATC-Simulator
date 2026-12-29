// Airliner fuselage livery from UV (x: 0 nose .. 1 tail, y: angle around 0..1, 0 = top).
shader_type spatial;
uniform vec3 body : source_color = vec3(0.95, 0.96, 0.97);
uniform vec3 accent : source_color = vec3(0.04, 0.12, 0.36);
uniform float belly = 0.0;      // 1 = coloured lower fuselage
uniform float cheat = 1.0;      // cheat line
uniform float top = 0.0;        // 1 = coloured upper fuselage
uniform float length_m = 37.6;
uniform float night = 0.0;
void fragment(){
	float x = 1.0 - UV.x, a = UV.y;
	float side = abs(a - 0.5);           // 0 bottom .. 0.5 top
	vec3 c = body;
	float lower = 1.0 - smoothstep(0.17, 0.19, side);
	c = mix(c, accent, lower * belly);
	c = mix(c, accent, step(0.245, side) * top);
	float cl = step(0.215, side) * step(side, 0.235) * step(0.12, x) * step(x, 0.86) * cheat;
	c = mix(c, accent, cl);
	// tail cone in accent colour
	c = mix(c, accent, smoothstep(0.86, 0.88, x) * step(0.25, side) * 0.0);
	// passenger windows (both sides)
	float xm = x * length_m;
	float wx = fract(xm / 0.53);
	float row = step(0.25, side) * step(side, 0.275);
	float win = row * step(0.12, x) * step(x, 0.84) * step(0.25, wx) * step(wx, 0.68);
	// cockpit windows
	float ck = step(0.045, x) * step(x, 0.075) * step(0.28, side) * step(side, 0.34);
	vec3 glass = vec3(0.05, 0.07, 0.09);
	c = mix(c, glass, max(win, ck));
	// doors
	float dx = min(abs(x - 0.11), abs(x - 0.82));
	float door = (1.0 - smoothstep(0.0015, 0.003, abs(dx - 0.012))) * step(0.15, side) * step(side, 0.30);
	c *= 1.0 - 0.25 * door;
	ALBEDO = c;
	METALLIC = 0.15 * (1.0 - max(win, ck));
	ROUGHNESS = mix(0.32, 0.05, max(win, ck));
	CLEARCOAT = 0.4;
	EMISSION = vec3(1.0, 0.85, 0.6) * win * night * 0.8;
}
