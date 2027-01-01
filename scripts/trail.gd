class_name Trail
extends MeshInstance3D
## Schweif der Klinge bei schnellen Bewegungen.
## Wischer: helle Fläche entlang der Bahn. Schatten: dunkle Nachbilder der Klinge.

const SLOW := 5.0               ## darunter unsichtbar (m/s an der Spitze)
const FAST := 17.0              ## ab hier volle Stärke
const GHOSTS := 4
static var _paint: StandardMaterial3D

var _samples: Array[Array] = [] ## [Alter, Griff, Spitze, Stärke], neueste zuerst
var _corners: Array[Array] = []
var _im := ImmediateMesh.new()


func _init() -> void:
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_paint.vertex_color_use_as_albedo = true
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paint.disable_fog = true


func clear() -> void:
	_samples.clear()
	_im.clear_surfaces()


## Jeden Physikschritt
func add(grip: Vector3, tip: Vector3, speed: float, dt: float) -> void:
	for s in _samples:
		s[0] += dt
	var keep: float = Settings.value("schweif_dauer")
	while not _samples.is_empty() and _samples[-1][0] > keep:
		_samples.pop_back()
	_samples.push_front([0.0, grip, tip, smoothstep(SLOW, FAST, speed)])


## Einmal pro Bild
func rebuild(blunt: bool) -> void:
	_im.clear_surfaces()
	# 1 = Wischer, 2 = Schatten, 3 = beides
	var choice: int = Settings.value("schweif_art")
	var kind := choice - 1 if choice > 0 else (2 if blunt else 1)
	var peak := 0.0
	for s in _samples:
		peak = maxf(peak, s[3])
	if kind == 0 or _samples.size() < 3 or peak < 0.03:
		return
	var strength: float = Settings.value("schweif_staerke")
	var keep: float = Settings.value("schweif_dauer")
	_corners.clear()
	if kind & 1:
		_swipe(strength, keep)
	if kind & 2:
		_ghosts(strength, keep)
	if _corners.is_empty():
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _paint)
	for v in _corners:
		_im.surface_set_color(v[1])
		_im.surface_add_vertex(v[0])
	_im.surface_end()


func _swipe(strength: float, keep: float) -> void:
	for i in _samples.size() - 1:
		var a := _samples[i]
		var b := _samples[i + 1]
		var ca := Color(0.96, 0.97, 1.0, minf(0.85 * strength * a[3] * (1.0 - a[0] / keep), 0.95))
		var cb := Color(0.96, 0.97, 1.0, minf(0.85 * strength * b[3] * maxf(1.0 - b[0] / keep, 0.0), 0.95))
		# innen durchsichtig, zur Spitze hin deckend
		var clear_a := Color(ca, 0.0)
		var clear_b := Color(cb, 0.0)
		var ia: Vector3 = a[1].lerp(a[2], 0.45)
		var ib: Vector3 = b[1].lerp(b[2], 0.45)
		_quad(ia, a[2], b[2], ib, clear_a, ca, cb, clear_b)


func _ghosts(strength: float, keep: float) -> void:
	for g in GHOSTS:
		var i := roundi((g + 1.0) / (GHOSTS + 1.0) * (_samples.size() - 1))
		var s := _samples[i]
		var ahead := _samples[maxi(i - 1, 0)]
		var width: Vector3 = ahead[2] - s[2]
		if width.length() < 0.001:
			continue
		width = width.normalized() * 0.03
		var tint := Color(0.1, 0.11, 0.15, minf(0.45 * strength * s[3] * (1.0 - s[0] / keep), 0.95))
		_quad(s[1] - width, s[2] - width, s[2] + width, s[1] + width, tint, tint, tint, tint)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	_corners.append_array([[a, ca], [b, cb], [c, cc], [a, ca], [c, cc], [d, cd]])
