class_name LabSight
extends Control
## Zielhilfen in der Bildmitte

var kind := "punkt"
var bright := false
var spot := Vector2.INF         ## zusätzliche Markierung, z. B. Einschlagpunkt


func show_kind(what: String) -> void:
	if what != kind or spot != Vector2.INF:
		kind = what
		queue_redraw()


func _draw() -> void:
	var mid := size * 0.5
	var color := Color(1, 1, 1, 0.9) if bright else Color(1, 0.95, 0.8, 0.95)
	var dark := Color(0, 0, 0, 0.5)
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
