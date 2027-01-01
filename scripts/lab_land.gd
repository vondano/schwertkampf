class_name LabLand
extends RefCounted
## Landschaft der Belagerung: eigener Hügel, ein Tal und gegenüber die Festung auf vier Stufen am Hang.
## Die Formel steht noch einmal in lab/gelaende.gdshaderinc, immer beide ändern.

const HILL := 18.0              ## Höhe des eigenen Hügels (m)
const ROWS := [-108.0, -132.0, -156.0, -180.0]  ## Mitte der vier ebenen Stufen
const TOP := 25.0               ## höher ist es nirgends


static func height(x: float, z: float) -> float:
	var own := HILL * clampf((66.0 - Vector2(x, z - 34.0).length()) / 30.0, 0.0, 1.0)
	var s := (-100.5 - z) / 24.0
	var up := 6.0 * (1.0 - smoothstep(-100.5, -88.0, z))
	if s >= 0.0:
		var k := minf(floorf(s), 3.0)
		up = 6.0 * (k + 1.0) + (6.0 * smoothstep(15.0, 24.0, (s - floorf(s)) * 24.0) if k < 2.5 else 0.0)
	up *= (1.0 - smoothstep(70.0, 130.0, absf(x))) * smoothstep(-290.0, -205.0, z)
	return maxf(own, up)


static func build(lab: Lab) -> void:
	const STEP := 3.0
	const WIDE := 92
	const DEEP := 136
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in DEEP:
		for ix in WIDE:
			var x := (ix - (WIDE - 1) * 0.5) * STEP
			var z := 108.0 - iz * STEP
			var y := height(x, z)
			var steep := Vector2(height(x + 1.0, z) - height(x - 1.0, z), height(x, z + 1.0) - height(x, z - 1.0)) * 0.5
			var green := Color(0.085, 0.14, 0.05).lerp(Color(0.12, 0.17, 0.07), clampf(y / TOP, 0.0, 1.0))
			st.set_color(green.lerp(Color(0.19, 0.15, 0.1), clampf(steep.length() * 1.6, 0.0, 0.85)))
			st.set_normal(Vector3(-steep.x, 1.0, -steep.y).normalized())
			# Im flachen Tal liegt es knapp unter der Ebene, sonst würde es flimmern.
			st.add_vertex(Vector3(x, y - 0.06 * (1.0 - minf(y, 1.0)), z))
	for iz in DEEP - 1:
		for ix in WIDE - 1:
			var i := iz * WIDE + ix
			for k: int in [i, i + WIDE, i + 1, i + 1, i + WIDE, i + WIDE + 1]:
				st.add_index(k)
	var node := Parts.node(lab, st.commit(), lab.paint_of(Color.WHITE, 0.18))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
