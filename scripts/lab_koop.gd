class_name LabKoop
extends RefCounted
## Koop für das Labor. Alles, was die PCs voneinander wissen müssen, läuft hier durch.
##
## - Jeder PC rechnet seine eigenen Schüsse samt Treffern sofort selbst und meldet das Ergebnis:
##   wer getroffen ist und welche Steine fehlen. Bei den anderen wird der Schuss nur nachgespielt
##   (replay) und richtet dort nichts an.
## - Der Host rechnet Gegnergruppen, Wellen, Missionen und wer mit einstürzenden Mauern fällt.
## - Einstürze, Staub, Trümmer und herumfliegende Figuren macht jeder PC selbst.
##   Ab und zu schickt der Host, welche Steine noch stehen, damit nichts auseinanderläuft.
##
## Alles fasst sich in Päckchen zu 20 pro Sekunde zusammen. Die Netzbefehle stehen in net.gd.

const FLUSH := 3                ## Schritte zwischen zwei Päckchen
const GROUPS := 12
const STATUS := 30
const WALLS := 90
const STATE_SIZE := 16
const KILL := 12                ## Bytes pro Getroffenem
const BRICK := 6                ## Bytes pro Stein
## Ereignisse und ihre Felder. Was hier nicht passt, wird verworfen.
const EVENTS := {
	"A": [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3],                    # Schuss aus LabGuns.GUNS
	"L": [TYPE_STRING, TYPE_FLOAT, TYPE_VECTOR3, TYPE_VECTOR3],     # Rakete, Bombe, Granate
	"S": [TYPE_VECTOR3, TYPE_VECTOR3, TYPE_FLOAT],                  # Leuchtspur
	"E": [TYPE_VECTOR3, TYPE_FLOAT, TYPE_FLOAT],                    # Explosion
	"K": [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_FLOAT],        # Stein geworfen
	"k": [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3],                    # wo der Stein jetzt ist
	"W": [TYPE_INT],                                                # Geschütz oder Nest der Gegner zerstört
	"U": [TYPE_STRING],                                             # Killstreak benutzt
	"C": [],                                                        # Plätze tauschen
	"M": [TYPE_STRING, TYPE_FLOAT],                                 # Meldung
	# Nur vom Host:
	"N": [TYPE_ARRAY], "P": [TYPE_INT, TYPE_PACKED_BYTE_ARRAY],     # neue Gruppen, Mauerwerk
	"X": [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3, TYPE_FLOAT],        # Schuss der Gegner
	"T": [TYPE_VECTOR3],                                            # Rakete trifft den Helikopter
	"Z": [TYPE_ARRAY, TYPE_ARRAY], "Q": [TYPE_INT]}                 # Stand, Mitspieler weg
const HOST_ONLY := ["N", "P", "X", "T", "Z", "Q"]

var lab: Lab
var net: Net
var ready := false              ## Mitspieler: erst nach dem Aufbau vom Host
var replay := false             ## spielt gerade etwas Fremdes nach
var quiet := false              ## Einsturz: nicht melden
var gen := 0                    ## Nummer des Aufbaus, alte Päckchen werden verworfen
var slot := 0                   ## Platz und Farbe
var mates := {}                 ## ID -> LabMate
var _events := []
var _kills := PackedByteArray()
var _bricks := PackedByteArray()
var _pending := []              ## gerade Getroffener, sein Schicksal kommt gleich
var _steps := 0
var _sent := {}                 ## Bauwerk -> Steine bei der letzten Übertragung


func _init(where: Lab, connection: Net) -> void:
	lab = where
	net = connection


func host() -> bool:
	return net.is_host()


func me() -> int:
	return net.my_id()


# --- Melden ------------------------------------------------------------------

func _listening() -> bool:
	return net.online() and not replay and not quiet


func note(event: Array) -> void:
	if _listening():
		_events.append(event)


## Lab._take: Einer ist getroffen. Gleich danach sagt fate(), was mit ihm passiert.
func taken(g: Lab.Group, i: int) -> void:
	if _listening():
		_pending = [g.id, i]


func fate(kind: int, push: Vector3) -> void:
	if _pending.is_empty():
		return
	var at := _kills.size()
	_kills.resize(at + KILL)
	_kills.encode_u16(at, _pending[0])
	_kills.encode_u16(at + 2, _pending[1])
	_kills.encode_u16(at + 4, kind)
	for k in 3:
		_kills.encode_s16(at + 6 + k * 2, clampi(roundi(push[k] * 100.0), -32000, 32000))
	_pending = []


func broken(b: LabBau, i: int, push: Vector3, dust: bool) -> void:
	if not _listening():
		return
	var at := _bricks.size()
	_bricks.resize(at + BRICK)
	_bricks.encode_u8(at, lab.baus.find(b))
	# Oberstes Bit: zu Staub zerfallen
	_bricks.encode_u16(at + 1, i | (0x8000 if dust else 0))
	for k in 3:
		_bricks.encode_s8(at + 3 + k, clampi(roundi(push[k] * 5.0), -127, 127))


func tick(_dt: float) -> void:
	_steps += 1
	if not net.online():
		return
	if _steps % FLUSH == 0:
		for s in lab._stones:
			if s.owner == 0 and _steps % (FLUSH * 2) == 0 and s.vel != Vector3.ZERO:
				note(["k", s.id, s.node.position, s.vel])
		if host():
			if _steps % STATUS == 0:
				note_status()
			if _steps % WALLS == 0:
				_note_walls()
			if _steps % GROUPS == 0:
				_send_groups()
		flush()
		net.send_lab_state(_my_state())


func note_status() -> void:
	note(["Z", lab.waves.status(), lab.mission.status() if lab.mission else []])


func flush() -> void:
	if _events or _kills or _bricks:
		net.send_lab([gen, _events, _kills, _bricks])
		_events = []
		_kills = PackedByteArray()
		_bricks = PackedByteArray()


func _note_walls() -> void:
	for i in lab.baus.size():
		var b := lab.baus[i]
		if _sent.get(i, b.plan.pos.size()) != b.left:
			_sent[i] = b.left
			note(["P", i, b.pack()])


# --- Empfangen ---------------------------------------------------------------

static func valid(msg: Array) -> bool:
	if msg.size() != 4 or not msg[0] is int or not msg[1] is Array or not msg[2] is PackedByteArray or not msg[3] is PackedByteArray:
		return false
	for e: Variant in msg[1]:
		if not e is Array or e.is_empty() or not e[0] is String or not EVENTS.has(e[0]) or e.size() != EVENTS[e[0]].size() + 1:
			return false
		for k in range(1, e.size()):
			if typeof(e[k]) != EVENTS[e[0]][k - 1] or (e[k] is float and not is_finite(e[k])) or (e[k] is Vector3 and not e[k].is_finite()):
				return false
	return msg[2].size() % KILL == 0 and msg[3].size() % BRICK == 0


## Spielt nach, was ein Mitspieler getan hat. Liefert, was der Host weitergeben soll.
func receive(who: int, msg: Array) -> Array:
	var pass_on := [msg[0], [], msg[2], msg[3]]
	if not ready or msg[0] != gen:
		return [msg[0], [], PackedByteArray(), PackedByteArray()]
	var before := replay
	replay = true
	for e: Array in msg[1]:
		if who != 1 and e[0] in HOST_ONLY:
			continue
		if not e[0] in ["C", "U"]:
			pass_on[1].append(e)
		_play(who, e)
	_apply_bricks(msg[3])
	_apply_kills(msg[2])
	replay = before
	return pass_on


func _play(who: int, e: Array) -> void:
	match e[0]:
		"A":
			if e[1] >= 0 and e[1] < LabGuns.GUNS.size():
				lab.guns.fire(LabGuns.GUNS[e[1]], e[2], e[3].normalized())
		"L":
			lab.guns.launch({"sort": e[1], "drop": e[2], "radius": 1.0, "power": 0.0}, e[3], e[4].limit_length(600.0))
			lab.sound("fauch" if e[1] == "rakete" else "thud", e[3], 0.7, 1.0)
		"S":
			lab.guns.tracer(e[1], e[2].normalized(), clampf(e[3], 50.0, 900.0), 0.0, 0.0)
			lab.sound("shot", e[1], 0.5, 0.7)
		"E":
			lab.explode(e[1], clampf(e[2], 0.5, 30.0), clampf(e[3], 0.0, 6.0))
		"K":
			var s := lab.hurl(e[2], e[3], clampf(e[4], 0.2, 3.0))
			s.id = e[1]
			s.owner = who
			if mates.has(who):
				mates[who].threw()
		"k":
			for s in lab._stones:
				if s.owner == who and s.id == e[1]:
					s.node.position = s.node.position.lerp(e[2], 0.5)
					s.vel = e[3]
		"W":
			if lab.mission:
				lab.mission.wreck(e[1])
		"U":
			if host() and lab.waves.stock.has(e[1]):
				lab.waves.stock[e[1]] = maxi(lab.waves.stock[e[1]] - 1, 0)
		"C":
			if host() and lab.mission:
				lab.mission.swap(who)
		"M":
			lab.say(e[1], e[2])
		"N":
			lab.waves.sweep()
			for data: Array in e[1]:
				_add_group(data)
			lab._show_shadows()
		"P":
			if e[1] >= 0 and e[1] < lab.baus.size():
				lab.follow(lab.baus[e[1]], e[2])
		"X":
			if lab.mission:
				lab.mission.incoming(e[1], e[2], e[3], e[4])
		"T":
			if lab.mission:
				lab.mission.rocket_hit(e[1])
		"Z":
			lab.waves.load_status(e[1])
			if lab.mission:
				lab.mission.load_status(e[2])
		"Q":
			_drop_mate(e[1])


func _apply_kills(data: PackedByteArray) -> void:
	if data.is_empty():
		return
	var by_id := {}
	for g in lab.groups:
		by_id[g.id] = g
	for at in range(0, data.size(), KILL):
		var g: Lab.Group = by_id.get(data.decode_u16(at))
		var i := data.decode_u16(at + 2)
		if g == null or i >= g.alive.size() or not g.alive[i]:
			continue
		var push := Vector3(data.decode_s16(at + 6), data.decode_s16(at + 8), data.decode_s16(at + 10)) / 100.0
		var stood := lab._take(g, i)
		match data.decode_u16(at + 4):
			0: lab.to_dust(stood, push)
			1: lab.to_pieces(stood, push)
			_: lab.to_body(stood, push)


func _apply_bricks(data: PackedByteArray) -> void:
	for at in range(0, data.size(), BRICK):
		var n := data.decode_u8(at)
		var i := data.decode_u16(at + 1)
		var dust := i & 0x8000 != 0
		i &= 0x7fff
		if n >= lab.baus.size() or i >= lab.baus[n].alive.size() or not lab.baus[n].alive[i]:
			continue
		var push := Vector3(data.decode_s8(at + 3), data.decode_s8(at + 4), data.decode_s8(at + 5)) / 5.0
		lab.baus[n].hit_way = lab._flat(push, push)
		lab._shatter(lab.baus[n], i, push, dust)


# --- Aufbau ------------------------------------------------------------------

## Host: Modus beginnt
func begin() -> void:
	slot = 0
	lab.restart()


## Host: Es wurde neu aufgestellt, alle bekommen den ganzen Stand.
func publish() -> void:
	gen += 1
	ready = true
	_events = []
	_kills = PackedByteArray()
	_bricks = PackedByteArray()
	_pending = []
	_sent = {}
	if net.online():
		net.send_lab_load(_whole(), lab.link._slots)


## Der ganze Stand, auch für einen, der mittendrin dazukommt
func _whole() -> Dictionary:
	var walls := []
	for b in lab.baus:
		walls.append([LabPlan._known.find_key(b.plan), b.at, b.pack() if b.left < b.plan.pos.size() else PackedByteArray()])
	return {"gen": gen, "walls": walls, "groups": lab.groups.filter(func(g: Lab.Group) -> bool: return g.left > 0).map(_group_data),
		"kills": lab.kills, "waves": lab.waves.status(),
		"mission": lab.mission.layout if lab.mission else {}, "status": lab.mission.status() if lab.mission else []}


func joined(id: int) -> void:
	# Erst melden, was noch aussteht, sonst fehlt es dem Neuen oder käme doppelt.
	flush()
	net.send_lab_load(_whole(), lab.link._slots, id)
	lab.tell("Ein Mitspieler ist dabei.")


func left(id: int) -> void:
	note(["Q", id])
	_drop_mate(id)
	lab.say("Ein Mitspieler ist weg.")


func _drop_mate(id: int) -> void:
	if mates.has(id):
		mates[id].queue_free()
		mates.erase(id)
	if host() and lab.mission:
		lab.mission.gone(id)


## Mitspieler: alles so aufstellen wie beim Host
func load_all(data: Dictionary, my_slot: int) -> void:
	slot = my_slot
	LabMate.tint(lab, lab.player, slot)
	gen = data.gen
	_events = []
	_kills = PackedByteArray()
	_bricks = PackedByteArray()
	_pending = []
	lab._clear()
	replay = true
	for w: Array in data.walls:
		var bau := lab.raise(w[0], w[1])
		if w[2].size():
			for i in bau.missing(w[2]):
				bau.remove(i)
	for g: Array in data.groups:
		_add_group(g)
	replay = false
	lab.kills = data.kills
	lab.waves.reset()
	lab.waves.load_status(data.waves)
	lab._show_shadows()
	ready = true
	if lab.mission:
		lab.mission.load_layout(data.mission)
		lab.mission.load_status(data.status)
		lab.mission.settle()
	else:
		lab._to_start()
		lab.player.position.x = ceilf(slot / 2.0) * (1.6 if slot % 2 == 1 else -1.6)
		lab.take(lab.player)


func announce_groups(list: Array[Lab.Group]) -> void:
	if net.online():
		note(["N", list.map(_group_data)])


func _group_data(g: Lab.Group) -> Array:
	var spots := PackedByteArray()
	spots.resize(g.pos.size() * 6)
	for i in g.pos.size():
		for k in 3:
			spots.encode_s16(i * 6 + k * 2, roundi(g.pos[i][k] * 100.0))
	return [g.id, g.at, g.fixed, g.speed, spots, PackedByteArray() if g.left == g.pos.size() else g.alive]


func _add_group(d: Array) -> void:
	var raw: PackedByteArray = d[4]
	var spots := PackedVector3Array()
	for at in range(0, raw.size(), 6):
		spots.append(Vector3(raw.decode_s16(at), raw.decode_s16(at + 2), raw.decode_s16(at + 4)) / 100.0)
	var g := lab._group(d[1], spots)
	g.id = d[0]
	g.fixed = d[2]
	g.speed = d[3]
	lab.alive += g.left
	var standing: PackedByteArray = d[5]
	for i in standing.size():
		if not standing[i]:
			lab._take(g, i)


func _send_groups() -> void:
	var data := PackedByteArray()
	for g in lab.groups:
		if g.left == 0 or g.fixed or not lab.opt.defend:
			continue
		var at := data.size()
		data.resize(at + 7)
		data.encode_u16(at, g.id)
		data.encode_s16(at + 2, roundi(g.at.x * 20.0))
		data.encode_s16(at + 4, roundi(g.at.z * 20.0))
		data.encode_u8(at + 6, 1 if not g.stuck and (lab.waves.goal - g.at).length() > g.radius * 0.4 else 0)
	# In Häppchen, damit jedes in ein Netzwerkpaket passt
	for from in range(0, data.size(), 1050):
		net.send_lab_groups(gen, data.slice(from, from + 1050))


func load_groups(number: int, data: PackedByteArray) -> void:
	if not ready or number != gen or data.size() % 7:
		return
	var by_id := {}
	for g in lab.groups:
		by_id[g.id] = g
	for at in range(0, data.size(), 7):
		var g: Lab.Group = by_id.get(data.decode_u16(at))
		if g:
			g.goal_at = Vector3(data.decode_s16(at + 2) / 20.0, 0, data.decode_s16(at + 4) / 20.0)
			g.goes = data.decode_u8(at + 6) == 1


# --- Mitspieler --------------------------------------------------------------

func _my_state() -> PackedFloat32Array:
	var p := lab.player
	var what := LabMate.Doing.WALK
	var sub := 0
	var node: Node3D = p
	var turned := Quaternion(Vector3.UP, p.yaw)
	var vel := p.vel
	var extra := Vector2(Vector2(p.vel.x, p.vel.z).length(), p.pitch)
	if lab.who is LabCraft:
		var c: LabCraft = lab.who
		what = LabMate.Doing.RIDE if c.driver else LabMate.Doing.FLY
		sub = lab.crafts.find(c)
		node = c
		turned = c.basis.get_rotation_quaternion()
		vel = Vector3.ZERO if lab._panel.visible else c.vel
	elif lab.who is LabCatapult:
		what = LabMate.Doing.SIEGE
		sub = lab.who.kind
		node = lab.who
		turned = Quaternion(Vector3.UP, lab.who.yaw)
		vel = Vector3.ZERO
		extra = Vector2(lab.who.arm, 0)
	elif lab.who != p:
		vel = Vector3.ZERO
		extra.x = 0.0
	var at := node.position
	return PackedFloat32Array([what, sub, at.x, at.y, at.z, turned.x, turned.y, turned.z, turned.w, vel.x, vel.y, vel.z, p.gun, extra.x, extra.y, slot])


func mate_state(id: int, s: PackedFloat32Array) -> bool:
	if s.size() != STATE_SIZE or not ready or id == me():
		return false
	for v in s:
		if not is_finite(v):
			return false
	if not mates.has(id):
		var mate := LabMate.new()
		lab.add_child(mate)
		mate.setup(lab, int(s[15]))
		mates[id] = mate
	mates[id].apply(s)
	if lab.mission and lab.mission.kind == "heli" and id == lab.mission.pilot:
		mates[id].hide()
		lab.mission.heli().follow(mates[id].goal, Basis(mates[id].turned), mates[id].vel)
	return true


func show(dt: float) -> void:
	for id: int in mates:
		mates[id].tick(dt)
