shader_type spatial;
render_mode cull_disabled;

// All trim, murals and street furniture share one physical material atlas.
// UV2.x carries the finish ID. In Compatibility the vertex tints are sRGB.
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform sampler2D footprint : repeat_disable, filter_linear_mipmap;
uniform vec3 sky_reflection : source_color;
uniform int district = 0;
varying vec3 world;
varying vec3 axis;
varying vec2 surface;
varying float kind;

void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	axis = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 n = abs(axis);
	surface = n.y > .7 ? world.xz : n.x > n.z ? world.zy : world.xy;
	kind = UV2.x;
}
float grid_edge(vec2 uv, float w) {
	vec2 fw = max(fwidth(uv),vec2(.0001));
	vec2 d = abs(fract(uv-.5)-.5);
	vec2 seam = 1.-smoothstep(vec2(w)-fw*.35,vec2(w)+fw*.35,d);
	seam *= 1.-smoothstep(vec2(w), vec2(w*10.),fw);
	return max(seam.x,seam.y);
}
void fragment(){
	vec2 p = surface;
	vec3 c = COLOR.rgb;
	float m = 0.;
	float r = .87;
	float glow = 0.;
	vec3 local_light = vec3(0.);
	float stains = texture(wear, p*vec2(.083,.029)).r;
	float detail = texture(wear,p*.47).r;
	float grain = texture(wear,p*2.35).r;
	float marks = (stains-.47)*.19 + (detail-.48)*.19 + (grain-.5)*.15;
	if(kind < 1.5){
		// A pair of rough concrete moulds, grooved edge joints, aggregate,
		// grime run-off and pale wear on the exposed upper lip.
		bool floor_tile = kind > .5;
		vec2 uv = floor_tile ? p/vec2(2.,2.) : p/vec2(3.25,1.55);
		uv += vec2(.09,.006);
		float seam = grid_edge(uv,.004);
		float rim = grid_edge(uv-vec2(.004),.006);
		vec2 cell = floor(uv);
		float t = textureLod(wear,cell*.136,0.).r;
		float dark = ((t-.5)*.09+marks - .28*seam +.13*rim);
		if(!floor_tile){
			float drip = texture(wear, p*vec2(.51,.021)).r;
			dark -= max(0.,drip-.53)*.34;
			dark -= (1.-smoothstep(-.12,.6+stains,world.y))*.30;
		} else {
			if(district==2){
				float snow = smoothstep(.36,.65,stains*.7+detail*.3);
				dark += snow*.19;
			}
			r = mix(.64,.94,smoothstep(.25,.54,stains));
			if(district==0) {
				// Use the plan of the facades to approximate reflected strip lights
				// in puddles, including along the cross streets, without a second camera.
				float wet = 1.-smoothstep(.405,.495,stains*.56+detail*.32+grain*.12);
				vec3 view = normalize(world-CAMERA_POSITION_WORLD);
				float jitter = (grain-.48)*.085+(detail-.5)*.074;
				vec2 dir = view.xz/max(.17,-view.y+jitter);
				vec2 trace = p + dir*(3.13+jitter);
				vec2 scale = vec2(.014706,.013158);
				vec3 outer = textureLod(footprint,trace*scale+.5,1.).rgb;
				vec3 inner = textureLod(footprint,(trace+dir*.33)*scale+.5,1.).rgb;
				vec4 wall = textureLod(footprint,(p+dir*1.5)*scale+.5,2.);
				float shimmer = .70+marks*1.75;
				vec3 neon = max(vec3(0.),inner-outer)*.62;
				vec3 wash = mix(vec3(.116,.11,.235),wall.rgb*.13,wall.a);
				local_light += (neon+wash)*shimmer*(.16+wet*.82);
				r = mix(.75,.31,wet);
				dark -= wet*.45;
			}
		}
		c *= 1.+dark;
	} else if(kind<2.5){
		c *= 1.+marks*.52;
		r = .43+marks*.52;
		m = .18;
	} else if(kind<3.5 || (kind>7.5 && kind<8.5)){
		// Glazed curtain panels, inlaid gasket lines, a parallax skyline.
		vec3 incident = normalize(world-CAMERA_POSITION_WORLD);
		vec3 ref = reflect(incident,axis);
		float slope = dot(ref,vec3(1.,0.,.4));
		float silhouette = texture(wear,vec2(floor(slope*34.)/32.,.65)).r;
		float light = smoothstep(silhouette*.54-.32,silhouette*.54-.27,ref.y);
		vec2 panels = p / (kind>7.5 ? vec2(2.,2.6) : vec2(1.3,1.75));
		float blinds = textureLod(wear,floor(panels)*.127,0.).r;
		float slats = .3*grid_edge(panels,.018)+.19*grid_edge(panels*vec2(.3333,.5),.024);
		c = mix(c,sky_reflection,.36*light)+.13*(blinds-.5);
		c *= 1.-slats;
		if(kind>7.5) {
			c *= .58;
			float strip = smoothstep(.58,.62,blinds)*(1.-grid_edge(panels,.16));
			local_light += mix(vec3(.19,.49,.58),vec3(.84,.46,.24),step(.68,blinds))*strip;
		} else {
			if (blinds>.62) local_light += vec3(.16,.075,.028);
			c *= .92+.085*sin(p.y*80.)*clamp(1.-fwidth(p.y)*16.,0.,1.);
		}
		glow = .14;
		m=.23;
		r=.26;
	} else if(kind<4.5){
		glow=.83;
	} else if(kind<5.5){
		// Rolling shutter.
		c *= .93+marks - .18*grid_edge(p*vec2(.14,5.),.05);
		r=.58;
		m=.16;
	} else if(kind<6.5){
		// Paint, worn through in islands around traffic lanes.
		c *= (1.+marks*.8)-.28*smoothstep(.58,.76,detail*.56+grain*.44);
		r=.79;
		glow=.11;
	} else if(kind>8.5){
		glow = .37;
		float scan = .88+.12*sin(p.y*96.)*clamp(1.-fwidth(p.y)*24.,0.,1.);
		c *= scan;
	} else {
		c *= 1.+marks*.5;
	}
	vec2 plan = world.xz/vec2(68.,76.)+.5;
	float shade = max(textureLod(footprint,plan,0.).a*.32,textureLod(footprint,plan,2.).a*.57);
	shade += textureLod(footprint,plan,3.).a*.33;
	float occlusion = 1.-shade*max(axis.y,.0)*(1.-smoothstep(.015,.24,abs(world.y)));
	if(!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = c*occlusion;
	METALLIC = m;
	ROUGHNESS = r;
	if(district==0 && kind<6.5){
		float strip = 1.-smoothstep(0.,1.15,abs(world.y-3.13));
		strip *= strip * (1.-abs(axis.y));
		local_light += textureLod(footprint,plan,2.).rgb*strip*.49;
	}
	EMISSION = c*glow+local_light;
}
