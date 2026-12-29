// Runway/taxiway/approach lights: emissive points that keep a minimum on-screen size and flash per instance.
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform float on = 1.0;
uniform float day_dim = 0.06;
uniform float rabbit = 0.0;      // 1 = sequenced flashers (approach lights)
varying vec4 col;
varying float flash;
void vertex(){
	col = COLOR;
	vec3 wpos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float zoom = 1.0 / (PROJECTION_MATRIX[1][1] * 0.52);   // 1 at 55 deg fov, smaller when zoomed in
	float s = max(1.0, dist * 0.0014 * zoom) * mix(0.6, 1.0, on);   // keep about the same size on screen
	flash = 1.0;
	if (rabbit > 0.5) {
		float ph = fract(TIME * 2.0 - INSTANCE_CUSTOM.r);
		flash = step(ph, 0.05) * 5.0 * on;
		s *= step(0.5, flash);
	}
	VERTEX *= s;
}
void fragment(){
	ALBEDO = col.rgb * mix(day_dim, 1.0, on) * 3.5 * flash;
}
