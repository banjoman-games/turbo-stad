class_name Teken
## Tekenhulpjes die door meerdere 2D-scripts gebruikt worden (stad en binnenruimtes).
## Het zijn "static" functies: je roept ze aan met Teken.vliegtuig(...), zonder
## dat er een Teken-object hoeft te bestaan. Je geeft het CanvasItem mee waarop
## getekend moet worden.

const RAND := Color("#1d0f05")
const HUID := Color("#f1c27d")


static func ellips(midden: Vector2, straal: Vector2, stappen := 20) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in stappen:
		var a := TAU * i / stappen
		p.append(midden + Vector2(cos(a) * straal.x, sin(a) * straal.y))
	return p


static func boog(midden: Vector2, r: float, a0: float, a1: float, stappen := 16) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in stappen + 1:
		var a := a0 + (a1 - a0) * i / stappen
		p.append(midden + Vector2(cos(a), sin(a)) * r)
	return p


static func gesloten(p: PackedVector2Array) -> PackedVector2Array:
	return p + PackedVector2Array([p[0]])


static func vorm(ci: CanvasItem, p: PackedVector2Array, kleur: Color, rand := Color.TRANSPARENT, dikte := 2.0) -> void:
	ci.draw_colored_polygon(p, kleur)
	if rand.a > 0:
		ci.draw_polyline(gesloten(p), rand, dikte)


static func tekst(ci: CanvasItem, midden: Vector2, t: String, grootte := 16, kleur := Color.WHITE, rand := 0, rand_kleur := Color.BLACK) -> void:
	var f := ThemeDB.fallback_font
	var p := midden + Vector2(-300, grootte * 0.35)
	if rand > 0:
		ci.draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_CENTER, 600, grootte, rand, rand_kleur)
	ci.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_CENTER, 600, grootte, kleur)


static func ster(ci: CanvasItem, midden: Vector2, straal: float, kleur: Color) -> void:
	var p := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		p.append(midden + Vector2(cos(a), sin(a)) * (straal if i % 2 == 0 else straal * 0.45))
	ci.draw_colored_polygon(p, kleur)


## Een poppetje van bovenaf, met kleding uit een outfit-Dictionary.
static func poppetje(ci: CanvasItem, p: Vector2, hoek: float, loop: float, o: Dictionary, helm := false, vest := false, groot := false, hoog := 0.0) -> void:
	var k := (1.2 if groot else 0.85) * (1 + 0.35 * hoog)  # buiten iets kleiner; op een hek groter (dichterbij)
	var zwaai := sin(loop * 0.25) * 4
	if hoog > 0:  # schaduw op de grond, een eind opzij
		ci.draw_set_transform(p + Vector2(10, 8) * hoog, 0, Vector2(k, k))
		ci.draw_circle(Vector2.ZERO, 9, Color(0, 0, 0, 0.3))
	ci.draw_set_transform(p, hoek, Vector2(k, k))
	if hoog == 0:
		ci.draw_circle(Vector2(2, 3), 10, Color(0, 0, 0, 0.3))
	ci.draw_rect(Rect2(-4 + zwaai, -7, 7, 4), Color(o.pants))
	ci.draw_rect(Rect2(-4 - zwaai, 3, 7, 4), Color(o.pants))
	vorm(ci, ellips(Vector2.ZERO, Vector2(6, 10)), Color(o.shirt), RAND, 2)
	ci.draw_circle(Vector2(1, 0), 5.5, HUID)
	ci.draw_colored_polygon(boog(Vector2(-1, 0), 5, PI / 2, PI * 1.5, 10), Color(o.hair))
	match o.hat:
		"pet":
			ci.draw_colored_polygon(boog(Vector2.ZERO, 5.5, PI * 0.5, PI * 1.5, 10), Color(o.shirt))
			ci.draw_rect(Rect2(-1, -3, 7, 6), Color(o.shirt))
		"muts":
			ci.draw_circle(Vector2.ZERO, 6, Color("#ffd23f"))
			ci.draw_circle(Vector2(-2, 0), 2.5, Color.WHITE)
		"hoed":
			ci.draw_circle(Vector2.ZERO, 8, RAND)
			ci.draw_circle(Vector2.ZERO, 5, Color("#3a2a1a"))
	if vest:
		ci.draw_rect(Rect2(-4, -6, 7, 12), Color("#ff8a1f"))
	if helm:
		ci.draw_circle(Vector2.ZERO, 6.2, Color("#2f80ed"))
		ci.draw_rect(Rect2(-1, -1, 6, 2), Color(1, 1, 1, 0.5))
	ci.draw_set_transform(Vector2.ZERO, 0)


## Hoe groot iets hoog in de lucht eruitziet: boven 1 groeit het nog maar een beetje.
static func zicht(h: float) -> float:
	return h if h <= 1.0 else 1.0 + (h - 1.0) * 0.15


static func vliegtuig(ci: CanvasItem, p: Vector2, hoek: float, kleur: Color, hoogte: float, politie := false, schaal := 1.6) -> void:
	hoogte = zicht(hoogte)
	if kleur == Stad.JET_KLEUR:
		straaljager(ci, p, hoek, hoogte)
		return
	if kleur == Stad.JUMBO_KLEUR:
		passagiersvliegtuig(ci, p, hoek, hoogte)
		return
	var k := (1 + 0.4 * hoogte) * schaal
	var sh := hoogte * 45 * schaal
	var schaduw := Color(0, 0, 0, 0.25)
	ci.draw_set_transform(p + Vector2(sh, sh * 0.8), hoek, Vector2(k, k))
	ci.draw_colored_polygon(ellips(Vector2.ZERO, Vector2(22, 5)), schaduw)
	ci.draw_rect(Rect2(-4, -26, 10, 52), schaduw)
	ci.draw_rect(Rect2(-20, -9, 6, 18), schaduw)
	ci.draw_set_transform(p, hoek, Vector2(k, k))
	if hoogte < 0.05 and schaal > 1.0:  # landingsgestel: wielen naast de romp (alleen op de grond)
		for w in [Rect2(16, -5.5, 4, 2), Rect2(16, 3.5, 4, 2), Rect2(-1, -9, 5, 3), Rect2(-1, 6, 5, 3)]:
			ci.draw_rect(w, Color("#1d1d26"))
	var romp := Color("#f4f6fb") if politie else kleur
	vorm(ci, PackedVector2Array([Vector2(-6, -28), Vector2(6, -28), Vector2(10, 0), Vector2(6, 28), Vector2(-6, 28), Vector2(-2, 0)]), romp, RAND)
	vorm(ci, PackedVector2Array([Vector2(-22, -10), Vector2(-14, -10), Vector2(-12, 0), Vector2(-14, 10), Vector2(-22, 10)]), romp, RAND)
	vorm(ci, ellips(Vector2(2, 0), Vector2(24, 6)), romp, RAND)
	ci.draw_rect(Rect2(-18, -2, 36, 4), Color("#1f3f8f") if politie else Color.WHITE)
	ci.draw_colored_polygon(ellips(Vector2(14, 0), Vector2(5, 3.5), 12), Color("#1b2a3a"))
	ci.draw_colored_polygon(ellips(Vector2(27, 0), Vector2(2, 12 if hoogte > 0 else 8), 12), Color(1, 1, 1, 0.4))
	if politie:
		var fl := int(Time.get_ticks_msec() / 250.0) % 2 == 1
		ci.draw_circle(Vector2(2, -27), 3, Color("#ff3030") if fl else Color("#3070ff"))
		ci.draw_circle(Vector2(2, 27), 3, Color("#3070ff") if fl else Color("#ff3030"))
	ci.draw_set_transform(Vector2.ZERO, 0)


## Het grote passagiersvliegtuig van Turbo Air: lange romp, schuine vleugels met vier motoren, rode staart.
static func passagiersvliegtuig(ci: CanvasItem, p: Vector2, hoek: float, hoogte: float) -> void:
	hoogte = zicht(hoogte)
	var k := (1 + 0.4 * hoogte) * 1.6
	var sh := hoogte * 70
	var romp := ellips(Vector2(0, 0), Vector2(60, 7.5), 24)
	var vleugels := PackedVector2Array([Vector2(12, -6), Vector2(-14, -54), Vector2(-24, -54), Vector2(-10, -6),
		Vector2(-10, 6), Vector2(-24, 54), Vector2(-14, 54), Vector2(12, 6)])
	var staart := PackedVector2Array([Vector2(-44, -4), Vector2(-58, -20), Vector2(-64, -20), Vector2(-56, 0), Vector2(-64, 20), Vector2(-58, 20), Vector2(-44, 4)])
	ci.draw_set_transform(p + Vector2(sh, sh * 0.8), hoek, Vector2(k, k))
	ci.draw_colored_polygon(vleugels, Color(0, 0, 0, 0.25))
	ci.draw_colored_polygon(romp, Color(0, 0, 0, 0.25))
	ci.draw_set_transform(p, hoek, Vector2(k, k))
	if hoogte < 0.05:
		for w in [Rect2(40, -2, 5, 4), Rect2(-8, -12, 8, 4), Rect2(-8, 8, 8, 4)]:
			ci.draw_rect(w, Color("#1d1d26"))
	var wit := Stad.JUMBO_KLEUR
	vorm(ci, vleugels, Color("#c9d2dc"), RAND)
	for z in [-22.0, -38.0, 22.0, 38.0]:  # motoren onder de vleugels
		var x := 4.0 - absf(z) * 0.45
		vorm(ci, ellips(Vector2(x, z), Vector2(8, 3.5), 12), Color("#9aa3ad"), RAND)
	vorm(ci, staart, Color("#c9d2dc"), RAND)
	vorm(ci, romp, wit, RAND)
	ci.draw_rect(Rect2(-50, -1.5, 96, 3), Color("#2f80ed"))   # blauwe streep over de romp
	vorm(ci, PackedVector2Array([Vector2(-46, -1.5), Vector2(-62, -2.5), Vector2(-62, 2.5), Vector2(-46, 1.5)]), Color("#e8412c"), RAND)  # rode staartvin
	ci.draw_colored_polygon(ellips(Vector2(52, 0), Vector2(5, 4), 12), Color("#1b2a3a"))  # cockpit
	ci.draw_circle(Vector2(-19, -54), 2, Color("#e8412c"))
	ci.draw_circle(Vector2(-19, 54), 2, Color("#27ae60"))
	ci.draw_set_transform(Vector2.ZERO, 0)


## Een straaljager: puntige neus, driehoekige (delta)vleugels en twee staartvinnen.
static func straaljager(ci: CanvasItem, p: Vector2, hoek: float, hoogte: float) -> void:
	hoogte = zicht(hoogte)
	var k := (1 + 0.4 * hoogte) * 1.5
	var sh := hoogte * 45
	var romp := PackedVector2Array([Vector2(34, 0), Vector2(20, -4), Vector2(-24, -5), Vector2(-28, 0), Vector2(-24, 5), Vector2(20, 4)])
	var vleugels := PackedVector2Array([Vector2(10, 0), Vector2(-16, -26), Vector2(-24, -26), Vector2(-20, 0), Vector2(-24, 26), Vector2(-16, 26)])
	ci.draw_set_transform(p + Vector2(sh, sh * 0.8), hoek, Vector2(k, k))
	ci.draw_colored_polygon(vleugels, Color(0, 0, 0, 0.25))
	ci.draw_colored_polygon(romp, Color(0, 0, 0, 0.25))
	ci.draw_set_transform(p, hoek, Vector2(k, k))
	var kleur := Stad.JET_KLEUR
	vorm(ci, vleugels, kleur.darkened(0.15), RAND)
	vorm(ci, PackedVector2Array([Vector2(-18, -4), Vector2(-28, -13), Vector2(-30, -13), Vector2(-26, -3)]), kleur.darkened(0.3), RAND)
	vorm(ci, PackedVector2Array([Vector2(-18, 4), Vector2(-28, 13), Vector2(-30, 13), Vector2(-26, 3)]), kleur.darkened(0.3), RAND)
	vorm(ci, romp, kleur, RAND)
	ci.draw_colored_polygon(ellips(Vector2(16, 0), Vector2(7, 2.6), 12), Color("#ffcf5a"))  # cockpit
	ci.draw_circle(Vector2(-24, -12), 2, Color("#e8412c"))
	ci.draw_circle(Vector2(-24, 12), 2, Color("#e8412c"))
	if hoogte > 0:
		ci.draw_colored_polygon(ellips(Vector2(-34, 0), Vector2(6, 2.5), 10), Color(1.0, 0.6, 0.2, 0.8))  # uitlaatvlam
	ci.draw_set_transform(Vector2.ZERO, 0)


static func heli(ci: CanvasItem, p: Vector2, hoek: float, kleur: Color, hoogte: float, politie := false) -> void:
	hoogte = zicht(hoogte)
	var k := (1 + 0.4 * hoogte) * 1.4
	var sh := hoogte * 45
	var rot := Time.get_ticks_msec() / (35.0 if hoogte > 0 else 160.0)
	ci.draw_set_transform(p + Vector2(sh, sh * 0.8), hoek, Vector2(k, k))
	ci.draw_colored_polygon(ellips(Vector2.ZERO, Vector2(14, 9)), Color(0, 0, 0, 0.25))
	ci.draw_rect(Rect2(-31, -2, 22, 4), Color(0, 0, 0, 0.25))
	ci.draw_set_transform(p, hoek, Vector2(k, k))
	# Ski's (landingsgestel) met pootjes
	for z in [-11.0, 11.0]:
		ci.draw_line(Vector2(-10, z), Vector2(14, z), RAND, 2.5)
		ci.draw_line(Vector2(14, z), Vector2(16, z * 0.85), RAND, 2)
		for x in [-5.0, 6.0]:
			ci.draw_line(Vector2(x, z), Vector2(x, z * 0.7), Color("#9aa1ab"), 1.5)
	var romp := Color("#f4f6fb") if politie else kleur
	ci.draw_rect(Rect2(-31, -2.5, 22, 5), romp)
	ci.draw_rect(Rect2(-31, -2.5, 22, 5), RAND, false, 2)
	vorm(ci, ellips(Vector2.ZERO, Vector2(15, 9.5)), romp, RAND)
	var ruit := PackedVector2Array()
	for i in 11:
		var a := -PI / 2 + PI * i / 10.0
		ruit.append(Vector2(7 + cos(a) * 7, sin(a) * 6.5))
	vorm(ci, ruit, Color("#9fd8ff"), RAND)
	if politie:
		ci.draw_rect(Rect2(-12, -2, 14, 4), Color("#1f3f8f"))
	ci.draw_set_transform(p + Vector2(-31, 0).rotated(hoek) * k, hoek + rot * 1.6, Vector2(k, k))
	ci.draw_rect(Rect2(-1, -7, 2, 14), RAND)
	ci.draw_set_transform(p, hoek + rot, Vector2(k, k))
	ci.draw_rect(Rect2(-27, -2, 54, 4), Color(RAND, 0.73))
	ci.draw_rect(Rect2(-2, -27, 4, 54), Color(RAND, 0.73))
	ci.draw_set_transform(p, hoek, Vector2(k, k))
	ci.draw_circle(Vector2.ZERO, 3.5, Color("#555555"))
	ci.draw_set_transform(Vector2.ZERO, 0)


static func boot(ci: CanvasItem, p: Vector2, hoek: float, politie: bool, inzittenden: Array = []) -> void:
	ci.draw_set_transform(p, hoek)
	if politie:
		ci.draw_colored_polygon(ellips(Vector2(4, 4), Vector2(30, 12)), Color(0, 0, 0, 0.25))
		vorm(ci, PackedVector2Array([Vector2(30, 0), Vector2(10, -12), Vector2(-26, -12), Vector2(-26, 12), Vector2(10, 12)]), Color("#f4f6fb"), RAND)
		ci.draw_rect(Rect2(-26, -3, 50, 6), Color("#1f3f8f"))
		ci.draw_rect(Rect2(-12, -7, 16, 14), Color("#1b2a3a"))
		var fl := int(Time.get_ticks_msec() / 500.0) % 2 == 1
		ci.draw_circle(Vector2(-4, 0), 3, Color("#ff3030") if fl else Color("#3070ff"))
	else:
		ci.draw_colored_polygon(ellips(Vector2(4, 4), Vector2(26, 10)), Color(0, 0, 0, 0.25))
		vorm(ci, PackedVector2Array([Vector2(26, 0), Vector2(8, -10), Vector2(-22, -10), Vector2(-22, 10), Vector2(8, 10)]), Color("#8a5a3a"), RAND)
		for i in inzittenden.size():
			ci.draw_circle(Vector2(-6 - 10 * i, 0), 6, inzittenden[i])
	ci.draw_set_transform(Vector2.ZERO, 0)


## Parachute boven het poppetje.
static func parachute(ci: CanvasItem, p: Vector2, hoogte: float) -> void:
	hoogte = zicht(hoogte)
	var k := 1 + hoogte * 0.8
	var ox := hoogte * 40
	ci.draw_colored_polygon(ellips(p + Vector2(ox, ox * 0.8), Vector2(26 * k, 18 * k)), Color(0, 0, 0, 0.2))
	for d in [-1, 1]:
		ci.draw_line(p, p + Vector2(d * 24 * k, -10 * k), RAND, 1.5)
	var kl := ["#e8412c", "#ffffff", "#ffd23f", "#ffffff", "#2f80ed", "#ffffff"]
	var m := p + Vector2(0, -14 * k)
	for j in 6:
		var punt := boog(m, 30 * k, PI + j * PI / 6, PI + (j + 1) * PI / 6, 4)
		punt.append(m)
		ci.draw_colored_polygon(punt, Color(kl[j]))
	ci.draw_polyline(boog(m, 30 * k, PI, TAU, 16), RAND, 2)


## Pijl aan de rand van het scherm die naar een doel buiten beeld wijst.
static func rand_pijl(ci: CanvasItem, scherm_midden: Vector2, scherm: Vector2, van: Vector2, naar: Vector2, kleur: Color) -> void:
	var d := naar - van
	if absf(d.x) <= scherm.x / 2 - 30 and absf(d.y) <= scherm.y / 2 - 30:
		return
	var a := d.angle()
	var r := minf(scherm.x, scherm.y) / 2 - 50
	ci.draw_set_transform(scherm_midden + Vector2(cos(a), sin(a)) * r, a)
	vorm(ci, PackedVector2Array([Vector2(24, 0), Vector2(-12, -17), Vector2(-4, 0), Vector2(-12, 17)]), kleur, Color.BLACK, 3)
	ci.draw_set_transform(Vector2.ZERO, 0)
