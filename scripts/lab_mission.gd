class_name LabMission
extends RefCounted
## Missionen im Labor: Belagerung vom Hügel und Helikopter-Mission.
## Beide gehen gleich: alles zerstören, dann kommt etwas Größeres, das sich stärker wehrt.
## Treffer, die man abbekommt, werden nur gezählt. Verlieren kann man noch nicht.
## Aufbau und Regeln rechnet der Host, die Mitspieler bekommen layout und status().
##
## Was sich wehrt, steht in layout.foes: [Art, Ort, ab wann (s), Nummer der Gegnergruppe oder -1].
## Geschütze erscheinen erst zu ihrer Zeit, das weiß jeder PC aus layout und clock selbst.
##
## **Stellschrauben stehen ganz oben.** Wer wann kommt, steht in _plan_siege und _plan_heli.

enum Foe {BOW, CATAPULT, CANNON, NEST}
## rate = ein Schuss alle ... s, aim = [Streuung am Anfang, pro Schuss besser um, am Ende] (m),
## hit = so nah zählt es als Treffer (m), angle = Abschusswinkel (rad), from = Höhe der Mündung (m)
const FOES := {
	Foe.BOW: {"name": "Bogenschützen", "rate": 5.0, "aim": [28.0, 1.5, 5.0], "hit": 3.0, "angle": 0.75, "from": 1.6},
	Foe.CATAPULT: {"name": "Katapulte", "rate": 9.0, "aim": [24.0, 3.0, 5.0], "hit": 4.0, "angle": 0.85, "from": 5.5},
	Foe.CANNON: {"name": "Kanonen", "rate": 7.0, "aim": [18.0, 2.2, 3.0], "hit": 4.0, "angle": 0.35, "from": 2.6},
	Foe.NEST: {"name": "Raketenwerfer", "rate": 7.0, "aim": [40.0, 4.0, 3.0], "hit": 4.5, "from": 1.8}}
const CALM := 12.0              ## so lange bleibt es am Anfang ruhig (s)
const QUICKER := 0.05           ## pro Stufe schießen sie um diesen Anteil öfter und anfangs genauer
const QUICKEST := 0.5           ## höchstens bis zu diesem Anteil
const ROCKET := 58.0            ## Tempo der Raketen (m/s)
const ROCKET_RANGE := 260.0
const RUIN := 0.5               ## steht weniger als dieser Teil, gilt ein Gebäude als zerstört
const PAUSE := 7.0
const BASES := [Vector3(0, 0, -170), Vector3(-180, 0, -320), Vector3(180, 0, -320), Vector3(170, 0, -110), Vector3(-170, 0, -110)]
const ARCHER := Color(0.05, 0.16, 0.07)

var lab: Lab
var kind := ""
var layout := {}                ## alles, was beim Aufstellen feststeht
var stage := 1
var over := 0                   ## 0 = läuft, 1 = geschafft
var left := 0                   ## Gebäude, die noch stehen
var pilot := 1                  ## Helikopter: wer fliegt
var hits := {}                  ## Spieler (0 = Helikopter) -> [Treffer durch Pfeile, durch Geschütze]
var clock := 0.0
var catapult := LabCatapult.new()
var _foes: Array[Dictionary] = []
var _flying: Array[Dictionary] = []     ## ihre Geschosse in der Luft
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
		LabLand.build(lab)


func heli() -> LabCraft:
	return lab.crafts[0]


# --- Aufbau (nur Host) -------------------------------------------------------

func build() -> void:
	# Neu starten beginnt beim gewählten Einstieg, nach einem Sieg setzt tick() die Stufe.
	if over == 0:
		stage = lab.link.menu.entry(kind)
		_fresh = true
	over = 0
	clock = 0.0
	_next = 0.0
	hits = {}
	layout = _plan_siege() if kind == "belagerung" else _plan_heli()
	layout.stage = stage
	layout.fresh = _fresh
	for place: Array in layout.walls:
		lab.raise(place[0], place[1])
	for at: Vector3 in layout.camps:
		_troop(at, 30)
	for f: Array in layout.foes:
		if f[0] == Foe.BOW:
			f[3] = _troop(f[1], 12).id
		elif f[0] == Foe.NEST:
			f[3] = _troop(f[1] + Vector3(0, 0, 2.5), 6).id
	left = layout.goals
	_stand_up()


## Eine Gegnergruppe, die auf dem Gelände steht
func _troop(at: Vector3, size: int) -> Lab.Group:
	var spots := lab.block_of(size)
	for i in spots.size():
		spots[i].y = lab.ground(at + spots[i]) - at.y
	lab.alive += size
	return lab._group(at, spots)


func _plan_siege() -> Dictionary:
	var cells := []
	for z: float in LabLand.ROWS:
		for x in 5:
			cells.append(Vector3((x - 2) * 20.0 + randf_range(-2.0, 2.0), 0, z + randf_range(-1.5, 1.5)))
	# Ab Lager 3 steht vorne eine Burgmauer, ab Lager 6 sind es zwei.
	var castles := 0 if stage < 3 else (1 if stage < 6 else 2)
	var walls := []
	for i in castles:
		var at := Vector3(-19.0 + i * 38.0, 0, LabLand.ROWS[0])
		walls.append([LabPlan.Kind.CASTLE, lab.on_ground(at)])
		cells = cells.filter(func(c: Vector3) -> bool: return absf(c.z - at.z) > 5.0 or absf(c.x - at.x) > 22.5)
	cells.shuffle()
	var out := _village(cells, mini(2 + stage, 9), mini((stage + 1) / 2, 5), mini(3 + stage * 2, 14))
	out.walls.append_array(walls)
	out.goals += castles
	out.foes = []
	# Erst nur Bogenschützen im Tal, dann Katapulte daneben, zuletzt Kanonen ganz oben.
	var bows := mini(2 + stage, 7)
	for i in bows:
		_foe(out, Foe.BOW, Vector3(_spread(i, bows, 15.0), 0, -62.0 - (i % 2) * 7.0), 20.0 * (i / 2))
	var throwers := mini(stage, 6)
	for i in throwers:
		_foe(out, Foe.CATAPULT, Vector3(_spread(i, throwers, 17.0), 0, -79.0), maxf(72.0 - stage * 12.0, 0.0) + i * 22.0)
	var cannons := clampi(stage - 2, 0, 6)
	for i in cannons:
		_foe(out, Foe.CANNON, Vector3(_spread(i, cannons, 15.0), 0, -197.0), maxf(90.0 - stage * 10.0, 5.0) + i * 25.0)
	return out


func _foe(out: Dictionary, what: Foe, at: Vector3, when: float) -> void:
	out.foes.append([what, lab.on_ground(at), when, -1])


## Gleichmäßig nebeneinander, die Mitte bei 0
func _spread(i: int, count: int, gap: float) -> float:
	return (i - (count - 1) * 0.5) * gap


func _plan_heli() -> Dictionary:
	var center: Vector3 = BASES[(stage - 1) % BASES.size()]
	var out := _village(_cells(center, 5, 5), mini(1 + stage * 2, 12), mini(stage, 6), mini(3 + stage * 2, 14))
	out.foes = []
	out.center = center
	# Nester rund um die Basis, eines nach dem anderen fängt an zu feuern.
	var nests := mini(2 + stage, 10)
	var start := randf() * TAU
	for i in nests:
		var a := start + TAU * (i * 3 % nests if nests % 3 else i) / nests
		_foe(out, Foe.NEST, center + Vector3(sin(a), 0, cos(a)) * randf_range(66.0, 84.0), i * maxf(16.0 - stage, 6.0))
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
		walls.append([LabPlan.Kind.HOUSE if i < houses else LabPlan.Kind.TOWER, lab.on_ground(cells[i])])
	# Die Gegner stehen auf den freien Plätzen und in den Gassen dazwischen.
	var groups := []
	for i in camps:
		var at: Vector3 = cells[(houses + towers + i) % cells.size()]
		if houses + towers + i >= cells.size():
			at += Vector3(10, 0, 0) if lab.valley else Vector3(10, 0, 10)
		groups.append(lab.on_ground(at))
	return {"walls": walls, "camps": groups, "goals": walls.size()}


# --- Aufbau (alle) -----------------------------------------------------------

func load_layout(data: Dictionary) -> void:
	layout = data
	stage = data.stage
	_fresh = data.fresh
	_stand_up()


func _stand_up() -> void:
	for f in _foes:
		if f.node:
			f.node.queue_free()
	_foes.clear()
	for f in _flying:
		f.node.queue_free()
	_flying.clear()
	var by_id := {}
	for g in lab.groups:
		by_id[g.id] = g
	for d: Array in layout.foes:
		var f := {"kind": d[0], "at": d[1], "when": d[2], "node": null, "group": by_id.get(d[3]), "alive": true, "wait": randf_range(1.0, 4.0), "shots": 0}
		match d[0]:
			Foe.BOW:
				# Grün, damit man die Bogenschützen erkennt
				if f.group:
					for i: int in f.group.pos.size():
						f.group.node.multimesh.set_instance_color(i, ARCHER * randf_range(0.8, 1.3))
				# Ausgeschaltet ist die Gruppe schon, wenn man mitten hinein kommt und niemand mehr steht.
				f.alive = f.group != null
			Foe.NEST:
				f.node = _nest(d[1])
			_:
				var gun := LabCatapult.new()
				gun.kind = LabCatapult.CATAPULT if d[0] == Foe.CATAPULT else LabCatapult.HOWITZER
				lab.add_child(gun)
				gun.setup(lab)
				gun.build_model(Color(0.35, 0.08, 0.05))
				gun.position = d[1]
				gun.rotation.y = PI
				f.node = gun
				gun.visible = false
		_foes.append(f)


## Sandsäcke im Halbkreis mit einem Raketenwerfer
func _nest(at: Vector3) -> Node3D:
	var root := Node3D.new()
	lab.add_child(root)
	root.position = at
	for i in 9:
		var a := PI * 0.15 * (i - 4)
		for y in 2:
			lab.player.block(root, Vector3(0.95, 0.4, 0.5), Vector3(sin(a) * 2.2, 0.2 + y * 0.4, -cos(a) * 2.2), Color(0.36, 0.3, 0.19), Vector3(0, -a, 0))
	lab.player.tube(root, 0.16, 1.9, Vector3(0, 1.5, 0), Color(0.2, 0.24, 0.13)).rotation.x = -PI / 2 + 0.7
	lab.player.block(root, Vector3(0.12, 1.3, 0.12), Vector3(0, 0.65, 0), LabCatapult.IRON)
	lab.player.block(root, Vector3(0.1, 3.4, 0.1), Vector3(1.9, 1.7, 1.2), LabCatapult.DARK)
	lab.player.block(root, Vector3(1.3, 0.8, 0.05), Vector3(2.55, 3.0, 1.2), Color(0.6, 0.05, 0.03))
	return root


## Ist es schon da? Nester und Bogenschützen stehen von Anfang an, schießen aber erst später.
func _there(f: Dictionary) -> bool:
	return f.alive and (clock >= f.when or f.kind in [Foe.BOW, Foe.NEST])


func count(what: Foe) -> int:
	return _foes.filter(func(f: Dictionary) -> bool: return f.kind == what and _there(f)).size()


## Den eigenen Platz einnehmen
func settle() -> void:
	if kind == "belagerung":
		var slot := lab.koop.slot
		catapult.position = lab.on_ground(Vector3((slot / 2 * 9.0 + 5.0) * (1 if slot % 2 else -1), 0, 6))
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
	for f in _foes:
		if f.group and f.group.left == 0 and f.alive:
			f.alive = false
			if f.kind == Foe.NEST:
				f.node.hide()
		if f.node is LabCatapult:
			f.node.visible = _there(f)
			if f.alive and f.node.arm > 0.0:
				f.node.show_arm(maxf(f.node.arm - dt / 4.0, 0.0))
	_tick_flying(dt)
	if kind == "heli" and over == 0:
		# Roter Rauch zeigt von Weitem, wo die Basis ist.
		_smoke -= dt
		if _smoke <= 0.0:
			_smoke = 0.35
			lab.puff(layout.center + Vector3.UP * 14.0, Vector3.UP * 9.0, 6.0, 5.0, Color(0.75, 0.08, 0.05, 0.5), 4.0)
	if not lab.koop.host():
		return
	if over != 0:
		_next -= dt
		if _next <= 0.0:
			stage += 1
			_fresh = false
			lab.restart()
		return
	_check -= dt
	if _check <= 0.0:
		_check = 0.4
		left = lab.baus.reduce(func(sum: int, b: LabBau) -> int: return sum + (1 if b.left > b.plan.pos.size() * RUIN else 0), 0)
		# Auch alle Geschütze müssen weg sein, die schon dastehen. Nester und Bogenschützen nicht.
		if left == 0 and count(Foe.CATAPULT) + count(Foe.CANNON) == 0:
			over = 1
			_next = PAUSE
			lab.tell("%s %d zerstört in %s! %s" % ["Lager" if kind == "belagerung" else "Basis", stage, _time(), "Das nächste wehrt sich stärker." if kind == "belagerung" else "Die nächste wehrt sich stärker."], PAUSE)
			lab.koop.note_status()
			return
	_defend(dt)


func _time() -> String:
	return "%d:%02d" % [int(clock) / 60, int(clock) % 60]


## Sie wehren sich: erst ungenau, mit jedem Schuss besser.
func _defend(dt: float) -> void:
	if clock < CALM:
		return
	if clock - dt < CALM:
		lab.tell("Sie wehren sich!", 3.0)
	var hurry := maxf(1.0 - QUICKER * (stage - 1), QUICKEST)
	for f in _foes:
		if not f.alive or clock < f.when:
			continue
		f.wait -= dt
		if f.wait > 0.0:
			continue
		var spec: Dictionary = FOES[f.kind]
		if f.kind == Foe.NEST and f.at.distance_to(heli().position) > ROCKET_RANGE:
			continue
		f.wait = spec.rate * hurry * randf_range(0.85, 1.2)
		var wide := maxf(spec.aim[0] * hurry - f.shots * spec.aim[1], spec.aim[2])
		f.shots += 1
		var from: Vector3 = f.at + Vector3.UP * float(spec.from)
		var shot := []
		if f.kind == Foe.NEST:
			shot = _rocket(from, wide)
		else:
			var turned := randf() * TAU
			var goal := lab.on_ground(place_of(lab.link.net.members.pick_random()) + Vector3(cos(turned), 0, sin(turned)) * sqrt(randf()) * wide)
			shot = LabCatapult.arc(from, goal, spec.angle)
		lab.koop.note(["X", f.kind, from, shot[0], shot[1]])
		incoming(f.kind, from, shot[0], shot[1])


## Zielt dorthin, wo der Helikopter gleich ist, und fliegt noch ein Stück weiter.
func _rocket(from: Vector3, wide: float) -> Array:
	var goal := heli().position
	for i in 3:
		goal = heli().position + heli().vel * from.distance_to(goal) / ROCKET
	goal += Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * sqrt(randf()) * wide
	goal.y = maxf(goal.y, 4.0)
	return [(goal - from).normalized() * ROCKET, from.distance_to(goal) * 1.35 / ROCKET]


## Wo das Katapult eines Spielers steht
func place_of(id: int) -> Vector3:
	if id == lab.koop.me():
		return catapult.position
	return lab.koop.mates[id].goal if lab.koop.mates.has(id) else catapult.position


## Ein Geschoss der Gegner fliegt los.
func incoming(what: int, from: Vector3, vel: Vector3, time: float) -> void:
	if not FOES.has(what):
		return
	time = clampf(time, 0.1, 40.0)
	for f in _foes:
		if f.node is LabCatapult and f.at.distance_to(from) < 8.0:
			f.node.show_arm(1.0)
	match what:
		Foe.BOW:
			# Eine Salve: Der erste Pfeil zählt, die anderen fliegen drumherum.
			for i in 7:
				var off := Vector3.ZERO if i == 0 else Vector3(randfn(0, 1.3), randfn(0, 0.6), randfn(0, 1.3))
				_send(what, lab.guns._model("pfeil"), from + off * 0.8, vel + off * 0.9, time, i == 0)
			lab.sound("twang", from, 0.6, 0.8)
		Foe.NEST:
			_send(what, lab.guns._model("rakete"), from, vel, time, true)
			lab.sound("fauch", from, 1.0, 0.9)
			for i in 6:
				lab.puff(from, Vector3(randf_range(-3, 3), randf_range(0, 2), randf_range(-3, 3)), 1.2, 2.5, Color(0.75, 0.75, 0.75, 0.6), 0.4)
		_:
			var ball := SphereMesh.new()
			ball.radius = 0.8 if what == Foe.CATAPULT else 0.35
			ball.height = ball.radius * 2.0
			ball.radial_segments = 9
			ball.rings = 5
			var root := Node3D.new()
			Parts.node(root, ball, Parts.paint(Color(0.3, 0.2, 0.18) if what == Foe.CATAPULT else Color(0.08, 0.08, 0.09), 0.95))
			_send(what, root, from, vel, time, true)
			lab.sound("thud" if what == Foe.CATAPULT else "boom", from, 0.6, 0.5 if what == Foe.CATAPULT else 1.4)
			if what == Foe.CANNON:
				for i in 6:
					lab.puff(from, vel.normalized() * randf_range(2, 10), 1.3, 2.0, Color(0.7, 0.7, 0.7, 0.6), 0.4)


func _send(what: int, node: Node3D, from: Vector3, vel: Vector3, time: float, counts: bool) -> void:
	lab.add_child(node)
	node.position = from
	_flying.append({"kind": what, "node": node, "from": from, "vel": vel, "time": 0.0, "until": time, "counts": counts})


func _tick_flying(dt: float) -> void:
	var open: Array[Dictionary] = []
	for f: Dictionary in _flying.duplicate():
		f.time += dt
		var t: float = minf(f.time, f.until)
		var fall := 0.0 if f.kind == Foe.NEST else 9.8
		var at: Vector3 = f.from + f.vel * t + Vector3.DOWN * fall * 0.5 * t * t
		var way: Vector3 = f.vel + Vector3.DOWN * fall * t
		f.node.position = at
		if absf(way.normalized().y) < 0.99:
			f.node.basis = Basis.looking_at(way)
		if f.kind == Foe.NEST:
			lab._puff(1, at, -way * 0.05, 0.12, 0.3, Color.WHITE, 0.0)
			lab.puff(at - way.normalized(), Vector3.ZERO, 0.6, 1.6, Color(0.65, 0.65, 0.65, 0.5), 0.1)
			if lab.koop.host() and over == 0 and at.distance_to(heli().position) < FOES[Foe.NEST].hit:
				lab.koop.note(["T", at])
				_count(0, 1)
				lab.koop.note_status()
				_boom(at, 1.0)
				f.node.queue_free()
				continue
		if f.time < f.until:
			open.append(f)
			continue
		if f.kind == Foe.NEST:
			_boom(at, 0.3)
		elif f.counts:
			_land(f.kind, at)
		f.node.queue_free()
	_flying = open


## Mitspieler: Der Host meldet einen Treffer am Helikopter.
func rocket_hit(at: Vector3) -> void:
	var best := {}
	for f in _flying:
		if f.kind == Foe.NEST and (best.is_empty() or f.node.position.distance_to(at) < best.node.position.distance_to(at)):
			best = f
	if best:
		best.node.queue_free()
		_flying.erase(best)
	_boom(heli().position, 1.0)


## Eine Rakete platzt. Am Helikopter wackelt es kräftig, sonst passiert nichts.
func _boom(at: Vector3, shake: float) -> void:
	for i in 5:
		lab._puff(1, at, Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 4.0, 0.6, 1.5, Color.WHITE, 0.5)
		lab.puff(at, Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 3.0, 2.0, 2.2, Color(0.25, 0.24, 0.22, 0.6), 0.6)
	lab.sound("boom", at, 0.9 if shake > 0.5 else 0.5, 1.2)
	lab._shake = maxf(lab._shake, shake)
	if shake > 0.5:
		lab.say("Treffer!", 1.0)


func _count(id: int, which: int) -> void:
	if not hits.has(id):
		hits[id] = [0, 0]
	hits[id][which] += 1


func _land(what: int, at: Vector3) -> void:
	if what != Foe.BOW:
		for i in 12:
			var a := randf() * TAU
			var out := Vector3(cos(a), randf_range(0.3, 1.2), sin(a))
			lab.puff(at + out * 0.5, out * 5.0, 1.6, randf_range(0.9, 1.7), Color(0.42, 0.36, 0.28, 0.55), 0.2)
		lab._shake = maxf(lab._shake, minf(9.0 / (lab.camera.position.distance_to(at) + 6.0), 0.8))
		lab.sound("boom", at, 0.8, 0.7 if what == Foe.CATAPULT else 1.0)
	else:
		lab.sound("thud", at, 0.4, 1.5)
	if not lab.koop.host() or over != 0:
		return
	for id: int in lab.link.net.members:
		if place_of(id).distance_to(at) < FOES[what].hit:
			_count(id, 0 if what == Foe.BOW else 1)
			lab.koop.note_status()


## Ein eigener Schuss schlägt hier ein. Steht dort ein Geschütz oder Nest?
func struck(at: Vector3, reach: float) -> void:
	for i in _foes.size():
		var f := _foes[i]
		if f.node and _there(f) and (f.at + Vector3.UP * 1.2).distance_to(at) < reach + 1.5:
			lab.koop.note(["W", i])
			wreck(i)


func wreck(i: int) -> void:
	if i < 0 or i >= _foes.size() or not _foes[i].alive or _foes[i].node == null:
		return
	var f := _foes[i]
	f.alive = false
	f.node.hide()
	for k in 26:
		var v := Vector3(randfn(0.0, 3.5), randf_range(3, 9), randfn(0.0, 3.5))
		lab._debris(f.at + Vector3(randf_range(-1, 1), randf_range(0.5, 3), randf_range(-2, 2)), Vector3(0.12, 0.12, randf_range(0.3, 0.9)), LabCatapult.WOOD, v, false)
	lab.sound("boom", f.at, 0.7, 1.1)
	lab.say({Foe.CATAPULT: "Ein Katapult ist zerstört!", Foe.CANNON: "Eine Kanone ist zerstört!"}.get(f.kind, "Ein Nest ist zerstört!"))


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
	hits.erase(id)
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
	return [over, left, pilot, hits, clock, _foes.map(func(f: Dictionary) -> bool: return f.alive)]


func load_status(s: Array) -> void:
	if s.size() != 6:
		return
	over = s[0]
	left = s[1]
	hits = s[3]
	clock = s[4]
	for i in mini(s[5].size(), _foes.size()):
		if not s[5][i] and _foes[i].alive:
			_foes[i].alive = false
			if _foes[i].node:
				_foes[i].node.hide()
	if pilot != s[2]:
		pilot = s[2]
		if lab.who == heli():
			heli().seat(pilot, lab.koop.me())


func info() -> String:
	var calm := "   Sie wehren sich in %d s" % ceili(CALM - clock) if clock < CALM else ""
	if kind == "heli":
		var to: Vector3 = (layout.center - heli().position) * Vector3(1, 0, 1)
		var side := wrapf(atan2(-to.x, -to.z) - heli()._heading(), -PI, PI)
		var where := "voraus" if absf(side) < 0.5 else ("hinter euch" if absf(side) > 2.4 else ("links" if side > 0.0 else "rechts"))
		return "HELIKOPTER-MISSION   Basis %d   Zeit %s   Gebäude: noch %d von %d   %d m, %s (roter Rauch)\nNester mit Raketenwerfern: %d   Treffer abbekommen: %d%s" % [
			stage, _time(), left, layout.goals, roundi(to.length()), where, count(Foe.NEST), hits.get(0, [0, 0])[1], calm]
	var mine: Array = hits.get(lab.koop.me(), [0, 0])
	return "BELAGERUNG   Lager %d   Zeit %s   Gebäude: noch %d von %d\nGegner: %d Bogenschützen-Trupps, %d Katapulte, %d Kanonen   Treffer abbekommen: %d durch Pfeile, %d durch Geschütze%s" % [
		stage, _time(), left, layout.goals, count(Foe.BOW), count(Foe.CATAPULT), count(Foe.CANNON), mine[0], mine[1], calm]
