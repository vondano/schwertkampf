class_name LabCraft
extends LabControl
## Fluggeräte. Zwei Flugmodelle mit verschiedenen Werten:
## Drehflügler (Helikopter, Drohne) und Starrflügler (Düsenjäger, Doppeldecker, Drachenflieger).
## Vereinfacht wie in Battlefield: geflogen wird dorthin, wo die Nase hinzeigt.

## home = Parkplatz, gear = Höhe über Boden, turn = Drehraten (Nicken, Rollen, Gieren) in rad/s,
## level = wie schnell es sich von selbst gerade stellt. Vieles davon lässt sich im Spiel verstellen, siehe LabTune.
## speed = [langsamste, Reise, höchste], stall = darunter sackt er ab, seat = Platz des Schützen
const SPECS := {
	"heli": {"name": "Helikopter", "rotor": true, "home": Vector3(20, 0, 36), "gear": 1.5, "turn": Vector3(1.3, 1.6, 1.3), "lift": 9.0, "drag": 0.13, "level": 0.35,
		"start": Vector3(0, 40, 110), "cam": Vector3(0, 3.6, 13.0), "seat": Vector3(0, -0.9, -3.4), "tone": "rotor",
		"pilot": [{"name": "Raketen", "type": "rakete", "rate": 5.0, "radius": 4.5, "power": 0.9, "speed": 85.0}],
		"gunner": [{"name": "Bordkanone", "type": "spur", "rate": 8.0, "radius": 2.3, "power": 0.8, "speed": 280.0}]},
	"jet": {"name": "Düsenjäger", "home": Vector3(40, 0, 60), "gear": 1.6, "turn": Vector3(1.25, 2.6, 0.45), "speed": [50.0, 95.0, 170.0], "accel": 0.5, "stall": 0.0, "grip": 3.0,
		"start": Vector3(0, 190, 800), "cam": Vector3(0, 3.4, 15.0), "seat": Vector3(0, -1.2, 0), "tone": "duese", "alt": 210.0, "run": 750.0,
		"pilot": [{"name": "Bordkanone", "type": "spur", "rate": 28.0, "radius": 2.5, "power": 0.9, "speed": 480.0, "every": 2, "brrt": true},
			{"name": "Raketen", "type": "rakete", "rate": 1.6, "radius": 8.0, "power": 1.1, "speed": 170.0}],
		"gunner": [{"name": "Bomben", "type": "bombe", "rate": 1.6, "radius": 13.0, "power": 1.4}]},
	"doppel": {"name": "Doppeldecker", "home": Vector3(62, 0, 48), "gear": 1.3, "turn": Vector3(1.3, 1.8, 0.7), "speed": [16.0, 28.0, 44.0], "accel": 0.45, "stall": 13.0, "grip": 3.5, "level": 0.7,
		"start": Vector3(0, 60, 260), "cam": Vector3(0, 2.6, 9.5), "seat": Vector3(0, 0.9, 1.4), "tone": "propeller", "alt": 70.0, "run": 210.0,
		"pilot": [{"name": "Zwillings-MG", "type": "mg", "rate": 15.0}],
		"gunner": [{"name": "Bomben", "type": "bombe", "rate": 1.5, "radius": 7.0, "power": 1.0}, {"name": "Heck-MG", "type": "mg", "rate": 13.0}]},
	"drache": {"name": "Drachenflieger", "home": Vector3(76, 0, 48), "gear": 1.2, "turn": Vector3(1.1, 1.3, 0.6), "speed": [9.0, 15.0, 30.0], "accel": 0.0, "stall": 9.0, "grip": 3.5, "level": 0.7,
		"start": Vector3(0, 95, 230), "cam": Vector3(0, 1.8, 7.0), "seat": Vector3(0, -0.8, 0), "tone": "wind", "alt": 80.0, "run": 170.0,
		"pilot": [{"name": "Handgranaten", "type": "bombe", "rate": 1.4, "radius": 4.0, "power": 0.8}],
		"gunner": [{"name": "Handgranaten", "type": "bombe", "rate": 1.8, "radius": 4.0, "power": 0.8}]},
	"drohne": {"name": "Drohne", "rotor": true, "easy": true, "home": Vector3(12, 0, 30), "gear": 0.35, "turn": Vector3(1.5, 1.5, 1.8), "lift": 12.0, "drag": 0.35,
		"start": Vector3(0, 25, 50), "cam": Vector3(0, 0.9, 3.2), "seat": Vector3(0, -0.3, -0.4), "tone": "surren",
		"pilot": [{"name": "MG", "type": "mg", "rate": 11.0}, {"name": "Granaten", "type": "bombe", "rate": 1.5, "radius": 4.0, "power": 0.8}],
		"gunner": [{"name": "MG", "type": "mg", "rate": 11.0}, {"name": "Granaten", "type": "bombe", "rate": 1.5, "radius": 4.0, "power": 0.8}]}}
const LIMIT := 1300.0           ## weiter draußen dreht das Fluggerät von selbst um
const CEILING := 800.0
const THERMALS := [Vector3(-70, 0, -40), Vector3(60, 0, -60), Vector3(0, 0, 130), Vector3(-160, 0, 90)]

var kind := "heli"
var spec := {}
var vel := Vector3.ZERO
var speed := 0.0
var gunner := false
var cockpit := false
var grounded := true
var hot := false                ## Wärmebild an
var weapon := 0
var _stick := Vector2.ZERO
var _rates := Vector3.ZERO      ## Drehraten, hinken bei eingestellter Trägheit hinterher
var _spin: Array[Node3D] = []
var _trigger := [false, false]
var _wait := [0.0, 0.0]
var _shots := 0
var _burst := 0
var _cam := Basis.IDENTITY
var _gy := 0.0
var _gp := -0.5
var _zoom := false
var _outbound := false
var _auto_yaw := 0.0
var _returning := false
var _left_wing := false
var _air := 0.0
var _mark: MeshInstance3D
var driver := 0                 ## fliegt gerade ein Mitspieler, dann seine ID. Man selbst ist Schütze.
var _pos := Vector3.ZERO        ## wo es bei ihm ist
var _turn := Basis.IDENTITY


func setup(where: Lab) -> void:
	super(where)
	spec = SPECS[kind]
	call("_build_" + kind)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.92
	ring.outer_radius = 1.0
	ring.rings = 32
	ring.ring_segments = 4
	_mark = Parts.node(lab, ring, lab.paint_of(Color(1, 0.35, 0.1), 1.0))
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark.hide()
	park()


# --- Modelle, bewusst einfach ---

func _build_heli() -> void:
	var c := Color(0.22, 0.27, 0.17)
	block(self, Vector3(1.7, 1.7, 4.2), Vector3(0, 0, -0.6), c)
	block(self, Vector3(1.3, 1.0, 1.6), Vector3(0, -0.2, -3.2), Color(0.1, 0.14, 0.18))
	block(self, Vector3(0.4, 0.5, 4.6), Vector3(0, 0.45, 3.6), c)
	block(self, Vector3(0.12, 1.6, 0.8), Vector3(0, 1.1, 5.8), c)
	for side: float in [-1.0, 1.0]:
		block(self, Vector3(1.2, 0.12, 0.7), Vector3(side * 1.3, -0.1, -0.4), c)
		tube(self, 0.26, 1.3, Vector3(side * 1.7, -0.35, -0.5), Color(0.14, 0.15, 0.14))
		block(self, Vector3(0.1, 0.1, 3.4), Vector3(side * 0.95, -1.42, -0.7), Color(0.12, 0.12, 0.12))
		block(self, Vector3(0.08, 0.7, 0.08), Vector3(side * 0.9, -1.1, -0.7), Color(0.12, 0.12, 0.12))
	var rotor := Node3D.new()
	rotor.position = Vector3(0, 1.25, -0.5)
	add_child(rotor)
	for a in 2:
		block(rotor, Vector3(10.5, 0.05, 0.34), Vector3.ZERO, Color(0.09, 0.09, 0.09), Vector3(0, a * PI / 2, 0))
	block(self, Vector3(0.2, 0.5, 0.2), Vector3(0, 1.0, -0.5), Color(0.1, 0.1, 0.1))
	_spin.append(rotor)
	var tail := Node3D.new()
	tail.position = Vector3(0.2, 1.2, 5.8)
	add_child(tail)
	block(tail, Vector3(0.04, 1.9, 0.16), Vector3.ZERO, Color(0.09, 0.09, 0.09))
	_spin.append(tail)


func _build_jet() -> void:
	var c := Color(0.36, 0.39, 0.42)
	tube(self, 0.75, 8.0, Vector3(0, 0, 0.5), c, 0.6)
	tube(self, 0.6, 2.6, Vector3(0, 0, -4.8), c, 0.06)
	block(self, Vector3(0.7, 0.5, 1.9), Vector3(0, 0.62, -2.4), Color(0.1, 0.13, 0.18))
	for side: float in [-1.0, 1.0]:
		block(self, Vector3(4.4, 0.12, 2.0), Vector3(side * 2.6, -0.1, 0.9), c, Vector3(0, -side * 0.35, 0))
		block(self, Vector3(1.9, 0.1, 1.0), Vector3(side * 1.3, 0.1, 4.2), c, Vector3(0, -side * 0.3, 0))
		tube(self, 0.42, 2.8, Vector3(side * 0.85, 0.75, 2.6), Color(0.25, 0.27, 0.3), -1.0, 0.9)
		block(self, Vector3(0.1, 1.5, 1.1), Vector3(side * 1.6, 0.8, 4.3), c)
		block(self, Vector3(0.12, 1.2, 0.12), Vector3(side * 1.1, -1.0, 0.8), Color(0.1, 0.1, 0.1))
	block(self, Vector3(0.12, 1.2, 0.12), Vector3(0, -1.0, -3.4), Color(0.1, 0.1, 0.1))
	tube(self, 0.11, 0.9, Vector3(0, -0.35, -5.6), Color(0.1, 0.1, 0.1))


func _build_doppel() -> void:
	var c := Color(0.55, 0.1, 0.07)
	var w := Color(0.62, 0.55, 0.38)
	block(self, Vector3(0.8, 0.9, 4.6), Vector3(0, 0, 0.4), c)
	tube(self, 0.5, 0.9, Vector3(0, 0, -2.2), Color(0.2, 0.2, 0.2), 0.42, 0.8)
	for y: float in [-0.35, 1.15]:
		block(self, Vector3(7.4, 0.09, 1.2), Vector3(0, y, -0.8), w)
	for x: float in [-2.7, -0.9, 0.9, 2.7]:
		block(self, Vector3(0.06, 1.5, 0.06), Vector3(x, 0.4, -1.2), Color(0.2, 0.13, 0.08))
		block(self, Vector3(0.06, 1.5, 0.06), Vector3(x, 0.4, -0.4), Color(0.2, 0.13, 0.08))
	block(self, Vector3(2.4, 0.07, 0.8), Vector3(0, 0.2, 2.6), w)
	block(self, Vector3(0.08, 1.1, 0.8), Vector3(0, 0.75, 2.7), c)
	for side: float in [-1.0, 1.0]:
		block(self, Vector3(0.12, 0.7, 0.7), Vector3(side * 0.85, -0.95, -1.1), Color(0.08, 0.08, 0.08))
		block(self, Vector3(0.05, 0.6, 0.05), Vector3(side * 0.6, -0.7, -1.1), Color(0.2, 0.13, 0.08))
	var prop := Node3D.new()
	prop.position = Vector3(0, 0, -2.75)
	add_child(prop)
	block(prop, Vector3(0.16, 2.3, 0.06), Vector3.ZERO, Color(0.25, 0.16, 0.08))
	_spin.append(prop)


func _build_drache() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri: Array in [[Vector3(0, 0.9, -1.9), Vector3(0, 1.0, 0.9), Vector3(-4.8, 0.7, 1.2)], [Vector3(0, 0.9, -1.9), Vector3(4.8, 0.7, 1.2), Vector3(0, 1.0, 0.9)]]:
		st.set_color(Color(0.95, 0.6, 0.1) if tri[1].x == 0.0 else Color(0.15, 0.35, 0.7))
		for order: Array in [[0, 1, 2], [0, 2, 1]]:
			for k: int in order:
				st.set_normal(Vector3.UP)
				st.add_vertex(tri[k])
	Parts.node(self, st.commit(), lab.paint_of(Color.WHITE, 0.2))
	var pole := Color(0.7, 0.72, 0.75)
	block(self, Vector3(0.05, 0.05, 2.9), Vector3(0, 0.88, -0.5), pole)
	for side: float in [-1.0, 1.0]:
		block(self, Vector3(0.04, 1.35, 0.04), Vector3(side * 0.35, 0.25, -0.3), pole, Vector3(0, 0, side * 0.5))
	block(self, Vector3(1.4, 0.04, 0.04), Vector3(0, -0.36, -0.3), pole)
	for x: float in [-0.25, 0.25]:
		block(self, Vector3(0.34, 0.3, 1.7), Vector3(x, 0.05, 0.4), Color(0.12, 0.22, 0.5), Vector3.ZERO, 0.95)
		block(self, Vector3(0.2, 0.22, 0.22), Vector3(x, 0.1, -0.6), Color(0.72, 0.24, 0.2), Vector3.ZERO, 0.95)


func _build_drohne() -> void:
	var c := Color(0.12, 0.13, 0.15)
	block(self, Vector3(0.45, 0.16, 0.6), Vector3.ZERO, c)
	block(self, Vector3(0.14, 0.14, 0.14), Vector3(0, -0.12, -0.32), Color(0.5, 0.1, 0.1))
	for a in 4:
		var turn := PI / 4 + a * PI / 2
		var out := Vector3(sin(turn), 0, cos(turn))
		block(self, Vector3(0.05, 0.05, 0.75), out * 0.42, c, Vector3(0, turn, 0))
		var rotor := Node3D.new()
		rotor.position = out * 0.78 + Vector3.UP * 0.09
		add_child(rotor)
		block(rotor, Vector3(0.62, 0.015, 0.05), Vector3.ZERO, Color(0.3, 0.3, 0.32))
		_spin.append(rotor)
		block(self, Vector3(0.03, 0.3, 0.03), out * 0.35 + Vector3.DOWN * 0.18, c)


# --- Ein- und Aussteigen ---

func park() -> void:
	position = spec.home + Vector3.UP * spec.gear
	basis = Basis.IDENTITY if spec.has("rotor") else Basis(Vector3.UP, PI)
	vel = Vector3.ZERO
	speed = 0.0
	grounded = true
	gunner = false
	_returning = false
	_air = 0.0
	show()


## Für den Knopf im Menü: gleich in der Luft anfangen
func airborne_start() -> void:
	position = spec.start
	basis = Basis.IDENTITY
	grounded = false
	speed = 0.0 if spec.has("rotor") else spec.speed[1]
	vel = Vector3.FORWARD * speed
	_rates = Vector3.ZERO
	gunner = false
	_outbound = false


## Stand vom Piloten
func follow(at: Vector3, turned: Basis, moving: Vector3) -> void:
	_pos = at
	_turn = turned
	vel = moving
	grounded = false


func _ride(dt: float) -> void:
	_pos += vel * dt
	position = _pos if position.distance_to(_pos) > 15.0 else position.lerp(_pos + vel * dt, 1.0 - exp(-10.0 * dt))
	basis = basis.slerp(_turn, 1.0 - exp(-12.0 * dt)).orthonormalized()
	speed = vel.length()


## Platz in der Helikopter-Mission einnehmen
func seat(pilot_id: int, me: int) -> void:
	driver = 0 if pilot_id == me else pilot_id
	gunner = driver != 0
	_pos = position
	_turn = basis
	_stick = Vector2.ZERO
	_trigger = [false, false]
	_zoom = false
	weapon = 0
	_cam = basis
	_gy = basis.get_euler().y
	_gp = -0.45
	_auto_yaw = _heading()
	_returning = false
	if hot and not gunner:
		lab.thermal(false)
		hot = false


func enter() -> void:
	if grounded and kind == "drache":
		# Ohne Motor: Er wird hochgeschleppt.
		airborne_start()
		lab.say("Ein Schlepper hat dich hochgezogen. Aufwinde (helle Säulen) tragen dich weiter.", 5.0)
	_stick = Vector2.ZERO
	_rates = Vector3.ZERO
	_trigger = [false, false]
	_cam = basis
	_auto_yaw = _heading()
	_burst = 0
	weapon = 0
	lab.player.hide()
	lab.camera.far = 6000.0


func leave() -> void:
	_trigger = [false, false]
	_mark.hide()
	show()
	if not grounded:
		park()


func _get_out() -> void:
	var at := position
	var low := grounded
	lab.take(lab.player)
	lab.player.place(Vector3(at.x, 0.0 if low else at.y, at.z) + (basis.x * 3.5 if low else Vector3.ZERO), basis.get_euler().y)
	if not low:
		lab.player.chute = true
		lab.player._grounded = false
		lab.player.vel = vel * 0.4


func _crash() -> void:
	var at := position
	if lab.mission:
		lab.explode(at, 8.0, 1.2)
		airborne_start()
		_air = 0.0
		_cam = basis
		_auto_yaw = 0.0
		lab.tell("Abgestürzt! Weiter geht es am Startpunkt.")
		return
	lab.take(lab.player)
	park()
	lab.explode(at, 8.0, 1.2)
	lab.player.place(Vector3(clampf(at.x, -1200, 1200), 0, clampf(at.z, -1200, 1200)) + Vector3(0, 0, 14), 0.0)
	lab.say("Abgestürzt! Das Fluggerät steht wieder an der Landebahn.", 4.0)


# --- Eingaben ---

func look(move: Vector2) -> void:
	if gunner:
		var fine := 0.0022 * lab.camera.fov / 65.0
		_gy -= move.x * fine
		_gp = clampf(_gp - move.y * fine, -1.5, 0.35)
	else:
		_stick += Vector2(move.x, move.y * (-1.0 if lab.opt.invert else 1.0)) * 0.011 * _tuned("maus")
		_stick = _stick.limit_length(1.0)


func button(which: int, on: bool) -> void:
	var list := _weapons()
	match which:
		MOUSE_BUTTON_LEFT:
			if _trigger[0] and not on:
				_brrt()
			_trigger[0] = on
		MOUSE_BUTTON_RIGHT:
			if gunner:
				_zoom = on
			else:
				_trigger[1] = on and list.size() > 1
		MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP:
			if on and gunner:
				weapon = posmod(weapon + 1, list.size())


func key(code: Key) -> bool:
	match code:
		KEY_E:
			if lab.mission:
				lab.say("In dieser Mission bleibt ihr im Helikopter.")
			else:
				_get_out()
		KEY_C:
			if lab.mission and lab.koop.mates:
				lab.koop.note(["C"])
				if lab.koop.host():
					lab.mission.swap(lab.koop.me())
				return true
			gunner = not gunner
			weapon = 0
			_zoom = false
			_trigger = [false, false]
			_stick = Vector2.ZERO
			_cam = basis
			_gy = basis.get_euler().y
			_gp = -0.45
			_auto_yaw = _heading()
			if not gunner:
				hot = false
				lab.thermal(false)
			else:
				lab.thermal(hot)
		KEY_T:
			if gunner:
				hot = not hot
				lab.thermal(hot)
			else:
				lab.say("Wärmebild gibt es nur auf dem Platz des Schützen (C).")
		KEY_V:
			cockpit = not cockpit
		KEY_G:
			if lab.tune.visible:
				lab.tune.close()
			else:
				lab.tune.open()
		_:
			return false
	return true


func _weapons() -> Array:
	return spec.gunner if gunner else spec.pilot


# --- Fliegen ---

func tick(dt: float) -> void:
	# Pfeiltasten gehen auch, falls die Maus zu nervös ist
	_stick += Vector2(axis(KEY_LEFT, KEY_RIGHT), axis(KEY_UP, KEY_DOWN)) * 5.0 * dt
	_stick = _stick.limit_length(1.0)
	if driver != 0:
		_ride(dt)
		_finish(dt)
		return
	var far := Vector2(position.x, position.z).length()
	if far > LIMIT and not _returning:
		_returning = true
		_auto_yaw = _heading()
		lab.say("Ende des Gebiets, du wirst zurückgelenkt.")
	elif _returning and far < LIMIT - 180.0:
		_returning = false
	if spec.has("rotor"):
		_hover(dt)
	elif gunner or _returning:
		_autopilot(dt)
	else:
		_glide(dt)
	_stick *= exp(-(3.2 if not gunner else 9.0) * dt)
	if position.y > CEILING:
		position.y = CEILING
		vel.y = minf(vel.y, 0.0)
	if not grounded:
		_air += dt
	if _touch():
		_crash()
		return
	_finish(dt)


## Rotoren und Propeller drehen
func whirl(dt: float) -> void:
	for n in _spin.size():
		var turns := 26.0 if not grounded or absf(speed) > 1.0 else 9.0
		if kind == "heli" and n == 1:
			_spin[n].rotate_x(turns * 1.4 * dt)
		elif kind == "doppel":
			_spin[n].rotate_z(turns * dt)
		else:
			_spin[n].rotate_y(turns * (1.6 if kind == "drohne" else 1.0) * dt)


func _finish(dt: float) -> void:
	whirl(dt)
	lab.hum(spec.tone, 0.75 + clampf(vel.length() / (spec.speed[2] if spec.has("speed") else 45.0), 0, 1) * 0.7)
	_shoot(dt)
	_view(dt)
	if kind == "drache" and randf() < dt * 14.0:
		_show_lift()


func _tuned(what: String) -> float:
	return LabTune.value(kind, what)


## Drehung in diesem Schritt: Nicken, Rollen, Gieren
func _turned(strength: float, dt: float) -> Basis:
	var want := Vector3(_stick.y * _tuned("nick"), -_stick.x * _tuned("roll"), -axis(KEY_A, KEY_D) * _tuned("gier")) * strength
	var lag := _tuned("traege")
	_rates = want if lag < 0.01 else _rates.lerp(want, 1.0 - exp(-dt / lag))
	return Basis(Vector3.RIGHT, _rates.x * dt) * Basis(Vector3.BACK, _rates.y * dt) * Basis(Vector3.UP, _rates.z * dt)


func _heading() -> float:
	return atan2(basis.z.x, basis.z.z)


func _hover(dt: float) -> void:
	var easy: bool = spec.has("easy") or gunner
	var up := axis(KEY_CTRL, KEY_SPACE) if spec.has("easy") else axis(KEY_S, KEY_W)
	if _returning:
		easy = true
	if easy:
		# Fliegt sich fast von selbst: Richtung vorgeben, Neigung und Höhe regelt er allein.
		var want := Vector2(axis(KEY_A, KEY_D), axis(KEY_W, KEY_S))
		# Eigener Merker, denn die Lage selbst hinkt der gewünschten Richtung hinterher.
		var yaw := _auto_yaw
		if gunner:
			yaw -= want.x * 0.7 * dt
			want.x = 0.0
			up = axis(KEY_CTRL, KEY_SPACE)
		else:
			yaw -= _stick.x * _tuned("gier") * 1.6 * dt
		if _returning:
			var home := atan2(position.x, position.z)
			yaw = rotate_toward(yaw, home, 1.2 * dt)
			want = Vector2(0, -1)
		if grounded:
			want = Vector2.ZERO
		_auto_yaw = yaw
		var lean := 0.22 if gunner else 0.42
		var goal := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, want.y * lean) * Basis(Vector3.BACK, -want.x * lean)
		basis = basis.slerp(goal, 1.0 - exp(-4.0 / (1.0 + _tuned("traege") * 4.0) * dt)).orthonormalized()
	elif not grounded:
		basis = (basis * _turned(1.0, dt)).orthonormalized()
		# Ohne Eingabe richtet er sich ganz langsam auf.
		if _stick.length() < 0.05:
			basis = basis.slerp(Basis(Vector3.UP, _heading()), 1.0 - exp(-_tuned("gerade") * dt)).orthonormalized()
	else:
		basis = basis.slerp(Basis(Vector3.UP, _heading()), 1.0 - exp(-6.0 * dt)).orthonormalized()
	# Auftrieb gleicht das Gewicht aus, solange er halbwegs gerade steht.
	var lift := 9.8 / clampf(basis.y.y, 0.75, 1.0) + up * _tuned("schub")
	vel += (basis.y * lift + Vector3.DOWN * 9.8) * dt
	var flat := exp(-_tuned("luft") * dt)
	vel.x *= flat
	vel.z *= flat
	vel.y *= exp(-0.9 * dt)
	position += vel * dt
	speed = vel.length()
	_ground(up > 0.0)


func _glide(dt: float) -> void:
	# Weniger Luftwiderstand macht schneller.
	var air := 1.0 / sqrt(_tuned("luft"))
	var limits: Array = [spec.speed[0], maxf(spec.speed[1] * air, spec.speed[0]), maxf(spec.speed[2] * air, spec.speed[0] * 1.1)]
	var nose := -basis.z
	var thrust := axis(KEY_S, KEY_W)
	if spec.accel > 0.0:
		var goal: float = limits[1] + (thrust * (limits[2] - limits[1]) if thrust > 0.0 else thrust * (limits[1] - limits[0]))
		if grounded:
			goal = limits[2] if thrust > 0.0 else 0.0
		speed += (goal - speed) * _tuned("schub") * (0.45 if grounded else 1.0) * dt
		speed -= nose.y * 9.8 * 0.55 * dt
	else:
		# Ohne Motor: Tempo kommt nur aus der Höhe
		speed += (-nose.y * 9.8 - 0.0055 * _tuned("luft") * speed * speed) * dt
	speed = clampf(speed, 0.0, limits[2] * 1.35)
	# Am wendigsten bei mittlerem Tempo
	var agile := clampf(1.15 - absf(speed - limits[1]) / limits[2], 0.45, 1.0)
	if grounded:
		agile *= clampf(speed / (limits[0] * 1.1), 0.0, 1.0)
		var up_only := maxf(_stick.y, 0.0) * _tuned("nick") * agile * dt
		var yaw := _heading() - axis(KEY_A, KEY_D) * 0.7 * dt * clampf(speed / 5.0, 0, 1)
		var pitch := clampf(asin(clampf(nose.y, -1, 1)) + up_only - (0.4 * dt if _stick.y < 0.1 else 0.0), 0.0, 0.3)
		basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	else:
		basis = (basis * _turned(agile, dt)).orthonormalized()
		if _stick.length() < 0.06 and _tuned("gerade") > 0.0 and absf(basis.z.y) < 0.95:
			basis = basis.slerp(Basis(Vector3.UP, _heading()) * Basis(Vector3.RIGHT, asin(clampf(-basis.z.y, -1, 1))), 1.0 - exp(-_tuned("gerade") * dt)).orthonormalized()
		if spec.stall > 0.0:
			# Kleine Flieger legen sich in der Schräglage von selbst in die Kurve.
			basis = (Basis(Vector3.UP, basis.x.y * 0.8 * dt) * basis).orthonormalized()
			if speed < spec.stall:
				# Zu langsam: Die Nase sackt ab.
				var drop := -basis.z.cross(Vector3.UP)
				if drop.length() > 0.05:
					basis = (Basis(drop.normalized(), -(1.0 - speed / spec.stall) * 1.6 * dt) * basis).orthonormalized()
	nose = -basis.z
	vel = vel.lerp(nose * speed, 1.0 - exp(-_tuned("folgt") * dt))
	if spec.accel == 0.0 and not grounded:
		position.y += (_lift() - 0.6) * dt
	position += vel * dt
	_ground(speed > limits[0] and nose.y > 0.03)


## Fliegt allein: immer wieder über das Kampfgebiet und zurück, damit der Schütze zielen kann
func _autopilot(dt: float) -> void:
	if grounded:
		_glide(dt)
		return
	var mid := Vector3(0, 0, -30) - position
	mid.y = 0.0
	var away := mid.length()
	if _returning:
		_outbound = false
	elif away < 50.0:
		_outbound = true
	elif away > spec.run:
		_outbound = false
	var want := _auto_yaw if _outbound else atan2(-mid.x, -mid.z)
	# Mit A und D lässt sich die Bahn von Hand verschieben.
	var hand := axis(KEY_A, KEY_D)
	var rate: float = clampf(14.0 / spec.speed[1] * 2.6, 0.32, 0.8)
	var turn := clampf(wrapf(want - _auto_yaw, -PI, PI), -rate * dt, rate * dt) if hand == 0.0 else -hand * rate * dt
	_auto_yaw += turn
	var climb := clampf((spec.alt - position.y) / 90.0, -0.3, 0.3)
	if spec.accel == 0.0 and position.y > 25.0 and not _returning:
		climb = -0.05
	var goal := Basis(Vector3.UP, _auto_yaw) * Basis(Vector3.RIGHT, climb) * Basis(Vector3.BACK, turn / dt * 0.9)
	basis = basis.slerp(goal, 1.0 - exp(-2.5 * dt)).orthonormalized()
	speed = lerpf(speed, spec.speed[1], 1.0 - exp(-0.6 * dt))
	vel = vel.lerp(-basis.z * speed, 1.0 - exp(-3.0 * dt))
	position += vel * dt
	_ground(false)


func _ground(rising: bool) -> void:
	if position.y > spec.gear + (0.05 if grounded else 0.0):
		grounded = false
		return
	if not grounded and (vel.y < (-9.0 if _air > 1.0 else -20.0) or basis.y.y < 0.75 or -basis.z.y < -0.3):
		_crash()
		return
	if rising and vel.y > 0.0:
		return
	position.y = spec.gear
	vel.y = maxf(vel.y, 0.0)
	grounded = true
	_air = 0.0
	if spec.has("rotor"):
		vel *= 0.9


## Berührt es ein Bauwerk?
func _touch() -> bool:
	if lab.who != self or position.y > 25.0:
		return false
	var size := 0.5 if kind == "drohne" else 1.3
	for b in lab.baus:
		if b.query(position, size):
			return true
	return false


func _lift() -> float:
	var up := 0.0
	for t: Vector3 in THERMALS:
		up += _column(t, 26.0, 5.5)
	for l in lab.lifts:
		if l.until > lab.now:
			up += _column(l.at, 16.0, 7.0)
	return minf(up, 9.0)


func _column(at: Vector3, wide: float, strong: float) -> float:
	var off := Vector2(position.x - at.x, position.z - at.z).length()
	return strong * clampf(1.5 - off / wide, 0.0, 1.0) * clampf((260.0 - position.y) / 80.0, 0.0, 1.0)


func _show_lift() -> void:
	var t: Vector3 = THERMALS[randi() % THERMALS.size()]
	var high := randf_range(5, 160)
	lab.puff(t + Vector3(randf_range(-9, 9), high, randf_range(-9, 9)), Vector3.UP * 5.0, 9.0, 4.0, Color(1, 1, 0.92, 0.16), 5.0)


# --- Waffen ---

func _shoot(dt: float) -> void:
	var list := _weapons()
	_wait[0] -= dt
	_wait[1] -= dt
	if _trigger[0]:
		_fire_slot(0, list[weapon if gunner else 0])
	if _trigger[1] and not gunner and list.size() > 1:
		_fire_slot(1, list[1])


func _fire_slot(slot: int, w: Dictionary) -> void:
	var n := 0
	while _wait[slot] <= 0.0 and n < 3:
		_wait[slot] = maxf(_wait[slot], -0.05) + 1.0 / w.rate
		n += 1
		_discharge(w)


func _discharge(w: Dictionary) -> void:
	_shots += 1
	_left_wing = not _left_wing
	var side := -1.0 if _left_wing else 1.0
	var from: Vector3 = position + basis * (spec.seat if gunner else Vector3(0, -0.4, -4.0 if kind != "drohne" else -0.5))
	var cam := lab.camera
	var skip := 0.0 if gunner else cam.position.distance_to(position) + 5.0
	var start := cam.position - cam.basis.z * skip
	match w.type:
		"bombe":
			lab.guns.launch({"sort": "bombe" if w.radius > 5.0 else "granate", "drop": 9.8, "radius": w.radius, "power": w.power}, position - basis.y * 1.3, vel)
			lab.sound("thud", position, 0.4, 0.8)
		"rakete":
			from = position + basis * Vector3(side * 1.8, -0.4, -1.5)
			var goal: Vector3 = start - cam.basis.z * lab.trace(start, -cam.basis.z, 1500.0).far
			lab.guns.launch({"sort": "rakete", "drop": 0.0, "radius": w.radius, "power": w.power}, from, (goal - from).normalized() * w.speed + vel)
			lab.sound("fauch", from, 0.9, 1.0)
		"spur", "mg":
			var goal: Vector3 = start - cam.basis.z * lab.trace(start, -cam.basis.z, 2500.0).far
			var way: Vector3 = (goal - from).normalized()
			way = (way + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * (0.006 if w.type == "spur" else 0.009)).normalized()
			if w.type == "mg":
				lab.guns.bullet(from, way, LabGuns.GUNS[2])
				lab.sound("shot", from, 0.6, 1.0)
			else:
				# Nur jeder zweite Schuss der schnellen Kanone wird eine Explosion, das spart viel.
				var bang: bool = _shots % int(w.get("every", 1)) == 0
				lab.guns.tracer(from, way, w.speed, w.radius if bang else 0.0, w.power)
				lab.sound("shot", from, 0.5, 0.7)
			lab._puff(1, from + way, vel + way * 5.0, 0.06, 0.4 if w.type == "spur" else 0.2, Color.WHITE, 0.0)
			lab._shake = maxf(lab._shake, 0.1 if w.type == "spur" else 0.03)
			_burst += 1


## Das tiefe Brummen kommt erst nach dem Feuerstoß an.
func _brrt() -> void:
	if not gunner and spec.pilot[0].has("brrt") and _burst > 4:
		get_tree().create_timer(0.35).timeout.connect(func() -> void: lab.sound("brrt", lab.camera.position, 1.0, 1.0))
	_burst = 0


## Wo eine jetzt abgeworfene Bombe einschlägt
func bomb_spot() -> Vector3:
	var from := position - basis.y * 1.3
	var time := (vel.y + sqrt(vel.y * vel.y + 2.0 * 9.8 * maxf(from.y, 0.0))) / 9.8
	return Vector3(from.x + vel.x * time, 0.0, from.z + vel.z * time)


# --- Kamera und Anzeige ---

func _view(dt: float) -> void:
	var cam := lab.camera
	var fov := 65.0
	visible = true
	_mark.hide()
	if gunner:
		cam.position = position + basis * spec.seat
		visible = kind == "doppel" and weapon == 1
		if _weapons()[weapon].type == "bombe":
			var spot := bomb_spot()
			_mark.show()
			_mark.position = spot + Vector3.UP * 0.1
			_mark.scale = Vector3.ONE * float(_weapons()[weapon].radius)
			cam.basis = Basis.looking_at(spot - cam.position, -basis.z if absf(basis.z.y) < 0.9 else Vector3.FORWARD)
		else:
			cam.basis = Basis(Vector3.UP, _gy) * Basis(Vector3.RIGHT, _gp)
		fov = 24.0 if _zoom else 60.0
	elif cockpit:
		cam.position = position + basis * Vector3(0, 0.9, -1.2)
		cam.basis = basis
		visible = false
		fov = 72.0
	else:
		_cam = _cam.slerp(basis, 1.0 - exp(-7.0 * dt)).orthonormalized()
		var off: Vector3 = spec.cam
		cam.basis = _cam
		cam.position = position + _cam * off
		fov = 68.0
		if spec.has("speed"):
			fov += clampf((speed - spec.speed[1]) / spec.speed[2], 0, 1) * 22.0
	cam.position.y = maxf(cam.position.y, 0.3)
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-8.0 * dt))


func info() -> String:
	var list := _weapons()
	var text := "%s, %s   Tempo %d km/h   Höhe %d m\n" % [spec.name, "Schütze" if gunner else "Pilot", roundi(vel.length() * 3.6), roundi(position.y - spec.gear)]
	if gunner:
		text += "Linksklick: %s%s   Rechtsklick: heranzoomen   T: Wärmebild\n" % [list[weapon].name, "   Mausrad: andere Waffe" if list.size() > 1 else ""]
		text += "Dein Mitspieler fliegt." if driver != 0 else "Er fliegt allein. A/D: Richtung%s" % ["   W/S: vor und zurück" if spec.has("rotor") else ""]
	else:
		text += "Linksklick: %s%s\n" % [list[0].name, "   Rechtsklick: " + list[1].name if list.size() > 1 else ""]
		if spec.has("easy"):
			text += "WASD: fliegen   Maus: drehen   Leertaste/Strg: hoch und runter"
		elif spec.has("rotor"):
			text += "W/S: steigen und sinken   A/D: drehen   Maus: neigen, dorthin fliegt er"
		elif spec.accel > 0.0:
			text += "Maus: Nase und Rollen   A/D: Seitenruder   W/S: Schub" + ("   Zum Abheben: W halten, dann Maus zu dir ziehen" if grounded else "")
		else:
			text += "Maus: Nase und Rollen   Tempo kommt aus der Höhe, Aufwind aus den hellen Säulen und über Explosionen"
	if lab.mission:
		return text + ("\nC: Plätze tauschen" if lab.koop.mates else "\nC: Platz wechseln") + "   V: Cockpit   G: Flugverhalten"
	return text + "\nC: Platz wechseln   V: Cockpit   G: Flugverhalten   E: aussteigen (in der Luft mit Fallschirm)"


func sight() -> String:
	if gunner:
		return "bombe" if _weapons()[weapon].type == "bombe" else "rohr"
	return "nase"
