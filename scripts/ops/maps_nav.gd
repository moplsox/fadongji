extends RefCounted
## Clearance grid in half metres. Only moving doors or broken panels can
## invalidate this graph. Grades change altitude, never the floor projection.
const SCALE := 2
const CLEARANCE := 0.61
var grid := AStarGrid2D.new()
var obstacles: Array[Rect2] = []
var _edges: Array[Rect2] = []

func grid_point(p: Vector2) -> Vector2i:
	return Vector2i((p * SCALE).round())

func refresh(bounds: Rect2, footprints: Array[Rect2]) -> void:
	grid.region = Rect2i(grid_point(bounds.position) + Vector2i(2,2), grid_point(bounds.size) - Vector2i(3,3))
	grid.cell_size = Vector2.ONE / SCALE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.jumping_enabled = true
	grid.update()
	grid.fill_solid_region(grid.region, false)
	obstacles.clear()
	_edges.clear()
	for box in footprints:
		var safety := box.grow(CLEARANCE)
		obstacles.append(safety)
		_edges.append(box.grow(0.54))
		var first := Vector2i((safety.position * SCALE).ceil())
		var last := Vector2i((safety.end * SCALE).floor())
		grid.fill_solid_region(Rect2i(first, last-first+Vector2i.ONE),true)

func free_cell(c: Vector2i) -> bool:
	return grid.is_in_boundsv(c) and not grid.is_point_solid(c)

func usable(p: Vector3) -> bool:
	return free_cell(grid_point(Vector2(p.x,p.z)))

func nearest(p: Vector2) -> Vector2i:
	var q := grid_point(p).clamp(grid.region.position,grid.region.end-Vector2i.ONE)
	if free_cell(q): return q
	var best := q
	for r in range(1,20):
		var score := INF
		for j in range(-r,r+1):
			for d: Vector2i in [Vector2i(r,j),Vector2i(-r,j),Vector2i(j,r),Vector2i(j,-r)]:
				var dist := Vector2(d+q).distance_squared_to(p*SCALE)
				if dist < score and free_cell(d+q):
					score = dist
					best = d+q
		if score < INF: return best
	return best

func clear(a: Vector2, b: Vector2) -> bool:
	var low := a.min(b)
	var high := a.max(b)
	for r in _edges:
		if low.x > r.end.x or low.y > r.end.y or high.x < r.position.x or high.y < r.position.y: continue
		if r.has_point(a) or r.has_point(b): return false
		var n := (b - a).orthogonal()
		if absf((r.get_center()-a).dot(n)) <= r.size.dot(n.abs()) * 0.5: return false
	return true

static func floor_point(v: Vector2) -> Vector3:
	var height := 2.45 if v.x < -30 else (-1.65 if v.x > 30 else 0.0)
	return Vector3(v.x,height*clampf((16.0-absf(v.y))/8.0,0,1),v.y)

func path(origin: Vector3, target: Vector3) -> Array[Vector3]:
	var a := Vector2(origin.x,origin.z)
	var b := Vector2(target.x,target.z)
	var output: Array[Vector3] = []
	var first := nearest(a)
	var last := nearest(b)
	if last != grid_point(b) or not clear(b,b): b = Vector2(last)/SCALE
	if clear(a,b):
		output.append(floor_point(b))
		return output
	var nodes := grid.get_point_path(first,last)
	if nodes.is_empty(): return output
	nodes.append(b)
	var start := 0
	while start < nodes.size():
		var end := nodes.size()-1
		while end > start and not clear(a,nodes[end]):
			end -= 1
		a = nodes[end]
		output.append(floor_point(a))
		start = end+1
	return output
