extends Node3D
## Competition ball at regulation scale. Project the panels directly onto a
## sphere so the leather grain, seams and coloured panels all turn together.
const RADIUS := 0.105
const SURFACE := """
shader_type spatial;
uniform bool volleyball = false;
varying vec3 local_point;
void vertex() { local_point = VERTEX; }
void fragment() {
	vec3 p = normalize(local_point);
	vec3 a = abs(p);
	vec3 ink;
	float edge;
	if (volleyball) {
		// Three curved, stitched bands on each of six spherical patches.
		vec3 side = (a.z >= max(a.x, a.y)) ? p : ((a.x > a.y) ? p.yzx : p.zxy);
		vec2 patch_uv = side.xy / abs(side.z);
		float wave = patch_uv.x + 0.20 * (1.0-patch_uv.x*patch_uv.x) * sin(2.8*patch_uv.y);
		edge = min(1.0-max(abs(patch_uv.x),abs(patch_uv.y)), abs(abs(wave)-0.33));
		ink = wave < -0.33 ? vec3(0.004,0.15,0.58) : (wave > 0.33 ? vec3(1.0,0.62,0.015) : vec3(0.97));
	} else {
		// Dual icosahedron and dodecahedron directions. The boundary lies
		// one third of the way along each original icosahedron edge.
		vec3 d = vec3(0.0,1.618034,0.618034);
		vec3 f = vec3(0.0,1.0,1.618034);
		float pent = max(dot(f,a), max(dot(f.yzx,a), dot(f.zxy,a))) * 0.525731;
		vec4 hexes = vec4(dot(d,a), dot(d.yzx,a), dot(d.zxy,a), a.x+a.y+a.z) * 0.5927;
		float h1 = max(hexes.x,hexes.y);
		float h2 = max(hexes.z,hexes.w);
		float h = max(h1,h2);
		float next = max(min(h1,h2),max(min(hexes.x,hexes.y),min(hexes.z,hexes.w)));
		// A reflected neighbour is also a candidate along a symmetry plane.
		if (h == hexes.x) next=max(next,h-0.732*a.z);
		if (h == hexes.y) next=max(next,h-0.732*a.y);
		if (h == hexes.z) next=max(next,h-0.732*a.x);
		edge = min(abs(pent-h),pent<h ? h-next : 1.0);
		ink = pent>h ? vec3(0.006,0.022,0.055) : mix(vec3(0.95),vec3(0.018,0.46,0.86),1.0-smoothstep(0.008,0.015,h-pent));
	}
	float width = max(0.0001,fwidth(edge));
	float seam = (1.0-smoothstep(0.0,0.009+width*0.4,edge)) * (1.0-smoothstep(0.028,0.11,width));
	float dot_pattern = sin(137.0*p.x) * sin(137.0*p.y) * sin(137.0*p.z);
	float grain = dot_pattern * (1.0-smoothstep(0.004,0.025,length(fwidth(p))));
	ALBEDO = ink * (1.0-0.84*seam+0.06*grain);
	ROUGHNESS = 0.47 + seam*0.31 + grain*0.18;
	SPECULAR = 0.34;
}
"""
var _skin: MeshInstance3D
var _shadow: MeshInstance3D
var _last := Vector3.INF
var _spin := Vector3.ZERO

func setup(indoor: bool) -> void:
	name = "MatchBall"
	_skin = MeshInstance3D.new()
	var skin := SphereMesh.new()
	skin.radius = RADIUS
	skin.height = 2*RADIUS
	skin.radial_segments = 40
	skin.rings = 20
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = SURFACE
	material.set_shader_parameter("volleyball",indoor)
	skin.material = material
	_skin.mesh = skin
	_skin.rotation = Vector3(0.3,0.9,0.6)
	add_child(_skin)
	_shadow = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 0.39
	var shade := StandardMaterial3D.new()
	var tex := GradientTexture2D.new()
	tex.gradient = Gradient.new()
	tex.gradient.colors = PackedColorArray([Color(0.012,0.017,0.025,0.8),Color(0.012,0.017,0.025,0.0)])
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5,0.5)
	tex.fill_to = Vector2(1.0,0.5)
	shade.albedo_texture = tex
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plane.material = shade
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.mesh = plane
	add_child(_shadow)

func tick(delta: float) -> void:
	var height := maxf(0.0, position.y - RADIUS)
	if _last.is_finite() and delta > 0.0:
		var move := position - _last
		if move.length() < 35.0 * delta:
			var roll := Vector3.UP.cross(move) / (RADIUS*delta)
			if height < 0.035:
				_spin = roll
			else:
				_spin = _spin.lerp(roll * 0.20, minf(1.0,delta*7.5))
			if _spin.length_squared() > 0.01:
				_skin.rotate(_spin.normalized(), _spin.length() * delta)
		else:
			_spin = Vector3.ZERO
	_last = position
	_shadow.position.y = 0.013-position.y
	_shadow.scale = Vector3.ONE * (1.0 + minf(height,1.0))
	_shadow.transparency = minf(1.0,height*1.6)
