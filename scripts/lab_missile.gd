class_name LabMissile
extends LabControl
## Gelenkte Rakete aus der eigenen Sicht. Nach dem Einschlag schaut man kurz zu.

const SLOW := 75.0
const FAST := 190.0

var way := Vector3.DOWN
var _speed := SLOW
var _boost := false
var _done := 0.0
var _flying := false
var _model: Node3D


func enter() -> void:
	var goal := lab.player.position + Vector3(0, 0, -45)
	position = goal + Vector3(0, 330, 260)
	way = (goal - position).normalized()
	_speed = SLOW
	_boost = false
	_flying = true
	_done = 0.0
	lab.camera.fov = 70.0
	lab.sound("fauch", position, 1.0, 0.6)


func leave() -> void:
	_flying = false
	_boost = false


func look(move: Vector2) -> void:
	if _flying:
		var cam := lab.camera.basis
		way = (way + (cam.x * move.x - cam.y * move.y) * 0.0011).normalized()
		way.y = minf(way.y, -0.05)
		way = way.normalized()


func button(which: int, on: bool) -> void:
	if which == MOUSE_BUTTON_LEFT:
		_boost = _boost or on


func key(code: Key) -> bool:
	if code == KEY_E:
		lab.take(lab.player)
		return true
	return false


func tick(dt: float) -> void:
	var cam := lab.camera
	if not _flying:
		_done -= dt
		cam.position += Vector3(0, 6, 9) * dt
		if _done <= 0.0:
			lab.take(lab.player)
		return
	_speed = lerpf(_speed, FAST if _boost else SLOW, 1.0 - exp(-3.0 * dt))
	look(Vector2(axis(KEY_A, KEY_D), axis(KEY_W, KEY_S)) * 420.0 * dt)
	var step := _speed * dt
	var hit := lab.trace(position, way, step)
	position += way * hit.far
	lab.hum("duese", 1.4 if _boost else 1.0)
	cam.position = position
	cam.basis = Basis.looking_at(way)
	cam.fov = lerpf(cam.fov, 86.0 if _boost else 62.0, 1.0 - exp(-4.0 * dt))
	lab._shake = maxf(lab._shake, 0.12 if _boost else 0.03)
	if hit.what != "" or position.y <= 0.1:
		_flying = false
		_done = 2.2
		lab.hum("")
		lab.explode(position, 17.0, 1.7)
		cam.fov = 65.0
		var back := way * Vector3(1, 0, 1)
		back = back.normalized() if back.length() > 0.1 else Vector3.FORWARD
		cam.position = position - back * 42.0 + Vector3.UP * 26.0
		cam.basis = Basis.looking_at(position - cam.position)


func info() -> String:
	return "Cruise Missile   Höhe %d m\nMaus oder WASD: lenken   Linksklick: Schub   E: abbrechen" % roundi(position.y)


func sight() -> String:
	return "rohr" if _flying else ""
