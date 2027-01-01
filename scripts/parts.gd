class_name Parts
extends RefCounted
## Baut die sichtbaren Teile: Knochen, Waffen, Wunden.

const BLOOD := Color(0.32, 0.015, 0.015)
static var _blood_mat: StandardMaterial3D


static func paint(color: Color, roughness := 0.8) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


## Leuchtet von selbst
static func glow(color: Color) -> StandardMaterial3D:
	var mat := paint(color)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func blood() -> StandardMaterial3D:
	if _blood_mat == null:
		_blood_mat = paint(BLOOD, 0.45)
	return _blood_mat


static func node(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	parent.add_child(n)
	return n


static func limb(parent: Node3D, radius: float, mat: Material) -> MeshInstance3D:
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = 1.0
	capsule.radial_segments = 10
	capsule.rings = 3
	return node(parent, capsule, mat)


static func ball(parent: Node3D, radius: float, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	return node(parent, mesh, mat)


static func box(parent: Node3D, size: Vector3, y: float, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	node(parent, mesh, mat).position.y = y


## Waffe mit Ursprung an der Hand, die Spitze zeigt nach +Y.
static func weapon(parent: Node3D, w: Weapon) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var steel := paint(Color(0.86, 0.89, 0.93), 0.35)
	var iron := paint(Color(0.42, 0.44, 0.48), 0.5)
	var wood := paint(Color(0.32, 0.22, 0.14))
	var tail := w.hand_gap() + 0.1
	var thick := 0.024 + w.weight * 0.004
	if w.energy:
		# Heller Kern in einem durchsichtigen Schein
		box(root, Vector3(0.04, 0.26, 0.04), -0.08, iron)
		box(root, Vector3(0.026, w.length - 0.05, 0.026), w.length * 0.5 + 0.025, glow(Color(0.85, 0.98, 1.0)))
		box(root, Vector3(0.075, w.length, 0.075), w.length * 0.5 + 0.04, glow(Color(0.1, 0.65, 1.0, 0.4)))
		return root
	if w.sharp < Weapon.CAN_CUT:
		# stumpf: Schaft mit Kopf
		box(root, Vector3(thick, w.length + tail, thick), (w.length - tail) * 0.5, wood)
		var head := ball(root, 0.04 + pow(w.weight * (0.3 + w.balance), 0.333) * 0.035, iron)
		head.position.y = w.length - 0.05
	elif w.length > 1.5:
		# lang: Schaft mit kurzer Klinge
		box(root, Vector3(thick, w.length - 0.28 + tail, thick), (w.length - 0.28 - tail) * 0.5, wood)
		box(root, Vector3(0.055, 0.3, 0.014), w.length - 0.15, steel)
	else:
		box(root, Vector3(0.034 + w.weight * 0.012, w.length, 0.014), w.length * 0.5, steel)
		box(root, Vector3(0.032, tail, 0.032), -tail * 0.5 + 0.03, wood)
		if w.length > 0.5:
			box(root, Vector3(0.24, 0.035, 0.035), 0.05, wood)
	return root


## Kurze Zeit blutende Wunde
static func bleeder(parent: Node3D) -> CPUParticles3D:
	var dots := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.028
	mesh.material = blood()
	dots.mesh = mesh
	dots.amount = 22
	dots.lifetime = 0.55
	dots.spread = 28.0
	dots.initial_velocity_min = 0.8
	dots.initial_velocity_max = 2.4
	dots.local_coords = false
	parent.add_child(dots)
	var timer := Timer.new()    # hängt an der Wunde und verschwindet mit ihr
	timer.one_shot = true
	timer.wait_time = 3.5
	timer.autostart = true
	timer.timeout.connect(dots.set_emitting.bind(false))
	dots.add_child(timer)
	return dots


## Ausrichtung mit Y von a nach b
static func along(a: Vector3, b: Vector3, hint := Vector3.RIGHT) -> Basis:
	var y := (b - a).normalized()
	if y == Vector3.ZERO:
		y = Vector3.UP
	var x := hint - y * hint.dot(y)
	if x.length() < 0.01:
		x = y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y))


static func place_limb(n: MeshInstance3D, a: Vector3, b: Vector3, radius: float) -> void:
	n.transform = Transform3D(along(a, b) * Basis.from_scale(Vector3(1, a.distance_to(b) + radius, 1)), (a + b) * 0.5)
