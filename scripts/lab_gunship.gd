class_name LabGunship
extends LabControl
## AC-130: kreist von selbst hoch über dem Schlachtfeld, man bedient nur die Geschütze.

const GUNS := [
	{"name": "25 mm", "rate": 18.0, "radius": 1.9, "power": 0.7, "speed": 420.0, "every": 2, "tone": 1.3},
	{"name": "40 mm", "rate": 2.6, "radius": 5.0, "power": 0.9, "speed": 330.0, "tone": 0.8},
	{"name": "105 mm", "rate": 0.4, "radius": 14.0, "power": 1.5, "speed": 260.0, "tone": 0.5}]
const HEIGHT := 190.0
const RADIUS := 210.0
const TURN := 0.075             ## rad/s

var gun := 1
var center := Vector3(0, 0, -40)
var _angle := 0.6
var _yaw := 0.0
var _pitch := -0.7
var _fire := false
var _wait := [0.0, 0.0, 0.0]
var _shots := 0
var _hot := true
var _zoom := 1
var _until := 0.0


func enter() -> void:
	lab.player.show()
	_fire = false
	_hot = true
	lab.thermal(true)
	_until = lab.now + (45.0 if lab.opt.defend else 1e9)
	center = Vector3(0, 0, -70) if lab.opt.layout == Lab.WIDE or lab.opt.defend else Vector3(0, 0, -20)
	_place()
	var to := center - position
	_yaw = 0.0
	_pitch = 0.0
	lab.camera.basis = Basis.looking_at(to)


func leave() -> void:
	_fire = false


func _place() -> void:
	position = center + Vector3(sin(_angle) * RADIUS, HEIGHT, cos(_angle) * RADIUS)


func look(move: Vector2) -> void:
	var fine := 0.0018 * lab.camera.fov / 45.0
	_yaw = clampf(_yaw - move.x * fine, -0.9, 0.9)
	_pitch = clampf(_pitch - move.y * fine, -0.7, 0.5)


func button(which: int, on: bool) -> void:
	match which:
		MOUSE_BUTTON_LEFT:
			_fire = on
		MOUSE_BUTTON_RIGHT:
			if on:
				_zoom = (_zoom + 1) % 3
		MOUSE_BUTTON_WHEEL_DOWN:
			if on:
				gun = posmod(gun + 1, 3)
		MOUSE_BUTTON_WHEEL_UP:
			if on:
				gun = posmod(gun - 1, 3)


func key(code: Key) -> bool:
	if code >= KEY_1 and code <= KEY_3:
		gun = code - KEY_1
	elif code == KEY_T:
		_hot = not _hot
		lab.thermal(_hot)
	elif code == KEY_E:
		lab.take(lab.player)
	else:
		return false
	return true


func tick(dt: float) -> void:
	_angle += TURN * dt
	# Mit WASD lässt sich der Kreis verschieben.
	var side := lab.camera.basis.x * Vector3(1, 0, 1)
	center += (side * axis(KEY_A, KEY_D) + side.cross(Vector3.UP) * axis(KEY_W, KEY_S)) * 45.0 * dt
	center = center.clamp(Vector3(-500, 0, -600), Vector3(500, 0, 400))
	_place()
	lab.hum("propeller", 0.6)
	var cam := lab.camera
	cam.position = position
	cam.basis = Basis.looking_at(center - position) * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	cam.fov = lerpf(cam.fov, [38.0, 20.0, 9.0][_zoom], 1.0 - exp(-10.0 * dt))
	for i in 3:
		_wait[i] -= dt
	while _fire and _wait[gun] <= 0.0:
		var g: Dictionary = GUNS[gun]
		_wait[gun] = maxf(_wait[gun], -0.03) + 1.0 / g.rate
		_shots += 1
		var way := (-cam.basis.z + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * (0.0045 if gun == 0 else 0.001)).normalized()
		var bang: bool = _shots % int(g.get("every", 1)) == 0
		lab.guns.tracer(position - cam.basis.y * 3.0 - cam.basis.z * 4.0, way, g.speed, g.radius if bang else 0.0, g.power)
		lab.sound("shot", position, 0.8, g.tone)
		lab._shake = maxf(lab._shake, [0.02, 0.08, 0.3][gun])
	if lab.now > _until:
		lab.say("Die AC-130 fliegt ab.")
		lab.take(lab.player)


func info() -> String:
	var names := []
	for i in 3:
		names.append(("[%s]" if i == gun else "%s") % GUNS[i].name)
	var ready := "bereit" if _wait[gun] <= 0.0 else "lädt"
	var rest := "   noch %d s" % ceili(_until - lab.now) if _until < 1e8 else ""
	return "AC-130   %s   %s%s\nLinksklick: feuern   1 bis 3 oder Mausrad: Geschütz   Rechtsklick: Zoom   T: Wärmebild\nWASD: Kreis verschieben   E: zurück" % ["  ".join(names), ready, rest]


func sight() -> String:
	return "rohr"
