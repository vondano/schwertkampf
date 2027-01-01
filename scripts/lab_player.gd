class_name LabPlayer
extends LabControl
## Die eigene Figur im Labor: laufen, springen, schießen, einsteigen.

const EYE := 1.62
const GRAVITY := 16.0
## Visiere zum Ausprobieren, T wechselt. Das Zielfernrohr zoomt mit dem Mausrad.
enum Sight {BARE, DOT, ACOG, SCOPE}
const SIGHTS := ["ohne", "Red Dot", "ACOG 4x", "Zielfernrohr"]
const SNIPER := 4
const RAILGUN := 12
const SCOPE_ZOOM := [2.0, 14.0]

var yaw := 0.0
var pitch := 0.0
var vel := Vector3.ZERO
var gun := 1
var first := false
var chute := false
var zoomed := false
var sights := {SNIPER: Sight.SCOPE, RAILGUN: Sight.SCOPE}   ## Waffe -> Visier
var powers := {RAILGUN: 3.0}                                ## Waffe -> Vergrößerung des Zielfernrohrs
var _fire := false
var _wait := 0.0
var _grounded := true
var _walk := 0.0
var _body := MultiMeshInstance3D.new()
var _look := ShaderMaterial.new()
var _held := Node3D.new()
var _dome: MeshInstance3D


func setup(where: Lab) -> void:
	super(where)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = LabMeshes.figure(false)
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_color(0, Color(0.03, 0.12, 0.42))
	mm.set_instance_custom_data(0, Color(0.5, 0, 0, 0))
	_look.shader = load("res://lab/menge.gdshader")
	_look.set_shader_parameter("armed", 1.0)
	_body.multimesh = mm
	_body.material_override = _look
	_body.custom_aabb = AABB(Vector3(-1, -0.2, -1), Vector3(2, 2.4, 2))
	add_child(_body)
	add_child(_held)
	var dome := SphereMesh.new()
	dome.radius = 2.6
	dome.height = 2.0
	dome.is_hemisphere = true
	dome.radial_segments = 14
	dome.rings = 4
	_dome = Parts.node(self, dome, lab.paint_of(Color(0.8, 0.35, 0.15)))
	_dome.position.y = 4.2
	_dome.hide()
	pick(gun)


func place(at: Vector3, facing: float) -> void:
	position = at
	yaw = facing
	pitch = -0.05
	vel = Vector3.ZERO
	chute = false
	show()


func enter() -> void:
	_fire = false
	zoomed = false
	show()


func leave() -> void:
	_fire = false
	zoomed = false
	_body.show()
	_held.show()


func pick(i: int) -> void:
	gun = posmod(i, LabGuns.GUNS.size())
	_wait = minf(_wait, 0.25)
	for n in _held.get_children():
		n.queue_free()
	for part: Array in LabGuns.GUNS[gun].form:
		block(_held, part[0], part[1], part[2], Vector3(part[3] if part.size() > 3 else 0.0, 0, 0), 0.5)
	_mount()


## Nur Schusswaffen bekommen ein Visier.
func can_fit() -> bool:
	return LabGuns.GUNS[gun].kind == "ray" or LabGuns.GUNS[gun].get("sort") in ["granate", "rakete"]


func fitted() -> Sight:
	return sights.get(gun, Sight.BARE) if can_fit() else Sight.BARE


## Das Visier als Bauteil auf der Waffe
func _mount() -> void:
	var dark := Color(0.06, 0.065, 0.07)
	match fitted():
		Sight.DOT:
			# Kleiner Rahmen, durch den man schaut
			for side: float in [-1.0, 1.0]:
				block(_held, Vector3(0.006, 0.062, 0.03), Vector3(side * 0.033, DOT_HIGH, -0.12), dark)
				block(_held, Vector3(0.072, 0.006, 0.03), Vector3(0, DOT_HIGH + side * 0.031, -0.12), dark)
			block(_held, Vector3(0.03, 0.03, 0.07), Vector3(0, DOT_HIGH - 0.045, -0.12), dark)
		Sight.ACOG:
			block(_held, Vector3(0.05, 0.055, 0.15), Vector3(0, 0.11, -0.12), dark)
			block(_held, Vector3(0.012, 0.01, 0.1), Vector3(0, 0.142, -0.12), Color(0.8, 0.1, 0.05))
		Sight.SCOPE:
			if gun != SNIPER:
				tube(_held, 0.028, 0.3, Vector3(0, 0.11, -0.15), dark)


const DOT_HIGH := 0.118         ## Mitte des Red Dot über der Hand


func look(move: Vector2) -> void:
	var fine := 0.0025 / _zoom()
	yaw -= move.x * fine
	pitch = clampf(pitch - move.y * fine, -1.45, 1.4)


func _zoom() -> float:
	if not zoomed:
		return 1.0
	match fitted():
		Sight.DOT: return 1.4
		Sight.ACOG: return 4.0
		Sight.SCOPE: return powers.get(gun, 6.0)
	return 1.7


func button(which: int, on: bool) -> void:
	match which:
		MOUSE_BUTTON_LEFT:
			_fire = on
			if on and _wait <= 0.0:
				_shoot()
		MOUSE_BUTTON_RIGHT:
			zoomed = on
		MOUSE_BUTTON_WHEEL_DOWN:
			if on and zoomed and fitted() == Sight.SCOPE:
				_turn_scope(0.8)
			elif on:
				pick(gun + 1)
		MOUSE_BUTTON_WHEEL_UP:
			if on and zoomed and fitted() == Sight.SCOPE:
				_turn_scope(1.25)
			elif on:
				pick(gun - 1)


func _turn_scope(factor: float) -> void:
	powers[gun] = clampf(powers.get(gun, 6.0) * factor, SCOPE_ZOOM[0], SCOPE_ZOOM[1])


func key(code: Key) -> bool:
	if code >= KEY_1 and code <= KEY_9:
		pick(code - KEY_1)
	elif code == KEY_0:
		pick(9)
	elif code == KEY_V:
		first = not first
	elif code == KEY_T:
		if can_fit():
			sights[gun] = (fitted() + 1) % SIGHTS.size()
			pick(gun)
			lab.say("Visier: " + SIGHTS[fitted()], 1.5)
		else:
			lab.say("Auf diese Waffe passt kein Visier.", 1.5)
	elif code == KEY_E:
		var best: LabCraft = null
		for c in lab.crafts:
			if c.position.distance_to(position) < 7.0 and (best == null or c.position.distance_to(position) < best.position.distance_to(position)):
				best = c
		if best:
			lab.take(best)
		else:
			lab.say("Hier steht nichts zum Einsteigen. Die Fluggeräte stehen hinten rechts an der Landebahn.")
	else:
		return false
	return true


## Druckwelle: wirft einen um, verletzt aber nicht
func blown(at: Vector3, radius: float, power: float) -> void:
	var away := position + Vector3.UP - at
	if lab.who == self and away.length() < radius:
		vel += away.normalized() * lerpf(9.0, 2.0, away.length() / radius) * power + Vector3.UP * 2.0
		_grounded = false


func tick(dt: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var want := turn * Vector3(axis(KEY_A, KEY_D), 0, axis(KEY_W, KEY_S)).limit_length()
	want *= 9.0 if lab._key(KEY_SHIFT) > 0.0 else 5.2
	var grip := 1.0 - exp(-(12.0 if _grounded else 1.5) * dt)
	vel.x = lerpf(vel.x, want.x, grip)
	vel.z = lerpf(vel.z, want.z, grip)
	if _grounded and lab._key(KEY_SPACE) > 0.0:
		vel.y = 6.2
		_grounded = false
	vel.y -= GRAVITY * dt
	if chute:
		vel.y = maxf(vel.y, -5.0)
	step(dt)
	var speed := Vector2(vel.x, vel.z).length()
	_walk += speed * dt / 3.2
	_look.set_shader_parameter("now", lab.now)
	_look.set_shader_parameter("walk", _walk)
	_look.set_shader_parameter("moving", clampf(speed / 4.0, 0.0, 1.0) if _grounded else 0.4)
	_body.basis = turn
	_dome.visible = chute
	_camera(dt)
	_wait -= dt
	if _fire and _wait <= 0.0 and LabGuns.GUNS[gun].get("auto", false):
		_shoot()


## Bewegung mit Boden und Mauern
func step(dt: float) -> void:
	var parts := ceili(vel.length() * dt / 0.25)
	for n in maxi(parts, 1):
		position += vel * dt / maxi(parts, 1)
		position.x = clampf(position.x, -1250, 1250)
		position.z = clampf(position.z, -1250, 1250)
		var ground := 0.0
		for b in lab.baus:
			for hit: Array in b.query(position + Vector3.UP * 0.3, 0.4):
				var i: int = hit[1]
				if b.plan.gate.has(i):
					continue
				var top: float = b.at.y + b.plan.pos[i].y + absf(b.plan.turn[i].y.y) * b.plan.half[i].y
				var spot := b.at + b.plan.closest(i, position - b.at)
				if top < position.y + 0.42 and Vector2(spot.x - position.x, spot.z - position.z).length() < 0.2:
					ground = maxf(ground, top)
			for high: float in [0.75, 1.2, 1.65]:
				var at := position + Vector3.UP * high
				for hit: Array in b.query(at, 0.32):
					if b.plan.gate.has(hit[1]):
						continue        # durchs eigene Tor geht man einfach hindurch
					var out := at - b.at - b.plan.closest(hit[1], at - b.at)
					var gap := 0.32 - out.length()
					out.y = 0.0
					if gap > 0.0 and out.length() > 0.001:
						position += out.normalized() * gap
						at = position + Vector3.UP * high
						vel -= out.normalized() * minf(vel.dot(out.normalized()), 0.0)
		if position.y <= ground + 0.02 or (_grounded and position.y < ground + 0.3 and vel.y <= 0.0):
			position.y = ground
			vel.y = maxf(vel.y, 0.0)
			_grounded = true
			chute = false
		else:
			_grounded = false


func _camera(dt: float) -> void:
	var cam := lab.camera
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	cam.basis = turn
	cam.fov = lerpf(cam.fov, 65.0 / _zoom(), 1.0 - exp(-14.0 * dt))
	var glass := fitted() if zoomed else Sight.BARE
	var close := first or glass != Sight.BARE
	_body.visible = not close
	if close:
		cam.position = position + Vector3.UP * EYE
		_held.position = turn * Vector3(0.17, -0.16, -0.34) + Vector3.UP * EYE
		if glass == Sight.DOT:
			_held.position = turn * Vector3(0, -DOT_HIGH, -0.34) + Vector3.UP * EYE
		_held.visible = glass < Sight.ACOG
	else:
		var side := Basis(Vector3.UP, yaw)
		var pivot := position + Vector3.UP * 1.62 + side.x * 0.55
		var far := 1.7 if zoomed else 2.7
		for b in lab.baus:
			far = b.ray(pivot, turn.z, far + 0.2, true) - 0.2
		cam.position = pivot + turn.z * maxf(far, 0.2)
		cam.position.y = maxf(cam.position.y, 0.15)
		_held.position = side * Vector3(0.27, 1.22, -0.3)
		_held.show()
	_held.basis = turn


func aim() -> Vector3:
	var cam := lab.camera
	var way := -cam.basis.z
	var skip := maxf((position + Vector3.UP * EYE - cam.position).dot(way), 0.0)
	var from := cam.position + way * skip
	return from + way * maxf(lab.trace(from, way, 700.0).far, 2.0)


func _shoot() -> void:
	var spec: Dictionary = LabGuns.GUNS[gun]
	_wait = 1.0 / spec.rate
	var from := position + _held.position - _held.basis.z * 0.5 + Vector3.UP * 0.03
	var way := (aim() - from).normalized()
	if spec.get("drop", 0.0) > 0.0:
		# Den Fall ausgleichen, damit der Schuss ungefähr ins Fadenkreuz geht
		var time := minf(from.distance_to(aim()) / spec.speed, 1.2)
		way = (way * spec.speed + Vector3.UP * spec.drop * 0.5 * time).normalized()
	lab.guns.fire(spec, from, way)
	var kick := clampf(spec.get("force", 6.0) * 0.0012, 0.002, 0.02) / _zoom()
	pitch = minf(pitch + kick, 1.4)
	yaw += randf_range(-0.5, 0.5) * kick
	lab._shake = maxf(lab._shake, 0.05)


func info() -> String:
	return "Zu Fuß: %s   (1 bis 0 oder Mausrad, %d von %d)\nLinksklick: schießen   Rechtsklick: zielen%s   V: Ich-Sicht   E: einsteigen\nWASD: laufen, Umschalt: rennen, Leertaste: springen   F: freie Kamera mit Katapult und Co.\nM: Cruise Missile   N: AC-130" % [
		LabGuns.GUNS[gun].name, gun + 1, LabGuns.GUNS.size(),
		("   T: Visier (%s)" % SIGHTS[fitted()] + ("   Mausrad beim Zielen: Zoom" if fitted() == Sight.SCOPE else "")) if can_fit() else ""]


func sight() -> String:
	if zoomed and fitted() != Sight.BARE:
		return ["", "reddot", "acog", "fernrohr"][fitted()]
	return LabGuns.GUNS[gun].get("sight", "kreuz")
