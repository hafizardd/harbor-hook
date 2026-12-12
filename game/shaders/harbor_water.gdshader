shader_type spatial;
// Stylized harbor water for gl_compatibility / WebGL2.
// - Gentle vertex swell (two crossing sine trains)
// - Shallow -> deep colour by distance from the pier footprint (analytic, no depth texture)
// - Animated foam rings hugging the pier, pilings, and boat
// - Fresnel sky tint + soft sun glints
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

	// shallow -> deep gradient (shallows hug the quay)
	float depth_mix = smoothstep(0.0, 14.0, d);
	vec3 col = mix(shallow_color, deep_color, depth_mix);

	// soft contact shadow right under the pier edge
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.9, d));

	// animated cell ripples
	float n = noise(p * 1.6 + vec2(t * 0.35, t * 0.22)) * noise(p * 2.7 - vec2(t * 0.28, -t * 0.31));
	col += vec3(0.035, 0.05, 0.05) * smoothstep(0.30, 0.55, n);

	// foam rings (pulse outward from structures)
	float ring = sin(d * 7.5 - t * 2.4) * 0.5 + 0.5;
	float foam_mask = 1.0 - smoothstep(0.0, foam_width, d);
	float foam_noise = noise(p * 5.0 + t * 0.6);
	float foam = foam_mask * smoothstep(0.55, 0.85, ring * 0.6 + foam_noise * 0.5);
	foam = max(foam, (1.0 - smoothstep(0.0, 0.08, d)) * 0.85);
	float boat_foam = (1.0 - smoothstep(-0.2, 0.25, boat_d)) * smoothstep(0.45, 0.8, foam_noise + ring * 0.3) * boat.w * 0.8;
	foam = clamp(max(foam, boat_foam), 0.0, 1.0);
	col = mix(col, foam_color, foam * 0.75);

	// fresnel sky tint
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col = mix(col, sky_color, fres * sky_strength);

	ALBEDO = col;
	ROUGHNESS = mix(0.12, 0.6, foam);
	SPECULAR = 0.55;
}
