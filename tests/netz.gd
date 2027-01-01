extends SceneTree
## Ein Teilnehmer für den Netztest, gestartet von tests/netztest.py.
## Argumente: rolle=host|client adresse=IP:PORT sekunden=N version=X

var opt := {"rolle": "host", "adresse": "127.0.0.1", "sekunden": "20", "version": ""}
var hits := 0
var over := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		opt[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run.call_deferred()


func _run() -> void:
	Settings.persist = false
	Settings.reset()
	Settings.put("leben", 60)
	if opt.version:
		ProjectSettings.set_setting("application/config/version", opt.version)
	var main: Node3D = load("res://main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	main.net.closed.connect(func(why: String) -> void: print("GESCHLOSSEN ", why))
	if opt.rolle == "host":
		main.play_host()
	else:
		main.play_join(opt.adresse)
	main.combat.hit.connect(func(a: Fighter, _v: Fighter, h: Dictionary) -> void:
		print("TREFFER ", a.id, " ", h.zone, " ab" if h.sever else ""))
	main.combat.bashed.connect(func(a: Fighter, _v: Fighter, _p: Vector3, _o: bool) -> void: print("STOSS ", a.id))
	if opt.has("waffe"):
		main._choose_weapon(Weapon.preset(opt.waffe))
	var end := Time.get_ticks_msec() + int(float(opt.sekunden) * 1000)
	var next := 0
	var seen := {}
	while Time.get_ticks_msec() < end:
		await physics_frame
		if main.player and main.player.brain is PlayerBrain:
			main.player.brain = AiBrain.new()
		if main.player and main.player.alive and Engine.get_physics_frames() % 200 < 40:
			main.player.block = true
			main.player.start_bash()
		for f: Fighter in main.fighters:
			if f != main.player and f.bashed.size() > int(seen.get(f.id, 0)):
				print("FREMDSTOSS ", f.id)
			seen[f.id] = f.bashed.size()
		if Time.get_ticks_msec() < next:
			continue
		next = Time.get_ticks_msec() + 100
		var list := []
		for f: Fighter in main.fighters:
			list.append([f.id, f.pos.x, f.pos.z, f.sword.x, f.sword.y, f.hp, f.alive, f.weapon.length, f.cuts.size()])
		print("Z ", JSON.stringify({"t": Time.get_unix_time_from_system(), "id": main.net.my_id(),
				"runde": main.round_number, "spielt": main.playing, "siege": [main.wins, main.losses], "f": list}))
	main.net.close()
	print("ENDE")
	quit()
