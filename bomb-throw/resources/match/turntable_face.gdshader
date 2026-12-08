shader_type spatial;
render_mode diffuse_burley;

uniform vec4 wood : source_color = vec4(0.28, 0.167, 0.095, 1.0);
uniform vec4 bronze : source_color = vec4(0.48, 0.36, 0.20, 1.0);
varying vec2 face;
varying float top;

void vertex() {
	face = VERTEX.xz;
	top = NORMAL.y;
}

float ring(float radius, float center, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(radius - center));
}

void fragment() {
	float radius = length(face);
	float aa = max(fwidth(radius), 0.001);
	// Quarter-matched veneer turns the grain at each joint.
	vec2 board = face.x * face.y > 0.0 ? face : face.yx;
	float grain_phase = board.y * 105.0 + 1.5 * sin(board.x * 3.0 + board.y * 7.0);
	float grain = sin(grain_phase) * (1.0 - smoothstep(0.7, 2.1, fwidth(grain_phase)));
	float worn = smoothstep(0.55, 1.08, radius);
	vec3 base = wood.rgb * (0.92 + 0.095 * grain + worn * 0.12);
	float inlay = max(ring(radius, 0.43, 0.004, aa), ring(radius, 0.903, 0.005, aa));
	inlay = max(inlay, ring(radius, 0.927, 0.002, aa));
	float angle = atan(face.y, face.x);
	float divisions = abs(fract(angle * 16.0 / 3.14159 + 0.5) - 0.5);
	float ticks = (1.0 - smoothstep(0.018, 0.06, divisions)) * smoothstep(0.925, 0.935, radius)
			* (1.0 - smoothstep(0.962, 0.966, radius));
	float brass = max(inlay, ticks) * step(0.5, top);
	ALBEDO = mix(base, bronze.rgb, brass);
	METALLIC = brass * 0.42;
	ROUGHNESS = mix(0.80, 0.55, brass);
}
