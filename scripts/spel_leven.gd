class_name SpelLeven
extends SpelBasis
## Deel 2 van de spelwereld: de klok, dag en nacht, stamina (eten), slaap en leven,
## het ziekenhuis, de haai, de garage (upgrades), eigen garages, kleding en de toeter.


const ZIEKENHUIS_AUTO := Vector2(25 * T + T / 2.0, 22 * T + T / 2.0)
const THUIS_AUTO := Vector2(9 * T + T / 2.0, 12 * T + T / 2.0)
const GEVANGENIS_DEUR := Vector2(82 * T + T / 2.0, 13 * T + T / 2.0)
const GEVANGENIS_WEG := Vector2i(81, 13)
const GYM := Vector2(31 * T + 16, 14.5 * T)  ## voor de deur van de sportschool
const FASTFOOD := Vector2(92 * T, 42 * T + T / 2.0)   ## deur van Turbo Burger (op de stoep boven het blok)
const RCSHOP := Vector2(45 * T + T / 2.0, 15 * T + T / 2.0)
const BANK := Vector2(50 * T + T / 2.0, 53 * T + T / 2.0)
const VILLA := Vector2(42.5 * T, 21 * T)     ## deur van Villa Bram (op Palmeiland, Stad.VILLA_LAND)
const RHUIS := Vector2(18.5 * T, 61 * T)     ## deur van het huis van Ronnie (in Megastad, Stad.RHUIS_LAND)
const LAND_BORD := Vector2(103.5 * T, 27 * T)  ## klussenbord tegenover de terminal (in Megastad en op Palmeiland)
const STEIGER := Vector2(T / 2.0, 44 * T + T / 2.0)
const MISSIEBORD := Vector2(10 * T + T / 2.0, 5 * T + T / 2.0)
const BRIEVENBUS := Vector2(10 * T + T / 2.0, 13 * T + T / 2.0)
## Luchthaven (Oost): hangar, heliwinkel en heliplatforms. Het kleine vliegveld is nu een parkeerplaats.
const HANGAR := Vector2(111 * T + 18, 36 * T)        ## deur van de hangar (oostkant), hier koop je een vliegtuig
const VLIEGTUIG_PLEK := Vector2(116 * T, 35.6 * T)   ## daar staat je gekochte vliegtuig
const HELIPLATFORMS := [Vector2(113.5 * T, 6.5 * T), Vector2(116.5 * T, 6.5 * T), Vector2(119.5 * T, 6.5 * T)]
const HELIWINKEL := Vector2(111 * T, 7.6 * T)
const TERMINAL := Vector2(106 * T - 14, 21 * T)      ## ingang van de terminal, aan de straat

## Upgrades in de garage: prijs per niveau
const UPS := [
	{"k": "motor", "n": "Motor", "d": "Hogere topsnelheid en sneller optrekken.", "p": [100, 200, 350]},
	{"k": "turbo", "n": "Turbo", "d": "Turbo duurt langer, laadt sneller op en gaat harder.", "p": [80, 160, 300]},
	{"k": "pantser", "n": "Pantser", "d": "Je auto krijgt minder schade bij botsingen.", "p": [120, 220, 380]},
	{"k": "banden", "n": "Sportbanden", "d": "Beter sturen en minder slippen.", "p": [60, 120, 220]},
]
const TYPE_NAMEN := {"sedan": "Auto", "sport": "Sportauto", "taxi": "Taxi", "van": "Busje", "truck": "Vrachtwagen", "bus": "Bus"}
const KLEUR_NAMEN := {"#e8412c": "rood", "#2f80ed": "blauw", "#27ae60": "groen", "#ffd23f": "geel",
	"#9b51e0": "paars", "#ff7ab0": "roze", "#111827": "zwart", "#ffffff": "wit"}

var spel_min := 12.0 * 60     ## spelklok in minuten (1 seconde = 1 spelminuut)
var tas := 0                  ## maaltijden in je tas
var koelkast := 2             ## maaltijden in je koelkast
var kluis := 0                ## geld in je kluis
var _moe_gewaarschuwd := false
var water_t := 0              ## hoe lang je al zwemt
var haai = null               ## Dictionary (x, y, a, cd) of null
var haai_at_politie := false  ## voor de missie "Haaienmaatje"
var personage := 0            ## 0 = jij, 1 = Rappe Ronnie, 2 = Baas Bram
var ronnie_huis := false      ## heeft Ronnie zijn huis gekocht?
var sloten := {}              ## voorkomt dat een deur steeds opnieuw opengaat
var garages := [              ## eigen garages bij de huizen (elk in zijn eigen land)
	{"eigenaar": 0, "n": "jouw garage", "pos": Vector2(9 * T + T / 2.0, 14 * T + T / 2.0), "autos": [], "land": 0},
	{"eigenaar": 2, "n": "de garage van Bram", "pos": Vector2(45 * T, 23.5 * T), "autos": [], "land": Stad.VILLA_LAND},
	{"eigenaar": 1, "n": "de garage van Ronnie", "pos": Vector2(21 * T, 63.5 * T), "autos": [], "land": Stad.RHUIS_LAND},
]
var garage_nu := -1           ## welke eigen garage open is (voor het venster)
var _garage_bij := -1
var rugtas := [null, null, null]  ## bewaarde outfits (wisselen met B)
var _rugtas_keuze := -1
var _omkleed_pauze := 0
var toeter_t := 0

## Het weer: wisselt vanzelf elke paar speluren. De weergaven lezen regen, mist en
## bewolking (allemaal 0..1) en die schuiven langzaam naar het doel, zodat het
## niet ineens begint te gieten.
const WEER_SOORTEN := {
	#            kans, bewolking, regen, mist
	"helder":   [0.42, 0.0, 0.0, 0.0],
	"bewolkt":  [0.24, 0.75, 0.0, 0.0],
	"regen":    [0.18, 1.0, 1.0, 0.25],
	"onweer":   [0.07, 1.0, 1.0, 0.15],
	"mist":     [0.09, 0.5, 0.0, 1.0],
}
var weer := "helder"
var weer_t := 0.0             ## speluren tot het weer weer wisselt
var bewolking := 0.0
var regen := 0.0
var mist := 0.0
var bliksem := 0.0            ## flits van de bliksem (1 = net ingeslagen, zakt snel naar 0)
var bliksem_nr := 0           ## telt de inslagen (zo zien de weergaven dat er een nieuwe is)
var _bliksem_t := 0           ## tikken tot de volgende inslag
var _flikker := false         ## moet de flits nog één keer opflikkeren?
var _donder := []             ## [tikken tot de donder, hoe hard] per inslag


func _init() -> void:
	super()
	# De klok begint op de echte tijd van nu, net als in het origineel
	var nu := Time.get_time_dict_from_system()
	spel_min = nu.hour * 60 + nu.minute
	weer_t = randf_range(1.0, 3.0)  # eerst nog even helder


## Elke tik: het weer langzaam naar het doel laten schuiven, en af en toe wisselen.
func _weer_tik() -> void:
	weer_t -= 1.0 / 3600.0  # 1 tik = 1/60 spelminuut
	if weer_t <= 0:
		zet_weer(_kies_weer())
	var doel: Array = WEER_SOORTEN[weer]
	var stap := 1.0 / 1800.0  # in ~30 seconden van helemaal niets naar helemaal vol
	bewolking = move_toward(bewolking, doel[1], stap)
	regen = move_toward(regen, doel[2], stap)
	mist = move_toward(mist, doel[3], stap)
	_onweer_tik()
	# De weg wordt snel nat en droogt langzaam op
	nat = move_toward(nat, 1.0 if regen > 0.3 else 0.0, stap if regen > 0.3 else stap / 4.0)


## Bliksem en donder. Licht gaat sneller dan geluid: hoe verder weg de inslag,
## hoe later je de donder hoort (en hoe zachter).
func _onweer_tik() -> void:
	# De flits flikkert even (twee keer fel) en dooft dan uit
	if bliksem > 0:
		bliksem = maxf(0, bliksem - 0.06)
		if _flikker and bliksem < 0.6:
			_flikker = false
			bliksem = 0.95
	for d in _donder:
		d[0] -= 1
		if d[0] == 0:
			geluid.emit("donder%.2f" % d[1])
	_donder = _donder.filter(func(d): return d[0] > 0)
	if weer != "onweer" or regen < 0.6:
		return
	_bliksem_t -= 1
	if _bliksem_t <= 0:
		_bliksem_t = randi_range(360, 900)  # 6 tot 15 seconden
		bliksem = 1.0
		_flikker = true
		bliksem_nr += 1
		var afstand := randf()  # 0 = vlakbij, 1 = ver weg
		_donder.append([int(30 + afstand * 150), 1.0 - afstand * 0.6])


## Waar vallen de schaduwen (voor 2D)? x en y = hoeveel pixels de schaduw opschuift per
## pixel hoogte, z = hoe donker (0 = geen schaduw). Dezelfde zonnebaan als in 3D
## (op om 7 uur, onder om 18 uur); bij bewolking zijn schaduwen zwakker.
func schaduw() -> Vector3:
	var t := (fmod(spel_min, 1440) / 60.0 - 7.0) / 11.0
	var hoogte := sin(t * PI) * deg_to_rad(62)
	var draai := lerpf(deg_to_rad(100), deg_to_rad(-100), t)
	var sterk := clampf(rad_to_deg(hoogte) / 8.0, 0, 1) * (1.0 - 0.75 * bewolking)
	var lengte := minf(1.0 / tan(maxf(hoogte, deg_to_rad(14))), 1.2)  # laag bij de horizon niet eindeloos lang
	return Vector3(-sin(draai) * lengte, -cos(draai) * lengte, sterk)


## Een icoontje voor de HUD.
func weer_icoon() -> String:
	match weer:
		"bewolkt": return "☁️"
		"regen": return "🌧️"
		"onweer": return "⛈️"
		"mist": return "🌫️"
	return "🌙" if donker() > 0.5 else "☀️"


func _kies_weer() -> String:
	var r := randf()
	for k in WEER_SOORTEN:
		r -= WEER_SOORTEN[k][0]
		if r <= 0 and k != weer:
			return k
	return "helder"


## Zet het weer (ook handig om te testen). Het duurt 2 tot 5 speluren.
func zet_weer(soort: String) -> void:
	if soort == "regen" and weer != "regen":
		melding.emit("Het begint te regenen! De weg wordt glad.")
	elif soort == "onweer" and weer != "onweer":
		melding.emit("Onweer! Blijf maar in je auto.")
		_bliksem_t = 240
	elif soort == "mist" and weer != "mist":
		melding.emit("Er komt mist opzetten...")
	weer = soort
	weer_t = randf_range(2.0, 5.0)


## Hoe donker is het? 0 = dag, 1 = nacht (met schemer ertussen).
func donker() -> float:
	var h := fmod(spel_min, 1440) / 60.0
	if h >= 8.5 and h <= 16.5:
		return 0.0
	if h > 16.5 and h < 18:
		return (h - 16.5) / 1.5
	if h >= 7 and h < 8.5:
		return 1 - (h - 7) / 1.5
	return 1.0


func klok_tekst() -> String:
	var m := int(spel_min) % 1440
	return "%02d:%02d" % [m / 60, m % 60]


func dag() -> int:
	return int(spel_min / 1440)


## Een slot: geeft true als de deur nu open mag (en zet het slot dan dicht).
## Het slot gaat pas weer open als je verder weg bent dan "weg".
func _deur(naam: String, plek: Vector2, dichtbij: float, weg: float) -> bool:
	var d := pos.distance_to(plek)
	if d > weg:
		sloten[naam] = false
	if d < dichtbij and not sloten.get(naam, false):
		sloten[naam] = true
		return true
	return false


# ------------------------------------------------------------------ leven, eten en slaap

func _leven_tik() -> void:
	energie = maxf(0, energie - 100.0 / (18 * 60 * 60))
	if energie < 30 and not _moe_gewaarschuwd:
		_moe_gewaarschuwd = true
		melding.emit("Je wordt moe... ga slapen!")
	if energie < 12 and knipper <= 0 and randf() < 0.006:
		knipper = 40
	if knipper > 0:
		knipper -= 1
	if leven <= 0:
		_einde("ko")


## Eten geeft stamina-punten. Genoeg punten = een niveau hoger (net als in de sportschool):
## dan kun je langer rennen. Elk niveau vraagt meer punten (100, 200, 300...).
func sta_nodig() -> float:
	return 100.0 * (fit.sta + 1)


func eet(punten: float) -> void:
	if fit.sta >= FIT_MAX:
		return
	sta_xp += punten
	while fit.sta < FIT_MAX and sta_xp >= sta_nodig():
		sta_xp -= sta_nodig()
		fit.sta += 1
		melding.emit("Meer stamina! Je kunt nu langer rennen (niveau %d van %d)" % [fit.sta, FIT_MAX])
	if fit.sta >= FIT_MAX:
		sta_xp = 0


## Slapen: leven en slaap vol, en je wordt om 07:00 wakker.
func slapen() -> void:
	leven = 100
	energie = 100
	_moe_gewaarschuwd = false
	if gezocht > 0:
		gezocht = 0
		politie.clear()
	var h := fmod(spel_min, 1440) / 60.0
	spel_min = floorf(spel_min / 1440) * 1440 + (1440 if h >= 7 else 0) + 7 * 60
	zeg("Goedemorgen! Het is 07:00. Leven en slaap vol.")


## Een tekstje binnen (in een huis of winkel). SpelBinnen vult dit in.
func zeg(tekst: String) -> void:
	melding.emit(tekst)


## Opslaan en berichtjes sturen worden in Spel ingevuld.
func opslaan() -> void:
	pass


func sms(_wie: String, _tekst: String, _stil := false) -> void:
	pass


func _ziekenhuis_tik() -> void:
	if _deur("ziekenhuis", ZIEKENHUIS, 32, 60):
		if leven >= 100:
			melding.emit("Je bent kerngezond!")
		elif geld >= 30:
			geld -= 30
			leven = 100
			melding.emit("Dokter: helemaal beter! -€30")
		else:
			melding.emit("Een behandeling kost €30")


# ------------------------------------------------------------------ water en de haai

func _haai_tik() -> void:
	var lucht := vliegend()
	var ik_in_water := stad.tegel_op(pos) == Stad.WATER and not lucht
	if ik_in_water:
		water_t += 1
		if water_t == 60:
			melding.emit("Pas op, niet te lang zwemmen!")
	else:
		water_t = maxi(0, water_t - 4)
	for c in politie:
		if c.water_tijd > 0 and randf() < 0.02:
			rimpels.append({"pos": Vector2(c.x, c.y), "t": 30})
	# Prooi: jij (als je al even zwemt) en politieauto's in het water
	var prooi: Array = []
	if water_t > 0 and ik_in_water:
		prooi.append(null)  # null = jij
	var honger := water_t > 300
	for c in politie:
		if stad.tegel_op(Vector2(c.x, c.y)) == Stad.WATER:
			prooi.append(c)
			if c.water_tijd > 300:
				honger = true
	if honger and haai == null and not prooi.is_empty():
		var eerste = prooi[0]
		for q in prooi:
			if (q == null and water_t > 300) or (q != null and q.water_tijd > 300):
				eerste = q
				break
		var o: Vector2 = pos if eerste == null else Vector2(eerste.x, eerste.y)
		var h := o
		for k in 30:
			var r := randf() * TAU
			h = o + Vector2(cos(r), sin(r)) * 320
			if stad.tegel_op(h) == Stad.WATER:
				break
		haai = {"x": h.x, "y": h.y, "a": 0.0, "cd": 0}
		melding.emit("Een haai!!")
	if haai != null:
		var hp := Vector2(haai.x, haai.y)
		var doel = null
		var td := 1e9
		for q in prooi:
			var qp: Vector2 = pos if q == null else Vector2(q.x, q.y)
			if qp.distance_to(hp) < td:
				td = qp.distance_to(hp)
				doel = q
		if prooi.is_empty():
			# niemand meer in het water: de haai zwemt weg
			var weg := pos - hp
			haai.a = atan2(-weg.y, -weg.x)
			haai.x += cos(haai.a) * 3
			haai.y += sin(haai.a) * 3
			var t := stad.tegel_op(Vector2(haai.x, haai.y))
			if weg.length() > 520 or (t != Stad.WATER and t != Stad.MUUR):
				haai = null
		else:
			var dp: Vector2 = pos if doel == null else Vector2(doel.x, doel.y)
			var dv := dp - hp
			if haai.cd > 0:
				haai.cd -= 1
				haai.a = atan2(-dv.y, -dv.x)
			else:
				haai.a = atan2(dv.y, dv.x) + sin(Time.get_ticks_msec() / 300.0) * 0.3
			var sp := 2.0 if haai.cd > 0 else 2.7
			var nieuw := hp + Vector2(cos(haai.a), sin(haai.a)) * sp
			if stad.tegel_op(nieuw) == Stad.WATER:
				haai.x = nieuw.x
				haai.y = nieuw.y
			if td < 26 and haai.cd == 0:
				haai.cd = 120
				if doel == null:
					doe_pijn(25, "HAP!")
					melding.emit("De haai bijt! Snel naar de kant!")
					snelheid *= 0.3
				else:
					haai_at_politie = true
					politie.erase(doel)
					gezocht = maxi(0, gezocht - 1)
					kalm = 0
					zweef(dp, "HAP!")
					for k in 6:
						rimpels.append({"pos": dp + Vector2(randf() - 0.5, randf() - 0.5) * 30, "t": 40})
					melding.emit("De haai heeft een politieauto gepakt!" if gezocht > 0 else "De haai pakte de laatste politie. Je bent vrij!")
		if haai != null and randf() < 0.3:
			rimpels.append({"pos": Vector2(haai.x, haai.y) - Vector2(cos(haai.a), sin(haai.a)) * 14, "t": 30})
	for i in range(rimpels.size() - 1, -1, -1):
		rimpels[i].t -= 1
		if rimpels[i].t <= 0:
			rimpels.remove_at(i)


# ------------------------------------------------------------------ garage (upgrades)

func reparatie_prijs() -> int:
	return ceili((100 - auto_hp) / 5.0) * 3


func repareer() -> void:
	var p := reparatie_prijs()
	if auto_hp < 100 and geld >= p:
		geld -= p
		auto_hp = 100


func koop_upgrade(i: int) -> void:
	var u: Dictionary = UPS[i]
	var l: int = upgrades[u.k]
	if l < 3 and geld >= u.p[l]:
		geld -= u.p[l]
		upgrades[u.k] += 1


## Eigen garages: rij erin om je auto te bewaren, loop erheen om er een uit te halen.
func _eigen_garage_ok(g: Dictionary) -> bool:
	return g.eigenaar == personage and (g.eigenaar != 1 or ronnie_huis)


func _garages_tik() -> void:
	var bij := -1
	for i in garages.size():
		if garages[i].land == Stad.land and garages[i].pos.distance_to(pos) < 36:
			bij = i
	if bij < 0:
		_garage_bij = -1
		return
	if bij == _garage_bij:
		return
	_garage_bij = bij
	var g: Dictionary = garages[bij]
	if not _eigen_garage_ok(g):
		if g.eigenaar == 1 and not ronnie_huis:
			melding.emit("Deze garage hoort bij het huis dat te koop staat")
		else:
			melding.emit("Dit is %s, niet de jouwe" % g.n)
		return
	if not te_voet and soort == "auto":
		if snelheid.length() > 2.5:
			_garage_bij = -1
			return
		if g.autos.size() >= 3:
			melding.emit("Je garage is vol (3 auto's). Haal er eerst een uit.")
			return
		g.autos.append({"type": auto_type, "kleur": auto_kleur.to_html(false), "hp": auto_hp})
		te_voet = true
		snelheid = Vector2.ZERO
		pos = _dichtstbij_vrij(g.pos + Vector2(T, 0))
		melding.emit("Auto netjes in %s gezet!" % g.n)
		opslaan()
	elif te_voet:
		garage_nu = bij
		paneel.emit("eigen_garage")


func haal_uit_garage(k: int) -> void:
	var g: Dictionary = garages[garage_nu]
	var c: Dictionary = g.autos[k]
	g.autos.remove_at(k)
	if mijn_auto != null:
		_parkeer(mijn_auto)
		mijn_auto = null
	soort = "auto"
	auto_type = c.type
	auto_kleur = Color(c.kleur)
	auto_hp = c.hp
	pos = g.pos
	hoek = PI / 2
	_stap_in()
	melding.emit("Daar gaan we!")
	opslaan()


# ------------------------------------------------------------------ kleding en kluis

func outfit_naam(o: Dictionary) -> String:
	return "%s shirt%s" % [KLEUR_NAMEN.get(o.shirt, "kleur"), "" if o.hat == "geen" else " + " + o.hat]


## B: wissel naar de volgende outfit uit je rugtas. Uit het zicht = vermomd!
func wissel_outfit() -> void:
	var lijst := []
	for i in rugtas.size():
		if rugtas[i] != null:
			lijst.append(i)
	if lijst.is_empty():
		melding.emit("Je rugtas is leeg. Stop outfits erin bij je kledingkast thuis!")
		return
	if not te_voet:
		melding.emit("Stap eerst uit om je om te kleden")
		return
	_rugtas_keuze = lijst[(lijst.find(_rugtas_keuze) + 1) % lijst.size()]
	outfit.merge(rugtas[_rugtas_keuze], true)
	zweef(pos, "Omgekleed!")
	if gezocht > 0:
		var gezien := false
		for c in politie:
			if Vector2(c.x, c.y).distance_to(pos) < T * 6:
				gezien = true
		if _omkleed_pauze > 0:
			melding.emit("Je bent net al omgekleed, de politie trapt er niet nog een keer in!")
		elif gezien:
			melding.emit("De politie zag je omkleden! Eerst uit het zicht gaan.")
		else:
			gezocht = 0
			politie.clear()
			_omkleed_pauze = 1800
			melding.emit("Vermomd! De politie herkent je niet meer")
	else:
		melding.emit("Omgekleed: " + outfit_naam(outfit))
	opslaan()


func kluis_zet(n: int) -> void:
	geld -= n
	kluis += n


# ------------------------------------------------------------------ toeter

func toeter() -> void:
	if te_voet or is_lucht(soort):
		if te_voet:
			melding.emit("Een toeter werkt alleen in een auto")
		return
	if toeter_t > 0:
		return
	toeter_t = 22
	geluid.emit("toeter_" + auto_type)
	zweef(pos + Vector2(0, -34), "TOET TOET!")
	var n := 0
	for p in voetgangers:
		if n >= 2:
			break
		if p.down == 0 and not p.in_auto and Vector2(p.x, p.y).distance_to(pos) < 150:
			zweef(Vector2(p.x, p.y - 20), ["Schrik!", "Hé!", "Ahh!"][n % 3])
			n += 1
	for c in autos:
		if Vector2(c.x, c.y).distance_to(pos) < 130 and randf() < 0.5:
			zweef(Vector2(c.x, c.y - 20), "Ja ja, rustig!")
			break
