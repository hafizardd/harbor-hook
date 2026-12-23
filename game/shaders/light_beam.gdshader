shader_type spatial;
// Lighthouse beam: a cone of light that is brightest at the lamp and in its
// core, and fades out along its length and towards its edges. Additive and
// fog-free, or the fog color would paint the whole cone grey.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 beam_color : source_color = vec4(1.0, 0.84, 0.52, 1.0);
uniform float strength = 0.3;
uniform float beam_length = 18.0;

varying float along; // 0 at the lamp, 1 at the far end

void vertex() {
	along = clamp(0.5 - VERTEX.y / beam_length, 0.0, 1.0);
}

void fragment() {
	// Measured against the brightest the cone can be from this side, so the beam
	// does not vanish when it points towards or away from the camera.
	vec3 axis = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float side = sqrt(max(1.0 - pow(dot(axis, normalize(VIEW)), 2.0), 0.0));
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))) / max(side, 0.3), 0.0, 1.0);
	float glow = pow(facing, 2.5) * 0.45 + pow(facing, 12.0) * 0.55;
	float reach = pow(1.0 - along, 1.8) * smoothstep(0.0, 0.03, along);
	ALBEDO = beam_color.rgb * glow * reach * strength;
	ALPHA = 1.0;
}
