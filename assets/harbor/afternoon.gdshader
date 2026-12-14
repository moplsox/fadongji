shader_type sky;

uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform vec3 toward_sun;

// Project three octaves onto a high deck, with a second wind direction for cirrus.
float cover(vec2 p) {
    return textureLod(weather, p, 0.0).r * 0.73
         + textureLod(weather, p * 3.19 + 0.4, 0.0).r * 0.19
         + textureLod(weather, p * 9.73, 0.0).r * 0.08;
}
void sky() {
    vec3 d = normalize(EYEDIR);
    float y = max(0.0, d.y);
    float sun = clamp(dot(d,toward_sun),0.0,1.0);
    vec3 horizon = mix(vec3(0.91,0.82,0.73),vec3(1.0,0.80,0.57),sun);
    vec3 zenith = vec3(0.16,0.38,0.61);
    vec3 col = mix(horizon, zenith, 1.0-exp(-3.4*y));
    col += vec3(-0.04,0.038,0.132)*smoothstep(0.0,0.22,y)*exp(-1.12*y);
    vec2 p = d.xz / (y + 0.083);
    float wisps = cover(p.yx * vec2(0.043,0.18));
    col += 0.11 * smoothstep(0.5,0.74,wisps);
    vec2 q = (p + 0.12) * 0.104;
    float density = cover(q);
    float shade = smoothstep(-0.08,0.2,density - cover(q + toward_sun.xz * 0.013));
    float alpha = smoothstep(0.477,0.665,density) * smoothstep(0.02,0.17,y);
    vec3 cloud = mix(vec3(0.58,0.64,0.70), vec3(1.0,0.955,0.886), shade);
    cloud += vec3(0.21,0.105,0.0)*pow(sun,3.0);
    col = mix(col,cloud,alpha);
    vec3 light = vec3(1.0,0.764,0.405);
    col += light * (0.25 * pow(sun,7.0) + 0.28 * pow(sun,44.0) + 0.47 * pow(sun,350.0));
    col += vec3(2.0,1.65,1.4) * smoothstep(0.99987,0.99996,sun);
    vec3 highlights = max(col-0.8,vec3(0.0));
    col = min(col,vec3(0.8)) + 0.2*(1.0-exp(-highlights*5.0));
    COLOR = mix(vec3(0.32,0.39,0.47), col, smoothstep(-0.25,0.0,d.y));
}
