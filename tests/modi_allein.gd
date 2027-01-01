extends SceneTree
## Die Modi allein und mit echten Eingaben: Menü, Katapult, Helikopter, Wechsel, zurück ins Hauptmenü.
##   godot --headless --path . --fixed-fps 60 -s tests/modi_allein.gd

var main: Node3D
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


func tap(code: Key) -> void:
	press(code, true)
	await run(2)
	press(code, false)
	await run(2)


func click() -> void:
	for on: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = on
		main.lab._unhandled_input(e)
		await run(2)


func _run() -> void:
	Settings.persist = false
	Settings.reset()
	main = load("res://main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	await _arena()
	await _siege()
	await _heli()
	await _defend()
	await _back()
	print("ERGEBNIS: ", "alles OK" if ok else "FEHLER")
	quit(0 if ok else 1)


func _begin(mode: String) -> void:
	main.menu.mode = mode
	main.play_solo()
	await run(5)


func foes() -> Array:
	return main.fighters.filter(func(f: Fighter) -> bool: return f.id < 0 and f.alive)


func _kill_all() -> void:
	for f: Fighter in foes():
		f._die(Vector3.ZERO)


func _arena() -> void:
	await _begin("arena")
	check("Arena: Runde 1 mit Messern", main.stage == 1 and foes().size() == 2 and foes()[0].weapon.length < 0.5, foes().size())
	main.player.hp = 50.0
	var was: Vector3 = main.player.pos
	_kill_all()
	await run(240)
	check("Arena: Runde 2, mehr Gegner", main.stage == 2 and foes().size() == 3, foes().size())
	check("Arena: etwas Leben zurück, gleicher Platz", main.player.hp > 60.0 and main.player.pos.distance_to(was) < 4.0, main.player.hp)
	main.player._die(Vector3.ZERO)
	await run(360)
	check("Arena: nach der Niederlage wieder Runde 1", main.stage == 1 and main.player.alive, main.stage)


func _siege() -> void:
	await _begin("belagerung")
	var lab: Lab = main.lab
	var m := lab.mission
	check("Belagerung: am Katapult", lab.who == m.catapult and m._engines.size() == 2)
	check("Belagerung: Kampf ist weg", main.fighters.is_empty() and not main.ground.visible)
	# Auf das erste Katapult der Gegner zielen, nur mit der Maus
	for i in 40:
		var way: Vector3 = m._engines[0].at - m.catapult.position
		m.catapult.look(Vector2((m.catapult.yaw - atan2(-way.x, -way.z)) / 0.0016, (m.catapult.far - Vector2(way.x, way.z).length()) / 0.22))
		await click()
		check("Belagerung: Stein fliegt", lab._stones.size() == 1) if i == 0 else null
		await run(420)
		if not m._engines[0].alive:
			break
	check("Belagerung: Katapult der Gegner getroffen", not m._engines[0].alive)
	# Das zweite muss noch stehen, sonst kann niemand zurückschießen.
	m._engines[1].alive = true
	var calm: int = m._engines[1].shots
	check("Belagerung: erst Ruhe", m.clock > LabMission.CALM or calm == 0, calm)
	m.clock = maxf(m.clock, LabMission.CALM - 0.5)
	await run(720)
	check("Belagerung: dann schießen sie zurück", m._engines[1].shots > 0, m._engines[1].shots)
	for k in 4:
		m._land(m.catapult.position)
	check("Belagerung: Katapult kaputt heißt verloren", m.over == 2)
	await run(460)
	check("Belagerung: gleiche Stufe noch einmal", m.over == 0 and m.stage == 1 and m.repairing(1) == 0.0)
	for b in lab.baus:
		for i in b.alive.size():
			if b.alive[i]:
				b.remove(i)
	for i in m._engines.size():
		m.wreck(i)
	await run(40)
	check("Belagerung: gewonnen", m.over == 1)
	await run(460)
	check("Belagerung: nächstes Lager ist größer", m.stage == 2 and m.layout.goals > 5, m.layout.goals)


func _heli() -> void:
	# Wechsel mitten im Spiel, wie aus dem Menü
	main.start_mode("heli")
	await run(5)
	var lab: Lab = main.lab
	var h := lab.mission.heli()
	check("Helikopter: man sitzt als Pilot darin", lab.who == h and not h.gunner and not h.grounded)
	var high := h.position.y
	press(KEY_W, true)
	await run(60)
	press(KEY_W, false)
	check("Helikopter: steigt", h.position.y > high + 2.0, h.position.y)
	h.button(MOUSE_BUTTON_LEFT, true)
	await run(20)
	h.button(MOUSE_BUTTON_LEFT, false)
	check("Helikopter: Raketen", lab.guns.shots.size() > 0)
	await tap(KEY_C)
	check("Helikopter: allein den Platz wechseln", h.gunner)
	await tap(KEY_E)
	await tap(KEY_F)
	await tap(KEY_M)
	check("Helikopter: man bleibt drin", lab.who == h)
	await tap(KEY_C)
	h.position = Vector3(0, 3, 50)
	h.vel = Vector3.DOWN * 40.0
	h._air = 5.0
	await run(30)
	check("Helikopter: nach dem Absturz geht es weiter", lab.who == h and h.position.y > 20.0, h.position)
	for b in lab.baus:
		for i in b.alive.size():
			if b.alive[i]:
				b.remove(i)
	var at := h.position
	await run(480)
	check("Helikopter: größere Basis, ohne Sprung", lab.mission.stage == 2 and h.position.distance_to(at) < 60.0, h.position.distance_to(at))


func _defend() -> void:
	main.start_mode("verteidigung")
	await run(5)
	var lab: Lab = main.lab
	check("Verteidigung: zu Fuß vor der Festung", lab.who == lab.player and lab.opt.defend and lab.baus.size() == 5)
	await run(400)
	check("Verteidigung: Welle 1", lab.waves.number == 1 and lab.alive > 50, lab.alive)
	await tap(KEY_TAB)
	check("Menü geht auf", lab._panel.visible)
	lab.jump_into("heli")
	await run(5)
	check("Verteidigung: Helikopter", lab.who is LabCraft)
	lab.jump_into("frei")
	await run(5)
	await click()
	check("Verteidigung: freie Kamera mit Explosion", lab.who == null)
	check("keine Zeitlupe im Koop", Engine.time_scale == 1.0)


func _back() -> void:
	main.to_menu()
	await run(3)
	check("zurück im Hauptmenü", main.lab == null and main.menu.visible and main.ground.visible and main.has_node("WorldEnvironment"))
	check("wieder 120 Schritte", Engine.physics_ticks_per_second == 120, Engine.physics_ticks_per_second)
	await _begin("kampf")
	check("Freier Kampf geht danach", main.playing and main.player != null and foes().size() == 4, foes().size())
