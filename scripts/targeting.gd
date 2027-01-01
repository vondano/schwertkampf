class_name Targeting
extends RefCounted
## Bestimmt, wen die eigene Figur ansieht. Vier Arten, umschaltbar im Tab-Menü.

enum Mode {AUTO, FIXED, FREE, GROUP}

const RANGE := 18.0
const MANUAL_TIME := 3.0        ## so lange gilt eine Wahl von Hand in AUTO und GROUP
const SWITCH_PAUSE := 0.5       ## AUTO wechselt höchstens so oft (s)
const SWITCH_MARGIN := 1.5      ## und nur, wenn der andere deutlich besser passt

var current: Fighter = null
var _manual := 0.0
var _pause := 0.0
var _group_point := Vector3.INF


func reset() -> void:
	current = null
	_manual = 0.0
	_group_point = Vector3.INF


func update(f: Fighter, fighters: Array[Fighter], active: bool, dt: float) -> void:
	_manual -= dt
	_pause -= dt
	var foes := _foes(f, fighters)
	if not current in foes:
		current = null
		_manual = 0.0
	var mode: int = Settings.value("zielart")
	if _manual <= 0.0 or current == null:
		match mode:
			Mode.AUTO:
				_choose(f, foes, _wish_yaw(f), SWITCH_MARGIN)
			Mode.FIXED:
				if current == null:
					_choose(f, foes, f.yaw, 0.0)
			Mode.GROUP:
				_choose(f, foes, f.yaw, SWITCH_MARGIN)
	f.target = current
	f.focus = current if active else null
	f.look = Vector3.INF
	if active and mode == Mode.GROUP and _manual <= 0.0:
		f.look = _group(f, foes, dt)
	else:
		_group_point = Vector3.INF


func _foes(f: Fighter, fighters: Array[Fighter]) -> Array[Fighter]:
	return fighters.filter(func(o: Fighter) -> bool:
		return o.alive and o.team != f.team and o.pos.distance_to(f.pos) < RANGE)


## Winkel eines Gegners zur Richtung yaw, positiv = links
static func side(f: Fighter, o: Fighter, yaw: float) -> float:
	var d := o.pos - f.pos
	return angle_difference(yaw, atan2(-d.x, -d.z))


## Laufrichtung, beim Stehen und Rückwärtsgehen die Blickrichtung
func _wish_yaw(f: Fighter) -> float:
	if f.move.length() < 0.2 or f.move.y < 0.0:
		return f.yaw
	return f.yaw - atan2(f.move.x, f.move.y)


func _score(f: Fighter, o: Fighter, yaw: float) -> float:
	return f.pos.distance_to(o.pos) + absf(side(f, o, yaw)) * 1.6


func _choose(f: Fighter, foes: Array[Fighter], yaw: float, margin: float) -> void:
	if current and _pause > 0.0:
		return
	var best := current
	var best_score := _score(f, current, yaw) - margin if current else INF
	for o in foes:
		if o != current and _score(f, o, yaw) < best_score:
			best = o
			best_score = _score(f, o, yaw)
	if best != current:
		current = best
		_pause = SWITCH_PAUSE


## Mitte der Gegner vor der Figur, nahe zählen stärker
func _group(f: Fighter, foes: Array[Fighter], dt: float) -> Vector3:
	var sum := Vector3.ZERO
	var weight := 0.0
	for o in foes:
		var dist := f.pos.distance_to(o.pos)
		if dist < 8.0 and absf(side(f, o, f.yaw)) < 1.4:
			var w := 1.0 / (1.0 + dist * dist * 0.2)
			sum += o.pos * w
			weight += w
	if weight == 0.0:
		_group_point = Vector3.INF
		return _group_point         # niemand vorne: der nächste Gegner zählt
	var middle := sum / weight
	_group_point = _group_point.lerp(middle, 1.0 - exp(-2.0 * dt)) if _group_point.is_finite() else middle
	return _group_point


## Mausrad: zum nächsten Gegner rechts (1) oder links (-1)
func cycle(f: Fighter, fighters: Array[Fighter], way: int) -> void:
	var foes := _foes(f, fighters)
	if foes.is_empty():
		return
	foes.sort_custom(func(a: Fighter, b: Fighter) -> bool: return side(f, a, f.yaw) > side(f, b, f.yaw))
	var at := foes.find(current)
	if at < 0:
		_choose(f, foes, f.yaw, 0.0)
	else:
		current = foes[posmod(at + way, foes.size())]
	_manual = MANUAL_TIME


## Freiansicht: der Gegner, der der Bildmitte am nächsten ist
func in_view(f: Fighter, fighters: Array[Fighter], camera: Camera3D) -> Fighter:
	var best: Fighter = null
	var best_angle := 0.5
	for o in _foes(f, fighters):
		var angle := INF
		for k: int in [Fighter.HEAD, Fighter.CHEST, Fighter.PELVIS]:
			angle = minf(angle, (o.p[k] - camera.position).angle_to(-camera.basis.z))
		if angle < best_angle:
			best = o
			best_angle = angle
	return best


func pick(f: Fighter) -> void:
	current = f
	_manual = MANUAL_TIME
