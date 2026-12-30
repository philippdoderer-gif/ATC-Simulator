// Architectural facades. UV = (metres along the wall, metres above ground). UV2.x = style, UV2.y = storey height.
// COLOR.rgb = wall colour, COLOR.a = per-building seed.
// Styles: 0 punched windows (plaster), 1 ribbon windows (offices), 2 glass curtain wall (terminals),
//         3 corrugated metal with roller doors (industrial), 4 concrete, 5 hangar door, 6 brick with windows (UK houses)
shader_type spatial;
#include "res://shaders/noise.gdshaderinc"
uniform float night = 0.0;
uniform float wet = 0.0;
// photo PBR detail maps (Poly Haven, CC0)
uniform sampler2D plaster_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D conc_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D conc_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float use_tex = 0.0;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// anti-aliased box mask: 1 inside [a, b]
float band(float x, float a, float b, float w) {
	return smoothstep(a - w, a + w, x) * (1.0 - smoothstep(b - w, b + w, x));
}

// detail colour (normalised to mean 1) and tangent-space normal from a texture pair
vec3 detail_tex(sampler2D d, sampler2D n, vec2 uv, inout vec3 nt) {
	vec3 c = texture(d, uv).rgb;
	nt = texture(n, uv).rgb * 2.0 - 1.0;
	return c;
}

void fragment() {
	int style = int(UV2.x + 0.5);
	float lh = max(UV2.y, 2.5);
	vec2 u = UV;
	float seed = COLOR.a;
	vec3 wall = COLOR.rgb;
	float aa = max(fwidth(u.x), fwidth(u.y)) * 1.5 + 0.004;   // filter width in metres
	float far = smoothstep(0.08, 0.6, aa);                      // fade fine detail with distance
	vec3 alb = wall;
	float rough = 0.8, metal = 0.0, glass = 0.0, lit = 0.0, nrm_x = 0.0;
	float grime = fbm(vec2(u.x * 0.15 + seed * 37.0, u.y * 0.6)) ;
	float floor_dirt = 1.0 - 0.18 * (1.0 - smoothstep(0.0, 1.2, u.y));

	if (style == 0 || style == 6) {
		// punched windows with frame and sill
		float bay = 3.1 + seed * 0.8;
		vec2 c = vec2(floor(u.x / bay), floor(u.y / lh));
		vec2 f = vec2(fract(u.x / bay), fract(u.y / lh));
		float ww = 0.17 + 0.03 * seed;        // half window width as a fraction of the bay
		float w = band(f.x, 0.5 - ww, 0.5 + ww, aa / bay) * band(f.y, 0.33, 0.78, aa / lh) * step(0.6, u.y);
		float frame = band(f.x, 0.5 - ww - 0.025, 0.5 + ww + 0.025, aa / bay) * band(f.y, 0.30, 0.81, aa / lh) * step(0.6, u.y) - w;
		float sill = band(f.x, 0.5 - ww - 0.05, 0.5 + ww + 0.05, aa / bay) * band(f.y, 0.28, 0.31, aa / lh) * step(0.6, u.y);
		// casement cross (mullion + transom)
		float cross_ = (1.0 - band(f.x, 0.49, 0.51, aa / bay)) * (1.0 - band(f.y, 0.62, 0.64, aa / lh));
		frame += w * (1.0 - cross_) * (1.0 - far);
		w *= mix(cross_, 1.0, far);
		if (style == 6) {
			// brick: courses 7.5 cm, staggered 21.5 cm
			float row = floor(u.y / 0.075);
			float bx = fract((u.x + mod(row, 2.0) * 0.11) / 0.225);
			float by = fract(u.y / 0.075);
			float mortar = (1.0 - band(bx, 0.04, 0.96, 0.02)) + (1.0 - band(by, 0.1, 0.9, 0.05));
			float br = h21(vec2(floor((u.x + mod(row, 2.0) * 0.11) / 0.225), row));
			alb = mix(wall * (0.82 + 0.3 * br), vec3(0.72, 0.70, 0.66), clamp(mortar, 0.0, 1.0) * (1.0 - far)) ;
			alb = mix(alb, wall, far * 0.5);
		} else {
			alb = wall * (0.92 + 0.08 * vn(u * 0.7)) * (0.96 + 0.04 * grime);
		}
		alb = mix(alb, vec3(0.93, 0.93, 0.91), clamp(frame + sill, 0.0, 1.0));
		glass = w;
		lit = step(0.58, h21(c + seed * 13.0));
	} else if (style == 1) {
		// ribbon windows: spandrel panel, glass band, thin mullions
		float f = fract(u.y / lh);
		float win = band(f, 0.32, 0.92, aa / lh) * step(0.8, u.y);
		float mul = 1.0 - band(fract(u.x / 1.35), 0.04, 0.96, aa / 1.35);
		alb = wall * (0.9 + 0.1 * vn(vec2(u.x * 0.3, floor(u.y / lh))));
		glass = win * (1.0 - mul * (1.0 - far));
		alb = mix(alb, vec3(0.62, 0.64, 0.66), mul * win * (1.0 - far));
		vec2 c = vec2(floor(u.x / 5.4), floor(u.y / lh));
		lit = step(0.55, h21(vec2(floor(c.x / 3.0), c.y) + seed * 7.0));
	} else if (style == 2) {
		// structural glazing: mullions every 1.5 m, transoms, dark slab edges per storey
		float fx = fract(u.x / 1.5);
		float fy = fract(u.y / lh);
		float mul = 1.0 - band(fx, 0.03, 0.97, aa / 1.5);
		float tr = 1.0 - band(fract(u.y / (lh * 0.5)), 0.015, 0.985, aa / lh);
		float slab = band(fy, 0.0, 0.07, aa / lh);
		float frame = clamp(mul + tr * 0.8, 0.0, 1.0) * (1.0 - far * 0.7);
		glass = (1.0 - frame) * (1.0 - slab);
		alb = mix(vec3(0.78, 0.80, 0.82), vec3(0.2, 0.22, 0.24), slab);
		// interior depth: ceiling lights rows and columns seen through the glass
		vec2 cell = vec2(floor(u.x / 9.0), floor(u.y / lh));
		float bayv = h21(cell + seed);
		float ceil_l = band(fy, 0.82, 0.90, aa / lh) * (0.6 + 0.4 * step(0.5, fract(u.x / 1.8)));
		lit = (0.18 + 0.9 * ceil_l) * mix(0.25, 1.0, step(0.3, bayv)) * (0.7 + 0.3 * bayv);
		metal = frame * 0.6;
	} else if (style == 3) {
		// trapezoidal sheet: ribs every 0.25 m drawn as shading; window strip and roller doors
		float rib = sin(u.x / 0.25 * 6.2832);
		nrm_x = rib * (1.0 - far) * 0.35;
		alb = wall * (0.92 + 0.06 * rib * (1.0 - far)) * (0.93 + 0.07 * grime);
		float cellw = 16.0;
		float cid = floor(u.x / cellw);
		float fx = fract(u.x / cellw);
		float door = step(0.62, h21(vec2(cid, seed * 9.0))) * band(fx, 0.25, 0.72, aa / cellw) * band(u.y, 0.0, 4.8, aa);
		float slats = 0.85 + 0.15 * step(0.5, fract(u.y / 0.12));
		alb = mix(alb, vec3(0.56, 0.58, 0.60) * mix(slats, 1.0, far), door);
		float strip = band(u.y, 5.6, 6.6, aa) * band(fract(u.x / 4.0), 0.08, 0.92, aa / 4.0) * step(0.5, h21(vec2(seed, 3.0)));
		glass = strip;
		metal = 0.25 * (1.0 - door);
		rough = 0.55;
		lit = 0.6 * step(0.5, h21(vec2(cid, 2.0)));
	} else if (style == 4) {
		// fair-faced concrete with formwork panels and tie holes
		float px = fract(u.x / 2.5), py = fract(u.y / 1.25);
		float joint = (1.0 - band(px, 0.01, 0.99, aa / 2.5)) + (1.0 - band(py, 0.01, 0.99, aa / 1.25));
		alb = wall * (0.88 + 0.12 * vn(u * 1.3) + 0.05 * h21(floor(u / vec2(2.5, 1.25)))) * (1.0 - 0.12 * clamp(joint, 0.0, 1.0) * (1.0 - far));
		alb *= 0.92 + 0.08 * grime;
		rough = 0.9;
	} else if (style == 5) {
		// hangar door: 7 m leaves, horizontal stiffeners, glazing band
		float lx = fract(u.x / 7.0);
		float seam = 1.0 - band(lx, 0.01, 0.99, aa / 7.0);
		float st = 1.0 - band(fract(u.y / 2.4), 0.03, 0.97, aa / 2.4);
		float top = UV2.y;    // door height
		float win = band(u.y, top * 0.72, top * 0.82, aa) * band(fract(u.x / 1.75), 0.08, 0.92, aa / 1.75);
		alb = wall * (0.86 + 0.08 * vn(vec2(floor(u.x / 7.0), 0.0) * 3.0)) * (1.0 - 0.25 * seam * (1.0 - far)) * (1.0 - 0.08 * st * (1.0 - far));
		glass = win;
		metal = 0.35;
		rough = 0.5;
		lit = 0.8;
		lh = 4.0;
	}
	// photo texture detail on the solid parts of the wall
	vec3 nt = vec3(0.0, 0.0, 1.0);
	if (use_tex > 0.5 && far < 0.95) {
		vec3 tc = vec3(1.0);
		bool has = true;
		if (style == 0) { tc = detail_tex(plaster_d, plaster_n, u / 2.5, nt); tc = wall * tc / max(dot(tc, vec3(0.333)), 0.05); }
		else if (style == 6) { tc = detail_tex(brick_d, brick_n, u / 1.6, nt); tc *= 0.75 + 0.5 * dot(wall, vec3(0.333)); }
		else if (style == 3 || style == 5) { tc = detail_tex(metal_d, metal_n, u / 2.0, nt); tc = wall * (0.55 + 0.45 * tc / max(dot(tc, vec3(0.333)), 0.05)); }
		else if (style == 4) { tc = detail_tex(conc_d, conc_n, u / 3.0, nt); tc = wall * tc / max(dot(tc, vec3(0.333)), 0.05); }
		else { has = false; }
		if (has) {
			float solid = 1.0 - glass;
			alb = mix(alb, mix(tc, alb, far), solid * (style == 6 ? 0.9 : 0.75));
			nrm_x = 0.0;
			nt = mix(nt, vec3(0.0, 0.0, 1.0), max(far, glass));
		} else {
			nt = vec3(0.0, 0.0, 1.0);
		}
	}
	alb *= floor_dirt;
	// rain streaks below window sills / roof edges
	alb *= 1.0 - 0.06 * smoothstep(0.55, 0.9, fbm(vec2(u.x * 1.6, u.y * 0.08 + seed))) * (1.0 - far);
	// glass: dark tinted, reflective; reflections come from the sky (metallic + low roughness)
	vec3 gcol = (style == 2) ? vec3(0.10, 0.16, 0.20) : vec3(0.14, 0.17, 0.21);
	alb = mix(alb, gcol, glass);
	ALBEDO = alb;
	METALLIC = mix(metal, 0.9, glass);
	ROUGHNESS = mix(mix(rough, 0.35, wet), 0.05, glass);
	SPECULAR = mix(0.5, 0.7, glass);
	if (nt.z < 0.999) {
		vec3 tw = normalize(cross(vec3(0.0, 1.0, 0.0), wn) + vec3(1e-5));
		vec3 nw = normalize(tw * nt.x + vec3(0.0, 1.0, 0.0) * nt.y + wn * max(nt.z, 0.2));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	} else if (nrm_x != 0.0) {
		vec3 tw = normalize(cross(vec3(0.0, 1.0, 0.0), wn) + vec3(1e-5));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tw, 0.0)).xyz * nrm_x);
	}
	EMISSION = vec3(1.0, 0.83, 0.6) * glass * lit * night * ((style == 2) ? 0.6 : 0.45);
}
