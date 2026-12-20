extends Control
## De minikaart rechtsboven: de hele stad in het klein.
##
## De stad zelf is een plaatje van 130 x 90 pixels (1 pixel per tegel) dat
## we één keer maken. Elk beeldje tekenen we daar de stipjes overheen.

const T := Stad.T
const NX := Stad.NX
const NY := Stad.NY

var spel: Spel
var _kaart: ImageTexture


func _ready() -> void:
	# Pixels scherp vergroten in plaats van wazig
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func koppel(nieuw_spel: Spel) -> void:
	spel = nieuw_spel
	var kleuren := {
		Stad.WEG: Color("#59606b"), Stad.STOEP: Color("#9a958a"), Stad.GEBOUW: Color("#2b3a4c"),
		Stad.PARK: Color("#5fb35a"), Stad.VLIEGVELD: Color("#7a8088"), Stad.CIRCUIT: Color("#4f9a4a"), Stad.HEK: Color("#d1d5db"),
	}
	var img := Image.create_empty(NX, NY, false, Image.FORMAT_RGB8)
	for y in NY:
		for x in NX:
			img.set_pixel(x, y, kleuren.get(spel.stad.tegel(x, y), Color.BLACK))
	_kaart = ImageTexture.create_from_image(img)


var _beeld := 0


func _process(_delta: float) -> void:
	# De minikaart is klein: 20 keer per seconde opnieuw tekenen is genoeg
	_beeld += 1
	if _beeld % 3 == 0:
		queue_redraw()


## Klik op de minikaart: open de grote kaart (net als de K-toets).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and spel != null:
		if spel.kamer == "" and not get_tree().paused:
			spel.paneel.emit("kaart")
			accept_event()


## Zet een positie in de stad (pixels) om naar een punt op de minikaart.
func _op_kaart(p: Vector2) -> Vector2:
	return p / (Vector2(NX, NY) * T) * size


func _blokje(p: Vector2, kleur: Color, grootte := 6.0) -> void:
	draw_rect(Rect2(_op_kaart(p) - Vector2.ONE * grootte / 2, Vector2.ONE * grootte), kleur)


func _draw() -> void:
	if spel == null:
		return
	draw_rect(Rect2(-Vector2.ONE * 4, size + Vector2.ONE * 8), Color(0, 0, 0, 0.7))
	draw_texture_rect(_kaart, Rect2(Vector2.ZERO, size), false)

	var nu := Time.get_ticks_msec()
	# Missiedoel, missiebord, taxiklanten en het taxidoel
	if spel.m_doel != null:
		draw_circle(_op_kaart(spel.m_doel), 5, Color("#c77dff"))
	if Spel.thuisland():
		_blokje(Spel.MISSIEBORD, Color("#c77dff"))
		_blokje(Spel.RACE_START, Color("#ff8a1f"))
	for p in spel.voetgangers:
		if p.taxi:
			_blokje(Vector2(p.x, p.y), Color.WHITE, 3)
	if spel.rit != null:
		draw_circle(_op_kaart(spel.rit.doel), 5, Color("#7dff8a"))
	# Het pakketjesdoel, met een knipperende ring
	if spel.heeft_doel and spel.missie == null:
		var kleur := Color("#ffd23f") if spel.fase == 0 else Color("#3ff2ff")
		var d := _op_kaart(spel.doel)
		draw_circle(d, 4, kleur)
		draw_arc(d, 6 + sin(nu / 150.0) * 2, 0, TAU, 20, kleur, 1.5)
	# Belangrijke gebouwen
	_blokje(Spel.TERMINAL, Color("#2f80ed"))
	if not Spel.thuisland():
		_blokje(Spel.LAND_BORD, Color("#c77dff"))
	if Stad.land == Stad.VILLA_LAND:
		_blokje(Spel.VILLA, Color("#111827"))
	if Stad.land == Stad.RHUIS_LAND:
		_blokje(Spel.RHUIS, Color("#ff8a1f"))
	for g in spel.garages:
		if g.land == Stad.land and spel._eigen_garage_ok(g):
			_blokje(g.pos, Color("#7dff8a"), 4)
	if Spel.thuisland():
		_teken_thuis_plekken()
	# Je route naar de gekozen bestemming
	_teken_rest(nu)


## Plekken die er alleen in Turbo Stad zijn.
func _teken_thuis_plekken() -> void:
	_blokje(Spel.THUIS, Color("#7dff8a"))
	_blokje(Spel.ZIEKENHUIS, Color("#ff4d5e"))
	for bureau in Spel.POLITIEBUREAUS:
		_blokje(bureau, Color("#5b8cff"))
	_blokje(Spel.BANK, Color("#14532d"))
	for h in Spel.INBRAAK_HUIZEN:
		_blokje(h, Color("#e8412c"), 4)
	_blokje(Spel.GEVANGENIS_DEUR, Color("#d1d5db"))
	# Het spoor, de stations en de treinen
	var a := _op_kaart(Vector2(Spel.SPOOR_X0, Spel.SPOOR_Y0))
	var b := _op_kaart(Vector2(Spel.SPOOR_X1, Spel.SPOOR_Y1))
	draw_rect(Rect2(a, b - a), Color("#9ca3af"), false, 1.5)
	for st in spel.stations:
		_blokje(st.pos, Color("#ff5dd2"), 4)
	for tr in spel.treinen:
		_blokje(spel.spoor_punt(tr.s).p, tr.kleur, 5)
	_blokje(Spel.GARAGE, Color("#5df2ff"))
	if spel.brievenbus.size() > 0:
		_blokje(Spel.BRIEVENBUS, Color("#ffd23f"))


func _teken_rest(nu: int) -> void:
	# In elk land: pakketdepot, winkelcentrum en sportschool
	_blokje(Spel.DEPOT, Color("#ff8a1f"))
	_blokje(Spel.WINKEL, Color("#ffd23f"))
	_blokje(Spel.GYM, Color("#ff9f1c"))
	if spel.route.size() > 1:
		var lijn := PackedVector2Array()
		for p in spel.route:
			lijn.append(_op_kaart(p))
		draw_polyline(lijn, Color("#c77dff"), 2)
	if spel.bestemming != null:
		_blokje(spel.bestemming, Color("#c77dff"))
	if spel.bezorgbus != null:
		_blokje(Vector2(spel.bezorgbus.x, spel.bezorgbus.y), Color("#ffb703"))
	if spel.rc != null:
		_blokje(Vector2(spel.rc.x, spel.rc.y), Color.WHITE, 4)
	# Vliegtuigen en helikopters die klaarstaan: gele driehoekjes
	for g in spel.geparkeerd:
		if Spel.is_lucht(g.get("soort", "auto")):
			var c := _op_kaart(g.pos)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4), c + Vector2(4, 3), c + Vector2(-4, 3)]), Color("#ffd23f"))
	if spel.politie_vliegtuig != null:
		draw_circle(_op_kaart(Vector2(spel.politie_vliegtuig.x, spel.politie_vliegtuig.y)), 3.5, Color.WHITE)
	if spel.mijn_auto != null:
		_blokje(spel.mijn_auto.pos, Color.WHITE, 4)
	# Politie: knipperende stipjes
	var flits := int(nu / 250.0) % 2 == 0
	for c in spel.politie:
		draw_circle(_op_kaart(Vector2(c.x, c.y)), 3, Color("#ff3030") if flits else Color("#3070ff"))

	# Jijzelf: een rood pijltje met een witte rand
	draw_set_transform(_op_kaart(spel.pos), spel.hoek)
	var pijl := PackedVector2Array([Vector2(6, 0), Vector2(-4, -4), Vector2(-4, 4)])
	draw_colored_polygon(pijl, Color("#e8412c"))
	draw_polyline(pijl + PackedVector2Array([pijl[0]]), Color.WHITE, 1.5)
	draw_set_transform(Vector2.ZERO, 0)

	draw_rect(Rect2(-Vector2.ONE * 2, size + Vector2.ONE * 4), Color("#ffd23f"), false, 2)
