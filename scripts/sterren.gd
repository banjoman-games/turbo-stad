extends Control
## Laat zien hoeveel sterren je hebt (hoe hard de politie je zoekt).
## Gaan de sterren knipperen? Dan ben je uit het zicht en raak je ze bijna kwijt.

var spel: Spel
var _knipper := 0.0


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if spel == null or spel.gezocht == 0:
		return
	# Knipperen als de politie je niet meer ziet (sneller naarmate je bijna een ster kwijt bent)
	var aan := true
	if spel.kalm > 45:
		_knipper += 1.0 / (6 + spel.kalm / 600.0 * 40)
		aan = int(_knipper) % 2 == 0
	else:
		_knipper = 0
	var breedte := 32.0
	draw_style_box(_achtergrond(), Rect2(Vector2.ZERO, Vector2(breedte * 5 + 16, size.y)))
	for i in 5:
		var midden := Vector2(8 + breedte * i + breedte / 2, size.y / 2)
		var vol := i < spel.gezocht and aan
		var kleur := Color("#ffd23f") if vol else Color(1, 1, 1, 0.25)
		draw_colored_polygon(_ster(midden, 13), kleur)


func _ster(midden: Vector2, straal: float) -> PackedVector2Array:
	var punten := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		var r := straal if i % 2 == 0 else straal * 0.45
		punten.append(midden + Vector2(cos(a), sin(a)) * r)
	return punten


func _achtergrond() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.7)
	sb.set_corner_radius_all(14)
	return sb
