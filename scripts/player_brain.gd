class_name PlayerBrain
extends RefCounted
## Übersetzt Maus und Tastatur in Steuerwerte.
## Die Maus führt die Schwertspitze, im Block verschiebt sie die Deckung.
## Linksklick sticht dorthin, wo der Zielpunkt steht, im Block stößt er den Gegner
## weg. Rechtsklick wechselt zwischen Angriffs- und Blockhaltung.

enum Phase {FREE, WINDUP, THRUST, FOLLOW, HANG}

const LUNGE := 4.0              ## Ausfallschritt (m/s)
const WINDUP_TIME := 0.09       ## so lange mindestens zurückziehen
const FOLLOW_TIME := 0.09       ## so lange gestreckt bleiben
const PIERCE_TIME := 0.2        ## und so lange, wenn jemand auf der Klinge steckt
const HANG_TIME := 0.5          ## Tote rutschen danach von selbst ab
const SLICE_PULL := 0.14        ## so weit die Maus ziehen, um freizuschneiden (rad)

var active := true              ## false, solange ein Menü offen ist
var phase := Phase.FREE
var blocking := false           ## Blockhaltung gewählt
var help := Callable()          ## liefert die Deckung gegen den nächsten Schlag
var slice := Callable()         ## schneidet frei, bekommt die Richtung
var _hang_aim := Vector2.ZERO
var _hang_from := Vector2.ZERO
var mark := Callable()          ## liefert den Punkt in der Welt unter dem Zielpunkt
var _goal := Vector3.ZERO       ## dorthin geht der Stich
var _wanted := false
var _time := 0.0
var _mouse := Vector2.ZERO
var _guard := Vector2.ZERO      ## wohin die Maus zeigt, während der Stich läuft


func add_mouse(relative: Vector2) -> void:
	_mouse += relative


## Linksklick
func act() -> void:
	_wanted = true


## Für eine neue Runde
func reset() -> void:
	phase = Phase.FREE
	_wanted = false
	_mouse = Vector2.ZERO


## Wohin die Maus zeigt, auch während des Stichs
func pointing(f: Fighter) -> Vector2:
	return f.aim if phase == Phase.FREE else _guard


## Ziel und Blick setzt Targeting vorher.
func think(f: Fighter, _enemy: Fighter, dt: float) -> void:
	f.move = Vector2(
		_key(KEY_D) - _key(KEY_A),
		_key(KEY_W) - _key(KEY_S))
	f.sprint = _key(KEY_SHIFT) > 0.0
	var sensitivity: float = Settings.value("empfindlichkeit")
	var mouse := Vector2(_mouse.x, -_mouse.y) * sensitivity * 0.001
	_mouse = Vector2.ZERO
	_time += dt
	if not active:
		_wanted = false
	f.extend = not blocking
	f.block = blocking

	if phase == Phase.FREE:
		f.stab = false
		f.boost = 1.0
		f.aim += mouse
		if blocking:
			f.aim.x = clampf(f.aim.x, -1.2, 1.2) if f.focus or f.look.is_finite() else f.aim.x
		_help(f, dt)
		# Ohne Ziel: Maus über den Rand hinaus dreht die Figur.
		if f.focus == null and not f.look.is_finite():
			var over := f.aim.x - clampf(f.aim.x, -1.1, 1.1)
			f.aim.x -= over
			f.turn -= over
		if not _wanted:
			return
		_wanted = false
		if blocking:
			f.start_bash()
			return
		_guard = f.aim.clamp(Vector2(-Fighter.YAW_LIMIT, Fighter.PITCH_MIN), Vector2(Fighter.YAW_LIMIT, Fighter.PITCH_MAX))
		_enter(Phase.WINDUP)

	_guard = (_guard + mouse).clamp(Vector2(-Fighter.YAW_LIMIT, Fighter.PITCH_MIN),
			Vector2(Fighter.YAW_LIMIT, Fighter.PITCH_MAX))
	f.stab = true
	f.assist = Vector2.ZERO
	if f.parried > 0.0:
		_finish(f)              # der Stich ist abgelenkt
		return
	if phase == Phase.WINDUP:
		# Zielen geht bis zum Zustoßen, danach steht das Ziel fest.
		_goal = mark.call()
		f.reach_aim = 0.0
		f.boost = 1.35          # die Klinge schnell in die Linie bringen
		f.aim = f.angles_to(_goal)
		if _time > 0.4 or (_time > WINDUP_TIME and f.sword.distance_to(f.aim) < 0.08):
			_enter(Phase.THRUST)
			f.boost = 1.0
			var way := (_goal - f.pos) * Vector3(1, 0, 1)
			f.velocity += way.normalized() * LUNGE
	elif phase == Phase.THRUST:
		f.reach_aim = 1.0
		if f.origin().distance_to(_goal) > 0.6:
			# Der Körper bewegt sich beim Zustoßen, die Klinge gleicht das sofort aus.
			var angles := f.angles_to(_goal)
			f.sword += (angles - f.aim).limit_length(0.05)
			f.aim = angles
		if _time > 0.4 or f.thrust > 0.97:
			_enter(Phase.FOLLOW)
	elif phase == Phase.FOLLOW:
		if f.skewered and not f.skewered.alive:
			_hang_aim = f.aim
			_hang_from = _guard
			_enter(Phase.HANG)
		elif _time > (PIERCE_TIME if f.skewered else FOLLOW_TIME):
			_finish(f)
	else:
		# Jemand hängt tot auf der Klinge: zur Seite ziehen schneidet ihn frei.
		var pull := _guard - _hang_from
		f.aim = _hang_aim + pull
		if f.skewered == null or _wanted or blocking or _time > HANG_TIME:
			_finish(f)
		elif pull.length() > SLICE_PULL:
			slice.call((f.right() * pull.x + Vector3.UP * pull.y).normalized())
			_finish(f)


func _finish(f: Fighter) -> void:
	phase = Phase.FREE
	f.stab = false
	f.aim = _guard


## Ist ein Schlag nah an der eigenen Deckung, dreht sich die Waffe das letzte Stück hin.
func _help(f: Fighter, dt: float) -> void:
	var want := Vector2.ZERO
	var amount: float = Settings.value("deckhilfe")
	if blocking and amount > 0.0:
		var cover: Vector2 = help.call()
		if cover.is_finite() and cover.distance_to(f.aim) < 1.2 * amount:
			want = cover - f.aim
	f.assist = f.assist.move_toward(want, dt * 14.0)


func _enter(next: Phase) -> void:
	phase = next
	_time = 0.0


func _key(code: Key) -> float:
	return 1.0 if active and Input.is_physical_key_pressed(code) else 0.0
