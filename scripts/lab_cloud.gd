class_name LabCloud
extends MultiMeshInstance3D
## Viele gleiche Dinge, die nach dem Start allein auf der Grafikkarte weiterfliegen.
## Sind alle Plätze belegt, wird der älteste neu benutzt.

var material := ShaderMaterial.new()
var _next := 0
var _ends := PackedFloat32Array()   ## Ablaufzeit je Platz
var _latest := 0.0


func _init(mesh: Mesh, shader: Shader, capacity: int, shadows: bool) -> void:
	material.shader = shader
	material_override = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 1    # einer, damit der Shader gleich geladen wird
	_ends.resize(capacity)
	# Die Matrix ist keine echte Lage, deshalb gibt es hier eine feste Größe.
	custom_aabb = AABB(Vector3(-300, -20, -300), Vector3(600, 120, 600))
	cast_shadow = SHADOW_CASTING_SETTING_ON if shadows else SHADOW_CASTING_SETTING_OFF
	for i in capacity:
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3(-1000, 0, 0), Vector3.ZERO), Vector3.ZERO))


func add(x: Vector3, y: Vector3, z: Vector3, at: Vector3, color: Color, end: float) -> int:
	var i := _next
	_next = (_next + 1) % multimesh.instance_count
	multimesh.set_instance_transform(i, Transform3D(Basis(x, y, z), at))
	multimesh.set_instance_color(i, color)
	multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, i + 1)
	_ends[i] = end
	_latest = maxf(_latest, end)
	return i


func remove(i: int) -> void:
	multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3(-1000, 0, 0), Vector3.ZERO), Vector3.ZERO))
	_ends[i] = 0.0


func update(now: float) -> void:
	material.set_shader_parameter("now", now)
	if _next > 0 and now > _latest:
		clear()


func clear() -> void:
	for i in multimesh.visible_instance_count:
		remove(i)
	_next = 0
	_latest = 0.0
	multimesh.visible_instance_count = 1


## Wie viele gerade zu sehen sind
func busy(now: float) -> int:
	var n := 0
	for i in multimesh.visible_instance_count:
		if _ends[i] > now:
			n += 1
	return n
