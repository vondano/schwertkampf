class_name LabLump
extends RefCounted
## Ein Brocken Mauerwerk, der kurz zögert, dann kippt und fällt.
## Was den Boden berührt, zerbricht Stein für Stein.

var plan: LabPlan
var node := MultiMeshInstance3D.new()
var which: Array
var start := 0.0
var vel := Vector3.ZERO
var lean := Vector3.ZERO
var tumble := 0.3
var touched := false
var _mid := Vector3.ZERO
var _home := Vector3.ZERO
var _left: Array[int] = []
var _odd := false
var _angle := 0.0
var _speed := 0.0


func _init(bau: LabBau, blocks: Array, mesh: Mesh, material: Material) -> void:
	plan = bau.plan
	which = blocks
	for i: int in blocks:
		_mid += plan.pos[i]
	_mid /= blocks.size()
	for k in blocks.size():
		_left.append(k)
	_home = bau.at + _mid
	node.multimesh = LabBau.blocks(plan, blocks, _mid, mesh)
	node.material_override = material
	node.position = _home


func empty() -> bool:
	return _left.is_empty()


## Liefert die Steine, die gerade aufgeschlagen sind: [[Ort, Nummer], ...]
func tick(now: float, dt: float) -> Array:
	var hits := []
	if now < start:
		node.position = _home + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.012
		return hits
	vel.y = maxf(vel.y - 7.0 * dt, -10.0)
	vel += lean * tumble * 1.5 * dt
	_speed += tumble * dt
	_angle += _speed * dt
	node.position += vel * dt
	node.basis = Basis(Vector3.UP.cross(lean).normalized(), _angle)
	_odd = not _odd
	if _odd:
		return hits
	var up := Vector3(node.basis.x.y, node.basis.y.y, node.basis.z.y)
	var y := node.position.y
	for n in range(_left.size() - 1, -1, -1):
		var k := _left[n]
		var i: int = which[k]
		var off := plan.pos[i] - _mid
		if y + up.dot(off) < _home.y - _mid.y + 0.2:
			hits.append([node.position + node.basis * off, i])
			node.multimesh.set_instance_transform(k, LabBau.HIDDEN)
			_left[n] = _left[-1]
			_left.pop_back()
	if hits:
		vel.y *= 0.93
	return hits
