extends SceneTree
## Test für Figur, Bodenwaffen, Fluggeräte, Killstreaks, Verteidigung und Level-Editor:
##   godot --headless --path . --fixed-fps 60 -s tests/arsenal.gd

var lab: Lab
var ok := true


func _initialize() -> void:
	_run.call_deferred()


func check(what: String, good: bool, info: Variant = "") -> void:
	ok = ok and good
	print("OK     " if good else "FEHLER ", what, "  ", info)


func run(steps: int) -> void:
	for i in steps:
		await process_frame


func press(code: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func layout(n: int) -> void:
	lab.edit("layout", n)
	await run(3)


func _run() -> void:
	Settings.persist = false
	# Ein eigenes Level des Spielers darf der Test nicht überschreiben.
	var old := FileAccess.get_file_as_string(LabEditor.FILE) if FileAccess.file_exists(LabEditor.FILE) else ""
	lab = load("res://lab.tscn").instantiate()
	root.add_child(lab)
	await run(3)
	check("Start zu Fuß", lab.who == lab.player)
	await _guns()
	await _walk()
	await _crafts()
	await _streaks()
	await _defend()
	await _editor()
	if old != "":
		FileAccess.open(LabEditor.FILE, FileAccess.WRITE).store_string(old)
	elif FileAccess.file_exists(LabEditor.FILE):
		DirAccess.remove_absolute(LabEditor.FILE)
	print("ERGEBNIS: ", "alles OK" if ok else "FEHLER")
	quit(0 if ok else 1)


## Zielt auf den nächsten stehenden Gegner
func aim_low() -> void:
	var p := lab.player
	var best := Vector3.INF
	for g in lab.groups:
		for i in g.pos.size():
			if g.alive[i] and (g.at + g.pos[i] - p.position).length() < (best - p.position).length():
				best = g.at + g.pos[i]
	for n in 4:
		var way := best + Vector3.UP * 1.1 - lab.camera.position
		p.yaw = atan2(-way.x, -way.z)
		p.pitch = atan2(way.y, Vector2(way.x, way.z).length())
		p._camera(1.0)


func _guns() -> void:
	lab.edit("count", 400)
	await layout(0)
	for i in LabGuns.GUNS.size():
		lab.restart()
		await run(2)
		lab.player.place(Vector3(0, 0, 7), 0.0)
		lab.player.pick(i)
		lab.player._wait = 0.0
		aim_low()
		var before := lab.alive
		lab.player.button(MOUSE_BUTTON_LEFT, true)
		await run(50)
		lab.player.button(MOUSE_BUTTON_LEFT, false)
		await run(30)
		check("Waffe %s trifft" % LabGuns.GUNS[i].name, lab.alive < before, before - lab.alive)
	# Auch langsame Geschosse dürfen nie durch jemanden hindurchfliegen
	for i: int in [6, 8]:
		var missed := 0
		for n in 15:
			lab.restart()
			await run(2)
			lab.player.place(Vector3(0, 0, 7), 0.0)
			lab.player.pick(i)
			aim_low()
			lab.player._shoot()
			await run(28)
			missed += 1 if lab.kills == 0 else 0
		check("%s: 15 gezielte Schüsse" % LabGuns.GUNS[i].name, missed == 0, "%d daneben" % missed)
	# Fliegende treffen
	lab.restart()
	await run(2)
	var g := lab.groups[0]
	lab.to_body(lab._take(g, 0), Vector3(0, 10, 0))
	await run(20)
	var hit := {}
	for i: int in lab._lying:
		var spot := lab._where(lab._lying[i]) + Vector3.UP * 0.9
		var from := spot + Vector3(0, 12, 0.1)
		hit = lab.trace(from, (spot - from).normalized(), 60)
		if hit.what == "luft":
			var was: Vector3 = lab._lying[i].push
			lab.strike(hit, spot, Vector3(30, 0, 0), 0.0)
			var turned := false
			for k: int in lab._lying:
				turned = turned or lab._lying[k].push.x > was.x + 10.0
			check("Schuss lenkt Fliegende um", turned)
	for rag in lab._rags:
		var from: Vector3 = rag.pts[0] + Vector3(0, 9, 0.1)
		hit = lab.trace(from, (rag.pts[0] - from).normalized(), 60)
	check("Fliegende sind treffbar", hit.get("what") in ["luft", "puppe"], hit.get("what"))
	# Pfeil bleibt in der Wand stecken und fällt mit ihr
	await layout(1)
	lab.groups.clear()
	var b := lab.baus[0]
	lab.guns.launch(LabGuns.GUNS[6], b.at + Vector3(0, 1.5, 6), Vector3(0, 0, -48))
	await run(20)
	check("Pfeil steckt in der Mauer", lab.guns.shots.size() == 1 and lab.guns.shots[0].bau == b)
	lab.explode(b.at + Vector3(0, 1.5, 0.5), 4.0, 1.0)
	await run(20)
	check("Pfeil fällt mit der Mauer", lab.guns.shots.is_empty())


func _walk() -> void:
	await layout(1)
	lab.groups.clear()
	var b := lab.baus[0]
	var p := lab.player
	p.place(b.at + Vector3(0, 0, 4), 0.0)
	press(KEY_W, true)
	await run(150)
	check("Mauer hält die Figur auf", p.position.z > b.at.z + 0.3, p.position - b.at)
	press(KEY_W, false)
	p.place(b.at + Vector3(0, 5, 0), 0.0)
	await run(90)
	check("Man kann auf der Mauer stehen", absf(p.position.y - 3.6) < 0.2, p.position.y)
	lab.explode(b.at + Vector3(0, 1.0, 0.3), 5.0, 1.0)
	await run(150)
	check("Ohne Mauer fällt man", p.position.y < 1.0, p.position.y)
	press(KEY_F, true)
	press(KEY_F, false)
	check("F: freie Kamera", lab.who == null)
	press(KEY_F, true)
	press(KEY_F, false)
	check("F: zurück zu Fuß", lab.who == p)


func _crafts() -> void:
	await layout(Lab.WIDE)
	check("Gelände mit Gegnern", lab.alive > 200 and lab.baus.size() == 11, lab.alive)
	for c in lab.crafts:
		lab.restart()
		await run(2)
		lab.player.place(c.position * Vector3(1, 0, 1) + Vector3(3, 0, 0), 0.0)
		lab.player.key(KEY_E)
		check("%s: einsteigen" % c.spec.name, lab.who == c)
		# Vom Boden abheben
		press(KEY_W, true)
		press(KEY_SPACE, true)
		for i in 700:
			if not c.spec.has("rotor") and c.speed > c.spec.speed[1] * 0.8:
				c._stick.y = 0.5 if (-c.basis.z).y < 0.25 else 0.0
			await process_frame
			if lab.who != c or c.position.y > 30.0:
				break
		press(KEY_W, false)
		press(KEY_SPACE, false)
		check("%s: hebt ab" % c.spec.name, lab.who == c and c.position.y > 20.0, c.position)
		lab.jump_into(c.kind)
		await run(120)
		check("%s: fliegt ruhig" % c.spec.name, lab.who == c and c.position.y > 10.0 and c.position.is_finite(), c.position)
		# Lenken: Rechts rollen/drehen wirkt
		var was := c.basis
		for i in 25:
			c.look(Vector2(25, 0))
			await process_frame
		check("%s: Maus lenkt" % c.spec.name, was.x.angle_to(c.basis.x) > 0.25, was.x.angle_to(c.basis.x))
		c.key(KEY_T)
		check("%s: kein Wärmebild für Piloten" % c.spec.name, not c.hot)
		lab.jump_into(c.kind)
		await run(5)
		c.key(KEY_C)
		c.key(KEY_T)
		check("%s: Schütze mit Wärmebild" % c.spec.name, c.gunner and c.hot)
		# Der Schütze sitzt im Flieger und der fliegt weiter
		var low := INF
		var near := INF
		for i in 900:
			await process_frame
			if lab.who != c:
				break
			low = minf(low, c.position.y)
			near = minf(near, Vector2(c.position.x, c.position.z + 30).length())
		check("%s: Schütze stürzt nicht ab" % c.spec.name, lab.who == c and low > 5.0, [low, near])
		# Jede Waffe beider Plätze abfeuern
		for seat in 2:
			for w in c._weapons().size():
				var n: int = lab.guns.shots.size() + lab._shots.size() + c._shots
				c.weapon = w
				c._wait = [0.0, 0.0]
				c._fire_slot(0, c._weapons()[w])
				check("%s: %s feuert" % [c.spec.name, c._weapons()[w].name], lab.guns.shots.size() + lab._shots.size() + c._shots > n)
			c.key(KEY_C)
		await run(30)
		c.key(KEY_E)
		check("%s: Ausstieg mit Fallschirm" % c.spec.name, lab.who == lab.player and lab.player.chute and c.grounded)
		check("%s: Bild wieder normal" % c.spec.name, not lab._sight.bright)
	# Bombe landet, wo das Visier hinzeigt
	lab.restart()
	await run(2)
	for c in lab.crafts:
		if c.kind in ["jet", "doppel"]:
			lab.guns.clear()
			lab.jump_into(c.kind)
			await run(20)
			c.key(KEY_C)
			await run(5)
			var spot := c.bomb_spot()
			c._discharge(c._weapons()[0])
			var s := lab.guns.shots[-1]
			await run(1)
			var last := s.pos
			for i in 900:
				if not lab.guns.shots.has(s):
					break
				last = s.pos
				await process_frame
			check("%s: Bombe trifft das Visier" % c.spec.name, Vector2(last.x - spot.x, last.z - spot.z).length() < 5.0, [last, spot])
			lab.take(lab.player)
	# Pilotenwaffen im Anflug: Nase auf eine Gruppe halten
	for kind: String in ["heli", "jet", "doppel", "drohne"]:
		lab.restart()
		await run(2)
		var g := lab.groups[0]
		for other in lab.groups:
			if not other.fixed and other.at.length() < 60.0:
				g = other
		lab.jump_into(kind)
		var c: LabCraft = lab.who
		c.position = g.at + (Vector3(0, 130, 420) if kind == "jet" else Vector3(0, 25, 60))
		c._trigger[0] = true
		for i in 110:
			c.basis = Basis.looking_at(g.at + Vector3.UP - lab.camera.position)
			c._cam = c.basis
			c.vel = -c.basis.z * (90.0 if kind == "jet" else 8.0)
			await process_frame
			if lab.who != c:
				break
		check("%s: Pilotenwaffe trifft im Anflug" % c.spec.name, lab.kills > 5, lab.kills)
		lab.take(lab.player)
		await run(60)
	# Absturz in den Boden
	var jet: LabCraft = lab.crafts[1]
	lab.jump_into("jet")
	jet.position = Vector3(0, 30, 200)
	jet.basis = Basis(Vector3.RIGHT, -1.2)
	await run(60)
	check("Absturz: zurück zu Fuß", lab.who == lab.player and jet.grounded)
	# Rand der Karte: dreht um
	lab.jump_into("jet")
	jet.position = Vector3(0, 200, -1290)
	var far := 0.0
	for i in 1500:
		await process_frame
		far = maxf(far, Vector2(jet.position.x, jet.position.z).length())
	check("Jet dreht am Rand um", lab.who == jet and far < 2100.0 and Vector2(jet.position.x, jet.position.z).length() < 1300.0, [far, jet.position])
	lab.take(lab.player)


func _streaks() -> void:
	lab.restart()
	await run(3)
	press(KEY_M, true)
	press(KEY_M, false)
	check("Cruise Missile gestartet", lab.who == lab.missile)
	var mid := lab.groups[0].at
	for i in 700:
		if lab.missile._flying:
			lab.missile.way = (mid - lab.missile.position).normalized()
			if i == 60:
				lab.missile.button(MOUSE_BUTTON_LEFT, true)
		await process_frame
		if lab.who == lab.player:
			break
	check("Cruise Missile schlägt ein, dann zu Fuß", lab.who == lab.player and lab.kills > 10, lab.kills)
	lab.restart()
	await run(3)
	press(KEY_N, true)
	press(KEY_N, false)
	check("AC-130 mit Wärmebild", lab.who == lab.gunship and lab._sight.bright)
	for gun in 3:
		var was := lab.kills
		var g := lab.groups[0]
		for other in lab.groups:
			if other.left > g.left and not other.fixed:
				g = other
		lab.gunship.gun = gun
		lab.gunship._fire = true
		for i in 200:
			var way := (g.at - lab.camera.position).normalized()
			# Kamera auf die Gruppe: Winkel aus der Lage zum Kreismittelpunkt
			var local := Basis.looking_at(lab.gunship.center - lab.gunship.position).inverse() * way
			lab.gunship._yaw = atan2(-local.x, -local.z)
			lab.gunship._pitch = asin(local.y)
			await process_frame
		lab.gunship._fire = false
		await run(60)
		check("AC-130 %s trifft" % LabGunship.GUNS[gun].name, lab.kills > was, lab.kills - was)
	lab.gunship.key(KEY_E)
	check("AC-130 verlassen", lab.who == lab.player)


func _defend() -> void:
	lab.edit("defend", true)
	await run(4)
	check("Verteidigung wechselt in die Festung", lab.opt.layout == Lab.FORT and lab.alive == 0)
	check("Killstreak muss verdient werden", not lab.waves.spend("rakete"))
	await run(int(LabWaves.PAUSE * 60) + 30)
	check("Welle 1 kommt", lab.waves.number == 1 and lab.alive == 100, lab.alive)
	var stones := 0
	for b in lab.baus:
		stones += b.alive.count(1)
	# Näher heran, damit der Test nicht ewig dauert
	for g in lab.groups:
		g.at.z += 95.0
	await run(1500)
	var rest := 0
	for b in lab.baus:
		rest += b.alive.count(1)
	check("Gegner hacken sich durch", rest < stones, stones - rest)
	for i in 4000:
		await process_frame
		if lab.waves.life < 100.0:
			break
	check("Sie kommen zur Fahne", lab.waves.life < 100.0, lab.waves.life)
	for g in lab.groups:
		for i in g.pos.size():
			if g.alive[i]:
				lab.to_body(lab._take(g, i), Vector3.UP * 3)
	await run(3)
	check("Killstreak verdient", lab.waves.stock.rakete >= 1 and lab.waves.spend("rakete"), lab.waves.stock)
	await run(int(LabWaves.PAUSE * 60) + 30)
	check("Welle 2 ist größer", lab.waves.number == 2 and lab.alive == 140, lab.alive)
	lab.waves.life = 0.001
	for g in lab.groups:
		g.at = lab.waves.goal
	await run(10)
	check("Niederlage", lab.waves.lost)
	lab.edit("defend", false)
	await run(3)


func _editor() -> void:
	var e := lab.editor
	lab.jump_into("editor")
	await run(4)
	e.parts.clear()
	e._changed()
	e.choose(0)
	e.press(Vector3(-10, 0, -10))
	e.release(Vector3(10, 0, -10))
	e.choose(1)
	e.press(Vector3(-30, 0, -40))
	e.release(Vector3(-30, 0, -70))     # senkrecht zur ersten
	e.choose(3)
	e.press(Vector3(-30, 0, -55))
	e.press(Vector3(0, 0, -10))
	e.choose(2)
	e.press(Vector3(20, 0, -30))
	e.choose(4)
	e.press(Vector3(20, 0, -50))
	e.choose(5)
	e.press(Vector3(0, 0, -30))
	e.choose(6)
	e.press(Vector3(5, 0, 5))
	e._write_note("Hier soll \"ein Dorf\" hin")
	await run(3)
	check("Editor: 4 Bauwerke", lab.baus.size() == 4 and e.parts.size() == 6, [lab.baus.size(), e.parts.size()])
	var castle := lab.baus[1]
	check("Burgmauer steht quer", castle.plan.box.size.z > 28.0 and castle.plan.box.size.x < 6.0, castle.plan.box.size)
	var wood := castle.query(Vector3(-30, 1.5, -55), 0.5).all(func(h: Array) -> bool: return castle.plan.half[h[1]].x < 0.3)
	check("Holztor in der Burgmauer", wood and not castle.query(Vector3(-30, 1.5, -46), 0.9).is_empty())
	check("Tor in der Mauer", lab.baus[0].query(Vector3(0, 1.2, -10), 0.5).is_empty() and not lab.baus[0].query(Vector3(4, 1.2, -10), 0.5).is_empty())
	check("Gruppe steht", lab.alive >= int(lab.opt["size"]), lab.alive)
	var words := e.text()
	var before := e.parts.duplicate(true)
	e.parts.clear()
	check("Speichern und Laden", e.read(FileAccess.get_file_as_string(LabEditor.FILE)) and JSON.stringify(e.parts) == JSON.stringify(before))
	check("Unsinn wird abgelehnt", not e.read("Hallo") and e.parts.size() == 6)
	print(words)
	e.erase(Vector3(20, 0, -30))
	await run(3)
	check("Löschen", lab.baus.size() == 3)
	e.key(KEY_E)
	await run(3)
	check("Ausprobieren", lab.who == lab.player and lab.baus.size() == 3)
	lab.explode(castle.at + Vector3.UP * 2, 7.0, 1.0)
	lab.explode(lab.baus[1].at + Vector3.UP * 2, 7.0, 1.0)
	await run(200)
	var old := lab.baus[1].alive.count(1)
	check("Eigenes Bauwerk zerstörbar", old < lab.baus[1].plan.pos.size(), old)
