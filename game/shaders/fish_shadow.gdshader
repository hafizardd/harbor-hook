shader_type spatial;
// Fish seen through the water (PLAN §7.9): a flat silhouette riding the same
// swell as harbor_water.gdshader, tinted towards the water by depth. No
// refraction or depth texture, so it is cheap on WebGL2.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Seconds of harbor time (WorldTime); stands still while the game is paused.
global uniform float world_time;
uniform vec4 tint : source_color = vec4(0.04, 0.12, 0.16, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.85, 0.35, 1.0);
uniform float opacity = 0.5;
uniform float highlight = 0.0;
uniform float wiggle_speed = 6.0;
uniform float wave_height = 0.07;
uniform float time_scale = 1.0;
uniform float lift = 0.035;
uniform bool dot = false; // round marker (lure glint, ripples) instead of a fish

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = world_time * time_scale;
	float w1 = sin(wp.x * 0.55 + t * 1.10) * cos(wp.z * 0.42 + t * 0.80);
	float w2 = sin((wp.x + wp.z) * 0.9 - t * 1.6) * 0.45;
	VERTEX.y += (w1 + w2) * wave_height + lift;
}

void fragment() {
	if (dot) {
		float r = length(UV - vec2(0.5));
		ALBEDO = mix(tint.rgb, glow_color.rgb, highlight);
		ALPHA = (1.0 - smoothstep(0.3, 0.5, r)) * opacity;
	} else {
	float along = UV.y; // 0 = head, 1 = tail
	float x = UV.x - 0.5;
	x -= sin(world_time * wiggle_speed - along * 5.0) * 0.06 * along;
	float body = length(vec2(x / 0.2, (along - 0.4) / 0.36));
	float a = 1.0 - smoothstep(0.82, 1.0, body);
	float tw = (along - 0.68) / 0.3;
	if (tw > 0.0 && tw < 1.0) {
		a = max(a, 1.0 - smoothstep(0.0, 0.04, abs(x) - tw * 0.24));
	}
	ALBEDO = mix(tint.rgb, glow_color.rgb, highlight);
	ALPHA = a * opacity;
	}
}
