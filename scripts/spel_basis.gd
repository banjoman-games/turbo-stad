class_name SpelBasis
extends Node
## Deel 1 van de spelwereld: de stad, rijden, lopen, verkeer, voetgangers,
## politie en gadgets.
##
## De spelwereld is verdeeld over vijf scripts die op elkaar voortbouwen
## ("extends"): SpelBasis -> SpelLeven -> SpelBinnen -> SpelVervoer -> Spel.
## Elk script krijgt alles van het vorige erbij. Zo blijft elk bestand overzichtelijk.
##
## De 2D- en de 3D-weergave lezen alleen wat hier staat en tekenen het.
## Alle afstanden zijn in pixels, net als in het HTML-spel (1 tegel = 56 pixels).
## _physics_process loopt 60 keer per seconde, dus "1 tik" = 1/60 seconde.

signal bericht(tekst: String)  ## de opdracht bovenin beeld
signal melding(tekst: String)  ## een korte pop-up in het midden
signal gepakt(titel: String, tekst: String)      ## GEPAKT! of K.O.
signal paneel(soort: String)                     ## open een venster (kluis, garage, telefoon...)
signal reizen                                   ## je vliegt naar een ander land: main laadt de wereld opnieuw
signal geluid(naam: String)   ## vraag om een geluidje ("toeter_<type>", "munt", "pakket")

const T := Stad.T
const NX := Stad.NX
const NY := Stad.NY

## Soorten auto's: lengte, breedte, snelheidsfactor en topsnelheidsfactor
const AUTO_TYPES := {
	"sedan": {"L": 42, "W": 22, "sp": 1.0, "max": 1.0},
	"sport": {"L": 44, "W": 21, "sp": 1.35, "max": 1.3},
	"taxi": {"L": 42, "W": 22, "sp": 1.05, "max": 1.0},
	"van": {"L": 50, "W": 25, "sp": 0.9, "max": 0.9},
	"truck": {"L": 60, "W": 27, "sp": 0.72, "max": 0.75},
	"bus": {"L": 72, "W": 27, "sp": 0.7, "max": 0.7},
}
const AUTO_KLEUREN := ["#2f80ed", "#27ae60", "#f2c94c", "#9b51e0", "#f2994a", "#eeeeee", "#56ccf2", "#333a44"]
const SPELER_KLEUR := Color("#e8412c")
const RICHTING := {"d": Vector2i(0, 1), "u": Vector2i(0, -1), "l": Vector2i(-1, 0), "r": Vector2i(1, 0)}
## Punten rond de auto waarmee we kijken of hij ergens tegenaan botst
const BOTS_PUNTEN := [
	Vector2(14, 0), Vector2(-14, 0), Vector2(0, 14), Vector2(0, -14),
	Vector2(10.5, 10.5), Vector2(-10.5, 10.5), Vector2(10.5, -10.5), Vector2(-10.5, -10.5),
]
## Belangrijke plekken (voor de minikaart en latere stappen)
const DEPOT := Vector2(17 * T + T / 2.0, 5 * T + T / 2.0)
const THUIS := Vector2(10 * T + T / 2.0, 12 * T + T / 2.0)
const WINKEL := Vector2(44.4 * T, 47 * T + T / 2.0)   ## ingang van het winkelcentrum (onder blok 5,5)
const ZIEKENHUIS := Vector2(26 * T + T / 2.0, 21 * T + T / 2.0)
const GARAGE := Vector2(49 * T + T / 2.0, 13 * T + T / 2.0)
const POLITIEBUREAUS := [
	Vector2(34 * T + T / 2.0, 37 * T + T / 2.0),
	Vector2(66 * T + T / 2.0, 21 * T + T / 2.0),
	Vector2(10 * T + T / 2.0, 69 * T + T / 2.0),
]
const PLAATSEN := ["de bakker", "het ziekenhuis", "de school", "de pizzeria", "het station",
	"de bibliotheek", "de dierentuin", "het stadion", "de haven", "het museum"]

## Een auto in het verkeer.
## Een eigen klasse met getypeerde velden is veel sneller dan een Dictionary,
## omdat Godot niet steeds hoeft te zoeken naar een sleutel als "x".
class Auto:
	var tx := 0          ## tegel waar hij nu is
	var ty := 0
	var x := 0.0         ## positie in pixels
	var y := 0.0
	var a := 0.0         ## hoek
	var d := "r"         ## rijrichting: u, d, l of r
	var sp := 0.0        ## gewone snelheid
	var v := 0.0         ## huidige snelheid
	var kleur := Color.WHITE
	var type := "sedan"
	var half_l := 21.0   ## halve lengte
	var wacht := 0
	var spook := 0
	var vlucht := false     ## vlucht na een ongeluk (rijdt harder, remt niet)
	var aangehouden := 0    ## tikken dat de politie hem nog vasthoudt
	var roekeloos := false  ## rijdt zo een voetganger aan


## Een voetganger.
class Ped:
	var x := 0.0
	var y := 0.0
	var a := 0.0
	var kleur := Color.WHITE
	var loop := 0.0      ## voor zwaaiende benen
	var run := 0         ## tikken dat hij nog wegrent
	var down := 0        ## tikken dat hij nog omgevallen ligt
	var rot := 0.0       ## hoe hij op de grond ligt
	var dir := -1        ## looprichting (0-3), -1 = nog kiezen
	var sp := 0.0
	var wait := 0
	var crossing := false
	var bestuurder := false
	var boef := false          ## een dief die iemand gaat beroven
	var eigen_kleur := Color.WHITE
	var doelwit: Ped = null    ## wie de dief wil beroven
	var jaag_t := 0
	var arrest := 0            ## tikken dat hij nog opgepakt is
	var beroofd_t := 0         ## net beroofd: even niet nog eens
	var taxi := false          ## staat te zwaaien: "Taxi!"
	var in_auto := false       ## zit als passagier in jouw taxi


## Een politieauto die achter een auto uit het verkeer aan zit.
class NpcPolitie:
	var x := 0.0
	var y := 0.0
	var a := -PI / 2
	var v := 0.0
	var doel: Auto = null
	var pad: Array[Vector2i] = []
	var pad_teller := 0
	var leven := 3600
	var klaar := false


## Een politieauto die achter je aan zit.
class Politie:
	var x := 0.0
	var y := 0.0
	var a := -PI / 2
	var v := 0.0
	var stun := 0                       ## tikken dat hij nog uitgeschakeld is
	var pad: Array[Vector2i] = []       ## de route naar jou (in tegels)
	var pad_teller := 0                 ## wanneer hij de route opnieuw uitrekent
	var water_tijd := 0


## Politiebureaus: tegel waar de politie uitrukt, en de parkeerplek voor jouw auto
const STATIONS := [Vector2i(33, 36), Vector2i(65, 20), Vector2i(9, 68)]
const STATION_AUTO := [
	Vector2(33 * T + T / 2.0, 38 * T + T / 2.0),
	Vector2(65 * T + T / 2.0, 22 * T + T / 2.0),
	Vector2(9 * T + T / 2.0, 70 * T + T / 2.0),
]
const LAK := ["#e8412c", "#27ae60", "#f2c94c", "#9b51e0", "#f2994a", "#56ccf2", "#ff7ab0"]

## Alles wat je in de winkel kunt kopen. q = hoeveel je er per keer krijgt.
const GAD := [
	{"k": "ballon", "n": "Waterballon", "p": 40, "q": 5, "d": "Gooi vooruit. Een geraakte politieauto staat even stil."},
	{"k": "olie", "n": "Oliespoor", "p": 50, "q": 3, "d": "Laat een gladde plek achter. Politie slipt erop."},
	{"k": "rook", "n": "Rookbom", "p": 80, "q": 2, "d": "Grote rookwolk. Politie in de buurt raakt je kwijt (1 ster minder)."},
	{"k": "burger", "n": "Hamburger", "p": 15, "q": 0, "d": "Meteen opeten: stamina +50, leven +10."},
	{"k": "spuit", "n": "Nieuwe lak", "p": 150, "q": 0, "d": "Je auto krijgt een andere kleur. Alle sterren weg!"},
	{"k": "tas", "n": "Boodschappen", "p": 25, "q": 0, "d": "3 maaltijden. Leg ze thuis in de koelkast."},
	{"k": "koffie", "n": "Koffie", "p": 10, "q": 0, "d": "Je bent weer wat wakkerder (slaap +35)."},
	{"k": "helm", "n": "Helm", "p": 60, "q": 0, "d": "Je krijgt 25% minder schade."},
	{"k": "vest", "n": "Beschermvest", "p": 120, "q": 0, "d": "Je krijgt 35% minder schade."},
	{"k": "para", "n": "Parachute", "p": 90, "q": 0, "d": "Spring uit je vliegtuig: druk op E in de lucht."},
]
const GOOI_GADGETS := ["ballon", "olie", "rook"]
const GADGET_NAMEN := {"ballon": "Waterballon", "olie": "Oliespoor", "rook": "Rookbom"}

var stad := Stad.new()
var verkenmodus := false
var _tik := 0

# --- politie
var gezocht := 0           ## aantal sterren (0-5)
var nat := 0.0             ## hoe nat de weg is (0..1), zie het weer in SpelLeven
var kalm := 0              ## tikken dat de politie je niet heeft gezien
var bust := 0.0            ## hoe vol de "gepakt"-balk is (0-100)
var politie: Array[Politie] = []
var _raak_teller := 0
var _spawn_pauze := 0
var _gepakt := false
var _astar := AStarGrid2D.new()
var npc_politie: Array[NpcPolitie] = []
var politie_vliegtuig = null   ## Dictionary (x, y, a, sp) of null; wordt bestuurd in SpelVervoer
var _gebeurtenis_t := 900

# --- gadgets
var voorraad := {"ballon": 0, "olie": 0, "rook": 0, "helm": 0, "vest": 0, "para": 0}
var gekozen := 0           ## welk gadget je nu vasthebt (index in GOOI_GADGETS)
var ballonnen: Array[Dictionary] = []    ## pos, vel, t
var olievlekken: Array[Dictionary] = []  ## pos, t
var rookwolken: Array[Dictionary] = []   ## pos, t
var rimpels: Array[Dictionary] = []      ## kringen in het water: pos, t
var wrakken: Array[Dictionary] = []      ## kapotte auto's: pos, hoek, type

# --- de speler
var pos := Vector2(T * 1.5, T * 12)
var hoek := -PI / 2  ## richting in radialen (0 = naar rechts, PI/2 = naar beneden)
var snelheid := Vector2.ZERO
var turbo := 1.0     ## turbotank, van 0 tot 1
var boost_actief := false  ## rijdt de speler nu met turbo? (voor de vlam in 2D)
var _vast_teller := 0
var _bots_pauze := 0

## Invoer voor deze tik. Spel vult dit uit het toetsenbord, of de automatische piloot doet het.
var in_gas := false
var in_hoogte := 0.0   ## vliegen: +1 = hoger (Z), -1 = lager (X)
var in_rem := false
var in_stuur := 0.0
var in_turbo := false

# --- leven, slaap en je auto
var leven := 100.0
var energie := 100.0
var knipper := 0               ## je ogen vallen even dicht (als je heel moe bent)
var auto_hp := 100.0           ## hoe heel je auto is
var upgrades := {"motor": 0, "turbo": 0, "pantser": 0, "banden": 0}
var fit := {"spd": 0, "str": 0, "sta": 0}  ## sportschool: sneller en sterker; sta = stamina (door te eten)
var sta_xp := 0.0   ## stamina-punten op weg naar het volgende niveau (zie eet())
const FIT_MAX := 5
var outfit := {"shirt": "#e8412c", "pants": "#2b2b3a", "hair": "#5a3a1a", "hat": "geen", "helm": true, "vest": true}
var _over := false             ## GEPAKT! of K.O. staat in beeld

# --- in de lucht (vliegtuig, helikopter, parachute)
var soort := "auto"            ## waar zit je in: auto, heli of vliegtuig
var hoogte := 0.0              ## 0 = op de grond, 1 = hoog in de lucht
var vlieg_snelheid := 0.0
var klimt := false   ## klim je nu over een hek?
var klim := 0.0      ## hoe hoog je op het hek zit (0 = op de grond, 1 = bovenop)
var parachute := -1.0          ## hoogte aan je parachute, of -1 als je er niet aan hangt
var op_dak := false
var vervoerd := false          ## je zit in het politiebusje of een bootje (je stuurt niet zelf)
var eigen_vliegtuig := false

# --- uitstappen en lopen
var te_voet := false
var besturing_3d := false   ## in 3D stuur je te voet als een auto: links/rechts = draaien
var auto_type := "sedan"    ## in welk soort auto rijd je nu?
var auto_kleur := SPELER_KLEUR
var mijn_auto = null        ## je geparkeerde auto (Dictionary) of null als je erin zit
                            ## velden: pos, hoek, type, kleur, hp, soort (auto/heli/vliegtuig), steel, eigen
var geparkeerd: Array[Dictionary] = []  ## andere auto's die je hebt laten staan
var loop_fase := 0.0        ## telt op tijdens het lopen, voor zwaaiende benen
var hint := ""              ## tekst als "E: instappen"
var _au_pauze := 0

# --- verkeer en muntjes
var autos: Array[Auto] = []
var munten: Array[Vector2] = []
## Rooster met vakjes van 128 pixels: per vakje de nummers van de auto's die erin staan.
## Zo hoeft een auto alleen naar auto's in de buurt te kijken, in plaats van naar alle 110.
const VAKJE := 128.0
var _rooster := {}

# --- voetgangers en zwevende teksten
const PED_KLEUREN := ["#e8412c", "#1f6fd6", "#f2a20c", "#7a3fb8", "#27ae60", "#ff7ab0"]
const PED_RICHTING := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
var voetgangers: Array[Ped] = []
var teksten: Array[Dictionary] = []  ## zwevende teksten zoals "Au!": pos, tekst, t
var _peds_op_weg: Array[Ped] = []
var _loop_kaart := PackedByteArray()  ## voetgangers op de rijbaan (daar remt het verkeer voor)

# --- pakketjes bezorgen
var geld := 0
var bezorgd := 0
var fase := 0              ## 0 = pakketje ophalen, 1 = pakketje wegbrengen
var heeft_doel := false
var doel := Vector2.ZERO
var tijd_over := 0         ## in tikken


func _init() -> void:
	_maak_verkeer()
	_maak_loop_kaart()
	_maak_voetgangers()
	_maak_padvinder()
	for i in 90:
		munten.append(_willekeurige_weg_plek())


## Is de speler nu in de lucht (vliegen, parachute of op een dak)?
## Ben je in Turbo Stad (land 0)? In de andere landen zijn er geen missies, trein, garages, gevangenis enz.
static func thuisland() -> bool:
	return Stad.land == 0


func vliegend() -> bool:
	return (not te_voet and soort != "auto" and hoogte > 0) or parachute >= 0 or op_dak


static func is_lucht(k: String) -> bool:
	return k == "heli" or k == "vliegtuig"


## Verkeer en voetgangers een tik verder zetten.
func _wereld_tik() -> void:
	_peds_op_weg.clear()
	for p in voetgangers:
		if p.down == 0 and not p.in_auto and stad.tegel_op(Vector2(p.x, p.y)) == Stad.WEG:
			_peds_op_weg.append(p)
	_tik += 1
	_vul_rooster()
	# Auto's ver weg: eens per 3 tikken, maar dan 3 stappen tegelijk
	for i in autos.size():
		var c := autos[i]
		if absf(c.x - pos.x) > 1600 or absf(c.y - pos.y) > 1600:
			if (i + _tik) % 3 == 0:
				_stap_auto(i, 3)
		else:
			_stap_auto(i)
	# Voetgangers ver buiten beeld werken we maar eens per 4 tikken bij (scheelt rekenwerk)
	for k in voetgangers.size():
		var p := voetgangers[k]
		if (k + _tik) % 4 != 0 and (absf(p.x - pos.x) > 1200 or absf(p.y - pos.y) > 1200):
			continue
		_stap_ped(p)


## Pijn doen. Een helm, een vest en sterke spieren helpen.
func doe_pijn(n: float, tekst := "") -> void:
	if _over:
		return
	if voorraad.helm > 0 and outfit.helm:
		n *= 0.75
	if voorraad.vest > 0 and outfit.vest:
		n *= 0.65
	if te_voet:
		n *= 1.0 - 0.08 * fit.str
	leven = maxf(0, leven - n)
	if tekst != "":
		zweef(pos, tekst)


## Schade aan je auto. Bij 0 is hij kapot en moet je lopen.
func auto_schade(n: float) -> void:
	auto_hp = maxf(0, auto_hp - n * (1 - 0.25 * upgrades.pantser))
	if auto_hp <= 0 and not te_voet:
		wrakken.append({"pos": pos, "hoek": hoek, "type": auto_type})
		var zij := Vector2(-sin(hoek), cos(hoek)) * 26
		te_voet = true
		snelheid = Vector2.ZERO
		if _vrij(pos + zij):
			pos += zij
		elif _vrij(pos - zij):
			pos -= zij
		auto_hp = 100
		melding.emit("Je auto is kapot! Pak een andere auto.")
		zweef(pos, "KRAK!")


## Wordt aangeroepen bij GEPAKT! ("bust") of K.O. ("ko"). Spel vult dit in.
func _einde(_soort: String) -> void:
	pass


# ------------------------------------------------------------------ speler

func _rijd_speler() -> void:
	var gas := in_gas
	var rem := in_rem
	var sturen := in_stuur

	# Snelheid opsplitsen in "vooruit" en "zijwaarts" (zijwaarts = slippen)
	var fx := cos(hoek)
	var fy := sin(hoek)
	var vooruit := snelheid.x * fx + snelheid.y * fy
	var zijwaarts := -snelheid.x * fy + snelheid.y * fx

	var boosten := in_turbo and turbo > 0.02
	boost_actief = boosten
	var top: float = ((9.0 + 0.6 * upgrades.turbo) if boosten else (5.6 + 0.7 * upgrades.motor)) * AUTO_TYPES[auto_type].max
	if gas:
		vooruit += (0.32 + 0.03 * upgrades.turbo) if boosten else (0.16 + 0.035 * upgrades.motor)
	if rem:
		vooruit -= 0.25 if vooruit > 0 else 0.09
	if not gas and not rem:
		vooruit *= 0.985
	vooruit = clampf(vooruit, -2.5, top)
	turbo = maxf(0, turbo - 0.008 * (1 - 0.2 * upgrades.turbo)) if boosten else minf(1, turbo + 0.003 * (1 + 0.4 * upgrades.turbo))

	# Heel moe? Dan slinger je een beetje, en als je ogen dichtvallen kun je niet sturen
	if energie < 12:
		hoek += sin(Time.get_ticks_msec() / 700.0) * 0.006
	if knipper > 10:
		sturen = 0
	# Sturen werkt alleen als je rijdt (en andersom als je achteruit rijdt)
	hoek += sturen * (0.055 + 0.009 * upgrades.banden) * clampf(vooruit / 3.0, -1, 1)
	zijwaarts *= 0.82 - 0.07 * upgrades.banden + 0.08 * nat  # banden houden de auto op koers (op een natte weg minder)
	var nfx := cos(hoek)
	var nfy := sin(hoek)
	snelheid = Vector2(nfx * vooruit - nfy * zijwaarts, nfy * vooruit + nfx * zijwaarts)

	# Gras en water remmen af
	var grond := stad.tegel_op(pos)
	if grond == Stad.PARK:
		snelheid *= 0.96
	elif grond == Stad.WATER:
		snelheid *= 0.92
		if snelheid.length() > 0.8 and randf() < 0.4:
			rimpels.append({"pos": pos - Vector2(cos(hoek), sin(hoek)) * 16, "t": 40})

	# Bewegen, en tegen muren stuiteren
	var was_snel := snelheid.length()
	var muur := false
	if _vrij(pos + snelheid):
		pos += snelheid
	elif _vrij(pos + Vector2(snelheid.x, 0)):
		pos.x += snelheid.x
		snelheid.y *= -0.3
		muur = true
	elif _vrij(pos + Vector2(0, snelheid.y)):
		pos.y += snelheid.y
		snelheid.x *= -0.3
		muur = true
	else:
		snelheid *= -0.3
		muur = true
	if muur and was_snel > 3.5 and _bots_pauze == 0:
		_bots_pauze = 40
		auto_schade(was_snel * 1.5)
		zweef(pos, "Bonk!")

	# Vastgeraakt? Dan halen we je eruit
	if not _vrij(pos):
		pos = _dichtstbij_vrij(pos)
		snelheid = Vector2.ZERO
	if (gas or rem) and snelheid.length() < 0.3:
		_vast_teller += 1
		if _vast_teller > 150:
			pos = _dichtstbij_vrij(pos + Vector2(cos(hoek), sin(hoek)) * T)
			_vast_teller = 0
			melding.emit("Losgetrokken!")
	else:
		_vast_teller = 0

	# Botsen met het verkeer
	if _bots_pauze > 0:
		_bots_pauze -= 1
	for c in autos:
		var verschil := pos - Vector2(c.x, c.y)
		var d := verschil.length()
		if d < 26 and d > 0:
			var nieuw := pos + verschil / d * (26 - d)
			if _vrij(nieuw):
				pos = nieuw
			snelheid *= 0.5
			if _bots_pauze == 0 and snelheid.length() > 1:
				_bots_pauze = 60
				geld = maxi(0, geld - 5)
				var hard := snelheid.length() > 3.5
				if hard:
					doe_pijn(8)
				auto_schade(10 if hard else 5)
				melding.emit("Boem! -€5, au!" if hard else "Boem! -€5")


## Kan de auto op deze plek staan zonder in een gebouw te zitten?
## Met r = 0.5 kijken we half zo ver: zo groot ben je te voet.
## Te voet: alleen gebouwen en muren houden je tegen (over hekken kun je klimmen).
func _vrij_te_voet(p: Vector2) -> bool:
	for o in BOTS_PUNTEN:
		var t := stad.tegel_op(p + o * 0.5)
		if t == Stad.GEBOUW or t == Stad.MUUR:
			return false
	return true


func _vrij(p: Vector2, r := 1.0) -> bool:
	for o in BOTS_PUNTEN:
		if Stad.is_vast(stad.tegel_op(p + o * r)):
			return false
	return true


# ------------------------------------------------------------------ lopen

func _loop() -> void:
	boost_actief = false
	var mx := in_stuur
	var my := (1.0 if in_rem else 0.0) - (1.0 if in_gas else 0.0)  # omhoog = -1
	var in_water := stad.tegel_op(pos) == Stad.WATER
	var rennen := in_turbo and turbo > 0.02
	var sp: float = (3.2 if rennen else 1.9) * (0.55 if in_water else 1.0) * (1 + 0.1 * fit.spd)
	if in_water and (mx != 0 or my != 0) and randf() < 0.15:
		rimpels.append({"pos": pos, "t": 30})

	var richting := Vector2.ZERO
	if besturing_3d:
		# 3D: links/rechts draait je, omhoog/omlaag loopt vooruit/achteruit
		hoek += mx * 0.07
		richting = Vector2(cos(hoek), sin(hoek)) * -my
	else:
		# 2D: je loopt gewoon de kant op van de pijltjes
		richting = Vector2(mx, my)
		if richting.length() > 0.01:
			richting = richting.normalized()
			hoek = richting.angle()
	var beweegt := richting.length() > 0.01
	# Meer stamina (door te eten): je rent langer en bent sneller uitgerust
	turbo = maxf(0, turbo - 0.006 * (1 - 0.15 * fit.sta)) if rennen and beweegt else minf(1, turbo + 0.003 * (1 + 0.2 * fit.sta))
	if beweegt:
		loop_fase += sp
	# Over een hek klimmen: eerst omhoog klimmen, dan eroverheen, dan springen
	var op_hek := stad.tegel_op(pos) == Stad.HEK
	var naar_hek := beweegt and stad.tegel_op(pos + richting * 12) == Stad.HEK
	if op_hek or naar_hek:
		if klim < 1.0:
			if beweegt:
				klim = minf(1.0, klim + 0.022)   # ongeveer 3/4 seconde klimmen
				loop_fase += 2.0
			sp = 0.0 if naar_hek and not op_hek else sp * 0.2
		else:
			sp *= 0.5
	else:
		klim = maxf(0.0, klim - 0.09)   # naar beneden springen
	klimt = klim > 0.0
	snelheid = richting * sp
	if _vrij_te_voet(pos + Vector2(snelheid.x, 0)):
		pos.x += snelheid.x
	if _vrij_te_voet(pos + Vector2(0, snelheid.y)):
		pos.y += snelheid.y

	# Aangereden worden doet pijn!
	if _au_pauze > 0:
		_au_pauze -= 1
	for c in autos:
		var verschil := pos - Vector2(c.x, c.y)
		var d := verschil.length()
		if d < 20 and d > 0:
			var nieuw := pos + verschil / d * 8
			if _vrij(nieuw, 0.5):
				pos = nieuw
			if _au_pauze == 0:
				_au_pauze = 50
				doe_pijn(15, "Au!")


func _stap_in() -> void:
	snelheid = Vector2.ZERO
	te_voet = false
	hoogte = 0
	vlieg_snelheid = 0


## Laat een auto achter. Er blijven er hooguit 8 staan; de oudste verdwijnt.
func _parkeer(auto: Dictionary) -> void:
	geparkeerd.append(auto)
	if geparkeerd.size() > 8:
		geparkeerd.pop_front()


func _dichtstbijzijnde_eigen_auto() -> Dictionary:
	var beste := {}
	var beste_afstand := 48.0
	var alle: Array[Dictionary] = geparkeerd.duplicate()
	if mijn_auto != null:
		alle.append(mijn_auto)
	for a in alle:
		var d: float = a.pos.distance_to(pos)
		if d < beste_afstand:
			beste_afstand = d
			beste = a
	for a in alle:
		if is_lucht(a.get("soort", "auto")) and a.pos.distance_to(pos) < 70:
			return a
	return beste


func _dichtstbijzijnde_verkeer() -> int:
	var beste := -1
	var beste_afstand := 46.0
	for i in autos.size():
		var d := Vector2(autos[i].x, autos[i].y).distance_to(pos)
		if d < beste_afstand:
			beste_afstand = d
			beste = i
	return beste


func _dichtstbij_vrij(p: Vector2) -> Vector2:
	var tx := floori(p.x / T)
	var ty := floori(p.y / T)
	var beste := Vector2(T * 1.5, T * 20.5)
	var beste_afstand := INF
	for r in 8:
		for yy in range(ty - r, ty + r + 1):
			for xx in range(tx - r, tx + r + 1):
				# ook water buiten de stad telt als vrije plek (anders vlieg je naar de andere kant van de kaart)
				if Stad.is_vast(stad.tegel(xx, yy)):
					continue
				var q := Vector2(xx * T + T / 2.0, yy * T + T / 2.0)
				var d := q.distance_to(p)
				if d < beste_afstand and _vrij(q):
					beste_afstand = d
					beste = q
		if beste_afstand < INF:
			break
	return beste


# ------------------------------------------------------------------ verkeer

## In welke richtingen mag het verkeer vanaf deze wegtegel rijden?
## Elke weg heeft twee rijstroken: we rijden rechts.
func uitgangen(x: int, y: int) -> Array:
	var o := []
	if x % 8 < 2 and stad.is_weg(x, y):
		o.append("d" if x % 8 == 0 else "u")
	if y % 8 < 2 and stad.is_weg(x, y):
		o.append("l" if y % 8 == 0 else "r")
	return o.filter(func(d): return stad.is_weg(x + RICHTING[d].x, y + RICHTING[d].y))


func _kies_type() -> String:
	var r := stad.rnd()
	if r < 0.45: return "sedan"
	if r < 0.6: return "sport"
	if r < 0.72: return "taxi"
	if r < 0.86: return "van"
	if r < 0.94: return "truck"
	return "bus"


func _maak_verkeer() -> void:
	while autos.size() < 110:
		var x := int(stad.rnd() * NX)
		var y := int(stad.rnd() * NY)
		if not stad.is_weg(x, y):
			continue
		var o := uitgangen(x, y)
		if o.is_empty() or Vector2(x * T, y * T).distance_to(pos) < T * 4:
			continue
		var type := _kies_type()
		var sp: float = (1.6 + stad.rnd()) * AUTO_TYPES[type].sp
		var kleur: Color
		if type == "taxi":
			kleur = Color("#f2c94c")
		elif type == "bus":
			kleur = Color("#e8412c")
		else:
			kleur = Color(AUTO_KLEUREN[int(stad.rnd() * AUTO_KLEUREN.size())])
		var d: String = o[0]
		var c := Auto.new()
		c.tx = x
		c.ty = y
		c.x = x * T + T / 2.0
		c.y = y * T + T / 2.0
		c.d = d
		c.sp = sp
		c.kleur = kleur
		c.type = type
		c.half_l = AUTO_TYPES[type].L / 2.0
		c.a = atan2(RICHTING[d].y, RICHTING[d].x)
		autos.append(c)


func _vakje(x: float, y: float) -> Vector2i:
	return Vector2i(floori(x / VAKJE), floori(y / VAKJE))


func _vul_rooster() -> void:
	_rooster.clear()
	for i in autos.size():
		var k := _vakje(autos[i].x, autos[i].y)
		if _rooster.has(k):
			_rooster[k].append(i)
		else:
			_rooster[k] = [i]


## Hoe ver staat iets recht vóór auto c? (INF als het er niet voor staat)
func _afstand_voor(c: Auto, fx: float, fy: float, ox: float, oy: float, half_lengte: float) -> float:
	var dx := ox - c.x
	var dy := oy - c.y
	var f := dx * fx + dy * fy
	var s := absf(-dx * fy + dy * fx)
	if f > 0 and s < 16:
		return f - half_lengte
	return INF


## m = aantal stappen tegelijk (auto's ver weg doen 3 stappen in één keer).
func _stap_auto(i: int, m := 1) -> void:
	var c := autos[i]
	if c.aangehouden > 0:
		c.aangehouden -= m
		c.v = 0
		if c.aangehouden <= 0:
			c.vlucht = false
		return
	var r: Vector2i = RICHTING[c.d]
	var nx: int = c.tx + r.x
	var ny: int = c.ty + r.y
	var gx := nx * T + T / 2.0
	var gy := ny * T + T / 2.0
	var gewenst: float = c.sp * (1.9 if c.vlucht else 1.0)
	var fx := cos(c.a)
	var fy := sin(c.a)
	var lh := c.half_l

	# Afremmen voor de speler en voor andere auto's
	if c.spook > 0:
		c.spook -= m
	elif not c.vlucht:
		var dichtst := _afstand_voor(c, fx, fy, pos.x, pos.y, 18)
		var mijn_vakje := _vakje(c.x, c.y)
		for vy in range(-1, 2):
			for vx in range(-1, 2):
				var buren = _rooster.get(mijn_vakje + Vector2i(vx, vy))
				if buren == null:
					continue
				for j in buren:
					if j == i:
						continue
					var o := autos[j]
					if absf(o.x - c.x) < 120 and absf(o.y - c.y) < 120:
						dichtst = minf(dichtst, _afstand_voor(c, fx, fy, o.x, o.y, o.half_l))
		for p in _peds_op_weg:
			if absf(p.x - c.x) < 90 and absf(p.y - c.y) < 90:
				dichtst = minf(dichtst, _afstand_voor(c, fx, fy, p.x, p.y, 6))
		var gat := dichtst - lh
		if gat < 8:
			gewenst = 0
		elif gat < 60:
			gewenst = minf(gewenst, c.sp * (gat - 8) / 52.0)

	c.v += (0.05 if gewenst > c.v else -0.18) * m
	c.v = maxf(0, minf(gewenst, c.v))
	if gewenst > 0 and c.v < 0.05:
		c.v = 0.05
	# Staat hij te lang stil? Dan rijdt hij even "door" andere auto's heen
	if c.v < 0.06 and gewenst == 0:
		c.wacht += m
		if c.wacht > 120:
			c.spook = 50
			c.wacht = 0
	else:
		c.wacht = 0

	# Naar het midden van de volgende tegel rijden
	var dx: float = gx - c.x
	var dy: float = gy - c.y
	var dd := sqrt(dx * dx + dy * dy)
	var stap := c.v * m
	if dd <= stap:
		c.x = gx
		c.y = gy
		c.tx = nx
		c.ty = ny
		var o := uitgangen(nx, ny)
		if o.is_empty():
			_zet_auto_ergens_anders(c)
		else:
			var rechtdoor: bool = c.d in o and stad.rnd() < 0.65
			var nieuwe_richting: String = c.d if rechtdoor else o[int(stad.rnd() * o.size())]
			if nieuwe_richting != c.d:
				c.v *= 0.6
			c.d = nieuwe_richting
	elif dd > 0:
		c.x += dx / dd * stap
		c.y += dy / dd * stap

	# Langzaam de bocht in draaien
	var r2: Vector2i = RICHTING[c.d]
	c.a += wrapf(atan2(r2.y, r2.x) - c.a, -PI, PI) * (1.0 - pow(0.88, m))

	# Ongeluk: een roekeloze of vluchtende auto rijdt een voetganger aan
	if c.roekeloos or c.vlucht:
		for p in voetgangers:
			if p.down == 0 and not p.in_auto and absf(p.x - c.x) < 16 and absf(p.y - c.y) < 16 \
					and Vector2(p.x, p.y).distance_to(Vector2(c.x, c.y)) < 16:
				p.down = 180
				p.rot = stad.rnd() * TAU
				zweef(Vector2(p.x, p.y), "Au!")
				if not c.vlucht:
					c.vlucht = true
					c.roekeloos = false
					_npc_achtervolging(c)


## Een auto die doodloopt, komt ergens ver weg terug in de stad.
func _zet_auto_ergens_anders(c: Auto) -> void:
	for k in 200:
		var x := int(stad.rnd() * NX)
		var y := int(stad.rnd() * NY)
		if not stad.is_weg(x, y):
			continue
		var o := uitgangen(x, y)
		if o.is_empty() or Vector2(x * T, y * T).distance_to(pos) < T * 12:
			continue
		c.tx = x
		c.ty = y
		c.x = x * T + T / 2.0
		c.y = y * T + T / 2.0
		c.d = o[0]
		c.a = atan2(RICHTING[o[0]].y, RICHTING[o[0]].x)
		return


# ------------------------------------------------------------------ voetgangers

func _nieuwe_ped(p: Vector2, hoek_: float, kleur: Color) -> Ped:
	var ped := Ped.new()
	ped.x = p.x
	ped.y = p.y
	ped.a = hoek_
	ped.kleur = kleur
	return ped


func _maak_voetgangers() -> void:
	while voetgangers.size() < 130:
		var x := int(stad.rnd() * NX)
		var y := int(stad.rnd() * NY)
		if stad.tegel(x, y) != Stad.STOEP:
			continue
		var p := Vector2(x * T + stad.rnd() * T, y * T + stad.rnd() * T)
		voetgangers.append(_nieuwe_ped(p, stad.rnd() * 6.28, Color(PED_KLEUREN[voetgangers.size() % 6])))


## Tabel met per tegel: 0 = niet lopen, 1 = stoep/park/vliegveld, 2 = zebrapad.
## Eén keer uitrekenen en daarna opzoeken is veel sneller dan steeds opnieuw kijken.
func _maak_loop_kaart() -> void:
	_loop_kaart.resize(NX * NY)
	for y in NY:
		for x in NX:
			var t := stad.tegel(x, y)
			var soort := 0
			if t == Stad.STOEP or t == Stad.PARK or t == Stad.VLIEGVELD:
				soort = 1
			elif stad.is_zebra(x, y):
				soort = 2
			_loop_kaart[y * NX + x] = soort


func _loop_soort(x: float, y: float) -> int:
	var tx := floori(x / T)
	var ty := floori(y / T)
	if tx < 0 or ty < 0 or tx >= NX or ty >= NY:
		return 0
	return _loop_kaart[ty * NX + tx]


func _zebra_op(x: float, y: float) -> bool:
	return _loop_soort(x, y) == 2


## Mag een voetganger hier lopen? Op de stoep, in het park, op het vliegveld of op een zebrapad.
func _ped_ok(x: float, y: float) -> bool:
	return _loop_soort(x, y) != 0


## Staat een voetganger midden op de weg? Dan loopt hij naar de dichtstbijzijnde stoep.
func _van_de_weg_af(p: Ped) -> bool:
	var tx := floori(p.x / T)
	var ty := floori(p.y / T)
	var beste := Vector2.ZERO
	var beste_afstand := INF
	for y in range(ty - 2, ty + 3):
		for x in range(tx - 2, tx + 3):
			if x < 0 or y < 0 or x >= NX or y >= NY or stad.tegel(x, y) != Stad.STOEP:
				continue
			var midden := Vector2(x * T + T / 2.0, y * T + T / 2.0)
			var d := midden.distance_to(Vector2(p.x, p.y))
			if d < beste_afstand:
				beste_afstand = d
				beste = midden
	if beste_afstand == INF:
		return false
	var a := atan2(beste.y - p.y, beste.x - p.x)
	p.x += cos(a) * 1.2
	p.y += sin(a) * 1.2
	p.a = a
	p.loop += 1.2
	return true


## Mag een voetganger deze kant op? Een zebrapad steek je alleen recht over.
func _ped_richting_ok(p: Ped, k: int) -> bool:
	var v: Vector2 = PED_RICHTING[k]
	var qx: float = p.x + v.x * 14
	var qy: float = p.y + v.y * 14
	if not _ped_ok(qx, qy):
		return false
	if _zebra_op(qx, qy):
		return v.x != 0 if floori(qx / T) % 8 < 2 else v.y != 0
	return true


func _stap_ped(p: Ped) -> void:
	if p.beroofd_t > 0:
		p.beroofd_t -= 1
	if p.in_auto:
		return
	if p.taxi:
		p.loop = 0
		if te_voet and Vector2(p.x, p.y).distance_to(pos) < 26:
			p.taxi = false
		return
	if p.arrest > 0:
		p.arrest -= 1
		if p.arrest == 0:
			p.boef = false
			p.kleur = p.eigen_kleur
		return
	# Omgevallen? Even blijven liggen, dan opstaan en wegrennen
	if p.down > 0:
		p.down -= 1
		if p.down == 0:
			p.run = 60
			p.a = atan2(p.y - pos.y, p.x - pos.x)
		return
	# Schrikken als je te dichtbij komt
	if Vector2(p.x, p.y).distance_to(pos) < 38 and p.run == 0 and not p.boef:
		p.a = atan2(p.y - pos.y, p.x - pos.x)
		p.run = 30
	# Een dief rent naar zijn slachtoffer
	if p.boef and p.doelwit != null:
		var v := p.doelwit
		p.a = atan2(v.y - p.y, v.x - p.x)
		if Vector2(v.x, v.y).distance_to(Vector2(p.x, p.y)) < 14:
			zweef(Vector2(v.x, v.y), "Help! Mijn tas!")
			v.run = 90
			v.a = p.a
			p.doelwit = null
			p.run = 1200
			p.a += PI
		p.jaag_t += 1
		if p.jaag_t > 700:
			p.boef = false
			p.doelwit = null
			p.kleur = p.eigen_kleur
			p.jaag_t = 0
			return
		var bx := p.x + cos(p.a) * 1.3
		var by := p.y + sin(p.a) * 1.3
		if _ped_ok(bx, by):
			p.x = bx
			p.y = by
		elif _ped_ok(bx, p.y):
			p.x = bx
		elif _ped_ok(p.x, by):
			p.y = by
		p.loop += 1.3
		return
	if p.run > 0:
		p.run -= 1
		var rs := 1.9 if p.boef else 1.4
		var nx: float = p.x + cos(p.a) * rs
		var ny: float = p.y + sin(p.a) * rs
		if _ped_ok(nx, ny):
			p.x = nx
			p.y = ny
		else:
			p.a += PI * (0.5 + stad.rnd())
		p.loop += rs
		if p.run == 0:
			p.dir = -1
			if p.boef:
				p.boef = false
				p.kleur = p.eigen_kleur
		return

	# Gewoon wandelen: alleen op de stoep of over het zebrapad
	if _loop_soort(p.x, p.y) == 0 and stad.tegel_op(Vector2(p.x, p.y)) == Stad.WEG:
		if _van_de_weg_af(p):
			p.dir = -1
			return
	if p.dir < 0:
		p.dir = int(stad.rnd() * 4)
		p.sp = 0.55 + stad.rnd() * 0.35
		p.wait = 0
	if p.wait > 0:
		p.wait -= 1
		return
	var v: Vector2 = PED_RICHTING[p.dir]
	var vooruit_x: float = p.x + v.x * 10
	var vooruit_y: float = p.y + v.y * 10
	var vrij := _ped_ok(vooruit_x, vooruit_y)
	if vrij and _zebra_op(vooruit_x, vooruit_y) and not _zebra_op(p.x, p.y):
		var langs_zebra: bool = v.x == 0 if floori(vooruit_x / T) % 8 < 2 else v.y == 0
		if langs_zebra:
			vrij = false
		elif stad.rnd() < 0.5 and not p.crossing:
			vrij = false  # niet elke keer oversteken
		else:
			p.crossing = true
	if not _zebra_op(p.x, p.y) and not _zebra_op(vooruit_x, vooruit_y):
		p.crossing = false

	if vrij:
		p.x += v.x * p.sp
		p.y += v.y * p.sp
		p.loop += p.sp
		# netjes in het midden van de stoep blijven
		if v.x != 0:
			p.y += (floori(p.y / T) * T + T / 2.0 - p.y) * 0.02
		else:
			p.x += (floori(p.x / T) * T + T / 2.0 - p.x) * 0.02
		if not _zebra_op(p.x, p.y):
			if stad.rnd() < 0.003:
				var opties := [(p.dir + 1) % 4, (p.dir + 3) % 4].filter(
					func(k): return _ped_ok(p.x + PED_RICHTING[k].x * 20, p.y + PED_RICHTING[k].y * 20))
				if not opties.is_empty():
					p.dir = opties[int(stad.rnd() * opties.size())]
			if stad.rnd() < 0.0015:
				p.wait = 60 + int(stad.rnd() * 120)
	else:
		var opties := [0, 1, 2, 3].filter(func(k): return k != (p.dir + 2) % 4 and _ped_richting_ok(p, k))
		p.dir = opties[int(stad.rnd() * opties.size())] if not opties.is_empty() else (p.dir + 2) % 4
	var doelhoek := atan2(PED_RICHTING[p.dir].y, PED_RICHTING[p.dir].x)
	p.a += wrapf(doelhoek - p.a, -PI, PI) * 0.2


## Voetgangers omverrijden of omverlopen.
func _ped_botsingen() -> void:
	var spd := snelheid.length()
	var lucht := vliegend() or (not te_voet and is_lucht(soort))
	for p in voetgangers:
		if p.down > 0 or p.in_auto or lucht:
			continue
		var d := Vector2(p.x, p.y).distance_to(pos)
		# Een dief tegenhouden maakt je een held
		if p.boef:
			if p.arrest == 0 and p.doelwit == null and d < (16 if te_voet else 23):
				p.arrest = 240
				p.run = 0
				geld += 50
				melding.emit("Held! Je hield een dief tegen: +€50")
				zweef(Vector2(p.x, p.y), "Au! Gepakt!")
			continue
		if p.taxi and te_voet:
			continue
		var duw := Vector2.ZERO
		var tekst := ""
		if not te_voet and spd > 1.4 and d < 23:
			duw = snelheid * 3
			tekst = "Au!"
		elif te_voet and spd > 0.1 and d < 16:
			duw = snelheid.normalized() * 14
			tekst = "Boef!"
		if tekst == "":
			continue
		p.down = 150
		p.rot = randf() * TAU
		if _ped_ok(p.x + duw.x, p.y + duw.y):
			p.x += duw.x
			p.y += duw.y
		zweef(Vector2(p.x, p.y), tekst)
		_raak_teller += 1
		# Pas bij elke tweede aangereden persoon komt er een ster bij
		if _raak_teller % 2 == 0:
			voeg_ster_toe()
		elif gezocht == 0:
			melding.emit("Pas op! Nog één keer en de politie komt.")


## Laat een tekst even boven een plek zweven.
func zweef(p: Vector2, tekst: String) -> void:
	teksten.append({"pos": p, "tekst": tekst, "t": 50})


func _werk_teksten_bij() -> void:
	for i in range(teksten.size() - 1, -1, -1):  # achteruit, zodat weghalen veilig is
		teksten[i].t -= 1
		if teksten[i].t <= 0:
			teksten.remove_at(i)


# ------------------------------------------------------------------ muntjes en pakketjes

func _willekeurige_weg_plek() -> Vector2:
	while true:
		var x := int(stad.rnd() * NX)
		var y := int(stad.rnd() * NY)
		if stad.is_weg(x, y):
			return Vector2(x * T + T / 2.0, y * T + T / 2.0)
	return Vector2.ZERO


func _weg_plek_ver_weg() -> Vector2:
	while true:
		var p := _willekeurige_weg_plek()
		var d := p.distance_to(pos)
		if d > T * 16 and d < T * 40:
			return p
	return Vector2.ZERO


func _pak_munten() -> void:
	for i in munten.size():
		if munten[i].distance_to(pos) < 24:
			geld += 10
			munten[i] = _willekeurige_weg_plek()
			geluid.emit("munt")


func nieuwe_opdracht() -> void:
	fase = 0
	tijd_over = 0
	if verkenmodus:
		heeft_doel = false
		bericht.emit("Verkenmodus: ontdek de stad!")
		return
	if not thuisland():
		heeft_doel = false
		bericht.emit("Op vakantie in %s! Verken het land. Terug naar huis? Ga naar de luchthaven." % Stad.LANDEN[Stad.land].naam)
		return
	heeft_doel = true
	doel = DEPOT
	bericht.emit("Haal een pakketje op bij het pakketdepot!")


func _check_opdracht() -> void:
	if not heeft_doel:
		return
	if pos.distance_to(doel) < 40:
		if fase == 0:
			fase = 1
			doel = _weg_plek_ver_weg()
			tijd_over = roundi(pos.distance_to(doel) / T * 0.9 + 10) * 60
			bericht.emit("Breng het pakketje naar %s!" % PLAATSEN.pick_random())
			melding.emit("Opgehaald!")
		else:
			var beloning := 100 + roundi(tijd_over / 60.0) * 5
			geld += beloning
			bezorgd += 1
			geluid.emit("pakket")
			melding.emit("Bezorgd! +€%d" % beloning)
			nieuwe_opdracht()
		return
	if fase == 1:
		tijd_over -= 1
		if tijd_over <= 0:
			melding.emit("Te laat!")
			nieuwe_opdracht()


# ------------------------------------------------------------------ politie

## AStarGrid2D is Godots ingebouwde padvinder voor een raster. Gebouwen zijn "massief";
## overal anders (weg, stoep, park) mag de politie rijden.
func _maak_padvinder() -> void:
	_astar.region = Rect2i(0, 0, NX, NY)
	_astar.cell_size = Vector2.ONE
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_astar.update()
	for y in NY:
		for x in NX:
			if stad.tegel(x, y) == Stad.GEBOUW:
				_astar.set_point_solid(Vector2i(x, y))


func _zoek_pad(van: Vector2, naar: Vector2) -> Array[Vector2i]:
	var a := Vector2i(clampi(floori(van.x / T), 0, NX - 1), clampi(floori(van.y / T), 0, NY - 1))
	var b := Vector2i(clampi(floori(naar.x / T), 0, NX - 1), clampi(floori(naar.y / T), 0, NY - 1))
	if _astar.is_point_solid(a) or _astar.is_point_solid(b):
		return []
	var pad := _astar.get_id_path(a, b)
	if not pad.is_empty():
		pad.remove_at(0)  # de eerste tegel is waar hij al staat
	return pad


func voeg_ster_toe(n := 1) -> void:
	var was := gezocht
	gezocht = mini(6 if _raak_teller >= 12 else 5, gezocht + n)
	kalm = 0
	if gezocht > was:
		if gezocht == 6:
			melding.emit("ZES STERREN! Je hebt %d mensen aangereden..." % _raak_teller)
		else:
			melding.emit("Politie! Wegwezen!" if gezocht == 1 else "Meer politie!")


func _dichtstbijzijnd_bureau_bij(p: Vector2) -> int:
	var beste := 0
	for i in POLITIEBUREAUS.size():
		if p.distance_to(POLITIEBUREAUS[i]) < p.distance_to(POLITIEBUREAUS[beste]):
			beste = i
	return beste


func _stuur_politie() -> void:
	if _spawn_pauze > 0:
		return
	_spawn_pauze = 90
	var s: Vector2i = STATIONS[_dichtstbijzijnd_bureau_bij(pos)]
	var c := Politie.new()
	c.x = s.x * T + T / 2.0
	c.y = (s.y + randi_range(0, 3)) * T + T / 2.0
	politie.append(c)
	zweef(Vector2(c.x, c.y), "Politie rukt uit!")


func _politie_tik() -> void:
	var in_water := stad.tegel_op(pos) == Stad.WATER
	# Evenveel politieauto's als sterren
	if politie.size() < gezocht:
		_stuur_politie()
	while politie.size() > gezocht:
		politie.pop_back()
	if gezocht == 0:
		_raak_teller = 0
	if _spawn_pauze > 0:
		_spawn_pauze -= 1
	for c in politie:
		_stap_politie(c, in_water)

	# Uit het zicht blijven: na 10 seconden een ster minder
	if gezocht > 0:
		var gezien := false
		for c in politie:
			if Vector2(c.x, c.y).distance_to(pos) < T * 9:
				gezien = true
		if politie_vliegtuig != null and Vector2(politie_vliegtuig.x, politie_vliegtuig.y).distance_to(pos) < T * 9:
			gezien = true
		kalm = 0 if gezien else kalm + 1
		if kalm > 600:
			gezocht -= 1
			kalm = 0
			melding.emit("Een ster minder" if gezocht > 0 else "Je bent ontsnapt!")

	# Stilstaan naast een agent = de "gepakt"-balk loopt vol
	var dichtbij := false
	for c in politie:
		if c.stun <= 0 and Vector2(c.x, c.y).distance_to(pos) < 40:
			dichtbij = true
	if dichtbij and snelheid.length() < 1.3 and not in_water and not vliegend():
		bust += 1
	else:
		bust = maxf(0, bust - 2)
	if bust > 100:
		bust = 0
		_einde("bust")
		return
	for c in npc_politie.duplicate():
		_stap_npc_politie(c)
	_npc_gebeurtenissen()


func _politie_vrij(x: float, y: float) -> bool:
	return not (Stad.is_vast(stad.tegel_op(Vector2(x + 10, y))) or Stad.is_vast(stad.tegel_op(Vector2(x - 10, y)))
		or Stad.is_vast(stad.tegel_op(Vector2(x, y + 10))) or Stad.is_vast(stad.tegel_op(Vector2(x, y - 10))))


func _stap_politie(c: Politie, speler_in_water: bool) -> void:
	var hier := Vector2(c.x, c.y)
	if not _vrij(hier):
		hier = _dichtstbij_vrij(hier)
		c.x = hier.x
		c.y = hier.y
	if c.stun > 0:
		# uitgeschakeld: rondtollen en uitrollen
		c.stun -= 1
		c.a += 0.35
		c.v *= 0.9
	else:
		var doel_p := pos
		var d := hier.distance_to(pos)
		if d > T * 2.5 and not (speler_in_water and d < T * 8):
			# Ver weg: de route volgen (die rekenen we elke 20 tikken opnieuw uit)
			c.pad_teller -= 1
			if c.pad_teller <= 0:
				c.pad_teller = 20
				c.pad = _zoek_pad(hier, pos)
			if not c.pad.is_empty():
				var k: Vector2i = c.pad[mini(1, c.pad.size() - 1)]
				doel_p = Vector2(k.x * T + T / 2.0, k.y * T + T / 2.0)
				if doel_p.distance_to(hier) < T * 0.6:
					c.pad.pop_front()
		var da := wrapf(atan2(doel_p.y - c.y, doel_p.x - c.x) - c.a, -PI, PI)
		c.a += clampf(da, -0.09, 0.09)
		var in_water := stad.tegel_op(hier) == Stad.WATER
		c.water_tijd = c.water_tijd + 1 if in_water else 0
		var top := 2.2 if in_water else 4.8 + gezocht * 0.25
		c.v += -0.15 if absf(da) > 1.2 else 0.18
		c.v = clampf(c.v, 1, top)

	var nx := c.x + cos(c.a) * c.v
	var ny := c.y + sin(c.a) * c.v
	if _politie_vrij(nx, ny):
		c.x = nx
		c.y = ny
	elif _politie_vrij(nx, c.y):
		c.x = nx
	elif _politie_vrij(c.x, ny):
		c.y = ny
	else:
		c.v *= 0.5

	for o in olievlekken:
		if c.stun <= 0 and Vector2(c.x, c.y).distance_to(o.pos) < 30:
			c.stun = 110
			zweef(Vector2(c.x, c.y), "Slip!")
	# Politieauto's duwen elkaar een beetje weg
	for o in politie:
		if o != c:
			var weg := Vector2(c.x - o.x, c.y - o.y)
			var ed := maxf(weg.length(), 1.0)
			if ed < 30:
				c.x += weg.x / ed * 1.5
				c.y += weg.y / ed * 1.5
	# Botsen met jou
	var verschil := pos - Vector2(c.x, c.y)
	var dd := verschil.length()
	if dd < 28 and dd > 0:
		var duw := verschil / dd * (28 - dd) * 0.5
		if _vrij(pos + duw):
			pos += duw
		if _vrij(Vector2(c.x, c.y) - duw):
			c.x -= duw.x
			c.y -= duw.y
		if te_voet and dd < 20 and c.v > 2.5 and _au_pauze == 0:
			_au_pauze = 50
			doe_pijn(10, "Au!")


# ------------------------------------------------------------------ politie achter het verkeer aan

## Een auto reed iemand aan: de politie gaat erachteraan.
func _npc_achtervolging(car: Auto) -> void:
	var s: Vector2i = STATIONS[_dichtstbijzijnd_bureau_bij(Vector2(car.x, car.y))]
	var c := NpcPolitie.new()
	c.x = s.x * T + T / 2.0
	c.y = (s.y + 1) * T + T / 2.0
	c.doel = car
	npc_politie.append(c)
	if Vector2(car.x, car.y).distance_to(pos) < 700:
		melding.emit("Een auto reed iemand aan! De politie komt eraan")


func _stap_npc_politie(c: NpcPolitie) -> void:
	var t := c.doel
	c.leven -= 1
	if t == null or c.leven <= 0 or not t.vlucht:
		c.klaar = true
	if c.klaar:
		c.v = maxf(0, c.v - 0.1)
		if c.v == 0:
			npc_politie.erase(c)
		return
	var hier := Vector2(c.x, c.y)
	var doel_p := Vector2(t.x, t.y)
	var d := hier.distance_to(doel_p)
	if d > T * 2:
		c.pad_teller -= 1
		if c.pad_teller <= 0:
			c.pad_teller = 25
			c.pad = _zoek_pad(hier, doel_p)
		if not c.pad.is_empty():
			var k: Vector2i = c.pad[mini(1, c.pad.size() - 1)]
			doel_p = Vector2(k.x * T + T / 2.0, k.y * T + T / 2.0)
			if doel_p.distance_to(hier) < T * 0.6:
				c.pad.pop_front()
	c.a += clampf(wrapf(atan2(doel_p.y - c.y, doel_p.x - c.x) - c.a, -PI, PI), -0.09, 0.09)
	c.v = minf(5, c.v + 0.15)
	var nx := c.x + cos(c.a) * c.v
	var ny := c.y + sin(c.a) * c.v
	if _politie_vrij(nx, ny) and stad.tegel_op(Vector2(nx, ny)) != Stad.WATER:
		c.x = nx
		c.y = ny
	elif _politie_vrij(nx, c.y):
		c.x = nx
	elif _politie_vrij(c.x, ny):
		c.y = ny
	else:
		c.v *= 0.5
	if d < 34:
		t.aangehouden = 480
		t.vlucht = false
		c.klaar = true
		zweef(Vector2(t.x, t.y), "Aangehouden!")


## Af en toe gebeurt er iets in de stad: een overval of een ongeluk.
func _npc_gebeurtenissen() -> void:
	_gebeurtenis_t -= 1
	if _gebeurtenis_t > 0:
		return
	_gebeurtenis_t = 1500 + int(stad.rnd() * 1500)
	if stad.rnd() < 0.55:
		# Overval: een voetganger wordt een dief en rent naar iemand toe
		var kandidaten: Array[Ped] = []
		for p in voetgangers:
			if p.down == 0 and not p.boef and not p.in_auto and _in_de_buurt(p.x, p.y, 600):
				kandidaten.append(p)
		if kandidaten.size() < 2:
			return
		var r := kandidaten[0]
		var slachtoffer: Ped = null
		var bd := 1e9
		for q in kandidaten:
			if q != r:
				var d := Vector2(q.x, q.y).distance_to(Vector2(r.x, r.y))
				if d < bd and d < 300:
					bd = d
					slachtoffer = q
		if slachtoffer == null:
			return
		r.boef = true
		r.eigen_kleur = r.kleur
		r.kleur = Color("#222222")
		r.doelwit = slachtoffer
		r.run = 0
		zweef(Vector2(r.x, r.y), "Hehehe...")
	else:
		# Ongeluk: een auto rijdt te hard op een zebrapad af
		var car: Auto = null
		for c in autos:
			if _in_de_buurt(c.x, c.y, 500) and not c.vlucht and c.aangehouden <= 0:
				car = c
				break
		if car == null:
			return
		var zt := Vector2i(-1, -1)
		for k in range(1, 6):
			var tx: int = car.tx + RICHTING[car.d].x * k
			var ty: int = car.ty + RICHTING[car.d].y * k
			if stad.is_zebra(tx, ty):
				zt = Vector2i(tx, ty)
				break
		if zt.x < 0:
			return
		for p in voetgangers:
			if p.down == 0 and not p.boef and not p.in_auto and not p.taxi and _in_de_buurt(p.x, p.y, 700):
				p.x = zt.x * T + T / 2.0
				p.y = zt.y * T + T / 2.0
				p.run = 0
				p.wait = 0
				p.crossing = true
				p.dir = 1 if RICHTING[car.d].x != 0 else 0
				car.roekeloos = true
				car.sp *= 1.3
				return


func _in_de_buurt(x: float, y: float, r: float) -> bool:
	return absf(x - pos.x) < r and absf(y - pos.y) < r * 0.7


# ------------------------------------------------------------------ gadgets

func gebruik_gadget() -> void:
	var k: String = GOOI_GADGETS[gekozen]
	if voorraad[k] <= 0:
		melding.emit("Geen %s! Koop ze in de winkel." % GADGET_NAMEN[k].to_lower())
		return
	voorraad[k] -= 1
	var vooruit := Vector2(cos(hoek), sin(hoek))
	match k:
		"ballon":
			ballonnen.append({"pos": pos + vooruit * 24, "vel": vooruit * 11 + snelheid, "t": 45})
		"olie":
			olievlekken.append({"pos": pos - vooruit * 30, "t": 900})
		"rook":
			rookwolken.append({"pos": pos, "t": 240})
			for c in politie:
				if Vector2(c.x, c.y).distance_to(pos) < 260:
					c.stun = 150
			gezocht = maxi(0, gezocht - 1)
			kalm = 0
			melding.emit("Poef!")


func volgende_gadget() -> void:
	for n in GOOI_GADGETS.size():
		gekozen = (gekozen + 1) % GOOI_GADGETS.size()
		if voorraad[GOOI_GADGETS[gekozen]] > 0:
			break


func _gadgets_tik() -> void:
	for i in range(ballonnen.size() - 1, -1, -1):
		var b := ballonnen[i]
		b.pos += b.vel
		b.t -= 1
		var raak: bool = Stad.is_vast(stad.tegel_op(b.pos)) or b.t <= 0
		for c in ([] if b.get("vijand", false) else politie):  # ballonnen van bewakers raken de politie niet
			if Vector2(c.x, c.y).distance_to(b.pos) < 24:
				c.stun = 180
				raak = true
				zweef(Vector2(c.x, c.y), "Plens!")
		if raak:
			ballonnen.remove_at(i)
	for lijst in [olievlekken, rookwolken]:
		for i in range(lijst.size() - 1, -1, -1):
			lijst[i].t -= 1
			if lijst[i].t <= 0:
				lijst.remove_at(i)
