class_name Director
extends RefCounted
## Verteilt die Gegner (nur beim Host): wer wen angreift, wer gerade zuschlagen
## darf und wo die anderen warten. Die Wartenden bleiben im Bogen vor dem Spieler.

const INTERVAL := 0.2
const ARC := 1.25               ## halbe Breite des Bogens (rad)
const RING := 2.9               ## Abstand der Wartenden (m)
const RING_GAP := 1.2
const FRONT_TURN := 0.8         ## so schnell folgt der Bogen der Blickrichtung (rad/s)
const BEHIND := 1.7             ## ab diesem Winkel gilt ein Gegner als hinter dem Spieler

var _time := 0.0
var _front := {}                ## Spieler-ID -> Richtung, um die sich alle verteilen


func update(fighters: Array[Fighter], attackers: int, dt: float) -> void:
	_time -= dt
	if _time > 0.0:
		return
	_time = INTERVAL
	var players: Array[Fighter] = []
	var foes: Array[Fighter] = []
	for f in fighters:
		if f.alive and f.team == 0:
			players.append(f)
		elif f.alive and f.id < 0 and f.brain is AiBrain:
			foes.append(f)

	# Gegner gleichmäßig auf die Spieler verteilen, nahe zuerst
	var groups := {}
	for q in players:
		groups[q] = []
	for foe in foes:
		# Ist das Ziel gefallen, wird der Schlag abgebrochen und nicht am nächsten beendet.
		if not foe.brain.victim in players:
			foe.brain.cancel()
		# Wer gerade zuschlägt, bleibt bei seinem Ziel.
		if foe.brain.state != AiBrain.State.GUARD and foe.brain.victim in players:
			groups[foe.brain.victim].append(foe)
			continue
		var best: Fighter = null
		var best_score := INF
		for q in players:
			var score: float = foe.pos.distance_to(q.pos) + groups[q].size() * 1.2 - (1.5 if foe.brain.victim == q else 0.0)
			if score < best_score:
				best = q
				best_score = score
		foe.brain.victim = best
		if best:
			groups[best].append(foe)
	for q: Fighter in groups:
		_arrange(q, groups[q], attackers)


## 0 = automatisch: bei großen Gruppen darf einer mehr
static func allowed(attackers: int, group_size: int) -> int:
	return attackers if attackers > 0 else (3 if group_size >= 7 else 2)


func _arrange(q: Fighter, group: Array, attackers: int) -> void:
	attackers = allowed(attackers, group.size())
	var front: float = _front.get(q.id, q.yaw)
	front += clampf(angle_difference(front, q.yaw), -FRONT_TURN * INTERVAL, FRONT_TURN * INTERVAL)
	_front[q.id] = front

	# Reihenfolge von links nach rechts behalten, damit niemand kreuzt
	group.sort_custom(func(a: Fighter, b: Fighter) -> bool:
		return Targeting.side(q, a, front) < Targeting.side(q, b, front))
	var active := 0
	for i in group.size():
		var brain: AiBrain = group[i].brain
		brain.slot_yaw = front + lerpf(-ARC, ARC, (i + 0.5) / group.size())
		brain.slot_radius = RING + (RING_GAP * (i % 2) if group.size() > 5 else 0.0)
		brain.directed = true
		brain.behind = absf(Targeting.side(q, group[i], q.yaw)) > BEHIND
		if brain.done:
			brain.done = false
			brain.attacker = false
		if brain.attacker:
			active += 1
	while active > attackers:
		for foe: Fighter in group:
			if foe.brain.attacker and foe.brain.state == AiBrain.State.GUARD:
				foe.brain.attacker = false
				break
		active -= 1
	while active < attackers:
		var best: Fighter = null
		var best_score := INF
		for foe: Fighter in group:
			if foe.brain.attacker:
				continue
			var score: float = foe.pos.distance_to(q.pos) + foe.brain.rest + (4.0 if foe.brain.behind else 0.0)
			if score < best_score:
				best = foe
				best_score = score
		if best == null:
			break
		best.brain.attacker = true
		active += 1
