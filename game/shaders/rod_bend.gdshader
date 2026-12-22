shader_type spatial;
// Fishing rod bent by line tension in the vertex shader (works on WebGL2).
// Supports both legacy centred CylinderMesh (use_vertex_color = 0, bend_start = -rod_length*0.5)
// and merged RodModel meshes with origin at grip and tip at +Y (use_vertex_color = 1).

uniform vec3 color : source_color = vec3(0.32, 0.22, 0.14);
uniform vec3 tip_color : source_color = vec3(0.92, 0.32, 0.18);
uniform float bend = 0.0; // 0 = straight, 1 = full bend
uniform vec2 bend_dir = vec2(0.0, 1.0); // rod-local x/z direction of the pull
uniform float rod_length = 2.2;
uniform float bend_start = -1.1;
uniform float use_vertex_color = 0.0;

varying float along;
varying vec3 vcol;

void vertex() {
	float span = max(rod_length - bend_start, 0.1);
	float t = clamp((VERTEX.y - bend_start) / span, 0.0, 1.0);
	float k = bend * t * t;
	VERTEX.xz += bend_dir * k * rod_length * 0.45;
	VERTEX.y -= k * k * rod_length * 0.12;
	along = t;
	vcol = COLOR.rgb;
}

vec3 srgb_to_linear(vec3 c) {
	vec3 lo = c / 12.92;
	vec3 hi = pow((c + 0.055) / 1.055, vec3(2.4));
	return mix(lo, hi, step(vec3(0.04045), c));
}

void fragment() {
	vec3 base = mix(color, tip_color, step(0.94, along));
	vec3 vc = srgb_to_linear(clamp(vcol, 0.0, 1.0));
	ALBEDO = mix(base, vc, use_vertex_color);
	ROUGHNESS = mix(0.55, 0.62, use_vertex_color);
	SPECULAR = 0.35;
}
