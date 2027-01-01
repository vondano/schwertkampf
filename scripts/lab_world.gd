class_name LabWorld
extends RefCounted
## Landschaft um das Labor: weite Ebene, Bäume und ein Ring aus Hügeln.
## Alles steht nur herum und kostet fast nichts. Gespielt wird auf der flachen Mitte.

const HILLS_FROM := 1350.0


static func build(lab: Lab) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(6400, 6400)
	var ground := ShaderMaterial.new()
	ground.shader = load("res://lab/boden.gdshader")
	Parts.node(lab, plane, ground).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hills(lab)
	_trees(lab)


static func _hills(lab: Lab) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.0016
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const AROUND := 96
	const DEEP := 9
	for d in DEEP:
		for a in AROUND:
			var angle := TAU * a / AROUND
			var share := float(d) / (DEEP - 1)
			var at := Vector3(cos(angle), 0, sin(angle)) * lerpf(HILLS_FROM, 3000.0, share)
			at.y = -6.0 + pow(share, 0.8) * 330.0 * clampf(0.55 + noise.get_noise_2d(at.x, at.z) * 1.1, 0.08, 1.3)
			st.set_color(Color(0.13, 0.19, 0.09).lerp(Color(0.33, 0.32, 0.3), clampf(at.y / 260.0, 0, 1)))
			st.add_vertex(at)
	for d in DEEP - 1:
		for a in AROUND:
			var i := d * AROUND + a
			var n := d * AROUND + (a + 1) % AROUND
			for k: int in [i, i + AROUND, n, n, i + AROUND, n + AROUND]:
				st.add_index(k)
	st.generate_normals()
	var mat := lab.paint_of(Color.WHITE, 0.17)
	var node := Parts.node(lab, st.commit(), mat)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _trees(lab: Lab) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[0.0, 1.6, 0.25, 0.2, Color(0.1, 0.055, 0.03)], [1.3, 7.0, 1.9, 0.0, Color(0.05, 0.12, 0.035)]]:
		st.set_color(part[4])
		for i in 7:
			var a := TAU * i / 7.0
			var b := TAU * (i + 1) / 7.0
			var p := [Vector3(cos(a) * part[2], part[0], sin(a) * part[2]), Vector3(cos(a) * part[3], part[1], sin(a) * part[3]),
				Vector3(cos(b) * part[3], part[1], sin(b) * part[3]), Vector3(cos(b) * part[2], part[0], sin(b) * part[2])]
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.add_vertex(p[k])
	st.generate_normals()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = 1100
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var noise := FastNoiseLite.new()
	noise.seed = 9
	noise.frequency = 0.006
	var n := 0
	while n < mm.instance_count:
		var at := Vector3(rng.randf_range(-1250, 1250), 0, rng.randf_range(-1250, 1250))
		# Kein Baum im Kampfgebiet und auf der Landebahn, sonst in Wäldchen
		if (absf(at.x) < 280 and at.z > -420 and at.z < 120) or (absf(at.x - 40) < 45 and at.z > 0 and at.z < 700) or at.length() > 1300 or noise.get_noise_2d(at.x, at.z) < 0.12:
			continue
		mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.7)), at))
		n += 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = lab.paint_of(Color.WHITE, 0.26)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lab.add_child(node)
