shader_type canvas_item;
render_mode unshaded;
uniform vec4 tint : source_color = vec4(.36,.8,.87,1.0);
uniform float focus : hint_range(0.0,1.0) = 1.0;

float noise(vec2 x) {
	vec3 a = fract(vec3(x.xyx)*vec3(.1031,.1030,.0973));
	a += dot(a,a.yxz+33.33);
	return fract((a.x+a.y)*a.z);
}
float haze(vec2 uv) {
	vec2 p=floor(uv), f=fract(uv); f=f*f*(3.0-2.0*f);
	return mix(mix(noise(p),noise(p+vec2(1,0)),f.x),mix(noise(p+vec2(0,1)),noise(p+1.0),f.x),f.y);
}
void fragment() {
	vec2 p=(UV-vec2(.5,.45))*vec2(1.6,1);
	float t=TIME*.09;
	vec3 cold=mix(vec3(.43,.81,.95),tint.rgb,.42);
	float cloud=haze(6.0*p+vec2(t,0))+.5*haze(14.0*p-vec2(.3*t,0))+.25*haze(29.0*p);
	vec3 base=vec3(.023,.049,.084)+vec3(.018,.051,.069)*cloud;
	float wall=1.0-smoothstep(.03,.63,length(p*vec2(1.22,.79)));
	base+=cold*wall*(.23+cloud*.26);
	float shaft=pow(max(0.,cos((p.x+.16*p.y)*17.8-.5)),16.);
	base+=cold*(.12+.10*sin(t*2.1))*wall*shaft*(1.0-UV.y);
	vec2 ring=p-vec2(0,-.04);
	float d=abs(length(ring)-.298);
	base+=cold*wall*(.15*exp(-d*45.)+.18*exp(-d*650.));
	// Perspective guide lines and a pair of concentric light strips in the plinth.
	if (p.y>.245) {
		vec2 ground=vec2(p.x,(p.y-.388)*5.8)/(.62+1.8*(p.y-.245));
		float v=length(ground);
		base=mix(base,vec3(.035,.08,.116)+cold*(.22*cloud+.14)*exp(-abs(p.x)*7.),smoothstep(.245,.33,p.y));
		vec2 grid=fract(ground*4.+.5)-.5;
		base+=cold*.09*(1.-smoothstep(.0,.011,min(abs(grid.x),abs(grid.y))))*smoothstep(.24,.38,p.y);
		base+=cold*.37*exp(-abs(v-.275)*170.)+vec3(.11,.18,.2)*exp(-abs(v-.29)*245.);
		base*=1.0-.72*exp(-dot(ground*ground,vec2(85.,42.)));
	}
	float sides=smoothstep(.235,.655,abs(p.x));
	base=mix(base,vec3(.025,.057,.097),sides*.9);
	base=mix(base,vec3(.028,.054,.091),.69*(1.0-focus));
	base+=vec3(.17,.045,.062)*exp(-4.*length(p-vec2(-.53,.55)));
	base+=.013*(noise(floor(FRAGCOORD.xy))-0.5);
	COLOR=vec4(base,1.);
}
