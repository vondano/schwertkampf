class_name LabCatapult
extends LabControl
## Das Katapult auf dem Hügel: Maus zielt, Linksklick wirft, danach wird gespannt.

const WOOD := Color(0.3, 0.18, 0.09)
const DARK := Color(0.16, 0.1, 0.06)
const IRON := Color(0.2, 0.21, 0.23)
const RELOAD := 3.2             ## s
const STONE := 1.0              ## Radius des Steins (m)
const RANGE := [60.0, 210.0]
const STRAY := 0.018            ## Streuung im Verhältnis zur Entfernung
const ANGLE := 0.75             ## Abwurfwinkel (rad)

var yaw := 0.0
var far := 120.0                ## wohin gezielt wird, Entfernung waagerecht
var arm := 0.0                  ## 0 = gespannt, 1 = gerade geworfen
var _hinge := Node3D.new()
var _load: MeshInstance3D
var _mark: MeshInstance3D


## Wurf von a nach b: [Startgeschwindigkeit, Flugzeit]
static func arc(a: Vector3, b: Vector3, angle := ANGLE) -> Array:
	var flat := (b - a) * Vector3(1, 0, 1)
	var d := maxf(flat.length(), 1.0)
	var v := sqrt(9.8 * d * d / (2.0 * cos(angle) * cos(angle) * maxf(d * tan(angle) + a.y - b.y, 1.0)))
	return [flat / d * v * cos(angle) + Vector3.UP * v * sin(angle), d / (v * cos(angle))]


func build_model(wood: Color) -> void:
	for x: float in [-1.0, 1.0]:
		block(self, Vector3(0.35, 0.4, 5.0), Vector3(x * 1.1, 0.5, 0), wood)
		block(self, Vector3(0.3, 2.6, 0.35), Vector3(x * 1.1, 1.8, -0.6), wood)
		block(self, Vector3(0.22, 2.6, 0.22), Vector3(x * 1.1, 1.6, 0.5), wood, Vector3(-0.7, 0, 0))
		for z: float in [-1.8, 1.8]:
			var wheel := tube(self, 0.6, 0.2, Vector3(x * 1.45, 0.6, z), DARK)
			wheel.rotation = Vector3(0, 0, PI / 2)
	for z: float in [-2.2, 0.0, 2.2]:
		block(self, Vector3(2.4, 0.25, 0.3), Vector3(0, 0.55, z), DARK)
	block(self, Vector3(2.6, 0.35, 0.35), Vector3(0, 3.0, -0.75), DARK)
	add_child(_hinge)
	_hinge.position = Vector3(0, 1.5, -0.5)
	block(_hinge, Vector3(0.28, 0.28, 4.4), Vector3(0, 0, 2.0), wood)
	block(_hinge, Vector3(1.2, 0.25, 1.2), Vector3(0, 0, 4.0), IRON)
	var ball := SphereMesh.new()
	ball.radius = 0.7
	ball.height = 1.4
	ball.radial_segments = 9
	ball.rings = 5
	_load = Parts.node(_hinge, ball, lab.paint_of(Color(0.14, 0.135, 0.125)))
	_load.position = Vector3(0, 0.75, 4.0)
	show_arm(0.0)


func show_arm(share: float) -> void:
	arm = share
	_hinge.rotation.x = lerpf(0.16, -1.45, share)
	_load.visible = share < 0.15


func prepare() -> void:
	build_model(WOOD)
	var ring := TorusMesh.new()
	ring.inner_radius = 2.9
	ring.outer_radius = 4.0
	ring.rings = 32
	ring.ring_segments = 4
	_mark = Parts.node(lab, ring, lab.paint_of(Color(1, 0.35, 0.1), 1.0))
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark.hide()


func enter() -> void:
	lab.player.hide()
	lab.camera.far = 5000.0
	_mark.show()


func leave() -> void:
	_mark.hide()


func look(move: Vector2) -> void:
	yaw = clampf(yaw - move.x * 0.0016, -0.9, 0.9)
	far = clampf(far - move.y * 0.22, RANGE[0], RANGE[1])


func button(which: int, on: bool) -> void:
	if which != MOUSE_BUTTON_LEFT or not on:
		return
	if lab.mission.repairing(lab.koop.me()) > 0.0:
		lab.say("Dein Katapult wird gerade repariert.")
	elif arm <= 0.0 and lab.mission.over == 0:
		fire()


func target() -> Vector3:
	return (position + Basis(Vector3.UP, yaw) * Vector3(0, 0, -far)) * Vector3(1, 0, 1)


func fire() -> void:
	show_arm(1.0)
	var from := position + Vector3.UP * 5.5
	var wide := far * STRAY
	lab.hurl(from, arc(from, target() + Vector3(randfn(0.0, wide), 0, randfn(0.0, wide)))[0], STONE)
	lab._shake = maxf(lab._shake, 0.25)


func tick(dt: float) -> void:
	look(Vector2(axis(KEY_A, KEY_D) * 260.0, axis(KEY_W, KEY_S) * 260.0) * dt)
	if arm > 0.0 and lab.mission.repairing(lab.koop.me()) <= 0.0:
		show_arm(maxf(arm - dt / RELOAD, 0.0))
	rotation.y = yaw
	_mark.position = target() + Vector3.UP * 0.25
	var cam := lab.camera
	var turned := Basis(Vector3.UP, yaw)
	cam.position = position + turned * Vector3(5.0, 8.5, 12.0)
	# Etwas seitlich, damit der Wurfarm das Ziel nicht verdeckt. Ein Stück vor das Ziel schauen, dann bleibt das Katapult im Bild.
	cam.basis = Basis.looking_at(position + turned * Vector3(0, 0, -far * 0.7) - Vector3.UP * position.y - cam.position)
	cam.fov = lerpf(cam.fov, 62.0, 1.0 - exp(-8.0 * dt))


func info() -> String:
	return "Katapult: %s   Entfernung %d m\nMaus (oder WASD): zielen   Linksklick: werfen" % [
		"bereit" if arm <= 0.0 else "wird gespannt", roundi(far)]


func sight() -> String:
	return ""
