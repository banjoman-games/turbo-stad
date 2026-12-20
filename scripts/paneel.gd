extends CanvasLayer
## Alle vensters van het spel: kluis, kledingkast, garage, sportschool, RC-winkel,
## station, missies, race, personages, de grote kaart en de telefoon.
##
## In plaats van elk venster apart in de editor te bouwen, maken we de knoppen en
## teksten hier in code. Zo kunnen ze precies laten zien wat er in het spel gebeurt
## (hoeveel geld je hebt, welke auto's er in je garage staan, enzovoort).
## Zolang een venster open is, pauzeert main.gd het spel.

signal gesloten
signal actie(naam: String)   ## voor main: "startmenu" of "muziek" (uit het pauzemenu)

const KLEUR_ACHTER := Color("#13243a")

var spel: Spel
var soort := ""
var _doos: PanelContainer
var _inhoud: VBoxContainer
var _telefoon_scherm := "home"
var _typt := ""
var _gym = null         ## Dictionary tijdens het trainen
var _kaart_tex: ImageTexture
var _kaart_vlak: Control


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var achter := ColorRect.new()
	achter.color = Color(0.05, 0.1, 0.16, 0.8)
	achter.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(achter)
	var midden := CenterContainer.new()
	midden.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(midden)
	_doos = PanelContainer.new()
	midden.add_child(_doos)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_doos.add_child(scroll)
	_inhoud = VBoxContainer.new()
	_inhoud.add_theme_constant_override("separation", 8)
	_inhoud.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_inhoud)
	hide()


func open(nieuw: String) -> void:
	if nieuw == "sluiten":
		sluit()
		return
	if nieuw == "missie" and spel.volgende_missie() == null:
		spel.melding.emit("Je hebt alle missies gedaan. Je bent de koning van Turbo Stad!")
		return
	if nieuw in ["missie", "race", "garage"] and not Spel.thuisland():
		spel.melding.emit("Dat kan alleen thuis in Turbo Stad")
		return
	if nieuw == "personages" and (spel.kamer != "" or spel.gevangenis != null):
		spel.melding.emit("Wisselen kan alleen buiten")
		return
	soort = nieuw
	_telefoon_scherm = "home"
	_gym = null
	if soort == "telefoon":
		spel.telefoon_chat = ""
	show()
	_bouw()


func sluit() -> void:
	if not visible:
		return
	_ticket_land = -1
	if soort == "eigen_garage":
		spel.garage_nu = -1
	spel.telefoon_chat = ""
	_gym = null
	hide()
	soort = ""
	gesloten.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		sluit()
	elif _gym != null and event.is_action_pressed("turbo") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_gym_tik()


# ------------------------------------------------------------------ bouwstenen

func _wis() -> void:
	for c in _inhoud.get_children():
		_inhoud.remove_child(c)
		c.queue_free()


func _rand(kleur: Color, breedte := 460) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = KLEUR_ACHTER
	sb.border_color = kleur
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(22)
	sb.set_content_margin_all(18)
	_doos.add_theme_stylebox_override("panel", sb)
	_doos.custom_minimum_size = Vector2(breedte, 0)
	var scroll: ScrollContainer = _doos.get_child(0)
	scroll.custom_minimum_size.x = breedte - 40


func _titel(t: String, kleur: Color) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", kleur)
	_inhoud.add_child(l)


func _tekst(t: String, kleur := Color.WHITE, grootte := 16) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 380
	l.add_theme_font_size_override("font_size", grootte)
	l.add_theme_color_override("font_color", kleur)
	_inhoud.add_child(l)
	return l


func _knop(t: String, f: Callable, uit := false, kleur := Color("#2f80ed"), ouder: Control = null) -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = uit
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for staat in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = kleur.lightened(0.15) if staat == "hover" else (kleur.darkened(0.5) if staat == "disabled" else kleur)
		if staat == "focus":
			sb.draw_center = false
			sb.border_color = Color.WHITE
			sb.set_border_width_all(2)
		sb.set_corner_radius_all(12)
		sb.set_content_margin_all(8)
		b.add_theme_stylebox_override(staat, sb)
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(f)
	(ouder if ouder else _inhoud).add_child(b)
	return b


func _rij(naam: String, uitleg: String, knoptekst: String, f: Callable, uit := false) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var a := Label.new()
	a.text = naam
	a.add_theme_font_size_override("font_size", 18)
	v.add_child(a)
	var b := Label.new()
	b.text = uitleg
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = 250
	b.add_theme_font_size_override("font_size", 14)
	b.modulate = Color(1, 1, 1, 0.8)
	v.add_child(b)
	h.add_child(v)
	var k := _knop(knoptekst, f, uit, Color("#2f80ed"), h)
	k.size_flags_horizontal = Control.SIZE_SHRINK_END
	k.custom_minimum_size.x = 100
	_inhoud.add_child(h)


func _raster(kolommen: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = kolommen
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	_inhoud.add_child(g)
	return g


func _niveau(l: int, max_l: int) -> String:
	return "●".repeat(l) + "○".repeat(max_l - l)


func _focus_eerste() -> void:
	for c in _inhoud.find_children("*", "Button", true, false):
		if not c.disabled:
			(func(): if is_instance_valid(c) and c.is_inside_tree(): c.grab_focus()).call_deferred()
			return


func _bouw() -> void:
	_wis()
	call("_bouw_" + soort)
	_focus_eerste()
	_pas_hoogte_aan()


## Het venster is zo hoog als de inhoud (met een maximum, daarboven kun je scrollen).
## Even wachten tot de teksten zijn afgebroken, anders klopt de hoogte nog niet.
func _pas_hoogte_aan() -> void:
	var scroll: ScrollContainer = _doos.get_child(0)
	var max_h := mini(560, int(get_viewport().get_visible_rect().size.y) - 80)
	for i in 2:
		if not is_inside_tree():
			return   # het spel wordt net opnieuw geladen
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(_inhoud):
			return
		scroll.custom_minimum_size.y = minf(_inhoud.get_combined_minimum_size().y, max_h)


# ------------------------------------------------------------------ pauzemenu

var _toon_besturing := false

func _bouw_pauze() -> void:
	_rand(Color("#ffd23f"), 420)
	_titel("Pauze", Color("#ffd23f"))
	_tekst("Het spel staat stil. Wat wil je doen?", Color.WHITE, 16)
	_knop("▶  Verder spelen", sluit, false, Color("#27ae60"))
	_knop("🎮  Besturing verbergen" if _toon_besturing else "🎮  Besturing bekijken", func():
		_toon_besturing = not _toon_besturing
		_bouw(), false, Color("#2f80ed"))
	if _toon_besturing:
		_tekst("Pijltjes/WASD: rijden en lopen · Spatie: turbo/rennen\nE: uit-/instappen, iets doen · F: gadget · Q: ander gadget\n" +
			"Z/X: hoger/lager vliegen · R: beroven (in een winkel: overvallen)\nB: omkleden · C: personage · H: toeter · T: radio · M: muziek\n" +
			"K: kaart · P: telefoon · G: RC-vliegtuig · V: 2D/3D · Esc: pauze", Color(1, 1, 1, 0.85), 14)
	_knop("💾  Opslaan", func():
		spel.opslaan()
		spel.melding.emit("Opgeslagen!")
		sluit(), spel._over, Color("#2f80ed"))
	_knop("🎵  Muziek aan/uit", func(): actie.emit("muziek"), false, Color("#9b51e0"))
	_knop("🏠  Opslaan en naar het startmenu", func():
		sluit()
		actie.emit("startmenu"), false, Color("#d6203a"))


# ------------------------------------------------------------------ kluis

func _bouw_kluis() -> void:
	_rand(Color("#ffd23f"), 420)
	_titel("Kluis", Color("#ffd23f"))
	_tekst("Geld in de kluis ben je nooit kwijt, ook niet als je gepakt wordt of K.O. gaat.")
	_tekst("Op zak: €%d     In de kluis: €%d" % [spel.geld, spel.kluis], Color.WHITE, 20)
	var g := _raster(2)
	_knop("€50 erin", func(): _kluis(mini(50, spel.geld)), spel.geld <= 0, Color("#2f80ed"), g)
	_knop("€50 eruit", func(): _kluis(-mini(50, spel.kluis)), spel.kluis <= 0, Color("#2f80ed"), g)
	_knop("Alles erin", func(): _kluis(spel.geld), spel.geld <= 0, Color("#2f80ed"), g)
	_knop("Alles eruit", func(): _kluis(-spel.kluis), spel.kluis <= 0, Color("#2f80ed"), g)
	_knop("Kluis dicht", sluit, false, Color("#d6203a"))


func _kluis(n: int) -> void:
	spel.kluis_zet(n)
	_bouw()


# ------------------------------------------------------------------ kledingkast

func _bouw_kast() -> void:
	_rand(Color("#ff7ab0"), 480)
	_titel("Kledingkast", Color("#ff7ab0"))
	var o: Dictionary = spel.outfit
	for rij in [["Shirt", "shirt", ["#e8412c", "#2f80ed", "#27ae60", "#ffd23f", "#9b51e0", "#ff7ab0", "#111827", "#ffffff"]],
			["Broek", "pants", ["#2b2b3a", "#1f3f8f", "#6b3f22", "#4b5563", "#e5e7eb", "#14532d"]],
			["Haar", "hair", ["#5a3a1a", "#111", "#d9a441", "#c2410c", "#9ca3af", "#7c3aed"]]]:
		_tekst(rij[0], Color("#ff7ab0"))
		var g := _raster(8)
		for c in rij[2]:
			var k: String = rij[1]
			var b := _knop("✓" if Color(o[k]) == Color(c) else " ", func():
				o[k] = c
				_bouw(), false, Color(c), g)
			b.custom_minimum_size = Vector2(40, 40)
			b.add_theme_color_override("font_color", Color.BLACK if Color(c).get_luminance() > 0.5 else Color.WHITE)
	_tekst("Hoofddeksel", Color("#ff7ab0"))
	var h := _raster(4)
	for hoed in ["geen", "pet", "muts", "hoed"]:
		_knop(hoed.capitalize(), func():
			o.hat = hoed
			_bouw(), false, Color("#ffd23f") if o.hat == hoed else Color("#2f80ed"), h)
	_tekst("Bescherming", Color("#ff7ab0"))
	for b in [["helm", "Helm"], ["vest", "Beschermvest"]]:
		var k: String = b[0]
		if spel.voorraad[k] > 0:
			_knop("%s: %s" % [b[1], "aan (klik om in de kast te leggen)" if o[k] else "in de kast (klik om aan te doen)"], func():
				o[k] = not o[k]
				_bouw(), false, Color("#2f80ed") if o[k] else Color("#555555"))
		else:
			_tekst("%s: nog niet gekocht (winkel, 2e verdieping)" % b[1], Color(1, 1, 1, 0.7))
	_tekst("Rugtas: bewaar outfits om snel te wisselen (toets B)", Color("#ff7ab0"))
	for i in 3:
		var r = spel.rugtas[i]
		_knop("Vak %d: %s" % [i + 1, spel.outfit_naam(r) + " (vervangen)" if r != null else "leeg (opslaan)"], func():
			spel.rugtas[i] = o.duplicate()
			spel.zeg("Outfit in je rugtas gestopt!")
			_bouw())
	_knop("Klaar", sluit, false, Color("#d6203a"))


# ------------------------------------------------------------------ garage (upgrades)

func _bouw_garage() -> void:
	_rand(Color("#5df2ff"), 480)
	_titel("Garage", Color("#5df2ff"))
	_tekst("Maak je auto sneller en sterker. Je hebt €%d." % spel.geld)
	var rep := spel.reparatie_prijs()
	_rij("Repareren — €%d" % rep, "Schade aan je auto: %d%%." % roundi(100 - spel.auto_hp), "Maak",
		func():
			spel.repareer()
			_bouw(), spel.auto_hp >= 100 or spel.geld < rep)
	for i in Spel.UPS.size():
		var u: Dictionary = Spel.UPS[i]
		var l: int = spel.upgrades[u.k]
		_rij("%s %s%s" % [u.n, _niveau(l, 3), " — €%d" % u.p[l] if l < 3 else " — max!"], u.d, "Koop" if l < 3 else "Klaar",
			func():
				spel.koop_upgrade(i)
				_bouw(), l >= 3 or spel.geld < u.p[mini(l, 2)])
	_knop("Wegrijden", sluit, false, Color("#d6203a"))


func _bouw_eigen_garage() -> void:
	var g: Dictionary = spel.garages[spel.garage_nu]
	_rand(Color("#7dff8a"), 420)
	_titel(g.n.capitalize(), Color("#7dff8a"))
	if g.autos.is_empty():
		_tekst("Je garage is nog leeg. Rij met een auto naar binnen om hem hier te bewaren.")
	for k in g.autos.size():
		var c: Dictionary = g.autos[k]
		var b := _knop("%s · %d%% heel · eruit halen" % [Spel.TYPE_NAMEN.get(c.type, "Auto"), roundi(c.hp)], func():
			spel.haal_uit_garage(k)
			sluit(), false, Color("#1f2937"))
		b.icon = _kleurblokje(Color(c.kleur))
	_knop("Sluiten", sluit, false, Color("#d6203a"))


func _kleurblokje(c: Color) -> ImageTexture:
	var img := Image.create_empty(26, 16, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ sportschool

func _gym_prijs(l: int) -> int:
	return 40 + l * 40


func _bouw_gym() -> void:
	_rand(Color("#ff9f1c"), 460)
	_titel("Sportschool Spierbal", Color("#ff9f1c"))
	if _gym != null:
		var k: String = _gym.k
		_tekst("Rennen op de loopband!" if k == "spd" else "Gewichten tillen!", Color.WHITE, 20)
		_tekst("Druk zo snel je kan op SPATIE of klik op de knop. Vul de balk voordat de tijd op is!")
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 28)
		bar.show_percentage = false
		bar.value = _gym.v
		var vul := StyleBoxFlat.new()
		vul.bg_color = Color("#ff9f1c")
		vul.set_corner_radius_all(12)
		bar.add_theme_stylebox_override("fill", vul)
		_inhoud.add_child(bar)
		_gym.balk = bar
		_gym.tijd = _tekst("Tijd: %.1f s" % _gym.t, Color.WHITE, 18)
		var tik := _knop("TIK!", _gym_tik, false, Color("#ff9f1c"))
		tik.custom_minimum_size.y = 72
		tik.add_theme_font_size_override("font_size", 26)
		tik.add_theme_color_override("font_color", KLEUR_ACHTER)
		tik.focus_mode = Control.FOCUS_NONE
		return
	var moe := spel.energie < 15
	_tekst("Train hard en word sneller en sterker! Je hebt €%d." % spel.geld)
	for r in [["spd", "Loopband (sneller)", "Je loopt en rent sneller als poppetje."],
			["str", "Gewichten (sterker)", "Je krijgt minder schade en je buit bij beroven wordt groter."]]:
		var k: String = r[0]
		var l: int = spel.fit[k]
		_rij("%s %s" % [r[1], _niveau(l, Spel.FIT_MAX)], r[2], "Max!" if l >= Spel.FIT_MAX else "€%d" % _gym_prijs(l),
			func(): _start_training(k), l >= Spel.FIT_MAX or spel.geld < _gym_prijs(l) or moe)
	_tekst("Stamina %s: die krijg je door te eten. Hoe meer stamina, hoe langer je kunt rennen." % _niveau(spel.fit.sta, Spel.FIT_MAX), Color("#ffd23f"))
	if moe:
		_tekst("Je bent te moe om te trainen. Ga eerst slapen!", Color("#ff8a8a"))
	else:
		_tekst("Trainen kost wat energie.", Color(1, 1, 1, 0.8))
	_knop("Weggaan", sluit, false, Color("#d6203a"))


func _start_training(k: String) -> void:
	var p := _gym_prijs(spel.fit[k])
	if spel.geld < p or spel.fit[k] >= Spel.FIT_MAX:
		return
	spel.geld -= p
	_gym = {"k": k, "v": 0.0, "t": 6.0, "nodig": spel.fit[k] + 1, "klaar": false, "elke": 0.0}
	_bouw()


func _gym_tik() -> void:
	if _gym == null or _gym.klaar:
		return
	_gym.v += 9
	if _gym.v >= 100:
		_einde_training(true)


func _einde_training(gelukt: bool) -> void:
	var k: String = _gym.k
	_gym = null
	spel.energie = maxf(0, spel.energie - 12)
	if gelukt:
		spel.fit[k] += 1
		spel.opslaan()
	_wis()
	_titel("Sportschool Spierbal", Color("#ff9f1c"))
	_tekst(("Je bent sneller geworden!" if k == "spd" else "Je bent sterker geworden!") if gelukt else "Net niet! Probeer het nog eens.",
		Color("#7dff8a") if gelukt else Color("#ff8a8a"), 24)
	_tekst("Nieuw niveau: " + _niveau(spel.fit[k], Spel.FIT_MAX) if gelukt else "Het geld en een beetje energie ben je wel kwijt.")
	_knop("Verder trainen", _bouw)
	_focus_eerste()


func _process(delta: float) -> void:
	if not visible:
		return
	if _gym != null and not _gym.klaar:
		_gym.elke += delta
		while _gym != null and _gym.elke >= 0.1:
			_gym.elke -= 0.1
			_gym.t -= 0.1
			_gym.v = maxf(0, _gym.v - (0.6 + _gym.nodig * 0.25))
			if _gym.v >= 100:
				_einde_training(true)
			elif _gym.t <= 0:
				_einde_training(false)
		if _gym != null and is_instance_valid(_gym.get("balk")):
			_gym.balk.value = minf(100, _gym.v)
			_gym.tijd.text = "Tijd: %.1f s" % maxf(0, _gym.t)
	if soort == "kaart" and is_instance_valid(_kaart_vlak):
		_kaart_vlak.queue_redraw()


# ------------------------------------------------------------------ RC-winkel

func _bouw_rc() -> void:
	_rand(Color("#5df2ff"), 480)
	_titel("RC-vliegshop Ruud", Color("#5df2ff"))
	_tekst("Koop een RC-vliegtuig en vlieg ermee met G. Je hebt €%d." % spel.geld)
	for i in Spel.RCM.size():
		var m: Dictionary = Spel.RCM[i]
		if spel.rc_bezit[i]:
			_rij("✈ " + m.n, "%s Batterij: %d s." % [m.d, m.bat], "Gekozen" if spel.rc_keuze == i else "Kies",
				func():
					spel.rc_keuze = i
					_bouw(), spel.rc_keuze == i)
		else:
			_rij("✈ " + m.n, "%s Batterij: %d s." % [m.d, m.bat], "€%d" % m.p,
				func():
					spel.koop_rc(i)
					_bouw(), spel.geld < m.p)
	var vandaag := spel.rc_dag == spel.dag()
	_rij("RC-uitdaging", "Vlieg door 5 ringen voordat je batterij leeg is. Beloning €60, één keer per dag.", "Morgen weer" if vandaag else "Start",
		func():
			sluit()
			spel.ga_naar_buiten()
			spel.rc_start(true), spel.rc_keuze < 0 or vandaag)
	_knop("Weggaan", sluit, false, Color("#d6203a"))


# ------------------------------------------------------------------ station

func _bouw_station() -> void:
	var st: Dictionary = spel.stations[spel.station_nu]
	_rand(Color("#ff5dd2"), 440)
	_titel("Loket station " + st.n, Color("#ff5dd2"))
	_tekst("Waar wil je heen? Een kaartje kost €%d. Je hebt €%d. Daarna de trap op naar het perron!" % [Spel.KAARTJE, spel.geld])
	for j in spel.stations.size():
		if j != spel.station_nu:
			_knop("Naar " + spel.stations[j].n, func():
				sluit()
				spel.koop_kaartje(j), spel.geld < Spel.KAARTJE, Color("#ff5dd2"))
	_knop("Niet nu", sluit, false, Color("#d6203a"))


# ------------------------------------------------------------------ missie en race

func _bouw_missie() -> void:
	var M: Dictionary = spel.volgende_missie()
	_rand(Color("#c77dff"), 460)
	_tekst("Missie %d van %d" % [spel.missies_klaar + 1, spel.MIS.size()], Color("#c77dff"))
	_titel(M.n, Color.WHITE)
	_tekst(M.d, Color.WHITE, 17)
	_tekst("Beloning: €%d  ·  Tijd: %d seconden" % [M.r, M.lim], Color("#7dff8a"))
	var g := _raster(2)
	_knop("Start!", func():
		sluit()
		spel.start_missie(), false, Color("#2f80ed"), g)
	_knop("Later", sluit, false, Color("#d6203a"), g)


func _bouw_landmissie() -> void:
	_rand(Color("#c77dff"), 460)
	_titel("Klussen in " + Stad.LANDEN[Stad.land].naam, Color("#c77dff"))
	_tekst("Verdien hier geld. Elke klus kun je zo vaak doen als je wilt." + (
		" ⭐ = speciaal voor %s!" % spel.namen[spel.personage] if spel.personage == Spel.HUIS_LAND.find(Stad.land) else ""), Color.WHITE, 15)
	var lijst: Array = spel.LAND_MIS.get(Stad.land, [])
	for i in lijst.size():
		var M: Dictionary = lijst[i]
		var voor: int = M.get("voor", -1)
		if voor >= 0 and voor != spel.personage:
			continue   # een klus voor een ander personage
		_rij(("⭐ " if voor >= 0 else "") + M.n, M.d + " (%d sec)" % M.lim, "€%d" % M.r, func():
			sluit()
			spel.start_land_missie(i))
	_knop("Sluiten", sluit, false, Color("#d6203a"))


var _ticket_land := -1   ## gekozen bestemming; dan laat het venster de stoelen zien


func _bouw_tickets() -> void:
	if _ticket_land >= 0:
		_bouw_stoelkeuze()
		return
	_rand(Color("#2f80ed"), 460)
	_titel("Turbo Air", Color("#2f80ed"))
	_tekst("Waar wil je heen? Je hebt €%d." % spel.geld, Color.WHITE, 16)
	if spel.ticket >= 0:
		_tekst("Je hebt al een ticket naar %s. Ga door de beveiliging!" % Stad.LANDEN[spel.ticket].naam, Color("#7dff8a"))
	for i in Stad.LANDEN.size():
		if i == Stad.land:
			continue
		var l: Dictionary = Stad.LANDEN[i]
		_rij(("✈ " if i != 0 else "🏠 ") + l.naam, l.uitleg, "€%d" % l.prijs, func():
			_ticket_land = i
			spel.maak_bezet()
			_bouw(), spel.geld < l.prijs or spel.ticket == i)
	_knop("Sluiten", sluit, false, Color("#d6203a"))


## Stoel kiezen: een plattegrond van de cabine. Blauw = bij het raam, grijs = bezet.
func _bouw_stoelkeuze() -> void:
	_rand(Color("#2f80ed"), 620)
	_titel("Kies je stoel", Color("#2f80ed"))
	_tekst("Vlucht naar %s. Blauwe stoelen (A en K) zitten bij het raam: daar kun je naar buiten kijken!" % Stad.LANDEN[_ticket_land].naam, Color.WHITE, 15)
	var g := _raster(12)
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	for rij in Spel.STOEL_RIJEN:
		for k in Spel.STOEL_LETTERS.size():
			if k == 3 or k == 7:  # gangpad
				var gang := Control.new()
				gang.custom_minimum_size = Vector2(14, 0)
				g.add_child(gang)
			var code := "%d%s" % [rij, Spel.STOEL_LETTERS[k]]
			var vol: bool = code in spel.bezet
			var raam := Spel.is_raamstoel(code)
			var b := _knop("✕" if vol else code, func():
				spel.koop_ticket(_ticket_land, code)
				_ticket_land = -1
				sluit(), vol, Color("#2f80ed") if raam else Color("#6b7280"), g)
			b.custom_minimum_size = Vector2(44, 34)
			b.add_theme_font_size_override("font_size", 13)
	_knop("Terug", func():
		_ticket_land = -1
		_bouw(), false, Color("#d6203a"))


func _bouw_race() -> void:
	_rand(Color("#ff8a1f"), 440)
	_titel("Turbo Circuit", Color("#ff8a1f"))
	_tekst("Race 3 rondes over het circuit tegen 4 coureurs. Elke coureur heeft zijn eigen snelheid en rijstijl. Blijf op het asfalt: op het gras ga je langzaam!")
	_tekst("1e: €400   2e: €150   3e: €60   4e: €20", Color.WHITE, 17)
	_tekst("Tip: een sportauto is sneller dan een vrachtwagen!", Color(1, 1, 1, 0.8), 15)
	var g := _raster(2)
	_knop("Racen!", func():
		sluit()
		spel.start_race(), false, Color("#ff8a1f"), g)
	_knop("Later", sluit, false, Color("#d6203a"), g)


# ------------------------------------------------------------------ personages

func _bouw_personages() -> void:
	_rand(Color("#ffd23f"), 540)
	_titel("Wissel van personage", Color("#ffd23f"))
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = "Jouw naam:"
	h.add_child(l)
	var invoer := LineEdit.new()
	invoer.max_length = 16
	invoer.text = spel.namen[0]
	invoer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(invoer)
	var opslaan := func(_t = ""):
		var v := invoer.text.strip_edges().substr(0, 16)
		spel.namen[0] = v if v != "" else "Jij"
		spel.melding.emit("Hallo %s!" % spel.namen[0])
		spel.opslaan()
		_bouw()
	invoer.text_submitted.connect(opslaan)
	_inhoud.add_child(h)
	_knop("Naam opslaan", opslaan)
	var g := _raster(3)
	for i in 3:
		var vrij := spel.personage_vrij(i)
		var o = spel.outfit if i == spel.personage else (spel.personages[i].out if spel.personages[i].out != null else spel.outfit)
		var onder := "Nu aan het spelen" if i == spel.personage else ("Klik om te wisselen" if vrij else ("Speel vrij in missie 1" if i == 1 else "Speel vrij na missie 4"))
		var b := _knop("%s\n%s" % [spel.namen[i] if vrij else "???", onder], func():
			sluit()
			spel.wissel_personage(i), not vrij or i == spel.personage, Color(o.shirt).darkened(0.3) if vrij else Color("#555555"), g)
		b.custom_minimum_size = Vector2(150, 90)
	_knop("Sluiten", sluit, false, Color("#d6203a"))


# ------------------------------------------------------------------ grote kaart

func _bouw_kaart() -> void:
	_rand(Color("#c77dff"), 600)
	_titel("Kaart van Turbo Stad", Color("#c77dff"))
	_tekst("Klik op de kaart om een bestemming te kiezen.", Color.WHITE, 15)
	if _kaart_tex == null:
		var kleuren := {Stad.WEG: Color("#59606b"), Stad.STOEP: Color("#9a958a"), Stad.GEBOUW: Color("#2b3a4c"),
			Stad.PARK: Color("#5fb35a"), Stad.VLIEGVELD: Color("#7a8088"), Stad.CIRCUIT: Color("#4f9a4a"), Stad.HEK: Color("#d1d5db")}
		var img := Image.create_empty(Stad.NX, Stad.NY, false, Image.FORMAT_RGB8)
		for y in Stad.NY:
			for x in Stad.NX:
				img.set_pixel(x, y, kleuren.get(spel.stad.tegel(x, y), Color("#1f6fa8")))
		_kaart_tex = ImageTexture.create_from_image(img)
	_kaart_vlak = Control.new()
	var maat := mini(400, int(get_viewport().get_visible_rect().size.y) - 260)
	_kaart_vlak.custom_minimum_size = Vector2(maat * Stad.NX / float(Stad.NY), maat)
	_kaart_vlak.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_kaart_vlak.mouse_default_cursor_shape = Control.CURSOR_CROSS
	_kaart_vlak.draw.connect(_teken_kaart)
	_kaart_vlak.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			spel.kies_bestemming(e.position / _kaart_vlak.size * Vector2(Stad.NX, Stad.NY) * Stad.T)
			_bouw())
	_inhoud.add_child(_kaart_vlak)
	var g := HBoxContainer.new()
	_inhoud.add_child(g)
	_knop("Auto-rijden uit" if spel.auto_rijden else "Auto-rijden", func():
		if spel.auto_rijden:
			spel.stop_auto_rijden("Auto-rijden uit")
			_bouw()
		elif spel.bestemming != null:
			sluit()
			spel.start_auto_rijden(), spel.bestemming == null and not spel.auto_rijden, Color("#25a35a"), g)
	_knop("Wis bestemming", func():
		spel.wis_bestemming()
		_bouw(), false, Color("#2f80ed"), g)
	_knop("Sluiten", sluit, false, Color("#d6203a"), g)


func _teken_kaart() -> void:
	var c := _kaart_vlak
	var s := c.size
	var naar := func(p: Vector2) -> Vector2: return p / (Vector2(Stad.NX, Stad.NY) * Stad.T) * s
	c.draw_texture_rect(_kaart_tex, Rect2(Vector2.ZERO, s), false)
	var plekken := [[Spel.THUIS, "#7dff8a", "Thuis"], [Spel.WINKEL, "#ffd23f", "Winkelcentrum"], [Spel.ZIEKENHUIS, "#ff4d5e", "Ziekenhuis"],
		[Spel.GARAGE, "#5df2ff", "Garage"], [Spel.DEPOT, "#ff8a1f", "Depot"],
		[Spel.BANK, "#7dff8a", "Bank"], [Spel.GYM, "#ff9f1c", "Gym"], [Spel.RACE_START, "#ff8a1f", "Circuit"],
		[Spel.TERMINAL, "#ffffff", "Luchthaven"], [Spel.GEVANGENIS_DEUR, "#9ca3af", "Gevangenis"]]
	if not Spel.thuisland():
		plekken = [[Spel.TERMINAL, "#ffffff", "Luchthaven"], [Spel.LAND_BORD, "#c77dff", "Klussen"], [Spel.DEPOT, "#ff8a1f", "Depot"],
			[Spel.WINKEL, "#ffd23f", "Winkelcentrum"], [Spel.GYM, "#ff9f1c", "Gym"], [Spel.ZIEKENHUIS, "#ff4d5e", "Ziekenhuis"],
			[Spel.GEVANGENIS_DEUR, "#9ca3af", "Gevangenis"]]
	if Stad.land == Stad.VILLA_LAND:
		plekken.append([Spel.VILLA, "#c77dff", "Villa Bram"])
	if Stad.land == Stad.RHUIS_LAND:
		plekken.append([Spel.RHUIS, "#ff8a1f", "Huis van Ronnie"])
	var font := ThemeDB.fallback_font
	for st in spel.stations:
		c.draw_circle(naar.call(st.pos), 4, Color("#ff5dd2"))
	for p in plekken:
		var q: Vector2 = naar.call(p[0])
		c.draw_circle(q, 5, Color(p[1]))
		c.draw_string(font, q + Vector2(7, 4), p[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if spel.route.size() > 1:
		var lijn := PackedVector2Array()
		for p in spel.route:
			lijn.append(naar.call(p))
		c.draw_polyline(lijn, Color("#ffd23f"), 3)
	if spel.bestemming != null:
		c.draw_circle(naar.call(spel.bestemming), 6, Color("#e8412c"))
	var ik: Vector2 = naar.call(spel.pos)
	c.draw_set_transform(ik, spel.hoek)
	var pijl := PackedVector2Array([Vector2(9, 0), Vector2(-6, -6), Vector2(-6, 6)])
	c.draw_colored_polygon(pijl, Color("#e8412c"))
	c.draw_polyline(pijl + PackedVector2Array([pijl[0]]), Color.WHITE, 2)
	c.draw_set_transform(Vector2.ZERO, 0)


# ------------------------------------------------------------------ telefoon

func _bouw_telefoon() -> void:
	_rand(Color("#333333"), 380)
	var kop := _tekst("%s                Turbo Mobiel ▮▮▮" % spel.klok_tekst(), Color.WHITE, 14)
	kop.custom_minimum_size.x = 300
	match _telefoon_scherm:
		"home":
			_tekst(spel.klok_tekst(), Color.WHITE, 40).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_tekst("Turbo Stad", Color(1, 1, 1, 0.8)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var n := spel.aantal_ongelezen()
			var g := _raster(2)
			_knop("💬 Turbo Chat" + (" (%d)" % n if n > 0 else ""), func(): _naar("chats"), false, Color("#25a35a"), g)
			_knop("✈ RC-vlieger", func(): _naar("rc"), false, Color("#0e7490"), g)
			_knop("★ Missies", func(): _naar("mis"), false, Color("#9b51e0"), g)
			_knop("📦 Turbo Bestel", func(): _naar("bestel"), false, Color("#ca8a04"), g)
		"chats":
			_knop("‹ Terug", func(): _naar("home"), false, Color("#ffffff33"))
			_titel("Turbo Chat", Color.WHITE)
			for k in spel.contacten():
				var lijst: Array = spel.chat[k]
				var laatste := "Nog geen berichten"
				if not lijst.is_empty():
					laatste = ("Jij: " if lijst[-1].f == "me" else "") + lijst[-1].t
				if laatste.length() > 34:
					laatste = laatste.substr(0, 32) + "..."
				var on: int = spel.ongelezen[k]
				_knop("%s %s%s\n%s" % [Spel.CONTACTEN[k].e, spel.contact_naam(k), "  (%d)" % on if on > 0 else "", laatste],
					func(): _naar(k), false, Color(Spel.CONTACTEN[k].c))
		"rc":
			_knop("‹ Terug", func(): _naar("home"), false, Color("#ffffff33"))
			_titel("RC-vlieger", Color.WHITE)
			if spel.rc_keuze < 0:
				_tekst("Je hebt nog geen RC-vliegtuig. Koop er een bij de RC-vliegshop (blauwe cirkel \"RC\").")
			else:
				_tekst("Gekozen: " + Spel.RCM[spel.rc_keuze].n)
				for i in 3:
					if spel.rc_bezit[i]:
						_knop("✈ %s%s" % [Spel.RCM[i].n, " ✓" if spel.rc_keuze == i else ""], func():
							spel.rc_keuze = i
							_bouw())
				_knop("Opstijgen!", func():
					sluit()
					spel.rc_start(), false, Color("#25a35a"))
		"mis":
			_knop("‹ Terug", func(): _naar("home"), false, Color("#ffffff33"))
			_titel("Missies", Color.WHITE)
			_tekst("Gedaan: %d van %d" % [mini(spel.missies_klaar, spel.MIS.size()), spel.MIS.size()])
			var M = spel.volgende_missie()
			if spel.verkenmodus:
				_tekst("In verkenmodus zijn er geen missies.")
			elif spel.missie != null:
				_tekst("Bezig: " + spel.missie.M.n)
				_tekst(spel.opdracht_tekst()[0], Color(1, 1, 1, 0.85))
			elif M != null:
				_tekst("Volgende: " + M.n)
				_knop("Start deze missie", func():
					sluit()
					open("missie"))
			else:
				_tekst("Je hebt alle missies gedaan!")
		"bestel":
			_knop("‹ Terug", func(): _naar("home"), false, Color("#ffffff33"))
			_titel("📦 Turbo Bestel", Color.WHITE)
			_tekst("Bestel iets en een busje brengt het naar de brievenbus bij je huis. Bezorgen kost €%d. Je hebt €%d." % [Spel.BEZORGKOSTEN, spel.geld], Color.WHITE, 14)
			if spel.bezorgbus != null:
				_tekst("🚐 Het busje is onderweg!", Color("#ffd23f"))
			elif not spel.bestellingen.is_empty():
				_tekst("Besteld: %d ding(en). Het busje vertrekt zo." % spel.bestellingen.size(), Color("#ffd23f"))
			if not spel.brievenbus.is_empty():
				_tekst("📬 Er ligt iets in je brievenbus!", Color("#7dff8a"))
			for b in Spel.BEST:
				var kosten: int = b.p + (0 if not spel.bestellingen.is_empty() else Spel.BEZORGKOSTEN)
				var k: String = b.k
				_knop("%s  %s   €%d" % [b.e, b.n, b.p], func():
					spel.bestel(k)
					_bouw(), spel.geld < kosten, Color("#1f2937"))
		_:
			_bouw_chat(_telefoon_scherm)
	_knop("Wegleggen", sluit, false, Color("#333333"))


func _naar(scherm: String) -> void:
	_telefoon_scherm = scherm
	spel.telefoon_chat = scherm if Spel.CONTACTEN.has(scherm) else ""
	if Spel.CONTACTEN.has(scherm):
		spel.ongelezen[scherm] = 0
	_bouw()


func _bouw_chat(k: String) -> void:
	_knop("‹  %s %s" % [Spel.CONTACTEN[k].e, spel.contact_naam(k)], func(): _naar("chats"), false, Color("#00000066"))
	for m in spel.chat[k]:
		var l := _tekst(m.t, Color.WHITE, 15)
		l.custom_minimum_size.x = 240
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if m.f == "me" else HORIZONTAL_ALIGNMENT_LEFT
		l.add_theme_color_override("font_color", Color("#c8ffd0") if m.f == "me" else Color.WHITE)
	if _typt == k:
		_tekst("typt...", Color(1, 1, 1, 0.6), 15)
	var antwoorden := spel.telefoon_antwoorden(k)
	for i in antwoorden.size():
		var r: Dictionary = antwoorden[i]
		_knop(r.t, func(): _antwoord(k, r), _typt != "", Color("#ffffff22"))
	(func():
		var scroll: ScrollContainer = _doos.get_child(0)
		await get_tree().process_frame
		scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)).call()


func _antwoord(k: String, r: Dictionary) -> void:
	spel.chat[k].append({"f": "me", "t": r.t})
	_typt = k
	_bouw()
	await get_tree().create_timer(0.9 + randf() * 0.6).timeout
	_typt = ""
	spel.sms(k, r.a.call(), true)
	if visible and soort == "telefoon" and _telefoon_scherm == k:
		_bouw()
	if r.has("dan"):
		await get_tree().create_timer(0.7).timeout
		r.dan.call()
