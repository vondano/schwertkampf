class_name AiBrain
extends RefCounted
## Gegner: warten und belauern, herankommen, decken, ausholen, zuschlagen.
## Wer angreifen darf, entscheidet der Director. Ohne ihn greift jeder an.

enum State {GUARD, WINDUP, STRIKE}

## Haltungen: rechts, hoch, Blockhaltung
const POSES: Array[Vector3] = [
	Vector3(0.25, 0.85, 0), Vector3(1.1, 0.5, 0), Vector3(-0.8, 0.6, 0),
	Vector3(0.5, -0.45, 0), Vector3(0.0, 0.1, 0), Vector3(-0.5, -0.3, 0), Vector3(0.0, 0.35, 1)]
## Schläge: [Ausholen, Ziel]
const HOLD := 0.45               ## so lange steht die Waffe am Umkehrpunkt still (s)
const STRIKES := [
	[Vector2(1.5, 0.5), Vector2(-1.2, 0.1)],        # Vorhand
	[Vector2(-1.5, 0.5), Vector2(1.2, 0.1)],        # Rückhand
	[Vector2(0.15, 1.3), Vector2(0.0, -0.5)],       # über Kopf
	[Vector2(1.2, 1.1), Vector2(-0.9, -0.4)],       # schräg von rechts oben
	[Vector2(-1.2, 1.1), Vector2(0.9, -0.4)],       # schräg von links oben
	[Vector2(0.9, -0.6), Vector2(-0.5, 1.1)],       # von unten hoch
]
var passive := false            ## steht nur still, zum Üben
var skill := 0.55               ## 0 = Anfänger, 1 = deckt fast alles
var state := State.GUARD

# Vom Director gesetzt
var directed := false
var attacker := true
var victim: Fighter = null
var slot_yaw := 0.0
var slot_radius := 2.9
var behind := false
var done := false               ## Angriff beendet, der nächste ist dran
var rest := 0.0                 ## wer gerade dran war, wird seltener gewählt

var _time := randf_range(0.8, 1.6)
var _strafe := 0.0
var _stab := false
var _held := 0.0                ## Rest der Pause am Umkehrpunkt
var _miss := Vector2.ZERO       ## kleine Zielfehler beim Stechen
var _pose_time := 0.0
var _pose := Vector3.ZERO       ## Haltung beim Warten: Winkel, z = 1 heißt Blockhaltung
var _strike: Array = STRIKES[0]
var _seen := false              ## der ankommende Schlag ist schon bemerkt
var _parry := false
var _parry_time := 0.0
var _cover := Vector2.ZERO
var _miss_cover := Vector2.ZERO
var _reverse := randf() < 0.45  ## hält kurze Waffen gern mit der Klinge nach unten
var _feint := randf_range(1.0, 4.0)


func think(f: Fighter, enemy: Fighter, dt: float) -> void:
	f.focus = enemy
	if enemy == null or passive:
		f.move = Vector2.ZERO
		f.stab = false
		f.cock = false
		_stand(f, dt)
		f.aim = Vector2(_pose.x, _pose.y)
		return
	_time -= dt
	rest = maxf(rest - dt, 0.0)
	# Abstand und Ausholzeit passen sich der Waffe an.
	var extra := (f.weapon.length - 1.0) * 0.8
	var slow := pow(f.weapon.sluggish, 0.4)
	var dist := f.pos.distance_to(enemy.pos)

	f.reverse = _reverse
	f.cock = state == State.WINDUP
	if f.exposed > 1.0 and state != State.GUARD:
		done = true             # der Schlag wurde weggestoßen
		_enter(State.GUARD, 1.2)
	match state:
		State.GUARD:
			f.stab = false
			f.extend = false
			f.boost = 1.0
			var goal := _hold(f, enemy, dt)
			if directed and not attacker:
				goal = _wait(f, enemy, extra, goal, dt)
			else:
				f.move = Vector2(_strafe, clampf((dist - 1.9 - extra) * 2.0, -0.8, 0.8))
				if f.exposed > 0.0:
					_time = maxf(_time, 0.25)       # erst wieder fangen
				if _time <= 0.0 and dist < 2.2 + extra:
					_strike = _pick_strike(f)
					_stab = randf() < _stab_chance(f.weapon)
					_miss = Vector2(randf_range(-0.12, 0.12), randf_range(-0.25, 0.2))
					# Von hinten holen sie deutlich länger aus, das ist fairer.
					_held = randf_range(HOLD, HOLD * 1.45) * slow * (2.2 if behind else 1.0)
					_enter(State.WINDUP, 1.1 * slow)
				elif _time <= 0.0:
					_strafe = randf_range(-0.5, 0.5)
					_time = 0.3
			f.aim = f.aim.lerp(goal, 1.0 - exp((-16.0 if f.block else -7.0) * dt))
		State.WINDUP:
			f.block = false
			f.stab = _stab
			f.reach_aim = 0.0
			f.aim = f.angles_to_enemy(enemy) + _miss if _stab else _strike[0]
			f.move = Vector2(0, clampf((dist - 1.6 - extra) * 2.0, -0.5, 0.8))
			# Erst wenn die Waffe hinten angekommen ist, läuft die Pause.
			if _time <= 0.0 or (f._cock >= 1.0 and (f.sword.distance_to(f.aim) < 0.25 or f.sword_vel.length() < 0.4)):
				_held -= dt
			if _held <= 0.0:
				_enter(State.STRIKE, 0.42 * slow)
		State.STRIKE:
			f.reach_aim = 1.0
			f.extend = not _stab
			f.boost = 1.0
			f.aim = f.angles_to_enemy(enemy) + _miss if _stab else _strike[1]
			f.move = Vector2(0, clampf((dist - maxf(1.2 + extra, 0.75)) * 2.0, 0.0, 1.0))
			if _time <= 0.0:
				_strafe = randf_range(-0.6, 0.6)
				done = true
				rest = 3.0
				_enter(State.GUARD, randf_range(0.7, 1.6))


## Haltung beim Belauern, ab und zu wechselt sie.
func _stand(f: Fighter, dt: float) -> void:
	_pose_time -= dt
	if _pose_time <= 0.0:
		_pose_time = randf_range(1.8, 5.0)
		_pose = POSES.pick_random() + Vector3(randf_range(-0.15, 0.15), randf_range(-0.12, 0.12), 0)
	f.block = _pose.z > 0.5


## Haltung halten, einen ankommenden Schlag aber je nach Können abwehren
func _hold(f: Fighter, enemy: Fighter, dt: float) -> Vector2:
	_stand(f, dt)
	_parry_time -= dt
	if f.exposed > 0.0:
		f.block = false
		_parry = false
		return Vector2(_pose.x * 0.5, -0.6)     # die Waffe hängt kurz herunter
	var cover := Combat.threat(f, enemy, 0.2)
	if cover.is_finite():
		if not _seen:
			_seen = true
			_parry = randf() < skill
			_miss_cover = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (1.0 - skill) * 0.6
		_cover = cover + _miss_cover
		_parry_time = 0.3
	elif _parry_time <= 0.0:
		_seen = false
		_parry = false
	if _parry:
		f.block = true
		return _cover
	return Vector2(_pose.x, _pose.y)


func _pick_strike(f: Fighter) -> Array:
	if _reverse and f.weapon.length < 0.5:
		return STRIKES[randi_range(2, 4)]
	return STRIKES.pick_random()


## Warten: auf den eigenen Platz im Bogen gehen, außen herum statt mitten durch.
## Ab und zu ein Scheinangriff, damit es nicht nach Schlangestehen aussieht.
func _wait(f: Fighter, enemy: Fighter, extra: float, guard: Vector2, dt: float) -> Vector2:
	_feint -= dt
	var radius := slot_radius + maxf(extra, 0.0)
	var goal := guard
	if _feint < 0.0:
		radius -= 0.9
		goal = Vector2(0.9, 0.9)
		if _feint < -0.5:
			_feint = randf_range(2.0, 5.0)
	var from := f.pos - enemy.pos
	var at := atan2(-from.x, -from.z)
	var next := at + clampf(angle_difference(at, slot_yaw), -0.5, 0.5)
	var way := enemy.pos + Vector3(-sin(next), 0, -cos(next)) * radius - f.pos
	var step := Vector2(way.dot(f.right()), way.dot(f.forward()))
	f.move = step.limit_length(1.0) * (0.75 if step.length() > 0.25 else 0.3)
	return goal


func _stab_chance(w: Weapon) -> float:
	if w.sharp < Weapon.CAN_CUT:
		return 0.0
	return 0.7 if w.length > 1.5 else (0.5 if w.length < 0.5 else 0.25)


func cancel() -> void:
	attacker = false
	if state != State.GUARD:
		_enter(State.GUARD, randf_range(0.7, 1.6))


func _enter(next: State, duration: float) -> void:
	state = next
	_time = duration
