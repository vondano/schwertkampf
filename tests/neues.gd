extends "res://tests/modi_allein.gd"
## Einzelne Dinge in den Modi: Energieklinge, Rüstung, Rennen, Schrotflinte, späterer Einstieg,
## Tor, Visiere, Flugregler, Gelände, alle Belagerungswaffen und Flugkamera.
##   godot --headless --path . --fixed-fps 60 -s tests/neues.gd


func _tour() -> void:
	await _gear()
	await _rounds()
	await _gate()
	await _sights()
	await _tuning()
	await _land()
	await _weapons()
	await _start_later()


func _gear() -> void:
	await _begin("arena")
	var p: Fighter = main.player
	# Rennen
	for f: Fighter in foes():
		f.brain = null
		f.pos = Vector3(0, 0, -30)
	var ways := []
	for fast: bool in [false, true]:
		var was := p.pos
		press(KEY_S, true)
		press(KEY_SHIFT, fast)
		await run(60)
		press(KEY_S, false)
		press(KEY_SHIFT, false)
		await run(20)
		ways.append(was.distance_to(p.pos))
	check("Rennen ist schneller", ways[1] > ways[0] * 1.25, ways)
	# Rüstung: gleicher Hieb, weniger Schaden
	var armor: int = p.armor
	await tap(KEY_T)
	check("T wechselt die Rüstung", p.armor == (armor + 1) % 3, p.armor)
	# Energieklinge
	await tap(KEY_5)
	check("Energieklinge gewählt", p.weapon.energy)
	var foe: Fighter = foes()[0]
	var long := foe.weapon.length
	Combat.apply_chop(foe, long * 0.5)
	main._chop_effects(foe, foe.p[Fighter.TIP], long * 0.5)
	check("Waffe wird gekürzt", is_equal_approx(foe.weapon.length, maxf(long * 0.5, 0.25)), foe.weapon.length)
	# Mit echtem Schwung: hin und her durch den Gegner
	foe.hp = 500.0
	foe.pos = p.pos + p.forward() * 1.2
	for i in 400:
		p.brain = null
		p.aim = Vector2(sin(i * 0.25) * 1.4, 0.3)
		if not foe.alive:
			break
		await run(1)
	check("Energieklinge schneidet durch", not foe.alive, foe.hp)
	p.brain = main.player_brain


func _rounds() -> void:
	# Mischung: nicht einfach immer mehr
	var sizes := range(1, 41).map(func(n: int) -> int: return Arena.squad(n, 1).size())
	check("Runden sind gemischt", range(1, 20).any(func(i: int) -> bool: return sizes[i] < sizes[i - 1]) and sizes.min() > 0, sizes)
	main.menu.starts.arena = 9
	await _begin("arena")
	check("Arena: Einstieg bei Runde 9", main.stage == 9 and foes().size() == 6, [main.stage, foes().size()])
	var left := foes().size()
	await tap(KEY_F)
	check("Schrotflinte: ohne Schuss passiert nichts", foes().size() == left)
	main._kills = Arena.SHELL_KILLS - 1
	var foe: Fighter = foes()[0]
	var h := {"point": foe.pos, "damage": 999.0, "impulse": Vector3.ZERO, "zone": "Kopf", "bone": Fighter.TORSO, "power": 0.0, "sever": false, "t": 0.5, "force": 5.0, "pierce": false}
	Combat.apply_hit(main.player, foe, h)
	main._on_hit(main.player, foe, h)
	check("Schrotflinte: verdient", main.shells == 1)
	foe = foes()[0]
	foe.pos = main.player.pos + main.player.forward() * 2.0
	await run(3)
	foe.pos = main.player.pos + main.player.forward() * 2.0
	await tap(KEY_F)
	check("Schrotflinte: trifft und ist weg", main.shells == 0 and not foe.alive, foe.hp)
	main.menu.starts.arena = 30
	await _begin("arena")
	check("Arena: späte Runde stärker", foes().size() > 0 and Arena.health("mittel", 30) > Arena.KINDS.mittel.hp)


func _gate() -> void:
	main.menu.starts.verteidigung = 12
	await _begin("verteidigung")
	var lab: Lab = main.lab
	await run(400)
	check("Verteidigung: Einstieg bei Welle 12", lab.waves.number == 12 and lab.alive > 100, [lab.waves.number, lab.alive])
	var wall: LabBau = null
	for b in lab.baus:
		if b.plan.gate and (wall == null or b.at.z < wall.at.z):
			wall = b
	check("Festung hat ein Tor", wall != null)
	var i: int = wall.plan.gate.keys()[2]
	var gate := wall.at + wall.plan.pos[i]
	var p := lab.player
	# Von beiden Seiten hindurch, an der Mauer daneben nicht
	for dir: float in [-1.0, 1.0]:
		p.position = Vector3(gate.x, 0, gate.z - dir * 4.0)
		for k in 90:
			p.vel = Vector3(0, 0, dir * 5.0)
			p.step(1.0 / 60.0)
		check("durchs Tor laufen", (p.position.z - gate.z) * dir > 2.0, p.position)
	p.position = Vector3(gate.x + 6.0, 0, gate.z + 4.0)
	for k in 90:
		p.vel = Vector3(0, 0, -5.0)
		p.step(1.0 / 60.0)
	check("durch die Mauer nicht", p.position.z > gate.z, p.position)
	var before := Vector3(gate.x, 1.0, gate.z - 3.0)
	check("Gegner hält das Tor auf", wall.solid(gate) >= 0 and wall.ray(before, Vector3(0, 0, 1), 6.0) < 6.0)


func _sights() -> void:
	var lab: Lab = main.lab
	var p := lab.player
	lab.take(p)
	p.pick(0)
	var names := []
	for i in 4:
		p.button(MOUSE_BUTTON_RIGHT, true)
		await run(40)
		names.append([p.sight(), roundi(lab.camera.fov)])
		p.button(MOUSE_BUTTON_RIGHT, false)
		await tap(KEY_T)
	check("Visiere: drei verschiedene", names[1][0] == "reddot" and names[2][0] == "acog" and names[3][0] == "fernrohr" and names[2][1] < 20, names)
	p.pick(LabPlayer.SNIPER)
	p.button(MOUSE_BUTTON_RIGHT, true)
	var zoom := p._zoom()
	p.button(MOUSE_BUTTON_WHEEL_UP, true)
	check("Zielfernrohr: Mausrad zoomt", p._zoom() > zoom and p.gun == LabPlayer.SNIPER, p._zoom())
	p.button(MOUSE_BUTTON_RIGHT, false)
	p.button(MOUSE_BUTTON_WHEEL_UP, true)
	check("ohne Zielen wechselt es die Waffe", p.gun == LabPlayer.SNIPER - 1)


func _tuning() -> void:
	main.start_mode("heli")
	await run(5)
	var lab: Lab = main.lab
	var h := lab.mission.heli()
	await tap(KEY_G)
	check("Flugregler offen, Helikopter fliegt weiter", lab.tune.visible and lab.who == h)
	var slider: HSlider = lab.tune._rows.get_node("roll")
	slider.value = slider.max_value
	check("Regler wirkt", is_equal_approx(h._tuned("roll"), slider.max_value), h._tuned("roll"))
	var high := h.position.y
	press(KEY_W, true)
	await run(60)
	press(KEY_W, false)
	check("Steuern geht dabei", h.position.y > high + 1.0)
	var was := h.basis
	press(KEY_RIGHT, true)
	await run(20)
	press(KEY_RIGHT, false)
	check("Lenken mit Pfeiltasten", not h.basis.is_equal_approx(was))
	check("Werte als Text", "roll = " in LabTune.as_text() and "Standard" in LabTune.as_text())
	LabTune.reset("heli")
	check("Zurücksetzen", is_equal_approx(h._tuned("roll"), LabCraft.SPECS.heli.turn.y))
	await tap(KEY_G)
	check("Flugregler zu", not lab.tune.visible)


func _land() -> void:
	main.start_mode("belagerung")
	await run(5)
	var lab: Lab = main.lab
	# Alle Steine weg, dann rollt nur das Gelände
	_tear_down(lab)
	var from := lab.on_ground(Vector3(66, 0, -172))
	var s := lab.hurl(from + Vector3.UP * 3.0, Vector3.ZERO, 1.0)
	await run(420)
	check("Stein rollt bergab", s.node.position.z > from.z + 15.0 and s.node.position.y < from.y - 4.0, s.node.position - from)
	var off := lab.ground_ray(Vector3(0, 60, -60), Vector3(0, -0.5, -1).normalized(), 500.0)
	var hit := Vector3(0, 60, -60) + Vector3(0, -0.5, -1).normalized() * off
	check("Strahl trifft den Hang", absf(hit.y - lab.ground(hit)) < 0.3, hit)


func _weapons() -> void:
	main.start_mode("belagerung")
	await run(5)
	var lab: Lab = main.lab
	var c := lab.mission.catapult
	var helps := []
	for i in 3:
		helps.append(c.help)
		c.tick(0.016)
		await tap(KEY_Q)
	helps.sort()
	check("drei Zielhilfen", helps == [0, 1, 2], helps)
	c.help = LabCatapult.Help.ABOVE
	await run(40)
	check("Kamera von oben", lab.camera.position.y > 100.0)
	c.help = LabCatapult.Help.MARK
	for which in 4:
		await tap([KEY_1, KEY_2, KEY_3, KEY_4][which])
		for b in lab.baus:
			if b.left > b.plan.pos.size() * 0.8:
				var way := b.at - c.position
				c.yaw = atan2(-way.x, -way.z)
				c.far = Vector2(way.x, way.z).length()
				break
		await run(400)
		var left: int = lab.baus.reduce(func(sum: int, b: LabBau) -> int: return sum + b.left, 0)
		for shot in 3:
			c.arm = 0.0
			await click()
			check("%s muss laden" % LabCatapult.KINDS[which].name, c.arm > 0.9) if shot == 0 else null
			await run(20)
		await run(900)
		var now: int = lab.baus.reduce(func(sum: int, b: LabBau) -> int: return sum + b.left, 0)
		check("%s zerstört etwas" % LabCatapult.KINDS[which].name, now < left, left - now)
	# Flugkamera: fliegt mit und bleibt vor dem Einschlag stehen
	await tap(KEY_1)
	await tap(KEY_C)
	c.arm = 0.0
	await click()
	check("Flugkamera fliegt mit", not c._ride.is_empty())
	var end: Vector3 = c._ride.goal
	while c._ride and c._ride.time < c._ride.until:
		await run(1)
	await run(30)
	var gap := lab.camera.position.distance_to(end)
	check("Flugkamera steht vor dem Einschlag", gap > 8.0 and gap < 45.0, gap)
	await run(240)
	check("danach zurück am Katapult", c._ride.is_empty() and lab.camera.position.distance_to(c.position) < 25.0)


func _start_later() -> void:
	main.menu.starts.belagerung = 6
	main.start_mode("belagerung")
	await run(5)
	var m: LabMission = main.lab.mission
	check("Belagerung: Einstieg bei Lager 6", m.stage == 6 and m.layout.foes.any(func(f: Array) -> bool: return f[0] == LabMission.Foe.CANNON), m.stage)
	m.clock = 300.0
	await run(5)
	check("Belagerung: alle Geschütze da", m.count(LabMission.Foe.CANNON) == 4 and m.count(LabMission.Foe.CATAPULT) == 6)
	main.menu.starts.heli = 8
	main.start_mode("heli")
	await run(5)
	m = main.lab.mission
	check("Helikopter: Einstieg bei Basis 8", m.stage == 8 and m.count(LabMission.Foe.NEST) == 10, m.stage)
	main.to_menu()
	await run(3)
	check("Versionsnummer im Menü", main.menu.get_node("Version").text.contains(Net.version()) and main.menu.get_node("Version").visible)
