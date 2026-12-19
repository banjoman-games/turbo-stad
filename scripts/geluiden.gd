extends Node
## Geluidseffecten: motor, piepende banden, botsingen, turbo, sirene en pling-geluidjes.
##
## Net als de muziek maken we alles zelf met wiskunde, zonder geluidsbestanden.
## Twee soorten geluid:
## - Doorlopend (motor, banden, sirene, rotor): een kort stukje dat eindeloos herhaalt.
##   Voor de motor veranderen we alleen pitch_scale (toonhoogte) en volume_db,
##   dat kost bijna niets en klinkt vloeiend.
## - Eenmalig (botsing, munt, explosie): afspelen via een paar losse spelers.
##
## Net als de weergaven leest dit script alleen uit `spel`. Alleen munt en pakket
## komen binnen via het signaal `geluid` (main roept dan speel() aan).

const RATE := 22050

var spel: Spel
var actief := false   ## pas geluid maken als het spel loopt

var _wav := {}                       ## naam -> AudioStreamWAV
var _motor: AudioStreamPlayer
var _banden: AudioStreamPlayer
var _sirene: AudioStreamPlayer
var _rotor: AudioStreamPlayer
var _regen: AudioStreamPlayer
var _losse: Array[AudioStreamPlayer] = []
var _los_i := 0
var _taak := -1                      ## WorkerThreadPool-taak die de geluiden uitrekent
var _klaar := {}                     ## naam -> [PackedFloat32Array, herhalen?] (uit de thread)

var _toon := 0.7          ## huidige motortoon (vloeiend)
var _band_vol := 0.0      ## hoe hard de banden nu piepen (0..1)
var _vorige_bots := 0
var _vorige_wrakken := 0
var _vorige_turbo := false


func _ready() -> void:
	_motor = _maak_speler()
	_banden = _maak_speler()
	_sirene = _maak_speler()
	_rotor = _maak_speler()
	_regen = _maak_speler()
	for i in 4:
		_losse.append(_maak_speler())
	# Uitrekenen in een achtergrond-thread, dan hapert het opstarten niet
	_taak = WorkerThreadPool.add_task(_reken_alles)


func _exit_tree() -> void:
	if _taak >= 0:  # de thread eerst laten afmaken (zie muziek.gd)
		WorkerThreadPool.wait_for_task_completion(_taak)
		_taak = -1
	for p in get_children():
		(p as AudioStreamPlayer).stop()


func _maak_speler() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	return p


## Speel een eenmalig geluid ("munt", "pakket", "bots", "krak", "boem", "woesj").
func speel(naam: String, vol := 1.0) -> void:
	if not _wav.has(naam):
		return
	var p := _losse[_los_i]
	_los_i = (_los_i + 1) % _losse.size()
	p.stream = _wav[naam]
	p.volume_db = linear_to_db(clampf(vol, 0.05, 1.0))
	p.pitch_scale = randf_range(0.93, 1.07)  # elke keer net iets anders, klinkt natuurlijker
	p.play()


func _process(delta: float) -> void:
	if _taak >= 0:
		if not WorkerThreadPool.is_task_completed(_taak):
			return
		WorkerThreadPool.wait_for_task_completion(_taak)
		_taak = -1
		for naam in _klaar:
			_wav[naam] = _naar_wav(_klaar[naam][0], _klaar[naam][1])
		_klaar.clear()
		_motor.stream = _wav.motor
		_banden.stream = _wav.banden
		_sirene.stream = _wav.sirene
		_rotor.stream = _wav.rotor
		_regen.stream = _wav.regen
	if not actief or spel == null or spel.kamer != "":
		for p in [_motor, _banden, _sirene, _rotor, _regen]:
			p.stop()
		return
	_werk_motor_bij(delta)
	_werk_banden_bij(delta)
	_werk_sirene_bij()
	_werk_gebeurtenissen_bij()
	_zet(_regen, spel.regen * 0.35)


## Doorlopend geluid aan/uit zetten, met volume (0..1) en toonhoogte.
func _zet(p: AudioStreamPlayer, vol: float, toon := 1.0) -> void:
	if vol < 0.01:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = maxf(toon, 0.05)
	if not p.playing:
		p.play()


func _werk_motor_bij(delta: float) -> void:
	var trein: bool = spel.trein_rit != null and spel.trein_rit.fase == "rit"
	var in_auto: bool = not spel.te_voet and spel.gevangenis == null and spel.boot_rit == null and not trein
	var doel_toon := 0.0
	var vol := 0.0
	var rotor := 0.0
	if spel.boot_rit != null:
		doel_toon = 0.8
		vol = 0.2
	elif in_auto and spel.soort == "heli":
		rotor = 0.35 if spel.hoogte > 0 or absf(spel.vlieg_snelheid) > 0.3 else 0.18
		doel_toon = 1.6 + spel.hoogte * 0.3
		vol = 0.08
	elif in_auto and Spel.is_lucht(spel.soort):
		# Vliegtuig: een propeller die hoger gaat zoemen als je harder vliegt
		doel_toon = 1.5 + absf(spel.vlieg_snelheid) * 0.12
		vol = 0.18
	elif in_auto:
		# Auto: de toon stijgt met je snelheid, en zakt even terug als je "schakelt"
		var v: float = spel.snelheid.length()
		var r := v / 7.0 * 4.0
		var versnelling := minf(floorf(r), 3.0)
		doel_toon = 0.7 + versnelling * 0.15 + minf(r - versnelling, 1.0) * 0.5
		if spel.boost_actief:
			doel_toon += 0.2
		match spel.auto_type:
			"truck", "bus": doel_toon *= 0.7
			"van": doel_toon *= 0.85
			"sport": doel_toon *= 1.15
		vol = 0.12 + (0.06 if spel.in_gas else 0.0) + minf(v / 9.0, 1.0) * 0.06
	_toon = lerpf(_toon, doel_toon, 1.0 - pow(0.001, delta))
	_zet(_motor, vol, _toon)
	_zet(_rotor, rotor, 1.0 + spel.hoogte * 0.1)


func _werk_banden_bij(delta: float) -> void:
	# Zelfde regel als de bandenrook in deeltjes_3d: zijwaarts glijden of hard remmen
	var doel := 0.0
	if not spel.te_voet and not Spel.is_lucht(spel.soort) and spel.gevangenis == null and spel.boot_rit == null:
		var f := Vector2(cos(spel.hoek), sin(spel.hoek))
		var v: Vector2 = spel.snelheid
		var zijwaarts := absf(v.dot(Vector2(-f.y, f.x)))
		var grond := spel.stad.tegel_op(spel.pos)
		if grond != Stad.PARK and grond != Stad.WATER:
			if zijwaarts > 1.1 and v.length() > 2.2:
				doel = clampf((zijwaarts - 1.1) / 2.0, 0.3, 1.0)
			elif spel.in_rem and v.dot(f) > 3.0:
				doel = 0.6
	# Snel aanzwellen (remmen duurt maar even), rustig uitsterven
	_band_vol = move_toward(_band_vol, doel, delta * (20.0 if doel > _band_vol else 3.0))
	_zet(_banden, _band_vol * 0.2, 0.95 + _band_vol * 0.1)


func _werk_sirene_bij() -> void:
	# Hoe dichter de dichtstbijzijnde politieauto, hoe harder de sirene
	var dichtst := INF
	if spel.gezocht > 0:
		for p in spel.politie:
			if p.stun == 0:
				dichtst = minf(dichtst, spel.pos.distance_to(Vector2(p.x, p.y)))
	var vol := clampf(1.0 - dichtst / 900.0, 0.0, 1.0)
	_zet(_sirene, vol * vol * 0.25)


## Botsingen, auto kapot en turbo: herkennen aan wat er in het spel verandert.
func _werk_gebeurtenissen_bij() -> void:
	var bots: int = spel._bots_pauze
	if bots > _vorige_bots and not spel.te_voet:
		var hard := clampf(spel.snelheid.length() / 4.0, 0.35, 1.0)
		speel("bots", hard)
		if hard > 0.6:
			speel("krak", hard * 0.7)
	_vorige_bots = bots
	if spel.wrakken.size() > _vorige_wrakken:
		speel("boem", 1.0)
	_vorige_wrakken = spel.wrakken.size()
	if spel.boost_actief and not _vorige_turbo:
		speel("woesj", 0.6)
	_vorige_turbo = spel.boost_actief


# ------------------------------------------------------------------ de geluiden maken

## Draait in een achtergrond-thread: rekent alle geluiden uit als lijsten getallen.
func _reken_alles() -> void:
	var r := {}
	r.motor = [_maak_motor(), true]
	r.banden = [_maak_banden(), true]
	r.sirene = [_maak_sirene(), true]
	r.rotor = [_maak_rotor(), true]
	r.regen = [_maak_regen(), true]
	r.bots = [_maak_bots(), false]
	r.krak = [_maak_krak(), false]
	r.donder = [_maak_donder(), false]
	r.boem = [_maak_boem(), false]
	r.woesj = [_maak_woesj(), false]
	r.munt = [_maak_noten([987.77, 1318.5], 0.07, 0.18), false]
	r.pakket = [_maak_noten([523.25, 659.25, 783.99, 1046.5], 0.09, 0.2), false]
	_klaar = r


static func _leeg(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	return b


## Motor: een brommende golf van 55 Hz met "ontstekingsklapjes".
## De lengte is precies 20 trillingen, zodat het herhalen naadloos klinkt.
static func _maak_motor() -> PackedFloat32Array:
	var periode := 400  # samples per trilling: 22050 / 400 = 55 Hz
	var b := PackedFloat32Array()
	b.resize(periode * 20)
	var ruis := 0.0
	for i in b.size():
		var fase := float(i % periode) / periode
		var cyclus := i / periode
		var klap := exp(-fase * 6.0) * (0.8 + 0.2 * sin(cyclus * 2.3))  # elke trilling een klapje
		ruis = ruis * 0.9 + randf_range(-1, 1) * 0.1                   # zachte ruis
		var toon := sin(TAU * fase) * 0.5 + sin(TAU * fase * 2.0) * 0.3 + sin(TAU * fase * 3.0) * 0.12
		b[i] = (toon * 0.6 + klap * 0.5 - 0.15 + ruis * 0.8) * 0.8
	return b


## Bandengepiep: een hoge fluittoon die snel trilt (vibrato), met wat ruis.
static func _maak_banden() -> PackedFloat32Array:
	var b := _leeg(1.0)
	for i in b.size():
		var t := float(i) / RATE
		# Fase = integraal van de frequentie (1800 Hz +- 60 Hz, 9 keer per seconde)
		var fase := 1800.0 * t + 60.0 / (TAU * 9.0) * sin(TAU * 9.0 * t)
		b[i] = sin(TAU * fase) * 0.45 + sin(TAU * fase * 1.5) * 0.15 + randf_range(-1, 1) * 0.12
	return b


## Sirene: twee tonen om en om ("taa-tuu"), zoals bij de Nederlandse politie.
static func _maak_sirene() -> PackedFloat32Array:
	var b := _leeg(1.0)
	var fase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var f := 466.0 if t < 0.5 else 622.0
		fase += f / RATE
		var x := fmod(fase, 1.0)
		var driehoek := 4.0 * absf(x - 0.5) - 1.0
		b[i] = (driehoek * 0.6 + sin(TAU * fase * 2.0) * 0.2) * 0.9
	return b


## Helikopter: ruisstootjes, 14 keer per seconde ("tsjak-tsjak-tsjak").
static func _maak_rotor() -> PackedFloat32Array:
	var periode := 1575  # 22050 / 1575 = 14 slagen per seconde
	var b := PackedFloat32Array()
	b.resize(periode * 8)
	var laag := 0.0
	for i in b.size():
		var fase := float(i % periode) / periode
		laag = laag * 0.85 + randf_range(-1, 1) * 0.15  # ruis door een filter: dof geluid
		b[i] = laag * 3.0 * exp(-fase * 5.0) + sin(TAU * fase) * 0.15
	return b


## Regen: zachte ruis met af en toe een tikje van een druppel.
## 2 seconden lang; begin en eind lopen in elkaar over, zodat je de herhaling niet hoort.
static func _maak_regen() -> PackedFloat32Array:
	var b := _leeg(2.0)
	var laag := 0.0
	for i in b.size():
		laag = laag * 0.6 + randf_range(-1, 1) * 0.4
		b[i] = laag * 0.5
	for d in 90:  # daarna de druppels erbovenop
		var i := randi() % (b.size() - 200)
		var hard := randf_range(0.1, 0.3)
		for k in 200:
			b[i + k] += sin(k * 0.9) * exp(-k / 30.0) * hard
	var n := 2000  # laatste stukje laten overvloeien in het begin
	for k in n:
		var t := float(k) / n
		b[k] = b[k] * t + b[b.size() - n + k] * (1.0 - t)
	b.resize(b.size() - n)
	return b


## Botsing: een doffe dreun (zakkende toon) met een ruisklap.
static func _maak_bots() -> PackedFloat32Array:
	var b := _leeg(0.35)
	var fase := 0.0
	var laag := 0.0
	for i in b.size():
		var t := float(i) / RATE
		fase += (110.0 * pow(0.4, t / 0.3)) / RATE
		laag = laag * 0.7 + randf_range(-1, 1) * 0.3
		b[i] = sin(TAU * fase) * exp(-t * 12.0) * 0.9 + laag * exp(-t * 25.0) * 1.2
	return b


## Krak: blik dat deukt, een paar metalen tonen die snel wegsterven.
static func _maak_krak() -> PackedFloat32Array:
	var b := _leeg(0.5)
	for i in b.size():
		var t := float(i) / RATE
		var metaal := sin(TAU * 523.0 * t) + sin(TAU * 1187.0 * t) * 0.7 + sin(TAU * 1790.0 * t) * 0.5
		b[i] = metaal * exp(-t * 9.0) * 0.3 + randf_range(-1, 1) * exp(-t * 30.0) * 0.5
	return b


## Donder: een harde krak, daarna een lang rommelend gebulder dat aan- en afzwelt.
static func _maak_donder() -> PackedFloat32Array:
	var b := _leeg(4.0)
	var laag := 0.0
	var heel_laag := 0.0
	for i in b.size():
		var t := float(i) / RATE
		laag = laag * 0.97 + randf_range(-1, 1) * 0.03            # dof gerommel
		heel_laag = heel_laag * 0.995 + randf_range(-1, 1) * 0.005
		var golf := 0.6 + 0.4 * sin(t * 5.0 + sin(t * 1.7) * 2.0)    # aanzwellen en afnemen
		var krak := randf_range(-1, 1) * exp(-t * 14.0) * 0.6
		b[i] = (laag * 9.0 * golf + heel_laag * 40.0) * exp(-t * 0.8) * minf(t / 0.05, 1.0) + krak
	return b


## Explosie: lange gefilterde ruis met een diepe dreun.
static func _maak_boem() -> PackedFloat32Array:
	var b := _leeg(1.4)
	var laag := 0.0
	var fase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var filter := lerpf(0.5, 0.04, minf(t / 1.0, 1.0))  # wordt steeds doffer
		laag = laag * (1.0 - filter) + randf_range(-1, 1) * filter
		fase += (70.0 * pow(0.5, t)) / RATE
		b[i] = laag * 1.5 * exp(-t * 2.5) + sin(TAU * fase) * exp(-t * 5.0) * 0.6
	return b


## Turbo: een "woesj" van ruis die steeds hoger klinkt.
static func _maak_woesj() -> PackedFloat32Array:
	var b := _leeg(0.6)
	var laag := 0.0
	for i in b.size():
		var t := float(i) / 0.6 / RATE
		var filter := lerpf(0.05, 0.5, t)
		laag = laag * (1.0 - filter) + randf_range(-1, 1) * filter
		b[i] = laag * sin(PI * t) * 1.2
	return b


## Een paar korte piepjes achter elkaar (munt, pakket bezorgd).
static func _maak_noten(freqs: Array, lengte: float, vol: float) -> PackedFloat32Array:
	var b := _leeg(lengte * freqs.size() + 0.15)
	for k in freqs.size():
		var s0 := int(k * lengte * RATE)
		var n := int((lengte + 0.15) * RATE)
		for i in n:
			var t := float(i) / RATE
			var blok := 1.0 if fmod(freqs[k] * t, 1.0) < 0.5 else -1.0
			if s0 + i < b.size():
				b[s0 + i] += blok * vol * exp(-t * 18.0)
	return b


## Van getallen tussen -1 en 1 naar een afspeelbaar geluid (16-bit).
static func _naar_wav(buf: PackedFloat32Array, herhaal: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i] * 0.5, -1.0, 1.0) * 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	if herhaal:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = buf.size()
	return w
