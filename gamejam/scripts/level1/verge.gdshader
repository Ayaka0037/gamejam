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
varying vec2 ground;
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
	vec3 road=texture(earth,ground*grain/9.).rgb;
	ALBEDO=mix(road,mix(art.rgb,blade,0.48),art.a);
}
