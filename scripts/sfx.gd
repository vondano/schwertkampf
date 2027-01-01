class_name Sfx
extends Node3D
## Erzeugt einfache Geräusche im Code, es werden keine Audiodateien gebraucht.

const RATE := 22050
const MAX_STAINS := 90
static var _me: Sfx
var _sounds := {}
var _stains: Array[MeshInstance3D] = []
var _next_stain := 0


## Blutfleck auf dem Boden. Die ältesten werden wiederverwendet.
static func stain(at: Vector3, radius: float) -> void:
	if is_instance_valid(_me) and _me.is_inside_tree():
		_me._add_stain(at, radius)


func _add_stain(at: Vector3, radius: float) -> void:
	if _stains.size() < MAX_STAINS:
		var disc := CylinderMesh.new()
		disc.top_radius = 1.0
		disc.bottom_radius = 1.0
		disc.height = 0.002
		disc.radial_segments = 12
		disc.rings = 0
		var fresh := Parts.node(self, disc, Parts.blood())
		fresh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stains.append(fresh)
	var spot := _stains[_next_stain]
	spot.show()
	# Leicht verschiedene Höhen, damit überlappende Flecken nicht flimmern
	spot.position = Vector3(at.x, 0.004 + _next_stain * 0.0001, at.z)
	spot.scale = Vector3(radius, 1, radius * randf_range(0.6, 1.0))
	spot.rotation.y = randf() * TAU
	_next_stain = (_next_stain + 1) % MAX_STAINS


func clear_stains() -> void:
	for spot in _stains:
		spot.hide()


func _ready() -> void:
	_me = self
	_sounds["clang"] = _make(0.45, func(t: float) -> float:
		var ring := sin(TAU * 1870.0 * t) + 0.7 * sin(TAU * 2930.0 * t) + 0.5 * sin(TAU * 4310.0 * t)
		return ring * 0.28 * exp(-t * 11.0) + randf_range(-0.6, 0.6) * exp(-t * 130.0))
	_sounds["thud"] = _make(0.22, func(t: float) -> float:
		var boom := sin(TAU * (95.0 - 150.0 * t) * t) * 0.8 * exp(-t * 20.0)
		return boom + randf_range(-0.6, 0.6) * exp(-t * 45.0))
	_sounds["shot"] = _make(0.5, func(t: float) -> float:
		return randf_range(-1, 1) * exp(-t * 14.0) + sin(TAU * 110.0 * exp(-t * 7.0) * t) * exp(-t * 9.0))


func _make(length: float, wave: Callable) -> AudioStreamWAV:
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var value: float = wave.call(float(i) / RATE)
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


func play(sound: String, at: Vector3, volume: float) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = _sounds[sound]
	player.volume_db = linear_to_db(clampf(volume, 0.05, 1.0))
	player.pitch_scale = randf_range(0.88, 1.12)
	add_child(player)
	player.global_position = at
	player.finished.connect(player.queue_free)
	player.play()


func burst(at: Vector3, tint: Color, amount: int) -> void:
	var dots := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.025
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	dots.mesh = mesh
	dots.amount = amount
	dots.lifetime = 0.5
	dots.one_shot = true
	dots.explosiveness = 1.0
	dots.spread = 180.0
	dots.initial_velocity_min = 0.8
	dots.initial_velocity_max = 3.0
	add_child(dots)
	dots.global_position = at
	dots.emitting = true
	get_tree().create_timer(1.0).timeout.connect(dots.queue_free)
