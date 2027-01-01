class_name LabMeshes
extends RefCounted
## Einfache Körper für das Zerstörungslabor, alles in einem Netz pro Figur.

## Gleiche Punkte wie bei Fighter, Grundhaltung mit Blick nach -Z
const REST: Array[Vector3] = [
	Vector3(0, 0.9, 0), Vector3(0, 1.42, 0), Vector3(0, 1.69, -0.03),
	Vector3(-0.19, 1.42, 0), Vector3(-0.28, 1.16, 0.05), Vector3(-0.2, 1.05, -0.24),
	Vector3(0.19, 1.42, 0), Vector3(0.28, 1.16, 0.05), Vector3(0.2, 1.05, -0.24),
	Vector3(-0.1, 0.9, 0), Vector3(-0.13, 0.47, -0.06), Vector3(-0.15, 0.05, 0),
	Vector3(0.1, 0.9, 0), Vector3(0.13, 0.47, -0.06), Vector3(0.15, 0.05, 0)]
## [von, bis, Radius, Körperteil im Shader], die wichtigsten zuerst
const LIMBS := [
	[0, 1, 0.085, 0], [2, 2, 0.14, 0],
	[9, 10, 0.055, 1], [12, 13, 0.055, 3], [3, 4, 0.045, 5], [6, 7, 0.045, 7],
	[10, 11, 0.047, 2], [13, 14, 0.047, 4], [4, 5, 0.04, 6], [7, 8, 0.04, 8],
	[3, 6, 0.05, 0], [9, 12, 0.055, 0], [1, 2, 0.045, 0]]
const HEAD := 1                 ## Nummer in LIMBS
const SWORD_TIP := Vector3(0.24, 1.72, -0.78)
const SIDES := 6

static var _v := PackedVector3Array()
static var _n := PackedVector3Array()
static var _uv := PackedVector2Array()
static var _uv2 := PackedVector2Array()


static func figure(sword := true) -> ArrayMesh:
	_clear()
	for l: Array in LIMBS:
		if l[0] == l[1]:
			_ball(REST[l[0]], l[2], Vector2(l[3], 0))
		else:
			_tube(REST[l[0]], REST[l[1]], l[2], l[2], Vector2(l[3], 0), Vector2(l[3], 0))
	if not sword:
		return _mesh()
	var hand := REST[8]
	var dir := (SWORD_TIP - hand).normalized()
	_tube(hand - dir * 0.14, hand + dir * 0.05, 0.02, 0.0, Vector2(8, 2), Vector2(8, 2), 4)
	_tube(hand + dir * 0.05, SWORD_TIP, 0.02, 0.0, Vector2(8, 1), Vector2(8, 1), 4)
	return _mesh()


## Röhre von -0.5 bis 0.5 mit Radius 1. UV.x sagt dem Shader, wie weit die Kappe übersteht.
static func limb_unit() -> ArrayMesh:
	_clear()
	_tube(Vector3.DOWN * 0.5, Vector3.UP * 0.5, 1.0, 0.0, Vector2(-0.7, 0), Vector2(0.7, 0))
	return _mesh()


## Flocken, verteilt über den Körper
static func flakes(count: int) -> ArrayMesh:
	_clear()
	_uv2.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in count:
		var l: Array = LIMBS[[0, 0, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10][i % 13]]
		var at := REST[l[0]].lerp(REST[l[1]], rng.randf())
		at += Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * float(l[2])
		var chance := Vector2(rng.randf(), rng.randf())
		for corner: Vector2 in [Vector2(-1, -0.8), Vector2(1, -0.6), Vector2(0.1, 1)]:
			_v.append(at)
			_n.append(Vector3.UP)
			_uv.append(corner)
			_uv2.append(chance)
	return _mesh(true)


static func quad() -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 2.0
	return mesh


static func _clear() -> void:
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_uv = PackedVector2Array()
	_uv2 = PackedVector2Array()


static func _mesh(with_uv2 := false) -> ArrayMesh:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _v
	data[Mesh.ARRAY_NORMAL] = _n
	data[Mesh.ARRAY_TEX_UV] = _uv
	if with_uv2:
		data[Mesh.ARRAY_TEX_UV2] = _uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


## Röhre mit angeschrägten Enden
static func _tube(a: Vector3, b: Vector3, radius: float, cap: float, uv_a: Vector2, uv_b: Vector2, sides := SIDES) -> void:
	var frame := Parts.along(a, b)
	var up := frame.y
	# [Mitte, Radius, Neigung der Normale, UV]
	var plain := Vector2(0, uv_a.y) if cap == 0.0 and uv_a.x < 0.0 else uv_a
	var rings := [[a - up * cap * 0.7, 0.0, -1.0, uv_a], [a - up * cap * 0.5, radius * 0.7, -0.7, uv_a], [a, radius, 0.0, plain],
		[b, radius, 0.0, plain], [b + up * cap * 0.5, radius * 0.7, 0.7, uv_b], [b + up * cap * 0.7, 0.0, 1.0, uv_b]]
	# Ohne Kappe reicht der Mantel: Die Menge soll wenig Ecken haben.
	for r: int in ([2] if cap == 0.0 and uv_a.x >= 0.0 else range(rings.size() - 1)):
		for i in sides:
			for corner: Array in [[r, i], [r + 1, i], [r + 1, i + 1], [r, i], [r + 1, i + 1], [r, i + 1]]:
				var ring: Array = rings[corner[0]]
				var angle: float = TAU * corner[1] / sides
				var out := frame.x * cos(angle) + frame.z * sin(angle)
				_v.append(ring[0] + out * ring[1])
				_n.append((out * sqrt(1.0 - ring[2] * ring[2]) + up * ring[2]).normalized())
				_uv.append(ring[3])


static func _ball(at: Vector3, radius: float, uv: Vector2) -> void:
	for y in 4:
		for i in 7:
			for corner: Array in [[y, i], [y, i + 1], [y + 1, i + 1], [y, i], [y + 1, i + 1], [y + 1, i]]:
				var up: float = PI * corner[0] / 4.0
				var angle: float = TAU * corner[1] / 7.0
				var out := Vector3(sin(up) * cos(angle), cos(up), sin(up) * sin(angle))
				_v.append(at + out * radius)
				_n.append(out)
				_uv.append(uv)
