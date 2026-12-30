shader_type spatial;
// Swim shader for underwater 3D fish (fishing view + aquarium): body-accurate
// swim kinematics (6 modes), crisp procedural species markings, operculum &
// layered eyes, directional wet sun glint, subtle underwater caustic shimmer,
// and depth tint.
//
// depth_test_disabled is deliberate: the harbor water is opaque, and the fish
// sit at their real depth (y = -depth) so they read cleanly through the water
// surface. Compatibility / WebGL2 only, zero texture fetches, no shadow maps.

render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

// Seconds of harbor time (WorldTime); stands still while the game is paused.
global uniform float world_time;
uniform float swim_speed = 6.0;
uniform float swim_amp = 0.08;
uniform float swim_phase = 0.0;
uniform int swim_mode = 0; // 0 carangiform, 1 flatfish, 2 squid, 3 thunniform, 4 anguilliform, 5 crustacean
uniform float opacity = 0.9;
uniform float depth_fade = 0.0;
uniform vec3 water_tint : source_color = vec3(0.10, 0.30, 0.38);
uniform float highlight = 0.0;
uniform vec3 highlight_color : source_color = vec3(1.0, 0.86, 0.45);
uniform float caustic_strength = 0.22;

uniform vec3 back_color : source_color = vec3(0.45, 0.60, 0.68);
uniform vec3 belly_color : source_color = vec3(0.92, 0.95, 0.96);
uniform vec3 fin_color : source_color = vec3(0.30, 0.45, 0.55);
uniform vec3 pattern_color : source_color = vec3(0.20, 0.35, 0.45);
uniform vec3 iris_color : source_color = vec3(0.84, 0.78, 0.56);
uniform vec3 esca_color : source_color = vec3(1.0, 0.86, 0.40);

uniform int pattern_type = 0;
uniform int accent_type = 0;
uniform float head_u = 0.25;
uniform float sheen = 0.55;
uniform float pattern_seed = 0.0;
uniform float is_flat = 0.0;
uniform float use_palette = 0.0; // 1.0 when configured via FishMaterials; 0.0 keeps legacy vertex-color fallback

varying vec3 v_world_pos;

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

float spots_fast(vec2 uv, float freq, float density, float radius) {
	vec2 g = uv * freq + vec2(pattern_seed * 7.3, pattern_seed * 3.1);
	vec2 id = floor(g);
	vec2 f = fract(g);
	float m = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 off = vec2(float(x), float(y));
			vec2 rnd = hash22(id + off);
			if (rnd.x > density) {
				float d = length(f - (off + 0.22 + 0.56 * rnd));
				float r = radius * (0.65 + 0.55 * rnd.y);
				m = max(m, 1.0 - smoothstep(r * 0.45, r, d));
			}
		}
	}
	return m;
}

void vertex() {
	// Nose is +X, tail -X: along runs 0 at the head to 1 at the tail.
	float along = clamp(0.5 - VERTEX.x, 0.0, 1.0);
	float t = world_time * swim_speed + swim_phase;
	if (swim_mode == 1) {
		// Flatfish: vertical undulation + gentle perimeter fin-skirt wave.
		float edge = clamp(abs(VERTEX.z) * 4.5, 0.0, 1.0);
		float body_w = sin(t - along * 5.0) * swim_amp * pow(along, 1.3);
		float fringe_w = sin(t * 1.25 - along * 8.5) * swim_amp * 0.45 * edge;
		VERTEX.y += body_w + fringe_w;
	} else if (swim_mode == 2) {
		// Squid / Cuttlefish: rhythmic mantle jet-pulse + trailing tentacle sway.
		float mantle = smoothstep(0.18, 0.55, along);
		float pulse = 1.0 + sin(t * 1.4 - along * 5.0) * swim_amp * 0.85 * mantle;
		VERTEX.yz *= pulse;
		float tent = 1.0 - smoothstep(0.0, 0.22, along);
		VERTEX.y += sin(t * 1.6 + VERTEX.z * 18.0) * swim_amp * 0.35 * tent;
	} else if (swim_mode == 3) {
		// Thunniform (tuna & shark): stiff muscular torso, brisk rear tail beat.
		float head_yaw = -sin(t) * swim_amp * 0.14 * (1.0 - along);
		float tail_w = sin(t * 1.15 - along * 4.2) * swim_amp * pow(along, 2.35);
		VERTEX.z += head_yaw + tail_w;
	} else if (swim_mode == 4) {
		// Anguilliform (eel & garfish): full-body travelling S-wave.
		float wave = sin(t - along * 7.8) * swim_amp * (0.22 + 0.85 * along);
		VERTEX.z += wave;
	} else if (swim_mode == 5) {
		// Crustacean (lobster & crab): rigid shell with gentle hover/scuttle bob.
		VERTEX.y += sin(t * 0.9) * swim_amp * 0.18;
		VERTEX.z += sin(t * 0.65) * swim_amp * 0.12;
	} else {
		// Carangiform (slim, round, angler, blob): subtle head counter-yaw + graceful tail sweep.
		float head_yaw = -sin(t - 0.4) * swim_amp * 0.18 * pow(1.0 - along, 1.6);
		float tail_w = sin(t - along * 4.8) * swim_amp * pow(along, 1.55);
		VERTEX.z += head_yaw + tail_w;
	}
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 vdir = normalize(VIEW);
	float part = UV2.x;
	float param = UV2.y;
	vec3 base = srgb_to_linear(clamp(COLOR.rgb, 0.0, 1.0));
	bool is_emissive = part > 0.95;

	if (use_palette > 0.5) {
		if (part < 0.20) {
			float u = UV.x;
			float v = UV.y;
			float cs = is_flat > 0.5 ? smoothstep(0.36, 0.54, v) : smoothstep(0.16, 0.68, v);
			base = mix(belly_color, back_color, cs);
			base = mix(base, back_color * 0.82, smoothstep(0.76, 1.0, v) * (1.0 - is_flat * 0.65));
			float pat_zone = is_flat > 0.5 ? smoothstep(0.44, 0.56, v) : smoothstep(0.24, 0.42, v);
			if (pattern_type == 1) {
				float freq = (accent_type == 2) ? 32.0 : 18.0;
				float bar = sin((u * freq + v * 3.0) * 3.14159);
				float vz = (accent_type == 2) ? smoothstep(0.50, 0.64, v) : pat_zone;
				base = mix(base, pattern_color, smoothstep(0.2, 0.6, bar) * vz * 0.65);
			} else if (pattern_type == 2) {
				float sp = spots_fast(vec2(u * 1.6, v), (accent_type == 4) ? 11.5 : 14.5, 0.50, 0.32) * pat_zone;
				float strength = (accent_type == 3) ? 0.24 * smoothstep(0.52, 0.72, v) : 0.80;
				base = mix(base, pattern_color, sp * strength);
			} else if (pattern_type == 3) {
				float b = sin((u * 11.0 + vnoise(vec2(u * 6.0, v * 4.0)) * 2.0) * 3.14159);
				base = mix(base, pattern_color, smoothstep(0.05, 0.5, b) * pat_zone * 0.60);
			} else if (pattern_type == 4) {
				float mn = vnoise(vec2(u * 10.0 + pattern_seed * 4.0, v * 7.0));
				base = mix(base, pattern_color, smoothstep(0.44, 0.72, mn) * pat_zone * 0.68);
			}
			if (accent_type == 3 && is_flat < 0.5) {
				vec2 dp = (vec2(u, v) - vec2(0.35, 0.60)) / vec2(0.044, 0.072);
				base = mix(base, vec3(0.06, 0.06, 0.07), (1.0 - smoothstep(0.45, 1.0, dot(dp, dp))) * 0.86);
			}
			if (head_u > 0.01 && is_flat < 0.5) {
				float vt = clamp((v - 0.14) / 0.64, 0.0, 1.0);
				float gill_u = head_u - 0.036 * sin(vt * 3.14159);
				float crease = exp(-pow((u - gill_u) / 0.009, 2.0)) * smoothstep(0.12, 0.22, v) * (1.0 - smoothstep(0.70, 0.80, v));
				base *= (1.0 - crease * 0.38);
			}
		} else if (part < 0.50) {
			float ray = 0.5 + 0.5 * sin(UV.y * max(param, 6.0) * 6.28318);
			base *= mix(0.84, 1.12, ray * ray);
		} else if (part < 0.75) {
			float r = UV.x;
			float pupil_m = 1.0 - smoothstep(0.38, 0.45, r);
			base = mix(iris_color, vec3(0.015, 0.015, 0.02), pupil_m);
		} else if (is_emissive) {
			base = esca_color * 1.35;
		}
	}

	// Soft key light from overhead sun + wet Blinn-Phong specular glint.
	vec3 light_dir = normalize(vec3(0.30, 0.90, 0.32));
	float ndl = dot(n, light_dir);
	float form = 0.62 + 0.44 * (ndl * 0.5 + 0.5);
	vec3 col = is_emissive ? base : (base * form);

	if (!is_emissive) {
		vec3 h = normalize(light_dir + vdir);
		float spec_pow = (part > 0.55 && part < 0.75) ? 48.0 : mix(14.0, 32.0, sheen);
		float glint = pow(max(dot(n, h), 0.0), spec_pow) * mix(0.16, 0.48, sheen);
		col += vec3(0.88, 0.96, 1.0) * glint * (1.0 - depth_fade * 0.75);

		// Subtle rotated non-grid underwater caustic shimmer across dorsal back.
		if (caustic_strength > 0.001) {
			vec2 cw = v_world_pos.xz * 1.15;
			float c1 = sin(cw.x * 1.7 + cw.y * 1.1 + world_time * 1.9);
			float c2 = sin(-cw.x * 1.2 + cw.y * 2.1 - world_time * 1.5 + c1 * 0.6);
			float caustic = pow(clamp(0.5 + 0.5 * c1 * c2, 0.0, 1.0), 3.0);
			float top_mask = clamp(n.y * 0.8 + 0.25, 0.0, 1.0);
			col += vec3(0.45, 0.72, 0.78) * caustic * caustic_strength * top_mask * (1.0 - depth_fade);
		}

		// Subtle dark silhouette edge so small fish read cleanly against teal water.
		float facing = abs(dot(n, vdir));
		float rim = 1.0 - smoothstep(0.0, 0.52, facing);
		col *= mix(1.0, 0.58, rim * 0.68);
	}

	col = mix(col, water_tint, clamp(depth_fade, 0.0, 1.0) * (is_emissive ? 0.35 : 1.0));
	col = mix(col, highlight_color, clamp(highlight, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(opacity, 0.0, 1.0);
}
