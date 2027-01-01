class_name LabBau
extends RefCounted
## Ein stehendes Bauwerk im Labor. Prüft nach Treffern, was noch Halt hat.
## Die Prüfung läuft häppchenweise über mehrere Schritte.

const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

var plan: LabPlan
var at := Vector3.ZERO
var node := MultiMeshInstance3D.new()
var alive := PackedByteArray()
var left := 0
var standing := {}              ## Stein -> [[Gruppe, Nummer], ...]
var hit_way := Vector3.BACK     ## Richtung des letzten Treffers
var lean := Vector3.ZERO        ## wohin es beim Einsturz kippt
var _dirty := false
var _solving := false
var _level := 0
var _spot := 0
var _queues: Array[PackedInt32Array] = []
var _reach := PackedByteArray()
var _cut := 9999


func _init(what: LabPlan, where: Vector3, mesh: Mesh, material: Material) -> void:
	plan = what
	at = where
	left = plan.pos.size()
	alive.resize(left)
	alive.fill(1)
	node.multimesh = blocks(plan, range(left), Vector3.ZERO, mesh)
	node.material_override = material
	node.position = at
	node.custom_aabb = plan.box


static func blocks(plan: LabPlan, which: Array, origin: Vector3, mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = which.size()
	for k in which.size():
		var i: int = which[k]
		mm.set_instance_transform(k, Transform3D(plan.turn[i] * Basis.from_scale(plan.half[i] * 2.0), plan.pos[i] - origin))
		mm.set_instance_color(k, plan.tint[i])
	return mm


## Stehende Steine im Umkreis: [[Abstand, Nummer], ...]
func query(where: Vector3, radius: float) -> Array:
	var out := []
	var local := where - at
	var area := AABB(local - Vector3.ONE * radius, Vector3.ONE * radius * 2.0)
	if left == 0 or not area.intersects(plan.box):
		return out
	area = area.intersection(plan.box)
	var seen := {}
	for c in plan._cells(area):
		for i: int in plan.grid.get(c, PackedInt32Array()):
			if alive[i] and not seen.has(i):
				seen[i] = true
				var d := plan.distance(i, local)
				if d < radius:
					out.append([d, i])
	return out


## Stein an diesem Punkt oder -1
func solid(where: Vector3, through_gate := false) -> int:
	var local := where - at
	for i: int in plan.grid.get(Vector3i((local / LabPlan.CELL).floor()), PackedInt32Array()):
		if alive[i] and plan.distance(i, local) <= 0.0 and not (through_gate and plan.gate.has(i)):
			return i
	return -1


## Wie weit ein Strahl kommt, bevor er auf einen Stein trifft
func ray(from: Vector3, way: Vector3, far: float, through_gate := false) -> float:
	var local := from - at
	var enter: Variant = plan.box.grow(0.05).intersects_ray(local, way)
	if left == 0 or (enter == null and not plan.box.has_point(local)):
		return far
	# Nur prüfen, solange der Strahl im Bauwerk ist
	var t := 0.0 if enter == null or plan.box.has_point(local) else local.distance_to(enter)
	var end := minf(far, t + plan.box.size.length())
	var room := plan.box.grow(0.3)
	while t < end and room.has_point(local + way * t):
		if solid(from + way * t, through_gate) >= 0:
			return t
		t += 0.12
	return far


func remove(i: int) -> void:
	alive[i] = 0
	left -= 1
	node.multimesh.set_instance_transform(i, HIDDEN)
	_dirty = true


## Rechnet ein Stück weiter. Ist die Prüfung fertig, kommt zurück, was keinen Halt mehr hat.
func solve(budget: int) -> PackedInt32Array:
	var loose := PackedInt32Array()
	if not _solving:
		if not _dirty:
			return loose
		_start()
	while _level < _queues.size():
		var queue := _queues[_level]
		while _spot < queue.size():
			if budget <= 0:
				_queues[_level] = queue
				return loose
			budget -= 1
			var b := queue[_spot]
			_spot += 1
			if _reach[b] != _level or not alive[b]:
				continue
			var links := plan.links[b]
			var costs := plan.costs[b]
			for k in links.size():
				var n := links[k]
				var l := _level + costs[k]
				if l < _reach[n] and l <= plan.reach and alive[n] and plan.row[n] <= _cut:
					_reach[n] = l
					if l == _level:
						queue.append(n)
					else:
						_queues[l].append(n)
		_level += 1
		_spot = 0
	_solving = false
	for i in alive.size():
		if alive[i] and _reach[i] == 255:
			loose.append(i)
	return loose


func _start() -> void:
	_dirty = false
	_solving = true
	_level = 0
	_spot = 0
	_reach.resize(alive.size())
	_reach.fill(255)
	_queues.clear()
	for l in plan.reach + 1:
		_queues.append(PackedInt32Array())
	_cut = 9999
	lean = hit_way
	if plan.weak > 0.0:
		var count := {}
		for i in alive.size():
			if alive[i] and plan.tint[i].a > 0.5:
				count[plan.row[i]] = count.get(plan.row[i], 0) + 1
		var top: int = plan.row_size.keys().max() * 0.7
		for r: int in plan.row_size:
			if r < top and count.get(r, 0) < plan.row_size[r] * plan.weak:
				_cut = mini(_cut, r)
		if _cut < 9999:
			# Es kippt dorthin, wo unten am meisten fehlt.
			var gone := Vector3.ZERO
			for i in alive.size():
				if plan.row[i] == _cut and not alive[i]:
					gone += plan.pos[i] * Vector3(1, 0, 1)
			lean = gone.normalized() if gone.length() > 0.5 else hit_way
	for i in alive.size():
		if alive[i] and plan.pos[i].y - plan.half[i].y < 0.05:
			_reach[i] = 0
			_queues[0].append(i)


## Teilt lose Steine in zusammenhängende Brocken auf.
func lumps(loose: PackedInt32Array, size: int) -> Array:
	var open := {}
	for i in loose:
		open[i] = true
	var out := []
	for first in loose:
		if not open.has(first):
			continue
		open.erase(first)
		var lump := [first]
		var k := 0
		var limit := int(size * randf_range(0.5, 1.4)) + 1
		while k < lump.size() and lump.size() < limit:
			for n in plan.links[lump[k]]:
				if open.has(n) and lump.size() < limit:
					open.erase(n)
					lump.append(n)
			k += 1
		out.append(lump)
	return out


## Zustand für das Netz: ein Bit pro Stein, gepackt. Mehr muss der Host nie schicken,
## Staub, Ziegel und Brocken rechnet jeder PC selbst.
func pack() -> PackedByteArray:
	var bits := PackedByteArray()
	bits.resize(ceili(alive.size() / 8.0))
	for i in alive.size():
		if alive[i]:
			bits[i >> 3] |= 1 << (i & 7)
	return bits.compress(FileAccess.COMPRESSION_DEFLATE)


## Welche Steine hier noch stehen, beim Host aber schon fehlen
func missing(packed: PackedByteArray) -> PackedInt32Array:
	var bits := packed.decompress(ceili(alive.size() / 8.0), FileAccess.COMPRESSION_DEFLATE)
	var out := PackedInt32Array()
	if bits.size() == ceili(alive.size() / 8.0):
		for i in alive.size():
			if alive[i] and not bits[i >> 3] & (1 << (i & 7)):
				out.append(i)
	return out
