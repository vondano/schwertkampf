class_name LabMate
extends Node3D
## Ein Mitspieler im Labor, so wie man ihn von außen sieht: Figur, Fluggerät oder Katapult.

enum Doing {WALK, FLY, RIDE, SIEGE}     ## RIDE = sitzt bei einem anderen im Helikopter

var lab: Lab
var goal := Vector3.ZERO
var turned := Quaternion.IDENTITY
var vel := Vector3.ZERO
var _doing := Doing.WALK
var _figure := LabPlayer.new()
var _crafts := {}               ## Nummer -> Modell, entsteht erst bei Bedarf
var _siege: LabCatapult
var _speed := 0.0
var _pitch := 0.0
var _walk := 0.0
var _sub := 0
var _fresh := true


func setup(where: Lab, slot: int) -> void:
	lab = where
	add_child(_figure)
	_figure.setup(lab)
	tint(lab, _figure, slot)


## Jeder hat seine Farbe, die gleiche wie im Kampf.
static func tint(where: Lab, figure: LabPlayer, slot: int) -> void:
	var colors: Array[Color] = where.link.PLAYER_COLORS
	figure._body.multimesh.set_instance_color(0, colors[posmod(slot, colors.size())].srgb_to_linear())


func apply(s: PackedFloat32Array) -> void:
	_doing = clampi(int(s[0]), 0, Doing.size() - 1) as Doing
	_sub = clampi(int(s[1]), 0, lab.crafts.size() - 1)
	goal = Vector3(s[2], s[3], s[4])
	var q := Quaternion(s[5], s[6], s[7], s[8])
	turned = q.normalized() if q.length() > 0.5 else Quaternion.IDENTITY
	vel = Vector3(s[9], s[10], s[11]).limit_length(400.0)
	_speed = s[13]
	_pitch = s[14]
	if int(s[12]) != _figure.gun:
		_figure.pick(int(s[12]))
	if _fresh or position.distance_to(goal) > 20.0:
		_fresh = false
		position = goal
		quaternion = turned
	visible = _doing != Doing.RIDE
	_figure.visible = _doing == Doing.WALK
	if _doing == Doing.FLY and not _crafts.has(_sub):
		var craft := LabCraft.new()
		craft.kind = lab.crafts[_sub].kind
		add_child(craft)
		craft.setup(lab)
		craft.position = Vector3.ZERO
		craft.basis = Basis.IDENTITY
		_crafts[_sub] = craft
	for k: int in _crafts:
		_crafts[k].visible = _doing == Doing.FLY and k == _sub
	if _doing == Doing.SIEGE and _siege and _siege.kind != _sub:
		_siege.queue_free()
		_siege = null
	if _doing == Doing.SIEGE and _siege == null:
		_siege = LabCatapult.new()
		_siege.kind = clampi(_sub, 0, LabCatapult.KINDS.size() - 1)
		add_child(_siege)
		_siege.setup(lab)
		_siege.build_model(LabCatapult.WOOD)
	if _siege:
		_siege.visible = _doing == Doing.SIEGE
		_siege.show_arm(clampf(_speed, 0.0, 1.0))


func threw() -> void:
	if _siege:
		_siege.show_arm(1.0)


func tick(dt: float) -> void:
	goal += vel * dt
	position = position.lerp(goal, 1.0 - exp(-12.0 * dt))
	quaternion = quaternion.slerp(turned, 1.0 - exp(-12.0 * dt))
	if _doing == Doing.WALK:
		_walk += _speed * dt / 3.2
		_figure._look.set_shader_parameter("now", lab.now)
		_figure._look.set_shader_parameter("walk", _walk)
		_figure._look.set_shader_parameter("moving", clampf(_speed / 4.0, 0.0, 1.0))
		_figure._held.position = Vector3(0.27, 1.22, -0.3)
		_figure._held.rotation = Vector3(_pitch, 0, 0)
	elif _doing == Doing.FLY and _crafts.has(_sub):
		_crafts[_sub].whirl(dt)
