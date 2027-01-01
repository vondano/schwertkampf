extends Node3D
## Spielablauf: Menü, Figuren, Runden, Kamera, Anzeige.
## Jeder PC rechnet seine eigene Figur samt ihren Treffern und Paraden.
## Der Host rechnet zusätzlich Gegner und Runden, siehe net.gd.

const FOCUS_RANGE := 25.0
const MAX_ENEMIES := 24
const RESPAWN_TIME := 5.0
const SEND_EVERY := 4           ## alle 4 Schritte senden = 30-mal pro Sekunde
const PLAYER_COLORS: Array[Color] = [
	Color(0.2, 0.42, 0.72), Color(0.85, 0.5, 0.12), Color(0.25, 0.58, 0.3),
	Color(0.5, 0.3, 0.68), Color(0.8, 0.7, 0.15), Color(0.75, 0.75, 0.78)]
const ENEMY_COLOR := Color(0.72, 0.24, 0.2)

var fighters: Array[Fighter] = []
var player: Fighter
var player_brain := PlayerBrain.new()
var combat := Combat.new()
var sfx := Sfx.new()
var net := Net.new()
var menu := Menu.new()
var panel := TuningPanel.new()
var targeting := Targeting.new()
var director := Director.new()
var lock_on := true
var overlay := AimOverlay.new()
var my_weapon := Settings.weapon()
var _look := Vector2.ZERO       ## Freiansicht: Drehung der Kamera
var _looking := false
var _turn_left := 0.0           ## restliche Drehung nach der Freiansicht
var _new_round := false         ## beim Schließen des Tab-Menüs neu starten
var playing := false
var wins := 0
var losses := 0
var round_number := 0
var _round_over := false
var _next_enemy_id := -1
var _slots := {}                ## nur Host: Spieler-ID -> Platz (Farbe, Startplatz)
var _weapons := {}              ## nur Host: Spieler-ID -> Waffe
var _acks := {}                 ## nur Host: letztes Ereignis je Mitspieler
var _event_number := 0          ## nur Mitspieler: eigene Ereignisse
var _ticks := 0
var _shake := 0.0
var _host_info := ""
var port := Net.PORT            ## nur Tests nehmen einen anderen

var mode := "kampf"             ## siehe Menu.MODES
var stage := 0                  ## Arena: laufende Runde
var shells := 0                 ## Arena: Schüsse für die Schrotflinte
var _kills := 0                 ## Arena: eigene Siege seit dem letzten Schuss
var lab: Lab                    ## läuft gerade ein Labor-Modus, dann hier
var _surroundings: Node         ## Himmel des Kampfs, solange das Labor läuft

@onready var camera: Camera3D = $Camera
@onready var ground: MeshInstance3D = $Ground


func _ready() -> void:
	add_child(sfx)
	net.name = "Net"            # muss auf allen PCs gleich heißen
	net.game = self
	add_child(net)
	net.closed.connect(to_menu)
	combat.clashed.connect(_on_clash)
	combat.hit.connect(_on_hit)
	combat.chopped.connect(_on_chop)
	combat.bashed.connect(_on_bash)
	combat.deflected.connect(_on_deflect)
	overlay.camera = camera
	$HUD.add_child(overlay)
	$HUD.add_child(panel)
	$HUD.add_child(menu)
	panel.changed.connect(_on_setting)
	panel.close_wanted.connect(_resume)
	player_brain.mark = stab_mark
	player_brain.help = _cover_help
	player_brain.slice = func(way: Vector3) -> void: combat.slice(player, way)
	menu.solo.connect(play_solo)
	menu.host.connect(play_host)
	menu.join.connect(play_join)
	menu.resume.connect(_resume)
	menu.leave.connect(to_menu)
	menu.switch.connect(start_mode)
	menu.lab.connect(func() -> void: get_tree().change_scene_to_file("res://lab.tscn"))
	camera.position = Vector3(1.2, 2.4, 5)
	camera.look_at(Vector3(0, 1, 0))
	to_menu()


# --- Menü --------------------------------------------------------------------

func to_menu(message := "") -> void:
	net.close()
	_leave_fight()
	_close_lab()
	sfx.clear_stains()
	panel.hide()
	_set_hud(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show_main(message)


func _leave_fight() -> void:
	playing = false
	round_number += 1           # laufende Rundentimer ungültig machen
	_clear_fighters()


## Host: Modus starten oder wechseln, auch mitten im Koop
func start_mode(which: String) -> void:
	_leave_fight()
	_close_lab()
	mode = which
	menu.mode = which
	net.send_mode(mode)
	if Arena.in_fight(mode):
		start_round()
		_enter_game()
	else:
		_open_lab()
		lab.koop.begin()


## Mitspieler: Der Host hat den Modus gewählt. Der Inhalt kommt gleich danach.
func load_mode(which: String) -> void:
	_leave_fight()
	_close_lab()
	if not Menu.MODES.has(which):
		return
	mode = which
	if not Arena.in_fight(mode):
		_open_lab()


func _open_lab() -> void:
	menu.hide()
	panel.hide()
	_set_hud(false)
	sfx.clear_stains()
	ground.hide()
	$Sun.hide()
	_surroundings = $WorldEnvironment
	remove_child(_surroundings)
	lab = load("res://lab.tscn").instantiate()
	lab.link = self
	add_child(lab)


func _close_lab() -> void:
	if lab == null:
		return
	remove_child(lab)
	lab.queue_free()
	lab = null
	add_child(_surroundings)
	ground.show()
	$Sun.show()
	camera.make_current()


func play_solo() -> void:
	net.close()
	_host_info = ""
	_begin_as_host()


func play_host() -> void:
	var why := net.host(port)
	if why:
		menu.show_main(why)
		return
	var local := Net.local_addresses()
	_host_info = "Adresse im selben Netz: %s\nÜber das Internet: deine öffentliche Adresse, Port %d (UDP)" % [
		", ".join(local) if local else "nicht gefunden", Net.PORT]
	_begin_as_host()


func play_join(address: String) -> void:
	var why := net.join(address)
	if why:
		menu.show_main(why)
	else:
		_host_info = ""
		menu.show_wait(address)


func _begin_as_host() -> void:
	wins = 0
	losses = 0
	_slots = {1: 0}
	_weapons.clear()
	_acks.clear()
	start_mode(menu.mode)


func _enter_game() -> void:
	playing = true
	_set_hud(true)
	_resume()


func _resume() -> void:
	menu.hide()
	panel.hide()
	Settings.save()
	if _new_round and net.is_host() and playing:
		start_round()
	_new_round = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _set_hud(on: bool) -> void:
	for part: String in ["PlayerHP", "EnemyHP", "Info", "Message"]:
		get_node("HUD/" + part).visible = on


# --- Runden (nur Host) -------------------------------------------------------

func start_round() -> void:
	round_number += 1
	_round_over = false
	_clear_fighters()
	$HUD/Message.text = ""
	for id: int in _slots:
		spawn_entry(_player_entry(id))
	_kills = 0
	shells = 0
	if mode == "arena":
		stage = menu.entry("arena")
		_spawn_wave(Vector3(0, 0, -5), PI)
		net.send_round(round_number, wins, losses, _roster())
		_announce("Runde %d" % stage)
		_snap_camera()
		return
	var count := mini(_slots.size() * Settings.value("anzahl"), MAX_ENEMIES)
	var health: float = Settings.value("leben")
	for i in count:
		# In lockeren Reihen zu sechst
		var row := i / 6
		var in_row := mini(count - row * 6, 6)
		var x := (i % 6 - (in_row - 1) * 0.5) * 1.6 + randf_range(-0.2, 0.2)
		var z := -2.5 - row * 1.5 - absf(x) * -0.15 + randf_range(-0.2, 0.2)
		spawn_entry([_next_enemy_id, Vector3(x, 0, z), PI, 1, ENEMY_COLOR, health, _enemy_weapon(), {}, health])
		_next_enemy_id -= 1
	net.send_round(round_number, wins, losses, _roster())
	_snap_camera()


## Arena: die Gegner der laufenden Runde in Reihen aufstellen. Liefert ihre Einträge.
func _spawn_wave(at: Vector3, facing: float) -> Array:
	var out := []
	var squad := Arena.squad(stage, _slots.size())
	var count := mini(squad.size(), MAX_ENEMIES)
	var turned := Basis(Vector3.UP, facing)
	for i in count:
		var kind := squad[i]
		var health := Arena.health(kind, stage)
		var row := i / 6
		var in_row := mini(count - row * 6, 6)
		var spot := Vector3((i % 6 - (in_row - 1) * 0.5) * 1.6 + randf_range(-0.2, 0.2), 0, row * 1.5 + randf_range(-0.2, 0.2))
		out.append([_next_enemy_id, at + turned * spot, facing, 1, Arena.KINDS[kind].color, health, Arena.weapon(kind, stage), {}, health])
		_next_enemy_id -= 1
		spawn_entry(out[-1])
		fighters[-1].brain.skill = Arena.skill(kind, stage)
	return out


## Arena: Die nächste Runde beginnt dort, wo man gerade steht. Gefallene sind wieder dabei.
func _next_stage() -> void:
	stage += 1
	var mid := Vector3.ZERO
	var standing := 0
	for f: Fighter in fighters.duplicate():
		if f.id < 0:
			remove_fighter(f.id)
			net.send_despawn(f.id)
		elif f.alive:
			mid += f.pos
			standing += 1
	mid /= maxf(standing, 1.0)
	for id: int in _slots:
		var f := fighter(id)
		if f and f.alive:
			heal(id, minf(f.hp + Arena.HEAL, f.max_hp))
			net.send_heal(id, f.hp)
			continue
		remove_fighter(id)
		net.send_despawn(id)
		var entry := _player_entry(id)
		entry[1] += mid
		spawn_entry(entry)
		net.send_spawn(entry, 0)
	_round_over = false
	var facing := player.yaw + PI if player else PI
	for entry: Array in _spawn_wave(mid + Basis(Vector3.UP, facing) * Vector3(0, 0, 8), facing):
		net.send_spawn(entry, 0)
	_announce("Runde %d" % stage)


func _announce(text: String) -> void:
	show_stage(stage, text)
	net.send_stage(stage, text)


func show_stage(number: int, text: String) -> void:
	stage = number
	$HUD/Message.text = text
	await get_tree().create_timer(2.0).timeout
	if $HUD/Message.text == text:
		$HUD/Message.text = ""


func heal(id: int, hp: float) -> void:
	var f := fighter(id)
	if f and f.alive:
		f.hp = clampf(hp, 1.0, f.max_hp)


func _player_entry(id: int) -> Array:
	var slot: int = _slots[id]
	# Platz 0 in der Mitte, die anderen abwechselnd rechts und links
	var x := ceilf(slot / 2.0) * (1.6 if slot % 2 == 1 else -1.6)
	var weapon: Array = my_weapon.to_array() if id == 1 else _weapons.get(id, Weapon.PRESETS["Schwert"])
	return [id, Vector3(x, 0, 2), 0.0, 0, PLAYER_COLORS[slot], Fighter.MAX_HP, weapon, {}, Fighter.MAX_HP]


func _roster() -> Array:
	var out := []
	for f in fighters:
		if f.alive:
			out.append([f.id, f.pos, f.yaw, f.team, f.color, f.hp, f.weapon.to_array(), f.cuts, f.max_hp])
	return out


func player_joined(id: int) -> void:
	var slot := 0
	while slot in _slots.values():
		slot += 1
	_slots[id] = slot
	net.send_mode(mode, id)
	if lab:
		lab.koop.joined(id)
		return
	var entry := _player_entry(id)
	if player:
		# Neben dem Host einsteigen, falls der Kampf weitergewandert ist
		entry[1] += player.pos * Vector3(1, 0, 1) + Vector3(0, 0, 0.5)
	spawn_entry(entry)
	net.send_spawn(entry, id)
	net.send_round(round_number, wins, losses, _roster(), id)
	if mode == "arena":
		net.send_stage(stage, "Runde %d" % stage, id)


func player_left(id: int) -> void:
	_slots.erase(id)
	_weapons.erase(id)
	_acks.erase(id)
	if lab:
		lab.koop.left(id)
		return
	remove_fighter(id)
	net.send_despawn(id)
	_check_round_end()


func _check_round_end() -> void:
	if _round_over or not playing:
		return
	var alive := [0, 0]
	for f in fighters:
		if f.alive:
			alive[f.team] += 1
	if alive[0] > 0 and alive[1] > 0:
		return
	_round_over = true
	var won: bool = alive[1] == 0
	if mode == "arena":
		_announce("Runde %d geschafft!" % stage if won else "Besiegt in Runde %d. Gleich geht es von vorn los." % stage)
		var running := round_number
		await get_tree().create_timer(3.0 if won else RESPAWN_TIME).timeout
		if running != round_number:
			return
		if won and _slots.keys().any(func(id: int) -> bool: return fighter(id) != null and fighter(id).alive):
			_next_stage()
		else:
			start_round()
		return
	if won:
		wins += 1
	else:
		losses += 1
	show_over(won, wins, losses)
	net.send_over(won, wins, losses)
	var this_round := round_number
	await get_tree().create_timer(RESPAWN_TIME).timeout
	if this_round == round_number:
		start_round()


# --- Figuren -----------------------------------------------------------------

func spawn_entry(e: Array) -> void:
	var f := Fighter.new()
	add_child(f)
	f.setup(e[1], e[2], e[3], e[4])
	f.id = e[0]
	f.hp = e[5]
	f.max_hp = e[8]
	f.set_weapon(Weapon.from_array(e[6]))
	for bone: int in e[7]:
		f.sever_arm(bone, e[7][bone], null)
	if f.id == net.my_id():
		player = f
		f.armor = Settings.value("ruestung")
		f.brain = player_brain
		player_brain.reset()
		targeting.reset()
		_look = Vector2.ZERO
		_turn_left = 0.0
	elif f.id < 0 and net.is_host():
		var ai := AiBrain.new()
		ai.passive = Settings.value("passiv")
		f.brain = ai
	else:
		f.remote = true
	fighters.append(f)


func fighter(id: int) -> Fighter:
	for f in fighters:
		if f.id == id:
			return f
	return null


func remove_fighter(id: int) -> void:
	var gone := fighter(id)
	if gone == null:
		return
	fighters.erase(gone)
	if targeting.current == gone:
		targeting.current = null
	if overlay.candidate == gone:
		overlay.candidate = null
	for f in fighters:
		if f.focus == gone:
			f.focus = null
		if f.target == gone:
			f.target = null
		if f.brain is AiBrain and f.brain.victim == gone:
			f.brain.victim = null
	gone.queue_free()


func _clear_fighters() -> void:
	player = null
	overlay.fighter = null
	overlay.candidate = null
	targeting.reset()
	for f in fighters:
		f.queue_free()
	fighters.clear()


## Nächster Gegner, der bisherige wird bevorzugt. Die eigene Figur nutzt Targeting.
func nearest_enemy(f: Fighter) -> Fighter:
	var best: Fighter = null
	var best_dist := FOCUS_RANGE
	for other in fighters:
		if not other.alive or other.team == f.team:
			continue
		var dist := f.pos.distance_to(other.pos) - (0.8 if other == f.target else 0.0)
		if dist < best_dist:
			best = other
			best_dist = dist
	f.target = best
	return best


func _physics_process(dt: float) -> void:
	if not playing or ((menu.visible or panel.visible) and not net.online()):
		return
	player_brain.active = not menu.visible and not panel.visible
	if net.is_host():
		director.update(fighters, Settings.value("angreifer_max"), dt)
	for f in fighters:
		if not f.alive or f.brain == null:
			continue
		if f.brain == player_brain:
			_aim_player(dt)
			f.brain.think(f, f.target, dt)
		elif f.brain is AiBrain and f.brain.directed:
			f.brain.think(f, f.brain.victim, dt)
		else:
			f.brain.think(f, nearest_enemy(f), dt)
	for f in fighters:
		f.tick(dt)
	for i in fighters.size():
		for k in range(i + 1, fighters.size()):
			_keep_apart(fighters[i], fighters[k])
			# Jeder PC prüft nur Kämpfe seiner eigenen Figur.
			if fighters[i] == player or fighters[k] == player:
				combat.resolve(fighters[i], fighters[k], dt)
	if net.is_host():
		_check_round_end()
	_ticks += 1
	if net.online() and _ticks % SEND_EVERY == 0:
		_send_states()


func _keep_apart(a: Fighter, b: Fighter) -> void:
	if not a.alive or not b.alive:
		return
	var d := b.pos - a.pos
	# Gegner halten untereinander etwas mehr Abstand
	var gap := (0.95 if a.team == 1 and b.team == 1 else 0.7) - d.length()
	if gap > 0.0:
		var n := d.normalized() if d.length() > 0.001 else Vector3.RIGHT
		a.pos -= n * gap * 0.5
		b.pos += n * gap * 0.5


# --- Netzwerk ----------------------------------------------------------------

func _send_states() -> void:
	if not net.is_host():
		if player and player.alive:
			net.send_state(round_number, player.net_state())
		return
	var ids := PackedInt32Array()
	var states := PackedFloat32Array()
	for f in fighters:
		if f.alive:
			ids.append(f.id)
			states.append_array(f.net_state())
	net.send_world(round_number, ids, states, _acks)


## Host: Zustand eines Mitspielers
func remote_player(id: int, number: int, state: PackedFloat32Array) -> void:
	var f := fighter(id)
	if f and f.alive and number == round_number:
		f.net_apply(state, true)


## Mitspieler: Zustand aller anderen Figuren
func remote_world(number: int, ack: int, ids: PackedInt32Array, states: PackedFloat32Array) -> void:
	if number != round_number:
		return
	for i in ids.size():
		var f := fighter(ids[i])
		if f and f.remote and f.alive:
			f.net_apply(states.slice(i * Fighter.NET_SIZE, (i + 1) * Fighter.NET_SIZE), ack >= f.wait_event)


func load_round(number: int, new_wins: int, new_losses: int, roster: Array) -> void:
	round_number = number
	_kills = 0
	shells = 0
	wins = new_wins
	losses = new_losses
	$HUD/Message.text = ""
	_clear_fighters()
	for entry: Array in roster:
		spawn_entry(entry)
	_snap_camera()
	if not playing:
		_event_number = 0
		_enter_game()
		net.send_my_weapon(my_weapon.to_array())


## Host: Ein Mitspieler meldet eine Parade oder einen Treffer.
func player_event(id: int, number: int, event_number: int, data: Dictionary) -> void:
	_acks[id] = event_number
	if number != round_number or data.is_empty():
		return
	apply_event(data)
	net.send_relay(data, id)


## Ereignis von einem anderen PC nachvollziehen
func apply_event(d: Dictionary) -> void:
	var a := fighter(d.a)
	var b := fighter(d.b)
	if b == null:
		return
	if d.type == "clash":
		if a and a.alive and b.alive:
			Combat.apply_clash(a, b, d.rel, d.push_a, d.push_b)
			_clash_effects(d.point, d.rel.length())
	elif d.type == "chop":
		if b.alive:
			_chop_effects(b, d.point, d.length)
			Combat.apply_chop(b, d.length)
	elif d.type == "shot":
		_shot_effects(b)
	elif d.type == "deflect":
		if a and a.alive and b.alive:
			Combat.apply_deflect(a, b, d.push)
			_clash_effects(d.point, 9.0)
	elif d.type == "bash":
		if b.alive:
			Combat.apply_bash(a, b, d.push, d.opened)
			_bash_effects(b, d.opened)
	else:
		Combat.apply_hit(a, b, d)
		_hit_effects(b, d)


## Eigenes Ereignis: Die Wirkung ist hier schon da, jetzt erfahren es die anderen.
func _publish(a: Fighter, b: Fighter, data: Dictionary) -> void:
	data.a = a.id
	data.b = b.id
	if net.is_host():
		net.send_relay(data)
		return
	_event_number += 1
	a.wait_event = _event_number
	b.wait_event = _event_number
	net.send_event(round_number, _event_number, data)


# --- Waffen ------------------------------------------------------------------

func _choose_weapon(w: Weapon) -> void:
	my_weapon = w
	if player:
		player.set_weapon(w)
	if net.is_host():
		net.send_weapon(1, w.to_array())
		if Settings.value("gegnerwaffe") == 4 and mode != "arena":
			_arm_enemies()
	else:
		net.send_my_weapon(w.to_array())


## Im Tab-Menü wurde etwas geändert.
func _on_setting(key: String) -> void:
	var all := key == "alles"
	if all or key == "waffe" or key in Settings.WEAPON_KEYS:
		_choose_weapon(Settings.weapon())
	if all or key in ["anzahl", "leben"]:
		_new_round = true
	if (all or key == "gegnerwaffe") and mode != "arena":
		_arm_enemies()
	if (all or key == "ruestung") and player:
		player.armor = Settings.value("ruestung")
	if all or key == "passiv":
		for f in fighters:
			if f.id < 0 and f.brain is AiBrain:
				f.brain.passive = Settings.value("passiv")


func _arm_enemies() -> void:
	if not net.is_host():
		return
	for f in fighters:
		if f.id < 0 and f.alive:
			var w := _enemy_weapon()
			f.set_weapon(Weapon.from_array(w))
			net.send_weapon(f.id, w)


func _enemy_weapon() -> Array:
	var choice: int = Settings.value("gegnerwaffe")
	if choice == 4:
		return my_weapon.to_array().slice(0, 4)     # ohne Tempo und Energie
	return Weapon.PRESETS.values()[choice if choice < Weapon.ENEMY_KINDS else randi() % Weapon.ENEMY_KINDS]


func weapon_changed(id: int, weapon: Array) -> void:
	if net.is_host():
		_weapons[id] = weapon
	var f := fighter(id)
	if f:
		f.set_weapon(Weapon.from_array(weapon))


# --- Treffer und Effekte -----------------------------------------------------

func _on_clash(a: Fighter, b: Fighter, point: Vector3, rel: Vector3, push_a: Vector3, push_b: Vector3) -> void:
	_publish(a, b, {"type": "clash", "point": point, "rel": rel, "push_a": push_a, "push_b": push_b})
	_clash_effects(point, rel.length())


func _on_hit(attacker: Fighter, victim: Fighter, h: Dictionary) -> void:
	h.type = "hit"
	_publish(attacker, victim, h)
	_hit_effects(victim, h)
	if attacker == player and mode == "arena" and h.zone != "Leiche" and not victim.alive:
		_kills += 1
		if _kills >= Arena.SHELL_KILLS:
			_kills = 0
			shells += 1


func _on_chop(attacker: Fighter, victim: Fighter, point: Vector3, length: float) -> void:
	_publish(attacker, victim, {"type": "chop", "point": point, "length": length})
	_chop_effects(victim, point, length)


## Das abgeschnittene Stück fällt herunter.
func _chop_effects(victim: Fighter, point: Vector3, _length: float) -> void:
	sfx.play("clang", point, 0.8)
	sfx.burst(point, Color(0.5, 0.9, 1.0), 16)
	var piece := Parts.node(self, BoxMesh.new(), Parts.paint(Color(0.7, 0.72, 0.76), 0.4))
	piece.mesh.size = Vector3(0.04, 0.35, 0.03)
	piece.transform = Transform3D(Parts.along(victim.p[Fighter.GRIP], victim.p[Fighter.TIP]), point)
	var fall := create_tween().set_parallel()
	fall.tween_property(piece, "position", Vector3(point.x, 0.03, point.z) + victim.right() * randf_range(-0.6, 0.6), 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_property(piece, "rotation", Vector3(PI / 2, randf() * TAU, 0), 0.45)
	fall.chain().tween_interval(4.0)
	fall.chain().tween_callback(piece.queue_free)


# --- Schrotflinte, der Bonus in der Arena ------------------------------------

const SHOT_RANGE := 12.0
const SHOT_WIDE := 0.28         ## halber Öffnungswinkel (rad)

## Ziehen, schießen, weg. Trifft alle, die davor stehen, aus der Nähe am stärksten.
func fire_shotgun() -> void:
	if mode != "arena" or player == null or not player.alive or shells <= 0:
		return
	shells -= 1
	_publish(player, player, {"type": "shot"})
	_shot_effects(player)
	var from := player.p[Fighter.CHEST]
	for f: Fighter in fighters.duplicate():
		if f.team == player.team or not f.alive:
			continue
		var to := (f.p[Fighter.CHEST] - from) * Vector3(1, 0, 1)
		var far := to.length()
		if far > SHOT_RANGE or to.angle_to(player.forward()) > SHOT_WIDE + 0.35 / maxf(far, 0.5):
			continue
		var share := clampf(1.2 - far / SHOT_RANGE, 0.2, 1.0)
		var h := {"point": f.p[Fighter.CHEST], "damage": 190.0 * share, "impulse": to.normalized() * 24.0 * share, "zone": "Schrot",
			"bone": Fighter.TORSO, "power": 0.0, "sever": share > 0.85, "t": 0.5, "force": 99.0, "pierce": false}
		Combat.apply_hit(player, f, h)
		_on_hit(player, f, h)


func _shot_effects(who: Fighter) -> void:
	var from := who.p[Fighter.CHEST] + who.right() * 0.12 + who.forward() * 0.35 + Vector3.DOWN * 0.08
	var gun := Node3D.new()
	add_child(gun)
	gun.transform = Transform3D(Basis.looking_at(who.forward()), from)
	for part: Array in LabGuns.GUNS[3].form:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		Parts.node(gun, mesh, Parts.paint(part[2], 0.5)).position = part[1]
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.7, 0.3)
	flash.light_energy = 6.0
	flash.omni_range = 7.0
	flash.position = Vector3(0, 0.1, -0.9)
	gun.add_child(flash)
	var muzzle := from + who.forward() * 0.8
	sfx.play("shot", muzzle, 1.0)
	sfx.burst(muzzle, Color(1.0, 0.75, 0.3), 30)
	sfx.burst(muzzle, Color(0.6, 0.6, 0.6), 20)
	_shake = maxf(_shake, 1.0 if who == player else 0.4)
	get_tree().create_timer(0.07).timeout.connect(flash.queue_free)
	get_tree().create_timer(0.55).timeout.connect(gun.queue_free)


func _on_deflect(attacker: Fighter, victim: Fighter, push: Vector3, point: Vector3) -> void:
	_publish(attacker, victim, {"type": "deflect", "push": push, "point": point})
	_clash_effects(point, 9.0)


func _on_bash(attacker: Fighter, victim: Fighter, push: Vector3, opened: bool) -> void:
	_publish(attacker, victim, {"type": "bash", "push": push, "opened": opened})
	_bash_effects(victim, opened)


func _bash_effects(victim: Fighter, opened: bool) -> void:
	var at := victim.p[Fighter.CHEST]
	sfx.play("thud", at, 0.5)
	if opened:
		sfx.play("clang", at, 0.7)
		sfx.burst(at, Color(1.0, 0.85, 0.4), 12)
	_shake = maxf(_shake, 0.4 if opened else 0.2)


func _clash_effects(point: Vector3, strength: float) -> void:
	sfx.play("clang", point, strength / 14.0)
	sfx.burst(point, Color(1.0, 0.85, 0.4), 10)
	_shake = maxf(_shake, clampf(strength / 20.0, 0.1, 0.6))


func _hit_effects(victim: Fighter, h: Dictionary) -> void:
	var point: Vector3 = h.point
	var strength: float = 40.0 if h.sever else h.damage
	if strength < Combat.LIGHT and h.zone != "Leiche":
		# Leichte Berührung: leise, höchstens ein Tropfen
		sfx.play("thud", point, 0.05 + strength * 0.06)
		if strength > 1.5:
			sfx.burst(point, Parts.BLOOD, 2)
		return
	sfx.play("thud", point, 0.3 + strength / 50.0)
	sfx.burst(point, Parts.BLOOD, int(clampf(strength * 0.7, 6, 34)))
	for i in (4 if h.sever else 1):
		Sfx.stain(point + Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35)), randf_range(0.05, 0.16))
	_shake = maxf(_shake, 0.9 if victim == player else 0.45)


# --- Anvisieren --------------------------------------------------------------

func _aim_player(dt: float) -> void:
	player.turn_speed = Settings.value("drehtempo")
	targeting.update(player, fighters, lock_on, dt)
	if player.look.is_finite():
		player.turn_speed *= 0.5        # auf eine Gruppe ruhiger drehen
	if player_brain.phase != PlayerBrain.Phase.FREE:
		player.turn_speed = 0.0         # beim Stich hält der Blick still
	# Nach der Freiansicht ohne Ziel dreht sich die Figur in Blickrichtung.
	var step := clampf(_turn_left, -7.0 * dt, 7.0 * dt)
	_turn_left -= step
	player.turn += step


## Deckung gegen den Schlag, der der jetzigen Deckung am nächsten ist
func _cover_help() -> Vector2:
	var best := Vector2.INF
	for f in fighters:
		if f.team == player.team:
			continue
		var cover := Combat.threat(player, f)
		if cover.is_finite() and (not best.is_finite() or cover.distance_to(player.aim) < best.distance_to(player.aim)):
			best = cover
	return best


## Der Punkt in der Welt unter dem Zielpunkt der Maus. Liegt dort ein Gegner,
## dann der auf seinem Körper, sonst so weit vorne, wie der Stich reicht.
func stab_mark() -> Vector3:
	var dot := player.tip_at(player_brain.pointing(player))
	var from := camera.position
	var ray := (dot - from).normalized()
	var best := INF
	for f in fighters:
		if not f.alive or f.team == player.team or f.pos.distance_to(player.pos) > 6.0:
			continue
		for box: Array in Fighter.HITBOXES:
			if box[5] in Fighter.ARMS:
				continue
			var c := Geometry3D.get_closest_points_between_segments(from, from + ray * 15.0, f.p[box[0]], f.p[box[1]])
			if c[0].distance_to(c[1]) < box[2] * 1.2:
				best = minf(best, from.distance_to(c[0]))
	if best < INF:
		return from + ray * best
	var to := from - player.origin()
	var middle := -to.dot(ray)
	var reach := player.weapon.length + 1.1
	var half := reach * reach - (to + ray * middle).length_squared()
	var along := middle + sqrt(maxf(half, 0.0))
	if ray.y < 0.0:
		along = minf(along, (0.05 - from.y) / ray.y)
	return from + ray * along


func _is_looking() -> bool:
	return _looking and player != null and player.alive


## Mittlere Maustaste: umsehen, beim Loslassen den Gegner in der Bildmitte anvisieren
func _set_looking(on: bool) -> void:
	if _looking and not on and player.alive:
		var chosen := targeting.in_view(player, fighters, camera)
		if chosen:
			targeting.pick(chosen)
		elif player.focus == null and not player.look.is_finite():
			_turn_left = -_look.x
	_looking = on


# --- Kamera und Anzeige ------------------------------------------------------

func _process(dt: float) -> void:
	overlay.fighter = player if playing else null
	if not playing or player == null:
		return
	_shake = maxf(_shake - dt * 3.0, 0.0)
	overlay.looking = _is_looking()
	overlay.pointing = player_brain.pointing(player)
	overlay.candidate = targeting.in_view(player, fighters, camera) if overlay.looking else null
	for f in fighters:
		if f.team != player.team and f.alive:
			f.outline((2 if f == overlay.candidate else 1) if overlay.looking else 0, f.pos.distance_to(camera.position))
	if not overlay.looking:
		_look *= exp(-7.0 * dt)
	_update_camera(1.0 - exp((-20.0 if overlay.looking else -9.0) * dt))
	_update_hud()


func _snap_camera() -> void:
	if player:
		_update_camera(1.0)


func _update_camera(weight: float) -> void:
	var focus_point := player.center()
	var turned := Basis(Vector3.UP, player.yaw - _look.x)
	var ahead := -turned.z
	var beside := turned.x
	var far: float = Settings.value("kamera")
	var goal := focus_point * Vector3(1, 0, 1) - ahead * far + beside * 1.15 + Vector3.UP * (1.45 + far * 0.42)
	camera.position = camera.position.lerp(goal, weight)
	var look := focus_point * Vector3(1, 0, 1) + ahead * 1.6 + beside * 0.1 + Vector3.UP * (1.05 + _look.y)
	var basis_goal := Basis.looking_at(look - camera.position)
	camera.basis = camera.basis.orthonormalized().slerp(basis_goal, weight)
	camera.h_offset = randf_range(-1, 1) * _shake * 0.05
	camera.v_offset = randf_range(-1, 1) * _shake * 0.05
	ground.position = Vector3(player.pos.x, 0, player.pos.z)


func _update_hud() -> void:
	$HUD/PlayerHP.value = player.hp
	var enemy := player.target
	$HUD/EnemyHP.visible = enemy != null and enemy.alive
	if enemy:
		$HUD/EnemyHP.value = 100.0 * enemy.hp / enemy.max_hp
	var left := 0
	for f in fighters:
		if f.alive and f.team == 1:
			left += 1
	var text := "Arena, Runde %d   Gegner: %d" % [stage, left] if mode == "arena" else "Siege %d : %d Niederlagen   Gegner: %d" % [wins, losses, left]
	text += "\nMaus: Waffe führen   Linksklick: %s   WASD: laufen\nRechtsklick: Haltung wechseln (%s)\nMausrad: Ziel wechseln   Mittlere Taste halten: umsehen\nQ: Anvisieren (%s)   1-5: Waffe   Umschalt: rennen   T: Rüstung (%s)\nTab: Einstellungen   F11: Vollbild   Esc: Menü" % [
		"Wegstoßen" if player_brain.blocking else "Stich", "Block" if player_brain.blocking else "Angriff", "an" if lock_on else "aus",
		["keine", "leichte", "schwere"][Settings.value("ruestung")]]
	if mode == "arena":
		text += "\nF: Schrotflinte, %s" % ("%d Schuss bereit!" % shells if shells > 0 else "noch %d Siege bis zum Schuss" % (Arena.SHELL_KILLS - _kills))
	if net.is_host():
		text += "   R: neu starten"
	if Settings.value("fps"):
		text += "\n%d Bilder pro Sekunde" % Engine.get_frames_per_second()
	$HUD/Info.text = text


func show_over(won: bool, new_wins: int, new_losses: int) -> void:
	wins = new_wins
	losses = new_losses
	$HUD/Message.text = "Gewonnen!" if won else "Besiegt!"


## F11 gilt überall, auch im Hauptmenü und während einer Texteingabe.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		var full := get_window().mode == Window.MODE_FULLSCREEN
		get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _is_looking():
			_look.x = wrapf(_look.x + event.relative.x * 0.004, -PI, PI)
			_look.y = clampf(_look.y - event.relative.y * 0.004, -1.0, 1.2)
		else:
			player_brain.add_mouse(event.relative)
	elif event is InputEventMouseButton and not menu.visible and not panel.visible and player:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_set_looking(event.pressed)
		elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			player_brain.act()
		elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			player_brain.blocking = not player_brain.blocking
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			targeting.cycle(player, fighters, 1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			targeting.cycle(player, fighters, -1)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				if menu.visible or panel.visible:
					_resume()
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
					menu.show_pause(_host_info, net.is_host())
			KEY_TAB:
				if panel.visible:
					_resume()
				elif not menu.visible:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
					_looking = false
					panel.open(net.is_host())
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				if not menu.visible:
					Settings.put_preset(Weapon.PRESETS.keys()[event.physical_keycode - KEY_1])
					panel.refresh()
					_choose_weapon(Settings.weapon())
			KEY_F:
				if not menu.visible and not panel.visible:
					fire_shotgun()
			KEY_T:
				if not menu.visible:
					Settings.put("ruestung", (Settings.value("ruestung") + 1) % Fighter.ARMOR.size())
					panel.refresh()
					_on_setting("ruestung")
			KEY_Q:
				lock_on = not lock_on
			KEY_R:
				if net.is_host() and not menu.visible:
					start_round()
