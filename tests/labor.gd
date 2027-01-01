extends SceneTree
## Test für das Zerstörungslabor:
##   godot --headless --path . --fixed-fps 60 -s tests/labor.gd

var lab: Lab
var ok := true


func _initialize() -> void:
	_run.call_deferred()


func check(what: String, good: bool, info: Variant = "") -> void:
	ok = ok and good
	print("OK     " if good else "FEHLER ", what, "  ", info)


## Lässt Schritte laufen und misst: [Mittel, 95 %, längster] in ms
func run(steps: int) -> Array:
	var all := []
	for i in steps:
		await process_frame
		all.append(lab.step_ms)
		var bad: bool = lab._rags.size() > Lab.RAGS + 1 or lab._stones.size() > 10
		for rag in lab._rags:
			bad = bad or not rag.pts[0].is_finite() or rag.pts[0].length() > 400.0
		if bad:
			ok = false
			print("FEHLER  Obergrenze oder Ragdoll außer Kontrolle")
			break
	all.sort()
	var sum := 0.0
	for v: float in all:
		sum += v
	return ["%.2f" % (sum / all.size()), "%.2f" % all[int(all.size() * 0.95)], "%.2f" % all[-1]]


func counted() -> bool:
	var n := 0
	for g in lab.groups:
		n += g.left
		if g.alive.count(1) != g.left:
			return false
	return n == lab.alive


func _run() -> void:
	Settings.persist = false
	lab = load("res://lab.tscn").instantiate()
	root.add_child(lab)
	lab.take(null)
	lab.edit("layout", 0)
	await process_frame
	for count: int in [400, 1000, 5000]:
		lab.edit("count", count)
		await process_frame
		await process_frame
		check("%d stehen da" % count, lab.alive == count and counted())
		var idle := await run(20)
		var middle := lab.groups[lab.groups.size() / 2].at
		lab.fire(Lab.Tool.BLAST, middle)
		var blast := await run(100)
		var after := lab.alive
		check("%d: Explosion trifft" % count, after < count - 25 and counted(), "%d weg" % (count - after))
		lab.fire(Lab.Tool.TREBUCHET, lab.groups[1].at)
		lab.fire(Lab.Tool.CATAPULT, lab.groups[2].at)
		var stone := await run(200)
		check("%d: Steine ziehen eine Schneise" % count, lab.alive < after - 12 and counted(), "%d weg" % (after - lab.alive))
		after = lab.alive
		lab.tool = Lab.Tool.GATLING
		lab.firing = true
		for i in 4:
			var alive_groups := lab.groups.filter(func(g: Lab.Group) -> bool: return g.left > 5)
			var g: Lab.Group = alive_groups[i % alive_groups.size()]
			var to := g.at + g.pos[g.alive.find(1)] + Vector3.UP - lab.camera.position
			lab._yaw = atan2(-to.x, -to.z)
			lab._pitch = atan2(to.y, Vector2(to.x, to.z).length())
			var gun := await run(45)
			if i == 3:
				print("       %d Gegner, Rechenzeit je Schritt [Mittel, 95 %%, längster] in ms: stehen %s, Explosion %s, Steine %s, Gatling %s, Sparstufe %.0f %%" % [
					count, idle, blast, stone, gun, lab.thrift * 100])
		lab.firing = false
		check("%d: Gatling trifft" % count, lab.alive < after - 25 and counted(), "%d weg" % (after - lab.alive))
	# Viele große Explosionen auf einmal
	lab.restart()
	lab.edit("radius", 20.0)
	for g in lab.groups.slice(0, 12):
		lab.fire(Lab.Tool.BLAST, g.at)
	var all := await run(120)
	print("       12 Riesenexplosionen auf einmal: %s ms, %d von 5000 übrig" % [all, lab.alive])
	check("Zählung stimmt danach", counted())
	# Alles räumt sich von selbst auf
	lab.edit("stay", 1.0)
	lab.edit("count", 100)
	await process_frame
	await process_frame
	lab.fire(Lab.Tool.BLAST, lab.groups[0].at)
	await run(420)
	check("Teile verschwinden", lab._rags.is_empty() and lab._pieces.busy(lab.now) == 0 and lab._bodies.busy(lab.now) == 0 and lab._dust.busy(lab.now) == 0)
	await _buildings()
	await _midair()
	# Anrücken und Zeitlupe
	lab.restart()
	var from := lab.groups[-1].at
	lab.edit("march", true)
	await run(120)
	check("Gruppen rücken an", lab.groups[-1].at.distance_to(from) > 1.5, lab.groups[-1].at.distance_to(from))
	lab.fire(Lab.Tool.BLAST, lab.groups[0].at)
	await run(20)
	lab.set_slow(true)
	var before := lab.now
	await run(60)
	check("Zeitlupe", absf(lab.now - before - 0.25) < 0.05, lab.now - before)
	lab.set_slow(false)
	lab.show_panel(true)
	before = lab.now
	await run(10)
	check("Menü hält an", lab.now == before)
	lab.queue_free()
	await process_frame
	check("Spieltakt wiederhergestellt", Engine.physics_ticks_per_second == 120 and Engine.time_scale == 1.0)
	# Aus dem Hauptmenü hinein und zurück
	change_scene_to_file("res://main.tscn")
	for i in 3:
		await process_frame
	current_scene.menu.lab.emit()
	for i in 3:
		await process_frame
	check("Hauptmenü öffnet das Labor", current_scene is Lab)
	change_scene_to_file("res://main.tscn")
	for i in 3:
		await process_frame
	current_scene.play_solo()
	for i in 30:
		await process_frame
	check("Danach läuft der Kampf normal", current_scene.playing and Engine.physics_ticks_per_second == 120)
	print("ERGEBNIS: ", "OK" if ok else "FEHLER")
	quit(0 if ok else 1)


func blocks(b: LabBau) -> bool:
	return b.alive.count(1) == b.left


func _buildings() -> void:
	lab.edit("radius", 8.0)
	lab.edit("stay", 6.0)
	lab.edit("count", 400)
	for layout in range(1, Lab.OWN):
		var what: String = Lab.LAYOUTS[layout]
		lab.edit("layout", layout)
		await process_frame
		await process_frame
		var crew := 0
		for g in lab.groups:
			crew += g.left if g.fixed else 0
		check("%s: Gegner verteilt" % what, lab.alive == 400 and counted() and (crew > 0 or layout == 1), "%d drin oder drauf" % crew)
		# Ohne Treffer bleibt alles stehen
		for b in lab.baus:
			b._dirty = true
		await run(60)
		var firm := lab.lumps.is_empty()
		for b in lab.baus:
			firm = firm and b.left == b.plan.pos.size()
		check("%s: steht von allein" % what, firm)
		var b := lab.baus[0]
		var full := b.left
		var goal := b.at + Vector3(1.0, 1.5, b.plan.box.end.z)
		lab.fire(Lab.Tool.CATAPULT, goal)
		await run(150)
		check("%s: Katapult reißt ein Loch" % what, b.left < full - 3 and b.left > full * 0.4 and blocks(b), "%d von %d Steinen weg" % [full - b.left, full])
		await run(120)
		var where := lab._stones[0].node.position
		check("%s: Stein kommt unten an" % what, where.y < 1.0 or b.solid(where + Vector3.DOWN * 0.75) >= 0, where)
		var before := b.left
		lab.fire(Lab.Tool.BLAST, goal)
		var ms := await run(240)
		check("%s: Explosion" % what, b.left < before - 20 and blocks(b) and lab.lumps.is_empty(), "%d weg, Rechenzeit %s" % [before - b.left, ms])
		# Ein zweiter PC, der nur den Stand des Hosts bekommt, sieht danach dasselbe Bauwerk.
		var other := LabBau.new(b.plan, b.at, lab._cube, lab._masonry)
		lab.add_child(other.node)
		var data := b.pack()
		lab.follow(other, data)
		check("%s: Abgleich fürs Netz" % what, other.alive == b.alive and other.pack() == data, "%d Bytes für %d Steine" % [data.size(), full])
		other.node.queue_free()
		for i in 5:
			for o in lab.baus:
				lab.fire(Lab.Tool.BLAST, o.at + Vector3(o.plan.box.size.x * (i - 2) * 0.2, 1, 0))
		var end := await run(330)
		var rest := 0
		for o in lab.baus:
			rest += o.left
			check("%s: Zählung" % what, blocks(o))
		check("%s: alles auf einmal einreißen" % what, lab.lumps.is_empty() and counted() and lab._drops.is_empty(), "Rechenzeit %s, %d Steine übrig" % [end, rest])
		# Niemand steht mehr in der Luft
		var floating := 0
		for g in lab.groups:
			for i in g.pos.size():
				if g.alive[i] and g.pos[i].y > 1.0:
					var under := false
					for o in lab.baus:
						under = under or o.solid(g.at + g.pos[i] + Vector3.DOWN * 0.08) >= 0
					floating += 0 if under else 1
		check("%s: keiner schwebt" % what, floating == 0, floating)
	lab.edit("layout", 0)
	lab.edit("count", 100)
	await process_frame
	await process_frame


## Fliegende und Liegende müssen auf neue Explosionen reagieren.
func _midair() -> void:
	lab.edit("radius", 6.0)
	lab.edit("stay", 10.0)
	lab.restart()
	lab.camera.position = Vector3(0, 5, 200)      # weit weg: nur Figuren auf der Grafikkarte
	for i in 12:
		lab.to_body(Vector3(100 + i * 0.4, 0, 0), Vector3(0, 9, 0))
	await run(40)
	var high := []
	for b: Dictionary in lab._lying.values():
		high.append(lab._where(b))
	check("Zwölf in der Luft", high.size() == 12 and high.all(func(p: Vector3) -> bool: return p.y > 2.0), high[0].y)
	var turned := []
	for b: Dictionary in lab._lying.values():
		turned.append(lerpf(b.from, b.to, (lab.now - b.start) / b.land))
	lab.explode(Vector3(102.2, high[0].y + 0.9, 5.0), 6.0, 1.0)
	var same := lab._lying.size() == 12
	var smooth := true
	var k := 0
	for b: Dictionary in lab._lying.values():
		smooth = smooth and lab._where(b).distance_to(high[k]) < 0.01 and absf(b.from - turned[k]) < 0.01
		k += 1
	check("Umlenken ohne Sprung", same and smooth)
	await run(15)
	var pushed := lab._lying.values().all(func(b: Dictionary) -> bool: return lab._where(b).z < -0.5)
	check("Explosion lenkt Fliegende um", pushed, lab._where(lab._lying.values()[0]))
	await run(200)
	check("Danach liegen alle flach am Boden", lab._lying.values().all(func(b: Dictionary) -> bool:
		return absf(lab._where(b).y + 0.77) < 0.01 and absf(absf(sin(b.to)) - 1.0) < 0.01))
	var lying: Vector3 = lab._where(lab._lying.values()[0])
	lab.explode(lying + Vector3(0, 0.77, 5.5), 6.0, 1.0)
	await run(10)
	check("Explosion wirft Liegende hoch", lab._where(lab._lying.values()[-1]).y > 0.0)
	# Echte Ragdolls nahe der Kamera
	lab.restart()
	lab.camera.position = Vector3(100, 3, 10)
	for i in 8:
		lab.to_body(Vector3(100 + i * 0.4, 0, 0), Vector3(0, 9, 0))
	await run(30)
	check("Ragdolls in der Luft", lab._rags.size() == 8 and lab._rags[0].pts[0].y > 2.0)
	lab.explode(Vector3(101.4, lab._rags[0].pts[0].y, 5.0), 6.0, 1.0)
	await run(15)
	check("Explosion lenkt Ragdolls um", lab._rags.size() == 8 and lab._rags.all(func(r: LabRag) -> bool: return r.pts[0].z < -0.5), lab._rags[0].pts[0])
	lab.explode(lab._rags[0].pts[0], 6.0, 1.0)
	check("Ganz nah zerreißt es sie", lab._rags.size() < 8, lab._rags.size())
	await run(5)
	lab.edit("radius", 8.0)
