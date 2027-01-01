class_name LabMission
extends RefCounted
## Missionen im Labor: Belagerung vom Hügel und Helikopter-Mission.
## Beide gehen gleich: Alle Gebäude (und Katapulte) der Gegner zerstören, dann kommt etwas Größeres.
## Aufbau und Regeln rechnet der Host, die Mitspieler bekommen layout und status().
##
## **Stellschrauben stehen ganz oben.** Was nur eine der Missionen betrifft, steht in _plan_siege und _plan_heli.

const CALM := 30.0              ## Belagerung: so lange bleibt das Lager ruhig (s)
const RATE := 9.0               ## danach wirft jedes Katapult der Gegner so oft (s)
const AIM := [24.0, 3.0, 7.0]   ## Streuung (m): beim ersten Wurf, pro Wurf besser um, am Ende
const HIT := 3.5                ## so nah muss ein Stein einschlagen, um ein Katapult zu beschädigen
const DAMAGE := 25.0
const REPAIR := 12.0            ## s
const RUIN := 0.5               ## steht weniger als dieser Teil, gilt ein Gebäude als zerstört
const PAUSE := 7.0
const HILL := 12.0              ## Höhe des Hügels (m)
const BASES := [Vector3(0, 0, -170), Vector3(-180, 0, -320), Vector3(180, 0, -320), Vector3(170, 0, -110), Vector3(-170, 0, -110)]

var lab: Lab
var kind := ""
var layout := {}                ## alles, was beim Aufstellen feststeht
var stage := 1
var over := 0                   ## 0 = läuft, 1 = gewonnen, 2 = verloren
var left := 0                   ## Gebäude, die noch stehen
var pilot := 1                  ## Helikopter: wer fliegt
var health := {}                ## Belagerung: Spieler -> Zustand seines Katapults
var broken := {}                ## Spieler -> Rest der Reparatur (s)
var clock := 0.0
var catapult := LabCatapult.new()
var _engines: Array[Dictionary] = []    ## Katapulte der Gegner
var _flying: Array[Dictionary] = []     ## ihre Steine in der Luft
var _next := 0.0
var _check := 0.0
var _fresh := true              ## auf den Startplatz setzen
var _smoke := 0.0


func _init(where: Lab, what: String) -> void:
	lab = where
	kind = what
	if kind == "belagerung":
		lab.add_child(catapult)
		catapult.setup(lab)
		catapult.prepare()
		var hill := CylinderMesh.new()
		hill.top_radius = 36.0
		hill.bottom_radius = 66.0
		hill.height = HILL
		hill.radial_segments = 40
		hill.rings = 1
		Parts.node(lab, hill, lab.paint_of(Color(0.1, 0.16, 0.06), 0.2)).position = Vector3(0, HILL / 2 - 0.02, 34)


func heli() -> LabCraft:
	return lab.crafts[0]


# --- Aufbau (nur Host) -------------------------------------------------------

func build() -> void:
	# Neu starten fängt von vorn an, nach einem Sieg oder einer Niederlage setzt _finish die Stufe.
	if over == 0:
		stage = 1
		_fresh = true
	over = 0
	clock = 0.0
	_next = CALM
	health = {}
	broken = {}
	layout = _plan_siege() if kind == "belagerung" else _plan_heli()
	layout.stage = stage
	layout.fresh = _fresh
	for place: Array in layout.walls:
		lab.raise(place[0], place[1])
	for at: Vector3 in layout.camps:
		lab._group(at, lab.block_of(30))
		lab.alive += 30
	left = layout.goals
	_stand_up()


func _plan_siege() -> Dictionary:
	var cells := _cells(Vector3(0, 0, -125), 5, 4)
	var out := _village(cells, mini(3 + stage, 9), mini((stage + 1) / 2, 4), mini(3 + stage * 2, 14))
	var engines := []
	for i in mini(1 + stage, 6):
		engines.append(Vector3((i - (mini(1 + stage, 6) - 1) * 0.5) * 17.0, 0, -76.0 - (i % 2) * 6.0))
	out.engines = engines
	return out


func _plan_heli() -> Dictionary:
	var center: Vector3 = BASES[(stage - 1) % BASES.size()]
	var out := _village(_cells(center, 5, 5), mini(1 + stage * 2, 12), mini(stage, 6), mini(3 + stage * 2, 14))
	out.engines = []
	out.center = center
	return out


## Freie Plätze in einem Raster, gemischt
func _cells(center: Vector3, wide: int, deep: int) -> Array:
	var out := []
	for x in wide:
		for z in deep:
			out.append(center + Vector3((x - (wide - 1) * 0.5) * 20.0 + randf_range(-2.5, 2.5), 0, (z - (deep - 1) * 0.5) * 20.0 + randf_range(-2.5, 2.5)))
	out.shuffle()
	return out


func _village(cells: Array, houses: int, towers: int, camps: int) -> Dictionary:
	var walls := []
	for i in houses + towers:
		walls.append([LabPlan.Kind.HOUSE if i < houses else LabPlan.Kind.TOWER, cells[i]])
	# Die Gegner stehen auf den freien Plätzen und in den Gassen dazwischen.
	var groups := []
	for i in camps:
		var at: Vector3 = cells[(houses + towers + i) % cells.size()]
		groups.append(at if houses + towers + i < cells.size() else at + Vector3(10, 0, 10))
	return {"walls": walls, "camps": groups, "goals": walls.size()}


# --- Aufbau (alle) -----------------------------------------------------------

func load_layout(data: Dictionary) -> void:
	layout = data
	stage = data.stage
	_fresh = data.fresh
	_stand_up()


func _stand_up() -> void:
	for e in _engines:
		e.node.queue_free()
	_engines.clear()
	for f in _flying:
		f.node.queue_free()
	_flying.clear()
	for at: Vector3 in layout.engines:
		var node := LabCatapult.new()
		lab.add_child(node)
		node.setup(lab)
		node.build_model(Color(0.35, 0.08, 0.05))
		node.position = at
		node.rotation.y = PI
		_engines.append({"at": at, "node": node, "alive": true, "wait": 0.0, "shots": 0})


## Den eigenen Platz einnehmen
func settle() -> void:
	if kind == "belagerung":
		var slot := lab.koop.slot
		catapult.position = Vector3((slot / 2 * 9.0 + 5.0) * (1 if slot % 2 else -1), HILL, 6)
		if lab.who != catapult:
			for c in lab.crafts:
				c.hide()
			lab.take(catapult)
		return
	if _fresh or lab.who == null:
		lab.take(null)
		lab._to_start()
		for c in lab.crafts:
			c.visible = c == heli()
		heli().airborne_start()
		heli().seat(pilot, lab.koop.me())
		lab.take(heli())


# --- Ablauf ------------------------------------------------------------------

func tick(dt: float) -> void:
	clock += dt
	for e in _engines:
		if e.alive and e.node.arm > 0.0:
			e.node.show_arm(maxf(e.node.arm - dt / 4.0, 0.0))
	_tick_flying(dt)
	if kind == "heli" and over == 0:
		# Roter Rauch zeigt von Weitem, wo die Basis ist.
		_smoke -= dt
		if _smoke <= 0.0:
			_smoke = 0.35
			lab.puff(layout.center + Vector3.UP * 14.0, Vector3.UP * 9.0, 6.0, 5.0, Color(0.75, 0.08, 0.05, 0.5), 4.0)
	for id: int in broken:
		broken[id] = maxf(broken[id] - dt, 0.0)
	if not lab.koop.host():
		return
	for id: int in broken.keys():
		if broken[id] <= 0.0:
			broken.erase(id)
			health[id] = 100.0
	if over != 0:
		_next -= dt
		if _next <= 0.0:
			if over == 1:
				stage += 1
			_fresh = over == 2
			lab.restart()
		return
	_check -= dt
	if _check <= 0.0:
		_check = 0.4
		left = lab.baus.reduce(func(sum: int, b: LabBau) -> int: return sum + (1 if b.left > b.plan.pos.size() * RUIN else 0), 0)
		if left == 0 and not _engines.any(func(e: Dictionary) -> bool: return e.alive):
			_end(1, "Lager zerstört! Das nächste ist größer." if kind == "belagerung" else "Basis zerstört! Die nächste ist größer.")
			return
	if kind == "belagerung":
		_defend(dt)


func _end(how: int, text: String) -> void:
	over = how
	_next = PAUSE
	lab.tell(text, PAUSE)
	lab.koop.note_status()


## Das Lager wehrt sich: erst ungenau, mit jedem Wurf besser.
func _defend(dt: float) -> void:
	if clock < CALM:
		return
	if clock - dt < CALM:
		lab.tell("Das Lager wehrt sich! Trefft ihre Katapulte.", 4.0)
		for i in _engines.size():
			_engines[i].wait = 1.0 + RATE * i / _engines.size()
	var targets := _standing()
	for e in _engines:
		if not e.alive or targets.is_empty():
			continue
		e.wait -= dt
		if e.wait > 0.0:
			continue
		e.wait = RATE * randf_range(0.85, 1.2)
		var wide := maxf(AIM[0] - e.shots * AIM[1], AIM[2])
		e.shots += 1
		var turned := randf() * TAU
		var goal := place_of(targets.pick_random()) + Vector3(cos(turned), 0, sin(turned)) * sqrt(randf()) * wide
		var from: Vector3 = e.at + Vector3.UP * 5.5
		var shot := LabCatapult.arc(from, goal, 0.85)
		lab.koop.note(["X", from, shot[0], shot[1]])
		incoming(from, shot[0], shot[1])


func _standing() -> Array:
	return lab.link.net.members.filter(func(id: int) -> bool: return not broken.has(id))


## Wo das Katapult eines Spielers steht
func place_of(id: int) -> Vector3:
	if id == lab.koop.me():
		return catapult.position
	return lab.koop.mates[id].goal if lab.koop.mates.has(id) else catapult.position


## Ein Stein der Gegner fliegt los.
func incoming(from: Vector3, vel: Vector3, time: float) -> void:
	for e in _engines:
		if e.at.distance_to(from) < 8.0:
			e.node.show_arm(1.0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.8
	mesh.height = 1.6
	mesh.radial_segments = 9
	mesh.rings = 5
	var node := Parts.node(lab, mesh, Parts.paint(Color(0.3, 0.2, 0.18), 0.95))
	node.position = from
	_flying.append({"node": node, "from": from, "vel": vel, "time": 0.0, "until": time})
	lab.sound("thud", from, 0.6, 0.5)


func _tick_flying(dt: float) -> void:
	var open: Array[Dictionary] = []
	for f in _flying:
		f.time += dt
		var t: float = minf(f.time, f.until)
		f.node.position = f.from + f.vel * t + Vector3.DOWN * 4.9 * t * t
		f.node.rotate_x(4.0 * dt)
		if f.time < f.until:
			open.append(f)
			continue
		_land(f.node.position)
		f.node.queue_free()
	_flying = open


func _land(at: Vector3) -> void:
	for i in 12:
		var a := randf() * TAU
		var out := Vector3(cos(a), randf_range(0.3, 1.2), sin(a))
		lab.puff(at + out * 0.5, out * 5.0, 1.6, randf_range(0.9, 1.7), Color(0.42, 0.36, 0.28, 0.55), 0.2)
	lab._shake = maxf(lab._shake, minf(9.0 / (lab.camera.position.distance_to(at) + 6.0), 0.8))
	lab.sound("boom", at, 0.8, 0.7)
	if not lab.koop.host() or over != 0:
		return
	for id: int in _standing():
		if place_of(id).distance_to(at) > HIT:
			continue
		health[id] = health.get(id, 100.0) - DAMAGE
		if health[id] <= 0.0:
			health[id] = 0.0
			broken[id] = REPAIR
			if _standing().is_empty():
				_end(2, "Alle Katapulte sind kaputt. Gleich versucht ihr es noch einmal.")
				return
		lab.koop.note_status()


## Ein eigener Schuss schlägt hier ein. Steht dort ein Katapult der Gegner?
func struck(at: Vector3, reach: float) -> void:
	for i in _engines.size():
		if _engines[i].alive and (_engines[i].at + Vector3.UP * 1.2).distance_to(at) < reach + 1.5:
			lab.koop.note(["W", i])
			wreck(i)


func wreck(i: int) -> void:
	if i < 0 or i >= _engines.size() or not _engines[i].alive:
		return
	var e := _engines[i]
	e.alive = false
	e.node.hide()
	for k in 26:
		var v := Vector3(randfn(0.0, 3.5), randf_range(3, 9), randfn(0.0, 3.5))
		lab._debris(e.at + Vector3(randf_range(-1, 1), randf_range(0.5, 3), randf_range(-2, 2)), Vector3(0.12, 0.12, randf_range(0.3, 0.9)), LabCatapult.WOOD, v, false)
	lab.sound("boom", e.at, 0.7, 1.1)
	lab.say("Ein Katapult der Gegner ist zerstört!")


func repairing(id: int) -> float:
	return broken.get(id, 0.0)


# --- Plätze im Helikopter (nur Host) -----------------------------------------

## Wer fragt, bekommt den anderen Platz.
func swap(who: int) -> void:
	if kind != "heli":
		return
	if who != pilot:
		_give_stick(who)
		return
	for id: int in lab.link.net.members:
		if id != who:
			_give_stick(id)
			return


func gone(id: int) -> void:
	health.erase(id)
	broken.erase(id)
	if kind == "heli" and id == pilot:
		_give_stick(1)


func _give_stick(id: int) -> void:
	pilot = id
	heli().seat(pilot, lab.koop.me())
	# swap() läuft auch, während etwas Fremdes nachgespielt wird. Der Stand muss trotzdem raus.
	var before := lab.koop.replay
	lab.koop.replay = false
	lab.koop.note_status()
	lab.koop.replay = before


# --- Stand für die Mitspieler ------------------------------------------------

func status() -> Array:
	return [over, left, pilot, health, broken, clock, _engines.map(func(e: Dictionary) -> bool: return e.alive)]


func load_status(s: Array) -> void:
	if s.size() != 7:
		return
	over = s[0]
	left = s[1]
	health = s[3]
	broken = s[4]
	clock = s[5]
	for i in mini(s[6].size(), _engines.size()):
		if not s[6][i] and _engines[i].alive:
			_engines[i].alive = false
			_engines[i].node.hide()
	if pilot != s[2]:
		pilot = s[2]
		if lab.who == heli():
			heli().seat(pilot, lab.koop.me())


func info() -> String:
	if kind == "heli":
		var to: Vector3 = (layout.center - heli().position) * Vector3(1, 0, 1)
		var side := wrapf(atan2(-to.x, -to.z) - heli()._heading(), -PI, PI)
		var where := "voraus" if absf(side) < 0.5 else ("hinter euch" if absf(side) > 2.4 else ("links" if side > 0.0 else "rechts"))
		return "HELIKOPTER-MISSION   Basis %d   Gebäude: noch %d von %d   Entfernung: %d m, %s (roter Rauch)" % [stage, left, layout.goals, roundi(to.length()), where]
	var me := lab.koop.me()
	var mine := "wird repariert, noch %d s" % ceili(repairing(me)) if repairing(me) > 0.0 else "%d %%" % roundi(health.get(me, 100.0))
	var foes := _engines.filter(func(e: Dictionary) -> bool: return e.alive).size()
	return "BELAGERUNG   Lager %d   Gebäude: noch %d von %d   Katapulte der Gegner: %d   Dein Katapult: %s%s" % [
		stage, left, layout.goals, foes, mine, "" if clock > CALM else "   Sie wehren sich in %d s" % ceili(CALM - clock)]
