class_name LabSight
extends Control
## Zielhilfen in der Bildmitte

var kind := "punkt"
var bright := false
var zoom := 1.0                 ## Vergrößerung, im Zielfernrohr angezeigt
var spot := Vector2.INF         ## zusätzliche Markierung, z. B. Einschlagpunkt


func show_kind(what: String, power := 1.0) -> void:
	if what != kind or spot != Vector2.INF or power != zoom:
		kind = what
		zoom = power
		queue_redraw()


func _draw() -> void:
	var mid := size * 0.5
	var color := Color(1, 1, 1, 0.9) if bright else Color(1, 0.95, 0.8, 0.95)
	var dark := Color(0, 0, 0, 0.5)
	if kind in ["reddot", "acog", "fernrohr"]:
		_optic(mid)
		return
	for pass_ in 2:
		var c := dark if pass_ == 0 else color
		var w := 5.0 if pass_ == 0 else 2.5
		match kind:
			"punkt":
				draw_circle(mid, 4.0 if pass_ == 0 else 2.5, c)
			"kreuz":
				for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					draw_line(mid + d * 6, mid + d * 14, c, w)
			"schrot":
				draw_arc(mid, 26, 0, TAU, 40, c, w)
				draw_circle(mid, 1.5, c)
			"rohr":
				for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					draw_line(mid + d * 12, mid + d * 46, c, w)
				draw_rect(Rect2(mid - Vector2(90, 60), Vector2(180, 120)), c, false, w)
			"bombe":
				draw_arc(mid, 34, 0, TAU, 48, c, w)
				draw_line(mid - Vector2(0, 90), mid + Vector2(0, 90), c, w)
				draw_line(mid - Vector2(20, 0), mid + Vector2(20, 0), c, w)
			"nase":
				draw_arc(mid, 12, 0, PI, 20, c, w)
				draw_line(mid - Vector2(30, 0), mid - Vector2(12, 0), c, w)
				draw_line(mid + Vector2(30, 0), mid + Vector2(12, 0), c, w)
				draw_circle(mid, 2.0, c)


## Visiere: Blick durch die Optik, außen herum ist es dunkel.
func _optic(mid: Vector2) -> void:
	var red := Color(1.0, 0.12, 0.06)
	if kind == "reddot":
		draw_circle(mid, 9.0, Color(red, 0.18))
		draw_circle(mid, 5.5, Color(red, 0.35))
		draw_circle(mid, 3.0, red)
		return
	var r := size.y * (0.4 if kind == "acog" else 0.46)
	var thick := size.length()
	draw_arc(mid, r + thick * 0.5, 0, TAU, 128, Color(0.01, 0.01, 0.012), thick)
	# Weicher Rand
	for i in 8:
		draw_arc(mid, r - i * 3.0, 0, TAU, 96, Color(0, 0, 0, 0.5 - i * 0.06), 3.5)
	if kind == "acog":
		# Leuchtender Winkel, darunter Marken für größere Entfernungen
		draw_polyline([mid + Vector2(-13, 20), mid, mid + Vector2(13, 20)], red, 4.0, true)
		draw_line(mid + Vector2(0, 26), mid + Vector2(0, r * 0.72), Color(0, 0, 0, 0.85), 1.5)
		for i in 4:
			var half := 20.0 - i * 4.0
			var y := 48.0 + i * 26.0
			draw_line(mid + Vector2(-half, y), mid + Vector2(half, y), Color(0, 0, 0, 0.85), 1.5)
		return
	var line := Color(0, 0, 0, 0.9) if not bright else Color(1, 1, 1, 0.9)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(mid + d * 5.0, mid + d * r, line, 1.3)
		draw_line(mid + d * r * 0.55, mid + d * r, line, 5.0)
		for i in range(1, 5):
			draw_circle(mid + d * r * 0.11 * i, 2.4, line)
	draw_circle(mid, 1.3, red)
	draw_string(ThemeDB.fallback_font, mid + Vector2(r * 0.5, r * 0.62), "%.1fx" % zoom, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, line)
