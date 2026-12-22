shader_type spatial;
// Lightweight wind sway shader for flags, pennants and draped nets (gl_compatibility / WebGL2 safe).
render_mode cull_disabled, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(0.66, 0.20, 0.16, 1.0);
uniform bool use_vertex_color = false;
uniform float roughness_val = 0.86;
uniform float wind_strength = 0.45;
uniform vec2 wind_dir = vec2(1.0, 0.25);
uniform float flutter_speed = 3.2;
uniform float anchor_x = 0.0;

void vertex() {
	float dist = max(0.0, VERTEX.x - anchor_x);
	float flex = clamp(dist, 0.0, 2.0);
	float t = TIME * (flutter_speed + wind_strength * 2.2);
	float wave = sin(t - dist * 3.8) * 0.14 + sin(t * 1.7 + dist * 2.1) * 0.05;
	vec2 nd = normalize(wind_dir + vec2(0.0001, 0.0));
	VERTEX.z += wave * flex * (0.35 + wind_strength * 0.85);
	VERTEX.x += nd.x * wind_strength * 0.08 * flex;
	VERTEX.y -= abs(wave) * 0.06 * flex;
}

void fragment() {
	ALBEDO = use_vertex_color ? (COLOR.rgb * albedo_color.rgb) : albedo_color.rgb;
	ROUGHNESS = roughness_val;
	SPECULAR = 0.22;
}
