class_name Fighter
extends Node3D
## Ein Strichmännchen mit Schwert.
##
## Ein "Brain" (Spieler, KI, später Netzwerk) füllt nur die Steuerwerte
## move, aim, turn und focus. Alles andere berechnet der Fighter selbst.

signal died(fighter: Fighter)

# --- Stellschrauben fürs Spielgefühl ---------------------------------------
const WALK_SPEED := 2.9         ## m/s
const SPRINT := 1.5             ## Faktor beim Rennen (Umschalt)
const ARMOR := [1.0, 0.65, 0.4] ## so viel Schaden kommt durch: keine, leichte, schwere Rüstung
const WALK_ACCEL := 11.0        ## höher = direkter, niedriger = träger
const SWORD_PULL := 95.0        ## wie stark das Schwert der Maus folgt
const SWORD_DAMP := 13.0        ## höher = weniger Nachschwingen
const SWORD_MAX_ACCEL := 115.0  ## niedriger = schwereres Schwert
const THRUST_PULL := 400.0      ## Feder für das Vor und Zurück beim Stechen
const THRUST_DAMP := 28.0
const THRUST_SPEED := 9.0       ## Obergrenze (Anteil der Armlänge pro Sekunde)
const REACH_MIN := -0.05        ## Abstand der Hand vom Körper beim Stechen
const REACH_MAX := 0.72
const DRIVE_BACK := 0.1         ## so weit geht der Oberkörper beim Ausholen zurück (m)
const DRIVE := 0.42             ## und so weit beim Zustoßen nach vorne
const LUNGE_STEP := 0.55        ## Ausfallschritt des vorderen Fußes (m)
const REACH_NEAR := 0.3         ## Handabstand in der nahen Haltung
const REACH_FAR := 0.5          ## und in der ausgestreckten
const FAR_LEAN := 0.1           ## ausgestreckt geht der Oberkörper etwas mit
const BLOCK_NEAR := 0.7         ## Rückstoß beim Parieren, nah am Körper
const BLOCK_FIRM := 0.4         ## und in der Blockhaltung
const COVER_WIDE := 0.34        ## so weit lässt sich der Block zur Seite schieben (m)
const COVER_UP := 0.5
const COVER_DOWN := 0.6
const BASH_TIME := 0.2          ## Wegstoß aus dem Block: so lange nach vorne (s)
const BASH_PAUSE := 0.5         ## frühestens so schnell wieder (s)
const BASH_STEP := 2.6          ## Schritt nach vorne (m/s)
const HANG_TIME := 0.6          ## so lange bleibt jemand höchstens auf der Klinge
const BLOCK_FAR := 1.35         ## und ausgestreckt
const YAW_LIMIT := 2.0          ## wie weit das Schwert zur Seite reicht (rad)
const PITCH_MIN := -0.75
const PITCH_MAX := 1.35
const LEAN_PULL := 70.0         ## wie schnell sich der Körper wieder aufrichtet
const LEAN_DAMP := 7.0          ## niedriger = mehr Torkeln
const MAX_HP := 100.0           ## Spieler, Gegner siehe Tab-Menü
const ONE_ARM := 0.6            ## Kraft mit nur einem Arm
const ARM_LIMIT := 22.0         ## so viel Schnittwirkung hält ein Arm aus
const LEG_LIMIT := 30.0
const THRUST_POWER := 0.54      ## Umrechnung vom Tempo der Streckung in Wucht
const DEADLY_CUT := 12.0        ## ab hier trennt ein tödlicher Schlag ab
# ---------------------------------------------------------------------------

enum {PELVIS, CHEST, HEAD, SH_L, EL_L, HA_L, SH_R, EL_R, HA_R,
	HI_L, KN_L, FO_L, HI_R, KN_R, FO_R, GRIP, TIP, COUNT}

## Sichtbare Knochen: von, bis, Dicke
const BONES := [
	[PELVIS, CHEST, 0.075], [CHEST, HEAD, 0.045],
	[SH_L, SH_R, 0.05], [HI_L, HI_R, 0.05],
	[SH_L, EL_L, 0.042], [EL_L, HA_L, 0.038],
	[SH_R, EL_R, 0.042], [EL_R, HA_R, 0.038],
	[HI_L, KN_L, 0.052], [KN_L, FO_L, 0.045],
	[HI_R, KN_R, 0.052], [KN_R, FO_R, 0.045],
]
const TORSO := 0
const NECK := 1
const ARMS := [4, 5, 6, 7]
## Trefferzonen: von, bis, Radius, Schadensfaktor, Name, Knochen, Mindesttempo.
## Arme zählen nur bei kräftigen Schlägen mit scharfen Waffen, sonst bliebe alles
## an den Händen hängen.
const HITBOXES := [
	[HEAD, HEAD, 0.15, 1.7, "Kopf", NECK, 0.0],
	[PELVIS, CHEST, 0.14, 1.0, "Rumpf", TORSO, 0.0],
	[HI_L, KN_L, 0.08, 0.6, "Bein", 8, 0.0], [KN_L, FO_L, 0.07, 0.5, "Bein", 9, 0.0],
	[HI_R, KN_R, 0.08, 0.6, "Bein", 10, 0.0], [KN_R, FO_R, 0.07, 0.5, "Bein", 11, 0.0],
	[SH_L, EL_L, 0.06, 0.5, "Arm", 4, 7.5], [EL_L, HA_L, 0.05, 0.4, "Arm", 5, 7.5],
	[SH_R, EL_R, 0.06, 0.5, "Arm", 6, 7.5], [EL_R, HA_R, 0.05, 0.4, "Arm", 7, 7.5],
]
## Skelett für das Umfallen
const TREE := [
	[PELVIS, CHEST], [CHEST, HEAD], [CHEST, SH_L], [CHEST, SH_R], [PELVIS, HI_L], [PELVIS, HI_R],
	[SH_L, EL_L], [EL_L, HA_L], [SH_R, EL_R], [EL_R, HA_R],
	[HI_L, KN_L], [KN_L, FO_L], [HI_R, KN_R], [KN_R, FO_R],
]
## Zusätzliche Streben, damit der Rumpf nicht zusammenklappt
const BRACES := [
	[PELVIS, HEAD], [SH_L, SH_R], [HI_L, HI_R], [SH_L, HI_L], [SH_R, HI_R],
	[SH_L, HI_R], [SH_R, HI_L], [HEAD, SH_L], [HEAD, SH_R],
]
const NET_SIZE := 25            ## Zahlen pro Figur in einer Netzwerknachricht

# Netzwerk
var id := 0                     ## Spieler: Verbindungsnummer, Gegner: negativ
var remote := false             ## wird auf einem anderen PC gesteuert
var wait_event := 0             ## siehe net_apply
var _fix_pos := Vector3.ZERO
var _fix_yaw := 0.0
var _fix_sword := Vector2.ZERO

# Steuerwerte (vom Brain gesetzt)
var brain: RefCounted
var move := Vector2.ZERO        ## x = rechts, y = vorwärts
var aim := Vector2(0.4, 0.6)    ## Zielwinkel der Schwertspitze (rechts, hoch)
var sprint := false             ## rennt
var stab := false               ## Stich läuft
var extend := false             ## Angriffshaltung: Waffe weiter draußen
var block := false              ## Blockhaltung: Waffe quer vor dem Körper
var reverse := false            ## kurze Waffe mit der Klinge nach unten
var assist := Vector2.ZERO      ## Hilfe beim Decken, kommt zur Maus dazu
var reach_aim := 0.3            ## Stich: gewünschte Streckung (0 bis 1)
var boost := 1.0                ## Kraft eines aufgeladenen Schlags
var turn_speed := 1.0
var turn := 0.0                 ## zusätzliche Drehung in diesem Tick (rad)
var focus: Fighter = null       ## Gegner, den die Figur ansieht
var look := Vector3.INF         ## fester Blickpunkt, geht vor focus
var target: Fighter = null      ## zuletzt gewählter Gegner

# Zustand
var team := 0
var armor := 0:                 ## Rüstung, siehe ARMOR
	set(v):
		if v != armor:
			armor = clampi(v, 0, ARMOR.size() - 1)
			_shine()
var color := Color.WHITE
var hp := MAX_HP
var max_hp := MAX_HP
var weapon := Weapon.preset("Schwert")
var cuts := {}                  ## abgetrennte Arme: Knochen -> Stelle (0 bis 1)
var wounds := {}                ## gesammelte Schnittwirkung je Knochen
var body: Ragdoll = null        ## nach dem Tod
var alive := true
var pos := Vector3.ZERO         ## Standpunkt auf dem Boden
var yaw := 0.0
var velocity := Vector3.ZERO
var sword := Vector2(0.4, 0.6)  ## tatsächliche Winkel der Klinge
var sword_vel := Vector2.ZERO
var thrust := 0.3               ## tatsächliche Streckung beim Stechen
var thrust_vel := 0.0
var thrust_peak := 0.0          ## höchstes Tempo dieses Stichs (m/s, ohne eingestelltes Tempo)
var lean := Vector3.ZERO        ## Auslenkung des Oberkörpers
var lean_vel := Vector3.ZERO
var stun := 0.0                 ## Sekunden mit wenig Kontrolle
var no_damage := 0.0            ## nach einem Schwertkontakt kurz harmlos
var locks := {}                 ## wen dieser Schwung schon getroffen hat -> [Restzeit, Stärke]
var carry := 1.0                ## Wucht, die der Schwung noch hat
var carry_time := 0.0
var p := PackedVector3Array()   ## alle Körperpunkte in Weltkoordinaten
var prev_grip := Vector3.ZERO
var prev_tip := Vector3.ZERO
var tip_speed := 0.0

var _hand_aim := Vector2(0.4, 0.6)
var prev_sword := Vector2.ZERO
var _prev_thrust := 0.3
var stuck: Fighter = null       ## stumpfe Waffe hängt an diesem Körper
var _stuck_at := Vector2.ZERO   ## Winkel der Klinge beim Aufprall
var _stuck_way := Vector2.ZERO  ## Schlagrichtung, dort geht es nicht weiter
var _stuck_time := 0.0
var cock := false               ## holt sichtbar aus: Waffe weit zurück, Körper dreht mit
var _cock := 0.0
var lefty := false              ## Waffe in der linken Hand (Block auf der linken Seite)
var _left := 0.0
var parried := 0.0              ## der eigene Stich wurde gerade weggelenkt (s)
var _parry_way := Vector2.ZERO
var bash := false               ## stößt gerade aus dem Block nach vorne
var bashed: Array[int] = []     ## wen dieser Stoß schon erwischt hat
var _bash_time := 99.0          ## seit dem letzten Stoß
var _bash := 0.0                ## weicher Übergang
var touching := {}              ## Waffe an Waffe mit wem -> letzter Kontakt (age)
var age := 0.0                  ## Spielzeit dieser Figur (s)
var exposed := 0.0              ## Deckung aufgebrochen (s), nur Gegner
var pinned := 0.0               ## steckt gerade auf einer Klinge (s)
var skewered: Fighter = null    ## wer auf der eigenen Klinge steckt
var _skewer_at := Vector3.ZERO
var _skewer_bone := 0
var _skewer_time := 0.0
var _bleeds: Array[Array] = []  ## Stichwunden: [Knochen, Partikel]
var _block := 0.0               ## weicher Übergang in die Blockhaltung
var _rev := 0.0
var _out := 0.0                 ## weicher Übergang: 0 = nah, 1 = ausgestreckt
var _rest_chest := Vector3.ZERO ## Brust ohne die Bewegung des Stichs
var _lunged := false
var _stance := 0.0              ## weicher Übergang: 0 = Hieb, 1 = Stich
var _feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _step_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _step_t: Array[float] = [1.0, 1.0]
var _pieces: Array[Ragdoll] = []   ## abgetrennte Arme, solange die Figur lebt
var _bones: Array[MeshInstance3D] = []
var _stumps := {}               ## Knochen -> [Wundfläche, Partikel]
var _head: MeshInstance3D
var _weapon_mesh: Node3D
var _trail: Trail
var _material: StandardMaterial3D
var _flash := 0.0


func setup(start: Vector3, start_yaw: float, new_team: int, new_color: Color) -> void:
	pos = start
	yaw = start_yaw
	team = new_team
	color = new_color
	p.resize(COUNT)
	for i in 2:
		_feet[i] = _foot_home(i)
	_build_meshes()
	_pose()
	prev_grip = p[GRIP]
	prev_tip = p[TIP]
	_draw()


func right() -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw))


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


## Blickrichtung aus Schwertwinkeln (x = nach rechts, y = nach oben)
func direction(angles: Vector2) -> Vector3:
	var flat := right() * sin(angles.x) + forward() * cos(angles.x)
	return flat * cos(angles.y) + Vector3.UP * sin(angles.y)


func tick(dt: float) -> void:
	_flash = maxf(_flash - dt * 5.0, 0.0)
	if alive:
		_tick_alive(dt)
	else:
		body.tick(dt)
	for piece in _pieces:
		piece.tick(dt)
	if alive and _trail and _trail.visible:
		_trail.add(p[GRIP], p[TIP], tip_speed * (1.8 if weapon.sharp < Weapon.CAN_CUT else 1.0), dt)


## Bewegt wird im Physiktakt, gezeichnet nur einmal pro Bild.
func _process(_dt: float) -> void:
	if not alive:
		return
	_draw()
	_trail.visible = team == 0 or Settings.value("schweif_gegner")
	if _trail.visible:
		_trail.rebuild(weapon.sharp < Weapon.CAN_CUT)


func _tick_alive(dt: float) -> void:
	stun = maxf(stun - dt, 0.0)
	no_damage = maxf(no_damage - dt, 0.0)
	exposed = maxf(exposed - dt, 0.0)
	pinned = maxf(pinned - dt, 0.0)
	parried = maxf(parried - dt, 0.0)
	_bash_time += dt
	age += dt
	if not remote and _bash_time > BASH_TIME:
		bash = false
	_bash = move_toward(_bash, 1.0 if bash else 0.0, dt * (12.0 if bash else 5.0))
	for who: int in locks.keys():
		locks[who][0] -= dt
		if locks[who][0] <= 0.0:
			locks.erase(who)
	carry_time -= dt
	if carry_time <= 0.0:
		carry = 1.0
	var control := 0.3 if stun > 0.0 else 1.0

	# Drehen: automatisch zum Gegner oder frei per Maus
	yaw += turn
	turn = 0.0
	if look.is_finite() or (focus and focus.alive):
		var to := (look if look.is_finite() else focus.pos) - pos
		var diff := angle_difference(yaw, atan2(-to.x, -to.z))
		yaw += clampf(diff * 8.0, -4.5, 4.5) * turn_speed * control * dt

	if remote:
		_net_correct(dt)

	# Laufen, rückwärts etwas langsamer
	var wish := (right() * move.x + forward() * move.y).limit_length(1.0) * WALK_SPEED
	if sprint and not block and not stab:
		wish *= SPRINT
	if move.y < 0.0:
		wish *= 0.75
	velocity = velocity.lerp(wish * control, 1.0 - exp(-WALK_ACCEL * control * dt))
	if pinned > 0.0:
		velocity = Vector3.ZERO
	pos += velocity * dt

	# Schwert: eine träge Feder zieht die Klinge zur Maus
	prev_sword = sword
	aim.x = clampf(aim.x, -YAW_LIMIT, YAW_LIMIT)
	aim.y = clampf(aim.y, PITCH_MIN, PITCH_MAX)
	if cuts:
		control *= ONE_ARM
	if exposed > 0.0:
		control *= 0.6
	var goal := aim + assist
	if parried > 0.0:
		goal = sword + _parry_way * 0.5
	var acc := (goal - sword) * SWORD_PULL * weapon.pull * boost * boost * control \
			- sword_vel * SWORD_DAMP * weapon.damp * boost
	sword_vel = (sword_vel + acc.limit_length(SWORD_MAX_ACCEL * weapon.accel * boost * boost) * dt).limit_length(weapon.max_speed * boost)
	_tick_thrust(dt, control)
	_hand_aim = _hand_aim.lerp(goal, 1.0 - exp(-9.0 * weapon.speed * boost * dt))
	sword += sword_vel * dt
	_tick_stuck(dt)
	sword.x = clampf(sword.x, -YAW_LIMIT - 0.2, YAW_LIMIT + 0.2)
	# Lange Waffen stoßen am Boden an
	var ground_pitch := asin(clampf((0.04 - p[GRIP].y) / weapon.length, -1.0, 1.0))
	var lowest := maxf(PITCH_MIN - 0.1, ground_pitch)
	if _block > 0.0:
		lowest = PITCH_MIN - 0.1    # die Blockhaltung achtet selbst auf den Boden
	if sword.y < lowest:
		sword_vel.y = maxf(sword_vel.y, 0.0)
	sword.y = clampf(sword.y, lowest, PITCH_MAX + 0.1)

	# Oberkörper: wackelt bei Treffern, geht mit Schritt und Schwung mit
	var swing := right() * sword_vel.x * lerpf(0.012, 0.02, _out)
	var lean_goal := velocity * 0.03 + swing
	lean_vel += ((lean_goal - lean) * LEAN_PULL - lean_vel * LEAN_DAMP) * dt
	lean = (lean + lean_vel * dt).limit_length(0.5)

	_tick_feet(dt)
	prev_grip = p[GRIP]
	prev_tip = p[TIP]
	_pose()
	_tick_skewer(dt)
	tip_speed = (p[TIP] - prev_tip).length() / dt


# --- Netzwerk ----------------------------------------------------------------

func net_state() -> PackedFloat32Array:
	return PackedFloat32Array([pos.x, pos.z, yaw, velocity.x, velocity.z, move.x, move.y,
			aim.x + assist.x, aim.y + assist.y, sword.x, sword.y, sword_vel.x, sword_vel.y,
			thrust, thrust_vel, reach_aim, 1.0 if stab else 0.0, boost, 1.0 if extend else 0.0,
			1.0 if block else 0.0, 1.0 if reverse else 0.0,
			1.0 if bash else 0.0,
			1.0 if cock else 0.0,
			1.0 if sprint else 0.0, float(armor)])


## Übernimmt den Zustand von einem anderen PC. Die Figur wird hier mit denselben
## Regeln weitergerechnet und nur sanft zum gemeldeten Zustand gezogen.
## current = false: Der Host kennt meine letzte Parade noch nicht, dann zählt
## nur die Eingabe, sonst würde der Rückstoß wieder aufgehoben.
func net_apply(d: PackedFloat32Array, current: bool) -> void:
	move = Vector2(d[5], d[6]).limit_length(1.5)
	aim = Vector2(d[7], d[8])
	reach_aim = clampf(d[15], 0.0, 1.0)
	stab = d[16] > 0.5
	boost = clampf(d[17], 1.0, 2.0)
	extend = d[18] > 0.5
	block = d[19] > 0.5
	reverse = d[20] > 0.5
	if d[21] > 0.5 and not bash:
		bashed.clear()
	bash = d[21] > 0.5
	cock = d[22] > 0.5
	sprint = d[23] > 0.5
	armor = int(d[24])
	_fix_yaw = angle_difference(yaw, d[2])
	if not current:
		_fix_pos = Vector3.ZERO
		_fix_sword = Vector2.ZERO
		return
	_fix_pos = Vector3(d[0], 0, d[1]) - pos
	if _fix_pos.length() > 2.0:
		pos += _fix_pos
		_fix_pos = Vector3.ZERO
	velocity = velocity.lerp(Vector3(d[3], 0, d[4]).limit_length(8.0), 0.5)
	_fix_sword = (Vector2(d[9], d[10]) - sword).limit_length(1.5)
	sword_vel = sword_vel.lerp(Vector2(d[11], d[12]).limit_length(weapon.max_speed * boost), 0.5)
	thrust = lerpf(thrust, clampf(d[13], 0.0, 1.0), 0.5)
	thrust_vel = lerpf(thrust_vel, clampf(d[14], -60.0, 60.0), 0.5)


func _net_correct(dt: float) -> void:
	var k := 1.0 - exp(-15.0 * dt)
	pos += _fix_pos * k
	yaw += _fix_yaw * k
	sword += _fix_sword * k
	_fix_pos *= 1.0 - k
	_fix_yaw *= 1.0 - k
	_fix_sword *= 1.0 - k


# --- Körper ------------------------------------------------------------------

func _foot_home(i: int) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	# leichte Schrittstellung: linker Fuß vorne
	return pos + right() * side * 0.16 - forward() * side * 0.13


func _tick_feet(dt: float) -> void:
	# Beim Zustoßen setzt der rechte Fuß sofort und schnell nach vorne.
	var lunging := stab and reach_aim > 0.5
	if lunging and not _lunged:
		_step_from[1] = _feet[1]
		_step_t[1] = 0.0
	_lunged = lunging
	for i in 2:
		var home := _foot_home(i) + velocity * 0.13 + lean * Vector3(0.6, 0, 0.6)
		if i == 1:
			home += _flat_aim() * LUNGE_STEP * (1.0 if lunging else maxf(_drive(), 0.0))
		if i == 1:
			home += forward() * 0.45 * _bash
		if _step_t[i] < 1.0:
			_step_t[i] = minf(_step_t[i] + dt / (0.09 if lunging and i == 1 else 0.17), 1.0)
			var t := _step_t[i]
			_feet[i] = _step_from[i].lerp(home, t)
			_feet[i].y = sin(t * PI) * 0.12
		elif _step_t[1 - i] >= 1.0 and _feet[i].distance_to(home) > 0.2 \
				and _feet[i].distance_to(home) >= _feet[1 - i].distance_to(_foot_home(1 - i) + velocity * 0.13):
			_step_from[i] = _feet[i]
			_step_t[i] = 0.0


func _pose() -> void:
	# Die Hände eilen der Klinge leicht voraus, dadurch wirkt sie schwer.
	var hand_angles := sword.lerp(_hand_aim, 0.3)
	hand_angles.x *= 1.0 + 0.35 * _cock * (1.0 - _stance)
	var hand_dir := _hand_direction(hand_angles, sword)
	var reach := _reach(clampf(sword_vel.length() * 0.018, 0.0, 0.16), thrust, _stance)
	var drive := _drive()
	var push := _flat_aim() * (drive * (DRIVE if drive > 0.0 else DRIVE_BACK)) \
			+ forward() * FAR_LEAN * _out * (1.0 - _stance) + forward() * 0.28 * _bash \
			+ _cock_lean() * _cock

	var spread := (_feet[0] - _feet[1]).length()
	var pelvis_y := 0.9 - clampf(spread - 0.3, 0.0, 0.6) * 0.15 - lean.length() * 0.12 - maxf(drive, 0.0) * 0.07 \
			- maxf(-_cover_y(sword), 0.0) * 0.2 * _block     # tief decken: in die Knie
	p[PELVIS] = pos + lean * 0.25 + Vector3.UP * pelvis_y
	_rest_chest = p[PELVIS] + Vector3.UP * (0.52 - lean.length() * 0.15) + lean * 0.75
	p[PELVIS] += push * 0.45
	p[CHEST] = _rest_chest + push + Vector3.DOWN * maxf(drive, 0.0) * 0.05
	p[HEAD] = p[CHEST] + Vector3.UP * 0.27 + lean * 0.25 + forward() * 0.03 + push * 0.1

	# Schultern drehen mit dem Schwert mit
	# und beim Stich geht die rechte Schulter erst zurück, dann weit vor.
	var twist := hand_angles.x * lerpf(0.4, 0.6, _out) - drive * (1.05 if drive > 0.0 else 0.5) - _out * (1.0 - _stance) * 0.3 \
			+ _cock * lerpf(hand_angles.x * 0.3, 0.5, _stance)
	var shoulder := right() * cos(twist) - forward() * sin(twist)
	p[SH_L] = p[CHEST] - shoulder * 0.19
	p[SH_R] = p[CHEST] + shoulder * 0.19
	p[HI_L] = p[PELVIS] - right() * 0.1
	p[HI_R] = p[PELVIS] + right() * 0.1

	# Beim Ausholen zeigt die Klinge weit nach hinten.
	var back := 1.0 + 0.45 * _cock * (1.0 - _stance)
	var blade_dir := direction(Vector2(sword.x * back, sword.y * (back if sword.y > 0.0 else 1.0)))
	if _rev > 0.0:
		var down := direction(Vector2(sword.x, 0.65 * sword.y - 1.5))
		blade_dir = blade_dir.lerp(down, _rev * (1.0 - _stance)).normalized()
	reach += lerpf(0.26, 0.34, _long()) * _cock * (1.0 - _stance)
	p[GRIP] = origin() + hand_dir * reach
	if _block > 0.0:
		var cover := cover_at(sword)
		blade_dir = blade_dir.lerp(cover[1], _block).normalized()
		p[GRIP] = p[GRIP].lerp(cover[0], _block)
	p[TIP] = p[GRIP] + blade_dir * weapon.length
	p[HA_R] = p[GRIP]
	p[HA_L] = p[GRIP] - blade_dir * weapon.hand_gap()
	if _long() > 0.5:
		# Speerhaltung: linke Hand vorne. Beim Stich gleitet der Schaft durch sie durch.
		p[HA_L] = p[GRIP] + blade_dir * lerpf(0.42 - 0.2 * _out, -0.3, maxf(drive, 0.0))
	elif weapon.length >= 0.5:
		# Beim Stich lässt die linke Hand los und schwingt zum Ausgleich zurück.
		var away := p[CHEST] - _flat_aim() * 0.42 - right() * 0.28 + Vector3.DOWN * 0.12
		p[HA_L] = p[HA_L].lerp(away, smoothstep(0.1, 0.8, drive))
	if weapon.length < 0.5:
		# Kurze Waffen führt eine Hand, die andere deckt.
		p[HA_L] = p[CHEST] + forward() * 0.3 - right() * 0.14 + Vector3.DOWN * 0.1
	if _block > 0.0 and _long() > 0.5:
		# Lange Waffen hält man beim Blocken mit beiden Händen in der Mitte.
		var middle := p[GRIP] + blade_dir * weapon.length * 0.5
		p[HA_R] = p[HA_R].lerp(middle - blade_dir * 0.2, _block)
		p[HA_L] = p[HA_L].lerp(middle + blade_dir * 0.2, _block)
	if _left > 0.0:
		# Erst greift die linke Hand zu, dann lässt die rechte los.
		var main_hand := p[HA_R]
		var other := p[HA_L]
		if weapon.length < 0.5:
			other = p[CHEST] + forward() * 0.3 + right() * 0.14 + Vector3.DOWN * 0.1
		p[HA_L] = p[HA_L].lerp(main_hand, smoothstep(0.0, 0.5, _left))
		p[HA_R] = main_hand.lerp(other, smoothstep(0.5, 1.0, _left))
	if _block > 0.0 and _long() <= 0.5:
		# Kommt die zweite Hand nicht mehr heran, lässt sie los und deckt die Brust.
		var off := HA_R if _left > 0.5 else HA_L
		var from := p[SH_R] if _left > 0.5 else p[SH_L]
		var rest := p[CHEST] + forward() * 0.3 + right() * (0.14 if _left > 0.5 else -0.14) + Vector3.DOWN * 0.1
		p[off] = p[off].lerp(rest, smoothstep(0.6, 0.7, p[off].distance_to(from)) * _block)
	if lost_arm(true):
		p[HA_L] = p[GRIP]
		p[HA_R] = p[SH_R] + Vector3.DOWN * 0.55 + lean * 0.3
	elif lost_arm(false):
		p[HA_L] = p[SH_L] + Vector3.DOWN * 0.55 + lean * 0.3

	var elbow_pole := Vector3.DOWN - forward() * 0.3
	p[EL_L] = _joint(p[SH_L], p[HA_L], 0.3, 0.3, elbow_pole - right() * 0.6)
	p[EL_R] = _joint(p[SH_R], p[HA_R], 0.3, 0.3, elbow_pole + right() * 0.6)
	p[FO_L] = _feet[0] + Vector3.UP * 0.05
	p[FO_R] = _feet[1] + Vector3.UP * 0.05
	p[KN_L] = _joint(p[HI_L], p[FO_L], 0.45, 0.45, forward() - right() * 0.2)
	p[KN_R] = _joint(p[HI_R], p[FO_R], 0.45, 0.45, forward() + right() * 0.2)


## Beim Hieb bleibt die Hand näher an der Mitte, beim Stich liegt alles in einer Linie.
func _hand_direction(hand: Vector2, blade: Vector2) -> Vector3:
	return direction(Vector2(hand.x * 0.75, hand.y).lerp(blade, _stance))


func _reach(swing: float, extension: float, stance: float) -> float:
	var near := lerpf(REACH_NEAR, -0.05, _long())
	var far := lerpf(REACH_FAR, 0.36, _long())
	return lerpf(lerpf(near + swing, far + swing * 0.4, _out), lerpf(REACH_MIN, REACH_MAX, extension), stance)


## 0 = kurze Waffe, 1 = Speer: wird weiter hinten an der Hüfte geführt
func _long() -> float:
	return clampf((weapon.length - 1.0) / 0.6, 0.0, 1.0)


## Von hier aus wird die Waffe geführt
func origin() -> Vector3:
	return _origin(p[CHEST])


func _origin(chest: Vector3) -> Vector3:
	return chest + Vector3.DOWN * (0.2 + 0.1 * _long()) + right() * 0.2 * _long()


## Körpereinsatz beim Stich: -1 = ausgeholt, 1 = ganz gestreckt
func _drive() -> float:
	return _stance * lerpf(-1.0, 1.0, thrust)


## Stichrichtung am Boden
func _flat_aim() -> Vector3:
	return right() * sin(sword.x) + forward() * cos(sword.x)


## Nach einem Stich, bis die Waffe wieder in der Haltung ist
func pulling_back() -> bool:
	return _stance > 0.0


## Wie stark eine Parade die eigene Klinge wegstößt
func block_push() -> float:
	return lerpf(lerpf(lerpf(BLOCK_NEAR, BLOCK_FAR, _out), BLOCK_FIRM * (1.0 - 0.6 * _bash), _block), 1.0, _stance)


## Zielpunkt der Maus: dort wäre die Spitze in der jetzigen Haltung.
func tip_at(angles: Vector2) -> Vector3:
	if block:
		return cover_at(angles)[2]
	var hand := direction(Vector2(angles.x * 0.75, angles.y))
	return _origin(_rest_chest) + hand * _reach(0.1, 0.0, 0.0) + direction(angles) * weapon.length


# --- Blockhaltung --------------------------------------------------------------
# Eine Regel für alle Nahkampfwaffen: Die Waffe steht quer vor dem Körper, die
# Maus schiebt sie dahin, wo gedeckt werden soll. Seitlich steht sie aufrecht,
# oben und unten liegt sie waagerecht. Die Länge ergibt die gedeckte Fläche, das
# Gewicht die Standfestigkeit und die Trägheit.

func _cover_y(angles: Vector2) -> float:
	return clampf((angles.y - 0.2) / 0.9, -1.0, 1.0)


## [Griff, Richtung, Mitte der Deckung]
func cover_at(angles: Vector2) -> Array:
	var u := clampf(angles.x / 1.2, -1.0, 1.0)
	var v := _cover_y(angles)
	var middle := _cover_middle() + right() * u * COVER_WIDE + forward() * (0.45 + 0.42 * _bash) \
			+ Vector3.UP * (v * (COVER_UP if v > 0.0 else COVER_DOWN) + 0.16 * _bash * (1.0 - absf(v)))
	# Unten an der Seite hängt die Klinge nach unten, sonst reicht der Arm nicht hin.
	var most := lerpf(70.0, 135.0, smoothstep(0.3, 0.9, absf(u)) * (1.0 - _long())) if v < 0.0 else 70.0
	var tilt := deg_to_rad(15.0 + most * smoothstep(0.0, 1.0, absf(v)))
	var dir := (Vector3.UP * cos(tilt) - right() * sin(tilt) * (1.0 - 2.0 * _left) + forward() * 0.15).normalized()
	var size := weapon.length
	var grip := middle - dir * size * lerpf(0.45, 0.5, _long())
	# So weit, wie die Arme reichen
	var shoulder := _rest_chest + right() * 0.12 * (1.0 - 2.0 * _left) + forward() * 0.45 * _bash
	var hand := grip + dir * (size * 0.5 - 0.2) * _long() - shoulder
	grip += hand.limit_length(0.6) - hand
	grip.y += maxf(0.05 - minf(grip.y, grip.y + dir.y * size), 0.0)
	return [grip, dir, grip + dir * size * lerpf(0.45, 0.5, _long())]


## Links deckt die linke Hand. In der Mitte bleibt die Waffe, wo sie ist.
func _change_hands(dt: float) -> void:
	if lost_arm(true) or lost_arm(false):
		lefty = lost_arm(true) and _block > 0.0
	elif _block <= 0.0 or not block:
		lefty = false
	elif absf(sword.x) > 0.3:
		lefty = sword.x < 0.0
	_left = move_toward(_left, 1.0 if lefty else 0.0, dt * 7.0 * minf(weapon.speed, 1.5))


## Beim Ausholen lehnt sich der Körper von der Schlagrichtung weg.
func _cock_lean() -> Vector3:
	var hieb := right() * clampf(sword.x, -1.0, 1.0) * 0.12 \
			- forward() * 0.1 * clampf(sword.y, 0.0, 1.0) - Vector3.UP * 0.22 * clampf(-sword.y, 0.0, 1.0)
	return hieb.lerp(-_flat_aim() * 0.2, _stance)


## Der eigene Stich wird zur Seite gelenkt, der Schwung trägt einen nach vorne.
func deflect(way: Vector3) -> void:
	_parry_way = Vector2(way.dot(right()), way.y).normalized()
	parried = 0.25
	no_damage = maxf(no_damage, 0.5)
	sword_vel = _parry_way * 9.0
	thrust_vel *= 0.3
	lean_vel += forward() * 1.6
	velocity += forward() * 0.8
	stun = maxf(stun, 0.3)
	if id < 0:
		exposed = maxf(exposed, 1.1)


func _cover_middle() -> Vector3:
	return _rest_chest + Vector3.DOWN * 0.12


## Welche Deckung schützt diesen Punkt?
func cover_angles(point: Vector3) -> Vector2:
	var to := point - _cover_middle()
	var u := clampf(to.dot(right()) / COVER_WIDE, -1.0, 1.0)
	var v := clampf(to.y / (COVER_UP if to.y > 0.0 else COVER_DOWN), -1.0, 1.0)
	return Vector2(u * 1.2, 0.2 + v * 0.9)


func blocking() -> float:
	return _block


## Wegstoß: Waffe und Körper gehen kurz nach vorne.
func start_bash() -> void:
	if _bash_time < BASH_PAUSE or _block < 0.6:
		return
	bash = true
	bashed.clear()
	_bash_time = 0.0
	velocity += forward() * BASH_STEP


# --- Jemand steckt auf der Klinge ---------------------------------------------

func skewer(who: Fighter, bone: int, at: Vector3) -> void:
	unskewer()
	skewered = who
	_skewer_at = at
	_skewer_bone = bone
	_skewer_time = 0.0


func unskewer() -> void:
	if skewered and is_instance_valid(skewered) and skewered.alive:
		skewered.pinned = 0.0
		skewered.stun = maxf(skewered.stun, 0.35)
		skewered.lean_vel -= _flat_aim() * 2.2      # taumelt, wenn die Klinge herausgeht
		skewered.bleed(_skewer_bone)
	skewered = null


## Die Klinge gleitet der Länge nach frei hindurch, zur Seite nimmt sie den Körper mit.
func _tick_skewer(dt: float) -> void:
	if skewered == null:
		return
	_skewer_time += dt
	if not is_instance_valid(skewered) or not stab or _skewer_time > HANG_TIME:
		unskewer()
		return
	var blade := (p[TIP] - p[GRIP]).normalized()
	var along := (_skewer_at - p[GRIP]).dot(blade)
	if along > weapon.length:
		unskewer()
		return
	_skewer_at = p[GRIP] + blade * maxf(along, 0.12)
	var ends := [HEAD, HEAD] if _skewer_bone == NECK else [BONES[_skewer_bone][0], BONES[_skewer_bone][1]]
	if not skewered.alive:
		skewered.body.hold(ends[0], ends[1], _skewer_at)
		return
	skewered.pinned = 0.05
	var c := Geometry3D.get_closest_point_to_segment(_skewer_at, skewered.p[ends[0]], skewered.p[ends[1]])
	if c.distance_to(_skewer_at) > 0.35:
		unskewer()


## Blutende Stichwunde
func bleed(bone: int) -> void:
	_bleeds.append([bone, Parts.bleeder(self)])


## Umrandung beim Umsehen: 0 = keine, 1 = dezent, 2 = gewählt
func outline(level: int, distance: float) -> void:
	var mode := BaseMaterial3D.STENCIL_MODE_OUTLINE if level > 0 else BaseMaterial3D.STENCIL_MODE_DISABLED
	if _material.stencil_mode != mode:
		_material.stencil_mode = mode
	if level > 0:
		_material.stencil_color = Color(1.0, 0.86, 0.25, 1.0) if level == 2 else Color(0.8, 0.72, 0.42, 1.0)
		_material.stencil_outline_thickness = distance * (0.0045 if level == 2 else 0.003)


## Winkel zur Körpermitte des Gegners, ohne Gegner geradeaus
func angles_to_enemy(enemy: Fighter) -> Vector2:
	if enemy == null:
		return Vector2.ZERO
	var angles := angles_to(enemy.p[CHEST] + Vector3.DOWN * 0.18)
	return Vector2(clampf(angles.x, -1.2, 1.2), angles.y)


func angles_to(point: Vector3) -> Vector2:
	var to := point - origin()
	var ahead := to.dot(forward())
	var side := to.dot(right())
	return Vector2(atan2(side, ahead), atan2(to.y, Vector2(side, ahead).length()))


# --- Stumpfe Waffen bleiben am Körper hängen ----------------------------------

## Worauf eine stumpfe Waffe liegen bleibt: Kopf, Rumpf und der Platz, an dem die
## Figur aufrecht steht. Sonst würde sie sich einfach unter der Waffe wegducken.
func solid() -> Array:
	return [[p[HEAD], p[HEAD], 0.15], [p[PELVIS], p[CHEST], 0.14],
		[pos + Vector3.UP * 0.85, pos + Vector3.UP * 1.65, 0.14]]


func touches(who: Fighter, margin: float) -> bool:
	for s: Array in who.solid():
		var c := Geometry3D.get_closest_points_between_segments(p[GRIP], p[TIP], s[0], s[1])
		if c[0].distance_to(c[1]) < s[2] + margin:
			return true
	return false


func stick(who: Fighter) -> void:
	if sword_vel.length() < 0.5:
		return
	stuck = who
	_stuck_at = sword
	_stuck_way = sword_vel.normalized()
	_stuck_time = 0.0
	sword_vel = -_stuck_way * minf(sword_vel.length() * 0.15, 1.5)     # kleiner Rückprall


## Weiter in Schlagrichtung geht es erst, wenn der Körper nicht mehr im Weg ist.
func _tick_stuck(dt: float) -> void:
	if stuck == null:
		return
	_stuck_time += dt
	if not is_instance_valid(stuck) or not stuck.alive or stab \
			or block or (not brain is PlayerBrain and _stuck_time > 0.6) \
			or (_stuck_time > 0.05 and not touches(stuck, 0.06)):
		stuck = null
		return
	var past := (sword - _stuck_at).dot(_stuck_way)
	if past > 0.0:
		sword -= _stuck_way * past
		sword_vel -= _stuck_way * maxf(sword_vel.dot(_stuck_way), 0.0)
	# Der Zielpunkt bleibt auch hier, dann löst schon ein kleiner Zug zurück die Waffe.
	if brain is PlayerBrain:
		aim -= _stuck_way * maxf((aim - _stuck_at).dot(_stuck_way) - 0.2, 0.0)


func _tick_thrust(dt: float, control: float) -> void:
	_stance = move_toward(_stance, 1.0 if stab else 0.0, dt * (11.0 if stab else 6.0))
	_out = move_toward(_out, 1.0 if extend else 0.0, dt * 6.0)
	_block = move_toward(_block, 1.0 if block and not stab else 0.0, dt * 8.0)
	_rev = move_toward(_rev, 1.0 if reverse and weapon.length < 0.5 and not stab else 0.0, dt * 6.0)
	_cock = move_toward(_cock, 1.0 if cock else 0.0, dt * (5.0 if cock else 9.0))
	_change_hands(dt)
	_prev_thrust = thrust
	var s := weapon.speed * boost
	var mass := (0.8 + weapon.weight) / 2.1
	var acc := (reach_aim - thrust) * THRUST_PULL * s * s / mass * control - thrust_vel * THRUST_DAMP * s / sqrt(mass)
	thrust_vel = clampf(thrust_vel + acc * dt, -THRUST_SPEED * s, THRUST_SPEED * s)
	thrust += thrust_vel * dt
	thrust_peak = maxf(thrust_peak, thrust_vel * THRUST_POWER / weapon.speed) if reach_aim > 0.5 else 0.0
	if thrust < 0.0 or thrust > 1.0:
		thrust = clampf(thrust, 0.0, 1.0)
		thrust_vel = 0.0


## Lage von Ellbogen/Knie zwischen zwei Endpunkten
func _joint(a: Vector3, b: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var ab := b - a
	var d := maxf(ab.length(), 0.01)
	if d >= l1 + l2:
		return a.lerp(b, l1 / (l1 + l2))
	var n := ab / d
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var side := (pole - n * pole.dot(n)).normalized()
	return a + n * x + side * sqrt(maxf(l1 * l1 - x * x, 0.0))


## Stoß auf die Klinge. push = Geschwindigkeit in Weltkoordinaten.
func push_sword(push: Vector3) -> void:
	sword = prev_sword
	var yaw_axis := right() * cos(sword.x) - forward() * sin(sword.x)
	var flat := right() * sin(sword.x) + forward() * cos(sword.x)
	var pitch_axis := Vector3.UP * cos(sword.y) - flat * sin(sword.y)
	var kick := Vector2(push.dot(yaw_axis), push.dot(pitch_axis)) / (weapon.length + 0.3)
	if _block > 0.5:
		kick = Vector2(push.dot(right()), push.y) * 1.8
	thrust = _prev_thrust
	thrust_vel += push.dot(direction(sword)) / (REACH_MAX - REACH_MIN) * _stance
	sword_vel = (sword_vel + kick).limit_length(weapon.max_speed)


func lost_arm(right_side: bool) -> bool:
	return (cuts.has(6) or cuts.has(7)) if right_side else (cuts.has(4) or cuts.has(5))


## Ist dieser Knochen (noch) da?
func has_bone(bone: int) -> bool:
	return not (cuts.has(bone) or (bone in [5, 7] and cuts.has(bone - 1)))


## Würde ein Schnitt mit dieser Wirkung hier abtrennen?
func would_sever(bone: int, cut_power: float, damage: float) -> bool:
	if hp - damage <= 0.0 and cut_power >= DEADLY_CUT:
		return true
	var total: float = wounds.get(bone, 0.0) + cut_power
	return total >= ARM_LIMIT if bone in ARMS else (bone >= 8 and total >= LEG_LIMIT)


## Wirkung eines Treffers. bone, t: getroffene Stelle, sever: dort abtrennen.
func take_hit(damage: float, impulse: Vector3, bone: int, t: float, cut_power: float, sever: bool) -> void:
	hp = maxf(hp - damage, 0.0)
	_flash = maxf(_flash, clampf(damage / 6.0, 0.0, 1.0))
	wounds[bone] = wounds.get(bone, 0.0) + cut_power
	impulse.y *= 0.2
	lean_vel += impulse * 0.32
	velocity += impulse * 0.13
	stun = maxf(stun, clampf(damage / 70.0, 0.12, 0.6) * clampf(damage / 5.0, 0.0, 1.0))
	if sever and bone in ARMS and hp > 0.0:
		sever_arm(bone, t, impulse)
		if lost_arm(true) and lost_arm(false):
			hp = 0.0            # ohne Arme kein Kampf
		sever = false
	elif sever:
		hp = 0.0                # Kopf, Rumpf und Beine sind immer tödlich
	if hp <= 0.0 and alive:
		_die(impulse)
		if sever:
			body.cut(body.find_bone(bone), t, impulse)


## Trennt einen Arm ab, die Figur kämpft weiter. impulse = null: ohne loses Teil
## (für Mitspieler, die später dazukommen).
func sever_arm(bone: int, t: float, impulse: Variant) -> void:
	if not has_bone(bone):
		return
	t = clampf(t, 0.3, 0.7)
	if impulse != null:
		var pts := p.duplicate()
		var from: int = BONES[bone][0]
		var to: int = BONES[bone][1]
		pts.append(pts[from].lerp(pts[to], t))
		var old := pts.duplicate()
		for i in old.size():
			old[i] -= ((impulse as Vector3).limit_length(12.0) * 0.2 + Vector3.UP) / Engine.physics_ticks_per_second
		var bones := [[COUNT, to, BONES[bone][2], bone]]
		var tree := [[COUNT, to]]
		if bone in [4, 6] and has_bone(bone + 1):
			bones.append([to, BONES[bone + 1][1], BONES[bone + 1][2], bone + 1])
			tree.append([to, BONES[bone + 1][1]])
		var piece := Ragdoll.new()
		add_child(piece)
		piece.setup(pts, old, bones, tree, [], _material)
		piece.wound(COUNT, to, BONES[bone][2])
		_pieces.append(piece)
	if bone in [4, 6] and _stumps.has(bone + 1):
		for n: Node in _stumps[bone + 1]:
			n.queue_free()
		_stumps.erase(bone + 1)
		cuts.erase(bone + 1)
	cuts[bone] = t
	_stumps[bone] = [Parts.ball(self, BONES[bone][2] * 1.08, Parts.blood()), Parts.bleeder(self)]


func _die(impulse: Vector3) -> void:
	unskewer()
	outline(0, 0.0)
	for b in _bleeds:
		b[1].queue_free()
	_bleeds.clear()
	alive = false
	var dt := 1.0 / Engine.physics_ticks_per_second
	# Startschwung: Verlet speichert Geschwindigkeit als alte Position
	var pts := p.duplicate()
	var old := p.duplicate()
	for i in COUNT:
		var strength := 0.35 if i in [PELVIS, HI_L, HI_R] else 0.05
		if i in [CHEST, HEAD, SH_L, SH_R]:
			strength = 0.6
		old[i] -= (velocity + impulse * strength) * dt
	old[TIP] = p[TIP] - (p[TIP] - prev_tip) * 0.4

	var bones := []
	var tree := TREE.duplicate()
	var stumps := []
	for i in BONES.size():
		if not has_bone(i) and not cuts.has(i):
			tree.erase([BONES[i][0], BONES[i][1]])
			continue
		var to: int = BONES[i][1]
		if cuts.has(i):
			# Der Arm endet am Stumpf
			tree.erase([BONES[i][0], to])
			to = pts.size()
			pts.append(pts[BONES[i][0]].lerp(pts[BONES[i][1]], cuts[i]))
			old.append(old[BONES[i][0]].lerp(old[BONES[i][1]], cuts[i]))
			tree.append([BONES[i][0], to])
			stumps.append([to, BONES[i][0], BONES[i][2]])
		bones.append([BONES[i][0], to, BONES[i][2], i])
	body = Ragdoll.new()
	add_child(body)
	body.setup(pts, old, bones, tree, BRACES, _material, HEAD)
	body.set_weapon(weapon, GRIP, TIP)
	for s: Array in stumps:
		body.wound(s[0], s[1], s[2])
	_trail.clear()
	for n: Node3D in _bones + [_head, _weapon_mesh]:
		n.hide()
	for pair: Array in _stumps.values():
		for n: Node in pair:
			n.queue_free()
	_stumps.clear()
	_material.albedo_color = color
	died.emit(self)


## Wo die Kamera hinschaut
func center() -> Vector3:
	return pos if alive else body.pts[PELVIS]


# --- Darstellung -------------------------------------------------------------

func set_weapon(w: Weapon) -> void:
	weapon = w
	if _weapon_mesh:
		_weapon_mesh.queue_free()
	_weapon_mesh = Parts.weapon(self, w)
	if alive:
		_pose()
		prev_grip = p[GRIP]
		prev_tip = p[TIP]
		_draw()
	else:
		_weapon_mesh.hide()     # gilt ab der nächsten Runde


func _build_meshes() -> void:
	_material = Parts.paint(color)
	for bone: Array in BONES:
		_bones.append(Parts.limb(self, bone[2], _material))
	_head = Parts.ball(self, 0.14, _material)
	_weapon_mesh = Parts.weapon(self, weapon)
	_trail = Trail.new()
	add_child(_trail)


## Goldener Schein für die Rüstung
func _shine() -> void:
	if _material == null or armor == 0:
		if _material:
			_material.next_pass = null
		return
	var gold := ShaderMaterial.new()
	gold.shader = load("res://schein.gdshader")
	gold.set_shader_parameter("strength", 0.55 if armor == 1 else 1.0)
	gold.set_shader_parameter("thick", 0.02 if armor == 1 else 0.035)
	_material.next_pass = gold


func _draw() -> void:
	for i in BONES.size():
		_bones[i].visible = has_bone(i) or cuts.has(i)
		var a := p[BONES[i][0]]
		var b := p[BONES[i][1]]
		if cuts.has(i):
			b = a.lerp(b, cuts[i])
			_stumps[i][0].position = b
			_stumps[i][1].position = b
			_stumps[i][1].direction = (b - a).normalized()
		Parts.place_limb(_bones[i], a, b, BONES[i][2])
	_head.position = p[HEAD]
	for b in _bleeds:
		b[1].position = (p[BONES[b[0]][0]] + p[BONES[b[0]][1]]) * 0.5 + forward() * 0.1
		b[1].direction = forward()
	# Schneide zeigt in Schwungrichtung
	var edge := right() * cos(sword.x) - forward() * sin(sword.x)
	_weapon_mesh.transform = Transform3D(Parts.along(p[GRIP], p[TIP], edge), p[GRIP])
	_material.albedo_color = color.lerp(Color.WHITE, _flash * 0.7)
