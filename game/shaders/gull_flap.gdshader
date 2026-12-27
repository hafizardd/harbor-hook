shader_type spatial;
// Vertex-colored matte gull with smooth single-draw wing flapping (#252).
render_mode specular_schlick_ggx;

uniform float wing_angle = 0.0;
uniform float hinge_x = 0.07;

void vertex() {
	float side = sign(VERTEX.x);
	float dist = abs(VERTEX.x) - hinge_x;
	if (dist > 0.0) {
		float ang = wing_angle * side;
		float c = cos(ang);
		float s = sin(ang);
		float y = VERTEX.y - 0.03;
		float rx = dist * c - y * s;
		float ry = dist * s + y * c;
		VERTEX.x = (hinge_x + rx) * side;
		VERTEX.y = 0.03 + ry;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.82;
	SPECULAR = 0.2;
}
