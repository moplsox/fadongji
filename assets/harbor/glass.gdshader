shader_type spatial;
render_mode cull_disabled;

// Each façade is one quad. Its UV extent is the number of bays and storeys.
// The sub-pixel mask fades into a continuous tint to avoid moiré on distant towers.
float rand(vec2 xy) {
    vec3 p = fract(xy.xyx * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x+p.y)*p.z);
}
void fragment() {
    vec2 cell = floor(UV);
    float style = COLOR.a;
    float j = rand(cell + COLOR.rg);
    float pass = rand(cell * vec2(0.23,0.019));
    vec2 reach = abs(fract(UV) - 0.5);
    vec2 unit = fwidth(UV);
    vec2 edge = mix(vec2(0.47,0.43),vec2(0.315,0.32),style);
    vec2 pane = 1.0 - smoothstep(edge-unit*0.52, edge+unit*0.52, reach);
    float opening = mix(pane.x * pane.y,4.0*edge.x*edge.y, smoothstep(0.5,1.1,max(unit.x,unit.y)));
    vec3 dir = reflect(-VIEW, NORMAL);
    vec3 reflected = (INV_VIEW_MATRIX * vec4(dir,0.0)).xyz;
    float glint = smoothstep(0.0,0.65,reflected.y + 0.17);
    vec3 glass = mix(vec3(0.14,0.23,0.29),vec3(0.58,0.69,0.75),glint);
    glass *= 0.67 + 0.26 * j + 0.3 * pass;
    float blind = step(0.87,j) * step(fract(UV.y),0.33);
    glass = mix(glass,COLOR.rgb,0.33 * blind);
    float lit = step(0.965,j) * opening;
    ALBEDO = mix(COLOR.rgb*0.84, glass*0.29,opening);
    EMISSION = glass * 0.47 * opening + vec3(0.60,0.4,0.17) * lit;
    ROUGHNESS = 0.71;
}
