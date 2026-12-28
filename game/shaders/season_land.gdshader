shader_type spatial;
// Land, roofs and plants that follow the season (#116). It stands in for the
// matte StandardMaterial3D of the static scenery (SeasonPaint swaps them), so a
// season costs no draw calls. season_leaves runs 0 green, 1 autumn; season_snow
// 0 bare, 1 covered; season_fresh 1 spring, -1 high summer; season_bare 1 winter.
render_mode specular_schlick_ggx;

global uniform float season_leaves;
global uniform float season_snow;
global uniform float season_fresh;
global uniform float season_bare;

uniform vec4 albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = true;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D glow_tex : source_color, hint_default_black, filter_nearest;
uniform vec3 uv_scale = vec3(1.0);
uniform float rough = 0.9;
uniform float spec = 0.25;
uniform float glow_energy = 0.0;
uniform float plants = 0.0; // how far greens follow the season
uniform float snow = 1.0; // how much snow stays here
uniform float blossom = 0.0; // trees that flower in spring
uniform float snow_from = 0.35; // no snow below this height: tide and splash

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 uv = UV * uv_scale.xy;
	vec3 c = albedo.rgb * texture(albedo_tex, uv).rgb;
	if (use_vertex_color) {
		c *= COLOR.rgb;
	}
	// Uniform branches: a season pays only for the noise and colour work it uses.
	float patches = season_leaves + season_snow > 0.0 ? noise(world_pos.xz * 0.9) : 0.5;
	if (plants > 0.0) {
		// Leaf and grass greens have more red than blue; pines have not and stay green.
		float green = smoothstep(0.01, 0.07, c.g - max(c.r, c.b)) * smoothstep(-0.02, 0.05, c.r - c.b) * plants;
		float light = 0.0;
		if (season_leaves > 0.0 || season_bare > 0.0 || (blossom > 0.0 && season_fresh > 0.0)) {
			light = dot(c, vec3(0.30, 0.59, 0.11));
		}
		if (season_leaves > 0.0) {
			vec3 autumn = mix(vec3(1.35, 0.80, 0.30), vec3(1.45, 1.08, 0.42), smoothstep(0.3, 0.7, patches)) * light * 1.12;
			c = mix(c, autumn, green * season_leaves);
		}
		if (season_fresh > 0.0) {
			c = mix(c, c * vec3(0.88, 1.12, 0.84), green * season_fresh);
			if (blossom > 0.0) {
				float in_flower = smoothstep(0.25, 0.4, noise(world_pos.xz * 0.23));
				c = mix(c, vec3(1.42, 1.00, 1.10) * (light + 0.12), green * blossom * season_fresh * in_flower);
			}
		}
		if (season_fresh < 0.0) {
			c = mix(c, c * vec3(1.10, 1.02, 0.72), green * -season_fresh);
		}
		if (season_bare > 0.0) {
			c = mix(c, vec3(1.08, 0.96, 0.72) * light, green * season_bare * 0.8);
		}
	}
	float cover = 0.0;
	if (season_snow > 0.0 && snow > 0.0) {
		float up = normalize(world_normal).y;
		cover = smoothstep(0.42, 0.72, up + (patches - 0.5) * 0.35) * snow * season_snow;
		cover *= smoothstep(snow_from, snow_from + 0.35, world_pos.y);
		c = mix(c, vec3(0.93, 0.95, 0.98) - 0.05 * patches, cover);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	// Most painted props never glow; skipping the fetch leaves their look identical.
	EMISSION = vec3(0.0);
	if (glow_energy > 0.0) {
		EMISSION = texture(glow_tex, UV).rgb * glow_energy * (1.0 - cover);
	}
}
