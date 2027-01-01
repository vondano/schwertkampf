class_name AimOverlay
extends Control
## Dezente Zielmarken: Punkt für die Maus, Pfeil über dem anvisierten Gegner.

const POINT := Color(1.0, 0.96, 0.8, 0.85)
const EDGE := Color(0.05, 0.05, 0.08, 0.55)
const TARGET := Color(1.0, 0.8, 0.3, 0.8)

var fighter: Fighter
var camera: Camera3D
var pointing := Vector2.ZERO    ## wohin die Maus zeigt
var looking := false            ## Freiansicht aktiv
var candidate: Fighter = null   ## wer beim Loslassen anvisiert würde


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if fighter == null or not fighter.alive or camera == null:
		return
	if looking:
		_dot(size * 0.5, 3.0, POINT)
		return
	var goal := _screen(fighter.tip_at(pointing))
	if goal != Vector2.INF:
		_dot(goal, 4.5, POINT)
	if fighter.target and fighter.target.alive:
		_arrow(fighter.target, 6.0)


func _screen(at: Vector3) -> Vector2:
	return Vector2.INF if camera.is_position_behind(at) else camera.unproject_position(at)


func _dot(at: Vector2, radius: float, tint: Color) -> void:
	draw_circle(at, radius + 1.5, EDGE, true, -1.0, true)
	draw_circle(at, radius, tint, true, -1.0, true)


func _arrow(who: Fighter, wide: float) -> void:
	var at := _screen(who.p[Fighter.HEAD] + Vector3.UP * 0.32)
	# Dicht an der Kamera liegt der Punkt sonst Kilometer neben dem Bild.
	if Rect2(Vector2.ZERO, size).grow(50.0).has_point(at):
		draw_colored_polygon(PackedVector2Array([
			at + Vector2(-wide - 2, -wide - 1), at + Vector2(wide + 2, -wide - 1), at + Vector2(0, 3)]), EDGE)
		draw_colored_polygon(PackedVector2Array([
			at + Vector2(-wide, -wide), at + Vector2(wide, -wide), at]), TARGET)
