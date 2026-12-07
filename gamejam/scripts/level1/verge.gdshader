shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D outline : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D left_blades : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D right_blades : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D earth : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 shift;
uniform float zoom = 1.;
uniform float train_x = 0.;
uniform float grain = 1.;
uniform vec3 road_burn_tint = vec3(0.80, 0.60, 0.52);
uniform float road_burn_strength = 0.36;
varying vec2 ground;

float _hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float _value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = _hash21(i);
	float b = _hash21(i + vec2(1.0, 0.0));
	float c = _hash21(i + vec2(0.0, 1.0));
	float d = _hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex(){
	ground=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment(){
	vec2 screen = (SCREEN_UV-vec2(0.5,0.55))*zoom+vec2(0.5,0.55)-shift;
	vec2 uv=(vec2(147.,108.)+screen*vec2(1008.,698.))/vec2(1323.,959.);
	vec4 art=texture(outline,uv);
	vec2 grass_uv=vec2((ground.x-train_x*0.76)*0.085+0.5,ground.y*0.054);
	grass_uv.x=1.-abs(fract(grass_uv.x*0.5)*2.-1.);
	vec3 blade=mix(texture(left_blades,grass_uv).rgb,texture(right_blades,grass_uv).rgb,smoothstep(0.44,0.59,screen.x));
	// 双尺度旋转采样 + 连续值噪声混合，消除地面贴图格子感
	vec2 uv_a = ground * grain / 9.0;
	mat2 rot = mat2(vec2(0.8660254, -0.5), vec2(0.5, 0.8660254));
	vec2 uv_b = (rot * ground) * (grain / 14.7) + vec2(0.37, 0.61);
	float n = _value_noise(ground * 0.14);
	vec3 road_a = texture(earth, uv_a).rgb;
	vec3 road_b = texture(earth, uv_b).rgb;
	vec3 road = mix(road_a, road_b, smoothstep(0.22, 0.78, n));
	// 红棕底层线性加深（Linear Burn: A + B - 1）
	vec3 linear_burned = clamp(road + road_burn_tint - vec3(1.0), vec3(0.0), vec3(1.0));
	float corridor = 1.0 - smoothstep(2.4, 7.2, abs(ground.x - train_x));
	road = mix(road, linear_burned, road_burn_strength * (0.55 + 0.45 * corridor));
	ALBEDO=mix(road,mix(art.rgb,blade,0.48),art.a);
}
