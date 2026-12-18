shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Local glare in the plane of the source, with a soft exponential falloff.
// No full-screen blur or capture is required in Compatibility.
void fragment(){
	vec2 p = abs(UV2);
	float d = dot(p,p);
	float alpha = exp(-d*5.)*.42+exp(-d*23.)*.29;
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * alpha;
}
