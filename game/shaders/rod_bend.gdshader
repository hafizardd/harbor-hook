shader_type spatial;
// Fishing rod bent by line tension in the vertex shader (works on WebGL2).
// The mesh is a tapered cylinder centred on its origin, rod_length tall.

uniform vec3 color : source_color = vec3(0.32, 0.22, 0.14);
uniform vec3 tip_color : source_color = vec3(0.92, 0.32, 0.18);
uniform float bend = 0.0; // 0 = straight, 1 = full bend
uniform vec2 bend_dir = vec2(0.0, 1.0); // rod-local x/z direction of the pull
uniform float rod_length = 2.2;

varying float along;

void vertex() {
	float t = clamp(VERTEX.y / rod_length + 0.5, 0.0, 1.0);
	float k = bend * t * t;
	VERTEX.xz += bend_dir * k * rod_length * 0.45;
	VERTEX.y -= k * k * rod_length * 0.12;
	along = t;
}

void fragment() {
	ALBEDO = mix(color, tip_color, step(0.94, along));
	ROUGHNESS = 0.55;
}
