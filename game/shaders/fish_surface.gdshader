shader_type spatial;
// Lit wet-organic fish shader for above-water views (turntables, Logbook 3D,
// journal cards, landed/leaping/photo-mode fish, cafe kitchen).
// WebGL2 / gl_compatibility safe: zero texture fetches, procedural markings,
// operculum crease, overlapping micro-scales, fin-ray ridges, layered wet eyes,
// and optional landed flop wiggle.

render_mode cull_disabled;

// Seconds of harbor time (WorldTime); stands still while the game is paused.
global uniform float world_time;
uniform vec3 back_color : source_color = vec3(0.45, 0.60, 0.68);
uniform vec3 belly_color : source_color = vec3(0.92, 0.95, 0.96);
uniform vec3 fin_color : source_color = vec3(0.30, 0.45, 0.55);
uniform vec3 pattern_color : source_color = vec3(0.20, 0.35, 0.45);
uniform vec3 iris_color : source_color = vec3(0.84, 0.78, 0.56);
uniform vec3 esca_color : source_color = vec3(1.0, 0.86, 0.40);

uniform int pattern_type = 0; // 0 none, 1 stripes, 2 spots, 3 bands, 4 mottled, 5 speckles
uniform int accent_type = 0;  // 0 none, 1 lateral_stripe, 2 tiger_back, 3 thumbprint, 4 orange_spots, 5 biolum, 6 porbeagle, 7 copper
uniform float head_u = 0.25;
uniform float sheen = 0.55;
uniform float scale_size = 30.0;
uniform float pattern_seed = 0.0;
uniform float is_flat = 0.0;

uniform float flop_amp = 0.0;
uniform float flop_speed = 11.0;

vec3 srgb_to_linear(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), c));
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = sin(dot(p, vec2(41.0, 289.0)));
	return fract(vec2(262144.0, 32768.0) * n);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2(vec2 p) {
	float v = vnoise(p) * 0.65;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	v += vnoise(rot * p * 2.15 + vec2(3.7, 1.9)) * 0.35;
	return v;
}

// Organic round spots via 2x2 jittered cell distance (smooth, zero grid artifacts).
float spots_field(vec2 uv, float freq, float density, float radius) {
	vec2 g = uv * freq + vec2(pattern_seed * 7.3, pattern_seed * 3.1);
	vec2 id = floor(g);
	vec2 f = fract(g);
	float m = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 off = vec2(float(x), float(y));
			vec2 cell = id + off;
			vec2 rnd = hash22(cell);
			if (rnd.x > density) {
				vec2 center = off + 0.22 + 0.56 * rnd;
				float d = length(f - center);
				float r = radius * (0.65 + 0.55 * rnd.y);
				m = max(m, 1.0 - smoothstep(r * 0.45, r, d));
			}
		}
	}
	return m;
}

// Overlapping curved fish scale edge + tangent-space micro-slope.
vec3 scale_detail(vec2 uv, float freq) {
	vec2 p = vec2(uv.x * freq, uv.y * freq * 0.58);
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5;
	vec2 f = fract(p) - vec2(0.5);
	// Offset semicircular arch facing toward tail (+u).
	float d1 = length(f - vec2(-0.18, 0.0));
	vec2 f2 = f - vec2(0.32, sign(f.y) * 0.5);
	float d2 = length(f2);
	float d = min(d1, d2);
	float rim = smoothstep(0.36, 0.48, d) * (1.0 - smoothstep(0.48, 0.56, d));
	vec2 grad = normalize(f + vec2(0.0001));
	return vec3(grad.x * rim, grad.y * rim, rim);
}

void vertex() {
	if (flop_amp > 0.0001) {
		float along = clamp(0.5 - VERTEX.x, 0.0, 1.0);
		float wave = sin(world_time * flop_speed - along * 5.2) * flop_amp * pow(along, 1.25);
		VERTEX.z += wave;
		VERTEX.y += sin(world_time * flop_speed * 0.5) * flop_amp * 0.18 * along;
	}
}

void fragment() {
	float part = UV2.x;
	float param = UV2.y;
	vec2 uv = UV;
	vec3 col = srgb_to_linear(clamp(COLOR.rgb, 0.0, 1.0));
	float rough = 0.42;
	float spec = 0.55;
	float metal = 0.0;
	vec3 emis = vec3(0.0);
	vec3 nmap = vec3(0.5, 0.5, 1.0);
	float nmap_depth = 0.0;

	if (part < 0.20) {
		// --- BODY & HEAD SKIN ---
		float u = uv.x;
		float v = uv.y;
		float cs = is_flat > 0.5
			? smoothstep(0.36, 0.54, v)
			: smoothstep(0.16, 0.68, v);
		// Natural countershading with a subtle deep-dorsal ridge.
		vec3 dorsal_deep = back_color * 0.82;
		vec3 base = mix(belly_color, back_color, cs);
		base = mix(base, dorsal_deep, smoothstep(0.76, 1.0, v) * (1.0 - is_flat * 0.65));

		// Subtle silvery/pearlescent flank transition band.
		float flank_band = exp(-pow((v - 0.48) / 0.16, 2.0)) * (1.0 - is_flat);
		base = mix(base, mix(belly_color, vec3(0.86, 0.91, 0.94), 0.35), flank_band * sheen * 0.26);

		// Crisp procedural species markings (resolution-independent).
		float pat_zone = is_flat > 0.5 ? smoothstep(0.44, 0.56, v) : smoothstep(0.24, 0.42, v);
		if (pattern_type == 1) {
			// Stripes: wavy dorsal tiger-bars on mackerel, sleek bars on others.
			if (accent_type == 2) {
				float warp = (vnoise(vec2(u * 14.0, v * 6.0)) - 0.5) * 0.32;
				float bar = sin((u * 34.0 + warp * 10.0 + sin(v * 12.0) * 0.65) * 3.14159);
				float mask = smoothstep(0.15, 0.55, bar) * smoothstep(0.50, 0.64, v) * smoothstep(0.06, 0.16, u);
				base = mix(base, pattern_color, mask * 0.78);
			} else {
				float warp = (vnoise(vec2(u * 8.0 + pattern_seed, v * 5.0)) - 0.5) * 0.18;
				float bar = sin((u * 18.0 + warp * 6.0 + v * 2.5) * 3.14159);
				float mask = smoothstep(0.25, 0.68, bar) * pat_zone * smoothstep(0.08, 0.22, u);
				base = mix(base, pattern_color, mask * 0.42);
			}
		} else if (pattern_type == 2) {
			// Crisp round organic spots (kept subtle on thumbprint fish like Haddock/John Dory).
			float freq = (accent_type == 4) ? 11.5 : 15.0;
			float dens = (accent_type == 4) ? 0.56 : 0.48;
			float rad = (accent_type == 4) ? 0.34 : 0.30;
			float sp = spots_field(vec2(u * 1.6, v), freq, dens, rad) * pat_zone * smoothstep(0.07, 0.18, u);
			if (accent_type == 5) {
				// Bioluminescent flank spots (Lantern Queen).
				base = mix(base, pattern_color, sp * 0.85);
				emis += pattern_color * sp * 0.55;
			} else if (accent_type == 3) {
				base = mix(base, pattern_color, sp * 0.24 * smoothstep(0.52, 0.72, v));
			} else {
				base = mix(base, pattern_color, sp * 0.82);
			}
		} else if (pattern_type == 3) {
			// Organic undulating vertical bands (cuttlefish, tusk).
			float warp = (fbm2(vec2(u * 7.0 + pattern_seed, v * 5.0)) - 0.5) * 0.28;
			float b = sin((u * 11.0 + warp * 8.0) * 3.14159);
			float mask = smoothstep(0.05, 0.50, b) * pat_zone * smoothstep(0.08, 0.20, u);
			base = mix(base, pattern_color, mask * 0.62);
		} else if (pattern_type == 4) {
			// Rich 2-octave organic fBM mottling (cod, halibut, wolffish, monkfish, anglerfish).
			float n = fbm2(vec2(u * 11.0 + pattern_seed * 4.0, v * 7.5 + pattern_seed * 2.0));
			float mask = smoothstep(0.42, 0.72, n) * pat_zone;
			base = mix(base, pattern_color, mask * 0.72);
		} else if (pattern_type == 5) {
			// Fine speckles.
			float sp = spots_field(vec2(u * 1.8, v), 28.0, 0.55, 0.28) * pat_zone;
			base = mix(base, pattern_color, sp * 0.70);
		}

		// Species signature accents.
		if (accent_type == 1 && is_flat < 0.5) {
			// Crisp lateral line + subtle bright lateral shimmer.
			float lat_line = exp(-pow((v - 0.54 - 0.04 * sin(u * 3.14159)) / 0.011, 2.0)) * smoothstep(head_u, head_u + 0.05, u) * smoothstep(0.96, 0.86, u);
			base = mix(base, mix(belly_color, pattern_color, 0.45), lat_line * 0.55);
		} else if (accent_type == 3 && is_flat < 0.5) {
			// Signature dark thumbprint blotch (Haddock & John Dory).
			vec2 dp = (vec2(u, v) - vec2(0.35, 0.60)) / vec2(0.044, 0.072);
			float d2 = dot(dp, dp);
			float blotch = 1.0 - smoothstep(0.45, 1.0, d2);
			float halo = (1.0 - smoothstep(0.90, 1.65, d2)) * (1.0 - blotch);
			base = mix(base, mix(belly_color, vec3(0.92, 0.80, 0.42), 0.45), halo * 0.40);
			base = mix(base, vec3(0.06, 0.06, 0.07), blotch * 0.86);
		} else if (accent_type == 6) {
			// Porbeagle: sharp shark countershading + pale trailing flank accent.
			float edge = smoothstep(0.30, 0.42, v);
			base = mix(belly_color, back_color, edge);
		}

		// Curved operculum (gill cover) crease & subtle overlapping highlight.
		if (head_u > 0.01 && is_flat < 0.5) {
			float vt = clamp((v - 0.14) / 0.64, 0.0, 1.0);
			float gill_u = head_u - 0.036 * sin(vt * 3.14159);
			float v_mask = smoothstep(0.12, 0.22, v) * (1.0 - smoothstep(0.70, 0.80, v));
			float crease = exp(-pow((u - gill_u) / 0.008, 2.0)) * v_mask;
			float lip = exp(-pow((u - (gill_u - 0.014)) / 0.012, 2.0)) * v_mask;
			base *= (1.0 - crease * 0.42);
			base += vec3(0.045) * lip;
			// Subtle mouth cleft near the snout.
			float mouth_m = (1.0 - smoothstep(0.05, 0.11, u)) * exp(-pow((v - 0.42) / 0.028, 2.0));
			base *= (1.0 - mouth_m * 0.55);
		}

		// Subtle overlapping micro-scales behind the gill cover.
		float scale_mask = 0.0;
		if (scale_size > 1.0) {
			float behind_head = head_u > 0.01 ? smoothstep(head_u - 0.01, head_u + 0.04, u) : 1.0;
			float body_v = is_flat > 0.5 ? smoothstep(0.45, 0.58, v) : smoothstep(0.18, 0.42, v);
			scale_mask = behind_head * body_v * (1.0 - smoothstep(0.88, 0.98, u));
			vec3 sd = scale_detail(vec2(u, v), scale_size);
			float copper_boost = (accent_type == 7) ? 0.14 : 0.055;
			vec3 rim_tint = (accent_type == 7) ? vec3(0.95, 0.68, 0.30) : vec3(0.88, 0.94, 0.98);
			base = mix(base, rim_tint, sd.z * scale_mask * (copper_boost + sheen * 0.07));
			base *= (1.0 - sd.z * scale_mask * 0.04);
			nmap = normalize(vec3(sd.x * 0.45 * scale_mask, sd.y * 0.45 * scale_mask, 1.0)) * 0.5 + 0.5;
			nmap_depth = 0.24 * scale_mask;
		}

		// Subtle wet flank iridescence (controlled grazing Fresnel pearl-teal shift).
		float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float fres = pow(1.0 - ndv, 3.0);
		vec3 irid = (accent_type == 7) ? vec3(0.92, 0.62, 0.28) : vec3(0.68, 0.86, 0.92);
		base = mix(base, irid, fres * sheen * 0.16 * (0.4 + 0.6 * flank_band));

		col = base;
		rough = mix(0.45, 0.27, sheen * (0.45 + 0.55 * flank_band)) + scale_mask * 0.03;
		spec = mix(0.46, 0.72, sheen);
		metal = (accent_type == 7) ? 0.14 : (sheen * 0.06 * flank_band);

	} else if (part < 0.50) {
		// --- FINS: crisp fin-ray striations & translucent-feel outer edge ---
		float ray_freq = max(param, 6.0);
		float ray = 0.5 + 0.5 * sin(uv.y * ray_freq * 6.28318);
		float ray_sharp = pow(ray, 2.0);
		float root_shade = mix(0.94, 1.18, smoothstep(0.0, 0.88, uv.x));
		float tip_rim = smoothstep(0.80, 1.0, uv.x);
		// Luminous translucent membranes between darker structural fin rays.
		vec3 membrane = col * root_shade;
		col = mix(membrane * 0.90, membrane * 1.16, ray_sharp);
		// Soft pale outer fin edge.
		col = mix(col, mix(fin_color, belly_color, 0.42), tip_rim * 0.28);
		float ray_slope = cos(uv.y * ray_freq * 6.28318) * 0.36 * (1.0 - uv.x * 0.4);
		nmap = normalize(vec3(0.0, ray_slope, 1.0)) * 0.5 + 0.5;
		nmap_depth = 0.26;
		rough = 0.42;
		spec = 0.50;

	} else if (part < 0.75) {
		// --- 3D LAYERED EYE: clean pupil + smooth metallic iris + crisp catchlight ---
		float r = uv.x;
		float ey = uv.y;
		float pupil_m = 1.0 - smoothstep(0.39, 0.46, r);
		float limbal = smoothstep(0.68, 0.80, r) * (1.0 - smoothstep(0.80, 0.92, r));
		float rim_m = smoothstep(0.82, 0.98, r);
		vec3 iris_c = iris_color * (0.88 + 0.20 * ey);
		vec3 eye_col = mix(iris_c, vec3(0.015, 0.015, 0.02), pupil_m);
		eye_col = mix(eye_col, iris_c * 0.48, limbal * 0.55);
		eye_col = mix(eye_col, back_color * 0.78, rim_m);
		// Crisp pinpoint wet catchlight at upper-front pupil edge.
		float catch_d = length(vec2(r - 0.30, ey - 0.76) * vec2(1.2, 1.1));
		float catchlight = 1.0 - smoothstep(0.05, 0.10, catch_d);
		eye_col = mix(eye_col, vec3(1.0, 1.0, 1.0), catchlight * 0.92);
		col = eye_col;
		rough = mix(0.07, 0.38, rim_m);
		spec = 0.90;

	} else if (part < 0.95) {
		// --- CHITIN SHELL / TEETH / RECESSED MOUTH & GILLS ---
		if (param < 0.35) {
			// Damp crustacean shell / tentacles / tubercles.
			float n = fbm2(vec2(uv.x * 12.0 + pattern_seed * 3.0, uv.y * 9.0));
			float mott = smoothstep(0.45, 0.78, n);
			col = mix(col, pattern_color, mott * 0.32);
			rough = 0.48;
			spec = 0.50;
		} else if (param < 0.68) {
			// Ivory teeth / fangs.
			rough = 0.26;
			spec = 0.68;
		} else {
			// Dark mouth interior / shark gill slits.
			rough = 0.85;
			spec = 0.15;
		}

	} else {
		// --- BIOLUMINESCENT ESCA LURE ---
		col = esca_color;
		emis = esca_color * 1.45;
		rough = 0.22;
		spec = 0.65;
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	EMISSION = emis;
	if (nmap_depth > 0.001) {
		NORMAL_MAP = nmap;
		NORMAL_MAP_DEPTH = nmap_depth;
	}
}
