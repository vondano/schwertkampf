class_name LabWaves
extends RefCounted
## Verteidigung: Immer größere Wellen rücken auf eine Fahne zu.
## Vor Mauern bleiben sie stehen und schlagen sich durch. Killstreaks verdient man sich hier.

const PAUSE := 6.0
const PRICE := {"rakete": 60, "ac130": 200}

var lab: Lab
var goal := Vector3(0, 0, 6)
var number := 0
var life := 100.0
var lost := false
var stock := {"rakete": 0, "ac130": 0}
var _wait := 0.0
var _paid := {"rakete": 0, "ac130": 0}
var _flag: Node3D
var _hack := 0.0


## Mit welcher Welle es losgeht
func first() -> int:
	return lab.link.menu.entry("verteidigung") if lab.link else int(lab.opt.wave)


func reset() -> void:
	number = first() - 1
	life = 100.0
	lost = false
	_wait = PAUSE
	stock = {"rakete": 0, "ac130": 0}
	_paid = {"rakete": 0, "ac130": 0}
	if _flag == null:
		_flag = Node3D.new()
		lab.add_child(_flag)
		lab.player.block(_flag, Vector3(0.12, 6.0, 0.12), Vector3(0, 3, 0), Color(0.3, 0.2, 0.1))
		lab.player.block(_flag, Vector3(2.2, 1.3, 0.05), Vector3(1.15, 5.2, 0), Color(0.1, 0.3, 0.75))
	_flag.position = goal
	_flag.visible = lab.opt.defend


func tick(dt: float) -> void:
	if not lab.opt.defend or lost:
		return
	if lab.koop and not lab.koop.host():
		_wait = maxf(_wait - dt, 0.0) if lab.alive == 0 else PAUSE
		return
	for what: String in PRICE:
		if lab.kills / int(PRICE[what]) > _paid[what]:
			_paid[what] += 1
			stock[what] += 1
			lab.tell("Cruise Missile bereit (M)" if what == "rakete" else "AC-130 bereit (N)")
	if lab.alive == 0:
		_wait -= dt
		if _wait <= 0.0:
			_wait = PAUSE
			number += 1
			_spawn()
			lab.tell("Welle %d" % number)
		return
	_hack -= dt
	var strike := _hack <= 0.0
	if strike:
		_hack = 0.6
	for g in lab.groups:
		if g.left == 0:
			continue
		var way := (goal - g.at) * Vector3(1, 0, 1)
		if way.length() < g.radius * 0.4 + 0.5:
			life -= g.left * 0.03 * dt
		elif g.stuck and strike:
			_break_wall(g, way.normalized())
	if life <= 0.0:
		life = 0.0
		lost = true
		lab.tell("Die Stellung ist gefallen. Geschafft: %d Wellen. %s für einen neuen Versuch" % [number - 1, "R" if lab.koop == null else "Der Host drückt R"], 12.0)


## Wer vor der Mauer steht, schlägt Steine heraus: je mehr Leute, desto schneller.
func _break_wall(g: Lab.Group, way: Vector3) -> void:
	var at := g.at + way * g.radius * 0.8 + Vector3(-way.z, 0, way.x) * randf_range(-0.35, 0.35) * g.radius + Vector3.UP * randf_range(0.3, 1.9)
	for b in lab.baus:
		var hits := b.query(at, 1.1)
		hits.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for hit: Array in hits.slice(0, 1 + g.left / 14):
			b.hit_way = way
			lab._shatter(b, hit[1], way * 1.5, randf() < 0.6)


## Leere Gruppen vom letzten Mal wegräumen
func sweep() -> void:
	for g in lab.groups.duplicate():
		if g.left == 0:
			g.node.queue_free()
			lab.groups.erase(g)


func _spawn() -> void:
	sweep()
	var first := lab.groups.size()
	var size := int(lab.opt["size"])
	var total := mini(60 + number * 40, 3000)
	var count := ceili(float(total) / size)
	for i in count:
		var angle := randf_range(-0.55, 0.55)
		var row := i / 5
		var at := goal + Vector3(sin(angle), 0, -cos(angle)) * (150.0 + row * 14.0)
		at.x = (i % 5 - 2) * 13.0 + randf_range(-2, 2) + sin(angle) * 20.0
		var some := mini(size, total)
		total -= some
		var g := lab._group(at, lab.block_of(some))
		g.speed = minf(2.6 + number * 0.12, 5.0) * randf_range(0.9, 1.1)
		lab.alive += some
	lab._show_shadows()
	if lab.koop:
		lab.koop.announce_groups(lab.groups.slice(first))


## Stand für die Mitspieler
func status() -> Array:
	return [number, life, lost, stock.rakete, stock.ac130, _wait]


func load_status(s: Array) -> void:
	number = s[0]
	life = s[1]
	lost = s[2]
	stock.rakete = s[3]
	stock.ac130 = s[4]
	_wait = s[5]


## Darf dieser Killstreak benutzt werden? Außerhalb der Verteidigung immer.
func spend(what: String) -> bool:
	if not lab.opt.defend:
		return true
	if stock[what] > 0:
		stock[what] -= 1
		if lab.koop and not lab.koop.host():
			lab.koop.note(["U", what])
		return true
	lab.say("Noch %d Gegner bis dahin" % (int(PRICE[what]) - lab.kills % int(PRICE[what])))
	return false


func info() -> String:
	var next := "nächste Welle in %d s" % ceili(_wait) if lab.alive == 0 and not lost else "Welle %d" % number
	return "VERTEIDIGUNG   %s   Stellung: %d %%   Cruise Missile: %d   AC-130: %d" % [next, ceili(life), stock.rakete, stock.ac130]
