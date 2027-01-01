class_name LabGuns
extends RefCounted
## Alle Waffen am Boden und alles, was fliegt, bevor es einschlägt.

## kind: ray = trifft sofort, shot = fliegendes Geschoss, flame = Flamme
## rate Schüsse pro Sekunde, force Wucht, rip Chance zu zerreißen, pierce wie viele es durchschlägt,
## chip Chance, einen Stein herauszubrechen, form = Bauteile [Größe, Ort, Farbe]
const IRON := Color(0.16, 0.17, 0.19)
const WOOD := Color(0.36, 0.22, 0.12)
const GUNS := [
	{"name": "Pistole", "kind": "ray", "rate": 6.0, "force": 4.0, "rip": 0.08, "chip": 0.08, "spread": 0.006, "sound": ["shot", 0.5, 1.5],
		"form": [[Vector3(0.04, 0.05, 0.22), Vector3(0, 0.03, -0.08), IRON], [Vector3(0.035, 0.12, 0.05), Vector3(0, -0.05, 0), IRON]]},
	{"name": "Sturmgewehr", "kind": "ray", "rate": 11.0, "auto": true, "force": 5.0, "rip": 0.15, "chip": 0.15, "spread": 0.012, "sound": ["shot", 0.6, 1.15],
		"form": [[Vector3(0.05, 0.08, 0.6), Vector3(0, 0.02, -0.2), IRON], [Vector3(0.025, 0.025, 0.3), Vector3(0, 0.03, -0.62), IRON], [Vector3(0.04, 0.18, 0.07), Vector3(0, -0.1, -0.2), IRON], [Vector3(0.04, 0.1, 0.22), Vector3(0, -0.01, 0.2), WOOD]]},
	{"name": "Maschinengewehr", "kind": "ray", "rate": 16.0, "auto": true, "force": 7.0, "rip": 0.3, "chip": 0.3, "spread": 0.024, "pierce": 2, "sound": ["shot", 0.75, 0.9],
		"form": [[Vector3(0.08, 0.11, 0.65), Vector3(0, 0.02, -0.2), IRON], [Vector3(0.04, 0.04, 0.5), Vector3(0, 0.04, -0.75), IRON], [Vector3(0.16, 0.16, 0.14), Vector3(-0.1, -0.1, -0.2), Color(0.2, 0.24, 0.13)]]},
	{"name": "Schrotflinte", "kind": "ray", "rate": 1.4, "pellets": 11, "force": 14.0, "near": 11.0, "rip": 0.9, "chip": 0.45, "spread": 0.05, "sound": ["shot", 1.0, 0.65], "sight": "schrot",
		"form": [[Vector3(0.05, 0.05, 0.75), Vector3(0, 0.03, -0.35), IRON], [Vector3(0.06, 0.05, 0.22), Vector3(0, -0.02, -0.4), WOOD], [Vector3(0.05, 0.1, 0.3), Vector3(0, -0.02, 0.15), WOOD]]},
	{"name": "Scharfschützengewehr", "kind": "ray", "rate": 1.0, "force": 10.0, "rip": 0.5, "chip": 0.9, "spread": 0.0, "pierce": 5, "sound": ["shot", 1.0, 0.75],
		"form": [[Vector3(0.05, 0.08, 0.7), Vector3(0, 0.02, -0.2), Color(0.2, 0.24, 0.13)], [Vector3(0.025, 0.025, 0.6), Vector3(0, 0.03, -0.8), IRON], [Vector3(0.05, 0.05, 0.28), Vector3(0, 0.11, -0.15), IRON]]},
	{"name": "Muskete", "kind": "ray", "rate": 0.4, "force": 14.0, "rip": 0.7, "chip": 0.9, "spread": 0.02, "pierce": 2, "smoke": true, "sound": ["shot", 1.0, 0.5],
		"form": [[Vector3(0.035, 0.035, 1.15), Vector3(0, 0.04, -0.5), IRON], [Vector3(0.05, 0.05, 1.0), Vector3(0, 0, -0.35), WOOD], [Vector3(0.05, 0.12, 0.3), Vector3(0, -0.04, 0.2), WOOD]]},
	{"name": "Bogen", "kind": "shot", "sort": "pfeil", "rate": 1.7, "speed": 48.0, "drop": 9.8, "force": 6.0, "rip": 0.0, "pierce": 1, "sound": ["twang", 0.7, 1.0],
		"form": [[Vector3(0.03, 0.5, 0.03), Vector3(0, 0.27, -0.12), WOOD, 0.35], [Vector3(0.03, 0.5, 0.03), Vector3(0, -0.2, -0.12), WOOD, -0.35]]},
	{"name": "Armbrust", "kind": "shot", "sort": "pfeil", "rate": 0.8, "speed": 85.0, "drop": 6.0, "force": 10.0, "rip": 0.05, "pierce": 3, "sound": ["twang", 0.9, 0.7],
		"form": [[Vector3(0.05, 0.06, 0.6), Vector3(0, 0.02, -0.15), WOOD], [Vector3(0.6, 0.03, 0.04), Vector3(0, 0.05, -0.42), IRON]]},
	{"name": "Speer", "kind": "shot", "sort": "speer", "rate": 1.2, "speed": 27.0, "drop": 9.8, "force": 11.0, "rip": 0.1, "pierce": 4, "sound": ["fauch", 0.6, 1.4],
		"form": [[Vector3(0.03, 0.03, 1.8), Vector3(0, 0.1, -0.2), WOOD], [Vector3(0.05, 0.02, 0.22), Vector3(0, 0.1, -1.2), Color(0.7, 0.73, 0.78)]]},
	{"name": "Granatwerfer", "kind": "shot", "sort": "granate", "rate": 1.8, "speed": 38.0, "drop": 9.8, "radius": 5.0, "power": 0.9, "sound": ["thud", 1.0, 1.1],
		"form": [[Vector3(0.09, 0.09, 0.5), Vector3(0, 0.03, -0.25), Color(0.2, 0.24, 0.13)], [Vector3(0.2, 0.2, 0.14), Vector3(0, 0, -0.1), IRON], [Vector3(0.05, 0.1, 0.24), Vector3(0, -0.02, 0.18), IRON]]},
	{"name": "Raketenwerfer", "kind": "shot", "sort": "rakete", "rate": 0.9, "speed": 62.0, "drop": 0.0, "radius": 8.0, "power": 1.1, "sound": ["fauch", 1.0, 0.8],
		"form": [[Vector3(0.13, 0.13, 1.2), Vector3(0, 0.2, -0.2), Color(0.2, 0.24, 0.13)], [Vector3(0.18, 0.18, 0.12), Vector3(0, 0.2, 0.42), IRON]]},
	{"name": "Flammenwerfer", "kind": "flame", "rate": 20.0, "auto": true, "range": 15.0, "sound": ["fauch", 0.35, 0.7],
		"form": [[Vector3(0.06, 0.06, 0.8), Vector3(0, 0.02, -0.35), IRON], [Vector3(0.16, 0.34, 0.14), Vector3(-0.05, -0.05, 0.3), Color(0.5, 0.12, 0.05)]]},
	{"name": "Railgun", "kind": "ray", "rate": 0.8, "force": 18.0, "rip": 0.8, "chip": 1.0, "spread": 0.0, "pierce": 60, "bore": 9.0, "beam": true, "sound": ["zap", 1.0, 1.0],
		"form": [[Vector3(0.04, 0.1, 1.0), Vector3(-0.05, 0.03, -0.35), Color(0.75, 0.78, 0.82)], [Vector3(0.04, 0.1, 1.0), Vector3(0.05, 0.03, -0.35), Color(0.75, 0.78, 0.82)], [Vector3(0.03, 0.04, 0.9), Vector3(0, 0.03, -0.35), Color(0.2, 0.75, 1.0)]]}]
const STUCK := 40

class Shot extends RefCounted:
	var node: Node3D
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var spec := {}
	var pierce := 0
	var life := 9.0
	var stuck := false
	var bau: LabBau             ## worin der Pfeil steckt
	var block := -1
	var dry := false            ## Schuss eines Mitspielers, nur zum Ansehen

var _inside := false            ## gehört zu einem Schuss, der schon gemeldet ist
var lab: Lab
var shots: Array[Shot] = []


func clear() -> void:
	for s in shots:
		if s.node:
			s.node.queue_free()
	shots.clear()


## Ein Schuss aus einer Waffe am Boden
func fire(gun: Dictionary, from: Vector3, way: Vector3) -> void:
	_report(["A", GUNS.find(gun), from, way])
	_inside = true
	_fire(gun, from, way)
	_inside = false


func _report(what: Array) -> void:
	if lab.koop and not _inside:
		lab.koop.note(what)


func _fire(gun: Dictionary, from: Vector3, way: Vector3) -> void:
	var tone: Array = gun.sound
	lab.sound(tone[0], from, tone[1], tone[2])
	match gun.kind:
		"ray":
			for i: int in gun.get("pellets", 1):
				var spread: float = gun.spread
				bullet(from, (way + Vector3(randfn(0, spread), randfn(0, spread), randfn(0, spread))).normalized(), gun)
			lab._puff(1, from, way * 4.0, 0.06, 0.16, Color.WHITE, 0.0)
			if gun.has("smoke"):
				for i in 5:
					lab.puff(from + way * 0.3, way * randf_range(1, 5), randf_range(0.5, 1.0), 1.8, Color(0.75, 0.75, 0.75, 0.6), 0.3)
		"shot":
			launch(gun, from, way * gun.speed)
		"flame":
			_flame(gun, from, way)


## Kugel, die sofort trifft. Liefert, wie weit sie kam.
func bullet(from: Vector3, way: Vector3, gun: Dictionary) -> float:
	_report(["A", GUNS.find(gun), from, way])
	var at := from
	var gone := 0.0
	var left: int = gun.get("pierce", 1)
	var bore: float = gun.get("bore", 0.0)
	while left > 0 and gone < 900.0:
		var hit := lab.trace(at, way, 900.0 - gone)
		var step: float = hit.far
		gone += step
		at += way * step
		if hit.what == "":
			break
		if hit.what == "boden":
			lab.puff(at + Vector3.UP * 0.1, Vector3.UP * 1.5, 0.4, 0.6, Color(0.42, 0.36, 0.28, 0.6), 0.2)
			break
		if hit.what == "wand":
			_chip(hit.bau, at, way, gun)
			if bore <= 0.0:
				break
			bore -= 0.25
			at += way * 0.25
			gone += 0.25
			continue
		var push: Vector3 = way * gun.force * lab.opt.power
		var rip: float = gun.rip
		if gun.has("near") and gone > gun.near:
			# Schrot: aus der Nähe zerfetzt es, weiter weg schiebt es nur
			push *= clampf(gun.near / gone, 0.25, 1.0) * 0.6
			rip = 0.0
		lab.strike(hit, at, push, rip)
		left -= 1
		at += way * 0.05
	var trail := minf(gone, 400.0)
	if gun.has("beam"):
		for i in 24:
			lab._puff(1, from + way * trail * i / 24.0, Vector3.ZERO, 0.35, 0.3, Color.WHITE, 0.2)
		lab._puffs.add(way * trail / 0.12, Vector3(lab.now, 0.12, 0.12), Vector3(2, 0, 0), from, Color(0.4, 0.85, 1.0), lab.now + 0.12)
	elif trail > 4.0:
		var time := trail / 260.0
		lab._puffs.add(way * 260.0, Vector3(lab.now, time, 0.025), Vector3(2, 0, 0), from, Color(1.0, 0.85, 0.5), lab.now + time)
	return gone


func _chip(bau: LabBau, at: Vector3, way: Vector3, gun: Dictionary) -> void:
	lab.puff(at - way * 0.1, -way * 1.5, 0.45, 0.7, lab._dusty(Lab.GREY_DUST), 0.1)
	if randf() < gun.get("chip", 0.0) and not lab.foreign():
		var i := bau.solid(at)
		if i >= 0:
			bau.hit_way = lab._flat(way, way)
			lab._shatter(bau, i, way * gun.force * 0.7, randf() < 0.4)


## Leuchtspurgeschoss aus Fahrzeugen: schlägt nach seiner Flugzeit als kleine Explosion ein.
func tracer(from: Vector3, way: Vector3, speed: float, radius: float, power: float) -> void:
	var far: float = lab.trace(from, way, 2600.0).far
	var time := far / speed
	lab._puffs.add(way * speed, Vector3(lab.now, time + 0.02, 0.1), Vector3(2, 0, 0), from, Color(1.0, 0.7, 0.25), lab.now + time)
	_report(["S", from, way, speed])
	if far < 2590.0 and radius > 0.0 and not lab.foreign():
		lab._shots.append({"time": lab.now + time, "at": from + way * far, "radius": radius, "power": power})


func launch(spec: Dictionary, from: Vector3, vel: Vector3) -> Shot:
	_report(["L", spec.sort, float(spec.get("drop", 9.8)), from, vel])
	var s := Shot.new()
	s.dry = lab.foreign()
	s.spec = spec
	s.pos = from
	s.vel = vel
	s.pierce = spec.get("pierce", 1)
	if spec.sort in ["bombe", "moerser"]:
		s.life = 30.0
	s.node = _model(spec.sort)
	lab.add_child(s.node)
	_place(s)
	shots.append(s)
	return s


func _model(sort: String) -> Node3D:
	var root := Node3D.new()
	var p := lab.player
	match sort:
		"pfeil":
			p.block(root, Vector3(0.02, 0.02, 0.75), Vector3(0, 0, 0.35), WOOD)
			p.block(root, Vector3(0.09, 0.01, 0.14), Vector3(0, 0, 0.66), Color(0.85, 0.85, 0.8))
		"speer":
			p.block(root, Vector3(0.035, 0.035, 1.8), Vector3(0, 0, 0.9), WOOD)
			p.block(root, Vector3(0.06, 0.02, 0.24), Vector3(0, 0, 0), Color(0.7, 0.73, 0.78))
		"granate":
			p.block(root, Vector3(0.1, 0.1, 0.16), Vector3.ZERO, IRON)
		"moerser":
			p.tube(root, 0.28, 0.9, Vector3.ZERO, IRON, 0.08)
		"bombe":
			p.tube(root, 0.22, 1.5, Vector3.ZERO, Color(0.2, 0.24, 0.13), 0.05)
			p.block(root, Vector3(0.6, 0.03, 0.3), Vector3(0, 0, 0.7), IRON)
			p.block(root, Vector3(0.03, 0.6, 0.3), Vector3(0, 0, 0.7), IRON)
		_:
			p.tube(root, 0.08, 0.9, Vector3.ZERO, Color(0.3, 0.32, 0.3), 0.02, 0.9)
	return root


func _place(s: Shot) -> void:
	s.node.position = s.pos
	if s.vel.length() > 0.1:
		var way := s.vel.normalized()
		s.node.basis = Basis.looking_at(way, Vector3.RIGHT if absf(way.y) > 0.98 else Vector3.UP)


func tick(dt: float) -> void:
	var i := 0
	var stuck := 0
	for s in shots:
		stuck += 1 if s.stuck else 0
	while i < shots.size():
		var s := shots[i]
		s.life -= dt
		var gone := false
		if s.stuck:
			gone = s.life < 0.0 or stuck > STUCK or (s.bau and not s.bau.alive[s.block])
			stuck -= 1 if gone else 0
		else:
			gone = _move(s, dt) or s.life < 0.0
		if gone:
			s.node.queue_free()
			shots.remove_at(i)
		else:
			i += 1


## true, wenn das Geschoss weg ist
func _move(s: Shot, dt: float) -> bool:
	s.vel.y -= s.spec.get("drop", 9.8) * dt
	var length := s.vel.length() * dt
	var way := s.vel.normalized()
	var left := length
	while left > 0.0:
		var hit := lab.trace(s.pos, way, left)
		if hit.what == "":
			s.pos += way * left
			break
		s.pos += way * hit.far
		left -= hit.far
		if s.spec.has("radius"):
			if s.dry:
				return true     # die Explosion meldet der Schütze selbst
			lab.explode(s.pos, s.spec.radius, s.spec.power * lab.opt.power)
			return true
		if hit.what == "wand" or hit.what == "boden":
			s.stuck = true
			s.life = 20.0
			if hit.what == "wand":
				s.bau = hit.bau
				s.block = s.bau.solid(s.pos + way * 0.05)
				if s.block < 0:
					s.block = s.bau.solid(s.pos)
				if s.block < 0:
					return true
			_place(s)
			return false
		if not s.dry:
			lab.strike(hit, s.pos, way * s.spec.force * lab.opt.power, s.spec.rip)
		s.vel *= 0.85
		s.pierce -= 1
		if s.pierce <= 0:
			return true
		s.pos += way * 0.05
	_place(s)
	if s.spec.sort == "rakete":
		lab._puff(1, s.pos - way * 0.5, -way * 3.0, 0.12, 0.25, Color.WHITE, 0.0)
		lab.puff(s.pos - way * 0.8, -way, 0.5, 1.4, Color(0.6, 0.6, 0.6, 0.5), 0.1)
	return false


func _flame(gun: Dictionary, from: Vector3, way: Vector3) -> void:
	var far: float = minf(lab.trace(from, way, gun.range).far + 0.5, gun.range)
	for i in 2:
		var v := (way + Vector3(randfn(0, 0.05), randfn(0, 0.05), randfn(0, 0.05))) * far * 2.8
		lab._puff(1, from, v, randf_range(0.5, 0.8), randf_range(0.7, 1.4), Color.WHITE, 0.9)
	if lab.foreign():
		return
	# Reihum einen Punkt im Strahl prüfen
	var at := from + way * randf_range(1.5, far)
	for hit: Array in lab.near(at, 0.6 + from.distance_to(at) * 0.08).slice(0, 4):
		var stood := lab._take(hit[1], hit[2])
		lab._puff(1, stood + Vector3.UP, Vector3.UP * 1.5, 1.0, 1.1, Color.WHITE, 1.0)
		lab.puff(stood + Vector3.UP, Vector3.UP, 1.2, 2.2, Color(0.12, 0.11, 0.1, 0.7), 1.0)
		if randf() < 0.55:
			lab.to_dust(stood, way * 2.0)
		else:
			lab.to_body(stood, way * randf_range(1.0, 3.5) + Vector3.UP)
