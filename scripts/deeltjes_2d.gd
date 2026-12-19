extends Node2D
## Deeltjes en bandensporen in 2D (van bovenaf): bandenrook en remsporen bij driften,
## stof op het gras, spetters in het water en achter de boot, vonken bij botsen,
## vlammetjes bij turbo en rook uit kapotte auto's en wrakken.
##
## Dezelfde regels als deeltjes_3d.gd, maar dan plat getekend met _draw().
## Twee lagen: `sporen` ligt ónder de auto's (main zet hem daar neer),
## deze node zelf (rook, vonken) ligt erbovenop.

var spel: Spel
var sporen: Node2D   ## de bandensporen (aparte node, onder het verkeer)

const MAX := 400
## Per deeltje: plek, snelheid (px/s), kleur, leeftijd, levensduur, grootte, groei (px/s), vonk?
var _pos := PackedVector2Array()
var _snel := PackedVector2Array()
var _kleur := PackedColorArray()
var _leef := PackedFloat32Array()
var _duur := PackedFloat32Array()
var _maat := PackedFloat32Array()
var _groei := PackedFloat32Array()
var _vonk := PackedByteArray()
var _n := 0

const MAX_SPOREN := 500
const SPOOR_DUUR := 9.0
var _spoor_a := PackedVector2Array()
var _spoor_b := PackedVector2Array()
var _spoor_t := PackedFloat32Array()
var _spoor_i := 0
var _tijd := 0.0
var _vorige_wiel := []
var _vorige_bots := 0
var _vorige_wrakken := 0


func _ready() -> void:
	_pos.resize(MAX); _snel.resize(MAX); _kleur.resize(MAX); _leef.resize(MAX)
	_duur.resize(MAX); _maat.resize(MAX); _groei.resize(MAX); _vonk.resize(MAX)
	_spoor_a.resize(MAX_SPOREN); _spoor_b.resize(MAX_SPOREN); _spoor_t.resize(MAX_SPOREN)
	_spoor_t.fill(-100.0)
	sporen = Node2D.new()
	sporen.name = "Sporen2D"
	sporen.draw.connect(_teken_sporen)


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	dt = minf(dt, 0.05)
	_tijd += dt
	if spel.kamer == "":
		_maak_nieuwe()
	_werk_bij(dt)
	queue_redraw()
	sporen.queue_redraw()


func _voeg_toe(p: Vector2, v: Vector2, k: Color, duur: float, maat: float, groei: float, vonk := false) -> void:
	if _n >= MAX:
		return
	_pos[_n] = p; _snel[_n] = v; _kleur[_n] = k; _leef[_n] = 0.0
	_duur[_n] = duur; _maat[_n] = maat; _groei[_n] = groei; _vonk[_n] = 1 if vonk else 0
	_n += 1


func _werk_bij(dt: float) -> void:
	var demping := pow(0.2, dt)
	var i := 0
	while i < _n:
		_leef[i] += dt
		if _leef[i] >= _duur[i]:
			_n -= 1
			_pos[i] = _pos[_n]; _snel[i] = _snel[_n]; _kleur[i] = _kleur[_n]; _leef[i] = _leef[_n]
			_duur[i] = _duur[_n]; _maat[i] = _maat[_n]; _groei[i] = _groei[_n]; _vonk[i] = _vonk[_n]
			continue
		_snel[i] *= demping
		_pos[i] += _snel[i] * dt
		i += 1


func _rnd(r: float) -> Vector2:
	return Vector2(randf_range(-r, r), randf_range(-r, r))


## Kijkt wat er in het spel gebeurt en laat daar deeltjes ontstaan (zelfde regels als in 3D).
func _maak_nieuwe() -> void:
	var in_auto: bool = not spel.te_voet and not Spel.is_lucht(spel.soort) and spel.gevangenis == null \
		and spel.boot_rit == null and spel.trein_rit == null
	var f := Vector2(cos(spel.hoek), sin(spel.hoek))
	var z := Vector2(-f.y, f.x)
	var v: Vector2 = spel.snelheid * 60.0  # px per tik -> px per seconde
	var wielen: Array = []
	if in_auto:
		var maat: Dictionary = Spel.AUTO_TYPES[spel.auto_type]
		var achter: Vector2 = spel.pos - f * (maat.L * 0.32)
		wielen = [achter + z * maat.W * 0.4, achter - z * maat.W * 0.4]
		var zijwaarts := absf(spel.snelheid.dot(z))
		var vooruit: float = spel.snelheid.dot(f)
		var grond := spel.stad.tegel_op(spel.pos)
		var op_weg := grond != Stad.PARK and grond != Stad.WATER
		var slippen := op_weg and ((zijwaarts > 1.1 and spel.snelheid.length() > 2.2) or (spel.in_rem and vooruit > 3.0))
		if slippen:
			for w in wielen:
				if randf() < 0.6:
					_voeg_toe(w + _rnd(2), _rnd(15), Color(0.92, 0.92, 0.94, 0.45), randf_range(0.7, 1.2), 5, 22)
			if _vorige_wiel.size() == 2:
				for k in 2:
					_spoor(_vorige_wiel[k], wielen[k])
		elif grond == Stad.PARK and spel.snelheid.length() > 1.5:
			for w in wielen:
				if randf() < 0.5:
					_voeg_toe(w, -v * 0.2 + _rnd(20), Color(0.55, 0.45, 0.3, 0.45), randf_range(0.5, 0.9), 4, 16)
		elif grond == Stad.WATER and spel.snelheid.length() > 0.8:
			_spetter(spel.pos, f, z)
		if op_weg and spel.nat > 0.3 and spel.snelheid.length() > 3.0:
			for w in wielen:
				if randf() < 0.5 * spel.nat:
					_voeg_toe(w, -v * 0.15 + _rnd(15), Color(0.85, 0.9, 0.95, 0.3), randf_range(0.3, 0.5), 3, 18)
		if spel.boost_actief:
			var uitlaat: Vector2 = spel.pos - f * (maat.L * 0.55)
			for k in 2:
				var kl := Color(1.0, 0.6, 0.15, 0.9) if randf() < 0.7 else Color(0.45, 0.65, 1.0, 0.9)
				_voeg_toe(uitlaat + _rnd(1.5), -f * 200 + v * 0.8 + _rnd(30), kl, randf_range(0.1, 0.2), 4, -10)
		if spel.auto_hp < 35:
			var kap: Vector2 = spel.pos + f * (maat.L * 0.3)
			if randf() < 0.3 + (35 - spel.auto_hp) / 70.0:
				var grijs := randf_range(0.15, 0.32)
				_voeg_toe(kap + _rnd(2), Vector2(15, -10) + _rnd(10), Color(grijs, grijs, grijs, 0.55), randf_range(1.0, 1.6), 4, 14)
	_vorige_wiel = wielen

	var bots: int = spel._bots_pauze
	if bots > _vorige_bots and in_auto:
		var plek: Vector2 = spel.pos + f * 14.0
		for k in 12:
			_voeg_toe(plek + _rnd(4), _rnd(60), Color(0.75, 0.72, 0.65, 0.5), randf_range(0.5, 0.9), 5, 25)
		for k in 14:
			_voeg_toe(plek, _rnd(260), Color(1.0, 0.8, 0.35, 1.0), randf_range(0.2, 0.45), 2, 0, true)
	_vorige_bots = bots

	if spel.wrakken.size() > _vorige_wrakken:
		var w: Dictionary = spel.wrakken[-1]
		for k in 20:
			_voeg_toe(w.pos + _rnd(5), _rnd(120), Color(1.0, randf_range(0.35, 0.7), 0.1, 0.9), randf_range(0.3, 0.6), 7, 20)
		for k in 16:
			_voeg_toe(w.pos + _rnd(8), _rnd(50), Color(0.15, 0.15, 0.15, 0.6), randf_range(1.2, 2.0), 8, 25)
	_vorige_wrakken = spel.wrakken.size()

	for w in spel.wrakken:
		if w.pos.distance_squared_to(spel.pos) < 900 * 900 and randf() < 0.2:
			_voeg_toe(w.pos + _rnd(3), Vector2(18, -6) + _rnd(6), Color(0.22, 0.22, 0.22, 0.4), randf_range(1.6, 2.6), 5, 12)

	if spel.boot_rit != null:
		var b: Dictionary = spel.boot_rit
		var bf := Vector2(cos(b.a), sin(b.a))
		_spetter(Vector2(b.x, b.y), bf, Vector2(-bf.y, bf.x))


## Water opspatten: druppels naar links en rechts, plus wit schuim achteraan.
func _spetter(p: Vector2, f: Vector2, z: Vector2) -> void:
	for kant in [-1.0, 1.0]:
		if randf() < 0.8:
			_voeg_toe(p + f * 12 + z * kant * 7, z * kant * randf_range(60, 120) + f * 30, Color(0.92, 0.97, 1.0, 0.75), randf_range(0.3, 0.5), 2.5, 3)
	if randf() < 0.7:
		_voeg_toe(p - f * 18 + _rnd(3), Vector2.ZERO, Color(0.95, 0.98, 1.0, 0.5), randf_range(1.2, 2.0), 5, 6)


## Een stukje bandenspoor van a naar b.
func _spoor(a: Vector2, b: Vector2) -> void:
	var l := a.distance_to(b)
	if l < 0.5 or l > 40:
		return  # stilstaan of een sprong (teleport): geen spoor
	_spoor_a[_spoor_i] = a
	_spoor_b[_spoor_i] = b
	_spoor_t[_spoor_i] = _tijd
	_spoor_i = (_spoor_i + 1) % MAX_SPOREN


func _draw() -> void:
	for i in _n:
		var t := _leef[i] / _duur[i]
		var k := _kleur[i]
		k.a *= minf(1.0, t * 8.0) * (1.0 - t)
		if _vonk[i] == 1:
			draw_line(_pos[i], _pos[i] - _snel[i] * 0.04, k, 2.0)
		else:
			draw_circle(_pos[i], _maat[i] + _groei[i] * _leef[i], k)


## De sporen in 4 groepjes (van nieuw naar oud), elk groepje in één tekenopdracht.
func _teken_sporen() -> void:
	var groepen := [PackedVector2Array(), PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	for i in MAX_SPOREN:
		var leeftijd := _tijd - _spoor_t[i]
		if leeftijd < SPOOR_DUUR:
			var g := int(leeftijd / SPOOR_DUUR * 4)
			groepen[g].append(_spoor_a[i])
			groepen[g].append(_spoor_b[i])
	for g in 4:
		if groepen[g].size() > 0:
			sporen.draw_multiline(groepen[g], Color(0.05, 0.05, 0.05, 0.5 * (1.0 - g / 4.0)), 3.5)
