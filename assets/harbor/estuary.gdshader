shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D swell : repeat_enable, filter_linear_mipmap;
uniform vec3 toward_sun;
varying vec3 world;
void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

// Approximate the dominant silhouettes crossing the waves. A single reflected
// ray against two known vertical planes avoids a second full harbour render.
vec3 glimmer(vec3 sample_ray, vec3 sky) {
    float forward = -sample_ray.z;
    float pier_dist = (171.0 + world.z) / max(forward,0.005);
    vec2 pier = world.xy + sample_ray.xy * pier_dist;
    float tower = min(abs(pier.x + 29.0), abs(pier.x - 50.0));
    float mast = (1.0-smoothstep(1.9,4.6,tower)) * (1.0-smoothstep(58.0,63.0,pier.y));
    float beam = (1.0-smoothstep(2.1,4.4,abs(pier.y-13.0))) * step(abs(pier.x),170.0);
    float overlap = max(mast,beam) * step(0.1,pier_dist);
    sky = mix(sky,vec3(0.37,0.45,0.50),overlap);
    float hull_dist = (89.0 + world.z) / max(forward,0.005);
    vec2 hull = world.xy + sample_ray.xy * hull_dist;
    float ship = (1.0-smoothstep(28.0,31.0,abs(hull.x+52.0))) * (1.0-smoothstep(1.0,10.0,hull.y)) * step(0.1,hull_dist);
    return mix(sky,vec3(0.39,0.29,0.24),ship);
}
void fragment() {
    vec2 uv = world.xz * vec2(0.011,0.037);
    vec2 glide = TIME * vec2(0.002,0.004);
    vec2 longwave = vec2(texture(swell,uv+glide).r,texture(swell,uv*vec2(0.88,1.6)-glide).r)-0.5;
    vec2 ripple = vec2(texture(swell,uv*2.37-glide).r,texture(swell,uv*5.07+glide).r)-0.5;
    vec2 capillary = vec2(texture(swell,uv*10.53+glide*3.8).r,texture(swell,uv*15.1-glide*3.2).r)-0.5;
    vec2 slope = (longwave*0.77 + ripple*0.32 + capillary*0.18) * vec2(0.27,0.49);
    vec3 wave = normalize(vec3(slope.x,1.0,slope.y));
    vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
    vec3 refl = reflect(-eye,wave);
    float sun = max(dot(refl,toward_sun),0.0);
    float fresnel = pow(1.0-clamp(dot(eye,wave),0.0,1.0),5.0);
    vec3 sky = mix(vec3(0.74,0.77,0.80),vec3(0.35,0.54,0.69),smoothstep(0.0,0.42,refl.y));
    sky = glimmer(refl,sky);
    vec3 deep = vec3(0.043,0.26,0.31) + vec3(0.055,0.075,0.09) * (longwave.x + ripple.y);
    vec3 bay = mix(deep,sky,0.046+fresnel*0.85);
    float contact = min(-26.0-world.z,max(abs(world.x-6.0)-3.0,-58.0-world.z));
    float surf = smoothstep(0.1,0.43,capillary.y + ripple.x + longwave.y*0.5);
    bay *= mix(0.54,1.0,smoothstep(0.0,2.6,contact));
    bay += vec3(0.39,0.45,0.43)*surf*(1.0-smoothstep(0.05,0.55,contact));
    ALBEDO = bay + vec3(1.0,0.76,0.48) * (0.4*pow(sun,42.0) + 1.75*pow(sun,330.0));
}
