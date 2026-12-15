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

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * time_scale;
	float w1 = sin(wp.x * 0.55 + t * 1.10) * cos(wp.z * 0.42 + t * 0.80);
	float w2 = sin((wp.x + wp.z) * 0.9 - t * 1.6) * 0.45;
	VERTEX.y += (w1 + w2) * wave_height;
	// approximate normal from the analytic derivative
	float dx = 0.55 * cos(wp.x * 0.55 + t * 1.10) * cos(wp.z * 0.42 + t * 0.80) + 0.405 * cos((wp.x + wp.z) * 0.9 - t * 1.6);
	float dz = -0.42 * sin(wp.x * 0.55 + t * 1.10) * sin(wp.z * 0.42 + t * 0.80) + 0.405 * cos((wp.x + wp.z) * 0.9 - t * 1.6);
	NORMAL = normalize(vec3(-dx * wave_height * 2.2, 1.0, -dz * wave_height * 2.2));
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

	// animated cell ripples (cheap sine interference; no extra noise samples)
	float rn = 0.5 + 0.5 * sin(p.x * 1.6 + t * 1.25) * sin(p.y * 1.35 - t * 0.95 + p.x * 0.35);
	float n = rn * rn;
	col += vec3(0.035, 0.05, 0.05) * smoothstep(0.14, 0.42, n);

	// foam rings (pulse outward from structures)
	float ring = sin(d * 7.5 - t * 2.4) * 0.5 + 0.5;
	float foam_mask = 1.0 - smoothstep(0.0, foam_width, d);
	float foam_noise = noise(p * 5.0 + t * 0.6);
	float foam = foam_mask * smoothstep(0.55, 0.85, ring * 0.6 + foam_noise * 0.5);
	foam = max(foam, (1.0 - smoothstep(0.0, 0.08, d)) * 0.85);
	float boat_foam = (1.0 - smoothstep(-0.2, 0.25, boat_d)) * smoothstep(0.45, 0.8, foam_noise + ring * 0.3) * boat.w * 0.8;
	foam = clamp(max(foam, boat_foam), 0.0, 1.0);

	// shoreline foam band (one texture sample above; sine surge + shared foam noise)
	if (masked) {
		float sn1 = 0.5 + 0.5 * sin(p.x * 1.9 - p.y * 1.3 + t * 1.1);
		float sn2 = foam_noise;
		float band_w = shore_foam_width * (0.72 + 0.25 + 0.25 * sin(p.x * 0.55 + p.y * 0.4 + t * 0.35));
		float surge = sin(t * 1.3 + sn1 * 5.0 + shore_r * 46.0) * 0.5 + 0.5;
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
