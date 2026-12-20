extends Node2D
## Tekent alles wat beweegt in 2D: muntjes, het doel, het verkeer en jouw auto.
## Deze tekening wordt elk beeldje opnieuw gemaakt (queue_redraw in _process).

@export var spel: Spel
@export var camera: Camera2D

const KLEUR_RAAM := Color("#1b2a3a")
const KLEUR_RAND := Color("#111111")

var _zicht := Rect2()   ## wat er nu in beeld is; buiten beeld tekenen we niets
var _schaduw := Vector3(0.3, 0.4, 0)  ## schaduwrichting van de zon (zie Spel.schaduw)


func _process(_delta: float) -> void:
	camera.position = Vector2(spel.rc.x, spel.rc.y) if spel.rc != null else spel.pos
	queue_redraw()


func _stippelcirkel(p: Vector2, r: float, kleur: Color, tekst := "", grootte := 13) -> void:
	if not _zicht.has_point(p):
		return
	for k in 12:
		var a0 := TAU * k / 12.0
		draw_arc(p, r, a0, a0 + TAU / 24.0, 4, kleur, 4)
	if tekst != "":
		Teken.tekst(self, p, tekst, grootte, kleur)


func _ring(p: Vector2, r: float, kleur: Color, tekst := "", grootte := 22) -> void:
	if not _zicht.has_point(p):
		return
	draw_circle(p, r, Color(kleur, 0.27))
	draw_arc(p, r, 0, TAU, 40, kleur, 5)
	if tekst != "":
		Teken.tekst(self, p, tekst, grootte, Color.WHITE)


func _draw() -> void:
	# Alleen tekenen wat in beeld is (plus een randje)
	var schermgrootte := get_viewport_rect().size / camera.zoom
	var zicht := Rect2(camera.position - schermgrootte / 2, schermgrootte).grow(80)
	_zicht = zicht
	_schaduw = spel.schaduw()
	var tijd := Time.get_ticks_msec() / 1000.0
	var tt := tijd * 5.0
	var flits := int(tijd * 4) % 2 == 0

	# Muntjes
	for m in spel.munten:
		if zicht.has_point(m):
			var sx := absf(cos(tt + m.x))
			draw_colored_polygon(_ellips(m, Vector2(9 * sx + 2, 11)), Color("#e8a800"))
			draw_colored_polygon(_ellips(m, Vector2(7 * sx + 1, 8)), Color("#ffd23f"))

	# Het doel (depot of bezorgadres) met een kloppende ring
	if spel.heeft_doel and spel.missie == null:
		var puls := 30 + sin(tijd * 5) * 6
		var kleur := Color("#ff8a1f") if spel.fase == 0 else Color("#7dff8a")
		draw_circle(spel.doel, puls, Color(kleur, 0.35))
		draw_arc(spel.doel, puls, 0, TAU, 40, kleur, 4)

	# Rimpels in het water en de haai
	for r in spel.rimpels:
		draw_arc(r.pos, (40 - r.t) * 0.6 + 4, 0, TAU, 24, Color(1, 1, 1, r.t / 40.0), 2)
	if spel.haai != null:
		var h: Dictionary = spel.haai
		draw_set_transform(Vector2(h.x, h.y), h.a)
		draw_colored_polygon(_ellips(Vector2(-4, 0), Vector2(34, 12)), Color("#0d3a66aa"))
		Teken.vorm(self, PackedVector2Array([Vector2(14, 0), Vector2(-10, -9), Vector2(-6, 0), Vector2(-10, 9)]), Color("#4a5866"), Color("#1d2630"))
		draw_colored_polygon(PackedVector2Array([Vector2(14, 0), Vector2(-2, -4), Vector2(-2, 0)]), Color("#6b7a88"))
		draw_set_transform(Vector2.ZERO, 0)

	# Missiebord, missiedoel en taxibestemming
	var thuis := Spel.thuisland()
	if not spel.verkenmodus and thuis:
		_ring(Spel.MISSIEBORD, 22 + sin(tt) * 3, Color("#c77dff"), "M", 24)
	if spel.m_doel != null:
		var pr := 30 + sin(tt * 1.5) * 6
		if spel.missie != null and spel.missie.get("ring", false):
			var ring := _ellips(spel.m_doel, Vector2(pr + 14, pr + 4), 28)
			draw_polyline(Teken.gesloten(ring), Color("#c77dff"), 10)
			draw_polyline(Teken.gesloten(ring), Color.WHITE, 3)
		else:
			_ring(spel.m_doel, pr, Color("#c77dff"))
			Teken.ster(self, spel.m_doel, 10, Color.WHITE)
	if spel.rit != null:
		_ring(spel.rit.doel, 30 + sin(tt * 1.5) * 5, Color("#7dff8a"), "TAXI", 14)

	# Eigen garages, inbraakhuizen, bank, villa en het huis van Ronnie
	for g in spel.garages:
		if g.land != Stad.land or not zicht.has_point(g.pos) or (g.eigenaar == 1 and not spel.ronnie_huis):
			continue
		draw_rect(Rect2(g.pos - Vector2(26, 22), Vector2(52, 44)), Color("#4b5563"))
		for k in 5:
			draw_rect(Rect2(g.pos + Vector2(-22, -18 + k * 8), Vector2(44, 4)), Color("#9ca3af"))
		draw_rect(Rect2(g.pos - Vector2(26, 22), Vector2(52, 44)), Color("#7dff8a") if spel._eigen_garage_ok(g) else Color("#6b7280"), false, 3)
		Teken.tekst(self, g.pos + Vector2(0, -30), "GARAGE %d/3" % g.autos.size(), 11)
	var vandaag := spel.dag()
	for i in (Spel.INBRAAK_HUIZEN.size() if thuis else 0):
		var hp: Vector2 = Spel.INBRAAK_HUIZEN[i]
		var klaar: bool = spel.inbraak_dag[i] == vandaag
		_stippelcirkel(hp, 18, Color("#9ca3af") if klaar else Color("#e8412c"), "" if klaar else "inbraak", 11)
	if thuis and zicht.has_point(Spel.BANK):
		draw_arc(Spel.BANK, 20, 0, TAU, 32, Color("#14532d"), 4)
		Teken.tekst(self, Spel.BANK, "€", 16, Color("#14532d"))
	if Stad.land == Stad.VILLA_LAND:
		_stippelcirkel(Spel.VILLA, 20, Color("#ffd23f"))
	if Stad.land == Stad.RHUIS_LAND:
		_stippelcirkel(Spel.RHUIS, 20, Color("#ff8a1f"), "" if spel.ronnie_huis else "te koop", 11)
	if not thuis and spel.missie == null:
		_ring(Spel.LAND_BORD, 22 + sin(tt) * 3, Color("#c77dff"), "KLUS", 13)
	if thuis:
		_ring(Spel.RACE_START, 24 + sin(tt) * 3, Color("#ff8a1f"), "RACE", 13)

	# Racers op het circuit
	if spel.race != null:
		for o in spel.race.rs:
			teken_auto(Vector2(o.x, o.y), o.a, Color(o.c), "sport", false)
			Teken.tekst(self, Vector2(o.x, o.y - 20), o.n, 12, Color(o.c))

	# Olievlekken
	for o in spel.olievlekken:
		if zicht.has_point(o.pos):
			draw_colored_polygon(_ellips(o.pos, Vector2(26, 18)), Color(0.07, 0.07, 0.1, 0.85))
			draw_colored_polygon(_ellips(o.pos + Vector2(-6, -4), Vector2(8, 4)), Color(0.5, 0.4, 0.9, 0.35))

	# De andere personages die even niet gespeeld worden
	for i in 3:
		var c: Dictionary = spel.personages[i]
		if i == spel.personage or not spel.personage_vrij(i) or c.pos == null or not zicht.has_point(c.pos):
			continue
		Teken.poppetje(self, c.pos, c.hoek, 0, c.out if c.out != null else spel.outfit)

	# Bewakers op het militaire vliegveld
	for g in spel.bewakers:
		if zicht.has_point(g.pos):
			Teken.poppetje(self, g.pos, g.hoek, g.loop, Spel.BEWAKER_OUTFIT)

	# Voetgangers (onder de auto's, net als in het origineel)
	for p in spel.voetgangers:
		var pp := Vector2(p.x, p.y)
		if p.in_auto or not zicht.has_point(pp):
			continue
		if p.taxi:
			draw_rect(Rect2(pp + Vector2(5, -12 + sin(tt * 3) * 1.2), Vector2(3, 10)), Teken.HUID)
			Teken.tekst(self, pp + Vector2(0, -18), "Taxi!", 13, Color.WHITE, 3)
		if p.down > 0:
			_teken_omgevallen(pp, p.rot, p.kleur, tijd)
		else:
			_teken_voetganger(pp, p.a, p.kleur, p.loop)
			if p.boef:
				draw_set_transform(pp, p.a)
				draw_colored_polygon(Teken.boog(Vector2.ZERO, 4.5, PI * 0.5, PI * 1.5, 8), Color("#111111"))
				draw_set_transform(Vector2.ZERO, 0)
			if p.arrest > 0:
				Teken.tekst(self, pp + Vector2(0, -14), "Gepakt!", 12)

	# Verkeer
	for c in spel.autos:
		var p := Vector2(c.x, c.y)
		if zicht.has_point(p):
			teken_auto(p, c.a, c.kleur, c.type, false)
			if c.vlucht:
				Teken.tekst(self, p + Vector2(0, -20), "!", 18, Color("#ff3030"))

	# Politie (ook de agenten die boeven achterna zitten)
	for c in spel.npc_politie:
		var p := Vector2(c.x, c.y)
		if zicht.has_point(p):
			_teken_politieauto(p, c.a, flits)
	for c in spel.politie:
		var p := Vector2(c.x, c.y)
		if not zicht.has_point(p):
			continue
		_teken_politieauto(p, c.a, flits)
		if c.stun > 0:
			for k in 2:
				var a := tijd * 3 + k * PI
				_teken_ster(p + Vector2(cos(a) * 14, -24 + sin(a) * 4), 6, Color("#ffd23f"))

	# Waterballonnen
	for b in spel.ballonnen:
		if not zicht.has_point(b.pos):
			continue
		draw_circle(b.pos, 9, Color("#4ab3e8"))
		draw_circle(b.pos - Vector2(3, 3), 3, Color(1, 1, 1, 0.55))

	# Rookwolken
	for w in spel.rookwolken:
		var r: float = 60 + (240 - w.t) * 0.8
		var kleur := Color(0.86, 0.88, 0.92, minf(0.85, w.t / 120.0))
		for k in 6:
			draw_circle(w.pos + Vector2(cos(k) * r * 0.5, sin(k * 1.7) * r * 0.4), r * 0.55, kleur)

	# Zwevende teksten ("Au!", "Boef!"): ze stijgen langzaam op
	var font := ThemeDB.fallback_font
	for t in spel.teksten:
		if not zicht.has_point(t.pos):
			continue
		var plek: Vector2 = t.pos + Vector2(-100, -20 - (50 - t.t) * 0.6)
		draw_string_outline(font, plek, t.tekst, HORIZONTAL_ALIGNMENT_CENTER, 200, 18, 6, Color.BLACK)
		draw_string(font, plek, t.tekst, HORIZONTAL_ALIGNMENT_CENTER, 200, 18, Color.WHITE)

	# Winkeldeur en sportschool (in elk land)
	_stippelcirkel(Spel.WINKEL, 24 + sin(tijd) * 3, Color("#ffd23f"), "€", 22)
	_stippelcirkel(Spel.GYM, 22 + sin(tijd) * 3, Color("#ff9f1c"), "gym")
	_stippelcirkel(Spel.ZIEKENHUIS, 20 + sin(tijd) * 3, Color("#ff4d5e"), "+", 20)

	# Turbovlam
	if not spel.te_voet and spel.boost_actief and not Spel.is_lucht(spel.soort):
		_teken_vlam(spel.pos, spel.hoek, Spel.AUTO_TYPES[spel.auto_type].L / 2.0)

	# Geparkeerde auto's, vliegtuigen en helikopters
	for a in spel.geparkeerd:
		if zicht.has_point(a.pos):
			_teken_voertuig(a, false)
	if spel.te_voet and spel.mijn_auto != null:
		_teken_voertuig(spel.mijn_auto, true)

	# Jijzelf
	if not spel.te_voet and not Spel.is_lucht(spel.soort) and spel.gevangenis == null and spel.boot_rit == null:
		teken_auto(spel.pos, spel.hoek, spel.auto_kleur, spel.auto_type, true)
	elif spel.te_voet and spel.gevangenis == null and spel.boot_rit == null and not (spel.trein_rit != null and spel.trein_rit.fase == "rit"):
		var o: Dictionary = spel.outfit
		Teken.poppetje(self, spel.pos, spel.hoek, spel.loop_fase, o, spel.voorraad.helm > 0 and o.helm, spel.voorraad.vest > 0 and o.vest, false, spel.klim)

	# Vaste plekken: hangar, garage, heliwinkel, RC-shop, sportschool, ziekenhuis, thuis
	_stippelcirkel(Spel.HANGAR, 22 + sin(tijd) * 3, Color("#ffd23f"), "€400", 12)
	_stippelcirkel(Spel.HELIWINKEL, 24 + sin(tijd) * 3, Color("#ffd23f"), "heli €300", 12)
	_stippelcirkel(Spel.TERMINAL, 24 + sin(tijd) * 3, Color("#2f80ed"), "vluchten", 12)
	if Spel.thuisland():
		_teken_thuis_plekken(tijd)

	# Wrakken met rook, en rook uit je kapotte auto
	for w in spel.wrakken:
		if zicht.has_point(w.pos):
			teken_auto(w.pos, w.hoek, Color("#3a3a3a"), w.type, false)
	# (rook van wrakken en kapotte auto's: zie deeltjes_2d.gd)

	# Bootjes en het politiebusje
	if spel.boot_rit != null:
		var mee := [Color(spel.outfit.shirt)]
		if spel.missie != null and spel.missie.get("st", 0) >= 3:
			mee.append(Color("#ff8a1f"))
		Teken.boot(self, Vector2(spel.boot_rit.x, spel.boot_rit.y), spel.boot_rit.a, false, mee)
	var J = spel.gevangenis
	if J != null and (J.fase == "boot" or J.fase == "boot_terug"):
		Teken.boot(self, Vector2(J.x, J.y), J.a, true)
	if J != null and J.fase == "rit":
		teken_auto(Vector2(J.x, J.y), J.a, Color("#f4f6fb"), "van", false)
		draw_set_transform(Vector2(J.x, J.y), J.a)
		draw_rect(Rect2(-18, -2, 30, 4), Color("#1f3f8f"))
		draw_rect(Rect2(4, -9, 5, 8), Color("#ff3030") if flits else Color("#3070ff"))
		draw_rect(Rect2(4, 1, 5, 8), Color("#3070ff") if flits else Color("#ff3030"))
		draw_set_transform(Vector2.ZERO, 0)

	_teken_route()
	if Spel.thuisland():
		_teken_brievenbus(tijd)
	_teken_treinen(zicht)

	# Vliegen
	if not spel.te_voet and spel.soort == "vliegtuig":
		Teken.vliegtuig(self, spel.pos, spel.hoek, spel.auto_kleur, spel.hoogte)
	if not spel.te_voet and spel.soort == "heli":
		Teken.heli(self, spel.pos, spel.hoek, spel.auto_kleur, spel.hoogte)
	var f = spel.val_vliegtuig
	if f != null:
		if f.soort == "heli":
			Teken.heli(self, Vector2(f.x, f.y), f.a, f.kleur, maxf(0, f.hoogte))
		else:
			Teken.vliegtuig(self, Vector2(f.x, f.y), f.a, f.kleur, maxf(0, f.hoogte))
	if spel.te_voet and spel.parachute >= 0:
		Teken.parachute(self, spel.pos, spel.parachute)
	if spel.te_voet and spel.op_dak:
		Teken.tekst(self, spel.pos + Vector2(0, -24), "op het dak · E: brandtrap", 14, Color.WHITE, 4)
	_teken_rc()
	if spel.politie_vliegtuig != null:
		var pv: Dictionary = spel.politie_vliegtuig
		Teken.vliegtuig(self, Vector2(pv.x, pv.y), pv.a, Color.WHITE, 1, true)

	# Pijlen aan de rand van het scherm
	var vp := get_viewport_rect().size / camera.zoom
	var m := camera.position
	if spel.rit != null:
		Teken.rand_pijl(self, m, vp, spel.pos, spel.rit.doel, Color("#7dff8a"))
	if spel.m_doel != null:
		Teken.rand_pijl(self, m, vp, spel.pos, spel.m_doel, Color("#c77dff"))
	if spel.heeft_doel and spel.missie == null:
		Teken.rand_pijl(self, m, vp, spel.pos, spel.doel, Color("#ffd23f") if spel.fase == 0 else Color("#3ff2ff"))


func _teken_politieauto(p: Vector2, a: float, flits: bool) -> void:
	teken_auto(p, a, Color("#f4f6fb"), "sedan", false)
	draw_set_transform(p, a)
	draw_rect(Rect2(-8, -9, 10, 18), Color("#1f3f8f"))
	draw_rect(Rect2(-4, -8, 4, 8), Color("#ff3030") if flits else Color("#3070ff"))
	draw_rect(Rect2(-4, 0, 4, 8), Color("#3070ff") if flits else Color("#ff3030"))
	draw_set_transform(Vector2.ZERO, 0)


func _teken_voertuig(a: Dictionary, eigen: bool) -> void:
	match a.get("soort", "auto"):
		"heli": Teken.heli(self, a.pos, a.hoek, a.kleur, 0)
		"vliegtuig": Teken.vliegtuig(self, a.pos, a.hoek, a.kleur, 0)
		_: teken_auto(a.pos, a.hoek, a.kleur, a.type, eigen)


func _teken_route() -> void:
	if spel.bestemming == null:
		return
	var punten := spel.route_baan
	var start := -1
	for i in punten.size():
		if i % 1 == 0 and i + 1 < punten.size():
			var a := punten[i]
			var b := punten[i + 1]
			var d := a.distance_to(b)
			var t := 0.0
			while t < d:
				draw_circle(a.lerp(b, t / d), 4, Color("#c77dffcc"))
				t += 18
	var wp: Vector2 = spel.bestemming
	draw_line(wp, wp + Vector2(0, -40), Color.WHITE, 3)
	draw_colored_polygon(PackedVector2Array([wp + Vector2(0, -40), wp + Vector2(24, -32), wp + Vector2(0, -24)]), Color("#c77dff"))
	if spel.auto_rijden:
		Teken.tekst(self, spel.pos + Vector2(0, -30), "AUTO-RIJDEN", 13, Color("#7dff8a"), 3)


func _teken_brievenbus(tijd: float) -> void:
	var p := Spel.BRIEVENBUS + Vector2(14, 0)
	if not _zicht.has_point(p):
		return
	draw_rect(Rect2(p + Vector2(-8, -2), Vector2(20, 18)), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(p + Vector2(-2, 0), Vector2(4, 14)), Color("#5b5f66"))
	draw_rect(Rect2(p + Vector2(-11, -14), Vector2(22, 16)), Color("#e11d48"))
	draw_rect(Rect2(p + Vector2(-11, -14), Vector2(22, 16)), Teken.RAND, false, 2)
	draw_rect(Rect2(p + Vector2(-6, -9), Vector2(12, 3)), Teken.RAND)
	if not spel.brievenbus.is_empty():
		draw_rect(Rect2(p + Vector2(11, -22), Vector2(3, 14)), Color("#ffd23f"))
		draw_rect(Rect2(p + Vector2(11, -22), Vector2(10, 6)), Color("#ffd23f"))
		_stippelcirkel(Spel.BRIEVENBUS, 20 + sin(tijd * 4) * 3, Color("#ffd23f"))
	var v = spel.bezorgbus
	if v != null:
		teken_auto(Vector2(v.x, v.y), v.a, Color("#ffb703"), "van", false)
		Teken.tekst(self, Vector2(v.x, v.y - 24), "TURBO BEZORG", 12, Color("#ffd23f"), 3)


func _teken_treinen(zicht: Rect2) -> void:
	for tr in spel.treinen:
		for k in range(3, -1, -1):
			var s0: float = tr.s - k * 66
			var p: Vector2 = spel.spoor_punt(s0).p
			if not zicht.grow(80).has_point(p):
				continue
			var q: Vector2 = spel.spoor_punt(s0 + 18).p
			var r: Vector2 = spel.spoor_punt(s0 - 18).p
			var a := (q - r).angle()
			draw_set_transform(p + Vector2(10, 14), a)
			draw_rect(Rect2(-30, -12, 60, 24), Color(0, 0, 0, 0.25))
			draw_set_transform(p, a)
			draw_rect(Rect2(-30, -12, 60, 24), tr.kleur if k == 0 else Color("#2563eb"))
			draw_rect(Rect2(-30, -12, 60, 24), Teken.RAND, false, 2)
			draw_rect(Rect2(-26, -2, 52, 4), Color.WHITE)
			for w2 in range(-22, 20, 11):
				draw_rect(Rect2(w2, -10, 8, 6), Color("#9fd8ff"))
				draw_rect(Rect2(w2, 4, 8, 6), Color("#9fd8ff"))
			if k == 0:
				draw_circle(Vector2(27, -7), 3, Color("#ffd23f"))
				draw_circle(Vector2(27, 7), 3, Color("#ffd23f"))
			draw_set_transform(Vector2.ZERO, 0)
	if spel.trein_rit != null and spel.trein_rit.fase == "rit":
		var p: Vector2 = spel.spoor_punt(spel.trein_rit.tr.s).p
		Teken.tekst(self, p + Vector2(0, -26), "Naar " + spel.stations[spel.trein_rit.naar].n, 14, Color.WHITE, 3)


func _teken_rc() -> void:
	var r = spel.rc
	if r == null:
		return
	var m: Dictionary = Spel.RCM[r.m]
	var nu := Time.get_ticks_msec() / 900.0
	if r.ring != null:
		for i in r.ring.pts.size():
			if i < r.ring.k:
				continue
			var q: Vector2 = r.ring.pts[i]
			var ring := PackedVector2Array()
			for j in 25:
				var a := TAU * j / 24.0
				ring.append(q + Vector2(cos(a) * 32, sin(a) * 22).rotated(nu))
			draw_polyline(ring, Color("#5df2ff") if i == r.ring.k else Color("#5df2ff55"), 7 if i == r.ring.k else 4)
			if i == r.ring.k:
				Teken.tekst(self, q, str(i + 1), 16)
	draw_dashed_line(spel.pos, Vector2(r.x, r.y), Color("#5df2ff55"), 2, 8)
	Teken.vliegtuig(self, Vector2(r.x, r.y), r.a, Color(m.c), r.hoogte, false, 0.45)
	var sec := ceili(r.bat / 60.0)
	Teken.tekst(self, Vector2(r.x, r.y - 26), "batterij %d s" % sec, 14, Color("#ff8a8a") if sec < 8 else Color.WHITE, 3)
	if r.ring != null and r.ring.k < 5:
		var q: Vector2 = r.ring.pts[r.ring.k]
		var a := (q - Vector2(r.x, r.y)).angle()
		var c := Vector2(r.x, r.y)
		draw_colored_polygon(PackedVector2Array([c + Vector2.from_angle(a) * 44, c + Vector2.from_angle(a + 0.3) * 32, c + Vector2.from_angle(a - 0.3) * 32]), Color("#5df2ff"))


## Tekent een auto van bovenaf. Werkt net als drawCar() in het HTML-spel.
func teken_auto(p: Vector2, hoek: float, kleur: Color, type: String, speler: bool) -> void:
	var maat: Dictionary = Spel.AUTO_TYPES[type]
	var l: float = maat.L
	var w: float = maat.W
	# Vanaf hier tekenen we "vanuit de auto": (0,0) is het midden, +x is voorkant
	# Schaduw: valt van de zon af (overdag) of zwak recht onder de auto ('s nachts).
	# We tekenen straks gedraaid met de auto mee, dus de richting draaien we terug.
	var schaduw := (Vector2(_schaduw.x, _schaduw.y) * 12.0 * _schaduw.z + Vector2(2, 3) * (1.0 - _schaduw.z)).rotated(-hoek)
	draw_set_transform(p, hoek)
	draw_rect(Rect2(-l / 2 + schaduw.x, -w / 2 + schaduw.y, l, w), Color(0.05, 0.08, 0.15, 0.2 + 0.2 * _schaduw.z))

	if type == "truck":
		_rand_rect(Rect2(-l / 2, -w / 2, l - 15, w), Color("#d9dde3"))
		_rand_rect(Rect2(l / 2 - 14, -w / 2 + 1, 14, w - 2), kleur)
		draw_rect(Rect2(l / 2 - 7, -w / 2 + 3, 5, w - 6), KLEUR_RAAM)
		for k in 4:
			draw_rect(Rect2(-l / 2 + 4 + k * 8, -w / 2 + 2, 2, w - 4), Color("#b8bec6"))
	elif type == "bus":
		_rand_rect(Rect2(-l / 2, -w / 2, l, w), kleur)
		for k in 6:
			draw_rect(Rect2(-l / 2 + 6 + k * 8, -w / 2 + 1, 6, 3), Color("#bfe3fa"))
			draw_rect(Rect2(-l / 2 + 6 + k * 8, w / 2 - 4, 6, 3), Color("#bfe3fa"))
		draw_rect(Rect2(l / 2 - 7, -w / 2 + 3, 5, w - 6), KLEUR_RAAM)
		draw_rect(Rect2(-l / 2 + 4, -2, l - 14, 4), Color.WHITE)
	else:
		_rand_rect(Rect2(-l / 2, -w / 2, l, w), kleur)
		if speler:
			draw_rect(Rect2(-l / 2 + 2, -2, l - 4, 4), Color.WHITE)  # racestreep
		# voorruit en achterruit
		draw_rect(Rect2(2 if type == "van" else 3, -w / 2 + 3, 6 if type == "sport" else 8, w - 6), KLEUR_RAAM)
		if type != "van":
			draw_rect(Rect2(-l / 2 + 5, -w / 2 + 3, 5 if type == "sport" else 6, w - 6), KLEUR_RAAM)
		if type == "sport":
			draw_rect(Rect2(-l / 2 - 2, -w / 2 + 1, 4, w - 2), KLEUR_RAND)  # spoiler
		if type == "taxi":
			draw_rect(Rect2(-4, -5, 8, 10), Color.WHITE)
			draw_rect(Rect2(-4, -5, 8, 10), KLEUR_RAND, false, 1)
			draw_rect(Rect2(-3, -1, 6, 2), KLEUR_RAND)

	# Koplampen en achterlichten
	draw_rect(Rect2(l / 2 - 3, -w / 2 + 2, 3, 4), Color("#fffbd0"))
	draw_rect(Rect2(l / 2 - 3, w / 2 - 6, 3, 4), Color("#fffbd0"))
	draw_rect(Rect2(-l / 2, -w / 2 + 2, 2, 4), Color("#ff4040"))
	draw_rect(Rect2(-l / 2, w / 2 - 6, 2, 4), Color("#ff4040"))
	draw_set_transform(Vector2.ZERO, 0)


## Tekent jou te voet van bovenaf: benen, shirt, hoofd en haar.
func teken_poppetje(p: Vector2, hoek: float, loop_fase: float) -> void:
	var zwaai := sin(loop_fase * 0.25) * 4  # benen om en om naar voren
	draw_set_transform(p, hoek)
	draw_circle(Vector2(2, 3), 10, Color(0, 0, 0, 0.3))
	draw_rect(Rect2(-4 + zwaai, -7, 7, 4), Color("#2b2b3a"))
	draw_rect(Rect2(-4 - zwaai, 3, 7, 4), Color("#2b2b3a"))
	var shirt := _ellips(Vector2.ZERO, Vector2(6, 10))
	draw_colored_polygon(shirt, Color("#e8412c"))
	draw_polyline(shirt + PackedVector2Array([shirt[0]]), Color("#1d0f05"), 2)
	draw_circle(Vector2(1, 0), 5.5, Color("#f1c27d"))
	# haar: een halve cirkel aan de achterkant van het hoofd
	var haar := PackedVector2Array()
	for i in 13:
		var a := PI / 2 + PI * i / 12.0
		haar.append(Vector2(-1, 0) + Vector2(cos(a), sin(a)) * 5)
	draw_colored_polygon(haar, Color("#5a3a1a"))
	draw_set_transform(Vector2.ZERO, 0)


func _teken_voetganger(p: Vector2, hoek: float, kleur: Color, loop: float) -> void:
	var zwaai := sin(loop * 0.3) * 3
	draw_set_transform(p, hoek)
	draw_circle(Vector2(2, 3), 7, Color(0, 0, 0, 0.25))
	draw_rect(Rect2(-3 + zwaai, -5, 6, 3), Color("#2b2b3a"))
	draw_rect(Rect2(-3 - zwaai, 2, 6, 3), Color("#2b2b3a"))
	draw_colored_polygon(_ellips(Vector2.ZERO, Vector2(5, 8)), kleur)
	draw_circle(Vector2(1, 0), 4, Color("#f1c27d"))
	draw_set_transform(Vector2.ZERO, 0)


## Een omgevallen voetganger, met sterretjes die om zijn hoofd draaien.
func _teken_omgevallen(p: Vector2, rot: float, kleur: Color, tijd: float) -> void:
	draw_set_transform(p, rot)
	draw_rect(Rect2(-10, -5, 20, 10), kleur)
	draw_circle(Vector2(12, 0), 5, Color("#f1c27d"))
	draw_set_transform(Vector2.ZERO, 0)
	for k in 3:
		var a := tijd * 1.5 + k * 2.1
		_teken_ster(p + Vector2(cos(a) * 14, -14 + sin(a) * 5), 4, Color("#ffd23f"))


func _teken_ster(midden: Vector2, straal: float, kleur: Color) -> void:
	var punten := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		var r := straal if i % 2 == 0 else straal * 0.45
		punten.append(midden + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(punten, kleur)


func _teken_vlam(p: Vector2, hoek: float, half_lengte: float) -> void:
	draw_set_transform(p, hoek)
	var x := -half_lengte
	draw_colored_polygon(PackedVector2Array([Vector2(x, -6), Vector2(x - 17 - randf() * 10, 0), Vector2(x, 6)]), Color("#ff9a3d"))
	draw_colored_polygon(PackedVector2Array([Vector2(x, -3), Vector2(x - 9, 0), Vector2(x, 3)]), Color("#ffe066"))
	draw_set_transform(Vector2.ZERO, 0)


func _ellips(midden: Vector2, straal: Vector2, stappen := 20) -> PackedVector2Array:
	var punten := PackedVector2Array()
	for i in stappen:
		var a := TAU * i / stappen
		punten.append(midden + Vector2(cos(a) * straal.x, sin(a) * straal.y))
	return punten


func _rand_rect(r: Rect2, kleur: Color) -> void:
	draw_rect(r, kleur)
	draw_rect(r, KLEUR_RAND, false, 2)


## Vaste plekken die er alleen in Turbo Stad zijn.
func _teken_thuis_plekken(tijd: float) -> void:
	_stippelcirkel(Spel.GARAGE, 24 + sin(tijd) * 3, Color("#5df2ff"), "garage")
	_stippelcirkel(Spel.THUIS, 20 + sin(tijd) * 3, Color("#7dff8a"), "deur")
	for st in spel.stations:
		_stippelcirkel(st.pos, 22 + sin(tijd * 3.3) * 3, Color("#ff5dd2"), "loket")
		_stippelcirkel(st.c, 22 + sin(tijd * 3.3) * 3, Color("#ff5dd2"), "instappen", 11)
