class_name Ragdoll
extends Node3D
## Lose Punkte, die durch Stäbe verbunden sind (Verlet). Für Besiegte und für
## abgetrennte Teile. Kann an jeder Stelle eines Knochens zerschnitten werden.

const MIN_PIECE := 0.1          ## kürzere Stümpfe werden nicht weiter zerteilt

var pts := PackedVector3Array()
var segs: Array[Array] = []     ## sichtbar: [a, b, Radius, Knochen, Mesh]
var head := -1                  ## Punkt des Kopfs oder -1
var _old := PackedVector3Array()
var _tree: Array[Array] = []    ## Skelett, zum Finden der abgetrennten Seite
var _links: Array[Array] = []   ## [a, b, Länge]
var _material: Material
var _head_mesh: MeshInstance3D
var _weapon_mesh: Node3D
var _weapon := Vector2i(-1, -1)
var _wounds: Array[Array] = []  ## [Punkt, Nachbar, Mesh, Partikel]
var _still := 0.0
var _drip := 0.0


## bones: [a, b, Radius, Knochen]   tree, braces: [a, b]
func setup(points: PackedVector3Array, old: PackedVector3Array, bones: Array, tree: Array,
		braces: Array, mat: Material, head_point := -1) -> void:
	pts = points
	_old = old
	_material = mat
	for b: Array in bones:
		segs.append([b[0], b[1], b[2], b[3], Parts.limb(self, b[2], mat)])
	for pair: Array in tree:
		_tree.append(pair)
		_link(pair[0], pair[1])
	for pair: Array in braces:
		_link(pair[0], pair[1])
	head = head_point
	if head >= 0:
		_head_mesh = Parts.ball(self, 0.14, mat)
	draw()


func set_weapon(w: Weapon, grip: int, tip: int) -> void:
	_weapon = Vector2i(grip, tip)
	_link(grip, tip)
	_weapon_mesh = Parts.weapon(self, w)


func wound(point: int, neighbour: int, radius: float) -> void:
	_wounds.append([point, neighbour, Parts.ball(self, radius * 1.08, Parts.blood()), Parts.bleeder(self)])


func _link(a: int, b: int) -> void:
	_links.append([a, b, pts[a].distance_to(pts[b])])


func find_bone(bone: int) -> int:
	for i in segs.size():
		if segs[i][3] == bone:
			return i
	return -1


## Trennt ein Stück an der Stelle t (0 bis 1). impulse schleudert den abgetrennten Teil.
func cut(index: int, t: float, impulse: Vector3) -> bool:
	if index < 0 or index >= segs.size():
		return false
	var a: int = segs[index][0]
	var b: int = segs[index][1]
	var radius: float = segs[index][2]
	var bone: int = segs[index][3]
	var size := pts[a].distance_to(pts[b])
	if size < MIN_PIECE * 2.0 or not [a, b] in _tree:
		return false
	t = clampf(t, MIN_PIECE / size, 1.0 - MIN_PIECE / size)

	# Zwei neue Enden an der Schnittstelle
	var near := pts.size()
	var far := near + 1
	for _i in 2:
		pts.append(pts[a].lerp(pts[b], t))
		_old.append(_old[a].lerp(_old[b], t))
	segs[index][1] = near
	segs.append([far, b, radius, bone, Parts.limb(self, radius, _material)])
	_tree.erase([a, b])
	_tree.append([a, near])
	_tree.append([far, b])

	# Alles, was noch am abgetrennten Ende hängt
	var side := {far: true}
	var grew := true
	while grew:
		grew = false
		for e in _tree:
			if side.has(e[0]) != side.has(e[1]):
				side[e[0]] = true
				side[e[1]] = true
				grew = true
	_links = _links.filter(func(l: Array) -> bool:
		return side.has(l[0]) == side.has(l[1]) and not (l[0] == a and l[1] == b))
	_link(a, near)
	_link(far, b)
	if bone == 0:
		# Rumpf: beide Hälften versteifen
		for l: Array in [[near, Fighter.HI_L], [near, Fighter.HI_R], [far, Fighter.SH_L], [far, Fighter.SH_R]]:
			_link(l[0], l[1])
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i: int in side:
		_old[i] -= (impulse.limit_length(12.0) * 0.18 + Vector3.UP * 0.8) * dt
	wound(near, a, radius)
	wound(far, b, radius)
	_still = 0.0
	return true


## Hält die Mitte zwischen zwei Punkten fest, der Rest hängt daran.
func hold(a: int, b: int, at: Vector3) -> void:
	var shift := at - (pts[a] + pts[b]) * 0.5
	for i: int in ([a] if a == b else [a, b]):
		pts[i] += shift
		_old[i] = pts[i]
	_still = 0.0


func push(index: int, impulse: Vector3) -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i: int in [segs[index][0], segs[index][1]]:
		_old[i] -= impulse.limit_length(12.0) * 0.15 * dt
	_still = 0.0


func tick(dt: float) -> void:
	if _still > 1.0:
		return                  # liegt ruhig, kostet nichts mehr
	var moved := 0.0
	for i in pts.size():
		var v := (pts[i] - _old[i]) * 0.996
		moved = maxf(moved, v.length())
		_old[i] = pts[i]
		pts[i] += v + Vector3.DOWN * 9.8 * dt * dt
	for _n in 8:
		for l in _links:
			var a: int = l[0]
			var b: int = l[1]
			var d := pts[b] - pts[a]
			var size := maxf(d.length(), 0.001)
			var rest: float = l[2]
			var fix := d * (0.5 * (size - rest) / size)
			pts[a] += fix
			pts[b] -= fix
		for i in pts.size():
			var floor_y := 0.13 if i == head else (0.02 if i == _weapon.x or i == _weapon.y else 0.06)
			if pts[i].y < floor_y:
				pts[i].y = floor_y
				# Bodenreibung
				_old[i].x = lerpf(_old[i].x, pts[i].x, 0.06)
				_old[i].z = lerpf(_old[i].z, pts[i].z, 0.06)
	_still = _still + dt if moved < 0.05 * dt else 0.0
	_drip += dt
	if _drip > 0.35:
		_drip = 0.0
		for w in _wounds:
			if w[3].emitting:
				Sfx.stain(pts[w[0]], randf_range(0.05, 0.13))


func _process(_dt: float) -> void:
	if _still <= 1.0:
		draw()


func draw() -> void:
	for s in segs:
		Parts.place_limb(s[4], pts[s[0]], pts[s[1]], s[2])
	if _head_mesh:
		_head_mesh.position = pts[head]
	if _weapon_mesh:
		_weapon_mesh.transform = Transform3D(Parts.along(pts[_weapon.x], pts[_weapon.y]), pts[_weapon.x])
	for w in _wounds:
		w[2].position = pts[w[0]]
		w[3].position = pts[w[0]]
		w[3].direction = (pts[w[0]] - pts[w[1]]).normalized()
