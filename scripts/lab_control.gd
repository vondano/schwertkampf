class_name LabControl
extends Node3D
## Etwas, das man im Labor steuern kann: Figur, Fahrzeug, Killstreak, Editor.
## Lab leitet Maus und Tasten an das weiter, was gerade dran ist.

var lab: Lab


func setup(where: Lab) -> void:
	lab = where


func enter() -> void:
	pass


func leave() -> void:
	pass


func look(_move: Vector2) -> void:
	pass


func button(_which: int, _on: bool) -> void:
	pass


## true, wenn die Taste verbraucht ist
func key(_code: Key) -> bool:
	return false


func tick(_dt: float) -> void:
	pass


func info() -> String:
	return ""


func sight() -> String:
	return "punkt"


func axis(minus: Key, plus: Key) -> float:
	return lab._key(plus) - lab._key(minus)


## Kasten als einfaches Bauteil
func block(parent: Node3D, size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO, heat := 0.3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := Parts.node(parent, mesh, lab.paint_of(color, heat))
	node.position = at
	node.rotation = turn
	return node


func tube(parent: Node3D, radius: float, length: float, at: Vector3, color: Color, end := -1.0, heat := 0.3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if end < 0.0 else end
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 10
	mesh.rings = 0
	var node := Parts.node(parent, mesh, lab.paint_of(color, heat))
	node.position = at
	node.rotation.x = -PI / 2       # liegt nach vorn (-Z)
	return node
