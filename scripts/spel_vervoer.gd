class_name SpelVervoer
extends SpelBinnen
## Deel 4 van de spelwereld: treinen, vliegtuigen en helikopters, de parachute,
## RC-vliegtuigjes, het bootje, het politiebusje naar de gevangenis,
## de kaart met automatisch rijden, de brievenbus met bezorgbusje, taxiritjes en beroven.

# --- trein: een rondje spoor boven de stad
const SPOOR_X0 := 17.0 * T
const SPOOR_Y0 := 9.0 * T
const SPOOR_X1 := 65.0 * T
const SPOOR_Y1 := 57.0 * T
const SPOOR_B := SPOOR_X1 - SPOOR_X0
const SPOOR_H := SPOOR_Y1 - SPOOR_Y0
const SPOOR_LENGTE := 2 * (SPOOR_B + SPOOR_H)
const KAARTJE := 5

# --- RC-vliegtuigjes
const RCM := [
	{"n": "Mini Mus", "p": 80, "sp": 3.2, "bat": 30, "c": "#ffd23f", "d": "Rustig vliegtuigje om te oefenen."},
	{"n": "Turbo Zwaluw", "p": 180, "sp": 4.6, "bat": 45, "c": "#5df2ff", "d": "Sneller, en de batterij gaat langer mee."},
	{"n": "Stunt Valk", "p": 350, "sp": 6.0, "bat": 60, "c": "#ff5dd2", "d": "Supersnel. Voor echte piloten!"},
]

# --- bestellen via de telefoon
const BEST := [
	{"k": "pizza", "n": "Pizzadoos (3 maaltijden)", "e": "🍕", "p": 25},
	{"k": "ballon", "n": "Waterballonnen ×5", "e": "🎈", "p": 40},
	{"k": "olie", "n": "Oliespoor ×3", "e": "🛢", "p": 50},
	{"k": "rook", "n": "Rookbommen ×2", "e": "💨", "p": 80},
	{"k": "koffie", "n": "Koffie", "e": "☕", "p": 10},
	{"k": "para", "n": "Parachute", "e": "🪂", "p": 90},
	{"k": "verras", "n": "Verrassingsdoos", "e": "🎁", "p": 30},
]
const BEZORGKOSTEN := 5
const BUS_PLEK := Vector2(9 * T + T / 2.0, 13 * T + T / 2.0)
const TAXI_PLEKKEN := ["het station", "de haven", "het strand", "het ziekenhuis", "de bioscoop",
	"het zwembad", "de markt", "het stadhuis", "de dierentuin", "het vliegveld"]

var stations: Array[Dictionary] = []   ## n, s, p (perron), n_ (richting), pos (ingang)
var treinen: Array[Dictionary] = []
var trein_rit = null                   ## Dictionary: van, naar, fase (wacht/rit), tr
var perron := -1                       ## op welk perron je staat (-1 = niet), daar wacht je op de trein
const PERRON_H := 48.0                 ## hoogte van het perron (het spoor ligt op 46)
var station_nu := 0                    ## voor het stationsvenster

var val_vliegtuig = null               ## een vliegtuig waar je uit bent gesprongen
var vlieg_doel := 1.0                  ## de hoogte waar je vliegtuig naartoe gaat (Z = hoger, X = lager)
const MAX_HOOGTE := 4.0                ## 4 x 160 px: hoog genoeg om over de wolkenkrabbers te vliegen
var _vlieg_bots := 0
var _politie_vlieg_t := 0
var heb_vliegtuig := false
var heb_heli := false

var rc_bezit := [false, false, false]
var rc_keuze := -1
var rc_dag := -1
var rc = null                          ## het RC-vliegtuigje dat nu vliegt (Dictionary)

var boot_rit = null                    ## Dictionary: x, y, doel, a, klaar (Callable)

var bestemming = null                  ## Vector2 of null (gekozen op de grote kaart)
var route: Array[Vector2] = []         ## de route over de weg
var route_baan: Array[Vector2] = []    ## dezelfde route, maar op de rechter rijstrook
var _route_t := 0
var auto_rijden := false
var _ap_vast := 0
var _ap_achteruit := 0
var _wegster := AStarGrid2D.new()      ## padvinder die alleen over de weg gaat

var brievenbus: Array[String] = []
var bestellingen: Array[String] = []
var _bestel_t := 0
var bezorgbus = null                   ## Dictionary: x, y, a, pad, k, lading, wacht, weg

var rit = null                         ## taxirit: p (Ped), doel, t, lim, afstand, plek
var _roep_t := 300

## Bewakers op het militaire vliegveld: pos, thuis, hoek, t (tikken tot de volgende ballon), loop
var bewakers: Array[Dictionary] = []
var _alarm := 0                        ## tikken dat de bewakers nog achter je aan zitten
var _ooit_geraakt := false
const BEWAKER_OUTFIT := {"shirt": "#4b5a2a", "pants": "#3a4a22", "hair": "#1d0f05", "hat": "pet"}


func _init() -> void:
	super()
	if thuisland():
		_maak_spoor()
	_maak_wegster()
	# Helikopters en vliegtuigen op het vliegveld (die kun je stelen)
	geparkeerd.append({"pos": HELIPLATFORMS[0], "hoek": -PI / 2, "type": "sedan", "kleur": Color("#e8412c"), "soort": "heli", "hp": 100, "steel": true})
	geparkeerd.append({"pos": HELIPLATFORMS[1], "hoek": -PI / 2, "type": "sedan", "kleur": Color("#3070ff"), "soort": "heli", "hp": 100, "steel": true})
	# Grote luchthaven (in elk land): het passagiersvliegtuig bij de terminal en vier kleine vliegtuigen
	for gate in Stad.GATE_Y.size():
		geparkeerd.append({"pos": Stad.jumbo_plek(gate), "hoek": -PI / 2, "type": "sedan", "kleur": Stad.JUMBO_KLEUR, "soort": "vliegtuig", "hp": 100, "steel": true})
	var kleuren := ["#f4f6fb", "#e8412c", "#2f80ed", "#ffd23f"]
	for k in 4:
		geparkeerd.append({"pos": Vector2(119.6 * T, [9.5, 16.5, 25.5, 33.0][k] * T), "hoek": 0.0, "type": "sedan", "kleur": Color(kleuren[k]), "soort": "vliegtuig", "hp": 100, "steel": true})
	if not thuisland():
		return
	_vul_parkeerplaats()
	# Militair vliegveld: een straaljager voor elke hangar, met een bewaker erbij
	for k in 4:
		var y := (55.0 + k * 8) * T
		geparkeerd.append({"pos": Vector2(113.5 * T, y), "hoek": 0.0, "type": "sedan", "kleur": Stad.JET_KLEUR, "soort": "vliegtuig", "hp": 100, "steel": true})
		var thuis := Vector2(112 * T, y + 70)
		bewakers.append({"pos": thuis, "thuis": thuis, "hoek": 0.0, "t": 0, "loop": 0.0})
	for y in [52.5, 86.0]:
		var thuis := Vector2(116 * T, y * T)
		bewakers.append({"pos": thuis, "thuis": thuis, "hoek": PI, "t": 0, "loop": 0.0})


## De plekken op de grote parkeerplaats: [positie, hoek]. Vier rijen, twee aan twee met de achterkant tegen elkaar.
static func parkeervakken() -> Array:
	var r := Stad.PARKEERPLAATS
	var lijst := []
	var x0 := r.position.x * T + 24.0
	for rij: Array in [[30.0, -PI / 2], [76.0, PI / 2], [240.0, -PI / 2], [286.0, PI / 2]]:
		var x := x0
		while x < r.end.x * T - 24:
			lijst.append([Vector2(x, r.position.y * T + rij[0]), rij[1]])
			x += 36.0
	return lijst


## Zet een stel auto's op de parkeerplaats (altijd dezelfde, door een vaste seed). Die kun je stelen.
func _vul_parkeerplaats() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 74
	var types := ["sedan", "sedan", "sedan", "sport", "taxi", "van"]
	for v in parkeervakken():
		if rng.randf() < 0.3:
			geparkeerd.append({"pos": v[0], "hoek": v[1], "type": types[rng.randi() % types.size()],
				"kleur": Color(AUTO_KLEUREN[rng.randi() % AUTO_KLEUREN.size()]), "soort": "auto", "hp": 100, "steel": true})


## Laat een auto achter. Er blijven er hooguit 8 auto's staan (vliegtuigen en de auto's op de parkeerplaats tellen niet mee).
func _parkeer(auto: Dictionary) -> void:
	geparkeerd.append(auto)
	var autos_ := geparkeerd.filter(func(a): return not is_lucht(a.get("soort", "auto")) and not a.get("steel", false))
	if autos_.size() > 8:
		geparkeerd.erase(autos_[0])


# ------------------------------------------------------------------ trein

## Punt op het spoor op afstand s (rondje rond). n wijst naar de binnenkant.
func spoor_punt(s: float) -> Dictionary:
	s = fposmod(s, SPOOR_LENGTE)
	if s < SPOOR_B:
		return {"p": Vector2(SPOOR_X0 + s, SPOOR_Y0), "n": Vector2(0, 1)}
	s -= SPOOR_B
	if s < SPOOR_H:
		return {"p": Vector2(SPOOR_X1, SPOOR_Y0 + s), "n": Vector2(-1, 0)}
	s -= SPOOR_H
	if s < SPOOR_B:
		return {"p": Vector2(SPOOR_X1 - s, SPOOR_Y1), "n": Vector2(0, -1)}
	s -= SPOOR_B
	return {"p": Vector2(SPOOR_X0, SPOOR_Y1 - s), "n": Vector2(1, 0)}


func _maak_spoor() -> void:
	var lijst := [["Centraal", 37.5 * T - SPOOR_X0], ["Oost", SPOOR_B + 29.5 * T - SPOOR_Y0],
		["Parkeerplaats", SPOOR_B + 53.5 * T - SPOOR_Y0], ["Zuid", SPOOR_B + SPOOR_H + SPOOR_X1 - 45.5 * T],
		["West", 2 * SPOOR_B + SPOOR_H + SPOOR_Y1 - 37.5 * T]]
	for st in lijst:
		var sp := spoor_punt(st[1])
		# r wijst van het spoor naar de stoep, langs = in de richting van het spoor
		var r: Vector2 = sp.n
		var langs := Vector2(-r.y, r.x)
		var lang := 5 * T
		var c: Vector2 = sp.p + r * 32
		stations.append({"n": st[0], "s": st[1], "p": sp.p, "r": r, "langs": langs,
			"pos": sp.p + r * 92 - langs * 60,          # voor het loket (kaartjes kopen)
			"loket": sp.p + r * 120 - langs * 60,        # het loket zelf, tegen de gebouwen
			"trap": sp.p + r * 92 + langs * 175,         # onderaan de trap
			"trap_top": sp.p + r * 40 + langs * 60,      # bovenaan: waar de loopbrug op het perron komt
			"c": c,                                       # midden van het perron
			"perron": Rect2(c - (langs * lang + r * 34).abs() / 2, (langs * lang + r * 34).abs())})
	treinen.append({"s": stations[0].s - 500, "v": 0.0, "stop": 0, "volgende": 0, "bij": -1, "kleur": Color("#e11d48")})
	treinen.append({"s": stations[3].s - 300, "v": 0.0, "stop": 0, "volgende": 3, "bij": -1, "kleur": Color("#16a34a")})


func _trein_tik() -> void:
	for tr in treinen:
		if tr.stop > 0:
			tr.stop -= 1
			if tr.stop == 0:
				tr.bij = -1
				tr.volgende = (tr.volgende + 1) % stations.size()
		else:
			var st: Dictionary = stations[tr.volgende]
			var d := fposmod(st.s - tr.s, SPOOR_LENGTE)
			var tv := minf(6.5, sqrt(2 * 0.05 * d) + 0.08)
			tr.v = minf(tv, tr.v + 0.05) if tr.v < tv else tv
			if d <= tr.v:
				tr.s = st.s
				tr.v = 0.0
				tr.stop = 150
				tr.bij = tr.volgende
				_trein_aan(tr.volgende, tr)
			else:
				tr.s = fposmod(tr.s + tr.v, SPOOR_LENGTE)
	if trein_rit != null and trein_rit.fase == "wacht":
		var st: Dictionary = stations[trein_rit.van]
		if not te_voet or (perron != trein_rit.van and pos.distance_to(st.c) > 280):
			geld += KAARTJE
			melding.emit("Je liep weg van het perron. Je krijgt je €%d terug." % KAARTJE)
			trein_rit = null
		else:
			for tr in treinen:
				if tr.bij == trein_rit.van:
					_trein_aan(tr.bij, tr)
					break


func _trein_aan(k: int, tr: Dictionary) -> void:
	if trein_rit == null:
		return
	if trein_rit.fase == "wacht" and k == trein_rit.van and te_voet and bij_instap(k):
		trein_rit.fase = "rit"
		trein_rit.tr = tr
		perron = -1
		melding.emit("Instappen! Op weg naar station " + stations[trein_rit.naar].n)
	elif trein_rit.fase == "rit" and trein_rit.tr == tr and k == trein_rit.naar:
		pos = stations[k].c
		perron = k
		sloten["station%d" % k] = true
		trein_rit = null
		melding.emit("Station %s! Uitstappen en de trap af." % stations[k].n)
		if missie != null and missie.has("trein_klaar") and k == 0:
			missie.trein_klaar = true


func koop_kaartje(j: int) -> void:
	if gezocht > 0:
		melding.emit("De politie houdt het station in de gaten! Raak eerst je sterren kwijt.")
		return
	if geld < KAARTJE:
		return
	geld -= KAARTJE
	trein_rit = {"van": station_nu, "naar": j, "fase": "wacht", "tr": null}
	melding.emit("Kaartje gekocht! Loop de trap op en ga in het roze rondje op het perron staan.")


## Een station van dichtbij, in eigen coördinaten: a = langs het spoor, b = van het spoor naar de stoep.
## Je kunt lopen op het perron, de loopbrug, het bordes en de trap. Op de trap ga je steeds hoger.
const STATION_VLAKKEN := [
	[-140.0, 140.0, 15.0, 49.0],   # perron
	[48.0, 72.0, 45.0, 105.0],     # loopbrug over de weg
	[47.0, 73.0, 79.0, 105.0],     # bordes bovenaan de trap
	[70.0, 172.0, 79.0, 105.0],    # trap (a 72 = boven, 165 = beneden)
]


func _station_ab(st: Dictionary, p: Vector2) -> Vector2:
	var d: Vector2 = p - st.p
	return Vector2(d.dot(st.langs), d.dot(st.r))


func _op_station(st: Dictionary, p: Vector2) -> bool:
	var ab := _station_ab(st, p)
	for v in STATION_VLAKKEN:
		if ab.x >= v[0] and ab.x <= v[1] and ab.y >= v[2] and ab.y <= v[3]:
			return true
	return false


## Hoe hoog ben je op het station (0 = op de grond, PERRON_H = boven)?
func station_hoogte() -> float:
	if perron < 0:
		return 0.0
	var ab := _station_ab(stations[perron], pos)
	if ab.x > 72 and ab.y > 75:
		return clampf(PERRON_H * (1.0 - (ab.x - 72.0) / 93.0), 0, PERRON_H)
	return PERRON_H


## Sta je in het roze rondje op het perron? Alleen daar stap je in.
func bij_instap(i: int) -> bool:
	return perron == i and pos.distance_to(stations[i].c) < 40


## Vanaf de stoep de trap op lopen (bij elk station, ook zonder kaartje).
func _check_trap() -> void:
	for i in stations.size():
		var st: Dictionary = stations[i]
		var ab := _station_ab(st, pos)
		if ab.x > 150 and ab.x < 176 and ab.y > 79 and ab.y < 105 and snelheid.dot(st.langs) < -0.2:
			perron = i
			return


## Lopen op het station: perron, loopbrug en trap. Van de trap af lopen = weer op de stoep.
func _perron_lopen() -> void:
	var st: Dictionary = stations[perron]
	if not _op_station(st, pos):
		perron = -1   # vangnet: je staat helemaal niet op dit station
		return
	var m := Vector2(in_stuur, (1.0 if in_rem else 0.0) - (1.0 if in_gas else 0.0))
	if besturing_3d:
		hoek += in_stuur * 0.07
		m = Vector2.from_angle(hoek) * ((1.0 if in_gas else 0.0) - (0.6 if in_rem else 0.0))
	elif m.length() > 0:
		m = m.normalized()
		hoek = m.angle()
	var rennen := in_turbo and turbo > 0.02
	snelheid = m * (3.0 if rennen else 1.9)
	if m.length() > 0:
		loop_fase += snelheid.length() * (1.5 if rennen else 1.0)
	var nieuw := pos + snelheid
	# Onderaan van de trap af gelopen? Dan sta je weer op de stoep.
	var ab := _station_ab(st, nieuw)
	if ab.x > 172 and ab.y > 79 and ab.y < 105:
		perron = -1
		pos = nieuw
		return
	if _op_station(st, nieuw):
		pos = nieuw
	elif _op_station(st, Vector2(nieuw.x, pos.y)):
		pos.x = nieuw.x
	elif _op_station(st, Vector2(pos.x, nieuw.y)):
		pos.y = nieuw.y


# ------------------------------------------------------------------ bewakers op de basis

## Kom je aan een straaljager (of zit je er al in, nog op de grond)? Dan gooien de bewakers waterballonnen.
func _bewakers_tik() -> void:
	var basis := Rect2(Stad.BASIS.position * T, Stad.BASIS.size * T).grow(T * 2)
	var verdacht := false
	if basis.has_point(pos) and hoogte < 0.5:
		if te_voet:
			for p in geparkeerd:
				if p.kleur == Stad.JET_KLEUR and p.pos.distance_to(pos) < 170:
					verdacht = true
		elif soort == "vliegtuig" and auto_kleur == Stad.JET_KLEUR:
			verdacht = true
	if verdacht:
		if _alarm == 0:
			melding.emit("Alarm! De bewakers hebben je gezien!")
		_alarm = 200
	elif _alarm > 0:
		_alarm -= 1
	var basis_binnen := Rect2(Stad.BASIS.position * T, Stad.BASIS.size * T)
	for g in bewakers:
		var naar: Vector2 = pos - g.pos
		var d := naar.length()
		var doel: Vector2 = g.thuis
		if _alarm > 0 and d < 560:
			g.hoek = naar.angle()
			if d > 180:
				doel = g.pos + naar.normalized() * 30
			else:
				doel = g.pos
			g.t -= 1
			if g.t <= 0 and hoogte < 0.6:
				g.t = 80 + randi() % 40
				# Mik een beetje voor je uit als je rijdt
				var mik: Vector2 = pos + snelheid * (d / 9.0)
				var richting: Vector2 = (mik - g.pos).normalized()
				ballonnen.append({"pos": g.pos + richting * 14, "vel": richting * 9.0, "t": 75, "vijand": true})
		var stap: Vector2 = doel - g.pos
		if stap.length() > 2 and basis_binnen.grow(-T * 1.2).has_point(g.pos + stap.limit_length(1.8)):
			g.pos += stap.limit_length(1.8)
			g.loop += 1.8
			if _alarm == 0:
				g.hoek = stap.angle()
	# Raakt een ballon van een bewaker jou?
	for i in range(ballonnen.size() - 1, -1, -1):
		var b := ballonnen[i]
		if b.get("vijand", false) and hoogte < 0.5 and b.pos.distance_to(pos) < (16.0 if te_voet else 26.0):
			ballonnen.remove_at(i)
			leven = maxf(0, leven - 2)
			zweef(pos, "Plens!")
			if not te_voet:
				vlieg_snelheid *= 0.5
			if not _ooit_geraakt:
				_ooit_geraakt = true
				melding.emit("Plens! De bewakers gooien met waterballonnen!")


# ------------------------------------------------------------------ vliegen

## Hoe laag mag je hier vliegen? Boven een gebouw nooit lager dan het dak (anders zit je erin vast).
func dak_hoogte(p: Vector2) -> float:
	var h := 0.0
	for o in BOTS_PUNTEN:
		h = maxf(h, stad.gebouw_hoogte(p + o))
	return h / 160.0 + 0.06 if h > 0 else 0.0


func grond_ok(p: Vector2) -> bool:
	var t := stad.tegel_op(p)
	return t == Stad.WEG or t == Stad.STOEP or t == Stad.PARK or t == Stad.VLIEGVELD


func _vlieg_beweeg() -> void:
	if _vlieg_bots > 0:
		_vlieg_bots -= 1
	var nieuw := pos + snelheid
	# Zit je toch in een gebouw (bijvoorbeeld na het laden)? Dan mag je er gewoon uit vliegen.
	var vast_erin := (hoogte < 0.1 and not _vrij(pos)) or (hoogte >= 0.1 and stad.gebouw_hoogte(pos) > hoogte * 160)
	if vast_erin:
		if stad.tegel_op(nieuw) != Stad.MUUR:
			pos = nieuw
		if hoogte > 0:
			hoogte = minf(MAX_HOOGTE, hoogte + 0.02)
			vlieg_doel = maxf(vlieg_doel, hoogte)
		return
	if hoogte < 0.1:
		if _vrij(nieuw) and stad.tegel_op(nieuw) != Stad.MUUR:
			pos = nieuw
		else:
			if absf(vlieg_snelheid) > 3:
				_vlieg_crash(absf(vlieg_snelheid) * 3)
			vlieg_snelheid *= -0.3
	elif stad.gebouw_hoogte(nieuw) > hoogte * 160:
		# Tegen een gebouw gevlogen!
		_vlieg_crash(clampf(absf(vlieg_snelheid) * 5, 10, 45))
		if soort == "heli":
			vlieg_snelheid *= -0.4
		else:
			hoek += PI  # het vliegtuig kaatst terug
			vlieg_snelheid = maxf(2.6, absf(vlieg_snelheid) * 0.5)
	elif stad.tegel_op(nieuw) != Stad.MUUR:
		pos = nieuw
	else:
		hoek += 0.08


## Schade aan je vliegtuig of helikopter. Kapot in de lucht? Dan stort hij neer en hang jij aan je noodparachute.
func _vlieg_crash(n: float) -> void:
	if _vlieg_bots > 0:
		return
	_vlieg_bots = 30
	_bots_pauze = 40  # voor het geluid en de vonken
	auto_hp = maxf(0, auto_hp - n * (1 - 0.25 * upgrades.pantser))
	zweef(pos, "KRAK!")
	if auto_hp > 0:
		melding.emit("Au! Je vliegtuig is beschadigd (%d%%)" % roundi(auto_hp))
		return
	var naam := "helikopter" if soort == "heli" else "vliegtuig"
	if hoogte > 0.15:
		val_vliegtuig = {"x": pos.x, "y": pos.y, "a": hoek, "sp": maxf(1.5, absf(vlieg_snelheid)),
			"hoogte": hoogte, "kleur": auto_kleur, "eigen": eigen_vliegtuig, "soort": soort}
		parachute = clampf(hoogte, 0.3, MAX_HOOGTE)
		melding.emit("Je %s is kapot! Gelukkig heb je een noodparachute" % naam)
	else:
		wrakken.append({"pos": pos, "hoek": hoek, "type": "sedan"})
		melding.emit("Je %s is kapot!" % naam)
	te_voet = true
	soort = "auto"
	hoogte = 0
	vlieg_snelheid = 0
	snelheid = Vector2.ZERO
	auto_hp = 100


func _vliegtuig_tik() -> void:
	var boosten := in_turbo and turbo > 0.02
	boost_actief = boosten
	var jet := auto_kleur == Stad.JET_KLEUR  # een straaljager is veel sneller
	var jumbo := auto_kleur == Stad.JUMBO_KLEUR  # het passagiersvliegtuig is groot en log
	var top: float = ((10.5 if boosten else 7.0) + 0.5 * upgrades.motor) * (1.6 if jet else (0.9 if jumbo else 1.0))
	var sp := vlieg_snelheid
	if in_gas:
		sp += 0.17 if jet else (0.06 if jumbo else 0.1)
	elif in_rem:
		sp -= 0.14
	else:
		sp *= 0.996
	turbo = maxf(0, turbo - 0.007) if boosten else minf(1, turbo + 0.003 * (1 + 0.4 * upgrades.turbo))
	sp = maxf(2.6, sp) if hoogte > 0 else maxf(-1, sp)
	sp = minf(top, sp)
	vlieg_snelheid = sp
	hoek += in_stuur * (0.045 if hoogte > 0.5 else 0.035 * minf(1, absf(sp) / 2)) * (0.6 if jumbo else 1.0)
	snelheid = Vector2(cos(hoek), sin(hoek)) * sp
	var was := hoogte
	if was == 0:
		if sp > 4.6:  # hard genoeg: opstijgen
			hoogte = 0.015
			vlieg_doel = maxf(vlieg_doel, 1.0)
	else:
		# Zelf de hoogte kiezen met Z (hoger) en X (lager)
		vlieg_doel = clampf(vlieg_doel + in_hoogte * 0.012, 0.0, MAX_HOOGTE)
		if sp < 3.4:
			vlieg_doel = maxf(0, vlieg_doel - 0.015)  # te langzaam: je zakt
		elif sp > 4.6 and vlieg_doel < 0.3:
			vlieg_doel = 0.3
		var laagste := maxf(0.0 if grond_ok(pos) else 0.08, dak_hoogte(pos))  # alleen landen op de grond, niet in zee of in een gebouw
		var doel := maxf(vlieg_doel, laagste)
		hoogte = move_toward(was, doel, 0.015)
	if was == 0 and hoogte > 0:
		melding.emit("Opgestegen! Z = hoger, X = lager")
	if was > 0 and hoogte == 0:
		melding.emit("Geland!")
	_vlieg_beweeg()


func _heli_tik() -> void:
	boost_actief = false
	var top: float = 4.4 + 0.3 * upgrades.motor
	var was := hoogte
	var sp := vlieg_snelheid
	hoek += in_stuur * 0.05
	if was > 0.15:
		if in_gas:
			sp += 0.08
		elif in_rem:
			sp -= 0.08
		else:
			sp *= 0.95
	else:
		sp *= 0.8
		if (in_gas or in_rem) and not sloten.get("heli_hint", false):
			sloten["heli_hint"] = true
			melding.emit("Houd SPATIE ingedrukt om op te stijgen")
	sp = clampf(sp, -2.2, top)
	vlieg_snelheid = sp
	var h := was
	if in_hoogte > 0:
		h = minf(MAX_HOOGTE, h + 0.02)
	elif in_turbo:
		h = maxf(h, minf(1, h + 0.02))
	elif in_hoogte < 0:
		h = maxf(0.0 if grond_ok(pos) else 0.05, h - 0.02)
	elif not in_gas and not in_rem and absf(sp) < 0.5:
		h = maxf(0, h - 0.012) if grond_ok(pos) else maxf(minf(h, 0.4), h - 0.012)
	if h > 0:
		h = maxf(h, minf(dak_hoogte(pos), was + 0.02))  # niet in een gebouw zakken
	hoogte = h
	if was == 0 and h > 0:
		melding.emit("Opgestegen!")
		sloten["heli_hint"] = true
	if was > 0 and h == 0:
		melding.emit("Geland!")
	snelheid = Vector2(cos(hoek), sin(hoek)) * sp
	_vlieg_beweeg()


func _politie_vliegtuig_tik() -> void:
	var lucht := not te_voet and is_lucht(soort) and hoogte > 0.3
	var nodig := (gezocht >= 3 and lucht) or gezocht >= 4
	if nodig and politie_vliegtuig == null:
		var a := randf() * TAU
		politie_vliegtuig = {"x": pos.x + cos(a) * 700, "y": pos.y + sin(a) * 700, "a": a + PI, "sp": 5.0}
		melding.emit("Politievliegtuig!")
	if politie_vliegtuig == null:
		return
	var pv: Dictionary = politie_vliegtuig
	if not nodig:
		pv.x += cos(pv.a) * 7
		pv.y += sin(pv.a) * 7
		if Vector2(pv.x, pv.y).distance_to(pos) > 1200:
			politie_vliegtuig = null
		return
	pv.a += clampf(wrapf(atan2(pos.y - pv.y, pos.x - pv.x) - pv.a, -PI, PI), -0.05, 0.05)
	var d := Vector2(pv.x, pv.y).distance_to(pos)
	pv.sp = maxf(3, snelheid.length()) if d < 120 else 6.4 + gezocht * 0.3
	pv.x += cos(pv.a) * pv.sp
	pv.y += sin(pv.a) * pv.sp
	if lucht and d < 55:
		_politie_vlieg_t += 1
		if _politie_vlieg_t == 1:
			melding.emit("Het politievliegtuig zit achter je!")
	else:
		_politie_vlieg_t = maxi(0, _politie_vlieg_t - 1)
	if _politie_vlieg_t > 180:
		_politie_vlieg_t = 0
		politie_vliegtuig = null
		_einde("bust")


## Vliegtuig of helikopter kopen: loop naar de hangar of de heliwinkel.
func koop_vliegtuig() -> void:
	if geld < 400:
		melding.emit("Een vliegtuig kost €400. Je hebt €%d." % geld)
		return
	for p in geparkeerd:
		if p.get("eigen", false) and p.soort == "vliegtuig":
			melding.emit("Je hebt al een vliegtuig op de luchthaven!")
			return
	geld -= 400
	heb_vliegtuig = true
	geparkeerd.append({"pos": VLIEGTUIG_PLEK + Vector2(0, 40), "hoek": 0.0, "type": "sedan", "kleur": auto_kleur, "soort": "vliegtuig", "hp": 100, "eigen": true})
	melding.emit("Vliegtuig gekocht! Het staat bij de hangar op de luchthaven.")


func koop_heli() -> void:
	if geld < 300:
		melding.emit("Een helikopter kost €300. Je hebt €%d." % geld)
		return
	for p in geparkeerd:
		if p.get("eigen", false) and p.soort == "heli":
			melding.emit("Je hebt al een helikopter op het heliplatform!")
			return
	geld -= 300
	heb_heli = true
	geparkeerd.append({"pos": HELIPLATFORMS[2], "hoek": -PI / 2, "type": "sedan", "kleur": auto_kleur, "soort": "heli", "hp": 100, "eigen": true})
	melding.emit("Helikopter gekocht! Hij staat op het heliplatform.")
	opslaan()


## Uit het vliegtuig springen met je parachute.
func spring() -> void:
	voorraad.para -= 1
	val_vliegtuig = {"x": pos.x, "y": pos.y, "a": hoek, "sp": maxf(1.5 if soort == "heli" else 3.0, absf(vlieg_snelheid if vlieg_snelheid != 0 else 3.0)),
		"hoogte": hoogte, "kleur": auto_kleur, "eigen": eigen_vliegtuig, "soort": soort}
	te_voet = true
	parachute = clampf(hoogte, 0.4, MAX_HOOGTE)  # hoe hoger je springt, hoe langer je zweeft
	soort = "auto"
	hoogte = 0
	snelheid = Vector2.ZERO
	melding.emit("Spring! Stuur met de pijltjes")


## Aan de parachute of op een dak.
func _lucht_lopen() -> void:
	var m := Vector2(in_stuur, (1.0 if in_rem else 0.0) - (1.0 if in_gas else 0.0))
	if m.length() > 0:
		m = m.normalized()
		hoek = m.angle()
		loop_fase += 1.5
	if parachute >= 0:
		var sp := 1.7
		var nieuw := pos + m * sp + Vector2(0.25, 0)
		if stad.tegel_op(nieuw) != Stad.MUUR:
			pos = nieuw
		snelheid = m * sp
		parachute -= 1.0 / (6 * 60)
		if parachute <= 0:
			parachute = -1
			var t := stad.tegel_op(pos)
			if t == Stad.GEBOUW:
				op_dak = true
				if missie != null and missie.has("roof"):
					missie.roof = true
				melding.emit("Geland op een dak! Druk op E om via de brandtrap naar beneden te gaan")
			elif t == Stad.WATER:
				melding.emit("Plons! Geland in zee")
			else:
				melding.emit("Netjes geland!")
	elif op_dak:
		snelheid = m * 1.9
		var nx := pos.x + snelheid.x
		var ny := pos.y + snelheid.y
		if stad.tegel_op(Vector2(nx, pos.y)) == Stad.GEBOUW and stad.tegel_op(Vector2(nx + (8 if m.x > 0 else -8), pos.y)) == Stad.GEBOUW:
			pos.x = nx
		if stad.tegel_op(Vector2(pos.x, ny)) == Stad.GEBOUW and stad.tegel_op(Vector2(pos.x, ny + (8 if m.y > 0 else -8))) == Stad.GEBOUW:
			pos.y = ny


func _val_vliegtuig_tik() -> void:
	var f = val_vliegtuig
	if f == null:
		return
	f.x += cos(f.a) * f.sp
	f.y += sin(f.a) * f.sp
	f.hoogte -= 1.0 / 150
	f.a += 0.01
	if f.hoogte <= 0:
		var p := Vector2(f.x, f.y)
		var t := stad.tegel_op(p)
		var nat := t == Stad.WATER or t == Stad.MUUR
		zweef(p, "PLONS!" if nat else "BOEM!")
		for k in 8:
			rimpels.append({"pos": p + Vector2(randf() - 0.5, randf() - 0.5) * 40, "t": 40})
		if not nat:
			wrakken.append({"pos": p, "hoek": f.a, "type": "sedan"})
		if f.eigen and f.soort == "heli":
			geparkeerd.append({"pos": HELIPLATFORMS[2], "hoek": -PI / 2, "type": "sedan", "kleur": f.kleur, "soort": "heli", "hp": 100, "eigen": true})
			melding.emit("Je helikopter is vervangen en staat weer op het heliplatform")
		elif f.eigen:
			geparkeerd.append({"pos": VLIEGTUIG_PLEK + Vector2(0, 40), "hoek": 0.0, "type": "sedan", "kleur": f.kleur, "soort": "vliegtuig", "hp": 100, "eigen": true})
			melding.emit("Je vliegtuig is vervangen en staat weer op de luchthaven")
		val_vliegtuig = null


# ------------------------------------------------------------------ RC-vliegtuigjes

func koop_rc(i: int) -> void:
	if geld < RCM[i].p:
		return
	geld -= RCM[i].p
	rc_bezit[i] = true
	rc_keuze = i
	sms("ruud", "Bedankt voor het kopen van de %s! Druk op G om te vliegen. Veel plezier!" % RCM[i].n)
	opslaan()


func rc_start(ringen := false) -> void:
	if rc_keuze < 0:
		melding.emit("Je hebt nog geen RC-vliegtuig. Koop er een bij de RC-vliegshop!")
		return
	if not te_voet or kamer != "" or trein_rit != null or parachute >= 0 or op_dak:
		melding.emit("Stap eerst uit om je RC-vliegtuig te vliegen")
		return
	var m: Dictionary = RCM[rc_keuze]
	rc = {"x": pos.x, "y": pos.y, "a": hoek, "sp": 1.0, "m": rc_keuze, "bat": m.bat * 60, "hoogte": 0.0, "ver": false, "ring": null}
	if ringen:
		var pts := []
		for i in 5:
			var a := stad.rnd() * TAU
			var d := (4 + stad.rnd() * 7) * T
			pts.append(Vector2(clampf(pos.x + cos(a) * d, T, NX * T - T), clampf(pos.y + sin(a) * d, T, NY * T - T)))
		rc.ring = {"pts": pts, "k": 0}
	melding.emit("RC-uitdaging! Vlieg door de ringen" if ringen else "RC-vliegtuig vliegt! Stuur met de pijltjes, G om te landen")


func rc_stop(waarom := "") -> void:
	if rc == null:
		return
	if rc.ring != null:
		waarom = "RC-uitdaging mislukt... " + waarom
	rc = null
	melding.emit(waarom if waarom != "" else "RC-vliegtuig geland")


func _rc_tik() -> void:
	var r: Dictionary = rc
	var m: Dictionary = RCM[r.m]
	snelheid = Vector2.ZERO
	r.a += in_stuur * 0.06
	var tsp: float = m.sp * (1.35 if in_gas else (0.6 if in_rem else 1.0))
	r.sp += (tsp - r.sp) * 0.05
	var rp := Vector2(r.x, r.y)
	var d := rp.distance_to(pos)
	if d > 10 * T:
		r.a += signf(wrapf(atan2(pos.y - r.y, pos.x - r.x) - r.a, -PI, PI)) * 0.09
		if not r.ver:
			r.ver = true
			melding.emit("Buiten bereik! Het vliegtuigje komt terug")
	elif d < 8 * T:
		r.ver = false
	var nieuw: Vector2 = rp + Vector2(cos(r.a), sin(r.a)) * r.sp
	if stad.tegel_op(nieuw) != Stad.MUUR:
		r.x = nieuw.x
		r.y = nieuw.y
	else:
		r.a += 0.12
	r.bat -= 1
	r.hoogte = minf(1, r.hoogte + 0.03)
	for i in munten.size():
		if munten[i].distance_to(Vector2(r.x, r.y)) < 26:
			geld += 10
			munten[i] = _willekeurige_weg_plek()
			geluid.emit("munt")
			zweef(Vector2(r.x, r.y), "+€10")
	if r.ring != null:
		var q: Vector2 = r.ring.pts[r.ring.k]
		if q.distance_to(Vector2(r.x, r.y)) < 40:
			r.ring.k += 1
			melding.emit("Ring %d/5" % r.ring.k)
			if r.ring.k >= 5:
				geld += 60
				rc_dag = dag()
				r.ring = null
				melding.emit("RC-uitdaging gehaald! +€60")
				sms("ruud", "Wauw, je hebt de RC-uitdaging gehaald! Echte topvlieger!")
	if r.bat <= 0:
		rc_stop("De batterij is leeg! RC-vliegtuig geland")


# ------------------------------------------------------------------ bootje

func _start_boot(van: Vector2, naar: Vector2, klaar: Callable) -> void:
	boot_rit = {"x": van.x, "y": van.y, "doel": naar, "a": atan2(naar.y - van.y, naar.x - van.x), "klaar": klaar}
	vervoerd = true


func _boot_tik() -> void:
	var b: Dictionary = boot_rit
	var v: Vector2 = b.doel - Vector2(b.x, b.y)
	if v.length() < 4 or in_turbo:
		boot_rit = null
		vervoerd = false
		b.klaar.call()
		return
	b.x += v.normalized().x * 3
	b.y += v.normalized().y * 3
	pos = Vector2(b.x, b.y)
	if randf() < 0.4:
		rimpels.append({"pos": pos - Vector2(cos(b.a), sin(b.a)) * 20, "t": 30})


# ------------------------------------------------------------------ gevangenis: het busje

func start_gevangenis(eiland: bool) -> void:
	if not te_voet and not is_lucht(soort):
		_parkeer({"pos": pos, "hoek": hoek, "type": auto_type, "kleur": auto_kleur, "hp": auto_hp, "soort": "auto"})
	elif mijn_auto != null:
		_parkeer(mijn_auto)
	mijn_auto = null
	var start := Vector2i(33, 37)
	var bd := 1e9
	var sx := floori(pos.x / T)
	var sy := floori(pos.y / T)
	for y in range(sy - 4, sy + 5):
		for x in range(sx - 4, sx + 5):
			if stad.is_weg(x, y) and Vector2(x - sx, y - sy).length() < bd:
				bd = Vector2(x - sx, y - sy).length()
				start = Vector2i(x, y)
	var doel := Vector2i(0, 44) if eiland else GEVANGENIS_WEG
	var pad := weg_pad(start, doel)
	gezocht = 0
	politie.clear()
	politie_vliegtuig = null
	bust = 0
	parachute = -1
	op_dak = false
	kamer = ""
	_raak_teller = 0
	gevangenis = {"fase": "rit", "soort": "isle" if eiland else "jail", "x": start.x * T + T / 2.0, "y": start.y * T + T / 2.0,
		"a": 0.0, "pad": pad, "i": 0, "t": 0, "open": false}
	vervoerd = true
	te_voet = true
	soort = "auto"
	hoogte = 0
	melding.emit("Met zes sterren ga je naar het gevangeniseiland!" if eiland else "In het politiebusje naar de gevangenis...")


func _gevangenis_rit_tik() -> void:
	var J: Dictionary = gevangenis
	if J.fase == "rit":
		if J.i >= J.pad.size() or in_turbo:
			if J.soort == "isle":
				J.fase = "boot"
				J.x = -T * 0.3
				J.y = 44.5 * T
				J.a = PI
				return
			_naar_cel()
			return
		var p: Vector2 = J.pad[J.i]
		var v := p - Vector2(J.x, J.y)
		if v.length() < 9:
			J.i += 1
		else:
			J.x += v.normalized().x * 8
			J.y += v.normalized().y * 8
		J.a += wrapf(atan2(v.y, v.x) - J.a, -PI, PI) * 0.25
		pos = Vector2(J.x, J.y)
		spel_min += 1.0 / 60
		return
	if J.fase == "boot" or J.fase == "boot_terug":
		var tx := (Stad.ISL_X1 + 1) * T + 10.0 if J.fase == "boot" else -T * 0.3
		var dx: float = tx - J.x
		if absf(dx) < 4 or in_turbo:
			if J.fase == "boot":
				_naar_cel()
			else:
				gevangenis = null
				vervoerd = false
				te_voet = true
				pos = Vector2(T * 1.5, 44.5 * T)
				snelheid = Vector2.ZERO
				melding.emit("Terug in de stad. Wees voortaan braaf!")
				opslaan()
			return
		J.x += signf(dx) * 3
		J.a = PI if dx < 0 else 0.0
		pos = Vector2(J.x, J.y)
		if randf() < 0.4:
			rimpels.append({"pos": Vector2(J.x - cos(J.a) * 20, J.y), "t": 30})


# ------------------------------------------------------------------ wegen, kaart en automatisch rijden

func _maak_wegster() -> void:
	_wegster.region = Rect2i(0, 0, NX, NY)
	_wegster.cell_size = Vector2.ONE
	_wegster.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_wegster.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_wegster.update()
	for y in NY:
		for x in NX:
			if not stad.is_weg(x, y):
				_wegster.set_point_solid(Vector2i(x, y))


## Route over de weg van tegel a naar tegel b (middens van de tegels, zonder de starttegel).
func weg_pad(a: Vector2i, b: Vector2i) -> Array[Vector2]:
	var uit: Array[Vector2] = []
	if not stad.is_weg(a.x, a.y) or not stad.is_weg(b.x, b.y):
		return uit
	var ids := _wegster.get_id_path(a, b)
	for k in range(1, ids.size()):
		uit.append(Vector2(ids[k].x * T + T / 2.0, ids[k].y * T + T / 2.0))
	return uit


func dichtste_weg(p: Vector2):
	var tx := floori(p.x / T)
	var ty := floori(p.y / T)
	var beste = null
	var bd := 1e9
	for r in 8:
		for y in range(ty - r, ty + r + 1):
			for x in range(tx - r, tx + r + 1):
				if stad.is_weg(x, y) and Vector2(x - tx, y - ty).length() < bd:
					bd = Vector2(x - tx, y - ty).length()
					beste = Vector2i(x, y)
		if beste != null:
			break
	return beste


func kies_bestemming(p: Vector2) -> bool:
	var b = dichtste_weg(p)
	if b == null:
		melding.emit("Daar kan je niet heen")
		return false
	bestemming = Vector2(b.x * T + T / 2.0, b.y * T + T / 2.0)
	_route_t = 45
	_bereken_route()
	if route.is_empty():
		bestemming = null
		melding.emit("Geen weg naar die plek")
		return false
	return true


func wis_bestemming() -> void:
	bestemming = null
	route.clear()
	route_baan.clear()
	stop_auto_rijden()


func _bereken_route() -> void:
	route.clear()
	route_baan.clear()
	if bestemming == null:
		return
	var a = dichtste_weg(pos)
	var b = dichtste_weg(bestemming)
	if a == null or b == null:
		return
	route = weg_pad(a, b)
	if route.is_empty() and a != b:
		return
	route.push_front(Vector2(a.x * T + T / 2.0, a.y * T + T / 2.0))
	# Rechts rijden: schuif de route naar de juiste rijstrook
	for i in route.size():
		var A := route[i]
		var B := route[i + 1] if i + 1 < route.size() else A
		var Z := route[i - 1] if i > 0 else A
		var dx := signf(B.x - A.x)
		var dy := signf(B.y - A.y)
		if dx == 0 and dy == 0:
			dx = signf(A.x - Z.x)
			dy = signf(A.y - Z.y)
		var tx := floori(A.x / T)
		var ty := floori(A.y / T)
		if dx != 0 and ty % 8 < 2:
			route_baan.append(Vector2(A.x, (ty - ty % 8 + 1) * T + dx * T / 2.0))
		elif dy != 0 and tx % 8 < 2:
			route_baan.append(Vector2((tx - tx % 8 + 1) * T - dy * T / 2.0, A.y))
	if route_baan.is_empty():
		route_baan = route.duplicate()


func start_auto_rijden() -> void:
	if bestemming == null:
		return
	auto_rijden = true
	_ap_vast = 0
	_ap_achteruit = 0
	melding.emit("Auto-rijden aan! Druk op een pijltje om zelf te sturen.")


func stop_auto_rijden(tekst := "") -> void:
	if not auto_rijden:
		return
	auto_rijden = false
	if tekst != "":
		melding.emit(tekst)


func _route_tik() -> void:
	if bestemming == null:
		return
	if bestemming.distance_to(pos) < 70:
		wis_bestemming()
		melding.emit("Je bent er! 🏁")
		return
	_route_t -= 1
	if _route_t <= 0:
		_route_t = 45
		_bereken_route()
	if auto_rijden and (te_voet or is_lucht(soort) or kamer != ""):
		stop_auto_rijden("Auto-rijden uit")


## De automatische piloot "drukt" zelf op de knoppen.
func _automatische_piloot() -> void:
	in_gas = false
	in_rem = false
	in_stuur = 0
	in_turbo = false
	if route_baan.is_empty():
		return
	var bi := 0
	var bd := 1e9
	for i in mini(route_baan.size(), 12):
		var d := route_baan[i].distance_to(pos)
		if d < bd:
			bd = d
			bi = i
	var tg := route_baan[mini(bi + 2, route_baan.size() - 1)]
	var f := Vector2(cos(hoek), sin(hoek))
	var vooruit := snelheid.dot(f)
	var da := wrapf(atan2(tg.y - pos.y, tg.x - pos.x) - hoek, -PI, PI)
	var wil := 2.0 if absf(da) > 0.7 else (3.3 if absf(da) > 0.3 else 5.0)
	if bestemming.distance_to(pos) < 180:
		wil = minf(wil, 2.5)
	for c in autos:
		var dv := Vector2(c.x, c.y) - pos
		var fw := dv.dot(f)
		var zij := absf(-dv.x * f.y + dv.y * f.x)
		if fw > 0 and fw < 75 and zij < 22:
			wil = 0
			break
	if _ap_achteruit > 0:
		_ap_achteruit -= 1
		in_rem = true
		in_stuur = 1.0 if da < 0 else -1.0
		return
	if wil > 0 and vooruit < 0.4:
		_ap_vast += 1
		if _ap_vast > 90:
			_ap_vast = 0
			_ap_achteruit = 40
	else:
		_ap_vast = 0
	in_stuur = (-1.0 if da < -0.06 else 0.0) + (1.0 if da > 0.06 else 0.0)
	in_gas = vooruit < wil - 0.2
	in_rem = vooruit > wil + 0.6 or (wil == 0 and vooruit > 0.3)


# ------------------------------------------------------------------ bestellen en de brievenbus

func bestel(k: String) -> void:
	var b: Dictionary = {}
	for x in BEST:
		if x.k == k:
			b = x
	if b.is_empty():
		return
	var kosten: int = b.p + (0 if not bestellingen.is_empty() else BEZORGKOSTEN)
	if geld < kosten:
		sms("bezorg", "Sorry, je hebt niet genoeg geld. Dit kost €%d." % kosten, true)
		return
	geld -= kosten
	bestellingen.append(k)
	sms("bezorg", "Bedankt voor je bestelling: %s! %s" % [b.n, "Hij gaat mee met het volgende busje." if bezorgbus != null else "Ons busje komt zo naar je brievenbus."], true)
	if bezorgbus == null and _bestel_t <= 0:
		_bestel_t = 600
	opslaan()


func _stuur_bus() -> void:
	var doel := Vector2i(floori(BUS_PLEK.x / T), floori(BUS_PLEK.y / T))
	for n in 200:
		var x := int(stad.rnd() * NX)
		var y := int(stad.rnd() * NY)
		var d := Vector2(x - doel.x, y - doel.y).length()
		if not stad.is_weg(x, y) or d < 22 or d > 40:
			continue
		var pad := weg_pad(Vector2i(x, y), doel)
		if pad.is_empty():
			continue
		bezorgbus = {"x": x * T + T / 2.0, "y": y * T + T / 2.0, "a": 0.0, "pad": pad, "k": 0,
			"lading": bestellingen.duplicate(), "wacht": 0, "weg": false}
		bestellingen.clear()
		sms("bezorg", "Het busje is onderweg naar je brievenbus! 🚐")
		return


func _bus_tik() -> void:
	if _bestel_t > 0:
		_bestel_t -= 1
		if _bestel_t == 0 and bezorgbus == null and not bestellingen.is_empty():
			_stuur_bus()
	var v = bezorgbus
	if v == null:
		return
	if v.wacht > 0:
		v.wacht -= 1
		if v.wacht == 0:
			brievenbus.append_array(v.lading)
			v.lading = []
			sms("bezorg", "Je pakketje ligt in je brievenbus bij je huis! 📬")
			opslaan()
			v.weg = true
			v.k = 0
			var terug: Array[Vector2] = v.pad.duplicate()
			terug.reverse()
			v.pad = terug
		return
	if v.k >= v.pad.size():
		if v.weg:
			bezorgbus = null
			if not bestellingen.is_empty():
				_bestel_t = 300
		else:
			v.wacht = 150
		return
	var tp: Vector2 = v.pad[v.k]
	var ta := atan2(tp.y - v.y, tp.x - v.x)
	v.a += wrapf(ta - v.a, -PI, PI) * 0.25
	var d := tp.distance_to(Vector2(v.x, v.y))
	if d <= 3.4:
		v.x = tp.x
		v.y = tp.y
		v.k += 1
	else:
		v.x += cos(ta) * 3.4
		v.y += sin(ta) * 3.4


func haal_post() -> void:
	var kreeg := []
	for k in brievenbus:
		match k:
			"pizza":
				tas += 3
				kreeg.append("3 maaltijden in je tas")
			"verras":
				if randf() < 0.4:
					var m := 20 + randi() % 61
					geld += m
					kreeg.append("€%d uit de verrassingsdoos!" % m)
				else:
					var g: Dictionary = GAD[randi() % 3]
					voorraad[g.k] += g.q
					kreeg.append("%s ×%d (verrassing!)" % [g.n, g.q])
			"koffie":
				energie = minf(100, energie + 35)
				kreeg.append("koffie: je bent wakkerder")
			_:
				for g in GAD:
					if g.k == k:
						var q: int = maxi(1, g.q)
						voorraad[k] += q
						kreeg.append(g.n + (" ×%d" % q if q > 1 else ""))
	brievenbus.clear()
	if not kreeg.is_empty():
		zeg("📬 Uit je brievenbus: " + ", ".join(kreeg))
		melding.emit("📬 Pakketje opgehaald!")
		opslaan()


# ------------------------------------------------------------------ taxi en beroven

func _taxi_tik() -> void:
	var taxi_missie: bool = missie != null and missie.has("taxi")
	_roep_t -= 1
	if _roep_t <= 0:
		_roep_t = 120 if taxi_missie else 500
		var roepers := voetgangers.filter(func(p): return p.taxi).size()
		if roepers < (6 if taxi_missie else 4):
			var kandidaten := []
			for p in voetgangers:
				var d := Vector2(p.x, p.y).distance_to(pos)
				if p.down == 0 and not p.boef and not p.taxi and not p.in_auto and stad.tegel_op(Vector2(p.x, p.y)) == Stad.STOEP \
						and d < (900 if taxi_missie else 1100) and d > (150 if taxi_missie else 250):
					kandidaten.append(p)
			if not kandidaten.is_empty():
				var p: Ped = kandidaten[int(stad.rnd() * kandidaten.size())]
				p.taxi = true
				p.run = 0
				p.wait = 0
	var spd := snelheid.length()
	if rit == null:
		if not te_voet and not is_lucht(soort) and not race_bezig() and (missie == null or taxi_missie) and spd < 2:
			for p in voetgangers:
				if p.taxi and p.down == 0 and Vector2(p.x, p.y).distance_to(pos) < 70:
					var doel := _weg_plek_ver_weg()
					var afstand := doel.distance_to(pos)
					var lim := roundi(afstand / T * 1.1 + 15) * 60
					p.in_auto = true
					p.taxi = false
					rit = {"p": p, "doel": doel, "t": lim, "lim": lim, "afstand": afstand, "plek": TAXI_PLEKKEN[int(stad.rnd() * TAXI_PLEKKEN.size())]}
					melding.emit("Instappen! Breng me naar " + rit.plek)
					break
		return
	rit.t -= 1
	if te_voet or is_lucht(soort):
		melding.emit("Je passagier stapt uit. Rit mislukt!")
		_zet_passagier_af("Dan loop ik wel!")
		return
	if rit.t <= 0:
		melding.emit("Te laat! Je passagier stapt boos uit")
		_zet_passagier_af("Hmpf! Veel te laat!")
		return
	if rit.doel.distance_to(pos) < 46 and spd < 2.5:
		var basis := 30 + roundi(rit.afstand / T * 2)
		var snel: bool = rit.t > rit.lim * 0.4
		var betaal := roundi(basis * (1.5 if auto_type == "taxi" else 1.0))
		var fooi := roundi(betaal * 0.5) if snel else 0
		geld += betaal + fooi
		if missie != null and missie.has("taxi"):
			missie.taxi += 1
		melding.emit("Ritje klaar! +€%d%s" % [betaal, " en €%d fooi!" % fooi if fooi > 0 else ""])
		_zet_passagier_af("Bedankt, wat snel!" if snel else "Bedankt!")
		opslaan()


func _zet_passagier_af(tekst: String) -> void:
	var p: Ped = rit.p
	p.in_auto = false
	var plek := _dichtstbij_vrij(pos + Vector2(20, 20))
	p.x = plek.x
	p.y = plek.y
	p.dir = -1
	zweef(plek, tekst)
	rit = null


## Wordt in Spel ingevuld (is er een race bezig?).
func race_bezig() -> bool:
	return false


## R: iemand beroven.
## Winkels die je kunt overvallen (R binnen): [naam, minste buit, meeste buit]
const OVERVAL_WINKELS := {"shop": ["de Winkel", 150, 300], "fastfood": ["Turbo Burger", 60, 140], "rcshop": ["RC-vliegshop Ruud", 100, 220]}
var overvallen := {}   ## winkel -> dag waarop je hem hebt overvallen (één keer per dag)


## Een winkel overvallen: de kassa leeg, en meteen een ster achter je aan.
func overval_winkel() -> void:
	var w: Array = OVERVAL_WINKELS[kamer]
	if overvallen.get(kamer, -1) == dag():
		zeg("De kassa van %s is nog leeg van je vorige overval. Kom morgen terug!" % w[0])
		return
	overvallen[kamer] = dag()
	var buit_ := roundi(randi_range(w[1], w[2]) * (1 + 0.2 * fit.str))
	geld += buit_
	zeg(["\"Handen omhoog! De kassa leeg!\" Je pakt €%d. Het alarm gaat af!",
		"De verkoper geeft je €%d en drukt stiekem op de alarmknop...",
		"Je graait €%d uit de kassa. RIIING! Het alarm!"].pick_random() % buit_)
	melding.emit("Overval! +€%d" % buit_)
	if missie != null and missie.has("robs"):
		missie.robs += 1
	voeg_ster_toe()


func beroof() -> void:
	if trein_rit != null:
		return
	if OVERVAL_WINKELS.has(kamer):
		overval_winkel()
		return
	if not te_voet or kamer != "":
		melding.emit("Stap eerst uit om te beroven")
		return
	var p: Ped = null
	var bd := 28.0
	for q in voetgangers:
		var d := Vector2(q.x, q.y).distance_to(pos)
		if d < bd and q.down == 0 and q.beroofd_t <= 0 and not q.in_auto:
			bd = d
			p = q
	if p == null:
		melding.emit("Loop naar iemand toe en druk op R")
		return
	if missie != null and missie.has("robs"):
		missie.robs += 1
	var buit_ := roundi((10 + int(stad.rnd() * 31)) * (1 + 0.2 * fit.str))
	geld += buit_
	p.beroofd_t = 1800
	p.run = 120
	p.a = atan2(p.y - pos.y, p.x - pos.x)
	zweef(Vector2(p.x, p.y), "Dief!")
	zweef(pos + Vector2(0, -14), "+€%d" % buit_)
	voeg_ster_toe()
