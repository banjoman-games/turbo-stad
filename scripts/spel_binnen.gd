class_name SpelBinnen
extends SpelLeven
## Deel 3 van de spelwereld: binnenruimtes met verdiepingen.
##
## Een kamer is 640 x 420 pixels. Je loopt rond met de pijltjes en drukt op E bij
## een "plek" (een bed, de koelkast, een kassa...). Elke plek is een Dictionary met
## een positie, een tekst en een Callable: een functie die je in een variabele stopt
## en later aanroept met .call().
##
## binnen_2d.gd tekent de kamers; dit script bevat alleen de regels.

const RW := 640.0
const RH := 420.0
const TRAP := Rect2(16, RH - 110, 90, 96)
const EILAND_SEC := 45                 ## een dag op het eiland duurt 45 echte seconden
const INBRAAK_HUIZEN := [Vector2(26 * T + T / 2.0, 45 * T + T / 2.0),
	Vector2(50 * T + T / 2.0, 45 * T + T / 2.0), Vector2(34 * T + T / 2.0, 77 * T + T / 2.0)]
const GEVANGENEN := ["Grote Gijs", "Kleine Kees", "Stille Sjaak", "Lange Lies", "Rappe Ronnie", "Brutale Bert", "Vrolijke Fien"]
const GEVANGENEN_ZEGGEN := ["Hoi nieuwe! Waarvoor zit jij hier?", "Niet zeuren, gewoon je tijd uitzitten.",
	"Wil je meedoen met basketballen?", "Het eten is hier echt vies...", "Ik zit hier al drie dagen!",
	"Pas op voor de bewaker.", "Mooi weer vandaag, he?"]

var kamers := {}             ## alle binnenruimtes (wordt gevuld in _maak_kamers)
var kamer := ""              ## "" = buiten in de stad
var vd := 0                  ## verdieping
var kpos := Vector2.ZERO     ## jouw plek in de kamer
var khoek := 0.0
var in_centrum := false   ## ben je via de hal van het winkelcentrum een winkel in gegaan?
## Reizen: ticket = naar welk land (-1 = geen), controle: 0 = nog niet gecontroleerd, 1 = beveiliging klaar, 2 = paspoort klaar.
var ticket := -1
var controle := 0
var vlucht_t := -1           ## tikken sinds je in het vliegtuig op je stoel zit (-1 = je zit nog niet)
const VLUCHT_DUUR := 9 * 60
const TERMINAL_POORTJE := Rect2(356, 170, 84, 16)   ## dicht tot je door de beveiliging bent
## Stoelen in de cabine: rijen 10 t/m 14, letters A-C | D-G | H-K (3-4-3). A en K zitten bij het raam.
const STOEL_LETTERS := ["A", "B", "C", "D", "E", "F", "G", "H", "J", "K"]
const STOEL_X := [30, 72, 114, 236, 278, 320, 362, 484, 526, 568]
const STOEL_RIJEN := [10, 11, 12, 13, 14]
const STOEL_MAAT := Vector2(40, 32)
var stoel := "12A"          ## jouw stoel (gekozen bij het boeken)
var bezet: Array = []       ## stoelen waar al iemand zit
var raam_kijken := false    ## kijk je nu uit het raampje?
const CENTRUM_DEUREN := {"shop": 120.0, "rcshop": 320.0, "fastfood": 520.0}   ## x van elke winkeldeur in de hal
var kloop := 0.0
var toast := ""              ## tekstje onder de kamer
var toast_t := 0

var missie = null            ## de missie waar je mee bezig bent (Dictionary), zie Spel
var missies_klaar := 0
var gevangenis = null        ## Dictionary als je vastzit (fase, soort, t, open, ...)
var gevangenen: Array[Dictionary] = []
var bal_houder := 0
var _bal_t := 0
var basket_punten := 0
var inbraak_dag := [-1, -1, -1]
var inbraak := -1            ## in welk huis je nu inbreekt
var lawaai := 0.0
var buit: Array[Dictionary] = []
var bokszak := 0             ## laat de bokszak in de sportschool slingeren


func _init() -> void:
	super()
	_maak_kamers()


func verdieping() -> Dictionary:
	return kamers[kamer].floors[vd]


func vd_naam() -> String:
	var n = verdieping().naam
	return n.call() if n is Callable else n


func plek_tekst(sp: Dictionary) -> String:
	return sp.t.call() if sp.t is Callable else sp.t


# ------------------------------------------------------------------ naar binnen en buiten

func ga_binnen(k: String) -> void:
	kamer = k
	vd = 0
	kpos = Vector2(RW / 2, RH - 50)
	khoek = -PI / 2
	# Staat er iets op de ingang? Schuif dan op naar de dichtstbijzijnde vrije plek
	var stap := 0
	while not kamer_vrij(kpos.x, kpos.y) and stap < 40:
		stap += 1
		kpos = Vector2(RW / 2 + (stap % 2 * 2 - 1) * (stap / 2) * 12.0, RH - 50 - (stap / 8) * 12.0)
	var welkom := {"home": "Welkom thuis! Je huis heeft 3 verdiepingen.", "villa": "Welkom in je villa, baas!",
		"rhome": "Welkom in je eigen huis, Ronnie!", "bank": "Welkom bij de Turbo Bank",
		"gym": "Welkom bij Sportschool Spierbal! Loop naar de loopband of de gewichten.",
		"rcshop": "Welkom in de RC-vliegshop van Ruud!", "fastfood": "Welkom bij Turbo Burger! Bestel bij de toonbank.",
		"winkelcentrum": "Welkom in Winkelcentrum De Turbo!", "shop": "Welkom in de winkel! Er zijn 3 verdiepingen."}
	if k == "burgle":
		zeg("Ssst... de bewoners slapen. Pak de spullen en wees stil!" if donker() > 0.5
			else "Pas op, het is dag: de bewoners zijn thuis! Wees heel stil.")
	else:
		zeg(welkom.get(k, ""))


func ga_naar_buiten() -> void:
	var k := kamer
	if in_centrum and CENTRUM_DEUREN.has(k):
		# Uit een winkel: terug de hal in, voor de deur van die winkel
		ga_binnen("winkelcentrum")
		in_centrum = true
		kpos = Vector2(CENTRUM_DEUREN[k], 100)
		khoek = PI / 2
		return
	if k == "cabine":
		# Uit het vliegtuig (voor het vertrek): terug de slurf in
		ga_binnen("terminal")
		vd = 2
		kpos = Vector2(560, 210)
		khoek = PI
		return
	if k == "terminal":
		controle = 0  # wie de terminal uitloopt, moet straks opnieuw door de controle
	in_centrum = false
	kamer = ""
	snelheid = Vector2.ZERO
	if k == "burgle":
		_einde_inbraak(false)


func zeg(tekst: String) -> void:
	if kamer == "":
		melding.emit(tekst)
	toast = tekst
	toast_t = 180


func missie_mag_huizen() -> bool:
	return missie != null and missie.M.get("houses", false)


# ------------------------------------------------------------------ in een kamer

func trap_plekken() -> Array:
	var r: Dictionary = kamers[kamer]
	if r.get("op_slot", false) or r.get("geen_trap", false):
		return []
	var n: int = r.floors.size()
	var a := []
	if vd < n - 1:
		a.append({"p": Vector2(130, RH - 110), "t": "Trap op", "f": func():
			vd += 1
			kpos = Vector2(130, RH - 110)
			zeg(vd_naam())})
	if vd > 0:
		a.append({"p": Vector2(130, RH - 40), "t": "Trap af", "f": func():
			vd -= 1
			kpos = Vector2(130, RH - 40)
			zeg(vd_naam())})
	return a


func alle_plekken() -> Array:
	return verdieping().plekken + trap_plekken()


func dichtste_plek():
	var beste = null
	var bd := 46.0
	for sp in alle_plekken():
		var d: float = sp.p.distance_to(kpos)
		if d < bd:
			bd = d
			beste = sp
	return beste


## E in een kamer: iets doen bij de dichtstbijzijnde plek, of naar buiten.
func interactie() -> void:
	var sp = dichtste_plek()
	if sp != null:
		sp.f.call()
	elif kamers[kamer].get("op_slot", false):
		if vd == 0 and gevangenis != null and gevangenis.open and kpos.y > RH - 80:
			_vrijlaten()
		else:
			zeg("De celdeur zit op slot.")
	elif vd == 0 and kpos.y > RH - 70:
		ga_naar_buiten()
	else:
		zeg("Loop naar iets toe en druk op E")


## Tekst boven je hoofd in de kamer.
func kamer_hint() -> String:
	var sp = dichtste_plek()
	if sp != null:
		return "E: " + plek_tekst(sp)
	if kamers[kamer].get("op_slot", false):
		return "Loop door de open celdeur naar buiten" if gevangenis != null and gevangenis.open else ""
	return "E of naar beneden: naar buiten" if vd == 0 and kpos.y > RH - 70 else ""


func kamer_vrij(x: float, y: float) -> bool:
	if x < 26 or x > RW - 26 or y < 26:
		return false
	var r: Dictionary = kamers[kamer]
	var slot: bool = r.get("op_slot", false)
	if slot:
		if vd == 1:
			if y > RH - 26:
				return false
		elif not (gevangenis != null and gevangenis.open) and y > RH - 40:
			return false
	if y > RH - 26 and (vd > 0 or absf(x - RW / 2) > 40):
		return false
	var blokken: Array = verdieping().vast.duplicate()
	if kamer == "terminal" and controle < 1:
		blokken.append(TERMINAL_POORTJE)
	if not slot and not r.get("geen_trap", false):
		blokken.append(TRAP)
	for b: Rect2 in blokken:
		if x > b.position.x - 10 and x < b.end.x + 10 and y > b.position.y - 10 and y < b.end.y + 10:
			return false
	return true


func _kamer_tik() -> void:
	if kamer == "cabine" and vlucht_t >= 0:
		_vlucht_tik()
		return
	var beweegt := in_gas or in_rem or in_stuur != 0
	if kamer == "burgle":
		lawaai = maxf(0, lawaai + ((0.9 if in_turbo else 0.08) if beweegt else -0.05) * (1.0 if donker() > 0.5 else 2.0))
		if lawaai >= 100:
			kamer = ""
			_einde_inbraak(true)
			return
	if kamer == "bank" and missie != null and missie.get("bank", false) and missie.alarm and not missie.out:
		missie.t -= 1
	_gevangenen_tik()
	if gevangenis != null and kamers[kamer].get("op_slot", false) and not gevangenis.open:
		var x := 3 if in_turbo else 1
		gevangenis.t -= x
		spel_min += 1440.0 / (EILAND_SEC * 60) * x
		if gevangenis.t <= 0:
			gevangenis.open = true
			zeg("Je tijd zit erop! De celdeur gaat open.")
	spel_min += 1.0 / 60
	var sp := 3.0 if in_turbo else 2.1
	var m := Vector2(in_stuur, (1.0 if in_rem else 0.0) - (1.0 if in_gas else 0.0))
	if besturing_3d:
		# In 3D stuur je als buiten: links/rechts draaien, gas vooruit, rem achteruit
		khoek += in_stuur * 0.06
		var vooruit := (1.0 if in_gas else 0.0) - (0.6 if in_rem else 0.0)
		m = Vector2.from_angle(khoek) * vooruit
		if vooruit != 0 or in_stuur != 0:
			kloop += sp
	elif m.length() > 0:
		m = m.normalized()
		khoek = m.angle()
		kloop += sp
	if kamer == "terminal" and vd == 1 and LOOPBAND.has_point(kpos):
		m.x += 1.2   # de loopband neemt je mee naar rechts
	if kamer_vrij(kpos.x + m.x * sp, kpos.y):
		kpos.x += m.x * sp
	if kamer_vrij(kpos.x, kpos.y + m.y * sp):
		kpos.y += m.y * sp
	if kamers[kamer].get("op_slot", false):
		if vd == 0 and gevangenis != null and gevangenis.open and kpos.y > RH - 30:
			_vrijlaten()
	elif vd == 0 and kpos.y > RH + 4:
		ga_naar_buiten()
	energie = maxf(0, energie - 100.0 / (18 * 60 * 60))
	if knipper > 0:
		knipper -= 1
	eten = maxf(0, eten - 100.0 / (240 * 60) * 0.5)
	if toast_t > 0:
		toast_t -= 1


# ------------------------------------------------------------------ winkel

func koop_item(i: int) -> void:
	var it: Dictionary = GAD[i]
	if (it.k == "helm" or it.k == "vest") and voorraad[it.k] > 0:
		zeg("Die heb je al!")
		return
	if geld < it.p:
		zeg("Te weinig geld! Je hebt €%d." % geld)
		return
	geld -= it.p
	match it.k:
		"burger":
			eten = minf(100, eten + 50)
			leven = minf(100, leven + 10)
			zeg("Hamburger op! Honger +50")
		"spuit":
			var nieuw := auto_kleur
			while nieuw == auto_kleur:
				nieuw = Color(LAK.pick_random())
			auto_kleur = nieuw
			if te_voet and mijn_auto != null:
				mijn_auto.kleur = nieuw
			gezocht = 0
			politie.clear()
			zeg("Je auto heeft een nieuwe kleur!")
		"helm", "vest":
			voorraad[it.k] = 1
			zeg("Helm op! 25% minder schade." if it.k == "helm" else "Vest aan! 35% minder schade.")
		"koffie":
			energie = minf(100, energie + 35)
			zeg("Slurp! Je bent weer wakker.")
		"tas":
			tas += 3
			zeg("Boodschappen gekocht! Breng ze naar je koelkast thuis.")
		"para":
			voorraad.para += 1
			zeg("Parachute gekocht! Je hebt er %d. Druk op E in een vliegtuig in de lucht om te springen." % voorraad.para)
		_:
			voorraad[it.k] += it.q
			gekozen = GOOI_GADGETS.find(it.k)
			zeg("Gekocht: %s ×%d. Gebruik met F." % [it.n, it.q])


# ------------------------------------------------------------------ inbreken

func begin_inbraak(i: int) -> void:
	inbraak = i
	lawaai = 0
	buit.clear()
	for k in 4:
		buit.append({"v": 20 + int(stad.rnd() * 61), "gepakt": false})
	ga_binnen("burgle")


func _einde_inbraak(betrapt: bool) -> void:
	if inbraak < 0:
		return
	var totaal := 0
	for b in buit:
		if b.gepakt:
			totaal += b.v
	inbraak_dag[inbraak] = dag()
	if betrapt:
		voeg_ster_toe(2)
		melding.emit("Betrapt! De bewoners bellen de politie!")
	elif totaal > 0:
		melding.emit("Weg met de buit: €%d!" % totaal)
	inbraak = -1


func _buit_plek(k: int, p: Vector2, naam: String) -> Dictionary:
	return {"p": p, "t": func(): return naam + (" pakken" if k < buit.size() and not buit[k].gepakt else " (al gepakt)"),
		"f": func():
			if k >= buit.size() or buit[k].gepakt:
				return
			buit[k].gepakt = true
			geld += buit[k].v
			lawaai += 18
			zeg("%s gepakt: +€%d" % [naam, buit[k].v])}


# ------------------------------------------------------------------ gevangenis

func uren_over() -> int:
	return maxi(0, ceili(gevangenis.t / 60.0 * (24.0 / EILAND_SEC))) if gevangenis != null else 0


func _naar_cel() -> void:
	var J: Dictionary = gevangenis
	J.fase = "cel"
	J.open = false
	J.t = EILAND_SEC * 60
	_maak_gevangenen(J.soort)
	vervoerd = false
	kamer = "islecell" if J.soort == "isle" else "cell"
	vd = 0
	kpos = Vector2(150, 270) if J.soort == "isle" else Vector2(RW / 2, RH / 2)
	khoek = PI / 2
	zeg("Welkom op het gevangeniseiland. Je zit hier een hele dag!" if J.soort == "isle"
		else "Je zit in de cel. Wacht tot de deur opengaat.")


func _vrijlaten() -> void:
	var J: Dictionary = gevangenis
	kamer = ""
	leven = 100
	eten = maxf(eten, 40)
	if J.soort == "isle":
		J.fase = "boot_terug"
		J.x = (Stad.ISL_X1 + 1) * T + 10
		J.y = 44.5 * T
		J.a = PI
		vervoerd = true
		melding.emit("De politieboot brengt je terug naar de stad")
		return
	gevangenis = null
	gevangenen.clear()
	vervoerd = false
	te_voet = true
	pos = GEVANGENIS_DEUR + Vector2(0, T)
	hoek = PI / 2
	snelheid = Vector2.ZERO
	melding.emit("Je bent vrij! Wees voortaan braaf...")
	opslaan()


func _gevangenis_tijd_min(deel: float) -> void:
	if gevangenis != null:
		gevangenis.t = maxf(0, gevangenis.t - EILAND_SEC * 60 * deel)


func _maak_gevangenen(s: String) -> void:
	gevangenen.clear()
	var n := 7 if s == "isle" else 4
	for k in n:
		gevangenen.append({"x": 120 + randf() * (RW - 240), "y": 80 + randf() * (RH - 160), "a": randf() * TAU,
			"t": 0, "loop": 0.0, "bal": s == "isle" and k < 4, "stop": false, "gezegd": false,
			"kleur": "#ff8a1f" if k % 3 == 0 else "#f2994a", "naam": GEVANGENEN[k]})


func _gevangenen_tik() -> void:
	if vd != 1 or not kamers[kamer].get("op_slot", false) or gevangenis == null:
		return
	var eiland := kamer == "islecell"
	if eiland:
		_bal_t -= 1
		if _bal_t <= 0:
			_bal_t = 90 + int(randf() * 90)
			bal_houder = int(randf() * 4)
	for k in gevangenen.size():
		var m: Dictionary = gevangenen[k]
		if eiland and m.bal:
			var h: Dictionary = gevangenen[bal_houder]
			var doel := Vector2(RW / 2, 60 if k % 2 else RH - 60) if bal_houder == k \
				else Vector2(h.x + cos(k) * 60, h.y + sin(k) * 60)
			m.a = atan2(doel.y - m.y, doel.x - m.x)
			if doel.distance_to(Vector2(m.x, m.y)) > 6:
				m.x += cos(m.a) * 1.6
				m.y += sin(m.a) * 1.6
				m.loop += 1.6
			elif bal_houder == k and randf() < 0.03:
				_bal_t = 0
		else:
			m.t -= 1
			if m.t < 0:
				m.a = randf() * TAU
				m.t = 60 + randf() * 140
				m.stop = randf() < 0.3
			if not m.stop:
				var nx: float = m.x + cos(m.a) * 0.7
				var ny: float = m.y + sin(m.a) * 0.7
				if kamer_vrij(nx, ny):
					m.x = nx
					m.y = ny
					m.loop += 0.7
				else:
					m.a += PI
		m.x = clampf(m.x, 40, RW - 40)
		m.y = clampf(m.y, 40, RH - 40)
		var d := Vector2(m.x, m.y).distance_to(kpos)
		if d < 40 and not m.gezegd:
			m.gezegd = true
			zeg("%s: %s" % [m.naam, GEVANGENEN_ZEGGEN[k % 7]])
		if d > 120:
			m.gezegd = false


## Wordt ingevuld in SpelVervoer (de boot bij de ontsnappingsmissie).
func _start_boot(_van: Vector2, _naar: Vector2, _klaar: Callable) -> void:
	pass


# ------------------------------------------------------------------ alle kamers

func _r(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x, y, w, h)


func _maak_kamers() -> void:
	var koelkast_plek := {"p": Vector2(RW - 73, 120),
		"t": func():
			if tas > 0: return "Boodschappen in de koelkast leggen"
			return "Eten uit de koelkast (%d over)" % koelkast if koelkast > 0 else "Koelkast (leeg)",
		"f": func():
			if tas > 0:
				koelkast += tas
				zeg("%d maaltijden in de koelkast gelegd. Er zitten er nu %d in." % [tas, koelkast])
				tas = 0
			elif koelkast > 0:
				koelkast -= 1
				eten = 100
				_honger_gewaarschuwd = false
				zeg("Mmm, lekker! Honger vol. Nog %d in de koelkast." % koelkast)
			else:
				zeg("De koelkast is leeg! Koop boodschappen in de winkel.")}

	kamers.home = {"stijl": "plank", "muur": "#7a4b8f", "floors": [
		{"naam": "Begane grond: woonkamer en keuken",
			"vast": [_r(RW - 130, 16, 114, 70), _r(RW - 300, 16, 160, 50), _r(140, RH - 140, 170, 56), _r(260, 150, 120, 80), _r(RW - 90, RH - 170, 74, 110)],
			"plekken": [koelkast_plek, {"p": Vector2(RW - 130, RH - 115), "t": "Tv kijken", "f": func(): zeg("Er is een spannende race op tv!")}]},
		{"naam": "1e verdieping: slaapkamer en badkamer",
			"vast": [_r(16, 16, 150, 110), _r(190, 16, 90, 44), _r(380, 0, 14, 250), _r(RW - 110, 16, 94, 94), _r(RW - 200, 16, 50, 50), _r(RW - 100, 200, 84, 40)],
			"plekken": [{"p": Vector2(110, 150), "t": "Slapen", "f": slapen},
				{"p": Vector2(RW - 63, 140), "t": "Douchen", "f": func():
					energie = minf(100, energie + 20)
					zeg("Lekker fris! Slaap +20")},
				{"p": Vector2(235, 84), "t": "Kledingkast: outfit aanpassen", "f": func(): paneel.emit("kast")}]},
		{"naam": "Zolder: kluis en speelkamer",
			"vast": [_r(190, 16, 60, 56), _r(RW - 120, 16, 90, 60), _r(RW - 170, RH - 130, 150, 110), _r(300, 180, 40, 40)],
			"plekken": [{"p": Vector2(220, 100), "t": "Kluis openen", "f": func(): paneel.emit("kluis")},
				{"p": Vector2(RW - 75, 110), "t": "Spelletje doen", "f": func():
					energie = maxf(0, energie - 3)
					zeg("Nieuw record! (een beetje moe van het gamen)")},
				{"p": Vector2(320, 250), "t": "Door de telescoop kijken", "f": func():
					zeg("Wauw, je ziet de maan en heel veel sterren!" if donker() > 0.5 else "Overdag zie je alleen wolken. Kom vannacht terug!")}]},
	]}

	var winkel_vloeren := [
		{"naam": "Begane grond: eten en drinken", "vast": [_r(220, 200, 160, 56), _r(RW - 200, 170, 184, 60), _r(30, 120, 60, 130)],
			"plekken": [{"p": Vector2(300, 290), "i": 5}, {"p": Vector2(RW - 108, 262), "i": 3}, {"p": Vector2(112, 200), "i": 6}]},
		{"naam": "1e verdieping: gadgets", "vast": [_r(16, 16, 130, 60), _r(166, 16, 130, 60), _r(316, 16, 130, 60), _r(RW - 190, 16, 174, 60)],
			"plekken": [{"p": Vector2(81, 110), "i": 0}, {"p": Vector2(231, 110), "i": 1}, {"p": Vector2(381, 110), "i": 2}, {"p": Vector2(RW - 103, 110), "i": 4}]},
		{"naam": "2e verdieping: bescherming en sport", "vast": [_r(40, 16, 150, 50), _r(250, 16, 150, 50), _r(RW - 200, 16, 170, 60)],
			"plekken": [{"p": Vector2(115, 100), "i": 7}, {"p": Vector2(325, 100), "i": 8}, {"p": Vector2(RW - 115, 110), "i": 9}]},
	]
	for fl in winkel_vloeren:
		for sp in fl.plekken:
			var it: Dictionary = GAD[sp.i]
			var nr: int = sp.i
			sp.t = "Boodschappen kopen: 3 maaltijden (€%d)" % it.p if it.k == "tas" else "%s kopen (€%d)" % [it.n, it.p]
			sp.f = func(): koop_item(nr)
	kamers.shop = {"stijl": "tile", "muur": "#2f6f8f", "floors": winkel_vloeren}

	var naar_luchtplaats := {"p": Vector2(RW - 60, RH / 2), "t": "Naar de luchtplaats", "f": func():
		vd = 1
		kpos = Vector2(70, RH / 2)
		zeg("De luchtplaats met het basketbalveld" if kamer == "islecell" else "De luchtplaats")}
	var naar_cel := {"p": Vector2(50, RH / 2), "t": "Terug naar je cel", "f": func():
		vd = 0
		kpos = Vector2(RW - 110, RH / 2)
		zeg("Terug in je cel")}
	var schieten := func():
		if randf() < 0.45:
			basket_punten += 2
			zeg("Raak! Je hebt nu %d punten. De andere gevangenen klappen!" % basket_punten)
		else:
			zeg("Mis! Probeer het nog eens.")
	var slaap_cel := {"p": Vector2(100, 120), "t": "Slapen", "f": func():
		_gevangenis_tijd_min(0.25)
		zeg("Je slaapt een paar uur...")}

	kamers.cell = {"stijl": "stone", "muur": "#4b5563", "op_slot": true, "floors": [
		{"naam": func(): return "Gevangeniscel · nog %d uur" % uren_over(),
			"vast": [_r(20, 20, 160, 70), _r(RW - 200, 20, 60, 60), _r(RW - 200, RH - 120, 90, 60)],
			"plekken": [slaap_cel, {"p": Vector2(RW - 170, 110), "t": "Wc", "f": func(): zeg("Even... niet kijken!")},
				{"p": Vector2(RW / 2, RH - 60), "t": "Aan de tralies schudden", "f": func(): zeg("De bewaker zegt: Rustig maar, nog even geduld!")},
				{"p": Vector2(RW - 155, RH - 150), "t": "Boek lezen", "f": func():
					_gevangenis_tijd_min(0.1)
					zeg("Een spannend boek! De tijd vliegt.")}, naar_luchtplaats]},
		{"naam": func(): return "Luchtplaats · nog %d uur" % uren_over(), "stijl": "yard",
			"vast": [_r(RW / 2 - 30, 20, 60, 60), _r(120, RH - 80, 140, 30), _r(RW - 260, RH - 80, 140, 30), _r(RW - 90, RH / 2 + 60, 60, 80)],
			"plekken": [naar_cel, {"p": Vector2(RW / 2, 110), "t": "Optrekken aan de stang", "f": func():
					energie = maxf(0, energie - 2)
					leven = minf(100, leven + 5)
					zeg("Hup! Je wordt sterker (leven +5)")},
				{"p": Vector2(190, RH - 110), "t": "Op het bankje zitten", "f": func():
					_gevangenis_tijd_min(0.08)
					zeg("Even zitten in de zon...")}]},
	]}

	kamers.islecell = {"stijl": "stone", "muur": "#374151", "op_slot": true, "floors": [
		{"naam": func(): return "Gevangeniseiland · cel · nog %d uur" % uren_over(),
			"vast": [_r(20, 20, 160, 70), _r(RW - 200, 20, 60, 60), _r(260, 160, 120, 70)],
			"plekken": [slaap_cel, {"p": Vector2(320, 260), "t": "Eten", "f": func():
					eten = 100
					zeg("Brood en soep. Niet lekker, wel vullend!")},
				{"p": Vector2(RW - 170, 110), "t": "Uit het raam kijken", "f": func(): zeg("Je ziet de zee en in de verte de stad...")},
				naar_luchtplaats]},
		{"naam": func(): return "Eiland · basketbalveld · nog %d uur · score %d" % [uren_over(), basket_punten], "stijl": "court",
			"vast": [_r(RW / 2 - 8, 14, 16, 30), _r(RW / 2 - 8, RH - 44, 16, 30), _r(RW - 80, 30, 60, 40)],
			"plekken": [naar_cel, {"p": Vector2(RW / 2, 110), "t": "Basketballen (schieten)", "f": schieten},
				{"p": Vector2(RW / 2, RH - 110), "t": "Basketballen (schieten)", "f": schieten},
				{"p": Vector2(RW - 50, 110), "t": "Water drinken", "f": func():
					energie = minf(100, energie + 5)
					zeg("Verfrissend!")}]},
	]}

	kamers.escape = {"stijl": "court", "muur": "#374151", "op_slot": true, "floors": [
		{"naam": "Gevangeniseiland · stil zijn!", "stijl": "yard", "vast": [_r(RW - 90, RH / 2 - 40, 60, 80), _r(200, 60, 40, 40)],
			"plekken": [
				{"p": Vector2(330, 200), "t": func(): return "Ronnie volgt je" if missie != null and missie.st >= 2 else "Ronnie bevrijden: Kom mee!",
					"f": func():
						if missie != null and missie.st < 2:
							missie.st = 2
							zeg("Ronnie: Eindelijk! Ik weet een gat in het hek, achterin links!")},
				{"p": Vector2(60, 60), "t": "Door het gat in het hek kruipen", "f": func():
					if missie == null or missie.st < 2:
						zeg("Eerst Ronnie halen!")
						return
					missie.st = 3
					kamer = ""
					pos = Vector2((Stad.ISL_X1 + 1) * T + 10, 44.5 * T)
					_start_boot(pos, Vector2(-T * 0.3, 44.5 * T), func():
						te_voet = true
						pos = STEIGER + Vector2(T, 0)
						if missie != null:
							missie.st = 4
						voeg_ster_toe(2)
						melding.emit("Alarm! De politie zoekt jullie. Raak ze kwijt!"))}]},
	]}

	kamers.villa = {"stijl": "tile", "muur": "#111827", "floors": [
		{"naam": "Begane grond: kantoor", "vast": [_r(RW / 2 - 110, 40, 220, 60), _r(30, 30, 70, 90), _r(RW - 150, RH - 150, 130, 60), _r(RW - 70, 30, 50, 50)],
			"plekken": [{"p": Vector2(RW / 2, 130), "t": "Missiebord bekijken", "f": func():
					if verkenmodus:
						zeg("In de verkenmodus zijn er geen missies.")
						return
					if missie != null:
						zeg("Je bent al met een missie bezig!")
						return
					ga_naar_buiten()
					paneel.emit("missie")},
				{"p": Vector2(65, 150), "t": "Kluis openen", "f": func(): paneel.emit("kluis")},
				{"p": Vector2(RW - 85, RH - 180), "t": "Op de bank zitten", "f": func():
					energie = minf(100, energie + 10)
					zeg("Lekker zacht leer... slaap +10")},
				{"p": Vector2(RW - 45, 110), "t": "Sigaar? Nee, limonade!", "f": func():
					eten = minf(100, eten + 20)
					zeg("Een glas limonade. Honger +20")}]},
		{"naam": "1e verdieping: slaapkamer met zwembad", "vast": [_r(20, 20, 170, 120), _r(300, 170, 280, 140)],
			"plekken": [{"p": Vector2(105, 165), "t": "Slapen in het grote bed", "f": slapen},
				{"p": Vector2(440, 150), "t": "Zwemmen", "f": func():
					energie = minf(100, energie + 25)
					leven = minf(100, leven + 10)
					zeg("Heerlijk gezwommen! Leven +10, slaap +25")}]},
	]}

	kamers.rhome = {"stijl": "plank", "muur": "#c2410c", "floors": [
		{"naam": "Woonkamer en slaapkamer", "vast": [_r(20, 20, 150, 100), _r(RW - 130, 16, 114, 70), _r(220, RH - 140, 170, 56), _r(RW - 90, RH - 170, 74, 110)],
			"plekken": [{"p": Vector2(95, 145), "t": "Slapen", "f": slapen}, koelkast_plek,
				{"p": Vector2(RW - 130, RH - 115), "t": "Gamen", "f": func(): zeg("Ronnie haalt een nieuw record!")}]},
		{"naam": "Eerste verdieping: gameroom", "vast": [_r(RW - 200, 20, 180, 60), _r(RW / 2 - 40, 20, 80, 30), _r(RW - 80, RH - 200, 60, 120), _r(220, RH - 120, 140, 50)],
			"plekken": [{"p": Vector2(RW - 110, 110), "t": "Arcadekast spelen", "f": func():
					zeg(["Ronnie haalt 9999 punten! Nieuw record!", "Game over... nog één keer!", "Ronnie verslaat de eindbaas!"].pick_random())},
				{"p": Vector2(RW / 2, 84), "t": "Basketbal: op de basket schieten", "f": func():
					zeg("SWISH! Raak! Dat heeft Ronnie op het eiland geleerd." if randf() < 0.55 else "Mis! Bijna...")},
				{"p": Vector2(RW - 130, RH - 140), "t": "Darten", "f": func():
					var pt: int = [5, 20, 50, 1, 25].pick_random()
					zeg("ROOS! 50 punten!" if pt == 50 else "Ronnie gooit %d punten." % pt)},
				{"p": Vector2(290, RH - 150), "t": "Op de zitzak chillen", "f": func():
					energie = minf(100, energie + 5)
					zeg("Even lekker chillen op de zitzak.")}]},
		{"naam": "Dakterras", "stijl": "stone", "vast": [_r(RW - 170, 30, 120, 60), _r(RW / 2 - 60, RH / 2 - 30, 120, 60), _r(40, 30, 60, 60)],
			"plekken": [{"p": Vector2(RW - 110, 120), "t": "Barbecue: iets lekkers grillen", "f": func():
					eten = minf(100, eten + 30)
					zeg("Mmm, een worstje van de barbecue! Honger +30.")},
				{"p": Vector2(70, 120), "t": "Door de telescoop kijken", "f": func():
					zeg("Je ziet de sterren en de maan boven Turbo Stad!" if donker() > 0.5 else "Je ziet in de verte het vliegveld en de treinen rijden.")},
				{"p": Vector2(RW / 2, RH / 2 + 70), "t": "Zonnen op het terras", "f": func(): zeg("Heerlijk in het zonnetje. Ronnie geniet van zijn vrijheid.")}]},
	]}

	kamers.burgle = {"stijl": "plank", "muur": "#7c2d12", "geen_trap": true, "floors": [
		{"naam": func():
			var n := mini(10, int(lawaai / 10))
			return "Geluid: " + "█".repeat(n) + "░".repeat(10 - n),
			"vast": [_r(20, 20, 150, 100), _r(RW - 150, 20, 130, 50), _r(230, 180, 170, 70), _r(RW - 110, RH - 170, 80, 110)],
			"plekken": [_buit_plek(0, Vector2(RW - 85, 100), "Sieraden"), _buit_plek(1, Vector2(315, 280), "Laptop"),
				_buit_plek(2, Vector2(RW - 70, RH - 200), "Spaarpot"), _buit_plek(3, Vector2(200, 60), "Horloge")]},
	]}

	# Turbo Burger: eten kopen aan de toonbank, een ijsje bij de machine
	var bestel := func(naam: String, prijs: int, honger: float, slaap: float, tekst: String) -> Dictionary:
		return {"t": "%s (€%d)" % [naam, prijs], "f": func():
			if geld < prijs:
				zeg("Te weinig geld! Je hebt €%d." % geld)
				return
			geld -= prijs
			eten = minf(100, eten + honger)
			energie = minf(100, energie + slaap)
			zeg(tekst)}
	var plekken_ff: Array = [
		bestel.call("Burgermenu", 8, 60, 0, "Mmm, een dikke Turbo Burger met patat! Honger +60"),
		bestel.call("Patatje", 4, 25, 0, "Krokante patat met mayo! Honger +25"),
		bestel.call("Milkshake", 5, 10, 12, "Koude aardbeienshake! Honger +10, slaap +12"),
		bestel.call("Kindermenu", 6, 35, 0, "Kindermenu met een speeltje: een mini-raceautootje! Honger +35"),
	]
	for k in plekken_ff.size():
		plekken_ff[k].p = Vector2(140 + k * 120, 150)
	var ijs: Dictionary = bestel.call("IJsje", 3, 8, 6, "Een softijsje met spikkels! Honger +8, slaap +6")
	ijs.p = Vector2(RW - 110, 160)
	plekken_ff.append(ijs)
	plekken_ff.append({"p": Vector2(140, RH - 55), "t": "In de ballenbak springen", "f": func():
		energie = maxf(0, energie - 2)
		zeg(["Wiiie! Ballen overal!", "Je duikt de ballenbak in. Waar zijn je schoenen?", "Plons! Een zee van ballen."].pick_random())})
	kamers.fastfood = {"stijl": "tile", "muur": "#b91c1c", "geen_trap": true, "floors": [
		{"naam": "Turbo Burger",
			"vast": [_r(70, 40, 500, 60), _r(RW - 74, 130, 50, 60), _r(40, RH - 150, 200, 60), _r(380, 220, 70, 44), _r(480, 220, 70, 44), _r(380, 310, 70, 44), _r(480, 310, 70, 44)],
			"plekken": plekken_ff}]}

	# Winkelcentrum De Turbo: een hal met een fontein en drie winkeldeuren
	var plekken_wc: Array = []
	for k in CENTRUM_DEUREN:
		var naam: String = {"shop": "de Winkel (3 verdiepingen)", "rcshop": "RC-vliegshop Ruud", "fastfood": "Turbo Burger"}[k]
		var doel: String = k
		plekken_wc.append({"p": Vector2(CENTRUM_DEUREN[k], 92), "t": "Naar " + naam, "f": func():
			ga_binnen(doel)
			in_centrum = true})
	plekken_wc.append({"p": Vector2(RW / 2, 300), "t": "Een muntje in de fontein gooien (€1)", "f": func():
		if geld >= 1:
			geld -= 1
			zeg(["Plons! Je doet een wens...", "Het muntje glinstert op de bodem.", "Misschien word je ooit de baas van de stad!"].pick_random())
		else:
			zeg("Je hebt geen muntje meer!")})
	kamers.winkelcentrum = {"stijl": "tile", "muur": "#86198f", "geen_trap": true, "floors": [
		{"naam": "Winkelcentrum De Turbo",
			"vast": [_r(14, 14, RW - 28, 50), _r(RW / 2 - 50, 190, 100, 80), _r(110, 250, 90, 26), _r(RW - 200, 250, 90, 26), _r(30, 120, 40, 40), _r(RW - 70, 120, 40, 40)],
			"plekken": plekken_wc}]}

	kamers.gym = {"stijl": "rubber", "muur": "#3b2a1a", "geen_trap": true, "floors": [
		{"naam": "Sportschool Spierbal",
			"vast": [_r(50, 46, 200, 66), _r(RW - 250, 46, 200, 66), _r(RW / 2 - 20, 176, 40, 44), _r(RW - 64, RH - 190, 40, 64), _r(40, RH - 150, 120, 40)],
			"plekken": [{"p": Vector2(150, 150), "t": "Loopband: train om sneller te worden", "f": func(): paneel.emit("gym")},
				{"p": Vector2(RW - 150, 150), "t": "Gewichten: train om sterker te worden", "f": func(): paneel.emit("gym")},
				{"p": Vector2(RW / 2, 262), "t": "Bokszak slaan", "f": func():
					bokszak = 24
					zeg(["BAM! Goede stoot!", "Paf! Die bokszak heeft er last van.", "Au, mijn hand! Maar wel sterk!"].pick_random())},
				{"p": Vector2(RW - 104, RH - 150), "t": "Water drinken", "f": func():
					energie = minf(100, energie + 4)
					zeg("Lekker koud water! Je bent weer wat wakkerder.")},
				{"p": Vector2(100, RH - 178), "t": "Bankje: even uitrusten", "f": func(): zeg("Je zit even op het bankje. Hard gewerkt!")}]},
	]}

	kamers.rcshop = {"stijl": "plank", "muur": "#1e3a5f", "geen_trap": true, "floors": [
		{"naam": "RC-vliegshop Ruud", "vast": [_r(RW / 2 - 160, 56, 320, 50), _r(40, 150, 70, 170), _r(RW - 110, 150, 70, 170)],
			"plekken": [{"p": Vector2(RW / 2, 142), "t": "Toonbank: RC-vliegtuigen kopen", "f": func(): paneel.emit("rc")},
				{"p": Vector2(150, 236), "t": "Vitrine bekijken", "f": func():
					zeg("In de vitrine: Mini Mus (€80), Turbo Zwaluw (€180) en Stunt Valk (€350). Prachtig!")},
				{"p": Vector2(RW - 150, 236), "t": "Met Ruud praten", "f": func():
					zeg(["Ruud: \"Vliegen doe je buiten! Druk op G als je een RC-vliegtuig hebt.\"",
						"Ruud: \"Probeer de RC-uitdaging maar eens. Vijf ringen, één batterij!\"",
						"Ruud: \"De Stunt Valk is mijn favoriet. Supersnel!\""].pick_random())}]},
	]}

	kamers.bank = {"stijl": "tile", "muur": "#14532d", "geen_trap": true, "floors": [
		{"naam": "Hal", "vast": [_r(40, 40, RW - 80, 50), _r(RW - 120, RH / 2 - 60, 90, 120)],
			"plekken": [{"p": Vector2(RW / 2, 120), "t": "Loket: naar je kluis", "f": func(): paneel.emit("kluis")},
				{"p": Vector2(RW - 140, RH / 2), "t": func():
						var m = bank_missie()
						if m == null: return "Grote kluisdeur"
						return "Naar de kluis" if m.cracked else "Kluis kraken (%d%%)" % int(m.crack),
					"f": func():
						var m = bank_missie()
						if m == null:
							zeg("Een enorme kluisdeur. Daar kom je niet zomaar in...")
							return
						if not m.alarm:
							m.alarm = true
							zeg("ALARM! Snel, kraak de kluis!")
						if not m.cracked:
							m.crack = minf(100, m.crack + 7)
							if m.crack >= 100:
								m.cracked = true
								zeg("De kluis is open!")
						else:
							vd = 1
							kpos = Vector2(80, RH / 2)
							zeg("Pak de geldzakken!")}]},
		{"naam": "De bankkluis", "vast": [_r(RW - 200, 40, 160, 40), _r(RW - 200, RH - 80, 160, 40)],
			"plekken": [{"p": Vector2(50, RH / 2), "t": "Terug naar de hal", "f": func():
					vd = 0
					kpos = Vector2(RW - 170, RH / 2)},
				_geldzak(0), _geldzak(1), _geldzak(2)]},
	]}


	kamers.terminal = {"stijl": "tile", "muur": "#2f4f6f", "geen_trap": true, "floors": [
		{"naam": func(): return "Luchthaven " + Stad.LANDEN[Stad.land].naam,
			"vast": [_r(30, 260, 170, 40), _r(26, 170, 330, 16), _r(440, 170, 174, 16), _r(256, 196, 94, 26),
				_r(350, 150, 6, 50), _r(440, 150, 6, 50), _r(470, 100, 70, 34), _r(40, 40, 150, 40), _r(220, 60, 110, 20),
				_r(470, 270, 140, 26), _r(560, 30, 70, 30)],
			"plekken": [
				{"p": Vector2(115, 330), "t": "Ticketbalie: vlucht boeken", "f": func(): paneel.emit("tickets")},
				{"p": Vector2(540, 326), "t": "Vertrekbord bekijken", "f": func():
					var regels := []
					for i in Stad.LANDEN.size():
						if i != Stad.land:
							regels.append("TA%d naar %s: op tijd" % [100 + i * 7, Stad.LANDEN[i].naam])
					zeg("Vertrek: " + " · ".join(regels))},
				{"p": Vector2(398, 236), "t": func(): return "Beveiliging" if controle < 1 else "Beveiliging (klaar)", "f": func():
					if ticket < 0:
						zeg("Je hebt nog geen ticket! Koop er eerst een bij de ticketbalie.")
					elif controle >= 1:
						zeg("Je bent al door de beveiliging. Loop door het poortje.")
					elif gezocht > 0:
						zeg("BIEP BIEP! De beveiliging herkent je: je wordt gezocht door de politie! Je mag niet vliegen.")
					else:
						controle = 1
						zeg("Tas op de band, jas uit, door het poortje... Geen piep! Alles in orde.")},
				{"p": Vector2(440, 117), "t": "Paspoortcontrole", "f": func():
					if controle < 1:
						zeg("Eerst door de beveiliging!")
					elif controle >= 2:
						zeg("Je paspoort heeft al een stempel. Ga naar de gate.")
					else:
						controle = 2
						zeg("*STEMPEL* Goede reis naar %s! Je vlucht vertrekt bij gate %d." % [Stad.LANDEN[ticket].naam, mijn_gate()])},
				{"p": Vector2(587, 96), "t": "Naar de gates", "f": func():
					if controle < 2:
						zeg("Laat eerst je paspoort zien bij de paspoortcontrole.")
					else:
						vd = 1
						kpos = Vector2(70, 360)
						khoek = 0.0
						zeg("Volg de gang naar gate %d. Neem de loopband, dan gaat het sneller!" % mijn_gate())},
				{"p": Vector2(115, 110), "t": "Taxfree: snoep kopen (€5)", "f": func():
					if geld < 5:
						zeg("Je hebt niet genoeg geld.")
					else:
						geld -= 5
						eten = minf(100, eten + 15)
						zeg("Mmm, een zak drop! (-€5)")}]},
	]}

	# Verdieping 1: de lange gang met de gates. Een tussenmuur zorgt dat je eerst helemaal naar
	# rechts loopt (over de loopband) en dan bovenlangs terug langs gate 3, 2 en 1.
	kamers.terminal.floors.append({"naam": "Gates", "vast": [_r(26, 196, 484, 10),
			_r(GATE_X[0] - 40, 34, 80, 26), _r(GATE_X[1] - 40, 34, 80, 26), _r(GATE_X[2] - 40, 34, 80, 26),
			_r(70, 130, 120, 16), _r(270, 130, 120, 16), _r(470, 130, 100, 16)],
		"plekken": [
			{"p": Vector2(60, 300), "t": "Terug naar de hal", "f": func():
				vd = 0
				kpos = Vector2(587, 110)},
			_gate_plek(0), _gate_plek(1), _gate_plek(2)]})
	# Verdieping 2: de slurf, een lange loopbrug naar de deur van het vliegtuig
	kamers.terminal.floors.append({"naam": func(): return "Loopbrug naar het vliegtuig (gate %d)" % mijn_gate(),
		"vast": [_r(26, 150, RW - 52, 10), _r(26, 262, RW - 52, 10)],
		"plekken": [
			{"p": Vector2(56, 210), "t": "Terug naar de gate", "f": func():
				vd = 1
				kpos = Vector2(GATE_X[mijn_gate() - 1], 92)},
			{"p": Vector2(592, 210), "t": "Instappen", "f": func():
				_maak_cabine()
				ga_binnen("cabine")
				zeg("Welkom aan boord van Turbo Air! Zoek stoel %s en ga zitten." % stoel)}]})

	kamers.cabine = {"stijl": "tile", "muur": "#cbd5e1", "geen_trap": true, "floors": [
		{"naam": func(): return "Turbo Air · vlucht naar " + Stad.LANDEN[maxi(ticket, 0)].naam,
			"vast": [], "plekken": []},
	]}

## Op je stoel in het vliegtuig: opstijgen, vliegen en landen. Daarna ben je in het andere land.
func _vlucht_tik() -> void:
	vlucht_t += 1
	kpos = stoel_plek(stoel)
	khoek = -PI / 2
	spel_min += 0.5  # tijdens de vlucht gaat de tijd sneller
	if toast_t > 0:
		toast_t -= 1
	var naam: String = Stad.LANDEN[ticket].naam
	match vlucht_t:
		1: zeg("Riemen vast! We gaan opstijgen...")
		150: zeg("We vliegen boven de wolken. Volgende halte: %s!" % naam)
		330: zeg("Er komt een stewardess langs met drinken en een koekje.")
		450: zeg("We gaan landen in %s. Riemen vast!" % naam)
	if vlucht_t >= VLUCHT_DUUR:
		var naar := ticket
		vlucht_t = -1
		raam_kijken = false
		call("reis_naar", naar)


const GATE_X := [120.0, 320.0, 520.0]   ## gate 1, 2 en 3 in de gang (verdieping 1 van de terminal)
const LOOPBAND := Rect2(110, 290, 400, 44)  ## loopband in de gang: daarop ga je vanzelf sneller naar rechts


## Bij welke gate vertrekt jouw vlucht? Gate 1 = Turbo Stad, 2 = Megastad, 3 = Palmeiland.
func mijn_gate() -> int:
	return maxi(ticket, 0) + 1


func _gate_plek(g: int) -> Dictionary:
	return {"p": Vector2(GATE_X[g], 82),
		"t": func(): return "Gate %d: instappen" % (g + 1) if g + 1 == mijn_gate() else "Gate %d: naar %s" % [g + 1, Stad.LANDEN[g].naam],
		"f": func():
			if g + 1 != mijn_gate():
				zeg("Dit is niet jouw gate! Jouw vlucht naar %s vertrekt bij gate %d." % [Stad.LANDEN[maxi(ticket, 0)].naam, mijn_gate()])
			else:
				vd = 2
				kpos = Vector2(80, 210)
				khoek = 0.0
				zeg("Instapkaart gescand: biep! Loop door de slurf naar het vliegtuig.")}


func stoel_rect(code: String) -> Rect2:
	var rij := int(code.left(-1))
	var letter := code.right(1)
	return Rect2(Vector2(STOEL_X[STOEL_LETTERS.find(letter)], 40 + (rij - 10) * 70), STOEL_MAAT)


func stoel_plek(code: String) -> Vector2:
	return stoel_rect(code).get_center()


static func is_raamstoel(code: String) -> bool:
	return code.ends_with("A") or code.ends_with("K")


func alle_stoelen() -> Array:
	var a := []
	for rij in STOEL_RIJEN:
		for l in STOEL_LETTERS:
			a.append("%d%s" % [rij, l])
	return a


## Wie zitten er al? Elke keer als je een vlucht gaat boeken, is het anders.
func maak_bezet() -> void:
	bezet.clear()
	for c in alle_stoelen():
		if randf() < 0.4:
			bezet.append(c)


## De cabine: alle stoelen zijn vast, behalve die van jou (daar ga je op zitten).
func _maak_cabine() -> void:
	var vast := []
	for c in alle_stoelen():
		if c != stoel:
			vast.append(stoel_rect(c))
	kamers.cabine.floors[0].vast = vast
	kamers.cabine.floors[0].plekken = [{"p": stoel_plek(stoel),
		"t": func():
			if vlucht_t < 0:
				return "Stoel %s: gaan zitten" % stoel
			if is_raamstoel(stoel):
				return "Stoppen met kijken" if raam_kijken else "Uit het raampje kijken"
			return "Je zit op %s. Geniet van de vlucht!" % stoel,
		"f": func():
			if vlucht_t < 0:
				vlucht_t = 0
				raam_kijken = false
			elif is_raamstoel(stoel):
				raam_kijken = not raam_kijken
			else:
				zeg("Je zit niet bij het raam. Volgende keer een raamstoel (A of K) kiezen!")}]


func koop_ticket(n: int, gekozen := "") -> void:
	var prijs: int = Stad.LANDEN[n].prijs
	if n == Stad.land:
		zeg("Daar ben je al!")
	elif geld < prijs:
		zeg("Een ticket kost €%d. Je hebt €%d." % [prijs, geld])
	else:
		geld -= prijs
		ticket = n
		controle = 0
		if gekozen != "":
			stoel = gekozen
		zeg("Ticket naar %s gekocht (-€%d)! Ga nu door de beveiliging." % [Stad.LANDEN[n].naam, prijs])


func bank_missie():
	return missie if missie != null and missie.get("bank", false) else null


func _geldzak(k: int) -> Dictionary:
	return {"p": Vector2(200 + k * 120, RH / 2),
		"t": func():
			var m = bank_missie()
			return "Geldzak pakken" if m != null and not m.bags[k] else "Lege plek",
		"f": func():
			var m = bank_missie()
			if m == null or m.bags[k]:
				return
			m.bags[k] = true
			zeg("Geldzak %d/3!" % m.bags.count(true))}
