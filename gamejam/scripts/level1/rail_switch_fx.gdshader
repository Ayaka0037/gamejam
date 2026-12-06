shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform sampler2D rail_tex : source_color, filter_linear_mipmap, repeat_enable;
// 0 = original track shift, 1 = target turning track highlight, 2 = connecting switch bridge, 3 = predicted trajectory ribbon
uniform int fx_mode = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float connect_progress : hint_range(0.0, 1.0) = 0.0;
uniform float passed_u : hint_range(0.0, 1.0) = 0.0;
uniform float lock_flash : hint_range(0.0, 1.0) = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float flow_time = 0.0;
uniform vec4 primary_color : source_color = vec4(0.38, 0.97, 0.82, 1.0);
uniform vec4 secondary_color : source_color = vec4(1.0, 0.78, 0.45, 1.0);

void fragment() {
	float along = UV.y;
	float across = UV.x;
	float edge_fade = smoothstep(0.0, 0.06, along) * (1.0 - smoothstep(0.92, 1.0, along));
	float behind_fade = smoothstep(passed_u - 0.14, passed_u + 0.04, along);

	if (fx_mode == 0) {
		// Original track: warm amber disengage pulse transitioning into cool dimmed steel
		vec4 tex = texture(rail_tex, UV2);
		float scan = exp(-pow((along - progress * 1.15) * 9.0, 2.0));
		float disengage = smoothstep(0.0, 0.45, progress);
		vec3 col = mix(secondary_color.rgb, vec3(0.32, 0.44, 0.56), disengage);
		col = mix(col, vec3(1.0, 0.92, 0.76), scan * 0.65);
		float rail_mask = max(tex.a, 0.35 * (1.0 - abs(across - 0.5) * 2.0));
		float alpha = rail_mask * (0.42 + 0.35 * scan) * edge_fade * mix(0.25, 1.0, behind_fade) * fade;
		ALBEDO = col;
		ALPHA = clamp(alpha, 0.0, 0.88);
	} else if (fx_mode == 1) {
		// Target turning track: energized cyan-mint activation wave + lock flash
		vec4 tex = texture(rail_tex, UV2);
		float wave = 0.5 + 0.5 * sin((along * 10.0 - flow_time * 12.0));
		float pulse = exp(-pow((along - connect_progress) * 7.0, 2.0));
		vec3 col = mix(primary_color.rgb, vec3(0.88, 1.0, 0.97), 0.25 * wave + 0.55 * lock_flash + 0.45 * pulse);
		float border = smoothstep(0.18, 0.0, abs(across - 0.12)) + smoothstep(0.18, 0.0, abs(across - 0.88));
		float mask = clamp(tex.a * 0.9 + border * 0.55, 0.0, 1.0);
		float alpha = mask * (0.55 + 0.25 * wave + 0.3 * lock_flash) * edge_fade * fade;
		ALBEDO = col;
		ALPHA = clamp(alpha, 0.0, 0.95);
	} else if (fx_mode == 2) {
		// Connecting switch rail: grows smoothly from 0 -> connect_progress with a bright welding front
		vec4 tex = texture(rail_tex, UV2);
		float reveal = 1.0 - smoothstep(connect_progress - 0.06, connect_progress + 0.02, along);
		float tip = exp(-pow((along - connect_progress) * 16.0, 2.0)) * step(0.01, connect_progress) * (1.0 - smoothstep(0.95, 1.0, connect_progress));
		float rail_edge = smoothstep(0.14, 0.0, abs(across - 0.14)) + smoothstep(0.14, 0.0, abs(across - 0.86));
		float mask = clamp(tex.a + rail_edge * 0.65, 0.0, 1.0);
		vec3 col = mix(primary_color.rgb, vec3(1.0, 1.0, 1.0), clamp(tip * 0.9 + lock_flash * 0.75, 0.0, 1.0));
		float alpha = mask * reveal * (0.85 + 0.15 * lock_flash) * fade;
		alpha = max(alpha, tip * 0.9 * (1.0 - abs(across - 0.5) * 1.4) * fade);
		ALBEDO = col;
		ALPHA = clamp(alpha, 0.0, 1.0);
	} else {
		// Predicted train trajectory ribbon: animated forward chevrons + sleek side guide lines
		float cx = abs(across - 0.5) * 2.0;
		float chevron_coord = fract(along * 7.0 - flow_time * 3.2 - cx * 0.42);
		float chevron = smoothstep(0.18, 0.36, chevron_coord) * (1.0 - smoothstep(0.46, 0.64, chevron_coord));
		chevron *= (1.0 - smoothstep(0.62, 0.92, cx));
		float side_lines = smoothstep(0.14, 0.0, abs(cx - 0.82)) * 0.65;
		float core = (1.0 - smoothstep(0.0, 0.88, cx)) * 0.22;
		float pattern = clamp(chevron * 0.95 + side_lines + core, 0.0, 1.0);
		vec3 col = mix(primary_color.rgb, vec3(0.92, 1.0, 0.98), chevron * 0.6 + lock_flash * 0.45);
		float alpha = pattern * edge_fade * behind_fade * (0.78 + 0.22 * lock_flash) * fade;
		ALBEDO = col;
		ALPHA = clamp(alpha, 0.0, 0.92);
	}
}
