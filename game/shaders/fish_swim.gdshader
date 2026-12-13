shader_type spatial;
// Swim shader for the code-built M9 fish (#32 #33): one cheap vertex wave for
// every species, fake clay form shading, depth tint instead of a depth texture.
//
// depth_test_disabled is deliberate: the harbor water is opaque, and the fish
// now sit at their real depth (y = -depth). They must read through the surface.
// The fragment tint and opacity keep them underwater; the water surface itself
// is drawn normally. Compatibility / WebGL2 only, no lights and no shadow maps.

render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;

uniform float swim_speed = 6.0;
uniform float swim_amp = 0.08;
uniform float swim_phase = 0.0;
uniform int swim_mode = 0; // 0 lateral (Z), 1 vertical (Y, flatfish), 2 pulse (squid)
uniform float opacity = 0.9;
uniform float depth_fade = 0.0;
uniform vec3 water_tint : source_color = vec3(0.10, 0.30, 0.38);
uniform float highlight = 0.0;
uniform vec3 highlight_color : source_color = vec3(1.0, 0.86, 0.45);

// Vertex colours arrive in sRGB (the mesh palette). Convert once, here.
vec3 srgb_to_linear(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), c));
}

void vertex() {
	// Nose is +X, tail -X: along runs 0 at the head to 1 at the tail.
	float along = clamp(0.5 - VERTEX.x, 0.0, 1.0);
	float amp = swim_amp * pow(along, 1.5);
	float t = TIME * swim_speed + swim_phase;
	if (swim_mode == 2) {
		float pulse = 1.0 + sin(t * 1.6 - along * 6.0) * (0.30 + along) * amp;
		VERTEX.yz *= pulse;
	} else {
		float wave = sin(t - along * 4.5) * amp;
		if (swim_mode == 1) {
			VERTEX.y += wave;
		} else {
			VERTEX.z += wave;
		}
	}
}

void fragment() {
	// Fixed soft key from above and slightly forward: flat normals give the
	// faceted clay look, so a single dot product is enough.
	vec3 n = normalize(NORMAL);
	float ndl = dot(n, normalize(vec3(0.30, 0.90, 0.32)));
	float form = 0.66 + 0.40 * (ndl * 0.5 + 0.5);
	vec3 col = srgb_to_linear(clamp(COLOR.rgb, 0.0, 1.0)) * form;
	// Subtle dark edge: the silhouette separates from the teal water even at
	// 1280x720 where a small fish is only a few pixels wide.
	float facing = abs(dot(n, normalize(VIEW)));
	float rim = 1.0 - smoothstep(0.0, 0.55, facing);
	col *= mix(1.0, 0.55, rim * 0.75);
	col = mix(col, water_tint, clamp(depth_fade, 0.0, 1.0));
	col = mix(col, highlight_color, clamp(highlight, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(opacity, 0.0, 1.0);
}
