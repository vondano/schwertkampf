class_name Net
extends Node
## Koop-Verbindung über ENet (UDP).
##
## - Jeder bewegt seine eigene Figur sofort selbst und meldet ihren Zustand.
## - Paraden und Treffer entscheidet der PC des beteiligten Spielers, ohne auf
##   den Host zu warten. Jeder erlebt also genau das, was er sieht.
## - Der Host steuert die Gegner und Runden und gibt alle Ereignisse weiter.
##   Schaden wird überall aufsummiert, dadurch bleiben die Lebenspunkte gleich.
## - Allein spielen ist dasselbe wie hosten, nur ohne offenen Port.

signal closed(why: String)

const PORT := 24555             ## derselbe Port wie im alten Spiel, UDP
const MAX_PLAYERS := 6
const CONNECT_TIMEOUT := 8.0
const PER_PACKET := 12

var game: Node                  ## main.gd
var members: Array[int] = [1]   ## nur Host: angenommene Spieler
var _peer: ENetMultiplayerPeer
var _connecting := 0.0
var _address := ""


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_connected)
	multiplayer.peer_disconnected.connect(_on_disconnected)
	multiplayer.server_disconnected.connect(func() -> void: _fail("Die Verbindung zum Host ist weg."))
	multiplayer.connection_failed.connect(func() -> void: _fail(_no_answer()))


func online() -> bool:
	return _peer != null


func is_host() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


static func version() -> String:
	return ProjectSettings.get_setting("application/config/version")


func host(port := PORT) -> String:
	close()
	var peer := ENetMultiplayerPeer.new()
	# Zwei Verbindungen mehr, damit Überzählige noch eine Absage bekommen.
	if peer.create_server(port, MAX_PLAYERS + 1) != OK:
		return "Port %d ist belegt. Läuft schon ein Spiel als Host?" % port
	_peer = peer
	multiplayer.multiplayer_peer = peer
	return ""


func join(to: String) -> String:
	close()
	_address = to.strip_edges()
	var ip := _address
	var port := PORT
	if ip.count(":") == 1:
		port = int(ip.get_slice(":", 1))
		ip = ip.get_slice(":", 0)
	if ip == "" or port <= 0 or port > 65535:
		return "Bitte die Adresse des Hosts eintragen."
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, port) != OK:
		return "Diese Adresse funktioniert nicht: %s" % _address
	_peer = peer
	multiplayer.multiplayer_peer = peer
	_connecting = CONNECT_TIMEOUT
	return ""


func close() -> void:
	_connecting = 0.0
	members = [1]
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _process(dt: float) -> void:
	if _connecting > 0.0:
		_connecting -= dt
		if _connecting <= 0.0:
			_fail(_no_answer())


func _no_answer() -> String:
	return "Keine Antwort von %s. Stimmt die Adresse, und ist beim Host Port %d (UDP) offen?" % [_address, PORT]


func _fail(why: String) -> void:
	if _peer == null:
		return
	# Nicht mitten in der Netzwerkverarbeitung schließen
	(func() -> void:
		close()
		closed.emit(why)).call_deferred()


func _on_connected(id: int) -> void:
	# Mitspieler hören hier auch voneinander, verbunden sind sie nur mit dem Host.
	if not is_host() and id != 1:
		return
	# Kurze Aussetzer sind erlaubt, nach 8 bis 15 s gilt der Platz als frei.
	_peer.get_peer(id).set_timeout(32, 8000, 15000)
	if not is_host():
		_hello.rpc_id(1, version())
		return
	# Wer sich nicht vorstellt, fliegt wieder raus.
	await get_tree().create_timer(5.0).timeout
	if _peer and not id in members and id in multiplayer.get_peers():
		_peer.disconnect_peer(id)


func _on_disconnected(id: int) -> void:
	if is_host() and id in members:
		members.erase(id)
		game.player_left(id)


@rpc("any_peer", "reliable")
func _hello(their_version: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or id in members:
		return
	if their_version != version():
		_refuse(id, "Verschiedene Versionen: Der Host hat %s, du hast %s." % [version(), their_version.left(12)])
	elif members.size() >= MAX_PLAYERS:
		_refuse(id, "Das Spiel ist voll (%d Spieler)." % MAX_PLAYERS)
	else:
		members.append(id)
		game.player_joined(id)


func _refuse(id: int, why: String) -> void:
	_refused.rpc_id(id, why)
	_peer.get_peer(id).peer_disconnect_later()


@rpc("authority", "reliable")
func _refused(why: String) -> void:
	_fail(why)


# --- Host an alle Mitspieler -------------------------------------------------

func _others() -> Array[int]:
	if _peer == null:
		return []
	# Wer gerade die Verbindung trennt, bekommt nichts mehr.
	var there := multiplayer.get_peers()
	return members.filter(func(id: int) -> bool:
		return id in there and _peer.get_peer(id).get_state() == ENetPacketPeer.STATE_CONNECTED)


## Welcher Modus läuft (siehe main.gd, MODES). Kommt vor allem anderen.
func send_mode(mode: String, only := 0) -> void:
	for id in _others():
		if only == 0 or id == only:
			_mode.rpc_id(id, mode)


## Arena: neue Runde oder Ergebnis
func send_stage(stage: int, text: String, only := 0) -> void:
	for id in _others():
		if only == 0 or id == only:
			_stage.rpc_id(id, stage, text)


func send_heal(who: int, hp: float) -> void:
	for id in _others():
		_heal.rpc_id(id, who, hp)


func send_round(number: int, wins: int, losses: int, roster: Array, only := 0) -> void:
	for id in _others():
		if only == 0 or id == only:
			_round.rpc_id(id, number, wins, losses, roster)


func send_spawn(entry: Array, except: int) -> void:
	for id in _others():
		if id != except:
			_spawn.rpc_id(id, entry)


func send_despawn(who: int) -> void:
	for id in _others():
		_despawn.rpc_id(id, who)


func send_over(won: bool, wins: int, losses: int) -> void:
	for id in _others():
		_over.rpc_id(id, won, wins, losses)


## Ereignis (Parade oder Treffer) weitergeben, außer an den, der es gemeldet hat
func send_relay(data: Dictionary, except := 0) -> void:
	for id in _others():
		if id != except:
			_relay.rpc_id(id, data)


func send_weapon(who: int, weapon: Array, except := 0) -> void:
	for id in _others():
		if id != except:
			_weapon.rpc_id(id, who, weapon)


## acks: letztes verarbeitetes Ereignis je Mitspieler
func send_world(round_number: int, ids: PackedInt32Array, states: PackedFloat32Array, acks: Dictionary) -> void:
	# In Häppchen, damit jede Nachricht in ein Netzwerkpaket passt
	for from in range(0, ids.size(), PER_PACKET):
		var some := ids.slice(from, from + PER_PACKET)
		var part := states.slice(from * Fighter.NET_SIZE, (from + PER_PACKET) * Fighter.NET_SIZE)
		for id in _others():
			_world.rpc_id(id, round_number, acks.get(id, 0), some, part)


@rpc("authority", "reliable")
func _round(number: int, wins: int, losses: int, roster: Array) -> void:
	_connecting = 0.0
	game.load_round(number, wins, losses, roster)


@rpc("authority", "reliable")
func _mode(mode: String) -> void:
	_connecting = 0.0
	game.load_mode(mode)


@rpc("authority", "reliable")
func _stage(stage: int, text: String) -> void:
	game.show_stage(stage, text)


@rpc("authority", "reliable")
func _heal(who: int, hp: float) -> void:
	game.heal(who, hp)


@rpc("authority", "reliable")
func _spawn(entry: Array) -> void:
	game.spawn_entry(entry)


@rpc("authority", "reliable")
func _despawn(who: int) -> void:
	game.remove_fighter(who)


@rpc("authority", "reliable")
func _over(won: bool, wins: int, losses: int) -> void:
	game.show_over(won, wins, losses)


@rpc("authority", "reliable")
func _relay(data: Dictionary) -> void:
	game.apply_event(data)


@rpc("authority", "reliable")
func _weapon(who: int, weapon: Array) -> void:
	game.weapon_changed(who, weapon)


@rpc("authority", "unreliable_ordered", "call_remote", 1)
func _world(round_number: int, ack: int, ids: PackedInt32Array, states: PackedFloat32Array) -> void:
	game.remote_world(round_number, ack, ids, states)


# --- Mitspieler an Host ------------------------------------------------------

func _connected() -> bool:
	return _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func send_state(round_number: int, state: PackedFloat32Array) -> void:
	if _connected():
		_state.rpc_id(1, round_number, state)


@rpc("any_peer", "unreliable_ordered", "call_remote", 1)
func _state(round_number: int, state: PackedFloat32Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or not id in members or state.size() != Fighter.NET_SIZE:
		return
	for v in state:
		if not is_finite(v):
			return
	game.remote_player(id, round_number, state)


func send_event(round_number: int, number: int, data: Dictionary) -> void:
	if _connected():
		_event.rpc_id(1, round_number, number, data)


@rpc("any_peer", "reliable")
func _event(round_number: int, number: int, data: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and id in members:
		game.player_event(id, round_number, number, data if _valid(id, data) else {})


## Nur bekannte Felder mit vernünftigen Werten, und nur wenn der Absender beteiligt ist.
const EVENTS := {
	"deflect": {"a": TYPE_INT, "b": TYPE_INT, "push": TYPE_VECTOR3, "point": TYPE_VECTOR3},
	"chop": {"a": TYPE_INT, "b": TYPE_INT, "point": TYPE_VECTOR3, "length": TYPE_FLOAT},
	"shot": {"a": TYPE_INT, "b": TYPE_INT},
	"bash": {"a": TYPE_INT, "b": TYPE_INT, "push": TYPE_VECTOR3, "opened": TYPE_BOOL},
	"clash": {"a": TYPE_INT, "b": TYPE_INT, "point": TYPE_VECTOR3, "rel": TYPE_VECTOR3,
		"push_a": TYPE_VECTOR3, "push_b": TYPE_VECTOR3},
	"hit": {"a": TYPE_INT, "b": TYPE_INT, "point": TYPE_VECTOR3, "damage": TYPE_FLOAT, "impulse": TYPE_VECTOR3,
		"zone": TYPE_STRING, "bone": TYPE_INT, "power": TYPE_FLOAT, "sever": TYPE_BOOL, "t": TYPE_FLOAT,
		"force": TYPE_FLOAT, "pierce": TYPE_BOOL}}


func _valid(id: int, d: Dictionary) -> bool:
	if not d.get("type") is String or not EVENTS.has(d.type):
		push_warning("Unbekanntes Ereignis verworfen")
		return false
	var fields: Dictionary = EVENTS[d.type]
	for key: String in fields:
		var v: Variant = d.get(key)
		if typeof(v) != fields[key] or (v is Vector3 and not v.is_finite()) or (v is float and not (v >= 0.0 and v < 1000.0)):
			push_warning("Fehlerhaftes Ereignis verworfen: %s" % key)
			return false
	if d.type == "hit" and (d.bone < 0 or (d.zone != "Leiche" and d.bone >= Fighter.BONES.size())):
		return false
	return d.size() == fields.size() + 1 and id in [d.a, d.b]


func send_my_weapon(weapon: Array) -> void:
	if _connected():
		_my_weapon.rpc_id(1, weapon)


@rpc("any_peer", "reliable")
func _my_weapon(weapon: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and id in members:
		var clean := Weapon.from_array(weapon).to_array()
		game.weapon_changed(id, clean)
		send_weapon(id, clean, id)


# --- Labor-Modi, Inhalt siehe lab_koop.gd -------------------------------------

## Aufbau und Stand, vom Host an alle oder an einen, der gerade dazukommt
func send_lab_load(data: Dictionary, slots: Dictionary, only := 0) -> void:
	for id in _others():
		if only == 0 or id == only:
			_lab_load.rpc_id(id, data, slots.get(id, 1))


@rpc("authority", "reliable")
func _lab_load(data: Dictionary, slot: int) -> void:
	if game.lab:
		game.lab.koop.load_all(data, slot)


## Ereignisse. Der Host gibt sie an die anderen weiter, who = von wem sie stammen.
func send_lab(msg: Array, who := 1) -> void:
	if not is_host():
		if _connected():
			_lab_up.rpc_id(1, msg)
		return
	for id in _others():
		if id != who:
			_lab_down.rpc_id(id, who, msg)


@rpc("any_peer", "reliable")
func _lab_up(msg: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and id in members and game.lab and LabKoop.valid(msg):
		send_lab(game.lab.koop.receive(id, msg), id)


@rpc("authority", "reliable")
func _lab_down(who: int, msg: Array) -> void:
	if game.lab and LabKoop.valid(msg):
		game.lab.koop.receive(who, msg)


## Wo jeder Spieler ist und was er hält
func send_lab_state(state: PackedFloat32Array, who := 1) -> void:
	if not is_host():
		if _connected():
			_lab_state_up.rpc_id(1, state)
		return
	for id in _others():
		if id != who:
			_lab_state_down.rpc_id(id, who, state)


@rpc("any_peer", "unreliable_ordered", "call_remote", 2)
func _lab_state_up(state: PackedFloat32Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and id in members and game.lab and game.lab.koop.mate_state(id, state):
		send_lab_state(state, id)


@rpc("authority", "unreliable", "call_remote", 2)
func _lab_state_down(who: int, state: PackedFloat32Array) -> void:
	if game.lab:
		game.lab.koop.mate_state(who, state)


## Wo die Gegnergruppen stehen
func send_lab_groups(gen: int, data: PackedByteArray) -> void:
	for id in _others():
		_lab_groups.rpc_id(id, gen, data)


@rpc("authority", "unreliable_ordered", "call_remote", 3)
func _lab_groups(gen: int, data: PackedByteArray) -> void:
	if game.lab:
		game.lab.koop.load_groups(gen, data)


## Adressen im eigenen Netz, zum Weitergeben im selben Haushalt
static func local_addresses() -> Array[String]:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") \
				or (a.begins_with("172.") and int(a.get_slice(".", 1)) in range(16, 32)):
			out.append(a)
	return out
