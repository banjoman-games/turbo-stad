class_name Spel
extends SpelVervoer
## Deel 5 (de top) van de spelwereld: missies van Baas Bram, de circuitrace,
## wisselen van personage, de telefoon, opslaan/laden en de hoofdlus die alles aanstuurt.

const MAX_OPSLAG := 3

# --- circuit
const RACE_START := Vector2(65 * T + T / 2.0, 64 * T + T / 2.0)
const BAAN_BREED := 46.0
const RACERS := [
	{"n": "Razende Roos", "c": "#ff3fd8", "top": 6.4, "acc": 0.11, "skill": 0.85, "lane": -18.0},
	{"n": "Snelle Sem", "c": "#3ff2ff", "top": 6.0, "acc": 0.13, "skill": 0.7, "lane": 16.0},
	{"n": "Turbo Tess", "c": "#7dff8a", "top": 5.6, "acc": 0.09, "skill": 0.92, "lane": -4.0},
	{"n": "Bolle Bas", "c": "#ffb347", "top": 5.2, "acc": 0.08, "skill": 0.6, "lane": 24.0},
]
var baan := PackedVector2Array()     ## punten van het circuit
var baan_hoek := PackedFloat32Array()
var baan_bocht := PackedFloat32Array()
var race = null                      ## Dictionary als er een race bezig is

# --- personages en telefoon
var namen := ["Jij", "Rappe Ronnie", "Baas Bram"]
var personages := [
	{"pos": null, "hoek": 0.0, "out": null},
	{"pos": STEIGER + Vector2(T, 0), "hoek": 0.0, "out": {"shirt": "#ff8a1f", "pants": "#ff8a1f", "hair": "#111", "hat": "geen", "helm": false, "vest": false}},
	{"pos": Vector2(10 * T + T / 2.0, 6 * T + T / 2.0), "hoek": 0.0, "out": {"shirt": "#111827", "pants": "#111827", "hair": "#9ca3af", "hat": "hoed", "helm": false, "vest": false}},
]
const CONTACTEN := {"bram": {"n": "Baas Bram", "c": "#111827", "e": "😎"}, "ronnie": {"n": "Rappe Ronnie", "c": "#c2410c", "e": "🏃"},
	"ruud": {"n": "Ruud (RC-shop)", "c": "#0e7490", "e": "✈"}, "bezorg": {"n": "Turbo Bezorg", "c": "#ca8a04", "e": "🚐"},
	"ik": {"n": "", "c": "#2f8a4a", "e": "🙂"}}
var chat := {"bram": [], "ronnie": [], "ruud": [], "bezorg": [], "ik": []}
var ongelezen := {"bram": 0, "ronnie": 0, "ruud": 0, "bezorg": 0, "ik": 0}
var telefoon_chat := ""              ## welke chat open staat (dan tellen berichten niet als ongelezen)

# --- missies
var MIS: Array[Dictionary] = []
var m_doel = null                    ## Vector2: waar de missie je heen stuurt
var gestolen: Auto = null            ## de laatste auto die je uit het verkeer stal
var opslag := 1                      ## welk opslagvak
var _einde_soort := ""
var _naar_cel_na_einde := false
var _eiland_na_einde := false


func _init() -> void:
	super()
	_maak_baan()
	_maak_missies()
	_maak_meer_missies()
	_maak_land_missies()


# ------------------------------------------------------------------ hoofdlus

func _physics_process(_delta: float) -> void:
	_lees_invoer()
	if _over:
		return
	if kamer != "":
		_kamer_tik()
		return
	if boot_rit != null:
		_boot_tik()
		return
	if gevangenis != null:
		_gevangenis_rit_tik()
		return
	if _omkleed_pauze > 0:
		_omkleed_pauze -= 1
	spel_min += 1.0 / 60
	_weer_tik()
	if te_voet:
		if trein_rit != null and trein_rit.fase == "rit":
			pos = spoor_punt(trein_rit.tr.s).p
			snelheid = Vector2.ZERO
		elif rc != null:
			_rc_tik()
		elif perron >= 0:
			_perron_lopen()
		elif parachute >= 0 or op_dak:
			_lucht_lopen()
		else:
			_loop()
			_check_deuren()
			if thuisland():
				_check_trap()
	elif soort == "vliegtuig":
		_vliegtuig_tik()
	elif soort == "heli":
		_heli_tik()
	else:
		if auto_rijden:
			_automatische_piloot()
		_rijd_speler()
	if toeter_t > 0:
		toeter_t -= 1
	_route_tik()
	_wereld_tik()
	if thuisland():
		_trein_tik()
		_bus_tik()
	_politie_vliegtuig_tik()
	_val_vliegtuig_tik()
	_ped_botsingen()
	_politie_tik()
	if _over:
		return
	_haai_tik()
	_leven_tik()
	if _over:
		return
	_gadgets_tik()
	_bewakers_tik()
	_werk_teksten_bij()
	if not te_voet:
		if _deur("hangar_auto", HANGAR, 34, 70):
			koop_vliegtuig()
	_pak_munten()
	_garages_tik()
	_missie_tik()
	if not thuisland():
		# Klussenbord bij de luchthaven: missies om geld te verdienen in dit land
		if missie == null and not vliegend() and _deur("landbord", LAND_BORD, 30, 70):
			paneel.emit("landmissie")
		if missie == null:
			_check_opdracht()
		_werk_hint_bij()
		return
	if not te_voet and not is_lucht(soort):
		if _deur("garage", GARAGE, 34, 70):
			paneel.emit("garage")
		if pos.distance_to(WINKEL) < 40 or pos.distance_to(THUIS) < 40:
			if not sloten.get("deur_hint", false):
				sloten["deur_hint"] = true
				melding.emit("Stap uit (E) en loop naar binnen")
		elif pos.distance_to(WINKEL) > 90 and pos.distance_to(THUIS) > 90:
			sloten["deur_hint"] = false
	_race_tik()
	_taxi_tik()
	if not te_voet and not is_lucht(soort) and race == null and (missie == null or missie.has("raceWin")):
		if _deur("race", RACE_START, 34, 80):
			paneel.emit("race")
	if not verkenmodus and missie == null and not vliegend():
		if _deur("missiebord", MISSIEBORD, 30, 70):
			paneel.emit("missie")
	if missie == null:
		_check_opdracht()
	_werk_hint_bij()


## Lees de toetsen (behalve als de automatische piloot rijdt).
func _lees_invoer() -> void:
	var g := Input.is_action_pressed("gas")
	var r := Input.is_action_pressed("rem")
	var s := Input.get_axis("links", "rechts")
	if auto_rijden and (g or r or s != 0):
		stop_auto_rijden("Auto-rijden uit: je stuurt zelf")
	in_hoogte = Input.get_axis("dalen", "stijgen")
	if not auto_rijden:
		in_gas = g
		in_rem = r
		in_stuur = s
		in_turbo = Input.is_action_pressed("turbo")


func _unhandled_input(event: InputEvent) -> void:
	if _over:
		return
	if event.is_action_pressed("uitstappen"):
		if kamer != "":
			interactie()
		else:
			wissel_auto()
	elif kamer != "":
		if event.is_action_pressed("beroven") and OVERVAL_WINKELS.has(kamer):
			overval_winkel()
		return
	elif event.is_action_pressed("gadget"):
		gebruik_gadget()
	elif event.is_action_pressed("volgende_gadget"):
		volgende_gadget()
	elif event.is_action_pressed("beroven"):
		beroof()
	elif event.is_action_pressed("omkleden"):
		wissel_outfit()
	elif event.is_action_pressed("personage"):
		paneel.emit("personages")
	elif event.is_action_pressed("toeter"):
		toeter()
	elif event.is_action_pressed("kaart"):
		paneel.emit("kaart")
	elif event.is_action_pressed("telefoon"):
		paneel.emit("telefoon")
	elif event.is_action_pressed("rc"):
		if rc != null:
			rc_stop("RC-vliegtuig geland")
		else:
			rc_start()


## Bij welke deur sta je? Dan ga je naar binnen (of gebeurt er iets anders).
## Alle deuren die je in 2D en 3D ziet: {"pos" (midden van de deur, tegen de muur), "uit" (richting naar de straat),
## "breed" (in pixels), "kleur", "soort" ("deur", "dubbel", "garage" of "hangar")}. Wordt één keer berekend.
var _deuren: Array = []

func deuren() -> Array:
	if not _deuren.is_empty():
		return _deuren
	var lijst := [[THUIS, "#7a3b2b", "deur"], [WINKEL, "#a21caf", "dubbel"], [ZIEKENHUIS, "#e8412c", "dubbel"],
		[GARAGE, "#0e7490", "garage"], [GYM, "#ff9f1c", "dubbel"], [BANK, "#14532d", "dubbel"], [GEVANGENIS_DEUR, "#4b5563", "dubbel"], [HANGAR, "#6b4a2a", "hangar"],
		[TERMINAL, "#2f80ed", "dubbel"], [DEPOT, "#ff8a1f", "garage"]]
	for h in INBRAAK_HUIZEN:
		lijst.append([h, "#5b3a29", "deur"])
	if not thuisland():
		lijst = [[HANGAR, "#6b4a2a", "hangar"], [TERMINAL, "#2f80ed", "dubbel"], [WINKEL, "#a21caf", "dubbel"],
			[GYM, "#ff9f1c", "dubbel"], [DEPOT, "#ff8a1f", "garage"], [ZIEKENHUIS, "#e8412c", "dubbel"], [GEVANGENIS_DEUR, "#4b5563", "dubbel"]]
	if Stad.land == Stad.VILLA_LAND:
		lijst.append([VILLA, "#111827", "dubbel"])
	if Stad.land == Stad.RHUIS_LAND:
		lijst.append([RHUIS, "#c2410c", "deur"])
	for g in garages:
		if g.land == Stad.land and g.land != 0:
			lijst.append([g.pos, "#4b5563", "garage"])
	var breedtes := {"deur": 22.0, "dubbel": 36.0, "garage": 48.0, "hangar": 90.0}
	for d in lijst:
		var p: Vector2 = d[0]
		# Zoek de dichtstbijzijnde muur: loop in vier richtingen tot er een gebouw is
		var beste := 9999.0
		var richting := Vector2.ZERO
		for r: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var k := 0.0
			while k < T * 1.6:
				if stad.tegel_op(p + r * k) == Stad.GEBOUW:
					break
				k += 2.0
			if k < beste:
				beste = k
				richting = r
		if beste >= T * 1.6:
			continue
		# Gebouwen staan een paar pixels binnen hun tegels
		var muur := p + richting * (beste + 5.0)
		_deuren.append({"pos": muur, "uit": -richting, "breed": breedtes[d[2]], "kleur": Color(d[1]), "soort": d[2]})
	return _deuren


## Na de vlucht: naar een ander land. We slaan op en main laadt de wereld opnieuw (met de kaart van dat land).
## Een static var blijft bewaard bij het opnieuw laden: zo weet het spel dat je net geland bent.
static var aankomst := false

func reis_naar(n: int) -> void:
	Stad.land = n
	aankomst = true
	ticket = -1
	controle = 0
	kamer = ""
	opslaan()
	reizen.emit()


func _check_deuren() -> void:
	# Luchthaven: in elk land
	if _deur("heliwinkel", HELIWINKEL, 30, 60):
		koop_heli()
	if _deur("hangar", HANGAR, 30, 60):
		koop_vliegtuig()
	if _deur("terminal", TERMINAL, 32, 60):
		if missie != null or race != null:
			melding.emit("Eerst je missie of race afmaken!")
		else:
			ga_binnen("terminal")
	# Villa Bram (Palmeiland) en het huis van Ronnie (Megastad)
	if Stad.land == Stad.VILLA_LAND and _deur("villa", VILLA, 32, 60):
		if personage == 2 or missie_mag_huizen():
			ga_binnen("villa")
		else:
			melding.emit("Alleen Baas Bram heeft de sleutel van deze villa")
	if Stad.land == Stad.RHUIS_LAND and _deur("rhuis", RHUIS, 32, 60):
		if ronnie_huis:
			if personage == 1 or missie_mag_huizen():
				ga_binnen("rhome")
			else:
				melding.emit("Dit is het huis van Rappe Ronnie")
		elif personage != 1:
			melding.emit("Dit huis staat te koop. Misschien iets voor Ronnie?")
		elif geld >= 2000:
			geld -= 2000
			ronnie_huis = true
			melding.emit("Gefeliciteerd Ronnie, je hebt een eigen huis! (-€2000)")
			opslaan()
		else:
			melding.emit("Dit huis kost €2000. Ronnie heeft €%d op zak." % geld)
	# Sportschool, winkelcentrum en ziekenhuis: in elk land
	_ziekenhuis_tik()
	if _deur("gym", GYM, 30, 60):
		ga_binnen("gym")
	if _deur("winkel", WINKEL, 32, 50):
		ga_binnen("winkelcentrum")
	if not thuisland():
		return
	if _deur("thuis", THUIS, 32, 50):
		if personage == 0 or missie_mag_huizen():
			ga_binnen("home")
		else:
			melding.emit("Dit is niet jouw huis! Alleen de hoofdpersoon woont hier")
	for i in stations.size():
		if _deur("station%d" % i, stations[i].pos, 26, 60) and trein_rit == null:
			station_nu = i
			paneel.emit("station")
	if pos.distance_to(BRIEVENBUS) < 30 and not brievenbus.is_empty():
		haal_post()
	for i in INBRAAK_HUIZEN.size():
		if _deur("inbraak%d" % i, INBRAAK_HUIZEN[i], 30, 60):
			if inbraak_dag[i] == dag():
				melding.emit("Hier heb je vandaag al ingebroken. Morgen weer!")
			else:
				begin_inbraak(i)
	if _deur("bank", BANK, 30, 60):
		ga_binnen("bank")


func _werk_hint_bij() -> void:
	hint = ""
	if te_voet:
		if perron >= 0:
			if trein_rit == null or trein_rit.van != perron:
				hint = "Koop een kaartje bij het loket om met de trein te gaan" if station_hoogte() >= PERRON_H else ""
			elif bij_instap(perron):
				hint = "Wacht hier op de trein naar %s" % stations[trein_rit.naar].n
			else:
				hint = "Ga in het roze rondje op het perron staan"
			return
		if op_dak:
			hint = "Op het dak · E: brandtrap"
			return
		if klimt:
			hint = "Je klimt over het hek..."
			return
		if parachute >= 0 or rc != null or trein_rit != null:
			return
		var eigen := _dichtstbijzijnde_eigen_auto()
		if not eigen.is_empty():
			if eigen.get("steel", false):
				hint = "E: auto stelen" if eigen.soort == "auto" else ("E: helikopter stelen" if eigen.soort == "heli" else ("E: straaljager stelen" if eigen.kleur == Stad.JET_KLEUR else ("E: passagiersvliegtuig stelen" if eigen.kleur == Stad.JUMBO_KLEUR else "E: vliegtuig stelen")))
			else:
				hint = "E: instappen"
		elif _dichtstbijzijnde_verkeer() >= 0:
			hint = "E: auto stelen"
	elif not is_lucht(soort) and pos.distance_to(WINKEL) < 70:
		hint = "Stap uit (E) en loop het winkelcentrum in"
	elif not is_lucht(soort):
		for p in geparkeerd:
			if p.get("soort", "auto") == "vliegtuig" and p.pos.distance_to(pos) < 120:
				hint = "Stap uit (E) en loop naar een vliegtuig"


# ------------------------------------------------------------------ in- en uitstappen

## E in de stad: uitstappen, instappen, stelen, springen met je parachute...
func wissel_auto() -> void:
	stop_auto_rijden()
	if rc != null:
		rc_stop("RC-vliegtuig geland")
		return
	if trein_rit != null and trein_rit.fase == "rit":
		return
	if not te_voet and is_lucht(soort) and hoogte > 0.3:
		if voorraad.para > 0:
			spring()
		else:
			melding.emit("Eerst landen! (of koop een parachute in de winkel)")
		return
	if te_voet and parachute >= 0:
		return
	if te_voet and op_dak:
		pos = _dichtstbij_vrij(pos)
		op_dak = false
		melding.emit("Via de brandtrap naar beneden")
		return
	if not te_voet:
		if is_lucht(soort) and (hoogte > 0 or absf(vlieg_snelheid) > 1.5):
			melding.emit("Eerst landen!" if hoogte > 0 else "Eerst stoppen!")
			return
		if not is_lucht(soort) and snelheid.length() > 1.5:
			melding.emit("Eerst stoppen!")
			return
		if mijn_auto != null:
			_parkeer(mijn_auto)
		mijn_auto = {"pos": pos, "hoek": hoek, "type": auto_type, "kleur": auto_kleur, "hp": auto_hp, "soort": soort, "eigen": eigen_vliegtuig}
		te_voet = true
		var zij := Vector2(-sin(hoek), cos(hoek)) * 26
		if _vrij(pos + zij, 0.5):
			pos += zij
		elif _vrij(pos - zij, 0.5):
			pos -= zij
		snelheid = Vector2.ZERO
		soort = "auto"
		hoogte = 0
		return

	# Eigen auto (of een vliegtuig/helikopter) in de buurt?
	var eigen := _dichtstbijzijnde_eigen_auto()
	if not eigen.is_empty():
		pos = eigen.pos
		hoek = eigen.hoek
		auto_type = eigen.type
		auto_kleur = eigen.kleur
		auto_hp = eigen.get("hp", 100)
		soort = eigen.get("soort", "auto")
		eigen_vliegtuig = eigen.get("eigen", false)
		if eigen.get("steel", false):
			voeg_ster_toe()
			melding.emit("Auto gestolen!" if soort == "auto" else ("Helikopter gestolen!" if soort == "heli" else ("Straaljager gestolen! Die is supersnel." if auto_kleur == Stad.JET_KLEUR else ("Passagiersvliegtuig gestolen! Hij is groot en log." if auto_kleur == Stad.JUMBO_KLEUR else "Vliegtuig gestolen!"))))
		if soort == "heli" and not sloten.get("heli_hint", false):
			sloten["heli_hint"] = true
			melding.emit("Houd SPATIE in om op te stijgen. Laat los en stop om te landen.")
		if mijn_auto != null and is_same(eigen, mijn_auto):
			mijn_auto = null
		else:
			geparkeerd.erase(eigen)
		_stap_in()
		return

	# Anders: een auto uit het verkeer stelen
	var i := _dichtstbijzijnde_verkeer()
	if i >= 0:
		var c := autos[i]
		var bestuurder := _nieuwe_ped(Vector2(c.x - sin(c.a) * 22, c.y + cos(c.a) * 22), atan2(c.y - pos.y, c.x - pos.x), Color.WHITE)
		bestuurder.run = 90
		bestuurder.bestuurder = true
		voetgangers.append(bestuurder)
		if voetgangers.filter(func(v): return v.bestuurder).size() > 10:
			for k in voetgangers.size():
				if voetgangers[k].bestuurder:
					voetgangers.remove_at(k)
					break
		zweef(Vector2(c.x, c.y), "Hé, mijn auto!")
		if mijn_auto != null:
			_parkeer(mijn_auto)
			mijn_auto = null
		pos = Vector2(c.x, c.y)
		hoek = c.a
		auto_type = c.type
		auto_kleur = c.kleur
		auto_hp = 100
		soort = "auto"
		gestolen = c
		voeg_ster_toe()
		c.v = 0.0
		c.vlucht = false
		c.roekeloos = false
		_zet_auto_ergens_anders(c)
		_stap_in()
		return
	melding.emit("Loop naar een auto en druk op E")


# ------------------------------------------------------------------ gepakt of K.O.

func _einde(s: String) -> void:
	if _over:
		return
	_naar_cel_na_einde = s == "bust" and gezocht >= 4
	_eiland_na_einde = s == "bust" and gezocht >= 6
	if missie != null:
		_missie_mislukt("Je ging K.O." if s == "ko" else "Je werd gepakt")
	_over = true
	_einde_soort = s
	_raak_teller = 0
	stop_auto_rijden()
	if s == "ko":
		var kwijt := mini(geld, 50)
		geld -= kwijt
		gepakt.emit("K.O.!", "Je wordt wakker in het ziekenhuis. Rekening: €%d" % kwijt)
	elif _naar_cel_na_einde:
		var kwijt := roundi(geld * 0.5)
		geld -= kwijt
		gepakt.emit("GEPAKT!", ("Met 6 sterren ga je naar het gevangeniseiland! " if _eiland_na_einde
			else "Met %d sterren ga je naar de gevangenis! " % gezocht) + "Boete: €%d" % kwijt)
	else:
		var kwijt := roundi(geld * 0.3)
		geld -= kwijt
		gepakt.emit("GEPAKT!", "Je zat even op het politiebureau. Boete: €%d" % kwijt)


## Na "GEPAKT!" of "K.O.!": naar de gevangenis, het bureau of het ziekenhuis.
func na_einde() -> void:
	if _naar_cel_na_einde:
		start_gevangenis(_eiland_na_einde)
	else:
		_terug(_einde_soort)
	_over = false


func _terug(s: String) -> void:
	parachute = -1
	op_dak = false
	rc = null
	if mijn_auto != null and te_voet:
		_parkeer(mijn_auto)
	soort = "auto"
	hoogte = 0
	perron = -1
	if s == "ko":
		mijn_auto = {"pos": ZIEKENHUIS_AUTO, "hoek": -PI / 2, "type": auto_type, "kleur": auto_kleur, "hp": 100, "soort": "auto"}
		pos = ZIEKENHUIS + Vector2(0, T)
		sloten["ziekenhuis"] = true
	else:
		var i := _dichtstbijzijnd_bureau_bij(pos)
		mijn_auto = {"pos": STATION_AUTO[i], "hoek": -PI / 2, "type": auto_type, "kleur": auto_kleur, "hp": auto_hp, "soort": "auto"}
		pos = POLITIEBUREAUS[i] + Vector2(0, T)
	hoek = PI / 2
	te_voet = true
	kamer = ""
	snelheid = Vector2.ZERO
	gezocht = 0
	kalm = 0
	politie.clear()
	bust = 0
	leven = 100


# ------------------------------------------------------------------ circuitrace

func _maak_baan() -> void:
	var cox := Stad.CX0 * T
	var coy := Stad.CY0 * T
	var k := Stad.CS * T / 784.0
	var cp := [[150, 130], [420, 90], [640, 120], [700, 250], [560, 330], [540, 420], [700, 520], [640, 670],
		[400, 700], [170, 670], [90, 540], [250, 430], [230, 330], [90, 260]]
	var punten: Array[Vector2] = []
	for q in cp:
		punten.append(Vector2(cox + q[0] * k, coy + q[1] * k))
	var n := punten.size()
	for i in n:
		var p0 := punten[(i - 1 + n) % n]
		var p1 := punten[i]
		var p2 := punten[(i + 1) % n]
		var p3 := punten[(i + 2) % n]
		for s in 40:
			var t := s / 40.0
			var t2 := t * t
			var t3 := t2 * t
			baan.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
	var m := baan.size()
	baan_hoek.resize(m)
	baan_bocht.resize(m)
	for i in m:
		var a := baan[(i - 3 + m) % m]
		var b := baan[(i + 3) % m]
		baan_hoek[i] = atan2(b.y - a.y, b.x - a.x)
	for i in m:
		baan_bocht[i] = absf(wrapf(baan_hoek[(i + 12) % m] - baan_hoek[i], -PI, PI))


func baan_normaal(i: int) -> Vector2:
	return Vector2(-sin(baan_hoek[i]), cos(baan_hoek[i]))


func _baan_dichtst(p: Vector2, hint := -1) -> Vector2:
	var m := baan.size()
	var bi := 0
	var bd := 1e18
	var van := 0 if hint < 0 else hint - 25
	var tot := m if hint < 0 else hint + 40
	for k in range(van, tot):
		var i := posmod(k, m)
		var d := baan[i].distance_squared_to(p)
		if d < bd:
			bd = d
			bi = i
	return Vector2(bi, sqrt(bd))


func _startplek(k: int) -> Dictionary:
	var m := baan.size()
	var i := posmod(m - 6 - (k / 2) * 5, m)
	var off := (20.0 if k % 2 else -20.0)
	return {"pos": baan[i] + baan_normaal(i) * off, "a": baan_hoek[i], "i": i}


func race_bezig() -> bool:
	return race != null


func start_race(duel := false) -> void:
	var g0 := _startplek(1 if duel else 4)
	pos = g0.pos
	hoek = g0.a
	snelheid = Vector2.ZERO
	var lijst: Array = [{"n": "Rappe Ronnie", "c": "#c2410c", "top": 6.1, "acc": 0.12, "skill": 0.85, "lane": -10.0}] if duel else RACERS
	var rs := []
	for k in lijst.size():
		var gp := _startplek(k)
		var o: Dictionary = lijst[k].duplicate()
		o.merge({"x": gp.pos.x, "y": gp.pos.y, "a": gp.a, "v": 0.0, "idx": gp.i, "ronde": -1, "klaar": false, "baan_nu": o.lane, "mist": 0})
		rs.append(o)
	race = {"rs": rs, "rondes": 3, "aftel": 180, "finish": [], "t": 0, "p_idx": g0.i, "p_ronde": -1, "sec": 0, "duel": duel, "positie": rs.size() + 1}
	melding.emit("Race tegen Rappe Ronnie! Klaar..." if duel else "Klaar voor de start...")


func race_tegen_ronnie() -> void:
	if race != null:
		melding.emit("Je bent al aan het racen!")
		return
	if missie != null and not missie.has("raceWin"):
		melding.emit("Maak eerst je missie af")
		return
	if kamer != "" or gevangenis != null or te_voet or is_lucht(soort):
		sms("ronnie", "Stap eerst in een auto, dan zie ik je op het circuit!")
		return
	stop_auto_rijden()
	wis_bestemming()
	start_race(true)


func _in_circuit(p: Vector2) -> bool:
	var x := floori(p.x / T)
	var y := floori(p.y / T)
	return x >= Stad.CX0 and x < Stad.CX0 + Stad.CS and y >= Stad.CY0 and y < Stad.CY0 + Stad.CS


func _race_tik() -> void:
	if race == null:
		return
	var R: Dictionary = race
	var m := baan.size()
	if R.aftel > 0:
		R.aftel -= 1
		snelheid = Vector2.ZERO
		if R.aftel % 60 == 0 and R.aftel > 0:
			melding.emit(str(R.aftel / 60))
		if R.aftel == 0:
			melding.emit("GO!")
		return
	R.t += 1
	if R.t > 60 * 300:
		melding.emit("Race gestopt: te lang!")
		race = null
		return
	if te_voet or is_lucht(soort):
		melding.emit("Je stapte uit je auto. Race verloren!")
		race = null
		return
	if not _in_circuit(pos):
		melding.emit("Je verliet het circuit. Race verloren!")
		race = null
		return
	var pn := _baan_dichtst(pos, R.p_idx)
	var vorige: int = R.p_idx
	R.p_idx = int(pn.x)
	if pn.x > m * 0.3 and pn.x < m * 0.4:
		R.sec |= 1
	if pn.x > m * 0.6 and pn.x < m * 0.7:
		R.sec |= 2
	if vorige > m - 20 and pn.x < 20:
		if R.p_ronde < 0 or R.sec == 3:
			R.p_ronde += 1
			R.sec = 0
			if R.p_ronde >= 1 and R.p_ronde < R.rondes:
				melding.emit("Ronde %d/%d" % [R.p_ronde + 1, R.rondes])
			if R.p_ronde >= R.rondes:
				var plaats: int = R.finish.size() + 1
				var prijs: int = (200 if plaats == 1 else 0) if R.duel else [400, 150, 60, 20, 0][plaats - 1]
				if plaats == 1 and missie != null and missie.has("raceWin"):
					missie.raceWin = true
				geld += prijs
				melding.emit("Je hebt gewonnen! +€%d" % prijs if plaats == 1 else "Je werd %de%s" % [plaats, "! +€%d" % prijs if prijs > 0 else "."])
				if R.duel:
					var tekst: String = (["Pff, jij bent sneller dan ik! Revanche?", "Huh?! Hoe kan dat nou? Volgende keer win ik!"] if plaats == 1
						else ["Haha, ik won! Rappe Ronnie, weet je wel! 😜", "Te langzaam, maatje! Nog een keer?"]).pick_random()
					get_tree().create_timer(1.5).timeout.connect(func(): sms("ronnie", tekst))
				race = null
				opslaan()
				return
	if pn.y > BAAN_BREED + 4:
		snelheid *= 0.94
	# Tegenstanders
	for o in R.rs:
		if o.klaar:
			o.v *= 0.97
			o.x += cos(o.a) * o.v
			o.y += sin(o.a) * o.v
			continue
		var kijk: int = (o.idx + 7) % m
		if o.mist > 0:
			o.mist -= 1
		elif randf() < 0.0015:
			o.mist = 40
		var anderen: Array = R.rs.duplicate()
		anderen.append({"x": pos.x, "y": pos.y})
		for q in anderen:
			if q != o:
				var dx: float = q.x - o.x
				var dy: float = q.y - o.y
				var f: float = dx * cos(o.a) + dy * sin(o.a)
				var sd: float = -dx * sin(o.a) + dy * cos(o.a)
				if f > 0 and f < 50 and absf(sd) < 20:
					o.baan_nu = clampf(o.baan_nu + (-1.5 if sd > 0 else 1.5), -30, 30)
		o.baan_nu += (o.lane - o.baan_nu) * 0.01
		var doel_p: Vector2 = baan[kijk] + baan_normaal(kijk) * o.baan_nu
		o.a += clampf(wrapf(atan2(doel_p.y - o.y, doel_p.x - o.x) - o.a, -PI, PI), -0.09, 0.09)
		var bocht := maxf(baan_bocht[o.idx], baan_bocht[(o.idx + 10) % m])
		var wil: float = o.top * (1 - bocht * (1.25 - o.skill)) * (0.6 if o.mist > 0 else 1.0)
		o.v += o.acc if wil > o.v else -0.2
		o.v = maxf(0, o.v)
		o.x += cos(o.a) * o.v
		o.y += sin(o.a) * o.v
		var ni := int(_baan_dichtst(Vector2(o.x, o.y), o.idx).x)
		if o.idx > m - 20 and ni < 20:
			o.ronde += 1
			if o.ronde >= R.rondes:
				o.klaar = true
				R.finish.append(o.n)
		o.idx = ni
		var dv := pos - Vector2(o.x, o.y)
		var dd := dv.length()
		if dd < 24 and dd > 0:
			pos += dv / dd * 1.5
			o.x -= dv.x / dd
			o.y -= dv.y / dd
			o.v *= 0.97
	var mijn: int = R.p_ronde * m + R.p_idx
	R.positie = 1 + R.rs.filter(func(o): return o.ronde * m + o.idx > mijn).size()


# ------------------------------------------------------------------ personages

func personage_vrij(i: int) -> bool:
	return i == 0 or (i == 1 and missies_klaar >= 1) or (i == 2 and missies_klaar >= 4)


func wissel_personage(i: int) -> void:
	if rc != null:
		rc_stop()
	if trein_rit != null:
		melding.emit("Wacht tot je uit de trein bent")
		return
	if i == personage or not personage_vrij(i):
		return
	if gezocht > 0:
		melding.emit("Raak eerst de politie kwijt voordat je wisselt!")
		return
	if race != null or (missie != null and not missie.M.get("team", false)):
		melding.emit("Maak eerst je missie of race af")
		return
	if not te_voet:
		if is_lucht(soort) and hoogte > 0:
			melding.emit("Eerst landen!")
			return
		if snelheid.length() > 1.5:
			melding.emit("Eerst stoppen!")
			return
		wissel_auto()
	if mijn_auto != null:
		_parkeer(mijn_auto)
		mijn_auto = null
	personages[personage].pos = pos
	personages[personage].hoek = hoek
	personages[personage].out = outfit.duplicate()
	personage = i
	var c: Dictionary = personages[i]
	if c.pos == null:
		c.pos = pos
	pos = c.pos
	hoek = c.hoek
	var team: bool = missie != null and missie.M.get("team", false)
	if not team:
		# Meteen naar je eigen huis. Woon je in een ander land? Dan reis je erheen.
		if c.out != null:
			outfit.merge(c.out, true)
		var land: int = HUIS_LAND[i]
		if land != Stad.land:
			naar_huis = true
			melding.emit("Je speelt nu als %s! Op naar huis in %s..." % [namen[i], Stad.LANDEN[land].naam])
			reis_naar(land)
			return
		_zet_thuis()
		melding.emit("Je speelt nu als %s!" % namen[i])
		opslaan()
		return
	snelheid = Vector2.ZERO
	te_voet = true
	op_dak = false
	parachute = -1
	perron = -1     # niet blijven "zweven" op een perron
	klim = 0.0
	klimt = false
	if c.out != null:
		outfit.merge(c.out, true)
	melding.emit("Je speelt nu als %s!" % namen[i])
	opslaan()


## In welk land woont elk personage? 0 = jij (Turbo Stad), 1 = Ronnie (Megastad), 2 = Bram (Palmeiland).
const HUIS_LAND := [0, Stad.RHUIS_LAND, Stad.VILLA_LAND]
static var naar_huis := false   ## na het reizen meteen in je eigen huis zetten


## Zet het huidige personage in zijn eigen huis (in dit land).
func _zet_thuis() -> void:
	te_voet = true
	soort = "auto"
	hoogte = 0
	snelheid = Vector2.ZERO
	op_dak = false
	parachute = -1
	perron = -1
	klim = 0.0
	klimt = false
	hoek = PI / 2
	match personage:
		0:
			pos = THUIS + Vector2(0, 20)
			sloten["thuis"] = true
			ga_binnen("home")
		1:
			pos = RHUIS + Vector2(0, 20)
			sloten["rhuis"] = true
			if ronnie_huis:
				ga_binnen("rhome")
			else:
				melding.emit("Ronnie heeft nog geen huis. Dit huis staat te koop (€2000)!")
		2:
			pos = VILLA + Vector2(0, 20)
			sloten["villa"] = true
			ga_binnen("villa")


# ------------------------------------------------------------------ telefoon

func contact_naam(k: String) -> String:
	return namen[0] if k == "ik" else CONTACTEN[k].n


func contacten() -> Array:
	return ["bram", "ronnie", "ruud", "bezorg", "ik"].filter(func(k):
		return not (k == "ik" and personage == 0) and not (k == "ronnie" and personage == 1) \
			and not (k == "bram" and personage == 2) and not (k == "ronnie" and missies_klaar < 1))


func aantal_ongelezen() -> int:
	var n := 0
	for k in ongelezen:
		n += ongelezen[k]
	return n


func sms(wie: String, tekst: String, stil := false) -> void:
	chat[wie].append({"f": "th", "t": tekst})
	if chat[wie].size() > 40:
		chat[wie].pop_front()
	if telefoon_chat != wie:
		ongelezen[wie] += 1
		if not stil:
			melding.emit("📱 Bericht van %s: %s" % [contact_naam(wie), tekst if tekst.length() <= 40 else tekst.substr(0, 38) + "..."])


## De antwoorden die je in een chat kunt kiezen. a = wat de ander terugzegt.
func telefoon_antwoorden(k: String) -> Array:
	var rs := []
	var M = MIS[missies_klaar] if missies_klaar < MIS.size() else null
	match k:
		"bram":
			if not verkenmodus and missie == null and M != null:
				rs.append({"t": "Heb je een klus voor me?", "a": func(): return "Ja! De klus heet \"%s\". %s. Zeg het maar als je wilt beginnen." % [M.n, M.d.split(". ")[0]]})
				rs.append({"t": "Start de missie!", "a": func(): return "Top, succes! Ik stuur je de details.", "dan": func(): paneel.emit("missie")})
			if missie != null:
				rs.append({"t": "Hoe moet het ook alweer?", "a": func(): return "Even kijken... %s. Snel een beetje!" % missie.M.txt.call(missie)})
			if verkenmodus:
				rs.append({"t": "Heb je een klus?", "a": func(): return "Nee joh, vandaag verkennen we gewoon de stad. Geniet ervan!"})
			rs.append({"t": "Hoe gaat het, baas?", "a": func(): return ["Prima! Ik zit in mijn villa met een limonade.", "Druk druk druk. Een baas heeft nooit vrij!", "Goed hoor. Pas jij een beetje op met die politie?"].pick_random()})
			rs.append({"t": "Mag ik geld lenen?", "a": func(): return ["Haha, nee! Verdien het zelf maar met een klus.", "Geld groeit niet aan bomen, maatje."].pick_random()})
		"ronnie":
			rs.append({"t": "Zin om te racen?", "a": func(): return "Altijd! Tik op \"Race tegen jou!\" als je in een auto zit, dan zie je me op het Turbo Circuit. Ik win toch wel 😜"})
			rs.append({"t": "Race tegen jou!", "a": func():
				return "Kom maar op! 3 rondes. Wie wint krijgt de eer (en jij €200 als je wint)!" if not te_voet and not is_lucht(soort) and race == null else "Stap eerst in een auto, dan zie ik je op het circuit!",
				"dan": func():
					if not te_voet and not is_lucht(soort) and race == null:
						paneel.emit("sluiten")
						race_tegen_ronnie()})
			rs.append({"t": "Wat ben je aan het doen?", "a": func(): return ["Ik oefen mijn snelste sprint. Rappe Ronnie, weet je wel!", "Ik zit in de trein naar station Oost.", "Basketballen. Dat heb ik op het eiland geleerd."].pick_random()})
			rs.append({"t": "Vertel een mop", "a": func(): return ["Wat zegt een auto tegen een andere auto? Ik vind jou wiel leuk!", "Waarom ging de agent naar de bakker? Hij zocht een boef... eh, een broodje!", "Wat is groen en rent door de stad? Een verdwaalde komkommer!"].pick_random()})
		"bezorg":
			rs.append({"t": "Waar is mijn pakketje?", "a": func():
				if bezorgbus != null:
					return "Het ligt al in je brievenbus!" if bezorgbus.weg else "Ons busje is onderweg naar je huis. Even geduld!"
				if not bestellingen.is_empty(): return "Het busje vertrekt bijna!"
				if not brievenbus.is_empty(): return "Het ligt in je brievenbus bij je huis."
				return "Je hebt nu niks besteld. Open Turbo Bestel op je telefoon!"})
			rs.append({"t": "Bedankt!", "a": func(): return ["Graag gedaan! Fijne dag.", "Geen probleem. Tot de volgende bestelling!"].pick_random()})
		"ruud":
			rs.append({"t": "Wat verkoop je?", "a": func(): return "RC-vliegtuigjes! Mini Mus (€80), Turbo Zwaluw (€180) en Stunt Valk (€350). Kom langs bij mijn shop, de blauwe cirkel \"RC\"."})
			rs.append({"t": "Tip voor het vliegen?", "a": func(): return ["Pijltje omhoog geeft gas, omlaag remt af. En let op je batterij!", "Ga niet te ver weg, anders vliegt hij uit zichzelf terug.", "Met een RC-vliegtuig kun je ook munten oppakken!"].pick_random()})
		_:
			rs.append({"t": "Hoi! Hoe gaat het?", "a": func(): return ["Goed! Ik ben thuis wat aan het chillen.", "Ik ben net naar de sportschool geweest. Spierballen!", "Prima. Kom je zo weer langs?"].pick_random()})
	return rs


# ------------------------------------------------------------------ missies

func _ringen() -> Array:
	var a := []
	for i in 5:
		a.append(Vector2((12 + int(stad.rnd() * 66)) * T + T / 2.0, (12 + int(stad.rnd() * 66)) * T + T / 2.0))
	return a


func _maak_missies() -> void:
	MIS.append({"n": "Ontsnapping van het eiland", "r": 250, "lim": 600,
		"d": "Baas Bram heeft hulp nodig: zijn maatje Rappe Ronnie zit vast op het gevangeniseiland. Ga naar de steiger links in de stad, vaar stiekem naar het eiland, bevrijd Ronnie en ontsnap samen!",
		"setup": func(m): m.st = 0,
		"tick": func(m):
			if m.st == 0:
				m_doel = STEIGER
				if STEIGER.distance_to(pos) < 44:
					if not te_voet:
						if snelheid.length() > 1.5:
							return ""
						wissel_auto()
					if mijn_auto != null:
						_parkeer(mijn_auto)
						mijn_auto = null
					m.st = 1
					m_doel = null
					melding.emit("Stiekem naar het eiland varen...")
					_start_boot(Vector2(-T * 0.3, 44.5 * T), Vector2((Stad.ISL_X1 + 1) * T + 10, 44.5 * T), func():
						te_voet = true
						kamer = "escape"
						vd = 0
						kpos = Vector2(RW / 2 + 120, RH - 60)
						zeg("Je bent op het eiland. Zoek Ronnie!"))
			elif m.st == 4:
				m_doel = null
				if gezocht == 0:
					personages[1].pos = pos + Vector2(30, 0)
					return "win"
			return "",
		"txt": func(m): return ["Ga naar de steiger links in de stad", "Varen...", "Bevrijd Ronnie", "Ontsnappen!", "Raak de politie kwijt (%d sterren)" % gezocht][m.st]})
	MIS.append({"n": "Proefrit", "r": 150, "lim": 75, "d": "Baas Bram wil zien hoe goed je rijdt. Rij langs 3 controlepunten voordat de tijd op is.",
		"setup": func(m):
			m.pts = [_weg_plek_dichtbij(), _weg_plek_dichtbij(), _weg_plek_ver_weg()]
			m.k = 0,
		"tick": func(m):
			m_doel = m.pts[m.k]
			if m_doel.distance_to(pos) < 40:
				m.k += 1
				melding.emit("Controlepunt %d/3" % m.k)
				if m.k == 3:
					return "win"
			return "",
		"txt": func(m): return "Controlepunt %d van 3" % (m.k + 1)})
	MIS.append({"n": "Breekbaar pakket", "r": 200, "lim": 150, "d": "Haal een pakket vol glazen vazen op bij het depot en breng het weg. Je auto mag niet meer dan 20% schade krijgen!",
		"setup": func(m): m.st = 0,
		"tick": func(m):
			if m.st == 0:
				m_doel = DEPOT
				if not te_voet and DEPOT.distance_to(pos) < 44:
					m.st = 1
					m.hp = auto_hp
					m.naar = _weg_plek_ver_weg()
					melding.emit("Voorzichtig rijden!")
			else:
				m_doel = m.naar
				if auto_hp < m.hp - 20:
					return "Het pakket is gebroken!"
				if not te_voet and m.naar.distance_to(pos) < 44:
					return "win"
			return "",
		"txt": func(m): return "Breng de vazen heel weg" if m.st else "Haal het pakket op bij het depot"})
	MIS.append({"n": "Gele auto", "r": 250, "lim": 180, "d": "Een klant wil een gele auto. Steel de gemarkeerde gele auto uit het verkeer en breng hem naar de garage.",
		"setup": func(m):
			var gekozen_auto: Auto = autos[0]
			for c in autos:
				if c.kleur == Color("#f2c94c") and Vector2(c.x, c.y).distance_to(pos) > T * 6:
					gekozen_auto = c
					break
			gekozen_auto.kleur = Color("#f2c94c")
			m.car = gekozen_auto
			m.st = 0
			gestolen = null,
		"tick": func(m):
			var geel := not te_voet and auto_kleur == Color("#f2c94c")
			if m.st == 0:
				if gestolen == m.car:
					m.st = 1
					melding.emit("Nu naar de garage!")
				else:
					m_doel = Vector2(m.car.x, m.car.y)
			else:
				m_doel = GARAGE
				if geel and GARAGE.distance_to(pos) < 44:
					return "win"
			return "",
		"txt": func(m): return "Breng de gele auto naar de garage" if m.st else "Steel de gele auto"})
	MIS.append({"n": "Grote ontsnapping", "r": 300, "lim": 180, "d": "Bram heeft de politie op je afgestuurd om je te testen. Je krijgt 3 sterren. Raak ze allemaal kwijt!",
		"setup": func(_m): voeg_ster_toe(3),
		"tick": func(_m):
			m_doel = null
			return "win" if gezocht == 0 else "",
		"txt": func(_m): return "Raak de politie kwijt (%d sterren)" % gezocht})
	MIS.append({"n": "Vliegshow", "r": 350, "lim": 240, "d": "Vlieg met een vliegtuig door 5 ringen boven de stad. Een vliegtuig vind je op de luchthaven.",
		"setup": func(m):
			m.pts = _ringen()
			m.k = 0
			m.ring = true,
		"tick": func(m):
			m_doel = m.pts[m.k]
			if not te_voet and is_lucht(soort) and hoogte > 0.5 and m_doel.distance_to(pos) < 50:
				m.k += 1
				melding.emit("Ring %d/5" % m.k)
				if m.k == 5:
					return "win"
			return "",
		"txt": func(m): return ("Vlieg door ring " if not te_voet and is_lucht(soort) else "Pak een vliegtuig of helikopter! Ring ") + "%d van 5" % (m.k + 1)})
	MIS.append({"n": "Haaienmaatje", "r": 400, "lim": 240, "d": "Lok een politieauto de zee in, zodat de haai hem pakt. Je krijgt 2 sterren om te beginnen.",
		"setup": func(_m):
			voeg_ster_toe(2)
			haai_at_politie = false,
		"tick": func(_m):
			m_doel = null
			if haai_at_politie:
				return "win"
			if gezocht == 0:
				voeg_ster_toe(2)
			return "",
		"txt": func(_m): return "Lok de politie het water in"})
	MIS.append({"n": "De grote klap", "houses": true, "r": 600, "lim": 240, "d": "Beroof 3 mensen en kom daarna veilig thuis, zonder gepakt te worden.",
		"setup": func(m): m.robs = 0,
		"tick": func(m):
			if m.robs < 3:
				m_doel = null
			else:
				m_doel = THUIS
				if te_voet and THUIS.distance_to(pos) < 40:
					return "win"
			return "",
		"txt": func(m): return "Beroof mensen: %d/3" % m.robs if m.robs < 3 else "Ga snel naar huis!"})
	MIS.append({"n": "Snelle bezorger", "r": 350, "lim": 300, "d": "Bram heeft een drukke dag. Haal 3 pakketjes op bij het depot en bezorg ze, allemaal binnen de tijd.",
		"setup": func(m):
			m.k = 0
			m.st = 0,
		"tick": func(m):
			if m.st == 0:
				m_doel = DEPOT
				if DEPOT.distance_to(pos) < 44:
					m.st = 1
					m.naar = _weg_plek_ver_weg()
					melding.emit("Pakketje %d opgehaald!" % (m.k + 1))
			else:
				m_doel = m.naar
				if m.naar.distance_to(pos) < 44:
					m.k += 1
					m.st = 0
					melding.emit("Bezorgd %d/3" % m.k)
					if m.k == 3:
						return "win"
			return "",
		"txt": func(m): return ("Bezorg pakketje " if m.st else "Haal pakketje ") + "%d van 3" % (m.k + 1)})
	MIS.append({"n": "Taxibaas", "r": 400, "lim": 420, "d": "Bram wil dat je een paar dagen taxi rijdt. Breng 3 klanten weg. De pijl wijst naar iemand die Taxi! roept. Rij erheen en stop naast hem.",
		"setup": func(m): m.taxi = 0,
		"tick": func(m):
			if rit != null:
				m_doel = rit.doel
			else:
				m_doel = null
				var bd := 1e9
				for p in voetgangers:
					if p.taxi and p.down == 0 and not p.in_auto and Vector2(p.x, p.y).distance_to(pos) < bd:
						bd = Vector2(p.x, p.y).distance_to(pos)
						m_doel = Vector2(p.x, p.y)
			return "win" if m.taxi >= 3 else "",
		"txt": func(m): return "Taxiritjes: %d/3 · %s" % [m.taxi, "stap in een auto" if te_voet else ("breng je klant weg" if rit != null else "volg de pijl naar iemand die Taxi! roept en stop naast hem")]})
	MIS.append({"n": "Circuitkampioen", "r": 500, "lim": 600, "d": "Laat zien dat je de snelste bent: win een race op het Turbo Circuit (rechtsonder).",
		"setup": func(m): m.raceWin = false,
		"tick": func(m):
			m_doel = null if race != null else RACE_START
			return "win" if m.raceWin else "",
		"txt": func(_m): return "Win de race!" if race != null else "Rij naar het Turbo Circuit"})
	MIS.append({"n": "Dakspringer", "r": 550, "lim": 600, "d": "Pak een vliegtuig, spring eruit met een parachute en land op het dak van een gebouw. Een parachute koop je in de winkel.",
		"setup": func(m): m.roof = false,
		"tick": func(m):
			m_doel = null
			return "win" if m.roof else "",
		"txt": func(_m): return "Spring met je parachute op een dak" if voorraad.para > 0 else "Koop eerst een parachute in de winkel"})
	MIS.append({"n": "Een bus voor Bram", "r": 700, "lim": 420, "d": "Bram wil een eigen bus voor zijn bedrijf. Steel een lange rode bus uit het verkeer en breng hem naar zijn missiebord.",
		"setup": func(_m): pass,
		"tick": func(_m):
			var in_bus := not te_voet and soort == "auto" and auto_type == "bus"
			m_doel = MISSIEBORD if in_bus else null
			return "win" if in_bus and MISSIEBORD.distance_to(pos) < 60 else "",
		"txt": func(_m): return "Breng de bus naar het missiebord van Bram" if not te_voet and auto_type == "bus" else "Steel een rode bus"})
	MIS.append({"n": "De grote bankkluis", "houses": true, "r": 1000, "lim": 420,
		"d": "De grootste klus van allemaal: ga de Turbo Bank in, kraak de kluis (druk steeds op E), pak 3 geldzakken en ontsnap. Het alarm gaat meteen af, dus wees snel!",
		"setup": func(m):
			m.bank = true
			m.crack = 0.0
			m.cracked = false
			m.alarm = false
			m.bags = [false, false, false]
			m.out = false,
		"tick": func(m):
			if not m.out:
				m_doel = BANK
				if kamer == "" and not m.bags.has(false):
					m.out = true
					voeg_ster_toe(4)
					melding.emit("Je bent buiten met de buit! Raak de politie kwijt!")
			else:
				m_doel = null
				if gezocht == 0:
					geld += 1500
					melding.emit("De buit is binnen: +€1500 extra!")
					return "win"
			return "",
		"txt": func(m):
			if m.out: return "Raak de politie kwijt (%d sterren)" % gezocht
			if not m.bags.has(false): return "Snel naar buiten!"
			return "Pak de geldzakken: %d/3" % m.bags.count(true) if m.cracked else "Ga de bank in en kraak de kluis"})
	MIS.append({"n": "Het Drietal", "team": true, "houses": true, "r": 800, "lim": 900,
		"d": "Baas Bram heeft een groot plan en daarvoor zijn alle drie de poppetjes nodig! Eerst haal jij de plattegrond op met de trein. Dan rijdt Rappe Ronnie naar het verzamelpunt. Tot slot vliegt Baas Bram met een helikopter naar Ronnie toe. Wissel van poppetje met C.",
		"setup": func(m):
			m.st = 0
			m.meet = null
			m.trein_klaar = false
			m.met_trein = false
			m.hint = false,
		"tick": func(m):
			var cen: Vector2 = stations[0].pos
			if m.st == 0:
				if personage != 0:
					m_doel = null
					return ""
				m_doel = cen
				if trein_rit != null and trein_rit.naar == 0:
					m.met_trein = true
				if m.trein_klaar or (cen.distance_to(pos) < 40 and trein_rit == null and te_voet and m.met_trein):
					m.st = 1
					melding.emit("Je hebt de plattegrond! Druk op C en kies Rappe Ronnie.")
					m_doel = null
				elif cen.distance_to(pos) < 40 and trein_rit == null and not m.met_trein and not m.hint:
					m.hint = true
					melding.emit("Neem de trein vanaf een ander station naar Centraal!")
			elif m.st == 1:
				m_doel = null
				if personage == 1:
					m.st = 2
					m.meet = _weg_plek_ver_weg()
					melding.emit("Ronnie: pak een auto en rij naar het verzamelpunt!")
			elif m.st == 2:
				if personage != 1:
					m_doel = null
					return ""
				m_doel = m.meet
				if not te_voet and not is_lucht(soort) and m.meet.distance_to(pos) < 44 and snelheid.length() < 1.5:
					m.st = 3
					melding.emit("Ronnie wacht. Druk op C en kies Baas Bram!")
			elif m.st == 3:
				m_doel = null
				if personage == 2:
					m.st = 4
					melding.emit("Bram: pak een helikopter op de luchthaven en vlieg naar Ronnie!")
			else:
				if personage != 2:
					m_doel = null
					return ""
				var heli := not te_voet and soort == "heli"
				m_doel = m.meet if heli else HELIPLATFORMS[0]
				if heli and m.meet.distance_to(pos) < 90 and hoogte == 0:
					return "win"
			return "",
		"txt": func(m):
			match int(m.st):
				0: return "Neem de trein naar station Centraal" if personage == 0 else "Wissel naar %s (C)" % namen[0]
				1: return "Wissel naar Rappe Ronnie (C)"
				2: return "Rij met een auto naar het verzamelpunt" if personage == 1 else "Wissel naar Rappe Ronnie (C)"
				3: return "Wissel naar Baas Bram (C)"
			if personage != 2: return "Wissel naar Baas Bram (C)"
			return "Vlieg naar Ronnie en land naast hem" if not te_voet and soort == "heli" else "Pak een helikopter op de luchthaven"})


## Nieuwe verhaalmissies van Baas Bram (16 t/m 20), na Het Drietal.
func _maak_meer_missies() -> void:
	MIS.append({"n": "Overval in het winkelcentrum", "r": 600, "lim": 300,
		"d": "Bram heeft geld nodig. Ga Winkelcentrum De Turbo in, overval een winkel (druk op R) en raak daarna de politie kwijt.",
		"setup": func(m): m.robs = 0,
		"tick": func(m):
			if m.robs == 0:
				m_doel = WINKEL
				return ""
			m_doel = null
			return "win" if gezocht == 0 and kamer == "" else "",
		"txt": func(m): return "Overval een winkel in het winkelcentrum (R)" if m.robs == 0 else ("Ga naar buiten!" if kamer != "" else "Raak de politie kwijt (%d sterren)" % gezocht)})
	MIS.append({"n": "Treinkoerier", "r": 450, "lim": 360,
		"d": "Bram heeft een geheime envelop op station Zuid. Koop een kaartje bij een loket, neem de trein naar Zuid en loop de trap af.",
		"setup": func(m): m.st = 0,
		"tick": func(m):
			var zuid: Dictionary = stations[3]
			if m.st == 0:
				m_doel = stations[station_nu].pos if trein_rit == null else stations[trein_rit.van].c
				if trein_rit != null and trein_rit.naar == 3 and trein_rit.fase == "rit":
					m.st = 1
			elif m.st == 1:
				m_doel = null
				if trein_rit == null and perron == 3:
					m.st = 2
					melding.emit("Je hebt de envelop! Loop de trap af.")
			else:
				m_doel = zuid.trap
				if perron < 0:
					return "win"
			return "",
		"txt": func(m): return ["Neem de trein naar station Zuid", "In de trein naar Zuid...", "Loop de trap af"][m.st]})
	MIS.append({"n": "Straaljager lenen", "r": 800, "lim": 360,
		"d": "Bram wil een straaljager! Sluip de luchtmachtbasis op, steel een straaljager en land hem op de grote luchthaven. Pas op voor de bewakers.",
		"setup": func(m): m.st = 0,
		"tick": func(m):
			var jet := not te_voet and soort == "vliegtuig" and auto_kleur == Stad.JET_KLEUR
			var baan := Rect2(Vector2(Stad.LH_BAAN.position) * T, Vector2(Stad.LH_BAAN.size) * T)
			if not jet:
				m_doel = Vector2(Stad.BASIS.get_center()) * T
				return ""
			m_doel = baan.get_center()
			if hoogte == 0 and baan.grow(T).has_point(pos) and snelheid.length() < 1.5:
				return "win"
			return "",
		"txt": func(_m):
			if te_voet or auto_kleur != Stad.JET_KLEUR: return "Steel een straaljager op de luchtmachtbasis"
			return "Land op de baan van de grote luchthaven en stop" if hoogte > 0 or snelheid.length() >= 1.5 else "Geland!"})
	MIS.append(_punten_klus("Supersprinter", 500, 90, "Hoe goed is je stamina? Ren te voet langs 6 vlaggen door de stad. Eet eerst iets, dan kun je langer rennen!",
		"voet", "Vlag", func() -> Array:
			var a := []
			for k in 6:
				a.append(_weg_plek_dichtbij())
			return a, -1, false))
	MIS.append({"n": "De grootste achtervolging", "r": 1500, "lim": 420,
		"d": "Bram wil weten of jij de allerbeste bent. Je krijgt 5 sterren. Raak ze allemaal kwijt zonder gepakt te worden!",
		"setup": func(_m): voeg_ster_toe(5),
		"tick": func(_m):
			m_doel = null
			return "win" if gezocht == 0 else "",
		"txt": func(_m): return "Raak de politie kwijt (%d sterren)" % gezocht})


func _weg_plek_dichtbij() -> Vector2:
	while true:
		var p := _willekeurige_weg_plek()
		var d := p.distance_to(pos)
		if d > T * 5 and d < T * 18:
			return p
	return Vector2.ZERO


## Welke missie is de volgende (of null als je ze allemaal hebt gedaan)?
## Klussen in Megastad (1) en op Palmeiland (2). Die kun je zo vaak doen als je wilt.
var LAND_MIS := {}

## Een klus waarbij je langs een rij punten moet: te voet ("voet"), met een auto ("auto") of vliegend ("lucht").
## `voor` = alleen voor dit personage (-1 = iedereen). `klus` = false voor een verhaalmissie van Bram.
func _punten_klus(naam: String, beloning: int, tijd: int, uitleg: String, wie: String, punt_naam: String, maak: Callable, voor := -1, klus := true) -> Dictionary:
	return {"n": naam, "r": beloning, "lim": tijd, "d": uitleg, "land": klus, "voor": voor,
		"setup": func(m):
			m.pts = maak.call()
			m.k = 0
			m.ring = wie == "lucht",
		"tick": func(m):
			m_doel = m.pts[m.k]
			var goed := te_voet if wie == "voet" else ((not te_voet and soort == "auto") if wie == "auto" else (not te_voet and is_lucht(soort) and hoogte > 0.5))
			if goed and m_doel.distance_to(pos) < (55.0 if wie == "lucht" else 44.0):
				m.k += 1
				geluid.emit("munt")
				melding.emit("%s %d/%d" % [punt_naam, m.k, m.pts.size()])
				if m.k == m.pts.size():
					return "win"
			return "",
		"txt": func(m):
			var hint := {"voet": "Stap uit en loop! ", "auto": "Pak een auto! ", "lucht": "Pak een vliegtuig of helikopter! "}
			var goed := te_voet if wie == "voet" else ((not te_voet and soort == "auto") if wie == "auto" else (not te_voet and is_lucht(soort)))
			return ("" if goed else hint[wie]) + "%s %d van %d" % [punt_naam, m.k + 1, m.pts.size()]}


func _maak_land_missies() -> void:
	var weg := func(n: int) -> Array:
		var a := []
		for i in n:
			a.append(_weg_plek_ver_weg())
		return a
	LAND_MIS[1] = [
		_punten_klus("Koerier tussen de torens", 300, 200, "Een groot kantoor heeft haast: breng 4 pakketjes rond met een auto. Volg de pijl!",
			"auto", "Adres", weg.bind(4)),
		_punten_klus("Rondje om de torens", 450, 240, "Vlieg met een helikopter of vliegtuig door 5 ringen tussen de wolkenkrabbers. Die vind je op de luchthaven.",
			"lucht", "Ring", _ringen),
		_punten_klus("Spitsuur", 380, 150, "Iedereen wil tegelijk naar huis! Breng 5 mensen weg met een auto. Pas op voor de drukte.",
			"auto", "Adres", weg.bind(5)),
		_punten_klus("Hotdogs rondbrengen", 220, 120, "De hotdogkraam heeft het druk. Loop 4 hotdogs rond, ze moeten warm blijven!",
			"voet", "Klant", func() -> Array: return [_weg_plek_dichtbij(), _weg_plek_dichtbij(), _weg_plek_dichtbij(), _weg_plek_dichtbij()]),
		# Alleen voor Rappe Ronnie (hij woont hier)
		_punten_klus("Ronnie: verhuisdozen", 500, 240, "Ronnie gaat verhuizen! Haal met een auto 3 dozen op en breng ze naar zijn huis.",
			"auto", "Doos", func() -> Array: return [_weg_plek_ver_weg(), _weg_plek_ver_weg(), _weg_plek_ver_weg(), RHUIS], 1),
		_punten_klus("Ronnie: de snelste van de stad", 450, 60, "Rappe Ronnie wil laten zien dat hij de snelste is. Ren langs 6 vlaggen. Gebruik spatie om te rennen!",
			"voet", "Vlag", func() -> Array:
				var a := []
				for k in 6:
					a.append(_weg_plek_dichtbij())
				return a, 1),
		_punten_klus("Stadspark-sprint", 200, 75, "Ren zo snel als je kunt langs 5 vlaggen in het grote stadspark.",
			"voet", "Vlag", func() -> Array:
				var a := []
				var r := Rect2(51 * T, 35 * T, 19 * T, 19 * T)  # het grote stadspark
				for i in 5:
					a.append(r.position + Vector2(randf(), randf()) * r.size)
				return a),
	]
	LAND_MIS[2] = [
		_punten_klus("Kokosnoten rapen", 250, 150, "Bram wil verse kokosmelk in zijn villa. Raap 6 kokosnoten onder de palmbomen.",
			"voet", "Kokosnoot", func() -> Array:
				var bomen := []
				for park in stad.parken:
					bomen.append_array(park.bomen)
				bomen.shuffle()
				var a := []
				for b in bomen.slice(0, 6):
					a.append(Vector2(b[0], b[1]) + Vector2(14, 10))
				return a),
		_punten_klus("Strandrace", 350, 150, "Race met een auto over het strand rond het hele eiland, langs 6 vlaggen.",
			"auto", "Vlag", func() -> Array:
				return [Vector2(10, 2), Vector2(60, 2), Vector2(100, 2), Vector2(127, 60), Vector2(70, 87), Vector2(2, 45)].map(
					func(t: Vector2) -> Vector2: return (t + Vector2(0.5, 0.5)) * T)),
		_punten_klus("Rondvlucht voor toeristen", 400, 240, "Toeristen willen het eiland van boven zien. Vlieg door 5 ringen.",
			"lucht", "Ring", _ringen),
		_punten_klus("Schelpen zoeken", 260, 150, "Zoek 6 mooie schelpen op het strand rond het eiland.",
			"voet", "Schelp", func() -> Array:
				var a := []
				while a.size() < 6:
					var t := Vector2i(randi_range(0, Stad.NX - 1), randi_range(0, Stad.NY - 1))
					if stad.tegel(t.x, t.y) == Stad.ZAND and Vector2(t * T).distance_to(pos) < 40 * T:
						a.append((Vector2(t) + Vector2(0.5, 0.5)) * T)
				return a),
		_punten_klus("Hotelbezorging", 330, 200, "De hotels hebben nieuwe handdoeken nodig. Breng ze met een auto naar 4 hotels.",
			"auto", "Hotel", weg.bind(4)),
		# Alleen voor Baas Bram (hij woont hier)
		_punten_klus("Bram: feest in de villa", 600, 300, "Bram geeft een feest! Haal met een auto 3 gasten op en breng ze naar Villa Bram.",
			"auto", "Gast", func() -> Array: return [_weg_plek_ver_weg(), _weg_plek_ver_weg(), _weg_plek_ver_weg(), VILLA], 2),
		_punten_klus("Bram: de baas van de lucht", 650, 240, "Bram wil zijn eiland bekijken vanuit de lucht. Vlieg door 6 ringen.",
			"lucht", "Ring", func() -> Array: return _ringen() + [_ringen()[0]], 2),
	]


func start_land_missie(i: int) -> void:
	var M: Dictionary = LAND_MIS[Stad.land][i]
	missie = {"M": M, "t": M.lim * 60}
	M.setup.call(missie)
	melding.emit("Klus: " + M.n)


func volgende_missie():
	return MIS[missies_klaar] if missies_klaar < MIS.size() else null


func start_missie() -> void:
	var M = volgende_missie()
	if M == null:
		return
	missie = {"M": M, "t": M.lim * 60}
	M.setup.call(missie)
	melding.emit("Missie: " + M.n)
	get_tree().create_timer(1.5).timeout.connect(func():
		sms("bram", "Succes met \"%s\"! Weet je het niet meer? App me gewoon." % M.n, true))
	if M.get("team", false):
		get_tree().create_timer(2.5).timeout.connect(func():
			sms("ik" if personage == 1 else "ronnie", "Het Drietal gaat beginnen! Wissel met C als het jouw beurt is.", true))


func _missie_tik() -> void:
	if missie == null:
		return
	missie.t -= 1
	var r: String = missie.M.tick.call(missie)
	if r == "win" and missie.M.get("land", false):
		geld += missie.M.r
		melding.emit("Klus gelukt! +€%d" % missie.M.r)
		geluid.emit("pakket")
		missie = null
		m_doel = null
		opslaan()
		return
	if r == "win":
		var beloning: int = missie.M.r
		geld += beloning
		missies_klaar += 1
		if missies_klaar == 1:
			get_tree().create_timer(2.5).timeout.connect(func(): melding.emit("Rappe Ronnie is vrijgespeeld! Druk op C om van personage te wisselen"))
		if missies_klaar == 4:
			get_tree().create_timer(2.5).timeout.connect(func(): melding.emit("Baas Bram is vrijgespeeld! Druk op C om te wisselen"))
		melding.emit("Missie gelukt! +€%d" % beloning)
		var nm = volgende_missie()
		get_tree().create_timer(3.5).timeout.connect(func():
			sms("bram", "Goed gedaan! Er staat €%d voor je klaar.%s" % [beloning,
				" Ik heb alweer een nieuwe klus: \"%s\". App me als je zin hebt!" % nm.n if nm != null and not verkenmodus else ""]))
		missie = null
		m_doel = null
		opslaan()
		nieuwe_opdracht()
		return
	if r != "":
		_missie_mislukt(r)
	elif missie.t <= 0:
		_missie_mislukt("De tijd is op!")


func _missie_mislukt(waarom: String) -> void:
	if missie == null:
		return
	melding.emit("Missie mislukt: " + waarom)
	get_tree().create_timer(3.0).timeout.connect(func():
		sms("bram", ["Jammer joh! Probeer het gewoon nog een keer.", "Oei, dat ging mis. Volgende keer beter!"].pick_random()))
	missie = null
	m_doel = null
	nieuwe_opdracht()


## Bij de start: in de verhaalmodus belt Bram meteen met een klus.
func begin_modus() -> void:
	nieuwe_opdracht()
	if thuisland() and not verkenmodus and missie == null and missies_klaar < MIS.size():
		melding.emit("Baas Bram belt: Ik heb meteen een klus voor je!")
		get_tree().create_timer(1.6).timeout.connect(func():
			if missie == null and kamer == "" and not _over:
				paneel.emit("missie"))
	elif verkenmodus:
		melding.emit("Verkenmodus: rij en loop vrij rond!")


## De tekst bovenin beeld en de kleur ervan. Leeg = de gewone bezorgopdracht.
func opdracht_tekst() -> Array:
	if rit != null and race == null and missie == null:
		return ["TAXI: breng je passagier naar %s  (%ds)" % [rit.plek, ceili(rit.t / 60.0)], Color("#a8ffb0")]
	if race != null:
		if race.aftel > 0:
			return ["Circuitrace: klaar voor de start!", Color("#ffb36b")]
		return ["RACE: ronde %d/%d  ·  positie %d/%d%s" % [maxi(1, race.p_ronde + 1), race.rondes, race.positie, race.rs.size() + 1,
			" (tegen Ronnie)" if race.duel else ""], Color("#ffb36b")]
	if missie != null:
		return ["MISSIE: %s  (%ds)" % [missie.M.txt.call(missie), ceili(missie.t / 60.0)], Color("#e0b3ff")]
	return ["", Color.WHITE]


# ------------------------------------------------------------------ opslaan en laden

static func opslag_pad(n: int) -> String:
	return "user://turbo-stad-opslag%d.json" % n


static func opslag_info(n: int):
	if not FileAccess.file_exists(opslag_pad(n)):
		return null
	var d = JSON.parse_string(FileAccess.get_file_as_string(opslag_pad(n)))
	return d if d is Dictionary else null


func opslaan() -> void:
	var post: Array = brievenbus + bestellingen
	if bezorgbus != null and not bezorgbus.weg:
		post += bezorgbus.lading
	var g := []
	for x in garages:
		g.append(x.autos)
	var p := []
	for c in personages:
		p.append({"pos": [c.pos.x, c.pos.y] if c.pos != null else null, "out": c.out})
	var d := {"geld": geld, "kluis": kluis, "bezorgd": bezorgd, "missies": missies_klaar, "leven": leven,
		"energie": energie, "tas": tas, "koelkast": koelkast, "kleur": auto_kleur.to_html(false), "tijd": spel_min,
		"upgrades": upgrades, "voorraad": voorraad, "vliegtuig": heb_vliegtuig, "heli": heb_heli, "outfit": outfit,
		"rugtas": rugtas, "verkennen": verkenmodus, "ronnie_huis": ronnie_huis, "garages": g, "personage": personage,
		"personages": p, "naam": namen[0], "post": post, "rc": rc_bezit, "rc_keuze": rc_keuze, "rc_dag": rc_dag,
		"chat": chat, "ongelezen": ongelezen, "fit": fit, "sta_xp": sta_xp, "land": Stad.land, "ticket": ticket, "t": Time.get_unix_time_from_system()}
	var f := FileAccess.open(opslag_pad(opslag), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


func laad(n: int) -> bool:
	opslag = n
	var d = opslag_info(n)
	if d == null:
		return false
	geld = int(d.get("geld", 0))
	kluis = int(d.get("kluis", 0))
	bezorgd = int(d.get("bezorgd", 0))
	missies_klaar = int(d.get("missies", 0))
	leven = maxf(20, d.get("leven", 100))
	energie = d.get("energie", 100)
	tas = int(d.get("tas", 0))
	koelkast = int(d.get("koelkast", 2))
	auto_kleur = Color(d.get("kleur", "e8412c"))
	spel_min = d.get("tijd", spel_min)
	for k in d.get("upgrades", {}):
		upgrades[k] = int(d.upgrades[k])
	for k in d.get("voorraad", {}):
		voorraad[k] = int(d.voorraad[k])
	outfit.merge(d.get("outfit", {}), true)
	var rt: Array = d.get("rugtas", [])
	for i in mini(3, rt.size()):
		rugtas[i] = rt[i]
	ronnie_huis = d.get("ronnie_huis", false)
	var g: Array = d.get("garages", [])
	for i in mini(garages.size(), g.size()):
		garages[i].autos = g[i]
	var p: Array = d.get("personages", [])
	for i in mini(3, p.size()):
		if p[i].pos != null:
			personages[i].pos = Vector2(p[i].pos[0], p[i].pos[1])
		if p[i].out != null:
			personages[i].out = p[i].out
	personage = int(d.get("personage", 0))
	namen[0] = str(d.get("naam", "Jij")).substr(0, 16)
	brievenbus.clear()
	for k in d.get("post", []):
		brievenbus.append(str(k))
	var r: Array = d.get("rc", [])
	for i in mini(3, r.size()):
		rc_bezit[i] = bool(r[i])
	rc_keuze = int(d.get("rc_keuze", -1))
	rc_dag = int(d.get("rc_dag", -1))
	for k in chat:
		if d.get("chat", {}).has(k):
			chat[k] = d.chat[k].slice(-40)
		if d.get("ongelezen", {}).has(k):
			ongelezen[k] = int(d.ongelezen[k])
	if d.has("fit"):
		fit.spd = mini(FIT_MAX, int(d.fit.spd))
		fit.str = mini(FIT_MAX, int(d.fit.str))
		fit.sta = mini(FIT_MAX, int(d.fit.get("sta", 0)))
	sta_xp = float(d.get("sta_xp", 0))
	if d.get("vliegtuig", false) and not heb_vliegtuig:
		heb_vliegtuig = true
		geparkeerd.append({"pos": VLIEGTUIG_PLEK + Vector2(0, 40), "hoek": 0.0, "type": "sedan", "kleur": auto_kleur, "soort": "vliegtuig", "hp": 100, "eigen": true})
	if d.get("heli", false) and not heb_heli:
		heb_heli = true
		geparkeerd.append({"pos": HELIPLATFORMS[2], "hoek": -PI / 2, "type": "sedan", "kleur": auto_kleur, "soort": "heli", "hp": 100, "eigen": true})
	verkenmodus = d.get("verkennen", verkenmodus)
	ticket = int(d.get("ticket", -1))
	if naar_huis:
		# Net van personage gewisseld: meteen in je eigen huis
		naar_huis = false
		aankomst = false
		mijn_auto = null
		_zet_thuis()
	elif aankomst or not thuisland():
		# Net geland (of een opgeslagen spel in het buitenland): je staat buiten bij de terminal
		pos = TERMINAL + Vector2(-40, 0)
		hoek = PI
		te_voet = true
		soort = "auto"
		hoogte = 0
		mijn_auto = null
		aankomst = false
	return true
