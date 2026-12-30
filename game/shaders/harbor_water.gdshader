shader_type spatial;
// Stylized harbor water for gl_compatibility / WebGL2.
// - Gentle vertex swell (three non-orthogonal directional sine trains)
// - Baked shore mask (M11 #49): shallow -> deep colour by distance to Skarra Isle's shore,
//   animated shoreline foam band and soft contact darkening near land
// - Precomputed seamless RGBA noise/FBM texture (noise_tex): replaces ~21 procedural
//   sin-hash noise calls per pixel with 3-5 hardware bilinear lookups + early-out foam branches
// - Unseen-pixel early-outs: pixels under the baked land mask and pixels beyond the
//   farthest possible fog end skip all texture, foam and caustic work (#251)
// - Capped warm glints from the sun and lanterns (light()): broken up by the ripples and
//   never brighter than glint_strength, so a low sun cannot blow out to white (#150)
render_mode cull_disabled;

// Seconds of harbor time (WorldTime); stands still while the game is paused.
global uniform float world_time;
uniform vec3 shallow_color : source_color = vec3(0.36, 0.66, 0.66);
uniform vec3 deep_color : source_color = vec3(0.10, 0.30, 0.38);
uniform vec3 foam_color : source_color = vec3(0.93, 0.97, 0.96);
uniform vec3 sky_color : source_color = vec3(0.70, 0.84, 0.90);
uniform float sky_strength = 0.35;
uniform float wave_height = 0.07;
uniform float time_scale = 1.0;
// Rectangles (center.x, center.z, half.x, half.z) the foam hugs.
uniform vec4 rect_a = vec4(0.0, 0.0, 5.7, 4.5);
uniform vec4 rect_b = vec4(4.2, 5.4, 1.6, 2.1);
// Moving boat footprint (x, z, radius, strength)
uniform vec4 boat = vec4(-3.0, 6.2, 1.6, 1.0);
uniform float foam_width = 0.32;
// Shore mask (tools/bake_shore_mask.gd): R = offshore distance 0..1 (1 at >= 12 m),
// world bounds (min_x, min_z, width, depth). Border pixels are open water.
uniform sampler2D shore_mask : filter_linear, repeat_disable;
uniform vec4 shore_bounds = vec4(-48.0, -48.0, 96.0, 96.0);
uniform float use_shore_mask = 0.0;
// Seamless RGBA noise texture (HarborArt.water_noise_texture): R/G value noise, B/A 3-octave FBM.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
// Foam band width in mask-R units (0.085 * 12 m = ~1.02 m).
uniform float shore_foam_width = 0.085;
// Most light one source can add as a reflection, and how tight the reflected path is.
uniform float glint_strength : hint_range(0.0, 1.0) = 0.42;
uniform float glint_focus : hint_range(4.0, 256.0) = 260.0;
// Seabed seen through the shallows, and how the fishing ground colours the water.
uniform vec3 bed_color : source_color = vec3(0.74, 0.70, 0.52);
uniform vec3 weed_color : source_color = vec3(0.20, 0.36, 0.28);
uniform vec3 water_tint = vec3(1.0);
uniform float water_depth = 1.0; // darkness of the open water, 1 = harbor
uniform float open_bed = 0.0; // bed visible away from the shore too (shallow grounds)
uniform float simple_water = 0.0; // Low graphics preset: skips seabed/caustics/lace foam
// Farthest weather fog end is 125 m (clear); max zoom-out adds 15.9 m (DioramaCamera.fog_shift),
// so anything past 141 m of view depth is 100% fogged in every state and its detail is invisible.
uniform float fully_fogged_distance = 141.0;

varying vec3 world_pos;
varying float view_depth; // view-space z (distance along the camera axis); fog uses the same depth
varying float glint_mask; // set in fragment(), read in light()

const float INV_CELL = 0.125; // matches FastNoiseLite 8-cell seamless tile

float rect_dist(vec2 p, vec4 r) {
	vec2 d = abs(p - r.xy) - r.zw;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// Rotated 2D matrix (~37 deg) to break any axis-aligned repetition.
vec2 rot2(vec2 p) {
	return vec2(p.x * 0.7986 - p.y * 0.6018, p.x * 0.6018 + p.y * 0.7986);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = world_time * time_scale;
	// Sum of 3 non-orthogonal directional swells (no sin*cos checkerboard grid).
	const vec2 D1 = vec2(0.86, 0.51);
	const vec2 D2 = vec2(-0.42, 0.91);
	const vec2 D3 = vec2(0.28, -0.96);
	float ph1 = dot(wp.xz, D1) * 0.52 + t * 1.05;
	float ph2 = dot(wp.xz, D2) * 0.78 - t * 0.85;
	float ph3 = dot(wp.xz, D3) * 1.17 + t * 1.45;
	VERTEX.y += (sin(ph1) * 0.55 + sin(ph2) * 0.32 + sin(ph3) * 0.18) * wave_height;
	// Analytic normal from the directional swell sum.
	vec2 grad = D1 * (0.52 * 0.55 * cos(ph1))
		+ D2 * (0.78 * 0.32 * cos(ph2))
		+ D3 * (1.17 * 0.18 * cos(ph3));
	NORMAL = normalize(vec3(-grad.x * wave_height * 2.0, 1.0, -grad.y * wave_height * 2.0));
	world_pos = wp;
	view_depth = -(VIEW_MATRIX * (MODEL_MATRIX * vec4(VERTEX, 1.0))).z;
}

void fragment() {
	vec2 p = world_pos.xz;
	bool masked = use_shore_mask > 0.5;
	float shore_r = 1.0;
	// Beyond the fog wall: fog replaces the whole colour, so skip every expensive fetch.
	bool unseen = view_depth > fully_fogged_distance;
	if (!unseen && masked) {
		vec2 uv = (p - shore_bounds.xy) / shore_bounds.zw;
		if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
			vec2 shore = texture(shore_mask, uv).rg;
			// The baked G channel is the land mask: water under solid ground is never seen.
			unseen = shore.g > 0.5;
			shore_r = shore.r;
		}
	}

	if (unseen) {
		ALBEDO = deep_color;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		glint_mask = 0.0;
	} else {
		float t = world_time * time_scale;
		float d = min(rect_dist(p, rect_a), rect_dist(p, rect_b));
		float boat_d = length(p - boat.xy) - boat.z;

		// shallow -> deep gradient: baked shore distance when available, analytic fallback otherwise
		float analytic_mix = smoothstep(0.0, 14.0, d);
		float depth_mix = masked ? mix(smoothstep(0.10, 0.95, shore_r), analytic_mix, 0.2) : analytic_mix;
		vec3 col = mix(shallow_color, deep_color, depth_mix);

		// Open water sinks into the dark.
		col *= water_tint * (1.0 - 0.24 * water_depth * smoothstep(0.35, 1.0, depth_mix));

		if (simple_water > 0.5) {
			if (masked && shore_r < 0.12) {
				col *= mix(0.82, 1.0, smoothstep(0.0, 0.12, shore_r));
			}
			if (d < 0.9) {
				col *= mix(0.72, 1.0, smoothstep(0.0, 0.9, d));
			}
			float foam = (1.0 - smoothstep(0.0, 0.12, d)) * 0.78;
			if (masked && shore_r < shore_foam_width * 0.65) {
				foam = max(foam, (1.0 - smoothstep(0.0, shore_foam_width * 0.65, shore_r)) * 0.65);
			}
			col = mix(col, foam_color, foam * 0.75);
			float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			col = mix(col, sky_color, fres * fres * fres * sky_strength);
			glint_mask = 0.65 * (1.0 - foam);
		} else {
			// Clear shallows: sand, stones and weed on the bed, shifted by the view angle.
			float bed_see = masked ? 1.0 - smoothstep(0.03, 0.42, shore_r) : 0.0;
			if (open_bed > 0.001) {
				float ob = texture(noise_tex, (p * 0.085 + vec2(4.0, 9.0)) * INV_CELL).r;
				bed_see = max(bed_see, open_bed * smoothstep(0.30, 0.62, ob));
			}
			if (bed_see > 0.01) {
				vec3 to_eye = normalize(CAMERA_POSITION_WORLD - world_pos);
				float sink = 0.25 + min(shore_r, 0.42) * 3.6;
				vec2 bp = p - to_eye.xz / max(to_eye.y, 0.25) * sink;
				vec2 refract_n = texture(noise_tex, (p * 1.1 + vec2(t * 0.35, -t * 0.31)) * INV_CELL).rg;
				bp += refract_n * 0.22;
				vec2 bed_n = texture(noise_tex, (rot2(bp) * 0.85 + vec2(7.0, 2.0)) * INV_CELL).rg;
				float weed = smoothstep(0.52, 0.70, bed_n.r);
				float stones = smoothstep(0.62, 0.74, bed_n.g) * (1.0 - weed);
				vec3 bed = mix(bed_color, weed_color, weed * 0.85);
				bed = mix(bed, vec3(0.42, 0.45, 0.43), stones * 0.7);
				float caust_a = texture(noise_tex, (bp * 1.5 + vec2(t * 0.22, t * 0.13)) * INV_CELL).r;
				float caust_b = texture(noise_tex, (rot2(bp) * 1.7 - vec2(t * 0.17, t * 0.2)) * INV_CELL).g;
				float net = 1.0 - abs(caust_a - caust_b) * 5.0;
				bed += vec3(0.14, 0.17, 0.13) * smoothstep(0.35, 1.0, net);
				bed *= mix(shallow_color * 1.35, vec3(1.0), 0.35) * clamp(dot(shallow_color, vec3(0.55)), 0.15, 1.0);
				col = mix(col, bed, bed_see * mix(0.62, 0.34, smoothstep(0.0, 0.42, shore_r)));
			}

			// soft contact shadow near the shore and right under the pier edge
			if (masked && shore_r < 0.12) {
				col *= mix(0.82, 1.0, smoothstep(0.0, 0.12, shore_r));
			}
			if (d < 0.9) {
				col *= mix(0.72, 1.0, smoothstep(0.0, 0.9, d));
			}

			// Organic domain-warped water caustics/ripples (3 texture fetches instead of 8 procedural noises).
			vec2 drift_a = p * 0.30 + vec2(t * 0.045, -t * 0.032);
			vec2 warp = texture(noise_tex, drift_a * INV_CELL).rg - 0.5;
			vec4 fbm_a = texture(noise_tex, (p * 0.24 + warp * 0.55 + vec2(-t * 0.028, t * 0.036)) * INV_CELL);
			vec4 fbm_b = texture(noise_tex, (rot2(p) * 0.48 + warp * 0.45 + vec2(t * 0.052, t * 0.022)) * INV_CELL);
			float broad = fbm_a.b;
			float crest = fbm_b.a;
			col += vec3(0.026, 0.042, 0.046) * smoothstep(0.46, 0.78, broad);
			col += vec3(0.032, 0.048, 0.048) * smoothstep(0.60, 0.86, crest);

			// Soft rotated foam noise: only evaluated near pier, boat or shoreline.
			float foam = 0.0;
			bool near_pier = d < foam_width;
			bool near_boat = boat_d < 0.25 && boat.w > 0.001;
			bool near_shore = masked && shore_r < shore_foam_width * 1.45;
			if (near_pier || near_boat || near_shore) {
				float foam_noise = texture(noise_tex, (rot2(p) * 3.4 + vec2(t * 0.28, -t * 0.19)) * INV_CELL).r * 0.6
					+ texture(noise_tex, (p * 5.8 + vec2(-t * 0.22, t * 0.31)) * INV_CELL).g * 0.4;
				if (near_pier || near_boat) {
					float ring = sin(d * 7.0 - t * 2.2 + warp.x * 2.4) * 0.5 + 0.5;
					if (near_pier) {
						float foam_mask = 1.0 - smoothstep(0.0, foam_width, d);
						foam = foam_mask * smoothstep(0.54, 0.84, ring * 0.58 + foam_noise * 0.52);
						foam = max(foam, (1.0 - smoothstep(0.0, 0.08, d)) * 0.85);
					}
					if (near_boat) {
						float boat_foam = (1.0 - smoothstep(-0.2, 0.25, boat_d)) * smoothstep(0.45, 0.8, foam_noise + ring * 0.3) * boat.w * 0.8;
						foam = max(foam, boat_foam);
					}
				}
				if (near_shore) {
					float sn1 = texture(noise_tex, (p * 0.52 + vec2(t * 0.08, -t * 0.06)) * INV_CELL).b;
					float band_w = shore_foam_width * (0.72 + 0.28 * sn1 + 0.16 * sin(p.x * 0.47 - p.y * 0.39 + t * 0.35));
					float surge = sin(t * 1.3 + sn1 * 5.2 + shore_r * 44.0) * 0.5 + 0.5;
					float edge = 1.0 - smoothstep(0.0, band_w * 0.42, shore_r);
					float lace = (1.0 - smoothstep(band_w * 0.32, band_w, shore_r)) * smoothstep(0.50, 0.85, foam_noise * 0.5 + surge * 0.5);
					float shore_foam = max(edge * (0.55 + 0.30 * foam_noise), lace * 0.72);
					foam = max(foam, shore_foam);
				}
				foam = clamp(foam, 0.0, 1.0);
				col = mix(col, foam_color, foam * 0.75);
			}

			// fresnel sky tint
			float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
			fres = fres * fres * fres;
			col = mix(col, sky_color, fres * sky_strength);

			// Ripples cut the reflected path into soft dashes; foam does not shine.
			// Reuse already-sampled fbm_a.r / fbm_b.g channels (saves 1 full-screen texture fetch).
			float dashes = mix(fbm_a.r, fbm_b.g, 0.5);
			glint_mask = mix(0.42, 1.0, smoothstep(0.34, 0.74, dashes * 0.65 + crest * 0.35)) * (1.0 - foam);
		}

		ALBEDO = col;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0; // light() draws the reflection
	}
}

void light() {
	vec3 tint = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += tint * ATTENUATION * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (glint_mask > 0.001) {
		float facing = max(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0);
		// Skip pow() on the ~95% of fragments outside the specular highlight cone (0.72^52 < 1e-7).
		if (facing > 0.72) {
			// Keep the hue but cap the brightness, whatever the light's energy.
			tint /= max(1.0, max(tint.r, max(tint.g, tint.b)));
			// A tight bright path inside a wide faint glow; the two weights add up to 1.
			float lobe = simple_water > 0.5
				? pow(facing, glint_focus * 0.35) * 0.85
				: pow(facing, glint_focus) * 0.72 + pow(facing, glint_focus * 0.2) * 0.28;
			SPECULAR_LIGHT += tint * min(ATTENUATION, 1.0) * lobe * glint_mask * glint_strength;
		}
	}
}
