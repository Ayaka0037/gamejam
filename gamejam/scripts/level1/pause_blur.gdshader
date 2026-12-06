shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float blur_amount : hint_range(0.0, 4.0, 0.05) = 2.0;
uniform float tint_alpha : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform vec2 blur_axis = vec2(1.0, 0.0);

void fragment() {
	// Keep the blur radius proportional to the 720-line logical canvas.
	vec2 step_uv = blur_axis * SCREEN_PIXEL_SIZE * blur_amount / (720.0 * SCREEN_PIXEL_SIZE.y);
	vec3 blurred = texture(screen_tex, SCREEN_UV).rgb * 0.227027;
	blurred += (texture(screen_tex, SCREEN_UV - step_uv).rgb
		+ texture(screen_tex, SCREEN_UV + step_uv).rgb) * 0.194595;
	blurred += (texture(screen_tex, SCREEN_UV - 2.0 * step_uv).rgb
		+ texture(screen_tex, SCREEN_UV + 2.0 * step_uv).rgb) * 0.121622;
	blurred += (texture(screen_tex, SCREEN_UV - 3.0 * step_uv).rgb
		+ texture(screen_tex, SCREEN_UV + 3.0 * step_uv).rgb) * 0.054054;
	blurred += (texture(screen_tex, SCREEN_UV - 4.0 * step_uv).rgb
		+ texture(screen_tex, SCREEN_UV + 4.0 * step_uv).rgb) * 0.016216;
	COLOR = vec4(blurred * (1.0 - tint_alpha), 1.0);
}
