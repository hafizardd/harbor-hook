shader_type spatial;
// Stylized harbor water for gl_compatibility / WebGL2.
// - Gentle vertex swell (two crossing sine trains)
// - Baked shore mask (M11 #49): shallow -> deep colour by distance to Skarra Isle's shore,
//   animated shoreline foam band and soft contact darkening near land
// - Fallback (no mask): shallow -> deep colour by distance from the pier footprint (analytic)
// - Foam rings hugging the pier, pilings, and boat, plus fresnel sky tint and soft sun glints
render_mode cull_disabled, specular_schlick_ggx;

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
// Foam band width in mask-R units (0.085 * 12 m = ~1.02 m).
uniform float shore_foam_width = 0.085;

varying vec3 world_pos;

float rect_dist(vec2 p, vec4 r) {
	vec2 d = abs(p - r.xy) - r.zw;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Rotated 2D matrix (~37 deg) to break any axis-aligned grid repetition.
vec2 rot2(vec2 p) {
	return vec2(p.x * 0.7986 - p.y * 0.6018, p.x * 0.6018 + p.y * 0.7986);
}

float smooth_fbm(vec2 p) {
	float v = noise(p) * 0.58;
	p = rot2(p) * 1.93 + vec2(11.3, 4.7);
	v += noise(p) * 0.28;
	p = rot2(p) * 2.07 + vec2(-5.1, 9.2);
	v += noise(p) * 0.14;
	return v;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * time_scale;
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
}

void fragment() {
	vec2 p = world_pos.xz;
	float t = TIME * time_scale;
	float d = min(rect_dist(p, rect_a), rect_dist(p, rect_b));
	float boat_d = length(p - boat.xy) - boat.z;

	bool masked = use_shore_mask > 0.5;
	float shore_r = 1.0;
	if (masked) {
		vec2 uv = (p - shore_bounds.xy) / shore_bounds.zw;
		if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
			shore_r = texture(shore_mask, uv).r;
		} else {
			shore_r = 1.0; // outside the map: open deep water
		}
	}

	// shallow -> deep gradient: baked shore distance when available, analytic fallback otherwise
	float analytic_mix = smoothstep(0.0, 14.0, d);
	float depth_mix = analytic_mix;
	if (masked) {
		depth_mix = mix(smoothstep(0.10, 0.95, shore_r), analytic_mix, 0.2);
	}
	vec3 col = mix(shallow_color, deep_color, depth_mix);

	// soft contact shadow near the shore and right under the pier edge
	if (masked) {
		col *= mix(0.82, 1.0, smoothstep(0.0, 0.12, shore_r));
	}
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.9, d));

	// Organic domain-warped water caustics/ripples (zero grid/checkerboard).
	vec2 drift_a = p * 0.30 + vec2(t * 0.045, -t * 0.032);
	vec2 warp = vec2(noise(drift_a + vec2(3.1, 1.7)), noise(rot2(drift_a) + vec2(-2.4, 5.3))) - 0.5;
	float broad = smooth_fbm(p * 0.24 + warp * 0.55 + vec2(-t * 0.028, t * 0.036));
	float crest = smooth_fbm(rot2(p) * 0.48 + warp * 0.45 + vec2(t * 0.052, t * 0.022));
	col += vec3(0.026, 0.042, 0.046) * smoothstep(0.46, 0.78, broad);
	col += vec3(0.032, 0.048, 0.048) * smoothstep(0.60, 0.86, crest);

	// Soft rotated foam noise so pier and shore lace never looks grid-aligned.
	float ring = sin(d * 7.0 - t * 2.2 + warp.x * 2.4) * 0.5 + 0.5;
	float foam_mask = 1.0 - smoothstep(0.0, foam_width, d);
	float foam_noise = noise(rot2(p) * 3.4 + vec2(t * 0.28, -t * 0.19)) * 0.6
		+ noise(p * 5.8 + vec2(-t * 0.22, t * 0.31)) * 0.4;
	float foam = foam_mask * smoothstep(0.54, 0.84, ring * 0.58 + foam_noise * 0.52);
	foam = max(foam, (1.0 - smoothstep(0.0, 0.08, d)) * 0.85);
	float boat_foam = (1.0 - smoothstep(-0.2, 0.25, boat_d)) * smoothstep(0.45, 0.8, foam_noise + ring * 0.3) * boat.w * 0.8;
	foam = clamp(max(foam, boat_foam), 0.0, 1.0);

	// shoreline foam band (organic surge + rotated dual noise)
	if (masked) {
		float sn1 = smooth_fbm(p * 0.52 + vec2(t * 0.08, -t * 0.06));
		float sn2 = foam_noise;
		float band_w = shore_foam_width * (0.72 + 0.28 * sn1 + 0.16 * sin(p.x * 0.47 - p.y * 0.39 + t * 0.35));
		float surge = sin(t * 1.3 + sn1 * 5.2 + shore_r * 44.0) * 0.5 + 0.5;
		float edge = 1.0 - smoothstep(0.0, band_w * 0.42, shore_r);
		float lace = (1.0 - smoothstep(band_w * 0.32, band_w, shore_r)) * smoothstep(0.50, 0.85, sn2 * 0.5 + surge * 0.5);
		float shore_foam = edge * (0.55 + 0.30 * sn2);
		shore_foam = max(shore_foam, lace * 0.72);
		foam = clamp(max(foam, shore_foam), 0.0, 1.0);
	}
	col = mix(col, foam_color, foam * 0.75);

	// fresnel sky tint
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col = mix(col, sky_color, fres * sky_strength);

	ALBEDO = col;
	ROUGHNESS = mix(0.12, 0.6, foam);
	SPECULAR = 0.55;
}
