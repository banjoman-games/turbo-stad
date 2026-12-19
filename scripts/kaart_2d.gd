extends Node2D
## Tekent de vaste stad in 2D: zee, wegen, stoepen, parken en gebouwen.
##
## Leuk om te weten:
## - Godot onthoudt wat een _draw() tekent. Het tekenen gebeurt dus maar één
##   keer; daarna laat Godot het plaatje steeds opnieuw zien.
## - We knippen de stad in stukken van 10 x 10 tegels. Godot slaat stukken die
##   buiten beeld liggen dan vanzelf over. Dat maakt het spel veel sneller dan
##   één reusachtige tekening van de hele stad.

@export var spel: Spel

const T := Stad.T
const N := Stad.N
const STUK := 10  ## tegels per stuk (in breedte en hoogte)

const KLEUR_WEG := Color("#3b4048")
const KLEUR_STOEP := Color("#b9b4a8")
const KLEUR_STOEP_LIJN := Color("#a39e92")
const KLEUR_PARK := Color("#5fb35a")
const KLEUR_VLIEGVELD := Color("#4a4f57")
const KLEUR_CIRCUIT := Color("#4f9a4a")
const KLEUR_STREEP := Color("#e8e4d0")
const KLEUR_ZEBRA := Color(1, 1, 1, 0.67)


func _ready() -> void:
	# Eerst alle grondstukken, daarna alle gebouwen: zo vallen schaduwen
	# en borden nooit onder de grond van een buurstuk.
	var aantal := ceili(float(N) / STUK)
	var grond := Node2D.new()
	grond.name = "Grond"
	add_child(grond)
	var gebouwen := Node2D.new()
	gebouwen.name = "Gebouwen"
	add_child(gebouwen)
	for sy in aantal:
		for sx in aantal:
			var g := Node2D.new()
			grond.add_child(g)
			g.draw.connect(_teken_grond.bind(g, sx, sy))
			var b := Node2D.new()
			gebouwen.add_child(b)
			b.draw.connect(_teken_gebouwen.bind(b, sx, sy))
	var extra := Node2D.new()
	extra.name = "VliegveldEnCircuit"
	add_child(extra)
	extra.draw.connect(_teken_extra.bind(extra))
	# Circuit en dwarsliggers apart, zodat Godot ze overslaat als ze buiten beeld zijn
	var circuit := Node2D.new()
	circuit.name = "Circuit"
	add_child(circuit)
	circuit.draw.connect(_teken_circuit.bind(circuit))
	var dwars := Node2D.new()
	dwars.name = "Dwarsliggers"
	add_child(dwars)
	for sy in aantal:
		for sx in aantal:
			var d := Node2D.new()
			dwars.add_child(d)
			d.draw.connect(_teken_dwarsliggers.bind(d, sx, sy))
	var perrons := Node2D.new()
	perrons.name = "Perrons"
	add_child(perrons)
	perrons.draw.connect(_teken_perrons.bind(perrons))
	queue_redraw()


## Kaart2D zelf tekent alleen de zee en het eiland (een paar grote vlakken).
func _draw() -> void:
	var m := float(N * T)
	var wm := Stad.WM * T
	draw_rect(Rect2(-4000, -4000, m + 8000, m + 8000), Color("#164f86"))
	draw_rect(Rect2(-wm, -wm, m + 2 * wm, m + 2 * wm), Color("#1f6fa8"))
	draw_rect(Rect2(-2 * T, -2 * T, m + 4 * T, m + 4 * T), Color("#3d93d6"))
	draw_rect(Rect2(-0.6 * T, -0.6 * T, m + 1.2 * T, m + 1.2 * T), Color("#69b6e6"))
	draw_rect(Rect2(-14, -14, m + 28, m + 28), Color("#f0d9a0"))
	# Boeienlijn: de grens van de wereld
	draw_rect(Rect2(-wm, -wm, m + 2 * wm, m + 2 * wm), Color(1, 1, 1, 0.5), false, 2)
	# Gevangeniseiland
	var ix := Stad.ISL_X0 * T
	var iy := Stad.ISL_Y0 * T
	var iw := (Stad.ISL_X1 - Stad.ISL_X0 + 1) * T
	var ih := (Stad.ISL_Y1 - Stad.ISL_Y0 + 1) * T
	var midden := Vector2(ix + iw / 2.0, iy + ih / 2.0)
	_teken_ellips(self, midden, Vector2(iw / 2.0 + 18, ih / 2.0 + 18), Color("#f0d9a0"))
	_teken_ellips(self, midden, Vector2(iw / 2.0, ih / 2.0), Color("#6fae5a"))
	draw_rect(Rect2(ix + 20, iy + 40, iw - 40, ih - 80), Color("#6b7280"))
	draw_rect(Rect2(ix + 20, midden.y - 16, iw - 40, 32), Color("#e8412c"))
	_tekst(self, Vector2(ix + 20, midden.y + 6), iw - 40, "GEVANGENIS", 15)


func _teken_grond(ci: CanvasItem, sx: int, sy: int) -> void:
	var stad := spel.stad
	for y in range(sy * STUK, mini(N, (sy + 1) * STUK)):
		for x in range(sx * STUK, mini(N, (sx + 1) * STUK)):
			var r := Rect2(x * T, y * T, T, T)
			match stad.tegel(x, y):
				Stad.WEG:
					ci.draw_rect(r, KLEUR_WEG)
					_teken_wegstrepen(ci, x, y)
				Stad.STOEP:
					ci.draw_rect(r, KLEUR_STOEP)
					ci.draw_rect(Rect2(x * T + 0.5, y * T + 0.5, T / 2.0, T / 2.0), KLEUR_STOEP_LIJN, false, 1)
				Stad.PARK:
					ci.draw_rect(r, KLEUR_PARK)
				Stad.VLIEGVELD:
					ci.draw_rect(r, KLEUR_VLIEGVELD)
				Stad.CIRCUIT:
					ci.draw_rect(r, KLEUR_CIRCUIT)


func _teken_gebouwen(ci: CanvasItem, sx: int, sy: int) -> void:
	for b in spel.stad.blokken:
		if int(b.x0) / STUK == sx and int(b.y0) / STUK == sy:
			_teken_blok(ci, b)


func _teken_extra(ci: CanvasItem) -> void:
	# Landingsbaan met witte strepen
	var baan := Rect2(74 * T + 20, 52 * T + 10, 14 * T - 40, 2 * T - 20)
	ci.draw_rect(baan, Color("#2b2f36"))
	for k in range(int(baan.position.x) + 30, int(baan.end.x) - 40, 70):
		ci.draw_rect(Rect2(k, baan.get_center().y - 3, 40, 6), Color.WHITE)
	_tekst(ci, Vector2(74 * T, 50 * T + 40), 14 * T, "VLIEGVELD TURBO STAD", 26)
	# Hangar en heliplatforms
	var h := Spel.HANGAR + Vector2(-70, -60)
	ci.draw_rect(Rect2(h, Vector2(140, 60)), Color("#8a5a3a"))
	ci.draw_rect(Rect2(h, Vector2(140, 60)), Color("#1d0f05"), false, 4)
	_tekst(ci, h + Vector2(0, 38), 140, "HANGAR", 18)
	for hp in Spel.HELIPLATFORMS:
		ci.draw_circle(hp, 30, Color("#2b2f38"))
		ci.draw_arc(hp, 30, 0, TAU, 32, Color("#ffd23f"), 3)
		_tekst(ci, hp + Vector2(-30, 10), 60, "H", 28, Color("#ffd23f"))
	var toren := Spel.HELIWINKEL + Vector2(-22, -70)
	ci.draw_rect(Rect2(toren + Vector2(8, 8), Vector2(44, 44)), Color(0, 0, 0, 0.3))
	ci.draw_rect(Rect2(toren, Vector2(44, 44)), Color("#d1d5db"))
	ci.draw_rect(Rect2(toren + Vector2(7, 7), Vector2(30, 30)), Color("#5df2ff"))
	ci.draw_rect(Rect2(toren, Vector2(44, 44)), Color("#1d0f05"), false, 3)
	# Steigers naar het eiland
	ci.draw_rect(Rect2(Spel.STEIGER.x - T * 1.4, Spel.STEIGER.y - 12, T * 1.2, 24), Color("#8a5a3a"))
	ci.draw_rect(Rect2(-T * 1.6, 44 * T + 10, T * 1.6, 24), Color("#8a5a3a"))
	ci.draw_rect(Rect2((Stad.ISL_X1 + 1) * T, (Stad.ISL_Y0 + 3) * T + 10, T * 0.9, 24), Color("#8a5a3a"))
	_teken_spoor(ci)


## Het Turbo Circuit: een gesloten bocht-lijn (spline) uit Spel.baan.
func _teken_circuit(ci: CanvasItem) -> void:
	var x0 := Stad.CX0 * T
	var y0 := Stad.CY0 * T
	var s := Stad.CS * T
	for y in range(0, s, 40):
		ci.draw_rect(Rect2(x0, y0 + y, s, 20), Color("#5aa855"))
	var punten := spel.baan.duplicate()
	punten.append(punten[0])
	var hw := Spel.BAAN_BREED
	ci.draw_polyline(punten, Color("#d9c79a"), hw * 2 + 40, true)
	ci.draw_polyline(punten, Color("#e8412c"), hw * 2 + 12, true)
	_streepjes(ci, punten, 14, Color.WHITE, hw * 2 + 12)
	ci.draw_polyline(punten, Color("#3b3f46"), hw * 2, true)
	_streepjes(ci, punten, 24, Color(1, 1, 1, 0.33), 3)
	# start/finish
	var n := spel.baan_normaal(0)
	ci.draw_line(spel.baan[0] - n * hw, spel.baan[0] + n * hw, Color.WHITE, 8)


func _streepjes(ci: CanvasItem, punten: PackedVector2Array, lengte: float, kleur: Color, dikte: float) -> void:
	var aan := true
	var over := lengte
	for i in punten.size() - 1:
		var a := punten[i]
		var b := punten[i + 1]
		var d := a.distance_to(b)
		var t := 0.0
		while t < d:
			var stap := minf(over, d - t)
			if aan:
				ci.draw_line(a.lerp(b, t / d), a.lerp(b, (t + stap) / d), kleur, dikte)
			t += stap
			over -= stap
			if over <= 0:
				over = lengte
				aan = not aan


## Het spoor: een grote rechthoek met dwarsliggers, en de perrons van de stations.
func _teken_spoor(ci: CanvasItem) -> void:
	var r := Rect2(Spel.SPOOR_X0, Spel.SPOOR_Y0, Spel.SPOOR_B, Spel.SPOOR_H)
	ci.draw_rect(Rect2(r.position + Vector2(16, 20), r.size), Color(0, 0, 0, 0.2), false, 28)
	var s0 := 0.0
	while s0 < Spel.SPOOR_LENGTE:
		var p: Vector2 = spel.spoor_punt(s0).p
		ci.draw_rect(Rect2(p + Vector2(4, 8), Vector2(12, 12)), Color("#9ca3af"))
		s0 += 4 * T
	ci.draw_rect(r, Color("#6b7280"), false, 24)


## Dwarsliggers van het spoor die in dit kaartstuk liggen.
func _teken_dwarsliggers(ci: CanvasItem, sx: int, sy: int) -> void:
	var vak := Rect2(sx * STUK * T, sy * STUK * T, STUK * T, STUK * T)
	var s0 := 0.0
	while s0 < Spel.SPOOR_LENGTE:
		var sp: Dictionary = spel.spoor_punt(s0)
		if vak.has_point(sp.p):
			ci.draw_line(sp.p - sp.n * 9, sp.p + sp.n * 9, Color("#7a5230"), 3)
		s0 += 16


## De witte randen van het spoor en de perrons met bordjes.
func _teken_perrons(ci: CanvasItem) -> void:
	var r := Rect2(Spel.SPOOR_X0, Spel.SPOOR_Y0, Spel.SPOOR_B, Spel.SPOOR_H)
	ci.draw_rect(r.grow(6), Color("#e5e7eb"), false, 2)
	ci.draw_rect(r.grow(-6), Color("#e5e7eb"), false, 2)
	for st in spel.stations:
		var L := 5 * T
		var c: Vector2 = st.p + st.r * 30
		var w := 24.0 if st.r.x != 0 else float(L)
		var hh := float(L) if st.r.x != 0 else 24.0
		ci.draw_rect(Rect2(c - Vector2(w, hh) / 2 + Vector2(8, 10), Vector2(w, hh)), Color(0, 0, 0, 0.25))
		ci.draw_rect(Rect2(c - Vector2(w, hh) / 2, Vector2(w, hh)), Color("#c8b89a"))
		var bord: Vector2 = st.pos + st.r * 34
		var t := "STATION " + str(st.n).to_upper()
		var tw := ThemeDB.fallback_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16
		ci.draw_rect(Rect2(bord - Vector2(tw / 2, 11), Vector2(tw, 22)), Color("#1f3f8f"))
		_tekst(ci, bord + Vector2(-tw / 2, 6), tw, t, 15)


func _teken_wegstrepen(ci: CanvasItem, x: int, y: int) -> void:
	var px := x * T
	var py := y * T
	var v := x % 8 < 2
	var h := y % 8 < 2
	# Middenstreep
	if v and not h and x % 8 == 0:
		for k in range(0, T, 20):
			ci.draw_rect(Rect2(px + T - 1.5, py + k + 4, 3, 10), KLEUR_STREEP)
	if h and not v and y % 8 == 0:
		for k in range(0, T, 20):
			ci.draw_rect(Rect2(px + k + 4, py + T - 1.5, 10, 3), KLEUR_STREEP)
	# Zebrapaden
	if v and not h and (y % 8 == 2 or y % 8 == 7):
		for k in range(6, T, 12):
			ci.draw_rect(Rect2(px + k, py + (4 if y % 8 == 2 else T - 12), 6, 8), KLEUR_ZEBRA)
	if h and not v and (x % 8 == 2 or x % 8 == 7):
		for k in range(6, T, 12):
			ci.draw_rect(Rect2(px + (4 if x % 8 == 2 else T - 12), py + k, 8, 6), KLEUR_ZEBRA)


func _teken_blok(ci: CanvasItem, b: Dictionary) -> void:
	var s := 4 * T
	var px: float = b.x0 * T
	var py: float = b.y0 * T
	if b.circuit or b.soort == "vliegveld" or b.soort == "vliegveld2":
		return
	if b.park:
		# Vijver en bomen
		ci.draw_circle(Vector2(px + s * 0.72, py + s * 0.28), 30, Color("#4ab3e8"))
		for boom in b.bomen:
			var p := Vector2(px + 20 + boom[0] * (s - 40), py + 20 + boom[1] * (s - 40))
			var straal: float = 16 * boom[2] + 6
			ci.draw_circle(p + Vector2(4, 4), straal, Color(0, 0, 0, 0.25))
			ci.draw_circle(p, straal, Color("#2f8a4a"))
			ci.draw_circle(p - Vector2(straal, straal) * 0.25, straal * 0.55, Color("#3fa45c"))
		return

	# Gebouw: schaduw, dak en een rand
	var dak := Rect2(px + 4, py + 4, s - 8, s - 8)
	ci.draw_rect(Rect2(dak.position + Vector2(8, 8), dak.size), Color(0, 0, 0, 0.3))
	ci.draw_rect(dak, b.kleur)
	if b.gesplitst:
		ci.draw_rect(Rect2(px + s / 2.0, py + 4, s / 2.0 - 4, s - 8), b.kleur2)
	ci.draw_rect(dak, Color(b.kleur).darkened(0.35), false, 3)
	# Airco-kastjes op het dak
	for ac in b.ac:
		var p := Vector2(px + 14 + ac[0] * (s - 44), py + 14 + ac[1] * (s - 44))
		ci.draw_rect(Rect2(p, Vector2(14, 10)), Color("#9aa1ab"))
		ci.draw_rect(Rect2(p, Vector2(14, 10)), Color("#6b7280"), false, 1)
	# Bord met de naam van een bijzonder gebouw
	if Stad.GEBOUW_INFO.has(b.soort):
		var info: Array = Stad.GEBOUW_INFO[b.soort]
		var bord := Rect2(px + 16, py + s / 2.0 - 20, s - 32, 40)
		ci.draw_rect(bord, Color(info[1]))
		_tekst(ci, Vector2(bord.position.x, bord.position.y + 28), bord.size.x, info[0], 22)


func _teken_ellips(ci: CanvasItem, midden: Vector2, straal: Vector2, kleur: Color) -> void:
	var punten := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		punten.append(midden + Vector2(cos(a) * straal.x, sin(a) * straal.y))
	ci.draw_colored_polygon(punten, kleur)


func _tekst(ci: CanvasItem, links_onder: Vector2, breedte: float, tekst: String, grootte: int, kleur := Color.WHITE) -> void:
	ci.draw_string(ThemeDB.fallback_font, links_onder, tekst, HORIZONTAL_ALIGNMENT_CENTER, breedte, grootte, kleur)
