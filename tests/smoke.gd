extends SceneTree
## Selbsttest, zwei unabhängige Teile (können parallel laufen):
##   godot --headless --path . --fixed-fps 60 -s tests/smoke.gd -- ki
##   ... -- maus
##   ... -- gore
##   ... -- waffen
##   ... -- stich
##   ... -- gruppe
##   ... -- ziel
##   ... -- menue
##   ... -- block
##   ... -- stichblock
##   ... -- ausholen
##   ... -- treffer

## Übungspuppe: steht still, Schwert zur Seite
class DummyBrain extends RefCounted:
	func think(f: Fighter, _enemy: Fighter, _dt: float) -> void:
		f.move = Vector2.ZERO
		f.aim = Vector2(1.9, -0.6)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Settings.persist = false    # die eigenen Werte nicht anfassen
	Settings.reset()
	Settings.put("anzahl", 1)
	Settings.put("leben", 100)
	var main: Node3D = load("res://main.tscn").instantiate()
	if main.get_script() == null or not main.get_script().can_instantiate():
		print("ERGEBNIS: FEHLER (Skripte laden nicht)")
		quit(1)
		return
	root.add_child(main)
	main.play_solo()
	await process_frame
	var ok: bool = false
	if "maus" in OS.get_cmdline_user_args():
		ok = await _mouse(main)
	elif "stich" in OS.get_cmdline_user_args():
		ok = await _stabs(main)
	elif "gruppe" in OS.get_cmdline_user_args():
		ok = await _crowd(main)
	elif "ziel" in OS.get_cmdline_user_args():
		ok = await _targets(main)
	elif "block" in OS.get_cmdline_user_args():
		ok = await _blocks(main)
	elif "stichblock" in OS.get_cmdline_user_args():
		ok = await _stab_blocks(main)
	elif "ausholen" in OS.get_cmdline_user_args():
		ok = await _windups(main)
	elif "treffer" in OS.get_cmdline_user_args():
		ok = await _touches(main)
	elif "menue" in OS.get_cmdline_user_args():
		ok = await _tuning(main)
	elif "gore" in OS.get_cmdline_user_args():
		ok = await _gore(main)
	elif "waffen" in OS.get_cmdline_user_args():
		ok = await _weapons(main)
	else:
		ok = await _ai(main)
	print("ERGEBNIS: ", "OK" if ok else "FEHLER")
	quit(0 if ok else 1)


func _ai(main: Node3D) -> bool:
	var stats := {"clash": 0, "hits": 0, "dmg": 0.0, "max": 0.0, "zones": {}}
	main.combat.clashed.connect(func(_a: Fighter, _b: Fighter, _p: Vector3, _r: Vector3, _x: Vector3, _y: Vector3) -> void: stats.clash += 1)
	main.combat.hit.connect(func(_a: Fighter, _v: Fighter, h: Dictionary) -> void:
		var d: float = h.damage
		var z: String = h.zone + ("+ab" if h.sever else "")
		stats.hits += 1
		stats.dmg += d
		stats.max = maxf(stats.max, d)
		stats.zones[z] = stats.zones.get(z, 0) + 1)
	var shots := OS.get_environment("SHOTS")
	var broken := false
	for i in 60 * 120:
		if main.player.brain is PlayerBrain:
			main.player.brain = AiBrain.new()
		await process_frame
		if main.player == null:
			continue
		for f: Fighter in main.fighters:
			for q in f.p:
				broken = broken or not q.is_finite() or q.length() > 200.0
		if shots:
			# Nur kurz vor einem Bild rendern. Braucht --fixed-fps.
			RenderingServer.render_loop_enabled = i % 80 >= 75 and i < 1300
		if shots and i % 80 == 79 and i < 1300:
			root.get_texture().get_image().save_png("%s/f%04d.png" % [shots, i])
	print("KI-Kampf 120 s: ", stats, " Siege ", main.wins, ":", main.losses)
	return not broken and stats.hits > 5 and stats.clash > 5 and main.wins + main.losses > 1


## Mausschwung gegen einen Gegner, der nur dasteht
func _mouse(main: Node3D) -> bool:
	var dummy: Fighter = main.fighters[1]
	dummy.brain = DummyBrain.new()
	dummy.pos = Vector3(0, 0, 0.6)
	main.player.brain.add_mouse(Vector2(300, 30))
	for i in 40:
		await process_frame
	for i in 8:
		main.player.brain.add_mouse(Vector2(-90, 8))
		await process_frame
	var peak := 0.0
	for i in 30:
		await process_frame
		peak = maxf(peak, main.player.tip_speed)
		if OS.get_environment("SHOTS") and i % 3 == 0:
			root.get_texture().get_image().save_png("%s/m%02d.png" % [OS.get_environment("SHOTS"), i])
	print("Mausschwung: Gegner-HP ", dummy.hp, " Spitze max ", peak, " Winkel ", main.player.sword)
	return main.player.sword.x < -0.5 and peak > 4.0 and dummy.hp < 100.0


## Trennt jeden Knochen einzeln ab und prüft, dass nichts zerreißt.
func _gore(main: Node3D) -> bool:
	var ok := true
	for bone in Fighter.BONES.size():
		if bone in [2, 3]:
			continue
		main.start_round()
		var f: Fighter = main.fighters[1]
		f.brain = DummyBrain.new()
		await process_frame
		f.take_hit(1.0, Vector3(6, 1, 0), bone, 0.5, 30.0, true)
		var arm: bool = bone in Fighter.ARMS
		ok = ok and f.alive == arm and (not arm or f.cuts.has(bone))
		if arm:
			# zweiter Arm auch ab: dann ist Schluss
			f.take_hit(1.0, Vector3(6, 1, 0), 4 if bone >= 6 else 6, 0.5, 30.0, true)
			ok = ok and not f.alive
		for i in 120:
			await process_frame
			if i % 15 == 0 and f.body:
				f.body.cut(randi() % f.body.segs.size(), randf(), Vector3(5, 0, 2))
		for q in f.body.pts:
			ok = ok and q.is_finite() and q.y > -0.1 and q.length() < 20.0
		for l in f.body._links:
			ok = ok and absf(f.body.pts[l[0]].distance_to(f.body.pts[l[1]]) - l[2]) < 0.12
		print("Knochen ", bone, " Teile ", f.body.segs.size(), " ", ok)
	return ok


## Derselbe Mausschwung mit jeder Waffe
func _weapons(main: Node3D) -> bool:
	var hurt := {}
	for key: String in Weapon.PRESETS:
		main._choose_weapon(Weapon.preset(key))
		main.start_round()
		await process_frame
		var dummy: Fighter = main.fighters[1]
		dummy.brain = DummyBrain.new()
		dummy.pos = Vector3(0, 0, 1.4 - 0.75 * main.my_weapon.length)
		main.player.brain._mouse = Vector2.ZERO
		main.player.aim = Vector2(1.4, 0.2)
		for i in 60:
			await process_frame
		main.player.aim = Vector2(-1.4, 0.2)
		var peak := 0.0
		var time := 0.0
		for i in 90:
			await process_frame
			peak = maxf(peak, main.player.tip_speed)
			if time == 0.0 and main.player.sword.x < -1.0:
				time = i / 60.0
		hurt[key] = 100.0 - dummy.hp
		print("%-13s Spitze %.1f m/s, Schwung %.2f s, Schaden %.0f, abgetrennt %s, lebt %s" % [
			key, peak, time, hurt[key], dummy.cuts, dummy.alive])
	return hurt.values().min() > 0.0


func _click(button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	root.push_input(e)


## Stellt den Zielpunkt im Bild auf einen Punkt der Welt.
func _point_at(main: Node3D, at: Vector3) -> void:
	for i in 60:
		main.player.aim = main.player.aim.clamp(Vector2(-1.2, -0.7), Vector2(1.2, 1.2))
		var now: Vector2 = main.camera.unproject_position(main.player.tip_at(main.player.aim))
		var off: Vector2 = main.camera.unproject_position(at) - now
		main.player.aim += Vector2(off.x, -off.y) * 0.002


## Rechtsklick sticht dorthin, wo der Zielpunkt steht
func _stabs(main: Node3D) -> bool:
	var ok := true
	for key: String in Weapon.PRESETS:
		for tempo: float in [1.0, 1.5, 3.0]:
			var line := "%-13s Tempo %.1f" % [key, tempo]
			for on_target: bool in [true, false]:
				main._choose_weapon(Weapon.preset(key, tempo))
				main.start_round()
				var dummy: Fighter = main.fighters[1]
				dummy.brain = DummyBrain.new()
				dummy.pos = Vector3(0, 0, 0.8 - main.my_weapon.length)
				for i in 60:
					await process_frame
				var rest: float = (main.player.p[Fighter.TIP] - main.player.pos).dot(main.player.forward())
				_point_at(main, dummy.p[Fighter.CHEST] + Vector3.DOWN * 0.15 + (Vector3.ZERO if on_target else main.player.right() * 0.75))
				for i in 20:
					await process_frame
				var before: Vector2 = main.player.aim
				var start: Vector3 = main.player.pos
				var goal: Vector3 = main.stab_mark()
				_click(MOUSE_BUTTON_LEFT, true)
				var done := 0
				var miss := INF
				var far := 0.0
				for i in 60:
					await process_frame
					var c := Geometry3D.get_closest_point_to_segment(goal, main.player.p[Fighter.GRIP], main.player.p[Fighter.TIP])
					miss = minf(miss, c.distance_to(goal))
					far = maxf(far, (main.player.p[Fighter.TIP] - start).dot(main.player.forward()))
					if done == 0 and dummy.hp < 100.0:
						done = i + 1
				if on_target:
					line += " Schaden %3.0f nach %2d Bildern, Reichweite %.2f m" % [100.0 - dummy.hp, done, far]
				else:
					line += ", daneben gezielt: Schaden %.0f" % (100.0 - dummy.hp)
				line += ", Abstand zum Zielpunkt %.2f" % miss
				ok = ok and (dummy.hp < 100.0) == on_target and miss < 0.15 and not main.player.stab \
						and main.player.aim.distance_to(before) < 0.01
			print(line)
	return _finish_stances(await _stances(main)) and ok


func _finish_stances(ok: bool) -> bool:
	print("Haltungen: ", ok)
	return ok


## Rechtsklick wechselt die Haltung, ein Stich führt in dieselbe zurück.
func _stances(main: Node3D) -> bool:
	var ok := true
	main.start_round()
	main.fighters[1].brain = DummyBrain.new()
	main.fighters[1].pos = Vector3(0, 0, -6)
	for block: bool in [false, true, false]:
		if main.player_brain.blocking != block:
			_click(MOUSE_BUTTON_RIGHT, true)
		for i in 40:
			await process_frame
		_click(MOUSE_BUTTON_LEFT, true)
		var stabbed := false
		var pushed := false
		for i in 60:
			await process_frame
			stabbed = stabbed or main.player.stab
			pushed = pushed or main.player.bash
		ok = ok and stabbed != block and pushed == block    # im Block gibt es keinen Stich
		ok = ok and main.player.block == block and main.player.extend != block and (main.player.blocking() > 0.9) == block
	return ok


## Durchschlagen, Verhalten und Rechenzeit bei vielen Gegnern
func _crowd(main: Node3D) -> bool:
	var ok := true
	# Drei nebeneinander, ein Schwung
	Settings.put("anzahl", 3)
	Settings.put("leben", 300)
	var struck := {}
	for key: String in ["Schwert", "Streitkolben"]:
		main._choose_weapon(Weapon.preset(key, 1.5))
		main.start_round()
		for i in 3:
			main.fighters[i + 1].brain = DummyBrain.new()
			main.fighters[i + 1].pos = Vector3((i - 1) * 0.95, 0, 0.75 + absf(i - 1) * 0.35)
		main.player.aim = Vector2(1.7, 0.1)
		for i in 60:
			await process_frame
		main.player.aim = Vector2(-1.7, 0.1)
		for i in 12:
			await process_frame
		var lost: Array = main.fighters.slice(1).map(func(f: Fighter) -> int: return int(300 - f.hp))
		struck[key] = lost.filter(func(x: int) -> bool: return x > 0).size()
		print("%s: Schaden links nach rechts %s" % [key, lost])
	ok = await _blunt(main) and ok
	ok = ok and struck["Schwert"] > struck["Streitkolben"] and struck["Streitkolben"] > 0

	# 12 und 24 Gegner gegen einen unsterblichen Spieler, der kämpft
	main._choose_weapon(Weapon.preset("Schwert", 1.5))
	for many: int in [12, 24]:
		Settings.put("anzahl", 12)
		Settings.put("leben", 40)
		main._slots = {1: 0} if many == 12 else {1: 0, 2: 1}
		main.start_round()
		main.player.brain = AiBrain.new()
		var spent := 0
		var frames := 0
		var most := 0
		var fallen := false
		var front := 0
		var seen := 0
		for i in 60 * 12:
			for f: Fighter in main.fighters:
				if f.team == 0:
					f.hp = 100.0
			# Ein Mitspieler fällt, während auf ihn ausgeholt wird: Diese Gegner
			# dürfen den Schlag nicht beim anderen zu Ende führen.
			if many == 24 and i >= 300 and not fallen:
				var mate: Fighter = main.fighters[1]
				var on_mate: Array = main.fighters.filter(func(f: Fighter) -> bool:
					return f.id < 0 and f.alive and f.brain.victim == mate and f.brain.state == AiBrain.State.WINDUP)
				if on_mate.size() == 2:
					fallen = true
					mate.take_hit(999.0, Vector3.ZERO, 0, 0.5, 0.0, false)
			var t0 := Time.get_ticks_usec()
			main._physics_process(1.0 / 120.0)      # ein zusätzlicher Schritt, nur zum Messen
			spent += Time.get_ticks_usec() - t0
			frames += 1
			await process_frame
			var busy := {}
			for f: Fighter in main.fighters:
				if f.alive and f.id < 0 and f.brain.victim:
					if f.brain.state != AiBrain.State.GUARD:
						busy[f.brain.victim] = busy.get(f.brain.victim, 0) + 1
					if i > 240:
						seen += 1
						front += int(absf(Targeting.side(f.brain.victim, f, f.brain.victim.yaw)) < 1.6)
			most = maxi(most, busy.values().max() if busy else 0)
		var alive: int = main.fighters.filter(func(f: Fighter) -> bool: return f.alive and f.id < 0).size()
		print("%d Gegner: %.2f ms pro Schritt (120 pro Sekunde), höchstens %d Angreifer je Spieler, %d %% vor dem Spieler, %d übrig" % [
			many, spent / 1000.0 / frames, most, 100 * front / maxi(seen, 1), alive])
		print("   Mitspieler gefallen: ", fallen)
		ok = ok and most <= 3 and fallen == (many == 24)
	return await _surround(main) and ok


## Der Streitkolben darf nicht durch den Körper hindurch, löst sich aber beim Zurückziehen.
func _blunt(main: Node3D) -> bool:
	Settings.put("anzahl", 1)
	main._choose_weapon(Weapon.preset("Streitkolben", 1.5))
	main.start_round()
	var foe: Fighter = main.fighters[1]
	foe.brain = DummyBrain.new()
	foe.pos = Vector3(0, 0, 1.0)
	main.player.aim = Vector2(1.5, 0.1)
	for i in 60:
		foe.pos = Vector3(0, 0, 1.0)
		await process_frame
	var stuck_frames := 0
	var side := INF
	for i in 45:
		foe.pos = Vector3(0, 0, 1.0)        # wird nicht weggeschoben, also bleibt er im Weg
		main.player.aim += Vector2(-0.15, 0)
		await process_frame
		stuck_frames += int(main.player.stuck != null)
		side = minf(side, main.player.sword.x)
	main.player.aim += Vector2(0.6, 0)
	for i in 20:
		await process_frame
	var free: bool = main.player.stuck == null and main.player.sword.x > side + 0.2
	print("Streitkolben: hängt %d von 45 Bildern, kommt bis Winkel %.2f, nach dem Zurückziehen frei: %s, Schaden %.0f" % [
		stuck_frames, side, free, foe.max_hp - foe.hp])
	return stuck_frames > 20 and side > -0.4 and free and foe.hp < foe.max_hp


## Der Spieler steht, dreht sich dann um: Die Gruppe kommt nach, aber nicht sofort.
func _surround(main: Node3D) -> bool:
	Settings.put("anzahl", 12)
	Settings.put("gegnerwaffe", 3)      # Streitkolben trennen nichts ab
	main._slots = {1: 0}
	main.start_round()
	main.player.brain = DummyBrain.new()
	var share := []
	for i in 60 * 13:
		main.player.hp = 100.0
		main.player.focus = null
		if i == 60 * 5:
			main.player.yaw += PI
		await process_frame
		if i in [60 * 5 - 1, 60 * 5 + 20, 60 * 13 - 1]:
			var foes: Array = main.fighters.filter(func(f: Fighter) -> bool: return f.id < 0)
			var ahead := foes.filter(func(f: Fighter) -> bool:
				return absf(Targeting.side(main.player, f, main.player.yaw)) < 1.6)
			share.append(100 * ahead.size() / foes.size())
	print("Vor dem Spieler: ruhig %d %%, gleich nach dem Umdrehen %d %%, 8 s später %d %%" % share)
	return main.player.alive and share[0] >= 75 and share[1] <= 40 and share[2] >= 75


## Alle vier Arten, Mausrad und Freiansicht
func _targets(main: Node3D) -> bool:
	var ok := true
	Settings.put("anzahl", 5)
	Settings.put("passiv", true)
	for mode in 4:
		Settings.put("zielart", mode)
		main.start_round()
		main.player.brain = main.player_brain
		# Während der Spieler seitlich läuft, Zielwechsel zählen
		var switches := 0
		var last: Fighter = null
		for i in 240:
			await process_frame
			main.player.pos.x = sin(i / 40.0) * 2.0
			if main.targeting.current != last:
				switches += 1
				last = main.targeting.current
		# Mausrad einmal rechts, einmal links
		main.targeting._manual = 0.0
		_click(MOUSE_BUTTON_WHEEL_UP, true)
		var a: Fighter = main.targeting.current
		_click(MOUSE_BUTTON_WHEEL_UP, true)
		var b: Fighter = main.targeting.current
		_click(MOUSE_BUTTON_WHEEL_DOWN, true)
		ok = ok and a != null and b != null and a != b and main.targeting.current == a
		# Freiansicht: nach links schauen und loslassen
		_click(MOUSE_BUTTON_MIDDLE, true)
		main._look.x = -0.5
		for i in 20:
			await process_frame
		var wanted: Fighter = main.overlay.candidate
		_click(MOUSE_BUTTON_MIDDLE, false)
		ok = ok and wanted != null and main.targeting.current == wanted
		for i in 60:
			await process_frame
		var off := absf(Targeting.side(main.player, wanted, main.player.yaw))
		# Ziel fällt: neues Ziel, außer in der Freiansicht
		wanted.take_hit(999.0, Vector3.ZERO, 0, 0.5, 0.0, false)
		for i in 5:
			await process_frame
		var next: Fighter = main.targeting.current
		ok = ok and next != wanted and (next == null) == (mode == Targeting.Mode.FREE)
		print("%-12s Wechsel beim Laufen %d, Freiansicht trifft auf %.2f rad, danach neues Ziel: %s  %s" % [
			Settings.DEFS[10][4][mode], switches, off, next != null, ok])
		ok = ok and switches < 12 and off < 0.4
	return ok


## Tab-Menü öffnen, Werte ändern, kopieren, zurücksetzen
func _tuning(main: Node3D) -> bool:
	var ok := true
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab)
	await process_frame
	ok = ok and main.panel.visible
	main.panel._edit("laenge", 1.8)
	main.panel._edit("anzahl", 7)
	main.panel._edit("zielart", 3)
	main.panel._edit("schweif_gegner", false)
	main.panel._on_copy()
	ok = ok and is_equal_approx(main.player.weapon.length, 1.8)
	print(Settings.as_text())
	for line: String in ["laenge = 1.8", "anzahl = 7", "zielart = Gruppe", "schweif_gegner = nein", "angreifer_max = Automatisch"]:
		ok = ok and Settings.as_text().contains(line)
	root.push_input(tab)
	await process_frame
	ok = ok and not main.panel.visible and main.fighters.size() == 8
	main.panel._on_reset()
	ok = ok and Settings.value("anzahl") == 7       # erst beim zweiten Klick
	main.panel._on_reset()
	ok = ok and Settings.value("anzahl") == 4 and is_equal_approx(main.player.weapon.length, 1.0)
	# Kaputte Werte dürfen nichts verstellen
	Settings.put("leben", NAN)
	Settings.put("anzahl", 9999)
	Settings.put("schweif_gegner", "quatsch")
	return ok and Settings.value("leben") == 40 and Settings.value("anzahl") == 12 and Settings.value("schweif_gegner") == true


## Schläge aus allen Richtungen auf einen Spieler, der richtig, falsch oder gar nicht deckt
func _blocks(main: Node3D) -> bool:
	var ok := true
	var names := ["Vorhand", "Rückhand", "über Kopf", "rechts oben", "links oben", "von unten"]
	var total := {}
	for key: String in Weapon.PRESETS:
		for mode: String in ["Angriff", "richtig", "falsch"]:
			var line := "%-13s %-8s" % [key, mode]
			var sum := 0.0
			for k in 6:
				main._choose_weapon(Weapon.preset(key, 1.5))
				main.player_brain.blocking = mode != "Angriff"
				Settings.put("deckhilfe", 0.5)
				main.start_round()
				var foe: Fighter = main.fighters[1]
				var strike: Array = AiBrain.STRIKES[k]
				var script := DummyBrain.new()
				foe.brain = script
				foe.pos = Vector3(0, 0, 0.7)
				# Der Gegner schaut zurück: sein Rechts ist unser Links.
				var from := Vector2(-signf(strike[0].x) * minf(absf(strike[0].x), 0.8), clampf(strike[0].y, -0.5, 1.0))
				if absf(strike[0].x) < 0.3:
					from.x = 0.0
				main.player.aim = Vector2(0.9, 0.5) if mode == "Angriff" else (from if mode == "richtig" else Vector2(-from.x if from.x else 1.1, 0.7 - from.y))
				for i in 80:
					if i < 45:
						foe.aim = strike[0]
						foe.brain = null
					else:
						foe.aim = strike[1]
						foe.extend = true
					foe.focus = main.player
					await process_frame
				var lost: float = 100.0 - main.player.hp
				sum += lost
				line += "  %s %.0f" % [names[k], lost]
			total[key + mode] = sum
			print(line, "  Summe %.0f" % sum)
	for key: String in ["Schwert", "Lanze"]:
		ok = ok and total[key + "richtig"] < total[key + "falsch"] * 0.5 and total[key + "richtig"] < total[key + "Angriff"] * 0.6
	main.player_brain.blocking = false
	# Stoß durch den Block: Kolben gegen Messer und umgekehrt
	var moved := {}
	for pair: Array in [["Streitkolben", "Messer"], ["Schwert", "Schwert"], ["Messer", "Streitkolben"]]:
		main._choose_weapon(Weapon.preset(pair[0], 1.5))
		main.start_round()
		await process_frame
		var foe: Fighter = main.fighters[1]
		foe.brain = null
		foe.set_weapon(Weapon.preset(pair[1]))
		foe.move = Vector2.ZERO
		foe.velocity = Vector3.ZERO
		var start := foe.p[Fighter.CHEST]
		main.player.tip_speed = 12.0
		foe.tip_speed = 0.0
		Combat.apply_clash(main.player, foe, Vector3(8, 0, 0), Vector3.ZERO, Vector3.ZERO)
		var most := 0.0
		for i in 30:
			await process_frame
			most = maxf(most, foe.p[Fighter.CHEST].distance_to(start))
		moved[pair[0]] = most
		print("%s auf %s: Körper weicht %.2f m, Deckung offen %s, Schaden %.0f" % [pair[0], pair[1], most, foe.exposed, 100 - foe.hp])
		ok = ok and foe.hp == 100.0
	ok = await _bashes(main) and ok
	return ok and moved["Streitkolben"] > moved["Schwert"] and moved["Schwert"] > moved["Messer"] * 2.0


## Gegner sticht auf Kopf, Brust, Bauch; die Deckung steht richtig, grob richtig, falsch
func _stab_blocks(main: Node3D) -> bool:
	var ok := true
	Settings.put("anzahl", 1)
	for key: String in Weapon.PRESETS:
		var line := ""
		for help: float in [0.0, 0.5]:
			Settings.put("deckhilfe", help)
			for off: float in [0.0, 0.35, 1.2]:
				var lost := 0.0
				var parries := [0]
				var count := func(_a: Fighter, _v: Fighter, _p: Vector3, _q: Vector3) -> void: parries[0] += 1
				main.combat.deflected.connect(count)
				for height: float in [0.25, 0.0, -0.3]:
					main._choose_weapon(Weapon.preset(key, 1.5))
					main.player_brain.blocking = true
					main.start_round()
					var foe: Fighter = main.fighters[1]
					foe.set_weapon(Weapon.preset("Schwert"))
					foe.brain = null
					foe.move = Vector2.ZERO
					var jump: Vector3 = Vector3(0, 0, 0.45) - foe.pos
					foe.pos += jump
					for k in foe.p.size():
						foe.p[k] += jump
					for i in 70:
						var goal: Vector3 = main.player.p[Fighter.CHEST] + Vector3.UP * height
						main.player.aim = main.player.cover_angles(goal) + Vector2(off, 0)
						if off > 1.0:
							main.player.aim = Vector2(1.2, -0.7 if height > 0.1 else 1.1)     # falsche Höhe
						foe.focus = main.player
						foe.stab = i > 15 and foe.exposed <= 0.0
						foe.reach_aim = 1.0 if i > 35 else 0.0
						foe.aim = foe.angles_to(goal)
						await process_frame
					lost += 100.0 - main.player.hp
				main.combat.deflected.disconnect(count)
				line += "  [%d weggelenkt, Schaden %.0f]" % [parries[0], lost]
				if off < 0.3:
					ok = ok and parries[0] == 3 and lost == 0.0
				elif off > 1.0 and help == 0.0:
					ok = ok and lost > 60.0
		print("Stiche gegen %-13s ohne Hilfe/mit Hilfe je genau, grob, falsch:%s" % [key, line])
	Settings.put("deckhilfe", 0.5)
	# Hand wechseln: links gedeckt = linke Hand vorne an der Waffe
	for key: String in Weapon.PRESETS:
		main._choose_weapon(Weapon.preset(key, 1.5))
		main.start_round()
		main.fighters[1].pos = Vector3(0, 0, -6)
		var f: Fighter = main.player
		for x: float in [1.0, -1.0, 0.0, 1.0]:
			f.aim = Vector2(x, 0.2)
			for i in 50:
				await process_frame
			var lean: float = (f.p[Fighter.TIP] - f.p[Fighter.GRIP]).dot(f.right())
			var arm: float = f.p[Fighter.EL_L].distance_to(f.p[Fighter.HA_L]) + f.p[Fighter.EL_R].distance_to(f.p[Fighter.HA_R])
			var left: bool = x < 0.5
			if f.lefty != left or (lean > 0.0) != left or arm > 0.85:
				print("Handwechsel %s bei %.1f: links %s, Neigung %.2f, Arme %.2f" % [key, x, f.lefty, lean, arm])
				ok = false
	print("Handwechsel: ", ok)
	main.player_brain.blocking = false
	return ok


## Ausholen: wie lange, wie weit und wie lange steht die Waffe still?
func _windups(main: Node3D) -> bool:
	var ok := true
	for key: String in Weapon.PRESETS.keys().slice(0, Weapon.ENEMY_KINDS):
		var times := []
		var still := []
		main.start_round()
		var foe: Fighter = main.fighters[1]
		foe.set_weapon(Weapon.preset(key))
		var t := 0
		var calm := 0
		for i in 900:
			main.player.hp = 100.0
			main.player.pos = Vector3(0, 0, 2)
			await process_frame
			if foe.brain.state == AiBrain.State.WINDUP:
				t += 1
				if foe.tip_speed < 1.5:
					calm += 1
			elif t:
				times.append(t / 60.0)
				still.append(calm / 60.0)
				t = 0
				calm = 0
		times.sort()
		still.sort()
		print("Ausholen %-13s %d Angriffe in 15 s, Dauer %.2f bis %.2f s, davon still %.2f bis %.2f s" % [
			key, times.size(), times[0], times[-1], still[0], still[-1]])
		ok = ok and times.size() > 2 and still[still.size() / 2] > 0.15 and times[-1] < 2.5
	return ok


## Wegstoß: schwere Waffen stärker, nur wer davor steht, Deckung öffnet nur ein Konter
func _bashes(main: Node3D) -> bool:
	var ok := true
	Settings.put("anzahl", 3)
	Settings.put("zielart", Targeting.Mode.FIXED)
	main.player_brain.blocking = true
	var far := {}
	for key: String in Weapon.PRESETS:
		for countering: bool in [false, true]:
			main._choose_weapon(Weapon.preset(key, 1.5))
			main.start_round()
			# vorne, schräg vorne, hinten
			var places: Array[Vector3] = [Vector3(0, 0, 0.95), Vector3(0.75, 0, 1.2), Vector3(0, 0, 3.0)]
			for i in 3:
				main.fighters[i + 1].brain = null
				main.fighters[i + 1].move = Vector2.ZERO
				# samt Körper und Waffe versetzen, sonst zählt der Sprung als Schlag
				var jump: Vector3 = places[i] - main.fighters[i + 1].pos
				main.fighters[i + 1].pos = places[i]
				for k in main.fighters[i + 1].p.size():
					main.fighters[i + 1].p[k] += jump
				main.fighters[i + 1].aim = Vector2(1.5, 0.4)
			main.targeting.current = main.fighters[1]
			main.player.aim = Vector2(0, 0.3)
			for i in 45:
				await process_frame
				main.player.hp = 100.0
			# Verhakte Waffen dürfen einen nicht durch die Gegend schieben.
			var slid: float = main.player.pos.distance_to(Vector3(0, 0, 2))
			if slid > 0.6:
				print("Beim Blocken %.2f m weggerutscht" % slid)
				ok = false
			if countering:
				main.fighters[1].aim = Vector2(-1.2, 0.2)
				while main.fighters[1].tip_speed < 5.0:
					await process_frame
			var start: Array = main.fighters.map(func(f: Fighter) -> Vector3: return f.pos)
			_click(MOUSE_BUTTON_LEFT, true)
			var open := 0.0
			for i in 45:
				await process_frame
				open = maxf(open, main.fighters[1].exposed)
			var way := []
			for i in range(1, 4):
				way.append(snappedf(main.fighters[i].pos.distance_to(start[i]), 0.01))
			print("Wegstoß %-13s %-8s vorne, schräg, hinten: %s m, Deckung offen %.1f s, Schaden %.0f" % [
				key, "Konter" if countering else "", way, open, 40.0 - main.fighters[1].hp if main.fighters[1].max_hp == 40.0 else 100.0 - main.fighters[1].hp])
			ok = ok and way[0] > 0.4 and way[2] < 0.1 and (open > 1.0) == countering and main.fighters[1].alive
			if not countering:
				far[key] = way[0]
	main.player_brain.blocking = false
	return ok and far["Streitkolben"] > far["Schwert"] and far["Schwert"] > far["Messer"]


## Von der Berührung bis zum vollen Schlag, Durchbohren und Freischneiden
func _touches(main: Node3D) -> bool:
	var ok := true
	for key: String in Weapon.PRESETS:
		var w := Weapon.preset(key)
		var line := ""
		var last := 0.0
		for v in range(1, 13):
			var now := Combat.strength(v, w)
			ok = ok and now > last and now - last < 3.0 * w.damage + 3.0
			last = now
			line += " %.1f" % now
		print("%-13s Stärke bei 1 bis 12 m/s:%s" % [key, line])
	# Leichter Schlag mit dem Stiel, ganz nah am Gegner
	var light := []
	for reach: float in [0.6, 0.8, 1.2, 2.0]:
		main._choose_weapon(Weapon.preset("Streitkolben", 1.5))
		main.start_round()
		var foe: Fighter = main.fighters[1]
		foe.brain = DummyBrain.new()
		foe.pos = Vector3(0, 0, 1.2)
		main.player.aim = Vector2(0.75, 0.0)
		for i in 60:
			await process_frame
		main.player.aim = Vector2(0.75 - reach, 0.0)
		var sway := 0.0
		for i in 40:
			await process_frame
			sway = maxf(sway, foe.lean.length())
		light.append([snappedf(100.0 - foe.hp, 0.1), snappedf(sway, 0.01)])
	print("Kolben, Ausholweite klein bis groß [Schaden, Wackeln]: ", light)
	ok = ok and light[3][0] > light[1][0] and light[0][0] > 0.0 and light[0][1] > 0.01
	# Stich: lebender Gegner bleibt stehen, toter hängt und wird freigeschnitten
	for key: String in ["Schwert", "Messer", "Lanze"]:
		for what: String in ["lebt", "schneiden", "abrutschen"]:
			main._choose_weapon(Weapon.preset(key, 1.5))
			main.start_round()
			var foe: Fighter = main.fighters[1]
			foe.brain = DummyBrain.new()
			foe.pos = Vector3(0, 0, 1.0 - main.my_weapon.length)
			foe.hp = 300.0 if what == "lebt" else 5.0
			for i in 40:
				await process_frame
			_point_at(main, foe.p[Fighter.CHEST] + Vector3.DOWN * 0.2)
			for i in 20:
				await process_frame
			var start := foe.pos
			_click(MOUSE_BUTTON_LEFT, true)
			var held := 0
			var deep := 0.0
			var segs := 0
			for i in 90:
				if what == "schneiden" and main.player_brain.phase == PlayerBrain.Phase.HANG and held > 8:
					main.player_brain.add_mouse(Vector2(25, 0))
				await process_frame
				if main.player.skewered:
					held += 1
					deep = maxf(deep, main.player.weapon.length - (main.player._skewer_at - main.player.p[Fighter.GRIP]).length())
				if foe.body:
					segs = foe.body.segs.size()
			var moved := foe.pos.distance_to(start)
			print("%-8s %-10s steckt %d Bilder, Klinge %.2f m durch, verschoben %.2f m, Teile %d" % [key, what, held, deep, moved, segs])
			ok = ok and held > 5 and deep > 0.15 and main.player.skewered == null and main.player_brain.phase == PlayerBrain.Phase.FREE
			ok = ok and (moved < 0.3 if what == "lebt" else (segs == 13) == (what == "schneiden"))
	return ok
