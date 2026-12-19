extends Node
## Muziek, radio en toeter. Net als in het origineel maken we alle geluiden zelf
## met wiskunde (sinus-, blok- en zaagtandgolven) in plaats van geluidsbestanden.
##
## Godot kan een lijst getallen afspelen als geluid (AudioStreamWAV). We rekenen elk
## muziekstuk één keer uit in een achtergrond-thread (WorkerThreadPool), zodat het
## spel niet hapert, en laten het daarna eindeloos herhalen (loop).

signal dj(tekst: String)

const RATE := 22050
const CH := [[48, 52, 55], [45, 48, 52], [41, 45, 48], [43, 47, 50]]
const MEL := [72, 0, 76, 79, 77, 0, 76, 74, 76, 0, 72, 0, 74, 76, 74, 0,
	72, 0, 69, 72, 76, 0, 74, 72, 69, 0, 72, 74, 76, 0, 0, 0,
	77, 0, 76, 77, 81, 0, 79, 77, 76, 0, 72, 0, 74, 0, 76, 0,
	79, 0, 77, 76, 74, 0, 72, 74, 71, 0, 74, 0, 72, 0, 0, 0]
const RADIO := [
	{"n": "Turbo FM", "kind": "gewoon", "bpm": 120, "ch": [[48, 52, 55], [45, 48, 52], [41, 45, 48], [43, 47, 50]],
		"mel": [72, 0, 74, 76, 79, 0, 76, 0, 77, 76, 74, 0, 72, 0, 0, 0, 74, 0, 76, 77, 79, 0, 81, 79, 77, 0, 76, 74, 72, 0, 0, 0], "lead": "square", "drums": "pop",
		"dj": ["Je luistert naar Turbo FM: de snelste hits van de stad!", "Verkeersinformatie: overal in de stad rijdt verkeer. Goed opletten dus!", "Het weer: morgen wordt het weer... Weer!", "Groetjes aan iedereen die nu in de file staat!"]},
	{"n": "Kalm Klassiek", "kind": "gewoon", "bpm": 76, "ch": [[45, 48, 52], [41, 45, 48], [48, 52, 55], [43, 47, 50]],
		"mel": [69, 72, 76, 72, 69, 72, 76, 72, 65, 69, 72, 69, 65, 69, 72, 69, 72, 76, 79, 76, 72, 76, 79, 76, 67, 71, 74, 71, 67, 71, 74, 71], "lead": "sine", "drums": "none",
		"dj": ["Welkom bij Kalm Klassiek. Rij rustig en geniet van de muziek.", "Ontspan, adem in, adem uit... en let op het verkeer.", "Een rustig stukje voor op de snelweg."]},
	{"n": "Rock Radio Ratel", "kind": "gewoon", "bpm": 150, "ch": [[40, 47, 52], [43, 50, 55], [45, 52, 57], [38, 45, 50]],
		"mel": [64, 64, 67, 0, 69, 0, 67, 64, 62, 0, 64, 0, 67, 67, 69, 0, 71, 0, 69, 67, 64, 0, 62, 0, 64, 0, 0, 0, 64, 67, 69, 0], "lead": "saw", "drums": "rock",
		"dj": ["Rock Radio Ratel! Zet hem harder!", "Dit nummer is zo snel dat je auto er sneller van gaat. Niet echt hoor.", "Air guitar mag, maar hou wel één hand aan het stuur!"]},
	{"n": "Radio Kippenhok", "kind": "grappig", "bpm": 110, "ch": [[48, 52, 55], [43, 47, 50], [48, 52, 55], [43, 47, 50]],
		"mel": [84, 84, 0, 84, 86, 0, 84, 0, 81, 0, 79, 0, 0, 0, 0, 0, 84, 84, 0, 84, 86, 0, 88, 0, 86, 0, 84, 0, 0, 0, 0, 0], "lead": "square", "drums": "pop", "fx": "kip",
		"dj": ["Tok tok tok! Je luistert naar Radio Kippenhok.", "Nieuws: een kip is overgestoken. Niemand weet waarom.", "Reclame: Eieren van Kip Karin. Ze zijn eivol!", "De kippen hebben gestemd: dit is het beste nummer ooit. Tok!"]},
	{"n": "Toeter FM", "kind": "grappig", "bpm": 100, "ch": [[41, 45, 48], [43, 47, 50], [48, 52, 55], [48, 52, 55]],
		"mel": [65, 0, 65, 0, 67, 0, 69, 0, 72, 0, 0, 0, 69, 0, 0, 0, 65, 0, 65, 0, 67, 0, 64, 0, 60, 0, 0, 0, 0, 0, 0, 0], "lead": "square", "drums": "pop", "fx": "toet",
		"dj": ["Toeter FM: de enige zender die je met je claxon kunt meespelen!", "Reclame: Snelle Sem z'n Superbanden. Ze rollen vanzelf!", "Een luisteraar vraagt: mag ik toeteren als ik blij ben? Ja natuurlijk! Toet toet!"]},
	{"n": "Radio Opa Henk", "kind": "grappig", "bpm": 84, "ch": [[48, 52, 55], [53, 57, 60], [43, 47, 50], [48, 52, 55]],
		"mel": [72, 0, 72, 74, 76, 0, 72, 0, 74, 0, 74, 76, 77, 0, 74, 0, 76, 0, 76, 77, 79, 0, 76, 0, 74, 0, 72, 0, 72, 0, 0, 0], "lead": "triangle", "drums": "soft", "fx": "snurk",
		"dj": ["Goedemiddag, met Opa Henk. Vroeger reden de auto's nog op kolen. Nee hoor, grapje.", "Opa Henk viel net even in slaap. Hier is muziek!", "Weetje van Opa Henk: als je achteruit rijdt, ga je terug in de tijd. Bijna."]},
	{"n": "Uit", "kind": "uit"},
]
const INSTELLINGEN := "user://turbo-stad-instellingen.cfg"

var spel: Spel
var aan := true
var zender := 0
var actief := false              ## pas muziek maken als het spel loopt

var _speler: AudioStreamPlayer
var _toeter: AudioStreamPlayer
var _stukken := {}               ## naam -> AudioStreamWAV (klaar)
var _bezig := {}                 ## naam -> taak-id van de WorkerThreadPool
var _resultaat := {}             ## naam -> PackedFloat32Array (uit de thread)
var _mutex := Mutex.new()
var _nu := ""
var _in_radio := false
var _dj_t := 0.0
var _toeters := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_speler = AudioStreamPlayer.new()
	_speler.volume_db = -4
	add_child(_speler)
	_toeter = AudioStreamPlayer.new()
	add_child(_toeter)
	var cfg := ConfigFile.new()
	if cfg.load(INSTELLINGEN) == OK:
		aan = cfg.get_value("muziek", "aan", true)
		zender = clampi(cfg.get_value("muziek", "zender", 0), 0, RADIO.size() - 1)


## Bij afsluiten eerst de achtergrond-threads laten afmaken, anders rekenen ze
## verder met een script dat al is opgeruimd.
func _exit_tree() -> void:
	for taak in _bezig.values():
		WorkerThreadPool.wait_for_task_completion(taak)
	_bezig.clear()


func _bewaar() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("muziek", "aan", aan)
	cfg.set_value("muziek", "zender", zender)
	cfg.save(INSTELLINGEN)


func wissel_aan() -> void:
	aan = not aan
	_bewaar()
	if not aan:
		_speler.stop()
		_nu = ""


func volgende_zender() -> void:
	zender = (zender + 1) % RADIO.size()
	_bewaar()
	var st: Dictionary = RADIO[zender]
	dj.emit("Radio uit" if st.kind == "uit" else "📻 " + st.n + (" (grappig)" if st.kind == "grappig" else ""))
	if st.has("dj"):
		get_tree().create_timer(1.8).timeout.connect(func(): dj.emit(st.dj[0]))
	_dj_t = 25.0
	_nu = ""


func toeter(soort: String) -> void:
	var basis := 415.0
	match soort:
		"truck", "bus": basis = 220.0
		"sport": basis = 620.0
		"van": basis = 330.0
	if not _toeters.has(basis):
		var n := int(0.4 * RATE)
		var buf := PackedFloat32Array()
		buf.resize(n)
		for i in n:
			var t := float(i) / RATE
			var g := minf(t / 0.02, 1.0) * 0.12 if t < 0.3 else maxf(0, 0.12 * (1 - (t - 0.3) / 0.08))
			buf[i] = g * (_blok(basis * t) + _blok(basis * 1.26 * t))
		_toeters[basis] = _naar_wav(buf, false)
	_toeter.stream = _toeters[basis]
	_toeter.play()


func _process(delta: float) -> void:
	if not actief or not aan or spel == null:
		return
	var radio := not spel.te_voet and spel.kamer == "" and spel.gevangenis == null
	if radio != _in_radio:
		_in_radio = radio
		if radio:
			var st: Dictionary = RADIO[zender]
			dj.emit("Radio uit (T = andere zender)" if st.kind == "uit" else "📻 " + st.n + "  ·  T = andere zender")
	var gewenst: String
	if radio:
		_dj_t -= delta
		if _dj_t <= 0:
			_dj_t = 25.0
			var st: Dictionary = RADIO[zender]
			if st.has("dj") and randf() < 0.7:
				dj.emit(st.dj.pick_random())
		gewenst = "radio%d" % zender
		if RADIO[zender].kind == "uit":
			gewenst = ""
	elif spel.gezocht > 0:
		gewenst = "achtervolging"
	elif spel.donker() > 0.5:
		gewenst = "nacht"
	else:
		gewenst = "dag"
	if gewenst == _nu:
		return
	if gewenst == "":
		_speler.stop()
		_nu = ""
		return
	var wav = _haal(gewenst)
	if wav != null:
		_nu = gewenst
		_speler.stream = wav
		_speler.play()


## Geeft het muziekstuk als het klaar is; begint anders met uitrekenen.
func _haal(naam: String):
	if _stukken.has(naam):
		return _stukken[naam]
	if _bezig.has(naam):
		if WorkerThreadPool.is_task_completed(_bezig[naam]):
			WorkerThreadPool.wait_for_task_completion(_bezig[naam])
			_bezig.erase(naam)
			_mutex.lock()
			var buf: PackedFloat32Array = _resultaat[naam]
			_resultaat.erase(naam)
			_mutex.unlock()
			_stukken[naam] = _naar_wav(buf, true)
			return _stukken[naam]
		return null
	_bezig[naam] = WorkerThreadPool.add_task(_reken.bind(naam))
	return null


# ------------------------------------------------------------------ de synthesizer

static func _noot(n: float) -> float:
	return 440.0 * pow(2.0, (n - 69) / 12.0)


static func _blok(f: float) -> float:
	return 1.0 if fmod(f, 1.0) < 0.5 else -1.0


static func _golf(soort: String, fase: float) -> float:
	var x := fmod(fase, 1.0)
	match soort:
		"sine": return sin(fase * TAU)
		"square": return 1.0 if x < 0.5 else -1.0
		"saw": return 2.0 * x - 1.0
		_: return 4.0 * absf(x - 0.5) - 1.0   # triangle


## Eén noot met een korte aanslag en daarna uitsterven (zoals in het origineel).
static func _stem(buf: PackedFloat32Array, f: float, t: float, lengte: float, soort: String, vol: float) -> void:
	var s0 := int(t * RATE)
	var n := int((lengte + 0.02) * RATE)
	var verval := log(0.0005 / vol) / lengte
	for i in n:
		var tt := float(i) / RATE
		var g := vol * (tt / 0.01) if tt < 0.01 else vol * exp(verval * (tt - 0.01))
		var k := (s0 + i) % buf.size()
		buf[k] += g * _golf(soort, f * tt)


static func _drum(buf: PackedFloat32Array, t: float, soort: String) -> void:
	var s0 := int(t * RATE)
	if soort == "kick":
		var fase := 0.0
		for i in int(0.16 * RATE):
			var tt := float(i) / RATE
			var f := 140.0 * pow(40.0 / 140.0, minf(tt / 0.12, 1.0))
			fase += f / RATE
			buf[(s0 + i) % buf.size()] += 0.5 * pow(0.002, tt / 0.15) * sin(fase * TAU)
		return
	var lengte := 0.04 if soort == "hat" else 0.12
	var n := int(lengte * RATE)
	var laag := 0.0
	var vorige := 0.0
	for i in n:
		var r := randf() * 2 - 1
		var x: float
		if soort == "hat":
			x = (r - vorige) * 0.5     # alleen de hoge tonen
			vorige = r
		else:
			laag += (r - laag) * 0.45  # grove bandfilter rond 1800 Hz
			x = laag - vorige
			vorige = laag * 0.6
		buf[(s0 + i) % buf.size()] += x * (0.08 if soort == "hat" else 0.22) * (1 - float(i) / n) * 2


static func _effect(buf: PackedFloat32Array, t: float, soort: String) -> void:
	var s0 := int(t * RATE)
	match soort:
		"kip":
			var fase := 0.0
			for i in int(0.15 * RATE):
				var tt := float(i) / RATE
				var f := 900.0 * pow(1500.0 / 900.0, tt / 0.05) if tt < 0.05 else 1500.0 * pow(700.0 / 1500.0, minf((tt - 0.05) / 0.07, 1.0))
				fase += f / RATE
				buf[(s0 + i) % buf.size()] += 0.06 * pow(0.016, tt / 0.14) * _golf("square", fase)
		"toet":
			for d in [0.0, 0.18]:
				var s1 := s0 + int(d * RATE)
				for i in int(0.16 * RATE):
					var tt := float(i) / RATE
					buf[(s1 + i) % buf.size()] += 0.05 * pow(0.02, tt / 0.15) * (_golf("saw", 392 * tt) + _golf("saw", 494 * tt))
		"snurk":
			var n := int(0.6 * RATE)
			var laag := 0.0
			for i in n:
				var r := (randf() * 2 - 1) * sin(PI * i / n) * (0.5 + 0.5 * sin(i / 90.0 * 2))
				laag += (r - laag) * 0.08
				buf[(s0 + i) % buf.size()] += laag * 0.25 * 3


## Reken een heel muziekstuk uit. Dit draait in een aparte thread.
func _reken(naam: String) -> void:
	var buf: PackedFloat32Array
	if naam.begins_with("radio"):
		var st: Dictionary = RADIO[int(naam.substr(5))]
		var sp: float = 60.0 / st.bpm / 4
		var stappen := 128 if st.get("fx", "") == "snurk" else 64
		buf.resize(int(stappen * sp * RATE))
		for s in stappen:
			var i := s % 16
			var bar := (s / 16) % 4
			var t := s * sp
			var ch: Array = st.ch[bar]
			var rock: bool = st.drums == "rock"
			if i % 4 == 0:
				_stem(buf, _noot(ch[0] - 12), t, sp * 3.5, "saw" if rock else "triangle", 0.12 if rock else 0.2)
			if i % 8 == 0:
				for n in ch:
					_stem(buf, _noot(n + 12), t, sp * 7, "sine", 0.03)
			if st.drums == "none" and i % 2 == 0:
				_stem(buf, _noot(ch[(i / 2) % 3] + 12), t, sp * 3, "sine", 0.04)
			var m: int = st.mel[s % st.mel.size()]
			if m > 0:
				_stem(buf, _noot(m), t, sp * (3.0 if st.lead == "sine" else 1.7), st.lead, 0.035 if st.lead == "saw" else (0.07 if st.lead == "sine" else 0.045))
			match st.drums:
				"pop":
					if i % 8 == 0: _drum(buf, t, "kick")
					if i % 8 == 4: _drum(buf, t, "snare")
					if i % 2 == 0: _drum(buf, t, "hat")
				"rock":
					if i % 4 == 0: _drum(buf, t, "kick")
					if i % 8 == 4: _drum(buf, t, "snare")
					_drum(buf, t, "hat")
				"soft":
					if i % 8 == 0: _drum(buf, t, "kick")
			var fx: String = st.get("fx", "")
			if fx == "kip" and (i == 6 or i == 14) and bar % 2 == 1:
				_effect(buf, t, "kip")
			if fx == "toet" and i == 12:
				_effect(buf, t, "toet")
			if fx == "snurk" and i == 0 and bar == 3 and s >= 64:
				_effect(buf, t, "snurk")
	else:
		var nacht := naam == "nacht"
		var jacht := naam == "achtervolging"
		var bpm := 150.0 if jacht else (92.0 if nacht else 118.0)
		var sp := 60.0 / bpm / 4
		buf.resize(int(64 * sp * RATE))
		for s in 64:
			var i := s % 16
			var bar := (s / 16) % 4
			var t := s * sp
			var ch: Array = CH[bar]
			if i % 4 == 0:
				_stem(buf, _noot(ch[0] - 12), t, sp * 3.5, "triangle", 0.22)
			if not nacht and i % 4 == 2:
				_stem(buf, _noot(ch[0]), t, sp * 1.5, "triangle", 0.12)
			if i % 8 == 0:
				for n in ch:
					_stem(buf, _noot(n + 12), t, sp * 7, "sine", 0.05 if nacht else 0.035)
			var m: int = MEL[s]
			if m > 0 and not (nacht and i % 2):
				_stem(buf, _noot(m - (12 if nacht else 0)), t, sp * (3.0 if nacht else 1.8), "sine" if nacht else "square", 0.07 if nacht else 0.045)
			if not nacht:
				if i % 8 == 0: _drum(buf, t, "kick")
				if i % 8 == 4: _drum(buf, t, "snare")
				if i % 2 == 0: _drum(buf, t, "hat")
			elif i % 16 == 0:
				_drum(buf, t, "kick")
			if jacht and i % 4 == 2:
				_drum(buf, t, "kick")
	_mutex.lock()
	_resultaat[naam] = buf
	_mutex.unlock()


## Van getallen tussen -1 en 1 naar een afspeelbaar geluid (16-bit).
static func _naar_wav(buf: PackedFloat32Array, herhaal: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i] * 0.5, -1.0, 1.0) * 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if herhaal:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = buf.size()
	return w
