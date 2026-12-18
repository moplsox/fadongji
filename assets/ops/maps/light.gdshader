shader_type sky;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir;
uniform vec3 horizon;
uniform vec3 zenith;
uniform int district;
float cloud(vec2 p){
	return textureLod(wear,p,0.).r*.65+textureLod(wear,p*2.7,0.).r*.26+textureLod(wear,p*7.,0.).r*.09;
}
void sky(){
	vec3 d = normalize(EYEDIR);
	float h = max(d.y,0.);
	vec2 p = d.xz/(h+.07);
	float s = max(dot(d,sun_dir),0.);
	vec3 c = mix(horizon,zenith,1.-exp(-3.9*h));
	float clouds = cloud((p+vec2(TIME*.001,0.))*vec2(.093,.15));
	float light = cloud((p+vec2(TIME*.001,0.)-sun_dir.xz*.075)*vec2(.093,.15));
	vec3 cover = mix(vec3(.64,.71,.81),vec3(1.,.95,.84),smoothstep(-.065,.085,clouds-light));
	if (district==0) cover *= vec3(.8,.53,.61);
	c = mix(c,cover,smoothstep(.49,.64,clouds)*smoothstep(.04,.28,h)*.92);
	if(district==2){
		float aurora = textureLod(wear,vec2(d.x*.62+TIME*.004,.54),0.).r;
		c += vec3(.08,.42,.24)*smoothstep(.5,.75,aurora)*exp(-18.*abs(h-.59+.1*aurora));
	}
	c += vec3(1.,.74,.39)*(.14*pow(s,4.)+.24*pow(s,36.)+.47*pow(s,355.));
	c += vec3(1.,.75,.33)*smoothstep(.99981,.99995,s);
	COLOR = mix(vec3(.38,.43,.46),c,smoothstep(-.2,.01,d.y));
}
