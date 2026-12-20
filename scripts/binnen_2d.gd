extends CanvasLayer
## Tekent de binnenruimtes (huis, winkel, villa, gevangenis, ...) bovenop de stad.
## Werkt in 2D én in 3D: het is een CanvasLayer die over alles heen ligt.
##
## De kamer zelf is een Node2D die we steeds in het midden van het scherm zetten.
## Daardoor kunnen we tekenen in "kamercoördinaten" (0..640 x 0..420), net als
## in het HTML-spel.
##
## In 3D tekenen we dezelfde kamer (zonder poppetje en teksten) in een onzichtbaar
## "fotovel" (SubViewport). binnen_3d.gd gebruikt dat als vloer en bovenkant van de
## meubels. De teksten tekenen we dan over het 3D-beeld heen (_teken_ui_3d).

var spel: Spel
var wereld_3d: Node3D        ## de stad in 3D (verbergen we zolang je binnen bent)
var _kamer: Node2D
var _achter: ColorRect
var _doel: CanvasItem        ## waar de tekenhulpjes nu op tekenen
var _vloer_vel: SubViewport  ## fotovel met de kamer van bovenaf (voor 3D)
var _vloer: Node2D
var _drie_d: SubViewportContainer
var _binnen_3d: SubViewport  ## zie binnen_3d.gd
var _ui: Control             ## teksten over het 3D-beeld
const VEL_SCHAAL := 2        ## het fotovel is 2x zo groot als de kamer, dan blijft tekst scherp


func _ready() -> void:
	layer = 5
	_achter = ColorRect.new()
	_achter.color = Color("#10161f")
	_achter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_achter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_achter)
	_kamer = Node2D.new()
	add_child(_kamer)
	_kamer.draw.connect(_teken)
	# Voor 3D: het fotovel, de 3D-kamer en een laag voor de teksten
	_vloer_vel = SubViewport.new()
	_vloer_vel.size = Vector2i(int(Spel.RW) * VEL_SCHAAL, int(Spel.RH) * VEL_SCHAAL)
	_vloer_vel.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vloer_vel)
	_vloer = Node2D.new()
	_vloer.scale = Vector2(VEL_SCHAAL, VEL_SCHAAL)
	_vloer_vel.add_child(_vloer)
	_vloer.draw.connect(_teken_vloer)
	_drie_d = SubViewportContainer.new()
	_drie_d.stretch = true
	_drie_d.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drie_d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drie_d)
	_binnen_3d = preload("res://scripts/binnen_3d.gd").new()
	_drie_d.add_child(_binnen_3d)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_ui.draw.connect(_teken_ui_3d)
	hide()


func _process(delta: float) -> void:
	visible = spel != null and spel.kamer != ""
	var drie_d := visible and spel.besturing_3d
	if wereld_3d != null:
		wereld_3d.visible = not drie_d  # de stad hoeft niet getekend te worden als je binnen bent
	_drie_d.visible = drie_d
	_ui.visible = drie_d
	_kamer.visible = not drie_d
	_achter.visible = not drie_d
	_vloer_vel.render_target_update_mode = SubViewport.UPDATE_ALWAYS if drie_d else SubViewport.UPDATE_DISABLED
	_binnen_3d.render_target_update_mode = SubViewport.UPDATE_ALWAYS if drie_d else SubViewport.UPDATE_DISABLED
	if not visible:
		return
	if spel.bokszak > 0:
		spel.bokszak -= 1
	if drie_d:
		_binnen_3d.spel = spel
		_binnen_3d.wereld_3d = wereld_3d
		_binnen_3d.vloer_tex = _vloer_vel.get_texture()
		_binnen_3d.werk_bij(delta)
		_vloer.queue_redraw()
		_ui.queue_redraw()
		return
	var scherm := get_viewport().get_visible_rect().size
	var schaal := minf(1.0, minf(scherm.x / (Spel.RW + 80), (scherm.y - 40) / (Spel.RH + 150)))
	_kamer.scale = Vector2(schaal, schaal)
	_kamer.position = ((scherm - Vector2(Spel.RW, Spel.RH) * schaal) / 2).round()
	_kamer.queue_redraw()


# ------------------------------------------------------------------ tekenhulpjes (zoals canvas in HTML)

func _k(c) -> Color:
	return c if c is Color else Color(c)


func box(x: float, y: float, w: float, h: float, c, lijn = "#1d0f05") -> void:
	_doel.draw_rect(Rect2(x + 5, y + 6, w, h), Color(0, 0, 0, 0.2))
	_doel.draw_rect(Rect2(x, y, w, h), _k(c))
	_doel.draw_rect(Rect2(x + 1.5, y + 1.5, w - 3, h - 3), _k(lijn), false, 3)


func label(t: String, x: float, y: float, c = "#1d0f05", grootte := 15) -> void:
	Teken.tekst(_doel, Vector2(x, y), t, grootte, _k(c))


func R(x: float, y: float, w: float, h: float, c) -> void:
	_doel.draw_rect(Rect2(x, y, w, h), _k(c))


func SR(x: float, y: float, w: float, h: float, c, dikte := 2.0) -> void:
	_doel.draw_rect(Rect2(x, y, w, h), _k(c), false, dikte)


func C(x: float, y: float, r: float, c) -> void:
	_doel.draw_circle(Vector2(x, y), r, _k(c))


func CS(x: float, y: float, r: float, c, dikte := 2.0) -> void:
	_doel.draw_arc(Vector2(x, y), r, 0, TAU, 32, _k(c), dikte)


func E(x: float, y: float, rx: float, ry: float, c) -> void:
	_doel.draw_colored_polygon(Teken.ellips(Vector2(x, y), Vector2(rx, ry), 24), _k(c))


func ES(x: float, y: float, rx: float, ry: float, c, dikte := 2.0) -> void:
	_doel.draw_polyline(Teken.gesloten(Teken.ellips(Vector2(x, y), Vector2(rx, ry), 24)), _k(c), dikte)


func A(x: float, y: float, r: float, a0: float, a1: float, c, dikte := 2.0) -> void:
	if a1 <= a0:
		a1 += TAU
	_doel.draw_arc(Vector2(x, y), r, a0, a1, 24, _k(c), dikte)


func AF(x: float, y: float, r: float, a0: float, a1: float, c) -> void:
	if a1 <= a0:
		a1 += TAU
	_doel.draw_colored_polygon(Teken.boog(Vector2(x, y), r, a0, a1, 16), _k(c))


func L(x1: float, y1: float, x2: float, y2: float, c, dikte := 2.0) -> void:
	_doel.draw_line(Vector2(x1, y1), Vector2(x2, y2), _k(c), dikte)


func groot(t: String, x: float, y: float, c, grootte: int) -> void:
	Teken.tekst(_doel, Vector2(x, y - grootte * 0.3), t, grootte, _k(c))


# ------------------------------------------------------------------ de kamer

## 2D: de hele kamer met jou erin en alle teksten.
func _teken() -> void:
	_doel = _kamer
	_teken_ruimte(true)
	_teken_speler_en_teksten()


## 3D: alleen de ruimte (vloer, meubels, muren) in het fotovel.
func _teken_vloer() -> void:
	if spel == null or spel.kamer == "":
		return
	_doel = _vloer
	_teken_ruimte(false)


## Vloer, meubels, trap, muren en prijskaartjes. `met_mensen`: ook de medegevangenen (alleen in 2D).
func _teken_ruimte(met_mensen: bool) -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	var r: Dictionary = spel.kamers[spel.kamer]
	var fl: Dictionary = spel.verdieping()
	var vd := spel.vd
	var stijl: String = fl.get("stijl", r.stijl)
	# vloer
	match stijl:
		"yard":
			R(0, 0, RW, RH, "#a8a29e")
			for y in range(0, int(RH), 60):
				for x in range(0, int(RW), 60):
					R(x + 2, y + 2, 56, 56, "#9a948f")
		"court":
			R(0, 0, RW, RH, "#c2703d")
			for x in range(0, int(RW), 40):
				R(x, 0, 20, RH, "#b4652f")
		"plank":
			R(0, 0, RW, RH, "#b98a5e" if vd == 2 else "#c98f55")
			for y in range(0, int(RH), 28):
				L(0, y, RW, y, "#a8723f")
				for x in range((y / 28 % 2) * 60, int(RW), 120):
					L(x, y, x, y + 28, "#a8723f")
		"rubber":
			R(0, 0, RW, RH, "#2f3542")
			for y in range(0, int(RH), 50):
				for x in range((y / 50 % 2) * 50, int(RW), 100):
					R(x, y, 50, 50, "#363c4a")
		"stone":
			for y in range(0, int(RH), 36):
				for x in range((y / 36 % 2) * 24, int(RW) + 48, 48):
					var rr := Rect2(x - 24, y, 46, 34).intersection(Rect2(0, 0, RW, RH))
					if rr.size.x > 0:
						_doel.draw_rect(rr, Color("#9ca3af") if fmod((x + y) / 12.0, 3.0) < 1.5 else Color("#a8afb8"))
		_:
			var c: Array = [["#e9eef2", "#d5dde4"], ["#f3e9f7", "#e4d5ec"], ["#eaf5e9", "#d5e8d3"]][mini(vd, 2)]
			for y in range(0, int(RH), 40):
				for x in range(0, int(RW), 40):
					R(x, y, 40, 40, c[0] if ((x + y) / 40) % 2 else c[1])
	var f := "_vloer_%s_%d" % [spel.kamer, vd]
	if has_method(f):
		call(f)
	if met_mensen:
		_teken_gevangenen()
	var slot: bool = r.get("op_slot", false)
	# trap
	if not slot and not r.get("geen_trap", false):
		var t := Spel.TRAP
		box(t.position.x, t.position.y, t.size.x, t.size.y, "#8a6a4a")
		for k in 6:
			R(t.position.x + 4, t.position.y + 6 + k * 15, t.size.x - 8, 6, "#6b4f33")
		label("Trap", t.position.x + t.size.x / 2, t.position.y - 10)
	# muren en uitgang
	var muur: String = r.muur
	R(0, 0, RW, 14, muur)
	R(0, 0, 14, RH, muur)
	R(RW - 14, 0, 14, RH, muur)
	if slot and vd == 1:
		R(0, RH - 14, RW, 14, muur)
	elif slot:
		R(0, RH - 14, RW, 14, muur)
		if not (spel.gevangenis != null and spel.gevangenis.open):
			for x in range(20, int(RW), 22):
				R(x, RH - 44, 6, 40, "#d1d5db")
		else:
			for x in range(20, int(RW / 2 - 50), 22):
				R(x, RH - 44, 6, 40, "#d1d5db")
			for x in range(int(RW / 2 + 60), int(RW), 22):
				R(x, RH - 44, 6, 40, "#d1d5db")
			R(RW / 2 - 50, RH - 44, 110, 44, "#7dff8a55")
			label("CELDEUR OPEN", RW / 2, RH - 22)
	elif vd == 0:
		R(0, RH - 14, RW / 2 - 40, 14, muur)
		R(RW / 2 + 40, RH - 14, RW / 2 - 40, 14, muur)
		R(RW / 2 - 40, RH - 30, 80, 30, "#7dff8a55")
		label("UITGANG", RW / 2, RH - 16)
	else:
		R(0, RH - 14, RW, 14, muur)
	if spel.kamer == "shop":
		for sp in fl.plekken:
			R(sp.p.x - 28, sp.p.y + 2, 56, 20, "#ffd23f")
			label("€%d" % Spel.GAD[sp.i].p, sp.p.x, sp.p.y + 12)


func _teken_speler_en_teksten() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	var r: Dictionary = spel.kamers[spel.kamer]
	var vd := spel.vd
	# speler
	var o: Dictionary = spel.outfit
	Teken.poppetje(_doel, spel.kpos, spel.khoek, spel.kloop, o, spel.voorraad.helm > 0 and o.helm, spel.voorraad.vest > 0 and o.vest, true)
	var hint := spel.kamer_hint()
	if hint != "":
		var w := ThemeDB.fallback_font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 24
		R(spel.kpos.x - w / 2, spel.kpos.y - 52, w, 28, "#000c")
		label(hint, spel.kpos.x, spel.kpos.y - 38, "#ffffff", 17)
	# naam van de verdieping
	var voor := {"home": "Thuis · ", "shop": "Winkel · ", "villa": "Villa Bram · ", "rhome": "Huis van Ronnie · ",
		"bank": "Turbo Bank · ", "burgle": "Inbraak · ", "fastfood": "", "winkelcentrum": ""}
	var titel: String = voor.get(spel.kamer, "") + spel.vd_naam()
	var tw := ThemeDB.fallback_font.get_string_size(titel, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 28
	R(RW / 2 - tw / 2, -44, tw, 32, "#000c")
	label(titel, RW / 2, -28, "#ffffff", 18)
	for k in r.floors.size():
		R(RW + 10, RH - 30 - k * 26, 16, 20, "#ffd23f" if k == vd else "#ffffff44")
	if spel.toast_t > 0:
		var w2 := ThemeDB.fallback_font.get_string_size(spel.toast, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 30
		R(RW / 2 - w2 / 2, RH + 12, w2, 36, "#000c")
		label(spel.toast, RW / 2, RH + 30, "#ffd23f", 20)
	if spel.kamer == "cabine" and spel.raam_kijken and spel.vlucht_t >= 0:
		_teken_raam(Rect2(RW / 2 - 200, 40, 400, 290))


## 3D: de teksten over het beeld heen (in schermcoördinaten).
func _teken_ui_3d() -> void:
	if spel == null or spel.kamer == "":
		return
	_doel = _ui
	var scherm := _ui.size
	var r: Dictionary = spel.kamers[spel.kamer]
	# "E: ..." boven je hoofd
	var hint := spel.kamer_hint()
	if hint != "" and _binnen_3d.is_voor_camera(spel.kpos):
		var p: Vector2 = _binnen_3d.naar_scherm(spel.kpos, 48)
		var w := ThemeDB.fallback_font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 24
		R(p.x - w / 2, p.y - 14, w, 28, "#000c")
		label(hint, p.x, p.y, "#ffffff", 17)
	# Namen van de medegevangenen
	if spel.vd == 1 and r.get("op_slot", false) and spel.gevangenis != null:
		for m in spel.gevangenen:
			if _binnen_3d.is_voor_camera(Vector2(m.x, m.y)):
				var p: Vector2 = _binnen_3d.naar_scherm(Vector2(m.x, m.y), 44)
				label(m.naam, p.x, p.y, "#ffffff", 13)
	# Naam van de verdieping, bovenin
	var voor := {"home": "Thuis · ", "shop": "Winkel · ", "villa": "Villa Bram · ", "rhome": "Huis van Ronnie · ",
		"bank": "Turbo Bank · ", "burgle": "Inbraak · ", "fastfood": "", "winkelcentrum": ""}
	var titel: String = voor.get(spel.kamer, "") + spel.vd_naam()
	var tw := ThemeDB.fallback_font.get_string_size(titel, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 28
	R(scherm.x / 2 - tw / 2, 60, tw, 32, "#000c")
	label(titel, scherm.x / 2, 76, "#ffffff", 18)
	# Verdiepingen (rechts) en meldingen (onderin)
	for k in r.floors.size():
		R(scherm.x - 40, scherm.y / 2 + 40 - k * 26, 16, 20, "#ffd23f" if k == spel.vd else "#ffffff44")
	if spel.toast_t > 0:
		var w2 := ThemeDB.fallback_font.get_string_size(spel.toast, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 30
		R(scherm.x / 2 - w2 / 2, scherm.y - 150, w2, 36, "#000c")
		label(spel.toast, scherm.x / 2, scherm.y - 132, "#ffd23f", 20)
	if spel.kamer == "cabine" and spel.raam_kijken and spel.vlucht_t >= 0:
		var maat := Vector2(minf(560, scherm.x - 80), minf(380, scherm.y - 260))
		_teken_raam(Rect2((scherm - maat) / 2 - Vector2(0, 30), maat))


func _teken_gevangenen() -> void:
	if spel.vd != 1 or not spel.kamers[spel.kamer].get("op_slot", false) or spel.gevangenis == null:
		return
	for m in spel.gevangenen:
		var o := {"shirt": m.kleur, "pants": "#2b2b3a", "hair": "#3a2a1a", "hat": "geen"}
		Teken.poppetje(_doel, Vector2(m.x, m.y), m.a, m.loop, o)
		label(m.naam, m.x, m.y - 18, "#ffffff", 11)
	if spel.kamer == "islecell" and spel.bal_houder < spel.gevangenen.size():
		var m: Dictionary = spel.gevangenen[spel.bal_houder]
		var b := absf(sin(Time.get_ticks_msec() / 120.0)) * 6
		C(m.x + 10, m.y + 8 - b, 6, "#ff8a1f")
		CS(m.x + 10, m.y + 8 - b, 6, "#1d0f05", 1.5)


# ------------------------------------------------------------------ meubels per verdieping

func _vloer_home_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(RW - 130, 16, 114, 70, "#e9eef2"); R(RW - 120, 60, 40, 5, "#9aa4ae"); label("Koelkast", RW - 73, 40)
	box(RW - 300, 16, 160, 50, "#b0805a"); R(RW - 280, 26, 50, 30, "#9aa4ae")
	for k in 2: C(RW - 195 + k * 34, 41, 11, "#333")
	label("Keuken", RW - 220, 82)
	E(320, RH - 160, 140, 60, "#ff7ab055")
	box(140, RH - 140, 170, 56, "#5aa58a"); R(150, RH - 132, 72, 40, "#4a8a72"); R(230, RH - 132, 72, 40, "#4a8a72"); label("Bank", 225, RH - 70)
	box(260, 150, 120, 80, "#8a5a3a"); C(300, 180, 10, "#ffd23f"); C(338, 198, 9, "#e8412c")
	box(RW - 90, RH - 170, 74, 110, "#2b2b3a"); R(RW - 80, RH - 160, 54, 90, "#3ff2ff"); label("Tv", RW - 53, RH - 46, "#fff")
	C(60, 60, 22, "#2f8a4a"); C(54, 54, 12, "#3fa95c")


func _vloer_home_1() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(16, 16, 150, 110, "#3f6fd6"); R(26, 24, 56, 94, "#fff"); R(90, 24, 68, 94, "#ffd23f")
	for k in 4: R(90, 32 + k * 22, 68, 4, "#e8b800")
	label("Bed", 91, 140)
	box(190, 16, 90, 44, "#a0703f"); R(234, 20, 2, 36, "#7a4f2a"); label("Kast", 235, 72)
	R(394, 0, RW - 394, RH, "#d9eef5")
	for x in range(394, int(RW), 30): L(x, 0, x, RH, "#b8d8e4")
	for y in range(0, int(RH), 30): L(394, y, RW, y, "#b8d8e4")
	R(380, 0, 14, 250, "#7a4b8f")
	box(RW - 110, 16, 94, 94, "#bfe3fa"); C(RW - 63, 40, 8, "#9aa4ae")
	for k in 6: R(RW - 80 + k * 7, 54 + (k % 2) * 8, 3, 10, "#4ab3e8")
	label("Douche", RW - 63, 124)
	box(RW - 200, 16, 50, 50, "#fff"); E(RW - 175, 46, 14, 12, "#e9eef2")
	box(RW - 100, 200, 84, 40, "#fff"); E(RW - 58, 220, 20, 10, "#bfe3fa"); label("Wastafel", RW - 58, 256)
	label("Badkamer", 510, 300, "#4a6a7a")


func _vloer_home_2() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	for x in range(0, int(RW), 80): R(x, 0, 8, RH, "#00000018")
	box(190, 16, 60, 56, "#6b7280"); R(198, 24, 44, 40, "#4b5563"); CS(220, 44, 9, "#ffd23f", 3); L(220, 44, 226, 38, "#ffd23f", 3); label("Kluis", 220, 84)
	box(RW - 120, 16, 90, 60, "#2b2b3a"); R(RW - 110, 24, 70, 30, "#ff3fd8"); C(RW - 95, 64, 5, "#ffe23f"); C(RW - 55, 64, 5, "#3ff2ff"); label("Spelcomputer", RW - 75, 90)
	for k in 5:
		var X := RW - 165 + (k % 3) * 48
		var Y := RH - 125 + (k / 3) * 52
		box(X, Y, 42, 44, "#d9a066"); R(X + 18, Y, 6, 44, "#f3d9a4")
	label("Oude dozen", RW - 95, RH - 8)
	box(300, 180, 40, 40, "#8a93b8"); C(320, 200, 12, "#1d1b4a"); L(320, 200, 350, 170, "#cfd6de", 6); label("Telescoop", 320, 232)


func _vloer_shop_0() -> void:
	var RW := Spel.RW
	box(220, 200, 160, 56, "#c9a06a")
	var kl := ["#e8412c", "#ffd23f", "#27ae60", "#f2994a", "#fff", "#8a5a3a"]
	for j in 6: C(236 + j * 26, 228, 9, kl[j])
	label("Boodschappen", 300, 190)
	box(RW - 200, 170, 184, 60, "#e8412c"); R(RW - 190, 180, 164, 10, "#fff"); C(RW - 108, 210, 14, "#ffb347"); R(RW - 122, 206, 28, 6, "#7a4a1a"); label("Snackbar", RW - 108, 246)
	box(30, 120, 60, 130, "#3d5a80"); R(40, 140, 40, 30, "#9aa4ae"); label("Kassa", 60, 264)
	R(96, 170, 16, 18, "#fff"); SR(96, 170, 16, 18, "#5a3a1a", 3); R(98, 172, 12, 5, "#6b3f22"); A(114, 179, 5, -1.5, 1.5, "#5a3a1a", 3); label("Koffie", 104, 158)
	E(60, 96, 10, 14, "#27ae60"); C(60, 96, 7, "#f1c27d")
	R(80, 56, 96, 28, "#fff"); label("Welkom!", 128, 70)
	var rek := [[160, 16], [300, 16], [440, 16]]
	for k in 3:
		box(rek[k][0], rek[k][1], 120, 40, "#c9a06a")
		for j in 5: R(rek[k][0] + 10 + j * 22, rek[k][1] + 8, 14, 24, ["#4ab3e8", "#e8412c", "#7dff8a"][k])
	label("Drinken", 360, 72)


func _vloer_shop_1() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	var cols := ["#4ab3e8", "#2b2b3a", "#c7cbd2", "#ff7ab0"]
	var namen := ["Waterballonnen", "Olie", "Rookbommen", "Lak"]
	var vakken := [[16, 16, 130, 60], [166, 16, 130, 60], [316, 16, 130, 60], [RW - 190, 16, 174, 60]]
	for k in 4:
		var v: Array = vakken[k]
		box(v[0], v[1], v[2], v[3], "#c9a06a")
		for j in 5:
			if k == 0: C(v[0] + 18 + j * 24, v[1] + 30, 9, cols[k])
			else: R(v[0] + 10 + j * 24, v[1] + 14, 16, 32, cols[k])
		label(namen[k], v[0] + v[2] / 2.0, v[1] + v[3] + 14)
	groot("GADGETS", RW / 2 + 60, RH / 2 + 40, "#ffd23f", 28)


func _vloer_shop_2() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(40, 16, 150, 50, "#c9a06a")
	for j in 4:
		var c: String = ["#e8412c", "#2f80ed", "#ffd23f", "#27ae60"][j]
		AF(62 + j * 36, 44, 12, PI, 0, c); R(50 + j * 36, 42, 24, 5, c)
	label("Helmen", 115, 78)
	box(250, 16, 150, 50, "#c9a06a")
	for j in 4: R(260 + j * 36, 24, 26, 32, "#ff8a1f"); R(260 + j * 36, 36, 26, 5, "#ffe066")
	label("Vesten", 325, 78)
	box(RW - 200, 16, 170, 60, "#c9a06a")
	for j in 3:
		var X := RW - 170 + j * 50
		AF(X, 46, 20, PI, 0, ["#e8412c", "#7dff8a", "#c77dff"][j])
		_doel.draw_polyline(PackedVector2Array([Vector2(X - 20, 46), Vector2(X, 62), Vector2(X + 20, 46)]), Teken.RAND, 2)
	label("Parachutes", RW - 115, 88)
	groot("VEILIG AVONTUUR", RW / 2 + 40, RH / 2 + 40, "#ffd23f", 24)


func _deur_rechts(kleur: String) -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	R(RW - 40, RH / 2 - 40, 26, 80, "#7dff8a55")
	for k in 4: R(RW - 38, RH / 2 - 36 + k * 20, 22, 4, kleur)
	label("Deur", RW - 62, RH / 2 - 52)


func _vloer_cell_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(20, 20, 160, 70, "#8a93b8"); R(28, 28, 50, 54, "#e9eef2"); label("Bed", 100, 104)
	box(RW - 200, 20, 60, 60, "#e9eef2"); E(RW - 170, 52, 16, 14, "#cfd6de")
	box(RW - 200, RH - 120, 90, 60, "#8a5a3a"); R(RW - 180, RH - 104, 30, 22, "#e8412c"); label("Tafel", RW - 155, RH - 48)
	_deur_rechts("#4b5563")


func _vloer_cell_1() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	ES(RW / 2, RH / 2 + 20, 220, 120, "#fff6", 4)
	box(RW / 2 - 30, 20, 60, 60, "#6b7280"); L(RW / 2 - 24, 40, RW / 2 + 24, 40, "#d1d5db", 6); label("Stang", RW / 2, 90)
	box(120, RH - 80, 140, 30, "#8a5a3a"); box(RW - 260, RH - 80, 140, 30, "#8a5a3a"); label("Bankjes", RW / 2, RH - 30)
	box(RW - 90, RH / 2 + 60, 60, 80, "#4b5563"); R(RW - 70, RH / 2 + 80, 20, 20, "#ffd23f"); label("Wachttoren", RW - 60, RH / 2 + 48)
	R(14, RH / 2 - 40, 26, 80, "#7dff8a55"); label("Deur", 52, RH / 2 - 52)


func _vloer_islecell_0() -> void:
	var RW := Spel.RW
	box(20, 20, 160, 70, "#6b7280"); R(28, 28, 50, 54, "#d1d5db"); label("Brits", 100, 104)
	box(RW - 200, 20, 60, 60, "#87ceeb")
	for k in 4: R(RW - 196 + k * 16, 20, 4, 60, "#374151")
	label("Raam", RW - 170, 92)
	box(260, 160, 120, 70, "#8a5a3a"); C(300, 190, 12, "#d9a066"); C(340, 195, 10, "#f3e3c4"); label("Eettafel", 320, 246)
	_deur_rechts("#374151")


func _vloer_islecell_1() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	SR(60, 30, RW - 120, RH - 60, "#ffffffcc", 4); L(60, RH / 2, RW - 60, RH / 2, "#ffffffcc", 4); CS(RW / 2, RH / 2, 50, "#ffffffcc", 4)
	A(RW / 2, 30, 90, 0, PI, "#ffffffcc", 4); A(RW / 2, RH - 30, 90, PI, TAU, "#ffffffcc", 4)
	for y in [44.0, RH - 44]:
		R(RW / 2 - 30, y - (30 if y < RH / 2 else -26), 60, 4, "#fff")
		CS(RW / 2, y + (10 if y < RH / 2 else -10), 12, "#e8412c", 4)
	box(RW - 80, 30, 60, 40, "#9ca3af"); C(RW - 50, 50, 8, "#4ab3e8"); label("Water", RW - 50, 82)
	R(14, RH / 2 - 40, 26, 80, "#7dff8a55"); label("Deur", 52, RH / 2 - 52)


func _ronnie(x: float, y: float) -> void:
	E(x, y, 7, 11, "#ff8a1f"); C(x, y - 1, 6, "#f1c27d"); AF(x - 1, y - 1, 5.5, PI / 2, PI * 1.5, "#111")


func _vloer_escape_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	for i in range(0, 40):
		var t0 := i / 40.0
		var t1 := (i + 0.5) / 40.0
		var omtrek := func(t: float) -> Vector2:
			var w := RW - 40
			var h := RH - 40
			var s := t * 2 * (w + h)
			if s < w: return Vector2(20 + s, 20)
			s -= w
			if s < h: return Vector2(20 + w, 20 + s)
			s -= h
			if s < w: return Vector2(20 + w - s, 20 + h)
			return Vector2(20, 20 + h - (s - w))
		_doel.draw_line(omtrek.call(t0), omtrek.call(t1), Color("#d1d5db"), 5)
	E(48, 48, 22, 16, "#1d0f05"); label("Gat in het hek", 90, 92)
	box(RW - 90, RH / 2 - 40, 60, 80, "#4b5563"); R(RW - 70, RH / 2 - 20, 20, 20, "#ffd23f"); label("Wachttoren", RW - 60, RH / 2 + 56)
	var sw := sin(Time.get_ticks_msec() / 900.0)
	var licht: PackedVector2Array = Teken.boog(Vector2(RW - 60, RH / 2), 320, PI + sw * 0.5 - 0.25, PI + sw * 0.5 + 0.25, 10)
	licht.append(Vector2(RW - 60, RH / 2))
	_doel.draw_colored_polygon(licht, Color("#fff3a055"))
	box(200, 60, 40, 40, "#9ca3af"); label("Kist", 220, 112)
	if spel.missie == null or spel.missie.st < 2:
		_ronnie(330, 200)
		label("Rappe Ronnie", 330, 178, "#fff")
	else:
		_ronnie(spel.kpos.x - 26, spel.kpos.y + 10)


func _vloer_villa_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	R(RW / 2 - 150, 20, 300, 150, "#7f1d1d55")
	box(RW / 2 - 110, 40, 220, 60, "#6b3f22"); R(RW / 2 - 60, 50, 40, 30, "#f3e3c4"); R(RW / 2 + 20, 52, 40, 26, "#111"); label("Bureau van Bram", RW / 2, 116)
	box(30, 30, 70, 90, "#4b5563"); CS(65, 75, 12, "#ffd23f", 3); label("Kluis", 65, 134)
	box(RW - 150, RH - 150, 130, 60, "#7f1d1d"); label("Leren bank", RW - 85, RH - 78)
	box(RW - 70, 30, 50, 50, "#e9eef2"); label("Bar", RW - 45, 92)
	R(RW / 2 - 80, RH - 120, 160, 40, "#ffd23f"); label("BRAM & CO", RW / 2, RH - 100, "#1d0f05", 18)


func _vloer_villa_1() -> void:
	box(20, 20, 170, 120, "#7c3aed"); R(30, 30, 50, 100, "#fff"); R(90, 30, 90, 100, "#ffd23f"); label("Groot bed", 105, 154)
	R(300, 170, 280, 140, "#4ab3e8"); SR(300, 170, 280, 140, "#fff", 6)
	for k in 6: R(320 + k * 42, 200 + sin(Time.get_ticks_msec() / 400.0 + k) * 6, 24, 4, "#ffffff66")
	label("Zwembad", 440, 326)


func _vloer_rhome_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(20, 20, 150, 100, "#ff8a1f"); R(28, 28, 50, 84, "#fff"); label("Bed", 95, 134)
	box(RW - 130, 16, 114, 70, "#e9eef2"); label("Koelkast", RW - 73, 40)
	box(220, RH - 140, 170, 56, "#5aa58a"); label("Bank", 305, RH - 70)
	box(RW - 90, RH - 170, 74, 110, "#2b2b3a"); R(RW - 80, RH - 160, 54, 90, "#ff3fd8"); label("Tv", RW - 53, RH - 46, "#fff")
	label("Eindelijk vrij en een eigen huis!", RW / 2, RH / 2, "#fff", 16)


func _vloer_rhome_1() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(RW - 200, 20, 180, 60, "#1f2937")
	for k in 3: R(RW - 190 + k * 58, 28, 48, 34, ["#ff3fd8", "#5df2ff", "#ffd23f"][k])
	label("Arcadekasten", RW - 110, 92)
	box(RW / 2 - 40, 20, 80, 30, "#fff"); ES(RW / 2, 52, 18, 7, "#ff6b1a", 4); label("Basket", RW / 2, 66)
	box(RW - 80, RH - 200, 60, 120, "#7c2d12"); C(RW - 50, RH - 140, 22, "#fef3c7"); C(RW - 50, RH - 140, 6, "#dc2626"); label("Darts", RW - 50, RH - 70)
	box(220, RH - 120, 140, 50, "#9333ea"); label("Zitzakken", 290, RH - 58)


func _vloer_rhome_2() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(RW - 170, 30, 120, 60, "#374151")
	for k in 4: R(RW - 160 + k * 28, 48, 18, 6, "#f97316")
	label("Barbecue", RW - 110, 104)
	box(RW / 2 - 60, RH / 2 - 30, 120, 60, "#f5f5f4"); R(RW / 2 - 52, RH / 2 - 22, 104, 44, "#38bdf8"); label("Ligbedden", RW / 2, RH / 2 + 48)
	box(40, 30, 60, 60, "#94a3b8"); R(64, 20, 12, 40, "#1e293b"); label("Telescoop", 70, 104)
	for p in [[RW - 40, RH - 60], [RW - 80, RH - 50], [220, 40]]: C(p[0], p[1], 16, "#22c55e")


func _vloer_burgle_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(20, 20, 150, 100, "#3f6fd6"); R(28, 28, 50, 84, "#fff")
	var slaapt := spel.donker() > 0.5
	C(52, 60, 10, "#f1c27d"); label("Zzz..." if slaapt else "Wakker!", 100, 134, "#1d0f05" if slaapt else "#e8412c")
	box(RW - 150, 20, 130, 50, "#a0703f"); label("Dressoir", RW - 85, 84)
	box(230, 180, 170, 70, "#8a5a3a"); label("Bureau", 315, 264)
	box(RW - 110, RH - 170, 80, 110, "#2b2b3a"); label("Kast", RW - 70, RH - 46, "#fff")
	for b in [[0, RW - 85, 40], [1, 315, 205], [2, RW - 70, RH - 140], [3, 190, 30]]:
		if b[0] < spel.buit.size() and not spel.buit[b[0]].gepakt:
			C(b[1], b[2], 7, "#ffd23f"); CS(b[1], b[2], 7, "#1d0f05", 2)


func _vloer_gym_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	var nu := Time.get_ticks_msec()
	R(30, 24, RW - 60, 14, "#cfe8ff55"); label("SPORTSCHOOL SPIERBAL", RW / 2, 33, "#ff9f1c")
	for k in 2:
		var x := 60 + k * 96
		box(x, 50, 84, 58, "#374151"); R(x + 8, 58, 68, 34, "#111827")
		for st in 6: R(x + 10 + fmod(nu / 30.0 + st * 12, 64), 60, 3, 30, "#9ca3af")
		R(x + 30, 96, 24, 8, "#5df2ff")
	label("Loopbanden", 150, 124, "#fff")
	box(RW - 250, 50, 200, 58, "#4b5563")
	for k in 5: R(RW - 236 + k * 38, 64, 8, 30, "#111"); R(RW - 240 + k * 38, 60, 16, 10, "#ff9f1c"); R(RW - 240 + k * 38, 88, 16, 10, "#ff9f1c")
	label("Gewichten", RW - 150, 124, "#fff")
	var sw := sin(nu / 60.0) * minf(1, spel.bokszak / 24.0) * 10
	L(RW / 2, 150, RW / 2 + sw, 180, "#d1d5db", 3)
	E(RW / 2 + sw, 200, 18, 26, "#b91c1c"); ES(RW / 2 + sw, 200, 18, 26, "#1d0f05", 2)
	label("Bokszak", RW / 2, 240, "#fff")
	box(RW - 64, RH - 190, 40, 64, "#e5e7eb"); R(RW - 58, RH - 186, 28, 26, "#5db7f2"); label("Water", RW - 44, RH - 112, "#fff")
	box(40, RH - 150, 120, 40, "#7c4a2a")
	R(RW / 2 - 110, RH - 172, 220, 52, "#000a")
	label("Snelheid " + "●".repeat(spel.fit.spd) + "○".repeat(Spel.FIT_MAX - spel.fit.spd), RW / 2, RH - 154, "#fff", 14)
	label("Kracht " + "●".repeat(spel.fit.str) + "○".repeat(Spel.FIT_MAX - spel.fit.str), RW / 2, RH - 132, "#fff", 14)
	label("Stamina " + "●".repeat(spel.fit.sta) + "○".repeat(Spel.FIT_MAX - spel.fit.sta), RW / 2, RH - 110, "#fff", 14)


func _vloer_rcshop_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	label("RC-VLIEGSHOP RUUD", RW / 2, 30, "#5df2ff")
	var t := Time.get_ticks_msec() / 1000.0
	for i in 3:
		var m: Dictionary = Spel.RCM[i]
		var x := 170 + i * 150 + sin(t + i) * 8
		var y := 36 + cos(t * 1.3 + i) * 3
		L(x, 0, x, y, "#0006", 1)
		Teken.vliegtuig(_doel, Vector2(x, y + 8), PI / 2 + sin(t + i) * 0.3, Color(m.c), 0, false, 0.35)
	box(RW / 2 - 160, 56, 320, 50, "#a16207"); R(RW / 2 - 150, 62, 300, 10, "#fde68a")
	C(RW / 2 + 120, 46, 13, "#0e7490"); C(RW / 2 + 120, 40, 8, "#f2c49b"); label("Ruud", RW / 2 + 150, 40, "#fff")
	for x in [40.0, RW - 110]:
		box(x, 150, 70, 170, "#bfe3fa", "#1e3a5f")
		for i in 3:
			Teken.vliegtuig(_doel, Vector2(x + 35, 186 + i * 50), -PI / 2, Color(Spel.RCM[i].c), 0, false, 0.3)
	R(RW / 2 - 130, RH - 180, 260, 40, "#000a")
	label("Je hebt nog geen RC-vliegtuig" if spel.rc_keuze < 0 else "Jouw vliegtuig: " + Spel.RCM[spel.rc_keuze].n, RW / 2, RH - 160, "#fff", 14)


func _vloer_winkelcentrum_0() -> void:
	var RW := Spel.RW
	var t := Time.get_ticks_msec() / 1000.0
	# Winkelpuien bovenaan: luifel, naam, ramen en een deur
	R(14, 14, RW - 28, 50, "#e5e7eb")
	var winkels := [[120, "WINKEL", "#d9a441"], [320, "RC RUUD", "#1e3a5f"], [520, "TURBO BURGER", "#e8412c"]]
	for w in winkels:
		var x: float = w[0]
		R(x - 90, 14, 180, 14, w[2])
		label(w[1], x, 22, "#ffffff", 11)
		R(x - 80, 32, 50, 26, "#bfe3fa")
		R(x + 30, 32, 50, 26, "#bfe3fa")
		R(x - 20, 30, 40, 34, "#3a3f47")
		for k in 6:  # gestreepte luifel
			R(x - 90 + k * 30, 58, 15, 6, w[2])
	# Fontein met spuitend water
	box(RW / 2 - 50, 190, 100, 80, "#cbd5e1")
	R(RW / 2 - 40, 200, 80, 60, "#4ab3e8")
	for k in 6:
		var a := t * 2.0 + k
		C(RW / 2 + cos(a) * 18, 230 + sin(a) * 12, 4, "#e0f2fe")
	C(RW / 2, 230, 7, "#ffffff")
	# Bankjes en planten
	for x in [110.0, RW - 200]:
		box(x, 250, 90, 26, "#8a5a3a")
		for k in 3:
			R(x + 6 + k * 28, 254, 22, 18, "#a0703f")
	for x in [30.0, RW - 70]:
		box(x, 120, 40, 40, "#c2410c")
		C(x + 20, 140, 16, "#27ae60")
		C(x + 14, 134, 8, "#4fae55")


func _vloer_fastfood_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	# Toonbank met een menubord erachter
	R(70, 14, 500, 26, "#1d0f05")
	label("BURGER €8 · PATAT €4 · SHAKE €5 · KINDERMENU €6", RW / 2, 27, "#ffd23f", 13)
	box(70, 40, 500, 60, "#e8412c")
	R(70, 40, 500, 10, "#ffd23f")
	for k in 4:
		var x := 140 + k * 120
		R(x - 20, 60, 40, 26, "#f3d9a4")
		C(x, 72, 9, ["#8a5a3a", "#ffd23f", "#ff7ab0", "#7dff8a"][k])
	# IJsmachine
	box(RW - 74, 130, 50, 60, "#e5e7eb")
	C(RW - 49, 152, 11, "#ffb3d9")
	C(RW - 49, 147, 6, "#fff")
	label("IJs", RW - 49, 202)
	# Ballenbak
	box(40, RH - 150, 200, 60, "#2f80ed")
	for k in 40:
		C(52 + fmod(k * 41.3, 176.0), RH - 140 + fmod(k * k * 13.7, 40.0), 6, ["#e8412c", "#ffd23f", "#27ae60", "#ff7ab0", "#fff"][k % 5])
	label("Ballenbak", 140, RH - 80)
	# Tafels met stoeltjes
	for p in [[380, 220], [480, 220], [380, 310], [480, 310]]:
		for kant in [-1, 1]:
			C(p[0] + 35 + kant * 22, p[1] + 22 + kant * 34, 10, "#ffd23f")
		box(p[0], p[1], 70, 44, "#f5f5f4")
		C(p[0] + 20, p[1] + 22, 7, "#8a5a3a")
		R(p[0] + 40, p[1] + 14, 12, 16, "#e8412c")


func _vloer_bank_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	box(40, 40, RW - 80, 50, "#a8a29e")
	for k in 4: R(70 + k * 130, 50, 90, 30, "#bfe3fa")
	label("Loketten", RW / 2, 104)
	box(RW - 120, RH / 2 - 60, 90, 120, "#6b7280"); CS(RW - 75, RH / 2, 30, "#ffd23f", 5)
	var m = spel.bank_missie()
	for k in 6:
		var a: float = k * PI / 3 + (m.crack / 10.0 if m != null else 0.0)
		L(RW - 75, RH / 2, RW - 75 + cos(a) * 26, RH / 2 + sin(a) * 26, "#ffd23f", 5)
	label("Kluis", RW - 75, RH / 2 + 78)
	if m != null and m.alarm and int(Time.get_ticks_msec() / 300.0) % 2:
		R(0, 0, RW, RH, "#ff303033")
	if m != null and not m.cracked and m.alarm:
		R(RW / 2 - 110, RH / 2 - 14, 220, 28, "#000c"); R(RW / 2 - 106, RH / 2 - 10, 212 * m.crack / 100.0, 20, "#7dff8a")
		label("Kraken: druk steeds op E", RW / 2, RH / 2 + 30, "#fff")


func _vloer_bank_1() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	R(0, 0, RW, RH, "#78716c")
	box(RW - 200, 40, 160, 40, "#a8a29e"); box(RW - 200, RH - 80, 160, 40, "#a8a29e")
	for k in 10: R(RW - 190 + k * 15, 48, 10, 24, "#ffd23f"); R(RW - 190 + k * 15, RH - 72, 10, 24, "#ffd23f")
	var m = spel.bank_missie()
	for k in 3:
		if m == null or not m.bags[k]:
			E(200 + k * 120, RH / 2 - 30, 22, 26, "#d6d3d1"); label("€", 200 + k * 120, RH / 2 - 26, "#14532d", 20)


# ------------------------------------------------------------------ luchthaven en vliegtuig

## De terminal: onderin (landzijde) de ticketbalie en het vertrekbord, in het midden de beveiliging
## met de bagageband en het poortje, bovenin (luchtzijde) de paspoortcontrole, taxfree en gate 1.
func _vloer_terminal_0() -> void:
	var RW := Spel.RW
	var t := Time.get_ticks_msec() / 1000.0
	# Grote ramen bovenin met het vliegtuig erachter
	R(26, 0, RW - 52, 22, "#9fd8ff")
	for x in range(60, int(RW) - 40, 80):
		R(x, 0, 4, 22, "#6b7280")
	E(RW / 2 + 40, 10, 120, 8, "#eef2f7"); R(RW / 2 - 10, 4, 12, 12, "#e8412c")
	# Luchtzijde: lichtere vloer
	R(26, 22, RW - 52, 148, "#dbe7f0")
	# Ticketbalie
	box(30, 260, 170, 40, "#2f80ed")
	R(40, 266, 150, 8, "#ffffff"); label("TICKETS", 115, 288, "#ffffff", 14)
	# Vertrekbord
	box(470, 270, 140, 26, "#111827")
	var regel := 0
	for i in Stad.LANDEN.size():
		if i != Stad.land:
			label("TA%d  %s" % [100 + i * 7, Stad.LANDEN[i].naam.to_upper()], 540, 280 + regel * 11, "#ffd23f", 9)
			regel += 1
	# Muur met beveiliging en poortje
	R(26, 170, 330, 16, "#4b5563"); R(440, 170, 174, 16, "#4b5563")
	box(256, 196, 94, 26, "#374151")
	for k in 6:  # bagageband
		R(262 + fmod(t * 30 + k * 16, 88), 202, 8, 14, "#6b7280")
	box(286, 188, 34, 18, "#9ca3af")   # scanner
	R(350, 150, 6, 50, "#9ca3af"); R(440, 150, 6, 50, "#9ca3af"); R(350, 146, 96, 6, "#9ca3af")
	if spel.controle < 1:
		R(358, 172, 80, 12, "#e8412c")
		for x in range(362, 436, 16):
			R(x, 172, 8, 12, "#ffffff")
	else:
		C(398, 160, 5, "#7dff8a")
	label("BEVEILIGING", 398, 222, "#1d0f05", 12)
	# Paspoortcontrole
	box(470, 100, 70, 34, "#1f3f8f"); label("PASPOORT", 505, 121, "#ffffff", 11)
	# Taxfree en bankjes
	box(40, 40, 150, 40, "#c026d3"); label("TAXFREE", 115, 64, "#ffffff", 14)
	box(220, 60, 110, 20, "#8a5a3a")
	for k in 4:
		R(224 + k * 27, 62, 22, 16, "#a0703f")
	# Doorgang naar de gates
	box(560, 30, 54, 30, "#2f80ed"); label("GATES →", 587, 49, "#ffffff", 11)
	R(614 - 40, 60, 40, 6, "#9ca3af")


## De gang met de gates: onderlangs een loopband naar rechts, bovenlangs de gates met
## wachtstoeltjes. Jouw gate knippert groen.
func _vloer_terminal_1() -> void:
	var RW := Spel.RW
	var t := Time.get_ticks_msec() / 1000.0
	# Grote ramen met vliegtuigen erachter
	R(26, 0, RW - 52, 26, "#9fd8ff")
	for g in 3:
		var gx: float = Spel.GATE_X[g]
		E(gx + 10, 12, 60, 7, "#eef2f7"); R(gx - 6, 6, 8, 10, "#e8412c")
	for x in range(60, int(RW) - 40, 80):
		R(x, 0, 4, 26, "#6b7280")
	# Tussenmuur
	R(26, 196, 484, 10, "#4b5563")
	# Loopband
	var lb := Spel.LOOPBAND
	box(lb.position.x, lb.position.y, lb.size.x, lb.size.y, "#374151")
	for k in 26:
		var x := lb.position.x + fposmod(k * 16 + t * 60, lb.size.x)
		R(x, lb.position.y + 6, 3, lb.size.y - 12, "#6b7280")
	for k in 4:
		label("→", lb.position.x + 50 + k * 100, lb.get_center().y + 5, "#ffd23f", 20)
	label("LOOPBAND", lb.get_center().x, lb.end.y + 16, "#1d0f05", 12)
	# Bordjes langs de gang
	box(530, 230, 80, 26, "#111827"); label("GATES 1-3 ↑", 570, 247, "#ffd23f", 11)
	# De gates
	for g in 3:
		var gx: float = Spel.GATE_X[g]
		var mijn: bool = g + 1 == spel.mijn_gate()
		var kleur := "#27ae60" if mijn and fmod(t, 1.0) < 0.6 else "#2f80ed"
		if spel.besturing_3d:
			R(gx - 26, 26, 52, 30, "#2f80ed")   # loper naar de poort (het bord hangt in 3D aan de muur)
		else:
			box(gx - 40, 26, 80, 26, kleur)
			label("GATE %d" % (g + 1), gx, 39, "#ffffff", 12)
			label(Stad.LANDEN[g].naam, gx, 50, "#ffd23f", 9)
	for b in [Rect2(70, 130, 120, 16), Rect2(270, 130, 120, 16), Rect2(470, 130, 100, 16)]:
		box(b.position.x, b.position.y, b.size.x, b.size.y, "#1f3f8f")
		for x in range(int(b.position.x) + 4, int(b.end.x) - 14, 20):
			R(x, b.position.y + 3, 16, 10, "#2f80ed")


## De slurf: een lange loopbrug met ramen, en aan het eind de deur van het vliegtuig.
func _vloer_terminal_2() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	var t := Time.get_ticks_msec() / 1000.0
	# Buiten: het platform met gele lijnen
	R(0, 0, RW, RH, "#5b6470")
	for x in range(0, int(RW), 60):
		R(x, 100, 30, 4, "#ffd23f")
		R(x + 30, 320, 30, 4, "#ffd23f")
	# Bagagekarretje dat voorbij rijdt
	var kx := fposmod(t * 40, RW + 100) - 60
	box(kx, 340, 40, 22, "#e8412c"); box(kx + 44, 344, 30, 16, "#9ca3af"); box(kx + 78, 344, 30, 16, "#9ca3af")
	# De neus van het vliegtuig rechts
	E(RW - 10, 210, 90, 150, "#eef2f7")
	R(RW - 40, 130, 6, 160, "#2f80ed")
	# De slurf zelf: wanden met ramen, geribbelde vloer
	R(0, 150, RW - 60, 122, "#c9d2dc")
	R(26, 160, RW - 86, 102, "#e5e7eb")
	for x in range(40, int(RW) - 80, 36):
		R(x, 160, 2, 102, "#d1d5db")
	for x in range(50, int(RW) - 90, 70):
		R(x, 150, 40, 10, "#9fd8ff")
		R(x, 262, 40, 10, "#9fd8ff")
	# Deur van het vliegtuig (in 3D staat hij rechtop in de muur, zie binnen_3d)
	if not spel.besturing_3d:
		box(RW - 60, 176, 34, 68, "#d1d5db"); R(RW - 56, 180, 26, 60, "#1f2937")
		label("INSTAPPEN", RW - 43, 168, "#1d0f05", 10)
	label("TURBO AIR · GATE %d" % spel.mijn_gate(), RW / 2 - 30, 140, "#ffffff", 14)


## De cabine van het vliegtuig: 3-4-3 stoelen, twee gangpaden, raampjes langs de kant.
## Op de bezette stoelen zitten medepassagiers; jouw stoel is geel.
func _vloer_cabine_0() -> void:
	var RW := Spel.RW
	var RH := Spel.RH
	var vliegen: bool = spel.vlucht_t >= 0
	R(0, 0, RW, RH, "#e5e7eb")
	for x in [154.0, 402.0]:  # blauwe loper in de gangpaden
		R(x + 4, 0, 74, RH, "#2f80ed")
		R(x + 8, 0, 66, RH, "#3b82f6")
	for rij in Spel.STOEL_RIJEN:
		var y: float = 40 + (rij - 10) * 70
		for kant in [4.0, RW - 22]:  # raampjes
			R(kant, y + 2, 18, 28, "#7dd3fc" if vliegen else "#cbd5e1")
			SR(kant, y + 2, 18, 28, "#6b7280", 2)
		label(str(rij), 200, y + 22, "#1e3a5f", 12)
	var haar := ["#3a2a1a", "#1d0f05", "#e6c27a", "#9ca3af", "#b45309"]
	var shirt := ["#e8412c", "#27ae60", "#ffd23f", "#9b51e0", "#f2994a", "#56ccf2"]
	for c in spel.alle_stoelen():
		var r: Rect2 = spel.stoel_rect(c)
		var mijn: bool = c == spel.stoel
		box(r.position.x, r.position.y, r.size.x, r.size.y, "#ffd23f" if mijn else "#1f3f8f")
		R(r.position.x + 4, r.position.y + 2, r.size.x - 8, 7, "#ffe680" if mijn else "#2f80ed")  # hoofdsteun
		if c in spel.bezet:
			var z: int = str(c).hash()
			C(r.get_center().x, r.get_center().y + 4, 11, shirt[absi(z) % shirt.size()])
			C(r.get_center().x, r.get_center().y - 2, 7, "#f2c9a0")
			C(r.get_center().x, r.get_center().y - 5, 7, haar[absi(z / 7) % haar.size()])
	if not vliegen:
		label(spel.stoel, spel.stoel_rect(spel.stoel).get_center().x, spel.stoel_rect(spel.stoel).end.y + 12, "#1d0f05", 12)
	else:
		var deel := float(spel.vlucht_t) / Spel.VLUCHT_DUUR
		R(RW / 2 - 150, RH - 30, 300, 16, "#000c")
		R(RW / 2 - 148, RH - 28, 296 * deel, 12, "#7dff8a")
		label("✈ " + Stad.LANDEN[maxi(spel.ticket, 0)].naam, RW / 2, RH - 36, "#1d0f05", 13)


## Het uitzicht uit het raampje tijdens de vlucht: opstijgen boven het land waar je vandaan komt,
## boven de wolken vliegen, en landen in het nieuwe land. `r` is het raam in schermcoördinaten.
func _teken_raam(r: Rect2) -> void:
	var deel := clampf(float(spel.vlucht_t) / Spel.VLUCHT_DUUR, 0, 1)
	var t := float(spel.vlucht_t)
	var nacht := spel.donker() > 0.5
	# Hoe hoog vliegen we (0 = op de grond, 1 = boven de wolken)?
	var hoog := smoothstep(0.0, 0.2, deel) * (1.0 - smoothstep(0.8, 1.0, deel))
	_doel.draw_rect(r.grow(16), Color("#cbd5e1"))   # de wand van het vliegtuig
	# Lucht: van boven donkerder naar de horizon lichter
	var boven := Color("#0b1530") if nacht else Color("#2f6fd6")
	var onder := Color("#26365e") if nacht else Color("#bfe3fa")
	for k in 12:
		var y := r.position.y + r.size.y * k / 12.0
		_doel.draw_rect(Rect2(r.position.x, y, r.size.x, r.size.y / 12.0 + 1), boven.lerp(onder, k / 11.0))
	if nacht:
		for k in 25:
			var sx := fmod(k * 97.3 + t * 0.05, r.size.x)
			_doel.draw_circle(r.position + Vector2(sx, fmod(k * 41.7, r.size.y * 0.5)), 1.2, Color(1, 1, 1, 0.8))
	else:
		_doel.draw_circle(r.position + Vector2(r.size.x * 0.8, r.size.y * 0.18), 16, Color("#fff3b0"))
	# Horizon: dichter bij de grond = hoger in het raam
	var horizon := r.position.y + r.size.y * lerpf(0.45, 0.62, hoog)
	var land := Stad.land if deel < 0.5 else maxi(spel.ticket, 0)
	var grond := r.end.y - horizon
	var snel := lerpf(6.0, 1.2, hoog)   # dichtbij de grond schuift alles sneller voorbij
	var schaal := lerpf(1.0, 0.25, hoog)
	match land:
		2:  # Palmeiland: turquoise zee, wit strand en palmen
			_doel.draw_rect(Rect2(r.position.x, horizon, r.size.x, grond), Color("#2ec4c4"))
			_doel.draw_rect(Rect2(r.position.x, horizon + grond * 0.45, r.size.x, grond * 0.55), Color("#f0d9a0"))
			for k in 8:
				var x := r.position.x + fposmod(k * 83.0 - t * snel, r.size.x + 40) - 20
				var py := horizon + grond * 0.6
				_doel.draw_line(Vector2(x, py), Vector2(x + 3, py - 26 * schaal), Color("#8a6a45"), 3)
				_doel.draw_circle(Vector2(x + 3, py - 26 * schaal), 10 * schaal, Color("#2f9a4a"))
		1:  # Megastad: hoge torens tegen de horizon
			_doel.draw_rect(Rect2(r.position.x, horizon, r.size.x, grond), Color("#6b7280"))
			for k in 14:
				var x := r.position.x + fposmod(k * 47.0 - t * snel * 0.6, r.size.x + 40) - 20
				var h := (60.0 + fmod(k * 53.0, 90.0)) * schaal
				_doel.draw_rect(Rect2(x, horizon - h, 30 * schaal + 8, h + 4), Color("#4a6a8a").lerp(Color("#8ab4d4"), fmod(k * 0.37, 1.0)))
				if nacht:
					for w in 4:
						_doel.draw_rect(Rect2(x + 4, horizon - h + 6 + w * 12 * schaal, 4, 3), Color("#ffe680"))
		_:  # Turbo Stad: gekleurde daken en groene parken
			_doel.draw_rect(Rect2(r.position.x, horizon, r.size.x, grond), Color("#5fb35a"))
			for k in 16:
				var x := r.position.x + fposmod(k * 41.0 - t * snel, r.size.x + 40) - 20
				var y := horizon + grond * (0.2 + fmod(k * 0.31, 0.7))
				_doel.draw_rect(Rect2(x, y, 26 * schaal + 4, 18 * schaal + 3), Color(Stad.BLOK_KLEUREN[k % Stad.BLOK_KLEUREN.size()]))
	# Wolken: onder ons als we hoog vliegen, anders erboven
	var wolk_y := lerpf(r.position.y + r.size.y * 0.2, horizon + grond * 0.3, hoog)
	var wolk_kleur := Color(0.75, 0.78, 0.85, 0.9) if nacht else Color(1, 1, 1, 0.95)
	for k in 7:
		var x := r.position.x + fposmod(k * 71.0 - t * 2.2, r.size.x + 120) - 60
		var y := wolk_y + fmod(k * 37.0, 50.0) * hoog
		_doel.draw_colored_polygon(Teken.ellips(Vector2(x, y), Vector2(46, 14), 16), wolk_kleur)
		_doel.draw_colored_polygon(Teken.ellips(Vector2(x + 22, y - 8), Vector2(26, 12), 16), wolk_kleur)
	# Boven de wolken: een dichte wolkenlaag onder ons
	if hoog > 0.6:
		var a := (hoog - 0.6) / 0.4
		_doel.draw_rect(Rect2(r.position.x, horizon + grond * 0.35, r.size.x, grond * 0.65), Color(wolk_kleur, 0.85 * a))
	# De vleugel (rechtsonder) met een knipperlichtje
	var v := r.end
	_doel.draw_colored_polygon(PackedVector2Array([v + Vector2(-r.size.x * 0.75, -r.size.y * 0.18), v + Vector2(-r.size.x * 0.2, -r.size.y * 0.3),
		v + Vector2(0, -r.size.y * 0.26), v + Vector2(0, 0), v + Vector2(-r.size.x * 0.65, 0)]), Color("#c9d2dc"))
	if int(t / 20) % 3 == 0:
		_doel.draw_circle(v + Vector2(-r.size.x * 0.2, -r.size.y * 0.29), 4, Color("#ff3030"))
	# Raamkozijn met ronde hoeken
	var kader := StyleBoxFlat.new()
	kader.draw_center = false
	kader.border_color = Color("#e5e7eb")
	kader.set_border_width_all(18)
	kader.set_corner_radius_all(48)
	kader.expand_margin_left = 6
	kader.expand_margin_right = 6
	kader.expand_margin_top = 6
	kader.expand_margin_bottom = 6
	_doel.draw_style_box(kader, r)
	Teken.tekst(_doel, Vector2(r.get_center().x, r.end.y + 34), "E: stoppen met kijken", 16, Color.WHITE)
