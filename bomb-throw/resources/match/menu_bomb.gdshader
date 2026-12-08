shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D art : source_color, filter_linear;
varying vec3 body_point;

void vertex() {
	body_point = VERTEX / 0.25;
}

void fragment() {
	// Project the existing front art onto the front of the display sphere.
	vec2 art_uv = vec2(0.5, 0.6) + body_point.xy * vec2(0.326, -0.326);
	vec3 print_color = texture(art, art_uv).rgb;
	float front = smoothstep(0.05, 0.43, body_point.z);
	float grain = fract(sin(dot(floor(body_point * 194.0), vec3(12.9898, 78.233, 33.29))) * 43758.5453);
	vec3 iron = vec3(0.055, 0.059, 0.060) + grain * 0.016;
	ALBEDO = mix(iron, print_color * 0.74, front);
	ROUGHNESS = 0.69;
	METALLIC = 0.31;
}
