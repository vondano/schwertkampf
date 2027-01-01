class_name Combat
extends RefCounted
## Klinge gegen Klinge und Klinge gegen Körper. Bewusst ohne Physik-Engine:
## leicht, nachvollziehbar und später gut auf dem Server berechenbar.

signal clashed(a: Fighter, b: Fighter, point: Vector3, rel: Vector3, push_a: Vector3, push_b: Vector3)
signal bashed(attacker: Fighter, victim: Fighter, push: Vector3, opened: bool)
signal deflected(attacker: Fighter, victim: Fighter, push: Vector3, point: Vector3)
signal chopped(attacker: Fighter, victim: Fighter, point: Vector3, length: float)
signal hit(attacker: Fighter, victim: Fighter, h: Dictionary)

const STEP_LENGTH := 0.04       ## so weit darf eine Klinge pro Zwischenschritt kommen
const STAB_MIN_SPEED := 2.0
const STAB_DAMAGE := 8.5        ## Schaden pro m/s beim Stich
const DAMAGE_PER_SPEED := 3.0
const CLASH_DISTANCE := 0.06
const BLOCK_WIDTH := 0.05       ## Zuschlag in der Blockhaltung
const TOUCH_SPEED := 0.6        ## darunter passiert nichts (m/s)
const LIGHT := 3.0              ## bis hier ist es nur ein leichter Schlag
const BLOCK_SWING := 0.3        ## Wucht von Schlägen aus der Blockhaltung
const MAX_SHOVE := 20.0         ## mehr zählt nicht, etwa nach einem Sprung im Netz (m/s)
const STAB_COVER := 0.24        ## so weit um die Waffe herum hält ein Block Stiche ab (m)
const STUB := 0.25              ## so viel Waffe bleibt mindestens übrig (m)
const ENERGY_SPEED := 1.5       ## ab hier schneidet die Energieklinge
const SHOVE := 0.32             ## Stoß durch den Block auf den Körper


func resolve(a: Fighter, b: Fighter, dt: float) -> void:
	if a.team == b.team:
		return
	if a.alive != b.alive:
		var winner := a if a.alive else b
		var corpse := b if a.alive else a
		if winner.weapon.sharp >= Weapon.CAN_CUT and winner.pos.distance_to(corpse.center()) < 5.0:
			_cut_corpse(winner, corpse, dt)
		return
	if not a.alive or a.pos.distance_to(b.pos) > 6.0:
		return
	_try_bash(a, b)
	_try_bash(b, a)
	# Die Bewegung in Zwischenschritten prüfen, damit schnelle Klingen
	# nicht durch das Ziel hindurchspringen.
	var steps := _steps(maxf(a.tip_speed, b.tip_speed) * dt)
	for i in range(1, steps + 1):
		var t := float(i) / steps
		if _deflect(a, b, t) or _deflect(b, a, t):
			return
		if _clash(a, b, t, dt):
			return
		if not _cut(a, b, t, dt):
			_press(a, b, t)
		if not _cut(b, a, t, dt):
			_press(b, a, t)
		if not a.alive or not b.alive:
			return


## Ein Stich ist nur ein Punkt, der auf einen zukommt. Deshalb zählt der Block hier
## breiter: Steht die Waffe ungefähr richtig, lenkt sie die Spitze zur Seite.
func _deflect(a: Fighter, b: Fighter, t: float) -> bool:
	if a.weapon.energy or not a.stab or a.reach_aim < 0.5 or a.parried > 0.0 or a.no_damage > 0.2 or b.blocking() < 0.5 or a.skewered:
		return false
	var tip := a.prev_tip.lerp(a.p[Fighter.TIP], t)
	var blade := (tip - a.prev_grip.lerp(a.p[Fighter.GRIP], t)).normalized()
	var depth := (tip - b.p[Fighter.CHEST]).dot(b.forward())
	if blade.dot(b.forward()) > -0.4 or depth < 0.0 or depth > 0.6 or a.thrust_vel < 0.5:
		return false
	# Von vorne gesehen: Abstand der Spitze zur Waffe
	var g := _seen_from(b, b.p[Fighter.GRIP], tip)
	var e := _seen_from(b, b.p[Fighter.TIP], tip)
	var near := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, g, e)
	if near.length() > STAB_COVER:
		return false
	var way := b.right() * (-1.0 if near.x > 0.0 else 1.0)
	if absf((e - g).normalized().x) > 0.7:
		way = Vector3.UP if b.sword.y > 0.2 else Vector3.DOWN      # quer gehalten: drüber oder drunter weg
	apply_deflect(a, b, way)
	deflected.emit(a, b, way, tip)
	return true


func _seen_from(f: Fighter, point: Vector3, middle: Vector3) -> Vector2:
	return Vector2((point - middle).dot(f.right()), point.y - middle.y)


static func apply_deflect(a: Fighter, b: Fighter, way: Vector3) -> void:
	a.deflect(way)
	b.push_sword(way * 1.5)
	b.lean_vel -= b.forward() * 0.5


## Wegstoß aus dem Block: erwischt alle, die dicht davor stehen.
## Lange Waffen reichen weiter und breiter, schwere stoßen stärker.
func _try_bash(a: Fighter, b: Fighter) -> void:
	if not a.bash or b.id in a.bashed:
		return
	var w := a.weapon
	var to := (b.pos - a.pos) * Vector3(1, 0, 1)
	var side := angle_difference(a.yaw - clampf(a.sword.x, -1.0, 1.0) * 0.35, atan2(-to.x, -to.z))
	if to.length() > 1.05 + 0.25 * minf(w.length, 2.0) or absf(side) > 0.55 + 0.25 * minf(w.length, 2.0):
		return
	var push := to.normalized() * (3.6 + 1.5 * minf(w.impact, 2.5))
	# Genau in einen Schlag hinein: Der prallt ab, die Deckung ist offen.
	var opened := b.tip_speed / b.weapon.speed > 4.5 or b.no_damage > 0.0
	apply_bash(a, b, push, opened)
	bashed.emit(a, b, push, opened)


## Wirkung eines Wegstoßes, läuft bei allen Spielern gleich.
static func apply_bash(a: Fighter, b: Fighter, push: Vector3, opened: bool) -> void:
	if a:
		a.bashed.append(b.id)
	b.velocity += push
	b.lean_vel += push * 0.75
	b.stun = maxf(b.stun, 0.3)
	b.no_damage = maxf(b.no_damage, 0.2)
	if opened:
		b.sword_vel = -b.sword_vel * 0.5
		if b.id < 0:
			b.exposed = maxf(b.exposed, 1.2)


func _steps(distance: float) -> int:
	return clampi(ceili(distance / STEP_LENGTH), 2, 12)


func _clash(a: Fighter, b: Fighter, t: float, dt: float) -> bool:
	if a.no_damage > 0.0 or b.no_damage > 0.0:
		return false
	var ga := a.prev_grip.lerp(a.p[Fighter.GRIP], t)
	var ta := a.prev_tip.lerp(a.p[Fighter.TIP], t)
	var gb := b.prev_grip.lerp(b.p[Fighter.GRIP], t)
	var tb := b.prev_tip.lerp(b.p[Fighter.TIP], t)
	var c := Geometry3D.get_closest_points_between_segments(ga, ta, gb, tb)
	if c[0].distance_to(c[1]) > CLASH_DISTANCE + BLOCK_WIDTH * maxf(a.blocking(), b.blocking()):
		return false
	if a.weapon.energy != b.weapon.energy:
		# Die Energieklinge kürzt die andere Waffe und geht weiter. Nur einen Stummel hält sie im Block auf.
		if _chop(a, b, c[1], gb) if a.weapon.energy else _chop(b, a, c[0], ga):
			return false
		if (a if a.weapon.energy else b).blocking() < 0.5:
			return false
	var va := _speed_at(a, c[0].distance_to(ga), dt)
	var vb := _speed_at(b, c[1].distance_to(gb), dt)
	var rel := va - vb
	if rel.length() < 2.5:
		return false
	# Wer die Klinge ruhig hält, pariert besser als jemand, der auch schwingt.
	var hold_a := va.length() < 3.0
	var hold_b := vb.length() < 3.0
	# Die schwerere Waffe setzt sich durch.
	var sum := a.weapon.impact + b.weapon.impact
	var push_a := -rel * 2.0 * b.weapon.impact / sum * (0.35 if hold_a else (1.1 if hold_b else 0.75))
	var push_b := rel * 2.0 * a.weapon.impact / sum * (0.35 if hold_b else (1.1 if hold_a else 0.75))
	# Nah am Körper geführt hält eine Klinge besser stand als ausgestreckt.
	push_a *= a.block_push()
	push_b *= b.block_push()
	apply_clash(a, b, rel, push_a, push_b)
	clashed.emit(a, b, (c[0] + c[1]) * 0.5, rel, push_a, push_b)
	return true


## true, wenn von der Waffe etwas abgeschnitten wurde
func _chop(attacker: Fighter, victim: Fighter, point: Vector3, grip: Vector3) -> bool:
	var rest := maxf(point.distance_to(grip), STUB)
	if rest > victim.weapon.length - 0.05:
		return false
	apply_chop(victim, rest)
	chopped.emit(attacker, victim, point, rest)
	return true


static func apply_chop(victim: Fighter, length: float) -> void:
	var w := victim.weapon.to_array()
	w[0] = length
	victim.set_weapon(Weapon.from_array(w))
	victim.no_damage = maxf(victim.no_damage, 0.25)


## Wirkung einer Parade, läuft bei allen Spielern gleich.
static func apply_clash(a: Fighter, b: Fighter, rel: Vector3, push_a: Vector3, push_b: Vector3) -> void:
	a.push_sword(push_a)
	b.push_sword(push_b)
	a.no_damage = 0.16
	b.no_damage = 0.16
	# Der Stoß geht durch die Waffe in den Körper, die schwerere Waffe gewinnt.
	# Bleiben die Waffen aneinander, schiebt nur der erste Kontakt. Sonst würden
	# verhakte Waffen einen langsam wegschieben.
	var again: bool = a.age - a.touching.get(b.id, -9.0) < 0.3
	a.touching[b.id] = a.age
	if again:
		return
	var share := a.weapon.impact / (a.weapon.impact + b.weapon.impact)
	rel = rel.limit_length(MAX_SHOVE)
	_shove(a, -rel, 1.0 - share, a.tip_speed < b.tip_speed * 0.7)
	_shove(b, rel, share, b.tip_speed < a.tip_speed * 0.7)


static func _shove(f: Fighter, rel: Vector3, share: float, holding: bool) -> void:
	var push := rel * Vector3(1, 0, 1) * share * (0.7 if f.blocking() > 0.5 else 1.0)
	f.lean_vel += push * SHOVE
	f.velocity += push * SHOVE * 0.45
	# Ein harter Schlag auf die Deckung drückt die Waffe eines Gegners kurz herunter.
	var force := rel.length() * share
	if f.id < 0 and holding and force > 2.0:
		f.exposed = maxf(f.exposed, clampf(force * 0.11, 0.25, 0.9))


## Stärke eines Schlags: erst eine sanfte Kurve ab der leichten Berührung, die
## ohne Knick in eine Gerade für kräftige Schläge übergeht.
static func strength(speed: float, w: Weapon) -> float:
	var steep := DAMAGE_PER_SPEED * w.damage
	var base := minf(LIGHT, steep * w.min_speed * 0.6)
	var bend := 2.0 * (w.min_speed - base / steep)      # hier treffen sich beide
	if speed < bend:
		return steep * speed * speed / (2.0 * bend)
	return (speed - w.min_speed) * steep + base


## true, wenn getroffen
func _cut(attacker: Fighter, victim: Fighter, t: float, dt: float) -> bool:
	var w := attacker.weapon
	if attacker.bash or attacker.no_damage > 0.0 or attacker.carry < 0.3 or attacker.tip_speed / w.speed < TOUCH_SPEED:
		return false
	# Derselbe Schwung zählt nur dann noch einmal, wenn er deutlich stärker wird.
	var before: float = attacker.locks[victim.id][1] if attacker.locks.has(victim.id) else 0.0
	if before > LIGHT * 2.0 and not w.energy:
		return false
	if w.energy and attacker.blocking() > 0.5:
		return false
	var grip := attacker.prev_grip.lerp(attacker.p[Fighter.GRIP], t)
	var tip := attacker.prev_tip.lerp(attacker.p[Fighter.TIP], t)
	for box: Array in Fighter.HITBOXES:
		var bone: int = box[5]
		if not victim.has_bone(bone) or (bone in Fighter.ARMS and w.sharp < Weapon.CAN_CUT):
			continue
		var from := victim.p[box[0]]
		var to := victim.p[box[1]]
		var c := Geometry3D.get_closest_points_between_segments(grip, tip, from, to)
		if c[0].distance_to(c[1]) > box[2]:
			continue
		var cut := _cut_speed(attacker, grip, tip, c[0], dt) - victim.velocity
		# Das eingestellte Tempo zählt nicht als Wucht, sonst wäre schneller immer besser.
		cut /= w.speed
		if attacker.stab:
			var s := _stab(attacker, victim, box, grip, tip, c, dt)
			if s:
				apply_hit(attacker, victim, s)
				hit.emit(attacker, victim, s)
				return true
			if attacker.reach_aim > 0.5:
				continue
		var speed := cut.length()
		if speed < (ENERGY_SPEED if w.energy else maxf(TOUCH_SPEED, box[6])):
			continue
		if w.energy:
			var e := {"point": c[1], "damage": 80.0, "impulse": cut.limit_length(8.0) * 0.4, "zone": box[4], "bone": bone,
				"power": 99.0, "sever": true, "t": 0.4 if bone == Fighter.NECK else clampf(from.distance_to(c[1]) / from.distance_to(to), 0.0, 1.0),
				"force": 99.0, "pierce": false}
			apply_hit(attacker, victim, e)
			hit.emit(attacker, victim, e)
			return true
		var raw := strength(speed, w) * attacker.carry
		if attacker.blocking() > 0.02:
			raw *= BLOCK_SWING
		if raw < 0.15 or raw < before * 1.5 + (1.0 if before > 0.0 else 0.0):
			continue
		var force := raw
		raw -= before
		var power := raw * w.sharp if w.sharp >= Weapon.CAN_CUT and raw > LIGHT else 0.0
		power *= Fighter.ARMOR[victim.armor]
		var damage: float = raw * box[3] * Fighter.ARMOR[victim.armor]
		var h := {
			"point": c[1], "damage": damage, "impulse": cut * sqrt(w.impact) * w.knock, "zone": box[4],
			"bone": bone, "power": power, "sever": power > 0.0 and victim.would_sever(bone, power, damage),
			"t": 0.4 if bone == Fighter.NECK else clampf(from.distance_to(c[1]) / from.distance_to(to), 0.0, 1.0),
			"force": force, "pierce": false}
		if w.sharp < Weapon.CAN_CUT:
			attacker.sword = attacker.prev_sword.lerp(attacker.sword, t)   # nicht hineinrutschen
		apply_hit(attacker, victim, h)
		hit.emit(attacker, victim, h)
		return true
	return false


## Stumpfe Waffen gehen auch ohne neuen Treffer nicht durch einen Körper hindurch.
func _press(attacker: Fighter, victim: Fighter, t: float) -> void:
	if attacker.weapon.sharp >= Weapon.CAN_CUT or attacker.stab or attacker.stuck \
			or not victim.alive or attacker.pulling_back() or attacker.blocking() > 0.0 or attacker.sword_vel.length() < 0.5:
		return
	var grip := attacker.prev_grip.lerp(attacker.p[Fighter.GRIP], t)
	var tip := attacker.prev_tip.lerp(attacker.p[Fighter.TIP], t)
	# Könnte die Waffe noch treffen, zählt nur der echte Körper, damit das
	# Hängenbleiben dem Treffer nicht zuvorkommt.
	var can_hit := attacker.no_damage <= 0.0 and attacker.carry >= 0.3 and not attacker.locks.has(victim.id) \
			and attacker.tip_speed / attacker.weapon.speed >= TOUCH_SPEED
	for box: Array in (victim.solid().slice(0, 2) if can_hit else victim.solid()):
		var c := Geometry3D.get_closest_points_between_segments(grip, tip, box[0], box[1])
		if c[0].distance_to(c[1]) > box[2]:
			continue
		# Nur wenn sich die Waffe in den Körper hinein bewegt
		var along := clampf(c[0].distance_to(grip) / attacker.weapon.length, 0.0, 1.0)
		var step := (attacker.p[Fighter.GRIP] - attacker.prev_grip).lerp(attacker.p[Fighter.TIP] - attacker.prev_tip, along)
		if step.dot(c[1] - c[0]) > 0.0:
			attacker.sword = attacker.prev_sword.lerp(attacker.sword, t)
			attacker.stick(victim)
			return


## Stich: Es zählt nur die Bewegung in Richtung der Spitze. Trennt nichts ab.
func _stab(attacker: Fighter, victim: Fighter, box: Array, grip: Vector3, tip: Vector3,
		c: PackedVector3Array, dt: float) -> Dictionary:
	if box[5] in Fighter.ARMS:
		return {}
	var w := attacker.weapon
	var blade := (tip - grip).normalized()
	var now := (_speed_at(attacker, c[0].distance_to(grip), dt) - victim.velocity).dot(blade) / w.speed
	if now < 1.0:
		return {}
	# Es zählt das höchste Tempo des Stichs plus der Ausfallschritt,
	# damit der Schaden nicht vom zufälligen Moment der Berührung abhängt.
	var speed := attacker.thrust_peak + (attacker.velocity - victim.velocity).dot(blade)
	if speed < STAB_MIN_SPEED + 0.5:
		return {}
	# Steckt die Spitze schon am Gegner, zählt der Stich erst, wenn er Schwung hat.
	if speed < 5.0 and attacker.reach_aim - attacker.thrust > 0.4:
		return {}
	var pointed := 1.0 if w.sharp >= Weapon.CAN_CUT else 0.35
	var damage: float = ((speed - STAB_MIN_SPEED) * STAB_DAMAGE * sqrt(w.impact) * pointed + 3.0) * box[3] * attacker.carry * Fighter.ARMOR[victim.armor]
	if w.energy:
		damage = maxf(damage, 120.0)
	# Scharfe Spitzen dringen ein, statt den Gegner wegzustoßen.
	var pierce := w.sharp >= Weapon.CAN_CUT and damage > 6.0
	return {"point": c[1], "damage": damage, "impulse": blade * speed * (0.15 if pierce else 1.2), "zone": box[4],
		"bone": box[5], "power": 0.0, "sever": false, "t": 0.5, "force": 99.0, "pierce": pierce}


## Schneidet jemanden, der auf der Klinge steckt, zur Seite frei.
func slice(attacker: Fighter, way: Vector3) -> void:
	var victim := attacker.skewered
	if victim == null or victim.alive:
		return
	var k := victim.body.find_bone(attacker._skewer_bone)
	var s: Array = victim.body.segs[k]
	var h := {"point": (victim.body.pts[s[0]] + victim.body.pts[s[1]]) * 0.5, "damage": 0.0, "impulse": way * 9.0,
		"zone": "Leiche", "bone": k, "power": 0.0, "sever": true, "t": 0.5, "force": 99.0, "pierce": false}
	attacker.unskewer()
	apply_hit(attacker, victim, h)
	hit.emit(attacker, victim, h)


## Kommt gleich eine Klinge an? Liefert die passende Deckung oder INF.
static func threat(f: Fighter, foe: Fighter, ahead := 0.12) -> Vector2:
	if not foe.alive or foe.tip_speed < 3.0 or foe.pos.distance_to(f.pos) > 4.5:
		return Vector2.INF
	if foe.stab:
		# Stich: gedeckt wird dort, wo die Spitze durch die Deckung käme.
		var blade := (foe.p[Fighter.TIP] - foe.p[Fighter.GRIP]).normalized()
		var facing := -blade.dot(f.forward())
		if foe.reach_aim < 0.5 or facing < 0.4:
			return Vector2.INF
		var way := (foe.p[Fighter.TIP] - f.p[Fighter.CHEST]).dot(f.forward()) - 0.4
		var at := foe.p[Fighter.TIP] + blade * maxf(way, 0.0) / facing
		return f.cover_angles(at) if at.distance_to(f.p[Fighter.CHEST]) < 1.1 else Vector2.INF
	var ticks := ahead * Engine.physics_ticks_per_second
	var grip := foe.p[Fighter.GRIP] + (foe.p[Fighter.GRIP] - foe.prev_grip) * ticks
	var tip := foe.p[Fighter.TIP] + (foe.p[Fighter.TIP] - foe.prev_tip) * ticks
	var c := Geometry3D.get_closest_points_between_segments(grip, tip, f.p[Fighter.PELVIS], f.p[Fighter.HEAD])
	var now := Geometry3D.get_closest_points_between_segments(foe.p[Fighter.GRIP], foe.p[Fighter.TIP],
			f.p[Fighter.PELVIS], f.p[Fighter.HEAD])
	var near := c[0].distance_to(c[1])
	if near > 0.8 or near > now[0].distance_to(now[1]):
		return Vector2.INF
	# Gedeckt wird dort, wo die Klinge jetzt herkommt.
	return f.cover_angles(now[0].lerp(c[0], 0.5))


## Auch Besiegte lassen sich noch zerteilen.
func _cut_corpse(attacker: Fighter, victim: Fighter, dt: float) -> void:
	if attacker.locks.has(victim.id) or attacker.tip_speed / attacker.weapon.speed < attacker.weapon.min_speed + 2.0:
		return
	var steps := _steps(attacker.tip_speed * dt)
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var grip := attacker.prev_grip.lerp(attacker.p[Fighter.GRIP], t)
		var tip := attacker.prev_tip.lerp(attacker.p[Fighter.TIP], t)
		for k in victim.body.segs.size():
			var s: Array = victim.body.segs[k]
			if s[3] in [2, 3]:
				continue        # Schulter- und Hüftbalken
			var from := victim.body.pts[s[0]]
			var to := victim.body.pts[s[1]]
			var c := Geometry3D.get_closest_points_between_segments(grip, tip, from, to)
			if c[0].distance_to(c[1]) > s[2] + 0.02:
				continue
			var cut := _cut_speed(attacker, grip, tip, c[0], dt) / attacker.weapon.speed
			if cut.length() < attacker.weapon.min_speed + 2.0:
				continue
			var h := {"point": c[1], "damage": 0.0, "impulse": cut, "zone": "Leiche", "bone": k,
				"power": 0.0, "sever": true, "t": from.distance_to(c[1]) / maxf(from.distance_to(to), 0.01),
				"force": 99.0, "pierce": false}
			apply_hit(attacker, victim, h)
			hit.emit(attacker, victim, h)
			return


## Wirkung eines Treffers, läuft bei allen Spielern gleich.
static func apply_hit(attacker: Fighter, victim: Fighter, h: Dictionary) -> void:
	if attacker and h.zone != "Schrot":
		attacker.locks[victim.id] = [0.35, h.force]
		if h.zone != "Leiche" and not h.pierce:
			# Scharfe Klingen gehen fast ungebremst durch, stumpfe bleiben hängen.
			var keep := attacker.weapon.keep if h.force > LIGHT else 1.0
			attacker.carry *= keep
			attacker.carry_time = 0.3
			if attacker.weapon.sharp < Weapon.CAN_CUT and not attacker.stab:
				attacker.stick(victim)
			else:
				attacker.sword_vel *= keep
			attacker.thrust_vel *= lerpf(0.3, 0.8, keep)
	if victim.alive:
		if h.zone != "Leiche":
			victim.take_hit(h.damage, h.impulse, h.bone, h.t, h.power, h.sever)
			if attacker and h.pierce:
				attacker.skewer(victim, h.bone, h.point)
	elif h.zone == "Leiche" and h.bone < victim.body.segs.size():
		if not victim.body.cut(h.bone, h.t, h.impulse):
			victim.body.push(h.bone, h.impulse)


## Nur die Bewegung quer zur Klinge schneidet (Stiche kommen später).
func _cut_speed(f: Fighter, grip: Vector3, tip: Vector3, at: Vector3, dt: float) -> Vector3:
	var v := _speed_at(f, at.distance_to(grip), dt)
	var blade := (tip - grip).normalized()
	return v - blade * v.dot(blade)


## Geschwindigkeit der Klinge in einem Abstand vom Griff
func _speed_at(f: Fighter, along: float, dt: float) -> Vector3:
	var vg := (f.p[Fighter.GRIP] - f.prev_grip) / dt
	var vt := (f.p[Fighter.TIP] - f.prev_tip) / dt
	return vg.lerp(vt, clampf(along / f.weapon.length, 0.0, 1.0))
