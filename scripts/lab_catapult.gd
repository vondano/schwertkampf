class_name LabCatapult
extends LabControl
## Die Belagerungswaffen auf dem Hügel. Maus zielt, Linksklick schießt, danach wird geladen.
## Auch die Geschütze der Gegner nehmen diese Modelle.

const WOOD := Color(0.3, 0.18, 0.09)
const DARK := Color(0.16, 0.1, 0.06)
const IRON := Color(0.2, 0.21, 0.23)
enum {CATAPULT, TREBUCHET, MORTAR, HOWITZER}
## **Stellschrauben:** stone = Radius des Steins oder blast = Größe der Explosion, range = Reichweite (m),
## reload in s, stray = Streuung im Verhältnis zur Entfernung, angle = Abschusswinkel (rad), from = Höhe der Mündung
const KINDS := [
	{"name": "Katapult", "stone": 1.0, "range": [60.0, 210.0], "reload": 3.2, "stray": 0.018, "angle": 0.75, "from": 5.5},
	{"name": "Trebuchet", "stone": 1.6, "range": [75.0, 235.0], "reload": 6.5, "stray": 0.012, "angle": 0.85, "from": 9.5},
	{"name": "Mörser", "blast": 6.5, "power": 1.1, "range": [50.0, 235.0], "reload": 4.0, "stray": 0.016, "angle": 1.2, "from": 2.2},
	{"name": "Haubitze", "blast": 9.5, "power": 1.4, "range": [60.0, 260.0], "reload": 5.5, "stray": 0.006, "angle": 0.5, "from": 2.6}]
## Zielhilfen, von gar keiner bis sehr bequem
enum Help {NONE, MARK, ABOVE}
const HELPS := ["keine, nur Fadenkreuz", "Punkt zeigt das Ziel", "von oben auswählen"]
const TURN := 0.9               ## so weit zur Seite (rad)
const STOP := 26.0              ## so weit vor dem Einschlag bleibt die Flugkamera stehen (m)
const WATCH := 2.6              ## und schaut so lange zu (s)

var kind := CATAPULT
var help := Help.MARK
var follow := false             ## Flugkamera
var yaw := 0.0
var far := 120.0                ## wohin gezielt wird, Entfernung waagerecht
var arm := 0.0                  ## 0 = geladen, 1 = gerade geschossen
var _hinge := Node3D.new()
var _load: MeshInstance3D
var _mark: MeshInstance3D
var _model := Node3D.new()
var _ride := {}                 ## Flugkamera: Bahn des letzten Schusses


## Wurf von a nach b: [Startgeschwindigkeit, Flugzeit]
static func arc(a: Vector3, b: Vector3, angle: float) -> Array:
	var flat := (b - a) * Vector3(1, 0, 1)
	var d := maxf(flat.length(), 1.0)
	var v := sqrt(9.8 * d * d / (2.0 * cos(angle) * cos(angle) * maxf(d * tan(angle) + a.y - b.y, 1.0)))
	return [flat / d * v * cos(angle) + Vector3.UP * v * sin(angle), d / (v * cos(angle))]


static func muzzle(which: int) -> Vector3:
	return Vector3.UP * float(KINDS[which].from)


func build_model(wood: Color) -> void:
	if _model.get_parent() == null:
		add_child(_model)
	for n in _model.get_children():
		n.queue_free()
	_hinge = Node3D.new()
	_model.add_child(_hinge)
	_load = null
	match kind:
		CATAPULT: _build_thrower(wood, 1.0, 4.4, 0.7)
		TREBUCHET: _build_thrower(wood, 1.7, 5.6, 0.95)
		MORTAR:
			block(_model, Vector3(2.4, 0.3, 2.8), Vector3(0, 0.15, 0), wood)
			for x: float in [-0.85, 0.85]:
				block(_model, Vector3(0.25, 1.2, 1.2), Vector3(x, 0.8, 0), wood)
			_hinge.position = Vector3(0, 0.9, 0)
			tube(_hinge, 0.62, 1.9, Vector3(0, 0.5, -0.2), IRON).rotation.x = -0.35
			tube(_hinge, 0.7, 0.25, Vector3(0, 1.35, -0.5), IRON).rotation.x = -0.35
		HOWITZER:
			for x: float in [-1.0, 1.0]:
				tube(_model, 0.85, 0.22, Vector3(x * 1.05, 0.85, 0), DARK).rotation = Vector3(0, 0, PI / 2)
				block(_model, Vector3(0.2, 0.25, 3.6), Vector3(x * 0.55, 0.5, 1.9), wood, Vector3(0.12, x * 0.18, 0))
			block(_model, Vector3(1.9, 0.3, 0.5), Vector3(0, 0.85, 0), DARK)
			block(_model, Vector3(2.0, 1.1, 0.08), Vector3(0, 1.5, -0.35), wood)
			_hinge.position = Vector3(0, 1.3, 0)
			_hinge.rotation.x = 0.4
			tube(_hinge, 0.2, 4.2, Vector3(0, 0, -1.7), IRON, 0.15)
			tube(_hinge, 0.3, 1.5, Vector3(0, 0, 0.1), IRON)
	show_arm(arm)


func _build_thrower(wood: Color, size: float, long: float, ball_size: float) -> void:
	for x: float in [-1.0, 1.0]:
		block(_model, Vector3(0.35, 0.4, 5.0 * size), Vector3(x * 1.1 * size, 0.5, 0), wood)
		block(_model, Vector3(0.3, 2.6 * size, 0.35), Vector3(x * 1.1 * size, 0.5 + 1.3 * size, -0.6 * size), wood)
		block(_model, Vector3(0.22, 2.6 * size, 0.22), Vector3(x * 1.1 * size, 0.3 + 1.3 * size, 0.5 * size), wood, Vector3(-0.7, 0, 0))
		for z: float in [-1.8, 1.8]:
			var wheel := tube(_model, 0.6, 0.2, Vector3(x * 1.45 * size, 0.6, z * size), DARK)
			wheel.rotation = Vector3(0, 0, PI / 2)
	for z: float in [-2.2, 0.0, 2.2]:
		block(_model, Vector3(2.4 * size, 0.25, 0.3), Vector3(0, 0.55, z * size), DARK)
	var high := 1.5
	if kind == TREBUCHET:
		# Der Arm liegt oben auf und wird vom Gewicht vorne heruntergezogen.
		high = 0.5 + 2.6 * size
		block(_hinge, Vector3(1.5, 1.4, 1.3), Vector3(0, -0.9, -1.5), IRON)
		block(_hinge, Vector3(0.25, 0.25, 1.9), Vector3(0, 0, -0.9), wood)
	else:
		block(_model, Vector3(2.6, 0.35, 0.35), Vector3(0, 3.0, -0.75), DARK)
	_hinge.position = Vector3(0, high, -0.5 * size)
	block(_hinge, Vector3(0.28, 0.28, long), Vector3(0, 0, long * 0.5 - 0.2), wood)
	block(_hinge, Vector3(1.2, 0.25, 1.2), Vector3(0, 0, long - 0.4), IRON)
	var ball := SphereMesh.new()
	ball.radius = ball_size
	ball.height = ball_size * 2.0
	ball.radial_segments = 9
	ball.rings = 5
	_load = Parts.node(_hinge, ball, lab.paint_of(Color(0.14, 0.135, 0.125)))
	_load.position = Vector3(0, ball_size + 0.05, long - 0.4)


func show_arm(share: float) -> void:
	arm = share
	match kind:
		CATAPULT: _hinge.rotation.x = lerpf(0.16, -1.45, share)
		TREBUCHET: _hinge.rotation.x = lerpf(0.72, -1.3, share)
		MORTAR: _hinge.position.y = 0.9 - 0.3 * maxf(share - 0.8, 0.0) * 5.0
		HOWITZER: _hinge.position.z = 0.9 * maxf(share - 0.75, 0.0) * 4.0
	if _load:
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
	_ride = {}


func leave() -> void:
	_mark.hide()


func look(move: Vector2) -> void:
	if _ride:
		return
	var reach: Array = KINDS[kind].range
	if help == Help.ABOVE:
		# Der Punkt wandert über die Karte, Richtung und Entfernung ergeben sich daraus.
		var to := Basis(Vector3.UP, yaw) * Vector3(0, 0, -far) + Vector3(move.x, 0, move.y) * 0.2
		yaw = clampf(atan2(-to.x, -to.z), -TURN, TURN)
		far = clampf(Vector2(to.x, to.z).length(), reach[0], reach[1])
		return
	yaw = clampf(yaw - move.x * 0.0016, -TURN, TURN)
	far = clampf(far - move.y * 0.22, reach[0], reach[1])


func button(which: int, on: bool) -> void:
	if not on:
		return
	if which == MOUSE_BUTTON_WHEEL_DOWN or which == MOUSE_BUTTON_WHEEL_UP:
		choose(posmod(kind + (1 if which == MOUSE_BUTTON_WHEEL_DOWN else -1), KINDS.size()))
	elif which == MOUSE_BUTTON_LEFT:
		if _ride:
			_ride = {}          # zurück an die Waffe
		elif arm <= 0.0 and lab.mission.over == 0:
			fire()


func key(code: Key) -> bool:
	match code:
		KEY_1, KEY_2, KEY_3, KEY_4:
			choose(code - KEY_1)
		KEY_Q:
			help = ((help + 1) % HELPS.size()) as Help
			lab.say("Zielhilfe: " + HELPS[help], 2.0)
		KEY_C:
			follow = not follow
			_ride = {}
			lab.say("Flugkamera " + ("an" if follow else "aus"), 2.0)
		_:
			return false
	return true


func choose(which: int) -> void:
	if which == kind:
		return
	kind = which
	# Die neue Waffe muss erst geladen werden, sonst könnte man durch Wechseln schneller schießen.
	arm = maxf(arm, 0.35)
	build_model(WOOD)
	look(Vector2.ZERO)


func target() -> Vector3:
	return lab.on_ground(position + Basis(Vector3.UP, yaw) * Vector3(0, 0, -far))


func fire() -> void:
	var k: Dictionary = KINDS[kind]
	show_arm(1.0)
	var from := position + muzzle(kind)
	var wide: float = far * k.stray
	var goal := lab.on_ground(target() + Vector3(randfn(0.0, wide), 0, randfn(0.0, wide)))
	var vel: Vector3 = arc(from, goal, k.angle)[0]
	if k.has("stone"):
		lab.hurl(from, vel, k.stone)
	else:
		lab.guns.launch({"sort": "moerser", "drop": 9.8, "radius": k.blast, "power": k.power}, from, vel)
		lab.sound("boom", from, 0.7, 1.3)
		for i in 7:
			lab.puff(from, vel.normalized() * randf_range(2, 9), randf_range(0.8, 1.6), 1.6, Color(0.7, 0.7, 0.68, 0.6), 0.4)
	lab._shake = maxf(lab._shake, 0.25)
	if follow:
		_ride = _foresee(from, vel)


## Rechnet den Flug bis zum Einschlag voraus.
func _foresee(from: Vector3, vel: Vector3) -> Dictionary:
	var t := 0.0
	var at := from
	while t < 30.0:
		var next := _flight(from, vel, t + 0.06)
		var way := next - at
		var hit := lab.trace(at, way.normalized(), way.length())
		if hit.what in ["boden", "wand"]:
			at += way.normalized() * float(hit.far)
			break
		t += 0.06
		at = next
	return {"from": from, "vel": vel, "time": 0.0, "until": t, "goal": at}


func _flight(from: Vector3, vel: Vector3, t: float) -> Vector3:
	return from + vel * t + Vector3.DOWN * 4.9 * t * t


func tick(dt: float) -> void:
	look(Vector2(axis(KEY_A, KEY_D) * 260.0, axis(KEY_W, KEY_S) * 260.0) * dt)
	if arm > 0.0:
		show_arm(maxf(arm - dt / float(KINDS[kind].reload), 0.0))
	rotation.y = yaw
	_mark.visible = help != Help.NONE and _ride.is_empty()
	_mark.position = target() + Vector3.UP * 0.35
	var cam := lab.camera
	var fov := 62.0
	if _ride:
		_fly_along(dt)
	elif help == Help.ABOVE:
		cam.position = Vector3(position.x * 0.3, 185.0, -92.0)
		cam.basis = Basis.looking_at(Vector3(cam.position.x, 0, -128.0) - cam.position)
	else:
		var turned := Basis(Vector3.UP, yaw)
		cam.position = position + turned * (Vector3(5.0, 8.5, 12.0) if kind != TREBUCHET else Vector3(7.5, 11.0, 17.0))
		# Etwas seitlich, damit der Wurfarm das Ziel nicht verdeckt.
		var ahead := position + turned * Vector3(0, 0, -far * 0.7)
		if help == Help.NONE:
			ahead = position + turned * Vector3(0, 0, -95.0)      # verrät die Entfernung nicht
		ahead.y = 2.0
		cam.basis = Basis.looking_at(ahead - cam.position)
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-8.0 * dt))


## Die Kamera fliegt hinter dem Geschoss her und bleibt vor dem Einschlag stehen.
func _fly_along(dt: float) -> void:
	_ride.time += dt
	if _ride.time > _ride.until + WATCH:
		_ride = {}
		return
	var cam := lab.camera
	var t: float = minf(_ride.time, _ride.until)
	var at := _flight(_ride.from, _ride.vel, t)
	if not _ride.has("stand"):
		var vel: Vector3 = _ride.vel + Vector3.DOWN * 9.8 * t
		var spot := at - vel.normalized() * 9.0 + Vector3.UP * 3.5
		if at.distance_to(_ride.goal) < STOP or t >= _ride.until:
			spot.y = maxf(spot.y, _ride.goal.y + 9.0)
			_ride.stand = spot
		cam.position = spot
	cam.position = cam.position.lerp(_ride.get("stand", cam.position), 1.0 - exp(-8.0 * dt))
	cam.position.y = maxf(cam.position.y, lab.ground(cam.position) + 2.0)
	var see := at.lerp(_ride.goal, 1.0 if _ride.has("stand") else 0.25) - cam.position
	if see.length() > 0.5 and absf(see.normalized().y) < 0.995:
		cam.basis = cam.basis.slerp(Basis.looking_at(see), 1.0 - exp(-10.0 * dt)).orthonormalized()


func info() -> String:
	var reach: Array = KINDS[kind].range
	var aim := "Entfernung %d m" % roundi(far)
	if help == Help.NONE:
		# Zum Einschießen: Wert merken, nachstellen
		aim = "Kraft %d %%   Richtung %.1f° %s" % [roundi(100.0 * (far - reach[0]) / (reach[1] - reach[0])), absf(rad_to_deg(yaw)), "links" if yaw > 0.0 else "rechts"]
	return "%s: %s   %s\n1 bis 4 oder Mausrad: Katapult, Trebuchet, Mörser, Haubitze\nMaus (oder WASD): zielen   Linksklick: schießen\nQ: Zielhilfe (%s)   C: Flugkamera (%s)" % [
		KINDS[kind].name, "bereit" if arm <= 0.0 else "wird geladen", aim, HELPS[help], "an" if follow else "aus"]


func sight() -> String:
	return "kreuz" if help == Help.NONE and _ride.is_empty() else ""
