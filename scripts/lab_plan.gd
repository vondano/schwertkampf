class_name LabPlan
extends RefCounted
## Bauplan eines Bauwerks im Labor: alle Steine und Bretter und wer wen berührt.
## Wird einmal berechnet und dann bei jedem Neuaufstellen wiederverwendet.

enum Kind {WALL, HOUSE, CASTLE, TOWER}
const CELL := 1.0
const RED := Color(0.34, 0.12, 0.075)
const GREY := Color(0.3, 0.29, 0.27)
const SAND := Color(0.42, 0.34, 0.23)
const WOOD := Color(0.17, 0.09, 0.04, 0.0)
const TILE := Color(0.27, 0.06, 0.035, 0.0)

static var _known := {}

var pos := PackedVector3Array()
var half := PackedVector3Array()
var turn: Array[Basis] = []
var tint := PackedColorArray()
var row := PackedInt32Array()
var row_size := {}                      ## Reihe -> Zahl der Steine
var links: Array[PackedInt32Array] = [] ## Nachbarn
var costs: Array[PackedByteArray] = []  ## 0 = Nachbar liegt obendrauf, 1 = daneben, 2 = darunter
var grid := {}                          ## Rasterzelle -> Nummern
var box := AABB()
var spots := PackedVector3Array()       ## Plätze für Gegner drin und obendrauf
var gate := {}                          ## Bretter der Tore: Spieler gehen hindurch, Gegner nicht
var row_height := 0.3
var reach := 4          ## so viele Steine weit trägt sich ein Überhang
var weak := 0.0         ## fällt eine Reihe unter diesen Anteil, stürzt alles darüber ein
var _base := Basis.IDENTITY
var tough := 1.0        ## wie gut es Explosionen aushält
var lump := 26          ## Steine pro Brocken


static func of(kind: Kind) -> LabPlan:
	if not _known.has(kind):
		var plan := LabPlan.new()
		match kind:
			Kind.WALL: plan._wall()
			Kind.HOUSE: plan._house()
			Kind.CASTLE: plan._castle()
			Kind.TOWER: plan._tower()
		plan._connect_all()
		_known[kind] = plan
	return _known[kind]


## Mauer nach Maß für den Level-Editor. Tore: Abstände vom Anfang der Mauer
static func custom(kind: Kind, length: float, angle: float, gates: Array) -> LabPlan:
	var key := "%d %.1f %.3f %s" % [kind, length, angle, gates]
	if not _known.has(key):
		var plan := LabPlan.new()
		plan._base = Basis(Vector3.UP, angle)
		if kind == Kind.CASTLE:
			plan._castle(maxf(roundf(length / 1.2), 3.0) * 1.2, gates)
		else:
			plan._wall(maxf(length, 1.2), gates)
		plan._connect_all()
		_known[key] = plan
	return _known[key]


func _wall(length := 16.0, gates := []) -> void:
	reach = 4
	var holes := []
	for g: float in gates:
		holes.append(Rect2(g - 1.0, 0, 2.0, 2.4))
	_straight(Vector3(-length / 2, 0, 0), Vector3.RIGHT, length, 3.6, 0.4, Vector2(0.6, 0.3), holes, RED)


func _house() -> void:
	weak = 0.7
	const W := 9.0
	const D := 6.6
	const H := 6.0
	const T := 0.3
	var brick := Vector2(0.6, 0.3)
	var upper := [Rect2(1.2, 3.9, 1.2, 1.2), Rect2(3.9, 3.9, 1.2, 1.2), Rect2(6.6, 3.9, 1.2, 1.2)]
	_straight(Vector3(-W / 2, 0, D / 2 - T / 2), Vector3.RIGHT, W, H, T, brick,
			[Rect2(3.9, 0, 1.2, 2.1), Rect2(1.2, 0.9, 1.2, 1.2), Rect2(6.6, 0.9, 1.2, 1.2)] + upper, SAND)
	_straight(Vector3(-W / 2, 0, -D / 2 + T / 2), Vector3.RIGHT, W, H, T, brick,
			[Rect2(1.8, 0.9, 1.2, 1.2), Rect2(6.0, 0.9, 1.2, 1.2)] + upper, SAND)
	for side: float in [-1.0, 1.0]:
		var x := side * (W / 2 - T / 2)
		_straight(Vector3(x, 0, -D / 2 + T), Vector3.BACK, D - T * 2, H, T, brick,
				[Rect2(2.4, 0.9, 1.2, 1.2), Rect2(2.4, 3.9, 1.2, 1.2)], SAND)
		# Giebel
		for r in 9:
			var wide := (D - 0.4) * (1.0 - (r + 0.6) / 10.0)
			var count := maxi(roundi(wide / 0.6), 1)
			for i in count:
				_add(Vector3(x, H + 0.15 + r * 0.3, ((i + 0.5) / count - 0.5) * wide), Vector3(T, 0.3, wide / count), SAND)
	# Decken aus Brettern
	for y: float in [2.95, 5.95]:
		for i in 14:
			_add(Vector3(-W / 2 + T + 0.3 + i * 0.6, y, 0), Vector3(0.58, 0.12, D - T * 2 + 0.02), WOOD)
	# Dach
	var slope := atan2(3.0, D / 2)
	for side: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.RIGHT, side * slope)
		for r in 8:
			var along := (r + 0.5) / 8.0
			for i in 7:
				_add(Vector3((i - 3) * 1.35, H + 0.05 + along * 3.0, side * (D / 2 + 0.15) * (1.0 - along)), Vector3(1.34, 0.12, 0.6), TILE, tilt)
	for i in 9:
		spots.append(Vector3(-3.2 + i % 5 * 1.6, 0, 1.2 if i < 5 else -1.2))
		spots.append(Vector3(-3.2 + i % 5 * 1.6, 3.01, 1.3 if i < 5 else -1.3))


func _castle(long := 30.0, gates := [15.0]) -> void:
	reach = 3
	tough = 0.75
	lump = 14
	row_height = 0.6
	const H := 6.0
	var holes := []
	for g: float in gates:
		holes.append(Rect2(g - 1.8, 0, 3.6, 3.6))
	for layer in 3:
		_straight(Vector3(-long / 2, 0, (1 - layer) * 0.8), Vector3.RIGHT, long, H, 0.8, Vector2(1.2, 0.6), holes, GREY, layer * 0.4)
	for i in roundi(long / 1.2):
		_add(Vector3(-long / 2 + 0.6 + i * 1.2, H + 0.3, 1.0), Vector3(1.2, 0.6, 0.4), GREY)
		if i % 2 == 0:
			_add(Vector3(-long / 2 + 0.6 + i * 1.2, H + 0.9, 1.0), Vector3(1.0, 0.6, 0.4), GREY)
	for i in 6 * gates.size():
		gate[pos.size()] = true
		_add(Vector3(gates[i / 6] - long / 2 - 1.5 + i % 6 * 0.6, 1.79, 0.3), Vector3(0.58, 3.58, 0.18), WOOD)
	for i in roundi(long / 1.2) - 1:
		spots.append(_base * Vector3(-long / 2 + 1.2 + i * 1.2, H, 0.2 if i % 2 else -0.6))


func _tower() -> void:
	weak = 0.55
	tough = 0.85
	reach = 4
	lump = 170
	row_height = 0.5
	const OUT := 3.0
	const THICK := 0.6
	const COUNT := 18
	const ROWS := 20
	var size := Vector3(2.0 * OUT * tan(PI / COUNT), 0.5, THICK)
	for r in ROWS + 2:
		for i in COUNT:
			var a := TAU * (i + (r % 2) * 0.5) / COUNT
			# Tür unten, Schießscharten weiter oben, Zinnen ganz oben
			if (r < 4 and absf(angle_difference(a, 0.0)) < 0.3) or (r in [9, 10, 15] and i % 6 == 2) or (r == ROWS + 1 and i % 3 == 0):
				continue
			var facing := Basis(Vector3.UP, a)
			_add(facing * Vector3(0, r * 0.5 + 0.25, OUT - THICK / 2), size, GREY, facing)
	var inner := OUT - THICK
	for y: float in [4.9, 9.9]:
		for i in 9:
			var x := (i - 4) * 0.52
			_add(Vector3(x, y, 0), Vector3(0.5, 0.14, 2.0 * sqrt(inner * inner - x * x) + 0.02), WOOD)
	for i in 7:
		var a := TAU * i / 7.0
		spots.append(Vector3(sin(a) * 1.7, 9.97, cos(a) * 1.7))
		if i < 5:
			spots.append(Vector3(sin(a) * 1.3, 4.97, cos(a) * 1.3))


## Gerade Mauer mit versetzten Steinen. Löcher: x entlang der Mauer, y Höhe.
func _straight(from: Vector3, dir: Vector3, length: float, height: float, thick: float, brick: Vector2, holes: Array, color: Color, shift := 0.0) -> void:
	for r in roundi(height / brick.y):
		var y := (r + 0.5) * brick.y
		var s := -fmod((r % 2) * brick.x * 0.5 + shift, brick.x)
		while s < length - 0.01:
			var parts := [Vector2(maxf(s, 0.0), minf(s + brick.x, length))]
			for hole: Rect2 in holes:
				if y < hole.position.y or y > hole.end.y:
					continue
				var kept := []
				for p: Vector2 in parts:
					kept.append(Vector2(p.x, minf(p.y, hole.position.x)))
					kept.append(Vector2(maxf(p.x, hole.end.x), p.y))
				parts = kept
			for p: Vector2 in parts:
				if p.y - p.x > 0.05:
					var size := Vector3(p.y - p.x, brick.y, thick)
					if absf(dir.z) > 0.5:
						size = Vector3(thick, brick.y, p.y - p.x)
					_add(from + dir * ((p.x + p.y) * 0.5) + Vector3.UP * y, size, color)
			s += brick.x


func _add(at: Vector3, size: Vector3, color: Color, facing := Basis.IDENTITY) -> void:
	pos.append(_base * at)
	half.append(size * 0.5)
	turn.append(_base * facing)
	var shade := randf_range(0.78, 1.2)
	tint.append(Color(color.r * shade, color.g * shade * randf_range(0.93, 1.07), color.b * shade, color.a))


func _bounds(i: int) -> AABB:
	return Transform3D(turn[i], pos[i]) * AABB(-half[i], half[i] * 2.0)


func _cells(area: AABB) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var a := Vector3i((area.position / CELL).floor())
	var b := Vector3i((area.end / CELL).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for z in range(a.z, b.z + 1):
				out.append(Vector3i(x, y, z))
	return out


func _connect_all() -> void:
	var bounds: Array[AABB] = []
	for i in pos.size():
		var b := _bounds(i)
		bounds.append(b)
		box = b if i == 0 else box.merge(b)
		row.append(int(pos[i].y / row_height))
		if tint[i].a > 0.5:
			row_size[row[i]] = row_size.get(row[i], 0) + 1
		for c in _cells(b):
			if not grid.has(c):
				grid[c] = PackedInt32Array()
			grid[c].append(i)
	for i in pos.size():
		var mine := PackedInt32Array()
		var cost := PackedByteArray()
		var wide := bounds[i].grow(0.05)
		var seen := {i: true}
		for c in _cells(wide):
			for n: int in grid.get(c, PackedInt32Array()):
				if not seen.has(n):
					seen[n] = true
					if wide.intersects(bounds[n]):
						mine.append(n)
						var up := pos[n].y - pos[i].y
						cost.append(0 if up > 0.1 else (2 if up < -0.1 else 1))
		links.append(mine)
		costs.append(cost)


## Nächster Punkt auf der Oberfläche eines Steins
func closest(i: int, at: Vector3) -> Vector3:
	return pos[i] + turn[i] * ((at - pos[i]) * turn[i]).clamp(-half[i], half[i])


## Abstand eines Punktes von einem Stein
func distance(i: int, at: Vector3) -> float:
	var d := ((at - pos[i]) * turn[i]).abs() - half[i]
	return d.max(Vector3.ZERO).length()
