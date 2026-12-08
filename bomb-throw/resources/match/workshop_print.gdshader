shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene_texture : hint_screen_texture, repeat_disable, filter_nearest;

float grain_at(vec2 point) {
	return fract(52.9829189 * fract(dot(point, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	vec3 scene = texture(scene_texture, SCREEN_UV).rgb;
	float brightness = dot(scene, vec3(0.2126, 0.7152, 0.0722));
	vec3 ink = mix(vec3(0.87, 0.95, 0.94), vec3(1.03, 1.0, 0.92),
		smoothstep(0.16, 0.69, brightness));
	vec2 position = (SCREEN_UV - vec2(0.5, 0.54)) * vec2(1.2, 0.93);
	float vignette = smoothstep(0.27, 0.73, length(position));
	float paper = (grain_at(floor(FRAGCOORD.xy)) - 0.5) * 0.020;
	float tooth = (grain_at(floor(FRAGCOORD.xy / 2.0)) - 0.5) * 0.008;
	vec3 graded = mix(vec3(brightness), scene, 0.90) * ink;
	graded *= 1.0 - vignette * 0.16;
	COLOR = vec4(clamp(graded + (paper + tooth) * smoothstep(0.035, 0.22, brightness), 0.0, 1.0), 1.0);
}
