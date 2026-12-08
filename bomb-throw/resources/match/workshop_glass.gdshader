shader_type spatial;
render_mode specular_disabled;

uniform vec4 glass : source_color = vec4(0.12, 0.24, 0.26, 1.0);
uniform vec4 lamp : source_color = vec4(0.37, 0.56, 0.59, 1.0);
uniform float rain : hint_range(0.0, 1.0) = 1.0;
uniform float flutes = 30.0;

float hash(float column) {
	return fract(sin(column * 127.1) * 4375.5453);
}

void fragment() {
	vec2 uv = UV;
	float ridge = 0.5 + 0.5 * cos(uv.x * flutes * 6.28318);
	float aa = 1.0 - smoothstep(0.12, 0.6, fwidth(uv.x * flutes));
	float transmission = 0.28 + 0.18 * ridge * aa;
	transmission += 0.42 * (1.0 - smoothstep(0.05, 0.86, distance(uv, vec2(0.34, 0.40))));
	float column = floor(uv.x * 33.0);
	float seed = hash(column);
	float phase = fract(uv.y * 0.86 + seed - TIME * (0.045 + seed * 0.085));
	float track = abs(fract(uv.x * 33.0) - (0.22 + 0.5 * seed));
	float drip = (1.0 - smoothstep(0.015, 0.085, track)) * smoothstep(0.77, 0.97, phase)
			* (1.0 - smoothstep(0.97, 1.0, phase)) * step(0.48, seed);
	ALBEDO = glass.rgb * (0.72 + 0.18 * ridge * aa);
	ROUGHNESS = 0.63;
	EMISSION = mix(glass.rgb, lamp.rgb, transmission) * (0.45 + 0.12 * ridge * aa + rain * drip * 0.42);
}
