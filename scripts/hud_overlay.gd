extends Control
## Tekent over het hele scherm:
## - een donkere rand als je moe bent (en knipperende ogen als je in slaap valt),
## - in 3D een pijl bovenin die naar je doel wijst, met de afstand in meters.

var spel: Spel
var wereld_3d: Node3D
var in_3d := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if spel == null:
		return
	var scherm := get_viewport_rect().size
	var W := scherm.x
	var H := scherm.y
	# Moe: een donkere rand die steeds dichter wordt
	var t := maxf(0, (40 - spel.energie) / 40.0)
	if t > 0:
		var r0 := minf(W, H) * (0.45 - 0.3 * t)
		var r1 := maxf(W, H) * 0.62
		var stappen := 10
		for i in stappen:
			var f0 := float(i) / stappen
			var a := lerpf(0.0, 0.6 + 0.4 * t, f0) if f0 > 0.6 else lerpf(0.0, 0.5 * t + 0.2, f0 / 0.6)
			var r := lerpf(r0, r1, f0)
			draw_arc(scherm / 2, r + (r1 - r0) / stappen / 2, 0, TAU, 64, Color(0.02, 0, 0.06, a), (r1 - r0) / stappen + 1)
		draw_arc(scherm / 2, r1 + maxf(W, H) * 0.4, 0, TAU, 64, Color(0.02, 0, 0.06, 0.6 + 0.4 * t), maxf(W, H) * 0.8)
	# Knipperen: oogleden van boven en onder
	if spel.knipper > 0:
		var k: float = (40 - spel.knipper) / 20.0 if spel.knipper > 20 else spel.knipper / 20.0
		var kl := Color(0, 0, 0, minf(1, k * 1.3))
		draw_rect(Rect2(0, 0, W, H * k * 0.5 + 1), kl)
		draw_rect(Rect2(0, H - H * k * 0.5 - 1, W, H * k * 0.5 + 1), kl)
	# 3D: pijl naar het doel
	if not in_3d or spel.kamer != "" or wereld_3d == null:
		return
	var doel = spel.m_doel if spel.missie != null and spel.m_doel != null else (spel.rit.doel if spel.rit != null else (spel.doel if spel.missie == null and spel.heeft_doel else null))
	if doel == null:
		return
	var kleur := Color("#c77dff") if spel.missie != null and spel.m_doel != null else (Color("#7dff8a") if spel.rit != null else (Color("#ffd23f") if spel.fase == 0 else Color("#3ff2ff")))
	# Pijl omhoog = recht vooruit (de kijkrichting van de camera)
	var a: float = (doel - spel.pos).angle() - wereld_3d.cam_hoek
	draw_set_transform(Vector2(W / 2, 128), a)
	var pijl := PackedVector2Array([Vector2(0, -24), Vector2(-16, 12), Vector2(0, 4), Vector2(16, 12)])
	draw_colored_polygon(pijl, kleur)
	draw_polyline(pijl + PackedVector2Array([pijl[0]]), Color.BLACK, 3)
	draw_set_transform(Vector2.ZERO, 0)
	var m := roundi(spel.pos.distance_to(doel) / Stad.T * 10)
	var f := ThemeDB.fallback_font
	draw_string_outline(f, Vector2(W / 2 - 100, 170), "%d m" % m, HORIZONTAL_ALIGNMENT_CENTER, 200, 15, 4, Color.BLACK)
	draw_string(f, Vector2(W / 2 - 100, 170), "%d m" % m, HORIZONTAL_ALIGNMENT_CENTER, 200, 15, Color.WHITE)
