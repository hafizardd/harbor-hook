shader_type canvas_item;
// The looks of photo mode (#110): one pass over the finished picture, on only
// while the mode is open.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec3 tint = vec3(1.0);
uniform float saturation = 1.0;
uniform float contrast = 1.0;
uniform float lift = 0.0; // raises the blacks, like an old print
uniform float mono = 0.0; // 1 = toned with `tone`
uniform vec3 tone = vec3(1.0);
uniform float vignette = 0.0;
uniform float half_width = 0.5; // of the kept picture, so a square darkens its own corners

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float light = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(light), c, saturation);
	c = mix(c, light * tone, mono);
	c = (c - 0.5) * contrast + 0.5;
	c = mix(vec3(lift), vec3(1.0), clamp(c, 0.0, 1.0)) * tint;
	vec2 p = (SCREEN_UV - 0.5) * vec2(0.5 / half_width, 1.0);
	c *= 1.0 - vignette * smoothstep(0.32, 0.86, length(p));
	COLOR = vec4(c, 1.0);
}
