class_name LabRag
extends RefCounted
## Schlanker Ragdoll für das Labor: Punkte an Stäben, gezeichnet über ein gemeinsames MultiMesh.

const LINKS := [[0, 1], [1, 2], [1, 3], [1, 6], [0, 9], [0, 12], [3, 4], [4, 5], [6, 7], [7, 8],
	[9, 10], [10, 11], [12, 13], [13, 14], [0, 2], [3, 6], [9, 12], [3, 9], [6, 12], [3, 12]]
const ROUNDS := 4
static var _lengths := PackedFloat32Array()

var pts := PackedVector3Array()
var age := 0.0
var life := 6.0
var color := Color.WHITE
var floor_y := 0.0              ## Höhe des Bodens hier
var _old := PackedVector3Array()
var _still := 0.0


func _init(at: Vector3, yaw: float, velocity: Vector3, spin: float, dt: float, tint: Color) -> void:
	if _lengths.is_empty():
		for l: Array in LINKS:
			_lengths.append(LabMeshes.REST[l[0]].distance_to(LabMeshes.REST[l[1]]))
	color = tint
	var turn := Basis(Vector3.UP, yaw)
	var axis := Vector3.UP.cross(velocity).normalized() * spin
	for r in LabMeshes.REST:
		var local := turn * r
		var v := velocity + axis.cross(local - Vector3(0, 0.9, 0))
		v += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 1.5
		pts.append(at + local)
		_old.append(at + local - v * dt)


## Nach einer Änderung der Schrittweite (Zeitlupe) soll das Tempo gleich bleiben.
func rescale(ratio: float) -> void:
	for i in pts.size():
		_old[i] = pts[i] - (pts[i] - _old[i]) * ratio


## Schubs von außen
func push(velocity: Vector3, dt: float) -> void:
	for i in pts.size():
		_old[i] -= velocity * dt * randf_range(0.7, 1.3)
	_still = 0.0


## true, solange sich noch etwas bewegt
func tick(dt: float) -> bool:
	age += dt
	if _still > 0.4:
		return false
	var fall := Vector3(0, -9.8 * dt * dt, 0)
	var moved := 0.0
	for i in pts.size():
		var q := pts[i]
		var v := (q - _old[i]) * 0.995
		moved = maxf(moved, v.length_squared())
		_old[i] = q
		pts[i] = q + v + fall
	for _n in ROUNDS:
		for k in LINKS.size():
			var a: int = LINKS[k][0]
			var b: int = LINKS[k][1]
			var d := pts[b] - pts[a]
			var size := maxf(d.length(), 0.001)
			d *= 0.5 * (size - _lengths[k]) / size
			pts[a] += d
			pts[b] -= d
	for i in pts.size():
		var low := floor_y + (0.14 if i == 2 else 0.06)
		if pts[i].y < low:
			pts[i].y = low
			_old[i].x = lerpf(_old[i].x, pts[i].x, 0.25)
			_old[i].z = lerpf(_old[i].z, pts[i].z, 0.25)
	_still = _still + dt if moved < 0.0144 * dt * dt * 9.0 else 0.0
	return true
