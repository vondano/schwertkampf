extends SceneTree
## Ein Teilnehmer für den Test der Koop-Modi, gestartet von tests/moditest.py.
## Argumente: rolle=host|client modus=arena|verteidigung|belagerung|heli sekunden=N port=N (host) adresse=IP:PORT (client),
## dazu Schalter für einzelne Prüfungen: stark, wechsel=MODUS, treffer, tausch, einstieg=STUFE, zuschauer
## Jeder spielt von selbst: kämpft, schießt, wirft oder fliegt und schreibt auf, was er sieht.

var opt := {"rolle": "host", "adresse": "127.0.0.1", "sekunden": "20", "modus": "arena"}
var main: Node3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	Settings.persist = false
	Settings.reset()
	main = load("res://main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	main.net.closed.connect(func(why: String) -> void: print("GESCHLOSSEN ", why))
	if opt.rolle == "host":
		main.menu.mode = opt.modus
		main.menu.starts[opt.modus] = int(opt.get("einstieg", 1))
		main.port = int(opt.get("port", Net.PORT))
		main.play_host()
	else:
		main.play_join(opt.adresse)
	var start := Time.get_ticks_msec()
	var end := start + int(float(opt.sekunden) * 1000)
	var next := 0
	var step := 0
	while Time.get_ticks_msec() < end:
		await physics_frame
		step += 1
		if main.lab and main.lab.koop.ready:
			_play_lab(main.lab, step)
		elif main.player and main.player.alive:
			if main.player.brain is PlayerBrain:
				main.player.brain = AiBrain.new()
			if opt.has("stark"):
				# Der Test will Runden sehen, kein Können.
				for f: Fighter in main.fighters:
					if f.id < 0 and f.alive and opt.rolle == "host" and step % 90 == 0:
						f.hp = minf(f.hp, 3.0)
		if opt.has("wechsel") and Time.get_ticks_msec() - start > int(opt.sekunden) * 500:
			var other: String = opt.wechsel
			opt.erase("wechsel")
			main.start_mode(other)
		if Time.get_ticks_msec() >= next:
			next = Time.get_ticks_msec() + 250
			print("Z ", JSON.stringify(_look()))
	main.net.close()
	print("ENDE")
	quit()


func _look() -> Dictionary:
	var out := {"t": Time.get_unix_time_from_system(), "id": main.net.my_id(), "modus": main.mode, "runde": main.stage}
	if main.lab and main.lab.koop.ready:
		var lab: Lab = main.lab
		out.merge({"gen": lab.koop.gen, "leben": lab.alive, "besiegt": lab.kills, "welle": lab.waves.number, "stellung": lab.waves.life,
			"steine": lab.baus.map(func(b: LabBau) -> int: return b.left), "ms": lab.worst, "mates": lab.koop.mates.size(),
			"gruppen": lab.groups.filter(func(g: Lab.Group) -> bool: return g.left > 0).map(func(g: Lab.Group) -> Array: return [g.id, g.at.x, g.at.z, g.left])})
		if lab.mission:
			var m := lab.mission
			out.merge({"stufe": m.stage, "ende": m.over, "haeuser": m.left, "pilot": m.pilot, "schuetze": m.heli().gunner,
				"heli": [m.heli().position.x, m.heli().position.y, m.heli().position.z], "treffer": m.hits.values().map(func(h: Array) -> int: return h[0] + h[1]).reduce(func(a: int, b: int) -> int: return a + b, 0),
				"wehr": m._foes.filter(func(f: Dictionary) -> bool: return f.alive).size(), "luft": m._flying.size()})
	else:
		out.figuren = main.fighters.map(func(f: Fighter) -> Array: return [f.id, f.alive, f.hp, f.weapon.length])
	return out


var _hit := false
func _play_lab(lab: Lab, step: int) -> void:
	if opt.has("treffer") and not _hit and lab.mission and lab.koop.mates and lab.mission.clock > 3.0:
		# Jeder wird zweimal getroffen: Das muss bei beiden gezählt werden.
		_hit = true
		for k in 2:
			for id: int in main.net.members:
				lab.mission._land(LabMission.Foe.CATAPULT, lab.mission.place_of(id))
	if opt.has("zuschauer"):
		return
	if lab.opt.defend:
		# Abwechselnd Raketenwerfer, MG und Flammenwerfer auf die nächste Gruppe
		var p := lab.player
		var best: Lab.Group = null
		for g in lab.groups:
			if g.left > 0 and (best == null or g.at.length() < best.at.length()):
				best = g
		if best and step % 45 == 0:
			var from := p.position + Vector3.UP * 1.5
			lab.guns.fire(LabGuns.GUNS[10 if step % 90 == 0 else 2], from, (best.at + Vector3.UP - from).normalized())
			if step % 450 == 0:
				lab.throw_stone(best.at, 1.3)
	elif lab.mission.kind == "belagerung":
		var c := lab.mission.catapult
		if c.arm <= 0.0:
			c.choose(step / 300 % 4)
			var spots := []
			for e in lab.mission._foes:
				if e.node and lab.mission._there(e):
					spots.append(e.at)
			for b in lab.baus:
				if b.left > b.plan.pos.size() * 0.5:
					spots.append(b.at)
			if spots:
				var way: Vector3 = spots.pick_random() - c.position
				c.yaw = clampf(atan2(-way.x, -way.z), -0.9, 0.9)
				c.far = Vector2(way.x, way.z).length()
				c.fire()
	else:
		var h := lab.mission.heli()
		if h.driver == 0:
			# Im Kreis um die Basis, das prüft die Übertragung der Bewegung.
			h._trigger[0] = false
			h.position = lab.mission.layout.center + Vector3(sin(step * 0.006) * 70.0, 45.0, cos(step * 0.006) * 70.0)
			h.vel = Vector3(cos(step * 0.006), 0, -sin(step * 0.006)) * 70.0 * 0.36
			h.grounded = false
		if step % 50 == 0:
			for b in lab.baus:
				if b.left > b.plan.pos.size() * 0.5:
					lab.guns.launch({"sort": "rakete", "drop": 0.0, "radius": 6.0, "power": 1.0}, h.position + Vector3.DOWN * 2.0, (b.at + Vector3.UP * 2.5 - h.position).normalized() * 90.0)
					break
		if opt.has("tausch") and step == 600:
			lab.koop.note(["C"])
