shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform vec4 base_color : source_color = vec4(0.14, 0.25, 0.20, 1.0);
uniform vec4 wear_color : source_color = vec4(0.26, 0.34, 0.25, 1.0);
uniform vec2 grain_scale = vec2(32.0, 44.0);
uniform float grain_strength : hint_range(0.0, 1.0) = 0.22;
uniform float streak_strength : hint_range(0.0, 1.0) = 0.0;
uniform float edge_wear : hint_range(0.0, 1.0) = 0.0;

float hash_cell(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 weight = smoothstep(vec2(0.0), vec2(1.0), fract(point));
	float lower = mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), weight.x);
	float upper = mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0)), weight.x);
	return mix(lower, upper, weight.y);
}

void fragment() {
	vec2 grain_uv = UV * grain_scale;
	float grain = value_noise(grain_uv);
	float fine = value_noise(grain_uv * 3.25);
	float fine_visibility = 1.0 - smoothstep(0.14, 0.80, length(fwidth(grain_uv * 3.25)));
	float mottling = value_noise(UV * vec2(9.0, 11.0));
	float wear = smoothstep(0.49, 0.84, mottling) * 0.23;
	vec2 boundary = min(UV, 1.0 - UV);
	float edge = min(boundary.x, boundary.y);
	wear += (1.0 - smoothstep(0.008, 0.043 + 0.027 * grain, edge)) * edge_wear
		* smoothstep(0.28, 0.65, grain);

	float streak = value_noise(vec2(UV.x * 8.0 + grain * 0.32, UV.y * 102.0));
	float diagonal = (grain_uv.x + grain_uv.y) * 0.72;
	float hatch = smoothstep(0.68, 0.92, fract(diagonal));
	float hatch_visibility = 1.0 - smoothstep(0.14, 0.65, fwidth(diagonal));
	vec3 surface = mix(base_color.rgb, wear_color.rgb, clamp(wear, 0.0, 1.0));
	surface *= 1.0 + (grain - 0.5) * grain_strength
		+ (fine - 0.5) * grain_strength * fine_visibility
		+ (streak - 0.5) * streak_strength - hatch * hatch_visibility * grain_strength * 0.13;
	ALBEDO = surface;
	ROUGHNESS = 1.0;
}
