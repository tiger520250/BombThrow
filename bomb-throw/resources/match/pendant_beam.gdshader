shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 beam_color : source_color = vec4(1.0, 0.78, 0.49, 1.0);
uniform float strength : hint_range(0.0, 0.2);

void fragment() {
	float along_beam = UV.y;
	float edge = smoothstep(0.04, 0.76, abs(dot(normalize(NORMAL), VIEW)));
	float taper = 1.0 - 0.86 * smoothstep(0.17, 1.0, along_beam);
	ALBEDO = beam_color.rgb;
	ALPHA = strength * edge * taper;
}
