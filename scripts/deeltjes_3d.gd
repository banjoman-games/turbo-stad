extends Node3D
## Deeltjes (particles) en bandensporen in 3D: rook bij driften, stof op het gras,
## vonken bij botsen, vlammetjes bij turbo, rook uit kapotte auto's en wrakken,
## en opspattend water achter de boot.
##
## Godot heeft zelf ook GPUParticles3D en CPUParticles3D. Wij doen het hier zelf
## met een MultiMesh: alle deeltjes samen zijn dan één tekenopdracht voor de
## videokaart, en we kunnen precies kiezen waar en wanneer ze verschijnen.
## Alles leest alleen uit `spel` (net als de andere weergaven).

const S := 1.0 / 14.0  ## pixels -> meters (zelfde als wereld_3d)

## Elk deeltje is een plat vierkantje dat altijd naar de camera kijkt ("billboard"),
## met een zacht rond vlekje erin. De kleur (en doorzichtigheid) komt uit de MultiMesh.
const DEELTJE_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, %s;

uniform float licht = 1.0;  // 's nachts wordt rook donkerder (anders lijkt hij te gloeien)

void vertex() {
	// Draai het vierkantje naar de camera, maar houd de grootte uit de transform
	float maat = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * maat, INV_VIEW_MATRIX[1] * maat,
		INV_VIEW_MATRIX[2] * maat, MODEL_MATRIX[3]);
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float vlek = smoothstep(1.0, 0.2, d);
	ALBEDO = COLOR.rgb * licht;
	ALPHA = COLOR.a * vlek;
}
"""

## Bandensporen: donkere streepjes op de weg die langzaam vervagen.
## INSTANCE_CUSTOM.x = het moment waarop het spoor is getrokken.
const SPOOR_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

uniform float nu = 0.0;
const float DUUR = 9.0;  // seconden tot een spoor weg is

varying float leeftijd;

void vertex() {
	leeftijd = nu - INSTANCE_CUSTOM.x;
}

void fragment() {
	float rand = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.75, UV.y);
	ALBEDO = vec3(0.05);
	ALPHA = 0.55 * rand * clamp(1.0 - leeftijd / DUUR, 0.0, 1.0);
}
"""

## Een bak met deeltjes van één soort materiaal (gewoon of "optellend" voor vuur en vonken).
class Bak:
	var mm: MultiMesh
	var mi: MultiMeshInstance3D
	var max_aantal: int
	var n := 0
	var pos := PackedVector3Array()
	var snel := PackedVector3Array()
	var kleur := PackedColorArray()
	var leef := PackedFloat32Array()    ## hoe lang al (seconden)
	var duur := PackedFloat32Array()    ## hoe lang in totaal
	var maat := PackedFloat32Array()    ## begingrootte (meter)
	var groei := PackedFloat32Array()   ## grootte erbij per seconde
	var zwaar := PackedFloat32Array()   ## zwaartekracht (1 = valt als een steen, -0.3 = stijgt op)

	func _init(ouder: Node3D, aantal: int, blend: String) -> void:
		max_aantal = aantal
		# (Packed-arrays worden gekopieerd in een for-lus, dus één voor één vergroten)
		pos.resize(aantal); snel.resize(aantal); kleur.resize(aantal)
		leef.resize(aantal); duur.resize(aantal); maat.resize(aantal)
		groei.resize(aantal); zwaar.resize(aantal)
		var quad := QuadMesh.new()
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = aantal
		mm.visible_instance_count = 0
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = DEELTJE_SHADER % blend
		mi = MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# De deeltjes vliegen door de hele stad: niet laten wegknippen door de camera
		mi.custom_aabb = AABB(Vector3(-1000, -100, -1000), Vector3(3000, 600, 3000))
		ouder.add_child(mi)

	func voeg_toe(p: Vector3, v: Vector3, k: Color, d: float, m: float, g: float, z: float) -> void:
		if n >= max_aantal:
			return  # vol: dit deeltje slaan we over
		pos[n] = p
		snel[n] = v
		kleur[n] = k
		leef[n] = 0.0
		duur[n] = d
		maat[n] = m
		groei[n] = g
		zwaar[n] = z
		n += 1

	func werk_bij(dt: float) -> void:
		var demping := pow(0.3, dt)  # lucht remt de deeltjes af
		var i := 0
		while i < n:
			leef[i] += dt
			if leef[i] >= duur[i]:
				# Dood: het laatste deeltje op deze plek zetten (snel, geen gaten)
				n -= 1
				pos[i] = pos[n]; snel[i] = snel[n]; kleur[i] = kleur[n]; leef[i] = leef[n]
				duur[i] = duur[n]; maat[i] = maat[n]; groei[i] = groei[n]; zwaar[i] = zwaar[n]
				continue
			var v := snel[i]
			v.y -= 9.8 * zwaar[i] * dt
			v *= demping
			snel[i] = v
			var p := pos[i] + v * dt
			if p.y < 0.02 and zwaar[i] > 0:
				p.y = 0.02  # niet door de grond heen
			pos[i] = p
			var t := leef[i] / duur[i]
			var m := maat[i] + groei[i] * leef[i]
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(m, m, m)), p))
			var k := kleur[i]
			k.a *= minf(1.0, t * 8.0) * (1.0 - t)  # snel erin, langzaam weg
			mm.set_instance_color(i, k)
			i += 1
		mm.visible_instance_count = n


@export var spel: Spel

var _rook: Bak       ## rook, stof en water (gewoon doorzichtig)
var _vuur: Bak       ## vonken en vlammen (licht optellen, dus ze gloeien)
var _sporen: MultiMesh
var _spoor_mat: ShaderMaterial
var _spoor_i := 0    ## volgende plek in de ring met sporen
const MAX_SPOREN := 400
var _vorige_wiel := []   ## waar de achterwielen vorig beeldje waren (pixels), of leeg
var _vorige_bots := 0
var _vorige_wrakken := 0
var _tijd := 0.0


func _ready() -> void:
	_rook = Bak.new(self, 500, "blend_mix")
	_vuur = Bak.new(self, 200, "blend_add")
	_sporen = MultiMesh.new()
	_sporen.transform_format = MultiMesh.TRANSFORM_3D
	_sporen.use_custom_data = true
	var plat := PlaneMesh.new()
	plat.size = Vector2(1, 1)
	_sporen.mesh = plat
	_sporen.instance_count = MAX_SPOREN
	for i in MAX_SPOREN:  # alle sporen beginnen "heel oud", dus onzichtbaar
		_sporen.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_sporen.set_instance_custom_data(i, Color(-100, 0, 0, 0))
	_spoor_mat = ShaderMaterial.new()
	_spoor_mat.shader = Shader.new()
	_spoor_mat.shader.code = SPOOR_SHADER
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _sporen
	mi.material_override = _spoor_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1000, -10, -1000), Vector3(3000, 20, 3000))
	add_child(mi)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_tijd += dt
	_spoor_mat.set_shader_parameter("nu", _tijd)
	var licht := 1.0 - 0.55 * spel.donker()
	(_rook.mi.material_override as ShaderMaterial).set_shader_parameter("licht", licht)
	if spel.kamer == "":
		_maak_nieuwe()
	_rook.werk_bij(dt)
	_vuur.werk_bij(dt)


func _p3(p: Vector2, h := 0.0) -> Vector3:
	return Vector3(p.x * S, h, p.y * S)


func _rnd(r: float) -> Vector3:
	return Vector3(randf_range(-r, r), randf_range(-r, r), randf_range(-r, r))


## Kijkt wat er in het spel gebeurt en laat daar deeltjes ontstaan.
func _maak_nieuwe() -> void:
	var in_auto: bool = not spel.te_voet and not Spel.is_lucht(spel.soort) and spel.gevangenis == null \
		and spel.boot_rit == null and spel.trein_rit == null
	var f := Vector2(cos(spel.hoek), sin(spel.hoek))   # vooruit
	var z := Vector2(-f.y, f.x)                          # opzij
	var v: Vector2 = spel.snelheid
	var wielen: Array = []

	if in_auto:
		var maat: Dictionary = Spel.AUTO_TYPES[spel.auto_type]
		var achter: Vector2 = spel.pos - f * (maat.L * 0.32)
		var breed: float = maat.W * 0.4
		wielen = [achter + z * breed, achter - z * breed]
		var zijwaarts := absf(v.dot(z))
		var vooruit := v.dot(f)
		var grond := spel.stad.tegel_op(spel.pos)
		var op_weg := grond != Stad.PARK and grond != Stad.WATER
		var slippen := op_weg and ((zijwaarts > 1.1 and v.length() > 2.2) or (spel.in_rem and vooruit > 3.0))

		# Driften of hard remmen: witte bandenrook en zwarte sporen
		if slippen:
			for w in wielen:
				if randf() < 0.7:
					_rook.voeg_toe(_p3(w, 0.15) + _rnd(0.1), Vector3(0, 0.6, 0) + _rnd(0.4),
						Color(0.9, 0.9, 0.92, 0.45), randf_range(0.8, 1.4), 0.35, 1.1, -0.03)
			if _vorige_wiel.size() == 2:
				for k in 2:
					_spoor(_vorige_wiel[k], wielen[k])
		# Op het gras: bruin stof achter de wielen
		elif grond == Stad.PARK and v.length() > 1.5:
			for w in wielen:
				if randf() < 0.5:
					_rook.voeg_toe(_p3(w, 0.1), Vector3(0, 0.8, 0) + _rnd(0.5) - _p3(v * 0.4),
						Color(0.55, 0.45, 0.3, 0.5), randf_range(0.6, 1.1), 0.3, 1.0, 0.0)
		# Door het water: opspattende druppels
		elif grond == Stad.WATER and v.length() > 0.8:
			_spetter(spel.pos, f, z, v.length())

		# Natte weg: een nevel van water achter de wielen
		if op_weg and spel.nat > 0.3 and v.length() > 3.0:
			for w in wielen:
				if randf() < 0.5 * spel.nat:
					_rook.voeg_toe(_p3(w, 0.15) + _rnd(0.1), Vector3(0, 0.7, 0) - _p3(v * 6.0) + _rnd(0.4),
						Color(0.8, 0.85, 0.9, 0.3), randf_range(0.4, 0.7), 0.25, 1.2, 0.2)

		# Turbo: vlammetjes uit de uitlaat
		if spel.boost_actief:
			var uitlaat: Vector2 = spel.pos - f * (maat.L * 0.55)
			for k in 2:
				var kl := Color(1.0, 0.55, 0.15, 0.9) if randf() < 0.7 else Color(0.4, 0.6, 1.0, 0.9)
				_vuur.voeg_toe(_p3(uitlaat, 0.35) + _rnd(0.08), _p3(-f * 60.0) + _rnd(0.6) + _p3(v * 50.0),
					kl, randf_range(0.12, 0.25), 0.35, -0.8, 0.0)

		# Kapotte auto: zwarte rook uit de motorkap (en af en toe een vonk)
		if spel.auto_hp < 35:
			var kap: Vector2 = spel.pos + f * (maat.L * 0.3)
			if randf() < 0.3 + (35 - spel.auto_hp) / 70.0:
				var grijs := randf_range(0.12, 0.3)
				_rook.voeg_toe(_p3(kap, 0.9) + _rnd(0.15), Vector3(0, 1.5, 0) + _rnd(0.3),
					Color(grijs, grijs, grijs, 0.6), randf_range(1.2, 2.0), 0.3, 0.8, -0.05)
			if spel.auto_hp < 15 and randf() < 0.1:
				_vuur.voeg_toe(_p3(kap, 0.8), Vector3(0, 2, 0) + _rnd(1.5), Color(1, 0.5, 0.1, 1), 0.4, 0.12, -0.1, 0.6)

	_vorige_wiel = wielen

	# Net gebotst? Dan een wolk stof en een bos vonken
	var bots: int = spel._bots_pauze
	if bots > _vorige_bots and in_auto:
		var plek: Vector2 = spel.pos + f * 14.0
		for k in 14:
			_rook.voeg_toe(_p3(plek, 0.4) + _rnd(0.3), _rnd(2.0) + Vector3(0, 1.2, 0),
				Color(0.7, 0.68, 0.62, 0.55), randf_range(0.6, 1.2), 0.4, 1.6, 0.05)
		for k in 16:
			_vuur.voeg_toe(_p3(plek, 0.5), _rnd(5.0) + Vector3(0, 3.5, 0),
				Color(1.0, 0.75, 0.3, 1.0), randf_range(0.3, 0.6), 0.1, -0.1, 0.9)
	_vorige_bots = bots

	# Auto net kapot gegaan: een steekvlam en een grote rookwolk
	if spel.wrakken.size() > _vorige_wrakken:
		var w: Dictionary = spel.wrakken[-1]
		for k in 24:
			_vuur.voeg_toe(_p3(w.pos, 0.6) + _rnd(0.4), _rnd(3.0) + Vector3(0, 3.0, 0),
				Color(1.0, randf_range(0.3, 0.7), 0.1, 1.0), randf_range(0.4, 0.8), 0.5, 0.8, -0.1)
		for k in 20:
			_rook.voeg_toe(_p3(w.pos, 0.8) + _rnd(0.6), _rnd(1.5) + Vector3(0, 2.0, 0),
				Color(0.15, 0.15, 0.15, 0.7), randf_range(1.5, 2.5), 0.7, 1.5, -0.05)
	_vorige_wrakken = spel.wrakken.size()

	# Wrakken in de buurt blijven nasmeulen
	for w in spel.wrakken:
		if w.pos.distance_squared_to(spel.pos) < 900 * 900 and randf() < 0.25:
			_rook.voeg_toe(_p3(w.pos, 0.8) + _rnd(0.3), Vector3(0.3, 1.2, 0) + _rnd(0.2),
				Color(0.2, 0.2, 0.2, 0.4), randf_range(2.0, 3.5), 0.4, 0.9, -0.02)

	# De boot: water opspatten aan de voorkant en een wit spoor erachter
	if spel.boot_rit != null:
		var b: Dictionary = spel.boot_rit
		var bf := Vector2(cos(b.a), sin(b.a))
		_spetter(Vector2(b.x, b.y), bf, Vector2(-bf.y, bf.x), 4.0)


## Water opspatten: druppels naar links en rechts, plus wit schuim achteraan.
func _spetter(p: Vector2, f: Vector2, z: Vector2, kracht: float) -> void:
	var voor := p + f * 14.0
	for kant in [-1.0, 1.0]:
		if randf() < 0.8:
			var uit: Vector3 = _p3(z * kant * 30.0 + f * 15.0) * (0.6 + kracht * 0.15)
			_rook.voeg_toe(_p3(voor + z * kant * 7.0, 0.1), uit + Vector3(0, 2.2 + randf(), 0) + _rnd(0.3),
				Color(0.9, 0.96, 1.0, 0.7), randf_range(0.5, 0.8), 0.18, 0.3, 0.6)
	if randf() < 0.7:
		_rook.voeg_toe(_p3(p - f * 18.0, 0.05) + _rnd(0.2), Vector3(0, 0.15, 0),
			Color(0.95, 0.98, 1.0, 0.5), randf_range(1.2, 2.0), 0.35, 0.4, 0.0)


## Een stukje bandenspoor van a naar b (pixels).
func _spoor(a: Vector2, b: Vector2) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.5 or l > 40:
		return  # stilstaan of een sprong (teleport): geen spoor
	var midden := (a + b) / 2
	var basis := Basis(Vector3.UP, -d.angle()) * Basis.from_scale(Vector3((l + 1) * S, 1, 3.5 * S))
	_sporen.set_instance_transform(_spoor_i, Transform3D(basis, _p3(midden, 0.025)))
	_sporen.set_instance_custom_data(_spoor_i, Color(_tijd, 0, 0, 0))
	_spoor_i = (_spoor_i + 1) % MAX_SPOREN
