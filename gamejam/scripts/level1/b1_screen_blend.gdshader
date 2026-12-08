shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_color : hint_screen_texture, repeat_disable, filter_nearest;
uniform int blend_mode = 0;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
varying float opacity;

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec4 paint = texture(TEXTURE, UV);
	vec3 base = texture(screen_color, SCREEN_UV).rgb;
	vec3 blended = min(base, paint.rgb);
	if (blend_mode == 1) {
		blended = clamp(base + paint.rgb - vec3(1.0), vec3(0.0), vec3(1.0));
	} else if (blend_mode == 2) {
		blended = min(base + paint.rgb, vec3(1.0));
	}
	COLOR = vec4(blended, paint.a * strength * opacity);
}
