extends Node2D
## Tekent de vaste stad in 2D: zee, wegen, stoepen, parken en gebouwen.
##
## Leuk om te weten:
## - Godot onthoudt wat een _draw() tekent. Het tekenen gebeurt dus maar één
##   keer; daarna laat Godot het plaatje steeds opnieuw zien.
## - We knippen de stad in stukken van 10 x 10 tegels. Godot slaat stukken die
##   buiten beeld liggen dan vanzelf over. Dat maakt het spel veel sneller dan
##   één reusachtige tekening van de hele stad.
## - Lagen (van onder naar boven): water, strand, grond, vijvers, schaduwen, gebouwen.
##   De schaduwen worden alleen opnieuw getekend als de zon een stuk verschoven is.

@export var spel: Spel

const T := Stad.T
const NX := Stad.NX
const NY := Stad.NY
const STUK := 10  ## tegels per stuk (in breedte en hoogte)

const KLEUR_WEG := Color("#3b4048")
const KLEUR_STOEP := Color("#b9b4a8")
const KLEUR_STOEP_LIJN := Color("#a39e92")
const KLEUR_PARK := Color("#5fb35a")
const KLEUR_VLIEGVELD := Color("#4a4f57")
const KLEUR_CIRCUIT := Color("#4f9a4a")
const KLEUR_ZAND := Color("#f0d9a0")
const KLEUR_STREEP := Color("#e8e4d0")
const KLEUR_ZEBRA := Color(1, 1, 1, 0.67)
const BOOM_GROEN := [Color("#3f9b4f"), Color("#4fae55"), Color("#358a46"), Color("#5bb35e")]

## Water: golfjes, glinstering en schuim langs het strand. Het is één groot vlak;
## de shader rekent per pixel uit hoe ver je van de kust bent (diep = donkerder).
const WATER_SHADER := """
shader_type canvas_item;

uniform float nacht = 0.0;
uniform vec3 ondiep = vec3(0.41, 0.71, 0.9);   // kleur bij de kust
uniform vec3 diep = vec3(0.086, 0.31, 0.525);  // kleur ver op zee
uniform vec4 land = vec4(0.0, 0.0, 5040.0, 5040.0);  // x0, y0, x1, y1 van de stad (pixels)

varying vec2 w;

float toeval(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruis(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(toeval(i), toeval(i + vec2(1.0, 0.0)), f.x),
		mix(toeval(i + vec2(0.0, 1.0)), toeval(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	w = VERTEX;  // de node staat op (0, 0), dus dit is de plek in de wereld
}

void fragment() {
	float t = TIME;
	vec2 q = max(land.xy - w, w - land.zw);
	float d = length(max(q, vec2(0.0)));  // afstand tot de kust (0 = in de stad, bv. een vijver)
	vec3 c = mix(ondiep, diep, smoothstep(0.0, 800.0, d));
	// Golfjes: twee sinusgolven die door elkaar heen lopen, wat verstoord met ruis
	float g = sin(w.x * 0.021 + t * 1.1 + sin(w.y * 0.013) * 2.0) * sin(w.y * 0.017 - t * 0.8 + sin(w.x * 0.011) * 2.0);
	c += vec3(0.06, 0.08, 0.09) * g * (0.6 + 0.4 * ruis(w * 0.01 + t * 0.05));
	// Glinsteringen van de zon (alleen overdag): kleine puntjes waar twee ruispatronen allebei hoog zijn
	float gl = smoothstep(0.6, 0.85, ruis(w * 0.22 + vec2(t * 0.9, -t * 0.5)) * ruis(w * 0.13 - t * 0.4));
	c += vec3(gl) * (1.0 - nacht) * 0.45;
	// Schuim: een witte rand die tegen het strand op rolt
	float rand = d - 14.0;
	float golf = 9.0 + 6.0 * sin(t * 1.5 + (w.x + w.y) * 0.02);
	float schuim = smoothstep(golf + 7.0, golf, rand) * step(0.0, rand);
	schuim *= 0.6 + 0.4 * ruis(w * 0.15 + t);
	c = mix(c, vec3(0.96), schuim * 0.85);
	COLOR = vec4(c, 1.0);
}
"""

var _water_mat: ShaderMaterial
var _schaduw_laag: Node2D
var _schaduwen: Array[Node2D] = []    ## de schaduwlaag, in stukken
var _schaduw_nu := Vector2(INF, INF)  ## voor welke zonnestand de schaduwen getekend zijn
var _straatbomen: Array = []          ## [plek, straal, kleur] (zelfde plekken als in 3D)


func _ready() -> void:
	_zoek_straatbomen()
	var aantal_x := ceili(float(NX) / STUK)
	var aantal_y := ceili(float(NY) / STUK)
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = Shader.new()
	_water_mat.shader.code = WATER_SHADER
	_water_mat.set_shader_parameter("land", Vector4(0, 0, NX * T, NY * T))
	if Stad.land == 2:  # Palmeiland: tropisch blauwe zee
		_water_mat.set_shader_parameter("ondiep", Vector3(0.3, 0.88, 0.85))
		_water_mat.set_shader_parameter("diep", Vector3(0.0, 0.55, 0.72))
	var water := Node2D.new()
	water.name = "Water"
	water.material = _water_mat
	add_child(water)
	water.draw.connect(func(): water.draw_rect(Rect2(-4000, -4000, NX * T + 8000, NY * T + 8000), Color.WHITE))
	var eiland := Node2D.new()
	eiland.name = "StrandEnEiland"
	add_child(eiland)
	eiland.draw.connect(_teken_eiland.bind(eiland))
	# Eerst alle grondstukken, daarna schaduwen en gebouwen: zo vallen schaduwen
	# en borden nooit onder de grond van een buurstuk.
	var grond := Node2D.new()
	grond.name = "Grond"
	add_child(grond)
	var oost := Node2D.new()
	oost.name = "OostGrond"
	add_child(oost)
	oost.draw.connect(_teken_oost_grond.bind(oost))
	var vijvers := Node2D.new()
	vijvers.name = "Vijvers"
	vijvers.material = _water_mat
	add_child(vijvers)
	vijvers.draw.connect(_teken_vijvers.bind(vijvers))
	_schaduw_laag = Node2D.new()
	_schaduw_laag.name = "Schaduwen"
	add_child(_schaduw_laag)
	var gebouwen := Node2D.new()
	gebouwen.name = "Gebouwen"
	add_child(gebouwen)
	for sy in aantal_y:
		for sx in aantal_x:
			var g := Node2D.new()
			grond.add_child(g)
			g.draw.connect(_teken_grond.bind(g, sx, sy))
			var sch := Node2D.new()
			_schaduw_laag.add_child(sch)
			sch.draw.connect(_teken_schaduwen.bind(sch, sx, sy))
			_schaduwen.append(sch)
			var b := Node2D.new()
			gebouwen.add_child(b)
			b.draw.connect(_teken_gebouwen.bind(b, sx, sy))
	var extra := Node2D.new()
	extra.name = "VliegveldEnCircuit"
	add_child(extra)
	extra.draw.connect(_teken_extra.bind(extra))
	if not Spel.thuisland():
		return  # circuit en spoor zijn er alleen in Turbo Stad
	# Circuit en dwarsliggers apart, zodat Godot ze overslaat als ze buiten beeld zijn
	var circuit := Node2D.new()
	circuit.name = "Circuit"
	add_child(circuit)
	circuit.draw.connect(_teken_circuit.bind(circuit))
	var dwars := Node2D.new()
	dwars.name = "Dwarsliggers"
	add_child(dwars)
	for sy in aantal_y:
		for sx in aantal_x:
			var d := Node2D.new()
			dwars.add_child(d)
			d.draw.connect(_teken_dwarsliggers.bind(d, sx, sy))
	var perrons := Node2D.new()
	perrons.name = "Perrons"
	add_child(perrons)
	perrons.draw.connect(_teken_perrons.bind(perrons))


## Schaduwen opnieuw tekenen als de zon genoeg verschoven is, en het water laten weten of het nacht is.
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var z := spel.schaduw()
	_schaduw_laag.modulate.a = z.z  # hoe donker: dat kan zonder opnieuw te tekenen
	var richting := Vector2(z.x, z.y)
	if z.z > 0 and richting.distance_to(_schaduw_nu) > 0.03:
		_schaduw_nu = richting
		for sch in _schaduwen:
			sch.queue_redraw()
	_water_mat.set_shader_parameter("nacht", spel.donker())


## Een vast "willekeurig" getal (0..1) voor een plek: elke keer hetzelfde, dus de stad verandert niet.
static func _toeval(x: float, y: float, k := 0.0) -> float:
	return fposmod(sin(x * 12.9898 + y * 78.233 + k * 37.719) * 43758.5453, 1.0)


## Het strand rond de stad, de boeienlijn en het gevangeniseiland (boven op het water).
func _teken_eiland(ci: CanvasItem) -> void:
	var m := Vector2(NX, NY) * T
	var wm := Stad.WM * T
	ci.draw_rect(Rect2(-14, -14, m.x + 28, m.y + 28), Color("#f0d9a0"))
	# Boeienlijn: de grens van de wereld
	ci.draw_rect(Rect2(-wm, -wm, m.x + 2 * wm, m.y + 2 * wm), Color(1, 1, 1, 0.5), false, 2)
	# Gevangeniseiland (in elk land)
	var ix := Stad.ISL_X0 * T
	var iy := Stad.ISL_Y0 * T
	var iw := (Stad.ISL_X1 - Stad.ISL_X0 + 1) * T
	var ih := (Stad.ISL_Y1 - Stad.ISL_Y0 + 1) * T
	var midden := Vector2(ix + iw / 2.0, iy + ih / 2.0)
	_teken_ellips(ci, midden, Vector2(iw / 2.0 + 18, ih / 2.0 + 18), Color("#f0d9a0"))
	_teken_ellips(ci, midden, Vector2(iw / 2.0, ih / 2.0), Color("#6fae5a"))
	ci.draw_rect(Rect2(ix + 20, iy + 40, iw - 40, ih - 80), Color("#6b7280"))
	ci.draw_rect(Rect2(ix + 20, midden.y - 16, iw - 40, 32), Color("#e8412c"))
	_tekst(ci, Vector2(ix + 20, midden.y + 6), iw - 40, "GEVANGENIS", 15)


func _teken_grond(ci: CanvasItem, sx: int, sy: int) -> void:
	var stad := spel.stad
	for y in range(sy * STUK, mini(NY, (sy + 1) * STUK)):
		for x in range(sx * STUK, mini(NX, (sx + 1) * STUK)):
			var r := Rect2(x * T, y * T, T, T)
			match stad.tegel(x, y):
				Stad.WEG:
					ci.draw_rect(r, KLEUR_WEG)
					_teken_asfalt(ci, x, y)
					_teken_wegstrepen(ci, x, y)
				Stad.STOEP:
					_teken_stoep(ci, x, y)
				Stad.PARK:
					ci.draw_rect(r, KLEUR_PARK)
					_teken_gras(ci, x, y)
				Stad.VLIEGVELD:
					ci.draw_rect(r, KLEUR_VLIEGVELD)
					_teken_asfalt(ci, x, y)
				Stad.CIRCUIT:
					ci.draw_rect(r, KLEUR_CIRCUIT)
				Stad.ZAND:
					ci.draw_rect(r, KLEUR_ZAND)
					for k in 6:  # schelpjes en kuiltjes
						var q := r.position + Vector2(_toeval(x, y, k) * T, _toeval(x, y, k + 9) * T)
						ci.draw_circle(q, 1.6 + _toeval(x, y, k + 20) * 1.5, KLEUR_ZAND.darkened(0.12) if k % 2 else Color("#fff7e6"))
				Stad.HEK:
					ci.draw_rect(r, KLEUR_PARK.darkened(0.1))
					_teken_hek(ci, x, y)


## Een hek van bovenaf: twee lijnen (gaas) met paaltjes, langs de buur-hekken.
func _teken_hek(ci: CanvasItem, x: int, y: int) -> void:
	var stad := spel.stad
	var m := Vector2((x + 0.5) * T, (y + 0.5) * T)
	for richting: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		var buur1 := stad.tegel(x + int(richting.x), y + int(richting.y)) == Stad.HEK
		var buur2 := stad.tegel(x - int(richting.x), y - int(richting.y)) == Stad.HEK
		if not (buur1 or buur2):
			continue
		var a := m - richting * (T / 2.0 if buur2 else 0.0)
		var b := m + richting * (T / 2.0 if buur1 else 0.0)
		var opzij := Vector2(-richting.y, richting.x) * 2
		ci.draw_line(a + opzij + Vector2(2, 3), b + opzij + Vector2(2, 3), Color(0, 0, 0, 0.2), 3)
		ci.draw_line(a + opzij, b + opzij, Color("#c3c8ce"), 2)
		ci.draw_line(a - opzij, b - opzij, Color("#9aa1ab"), 2)
	ci.draw_rect(Rect2(m - Vector2(4, 4), Vector2(8, 8)), Color("#6b7280"))


## Asfalt: wat lichtere en donkere spikkels, af en toe een putdeksel.
func _teken_asfalt(ci: CanvasItem, x: int, y: int) -> void:
	for k in 10:
		var px := x * T + _toeval(x, y, k) * (T - 3)
		var py := y * T + _toeval(y, x, k + 11) * (T - 3)
		var licht := _toeval(x, y, k + 23) > 0.5
		ci.draw_rect(Rect2(px, py, 2, 2), Color(1, 1, 1, 0.05) if licht else Color(0, 0, 0, 0.12))
	if _toeval(x, y, 99) < 0.04:
		var p := Vector2(x * T + T * 0.3 + _toeval(x, y, 98) * T * 0.4, y * T + T * 0.5)
		ci.draw_circle(p, 6, Color("#2c3036"))
		ci.draw_arc(p, 6, 0, TAU, 12, Color("#555b63"), 1.5)


## Stoep: tegels, en een lichte stoeprand aan de kant van de weg.
func _teken_stoep(ci: CanvasItem, x: int, y: int) -> void:
	var stad := spel.stad
	var r := Rect2(x * T, y * T, T, T)
	ci.draw_rect(r, KLEUR_STOEP)
	var tegel := T / 4.0
	for k in range(1, 4):
		ci.draw_line(Vector2(x * T + k * tegel, y * T), Vector2(x * T + k * tegel, y * T + T), KLEUR_STOEP_LIJN, 1)
		ci.draw_line(Vector2(x * T, y * T + k * tegel), Vector2(x * T + T, y * T + k * tegel), KLEUR_STOEP_LIJN, 1)
	# Hier en daar een tegel die net wat anders van kleur is
	for k in 2:
		var tx := int(_toeval(x, y, k) * 4)
		var ty := int(_toeval(y, x, k + 5) * 4)
		ci.draw_rect(Rect2(x * T + tx * tegel + 1, y * T + ty * tegel + 1, tegel - 2, tegel - 2), Color(0, 0, 0, 0.05))
	var rand := Color("#d6d2c6")
	if stad.tegel(x - 1, y) == Stad.WEG:
		ci.draw_rect(Rect2(x * T, y * T, 4, T), rand)
	if stad.tegel(x + 1, y) == Stad.WEG:
		ci.draw_rect(Rect2(x * T + T - 4, y * T, 4, T), rand)
	if stad.tegel(x, y - 1) == Stad.WEG:
		ci.draw_rect(Rect2(x * T, y * T, T, 4), rand)
	if stad.tegel(x, y + 1) == Stad.WEG:
		ci.draw_rect(Rect2(x * T, y * T + T - 4, T, 4), rand)


## Gras: donkere en lichte plukjes, en soms een bloemetje.
func _teken_gras(ci: CanvasItem, x: int, y: int) -> void:
	for k in 7:
		var p := Vector2(x * T + _toeval(x, y, k) * T, y * T + _toeval(y, x, k + 3) * T)
		var kleur := Color("#4f9c4b") if _toeval(x, y, k + 7) < 0.6 else Color("#74c46c")
		ci.draw_line(p, p + Vector2(-2, -4), kleur, 1.5)
		ci.draw_line(p, p + Vector2(2, -4), kleur, 1.5)
	if _toeval(x, y, 50) < 0.25:
		var p := Vector2(x * T + _toeval(x, y, 51) * T, y * T + _toeval(x, y, 52) * T)
		ci.draw_circle(p, 2.5, [Color("#ffd23f"), Color("#ff7ab0"), Color.WHITE][int(_toeval(x, y, 53) * 3)])


## De vijvers in de parken (met de water-shader).
func _teken_vijvers(ci: CanvasItem) -> void:
	var s := 4 * T
	for b in spel.stad.blokken:
		if b.park and not b.circuit:
			var midden := Vector2(b.x0 * T + s * 0.72, b.y0 * T + s * 0.28)
			ci.draw_circle(midden, 33, Color.WHITE)


## Schaduwen van gebouwen en bomen in dit stuk, in de richting van de zon.
## De laag als geheel wordt doorzichtiger of donkerder via modulate (zie _process).
func _teken_schaduwen(ci: CanvasItem, sx: int, sy: int) -> void:
	var z := spel.schaduw()
	var richting := Vector2(z.x, z.y)
	var kleur := Color(0.05, 0.08, 0.15, 0.32)
	var s := 4 * T
	for b in spel.stad.blokken:
		if int(b.x0) / STUK != sx or int(b.y0) / STUK != sy or b.circuit or b.soort == "parkeer2":
			continue
		var px: float = b.x0 * T
		var py: float = b.y0 * T
		if b.park:
			for boom in b.bomen:
				var p := Vector2(px + 20 + boom[0] * (s - 40), py + 20 + boom[1] * (s - 40))
				_schaduw_rond(ci, p, 16 * boom[2] + 6, richting * (46 * boom[2] + 28), kleur)
			continue
		if b.soort == "parkeer":
			continue
		var info: Array = Stad.GEBOUW_INFO.get(b.soort, [])
		var willekeurig := fmod(b.ac[0][0] * 97 + b.ac[1][1] * 31, 1.0)
		var h: float = info[2] if info else 40 + willekeurig * 150
		if b.gesplitst:
			var h2: float = 30 + b.ac[2][0] * 120
			_schaduw_blok(ci, Rect2(px + 4, py + 4, s / 2.0 - 4, s - 8), richting * h, kleur)
			_schaduw_blok(ci, Rect2(px + s / 2.0, py + 4, s / 2.0 - 4, s - 8), richting * h2, kleur)
		else:
			_schaduw_blok(ci, Rect2(px + 4, py + 4, s - 8, s - 8), richting * h, kleur)
	for boom in _straatbomen:
		var p: Vector2 = boom[0]
		if int(p.x / T) / STUK == sx and int(p.y / T) / STUK == sy:
			_schaduw_rond(ci, p, boom[1], richting * 40.0, kleur)
	for e in spel.stad.extra:
		if _in_stuk(e.rect.get_center(), sx, sy):
			_schaduw_blok(ci, e.rect, richting * e.h, kleur)


## Schaduw van een doos: de omtrek van het dak plus het dak verschoven over `verschuiving`.
func _schaduw_blok(ci: CanvasItem, r: Rect2, verschuiving: Vector2, kleur: Color) -> void:
	var punten := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	for i in 4:
		punten.append(punten[i] + verschuiving)
	ci.draw_colored_polygon(Geometry2D.convex_hull(punten), kleur)


## Schaduw van een boom: een cirkel die uitgerekt wordt in de richting van de schaduw.
func _schaduw_rond(ci: CanvasItem, p: Vector2, r: float, verschuiving: Vector2, kleur: Color) -> void:
	var punten := PackedVector2Array()
	for i in 10:
		var a := TAU * i / 10.0
		var rand := Vector2(cos(a), sin(a)) * r
		punten.append(p + rand)
		punten.append(p + verschuiving + rand)
	ci.draw_colored_polygon(Geometry2D.convex_hull(punten), kleur)


## Straatbomen: midden op elke stoep tussen twee lantaarnpalen (dezelfde plekken als in 3D).
func _zoek_straatbomen() -> void:
	var stad := spel.stad
	for y in NY:
		for x in NX:
			var a := x % 8
			var b := y % 8
			var p: Vector2
			if (a == 2 or a == 7) and b == 4 and stad.tegel(x, y) == Stad.STOEP and stad.tegel(x, y + 1) == Stad.STOEP:
				p = Vector2(x * T + (12 if a == 2 else T - 12), (y + 1) * T)
			elif (b == 2 or b == 7) and a == 4 and stad.tegel(x, y) == Stad.STOEP and stad.tegel(x + 1, y) == Stad.STOEP:
				p = Vector2((x + 1) * T, y * T + (12 if b == 2 else T - 12))
			else:
				continue
			var zaad := fmod(x * 0.37 + y * 0.71, 1.0)
			_straatbomen.append([p, 13.0 + zaad * 6.0, BOOM_GROEN[int(zaad * 4) % 4]])


func _teken_gebouwen(ci: CanvasItem, sx: int, sy: int) -> void:
	for b in spel.stad.blokken:
		if int(b.x0) / STUK == sx and int(b.y0) / STUK == sy:
			_teken_blok(ci, b)
	for park in spel.stad.parken:
		for boom in park.bomen:
			var p := Vector2(boom[0], boom[1])
			if _in_stuk(p, sx, sy):
				if Stad.land == 2:
					_teken_palm(ci, p, 22.0 * boom[2] + 8)
				else:
					_teken_boom(ci, p, 16.0 * boom[2] + 8, BOOM_GROEN[int(boom[2] * 7) % 4])
	for e in spel.stad.extra:
		if _in_stuk(e.rect.get_center(), sx, sy):
			_teken_oost_gebouw(ci, e)
	for boom in _straatbomen:
		var p: Vector2 = boom[0]
		if int(p.x / T) / STUK == sx and int(p.y / T) / STUK == sy:
			_teken_boom(ci, p, boom[1], boom[2])


func _in_stuk(p: Vector2, sx: int, sy: int) -> bool:
	return int(p.x / T) / STUK == sx and int(p.y / T) / STUK == sy


# ------------------------------------------------------------------ Oost

## Tuinen van de huizenwijk en de twee vliegvelden (landingsbanen, taxilijnen, opschrift).
func _teken_oost_grond(ci: CanvasItem) -> void:
	var stad := spel.stad
	var s := 4.0 * T
	for t: Rect2 in stad.tuinen:
		ci.draw_rect(t, KLEUR_PARK)
		# Heggen tussen de vier tuinen en een tegelpad van elke voordeur naar de stoep
		var m := t.get_center()
		ci.draw_rect(Rect2(m.x - 3, t.position.y, 6, t.size.y), Color("#2f7a3a"))
		ci.draw_rect(Rect2(t.position.x, m.y - 3, t.size.x, 6), Color("#2f7a3a"))
		for k in 4:
			var lx := t.position.x + (k % 2) * s / 2 + s / 4
			if k < 2:
				ci.draw_rect(Rect2(lx - 7, t.position.y, 14, 18), KLEUR_STOEP)
			else:
				ci.draw_rect(Rect2(lx - 7, t.end.y - 30, 14, 30), KLEUR_STOEP)
			for j in 3:  # bloemen langs het pad
				var bp := Vector2(lx + 12, t.position.y + 30 + j * 12 + (k / 2) * s / 2)
				ci.draw_circle(bp, 3, [Color("#ff7ab0"), Color("#ffd23f"), Color("#ffffff")][(k + j) % 3])
	var velden := [[Stad.LH_BAAN, Stad.LUCHTHAVEN, "LUCHTHAVEN TURBO OOST" if Spel.thuisland() else "LUCHTHAVEN " + Stad.LANDEN[Stad.land].naam.to_upper(), Color("#ffd23f")]]
	if Spel.thuisland():
		velden.append([Stad.BASIS_BAAN, Stad.BASIS, "LUCHTMACHTBASIS", Color("#7dff8a")])
	for info in velden:
		var baan := Rect2(info[0].position * T, info[0].size * T)
		ci.draw_rect(baan, Color("#2b2f36"))
		ci.draw_rect(baan, Color(1, 1, 1, 0.8), false, 4)
		var mx := baan.get_center().x
		for y in range(int(baan.position.y) + 200, int(baan.end.y) - 200, 90):
			ci.draw_rect(Rect2(mx - 4, y, 8, 50), Color.WHITE)
		for kant in [baan.position.y + 30, baan.end.y - 130]:  # drempelstrepen
			for k in 8:
				ci.draw_rect(Rect2(baan.position.x + 16 + k * 26, kant, 14, 100), Color.WHITE)
		# Taxilijnen van het platform naar de baan
		var gebied := Rect2(info[1].position * T, info[1].size * T)
		for k in 4:
			var y: float = gebied.position.y + (8.5 + k * 8) * T
			ci.draw_line(Vector2(gebied.position.x + 5.5 * T, y), Vector2(baan.position.x, y), info[3], 4)
		ci.draw_line(Vector2(baan.position.x - T, gebied.position.y + 3 * T), Vector2(baan.position.x - T, gebied.end.y - 3 * T), info[3], 4)
		_tekst(ci, Vector2(gebied.position.x + 5.5 * T, gebied.position.y + 1.4 * T), 11 * T, info[2], 30, info[3])


## Een gebouw in Oost, van bovenaf.
func _teken_oost_gebouw(ci: CanvasItem, e: Dictionary) -> void:
	var r: Rect2 = e.rect
	var kleur: Color = e.kleur
	match e.soort:
		"huis":
			# Schuin dak: twee helften (licht en donker) met een nok in het midden
			var dak := r.grow(5)
			var dk: Color = e.dak
			ci.draw_rect(Rect2(dak.position, Vector2(dak.size.x, dak.size.y / 2)), dk.lightened(0.15))
			ci.draw_rect(Rect2(dak.position + Vector2(0, dak.size.y / 2), Vector2(dak.size.x, dak.size.y / 2)), dk.darkened(0.15))
			for k in range(1, 5):  # dakpannen
				var y := dak.position.y + dak.size.y * k / 5.0
				ci.draw_line(Vector2(dak.position.x, y), Vector2(dak.end.x, y), dk.darkened(0.3), 1)
			ci.draw_line(Vector2(dak.position.x, dak.get_center().y), Vector2(dak.end.x, dak.get_center().y), dk.darkened(0.45), 3)
			ci.draw_rect(dak, dk.darkened(0.45), false, 2)
			var schoorsteen := Rect2(dak.position.x + dak.size.x * (0.2 + 0.5 * e.zaad), dak.position.y + 6, 10, 12)
			ci.draw_rect(schoorsteen, Color("#7a3b2b"))
			ci.draw_rect(schoorsteen, Color("#3a1b10"), false, 1)
		"toren":
			ci.draw_rect(r, kleur)
			var dak := r.grow(-8)
			ci.draw_rect(dak, e.dak)
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 6)), Color(1, 1, 1, 0.25))
			ci.draw_rect(r, kleur.darkened(0.45), false, 3)
			if e.zaad < 0.35 and minf(r.size.x, r.size.y) > 120:
				var m := dak.get_center()  # helikopterplatform
				ci.draw_circle(m, 40, Color("#2b2f38"))
				ci.draw_arc(m, 40, 0, TAU, 28, Color("#ffd23f"), 3)
				_tekst(ci, m + Vector2(-30, 12), 60, "H", 30, Color("#ffd23f"))
			else:
				for k in 3:  # installaties op het dak
					var p := dak.position + Vector2(12 + k * dak.size.x * 0.28, 14 + fmod(e.zaad * 7.0 + k * 0.37, 1.0) * (dak.size.y - 40))
					ci.draw_rect(Rect2(p, Vector2(22, 16)), Color("#9aa1ab"))
					ci.draw_rect(Rect2(p, Vector2(22, 16)), Color("#5b6470"), false, 1)
		"fastfood":
			ci.draw_rect(r, kleur)
			ci.draw_rect(r.grow(-10), kleur.darkened(0.15))
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 10)), e.dak)
			ci.draw_rect(r, kleur.darkened(0.5), false, 3)
			ci.draw_circle(r.get_center() + Vector2(0, -24), 30, Color("#d9a441"))  # burger op het dak
			ci.draw_rect(Rect2(r.get_center() + Vector2(-30, -28), Vector2(60, 7)), Color("#7a3b2b"))
			ci.draw_rect(Rect2(r.get_center() + Vector2(-30, -21), Vector2(60, 4)), Color("#4fae55"))
			_tekst(ci, Vector2(r.position.x, r.get_center().y + 40), r.size.x, "TURBO BURGER", 22, Color("#ffd23f"))
		"depot", "winkelcentrum", "gym", "politie", "ziekenhuis", "gevangenis":
			# Pakketdepot, winkelcentrum en sportschool in Megastad en op Palmeiland
			ci.draw_rect(r, kleur)
			ci.draw_rect(r.grow(-12), kleur.darkened(0.12))
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 12)), e.dak)
			ci.draw_rect(r, e.dak, false, 3)
			if e.soort == "winkelcentrum":
				ci.draw_rect(Rect2(r.get_center() - Vector2(40, 30), Vector2(80, 50)), Color("#9fd8ff"))   # glazen koepel
				ci.draw_rect(Rect2(r.get_center() - Vector2(40, 30), Vector2(80, 50)), Color("#e5e7eb"), false, 3)
			elif e.soort == "depot":
				for k in 4:  # pakketjes op het dak
					ci.draw_rect(Rect2(r.position + Vector2(24 + k * 40, 30), Vector2(26, 22)), Color("#c08a4a"))
			elif e.soort == "politie":
				ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.42), Vector2(r.size.x, 18)), Color("#f8fafc"))  # witte streep
				ci.draw_circle(r.get_center() + Vector2(0, -40), 14, Color("#60a5fa"))   # zwaailicht
			elif e.soort == "ziekenhuis":
				ci.draw_circle(r.get_center(), 46, Color("#2b2f38"))   # helikopterplatform met rood kruis
				ci.draw_rect(Rect2(r.get_center() - Vector2(28, 9), Vector2(56, 18)), Color("#e8412c"))
				ci.draw_rect(Rect2(r.get_center() - Vector2(9, 28), Vector2(18, 56)), Color("#e8412c"))
			elif e.soort == "gevangenis":
				for k in range(int(r.position.x) + 20, int(r.end.x) - 10, 22):   # tralies
					ci.draw_rect(Rect2(k, r.position.y + 40, 6, r.size.y - 90), Color("#374151"))
			else:
				ci.draw_rect(Rect2(r.get_center() - Vector2(46, 6), Vector2(92, 12)), Color("#374151"))   # halter
				ci.draw_circle(r.get_center() - Vector2(46, 0), 18, Color("#111827"))
				ci.draw_circle(r.get_center() + Vector2(46, 0), 18, Color("#111827"))
			var naam: String = {"depot": "PAKKETDEPOT", "winkelcentrum": "WINKELCENTRUM", "gym": "SPORTSCHOOL",
				"politie": "POLITIE", "ziekenhuis": "ZIEKENHUIS", "gevangenis": "GEVANGENIS"}[e.soort]
			_tekst(ci, Vector2(r.position.x, r.end.y - 28), r.size.x, naam, 20, Color.WHITE)
		"villa":
			# Witte villa met een plat dak, en rechts een zwembad met ligbedjes
			var huis := Rect2(r.position, Vector2(r.size.x * 0.62, r.size.y))
			ci.draw_rect(huis, kleur)
			ci.draw_rect(huis.grow(-10), kleur.darkened(0.06))
			ci.draw_rect(huis, Color("#9ca3af"), false, 3)
			var bad := Rect2(r.position.x + r.size.x * 0.66, r.position.y + 30, r.size.x * 0.3, r.size.y - 60)
			ci.draw_rect(bad.grow(6), Color("#e9e4d8"))
			ci.draw_rect(bad, Color("#38bdf8"))
			ci.draw_rect(bad.grow(-6), Color("#7dd3fc"))
			for k in 3:
				ci.draw_rect(Rect2(bad.position.x + 4 + k * 18, bad.end.y + 10, 12, 26), Color("#ff7ab0") if k % 2 else Color("#ffd23f"))
			_tekst(ci, Vector2(huis.position.x, huis.get_center().y + 10), huis.size.x, "VILLA BRAM", 20, Color("#111827"))
		"rhuis":
			var dk: Color = e.dak
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y / 2)), dk.lightened(0.15))
			ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y / 2), Vector2(r.size.x, r.size.y / 2)), dk.darkened(0.15))
			ci.draw_rect(Rect2(r.position + Vector2(r.size.x * 0.7, 20), Vector2(18, 18)), Color("#5b3a29"))  # schoorsteen
			ci.draw_rect(r, dk.darkened(0.4), false, 3)
			_tekst(ci, Vector2(r.position.x, r.get_center().y + 10), r.size.x, "HUIS VAN RONNIE", 18)
		"terminal":
			ci.draw_rect(r, Color("#d9dee3"))
			for y in range(int(r.position.y) + 20, int(r.end.y) - 20, 60):
				ci.draw_rect(Rect2(r.position.x + 14, y, r.size.x - 28, 22), Color("#9fd3ec"))
			ci.draw_rect(r, Color("#5b6470"), false, 4)
			_tekst(ci, Vector2(r.position.x, r.get_center().y + 10), r.size.x, "TERMINAL", 22, Color("#1d0f05"))
		"verkeerstoren":
			ci.draw_rect(r, Color("#d1d5db"))
			ci.draw_rect(r.grow(-10), e.dak)
			ci.draw_rect(r, Color("#1d0f05"), false, 3)
		"hangar":
			# Gebogen golfplaten dak: strepen dwars op de lengte
			ci.draw_rect(r, kleur)
			for x in range(int(r.position.x) + 10, int(r.end.x), 14):
				ci.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), kleur.darkened(0.25), 2)
			ci.draw_rect(Rect2(r.position.x, r.get_center().y - 3, r.size.x, 6), Color(1, 1, 1, 0.2))
			ci.draw_rect(r, kleur.darkened(0.5), false, 3)
			_tekst(ci, Vector2(r.position.x, r.get_center().y + 10), r.size.x, "HANGAR", 20)


## Een palmboom van bovenaf: een stervorm van lange bladeren met een bruin hartje.
func _teken_palm(ci: CanvasItem, p: Vector2, r: float) -> void:
	ci.draw_circle(p + Vector2(r * 0.5, r * 0.4), r * 0.7, Color(0, 0, 0, 0.18))
	for k in 7:
		var a := TAU * k / 7.0 + p.x * 0.01
		var punt := p + Vector2.from_angle(a) * r
		var zij := Vector2.from_angle(a + PI / 2) * r * 0.22
		ci.draw_colored_polygon(PackedVector2Array([p + zij, punt, p - zij]), Color("#2f9a4a") if k % 2 else Color("#3fb35a"))
	ci.draw_circle(p, r * 0.18, Color("#8a5a3a"))


## Een boom van bovenaf: donkere rand, de kruin, en licht aan de kant van de zon (linksboven).
func _teken_boom(ci: CanvasItem, p: Vector2, r: float, kleur: Color) -> void:
	ci.draw_circle(p, r, kleur.darkened(0.25))
	ci.draw_circle(p - Vector2(1, 1), r * 0.88, kleur)
	ci.draw_circle(p - Vector2(r, r) * 0.28, r * 0.5, kleur.lightened(0.18))
	ci.draw_circle(p - Vector2(r, r) * 0.38, r * 0.2, kleur.lightened(0.35))


func _teken_extra(ci: CanvasItem) -> void:
	if Spel.thuisland():
		_teken_parkeerplaats(ci)
	# Loopbruggen (slurven) van de terminal naar de passagiersvliegtuigen, met het gatenummer
	for gate in Stad.GATE_Y.size():
		var sl := Stad.slurf(gate)
		ci.draw_rect(Rect2(sl.position + Vector2(6, 8), sl.size), Color(0, 0, 0, 0.25))
		ci.draw_rect(sl, Color("#c9d2dc"))
		ci.draw_rect(sl, Color("#6b7280"), false, 2)
		for x in range(int(sl.position.x) + 12, int(sl.end.x) - 6, 16):
			ci.draw_line(Vector2(x, sl.position.y + 2), Vector2(x, sl.end.y - 2), Color("#9aa3ad"), 1)
		_tekst(ci, Vector2(sl.position.x, sl.position.y - 6), 60, "GATE %d" % (gate + 1), 14, Color("#ffd23f"))
	for d in spel.deuren():
		_teken_deur(ci, d)
	# Inrit van de luchthaven: twee paaltjes en een gele streep
	var poort := Rect2(Vector2(Stad.LH_POORT.position) * T, Vector2(Stad.LH_POORT.size) * T)
	for x in [poort.position.x, poort.end.x]:
		ci.draw_rect(Rect2(x - 6, poort.position.y + 16, 12, 24), Color("#e8412c"))
		ci.draw_rect(Rect2(x - 6, poort.position.y + 16, 12, 24), Teken.RAND, false, 2)
	for x in range(int(poort.position.x) + 8, int(poort.end.x) - 8, 24):
		ci.draw_rect(Rect2(x, poort.position.y + 26, 12, 4), Color("#ffd23f"))
	# Heliplatforms
	for hp in Spel.HELIPLATFORMS:
		ci.draw_circle(hp + Vector2(4, 4), 46, Color(0, 0, 0, 0.25))
		ci.draw_circle(hp, 46, Color("#3a3f47"))
		ci.draw_circle(hp, 40, Color("#ffd23f"))
		ci.draw_circle(hp, 36, Color("#2b2f38"))
		ci.draw_rect(Rect2(hp + Vector2(-11, -13), Vector2(4, 26)), Color("#ffd23f"))
		ci.draw_rect(Rect2(hp + Vector2(7, -13), Vector2(4, 26)), Color("#ffd23f"))
		ci.draw_rect(Rect2(hp + Vector2(-9, -2), Vector2(18, 4)), Color("#ffd23f"))
		for k in 8:
			ci.draw_circle(hp + Vector2.from_angle(TAU * k / 8.0) * 42, 2.5, Color("#7dff8a"))
	var toren := Spel.HELIWINKEL + Vector2(-22, -70)
	ci.draw_rect(Rect2(toren + Vector2(8, 8), Vector2(44, 44)), Color(0, 0, 0, 0.3))
	ci.draw_rect(Rect2(toren, Vector2(44, 44)), Color("#d1d5db"))
	ci.draw_rect(Rect2(toren + Vector2(7, 7), Vector2(30, 30)), Color("#5df2ff"))
	ci.draw_rect(Rect2(toren, Vector2(44, 44)), Color("#1d0f05"), false, 3)
	if not Spel.thuisland():
		# Klussenbord tegenover de terminal
		var kb := Spel.LAND_BORD + Vector2(-20, -50)
		ci.draw_rect(Rect2(kb + Vector2(4, 4), Vector2(40, 26)), Color(0, 0, 0, 0.3))
		ci.draw_rect(Rect2(kb, Vector2(40, 26)), Color("#8a5a3a"))
		ci.draw_rect(Rect2(kb + Vector2(4, 4), Vector2(32, 18)), Color("#f5e6c8"))
		return
	# Steigers naar het eiland
	ci.draw_rect(Rect2(Spel.STEIGER.x - T * 1.4, Spel.STEIGER.y - 12, T * 1.2, 24), Color("#8a5a3a"))
	ci.draw_rect(Rect2(-T * 1.6, 44 * T + 10, T * 1.6, 24), Color("#8a5a3a"))
	ci.draw_rect(Rect2((Stad.ISL_X1 + 1) * T, (Stad.ISL_Y0 + 3) * T + 10, T * 0.9, 24), Color("#8a5a3a"))
	_teken_spoor(ci)


## Een deur van bovenaf, tegen de muur: een deurmat op de stoep, de deur zelf en een lampje erboven.
func _teken_deur(ci: CanvasItem, d: Dictionary) -> void:
	var p: Vector2 = d.pos
	var uit: Vector2 = d.uit
	var langs := Vector2(-uit.y, uit.x)
	var b: float = d.breed / 2.0
	var kleur: Color = d.kleur
	# Rechthoek langs de muur: van a tot b langs de muur, van v0 tot v1 naar buiten
	var vlak := func(a: float, b2: float, v0: float, v1: float) -> PackedVector2Array:
		return PackedVector2Array([p + langs * a + uit * v0, p + langs * b2 + uit * v0, p + langs * b2 + uit * v1, p + langs * a + uit * v1])
	match d.soort:
		"garage", "hangar":
			ci.draw_colored_polygon(vlak.call(-b - 4, b + 4, -2, 26), Color(0.2, 0.22, 0.25, 0.35))  # oprit
			ci.draw_colored_polygon(vlak.call(-b, b, -3, 5), Color("#9aa1ab"))
			var x := -b + 6
			while x < b - 2:
				ci.draw_colored_polygon(vlak.call(x, x + 2, -3, 5), Color("#6b7280"))
				x += 7
		_:
			ci.draw_colored_polygon(vlak.call(-b + 2, b - 2, 6, 18), Color("#7a5a3a"))  # deurmat
			ci.draw_colored_polygon(vlak.call(-b, b, -4, 5), Color("#1d0f05"))         # kozijn
			ci.draw_colored_polygon(vlak.call(-b + 3, b - 3, -3, 4), kleur)
			if d.soort == "dubbel":
				ci.draw_colored_polygon(vlak.call(-1, 1, -3, 4), Color("#1d0f05"))
				ci.draw_colored_polygon(vlak.call(-b + 6, -4, -2, 3), Color(0.62, 0.85, 1, 0.8))  # glas
				ci.draw_colored_polygon(vlak.call(4, b - 6, -2, 3), Color(0.62, 0.85, 1, 0.8))
			else:
				ci.draw_circle(p + langs * (b - 7) + uit * 2, 1.8, Color("#ffd23f"))  # deurknop
	ci.draw_circle(p + langs * (b + 6) + uit * 3, 3, Color("#fff3b0"))  # lampje naast de deur


## De grote parkeerplaats: witte vakken, een P-bord en pijlen in het middenpad.
func _teken_parkeerplaats(ci: CanvasItem) -> void:
	var r := Rect2(Vector2(Stad.PARKEERPLAATS.position) * T, Vector2(Stad.PARKEERPLAATS.size) * T)
	var wit := Color(1, 1, 1, 0.85)
	for v in Spel.parkeervakken():
		var p: Vector2 = v[0]
		ci.draw_rect(Rect2(p.x - 18, p.y - 23, 2, 46), wit)
		ci.draw_rect(Rect2(p.x + 16, p.y - 23, 2, 46), wit)
	for y in [r.position.y + 53, r.position.y + 263]:  # lijn tussen twee rijen
		ci.draw_rect(Rect2(r.position.x + 6, y - 1, r.size.x - 12, 2), wit)
	var midden := r.position.y + 158
	for x in range(int(r.position.x) + 60, int(r.end.x) - 60, 140):
		ci.draw_rect(Rect2(x, midden - 2, 40, 4), wit)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x + 40, midden - 9), Vector2(x + 54, midden), Vector2(x + 40, midden + 9)]), wit)
	var bord := Vector2(r.position.x + 24, midden)
	ci.draw_rect(Rect2(bord + Vector2(-16, -16), Vector2(32, 32)), Color("#2f80ed"))
	ci.draw_rect(Rect2(bord + Vector2(-16, -16), Vector2(32, 32)), Color.WHITE, false, 3)
	_tekst(ci, bord + Vector2(-16, 11), 32, "P", 26)


## Het Turbo Circuit: een gesloten bocht-lijn (spline) uit Spel.baan.
func _teken_circuit(ci: CanvasItem) -> void:
	var x0 := Stad.CX0 * T
	var y0 := Stad.CY0 * T
	var s := Stad.CS * T
	for y in range(0, s, 40):
		ci.draw_rect(Rect2(x0, y0 + y, s, 20), Color("#5aa855"))
	var punten := spel.baan.duplicate()
	punten.append(punten[0])
	var hw := Spel.BAAN_BREED
	ci.draw_polyline(punten, Color("#d9c79a"), hw * 2 + 40, true)
	ci.draw_polyline(punten, Color("#e8412c"), hw * 2 + 12, true)
	_streepjes(ci, punten, 14, Color.WHITE, hw * 2 + 12)
	ci.draw_polyline(punten, Color("#3b3f46"), hw * 2, true)
	_streepjes(ci, punten, 24, Color(1, 1, 1, 0.33), 3)
	# start/finish
	var n := spel.baan_normaal(0)
	ci.draw_line(spel.baan[0] - n * hw, spel.baan[0] + n * hw, Color.WHITE, 8)


func _streepjes(ci: CanvasItem, punten: PackedVector2Array, lengte: float, kleur: Color, dikte: float) -> void:
	var aan := true
	var over := lengte
	for i in punten.size() - 1:
		var a := punten[i]
		var b := punten[i + 1]
		var d := a.distance_to(b)
		var t := 0.0
		while t < d:
			var stap := minf(over, d - t)
			if aan:
				ci.draw_line(a.lerp(b, t / d), a.lerp(b, (t + stap) / d), kleur, dikte)
			t += stap
			over -= stap
			if over <= 0:
				over = lengte
				aan = not aan


## Het spoor: een grote rechthoek met dwarsliggers, en de perrons van de stations.
func _teken_spoor(ci: CanvasItem) -> void:
	var r := Rect2(Spel.SPOOR_X0, Spel.SPOOR_Y0, Spel.SPOOR_B, Spel.SPOOR_H)
	ci.draw_rect(Rect2(r.position + Vector2(16, 20), r.size), Color(0, 0, 0, 0.2), false, 28)
	var s0 := 0.0
	while s0 < Spel.SPOOR_LENGTE:
		var p: Vector2 = spel.spoor_punt(s0).p
		ci.draw_rect(Rect2(p + Vector2(4, 8), Vector2(12, 12)), Color("#9ca3af"))
		s0 += 4 * T
	ci.draw_rect(r, Color("#6b7280"), false, 24)


## Dwarsliggers van het spoor die in dit kaartstuk liggen.
func _teken_dwarsliggers(ci: CanvasItem, sx: int, sy: int) -> void:
	var vak := Rect2(sx * STUK * T, sy * STUK * T, STUK * T, STUK * T)
	var s0 := 0.0
	while s0 < Spel.SPOOR_LENGTE:
		var sp: Dictionary = spel.spoor_punt(s0)
		if vak.has_point(sp.p):
			ci.draw_line(sp.p - sp.n * 9, sp.p + sp.n * 9, Color("#7a5230"), 3)
		s0 += 16


## De witte randen van het spoor en de perrons met bordjes.
func _teken_perrons(ci: CanvasItem) -> void:
	var r := Rect2(Spel.SPOOR_X0, Spel.SPOOR_Y0, Spel.SPOOR_B, Spel.SPOOR_H)
	ci.draw_rect(r.grow(6), Color("#e5e7eb"), false, 2)
	ci.draw_rect(r.grow(-6), Color("#e5e7eb"), false, 2)
	for st in spel.stations:
		var L := 5 * T
		var c: Vector2 = st.p + st.r * 30
		var w := 24.0 if st.r.x != 0 else float(L)
		var hh := float(L) if st.r.x != 0 else 24.0
		ci.draw_rect(Rect2(c - Vector2(w, hh) / 2 + Vector2(8, 10), Vector2(w, hh)), Color(0, 0, 0, 0.25))
		ci.draw_rect(Rect2(c - Vector2(w, hh) / 2, Vector2(w, hh)), Color("#c8b89a"))
		_teken_station_trap(ci, st)
		var bord: Vector2 = st.p + st.r * 118
		var t := "STATION " + str(st.n).to_upper()
		var tw := ThemeDB.fallback_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16
		ci.draw_rect(Rect2(bord - Vector2(tw / 2, 11), Vector2(tw, 22)), Color("#1f3f8f"))
		_tekst(ci, bord + Vector2(-tw / 2, 6), tw, t, 15)


## Loopbrug, trap en loket bij een station (van bovenaf gezien).
func _teken_station_trap(ci: CanvasItem, st: Dictionary) -> void:
	var r: Vector2 = st.r
	var l: Vector2 = st.langs
	var rechthoek := func(m: Vector2, a: float, b: float) -> Rect2:  # a langs l, b langs r
		var d := (l * a + r * b).abs()
		return Rect2(m - d / 2, d)
	var brug: Rect2 = rechthoek.call(st.p + r * 73 + l * 60, 24, 46)
	ci.draw_rect(brug, Color("#9ca3af"))
	ci.draw_rect(brug, Color("#e5e7eb"), false, 2)
	ci.draw_rect(rechthoek.call(st.p + r * 92 + l * 60, 26, 26), Color("#9ca3af"))
	for k in 12:  # treden: steeds donkerder naar beneden
		var t := k / 12.0
		var tr: Rect2 = rechthoek.call(st.p + r * 92 + l * lerpf(72, 165, t), 8.5, 26)
		ci.draw_rect(tr, Color("#c7ccd3").darkened(t * 0.35))
		ci.draw_rect(tr, Color("#6b7280"), false, 1)
	_tekst(ci, st.trap + r * -22 + Vector2(-30, 5), 60, "TRAP", 11, Color("#1d0f05"))
	var loket: Rect2 = rechthoek.call(st.loket, 50, 30)
	ci.draw_rect(Rect2(loket.position + Vector2(5, 6), loket.size), Color(0, 0, 0, 0.25))
	ci.draw_rect(loket, Color("#1f3f8f"))
	ci.draw_rect(rechthoek.call(st.loket - r * 13, 30, 4), Color("#9fd8ff"))
	_tekst(ci, st.loket + Vector2(-40, 5), 80, "KAARTJES", 11, Color("#ffd23f"))


func _teken_wegstrepen(ci: CanvasItem, x: int, y: int) -> void:
	var px := x * T
	var py := y * T
	var v := x % 8 < 2
	var h := y % 8 < 2
	# Middenstreep
	if v and not h and x % 8 == 0:
		for k in range(0, T, 20):
			ci.draw_rect(Rect2(px + T - 1.5, py + k + 4, 3, 10), KLEUR_STREEP)
	if h and not v and y % 8 == 0:
		for k in range(0, T, 20):
			ci.draw_rect(Rect2(px + k + 4, py + T - 1.5, 10, 3), KLEUR_STREEP)
	# Zebrapaden
	if v and not h and (y % 8 == 2 or y % 8 == 7):
		for k in range(6, T, 12):
			ci.draw_rect(Rect2(px + k, py + (4 if y % 8 == 2 else T - 12), 6, 8), KLEUR_ZEBRA)
	if h and not v and (x % 8 == 2 or x % 8 == 7):
		for k in range(6, T, 12):
			ci.draw_rect(Rect2(px + (4 if x % 8 == 2 else T - 12), py + k, 8, 6), KLEUR_ZEBRA)


func _teken_blok(ci: CanvasItem, b: Dictionary) -> void:
	var s := 4 * T
	var px: float = b.x0 * T
	var py: float = b.y0 * T
	if b.circuit or b.soort == "parkeer" or b.soort == "parkeer2":
		return
	if b.park:
		# Bomen (de vijver tekent de laag Vijvers, met de water-shader)
		var midden := Vector2(px + s * 0.72, py + s * 0.28)
		ci.draw_arc(midden, 33, 0, TAU, 32, Color("#c9b98a"), 4)  # oever
		for boom in b.bomen:
			var p := Vector2(px + 20 + boom[0] * (s - 40), py + 20 + boom[1] * (s - 40))
			var straal: float = 16 * boom[2] + 6
			_teken_boom(ci, p, straal, Color("#2f8a4a"))
		return

	# Gebouw: dak met een rand. Licht aan de kant van de zon, donker aan de andere kant
	var dak := Rect2(px + 4, py + 4, s - 8, s - 8)
	ci.draw_rect(dak, b.kleur)
	if b.gesplitst:
		ci.draw_rect(Rect2(px + s / 2.0, py + 4, s / 2.0 - 4, s - 8), b.kleur2)
	var donker := Color(b.kleur).darkened(0.35)
	ci.draw_rect(Rect2(dak.position, Vector2(dak.size.x, 5)), Color(1, 1, 1, 0.18))
	ci.draw_rect(Rect2(dak.position, Vector2(5, dak.size.y)), Color(1, 1, 1, 0.12))
	ci.draw_rect(Rect2(dak.position.x, dak.end.y - 6, dak.size.x, 6), Color(0, 0, 0, 0.18))
	ci.draw_rect(Rect2(dak.end.x - 6, dak.position.y, 6, dak.size.y), Color(0, 0, 0, 0.12))
	ci.draw_rect(dak, donker, false, 3)
	if b.gesplitst:
		ci.draw_line(Vector2(px + s / 2.0, py + 4), Vector2(px + s / 2.0, py + s - 4), donker, 3)
	# Dakdetails: zonnepanelen, een dakraam of een watertank (per gebouw anders)
	var zaad := _toeval(px, py, 7)
	if not Stad.GEBOUW_INFO.has(b.soort):
		if zaad < 0.35:
			var p0 := Vector2(px + s * 0.5, py + s * 0.55)
			for i in 3:
				for j in 2:
					var r := Rect2(p0 + Vector2(i * 22, j * 30), Vector2(20, 28))
					ci.draw_rect(r, Color("#1f3a6b"))
					ci.draw_line(r.position + Vector2(10, 0), r.position + Vector2(10, 28), Color("#3d5f9a"), 1)
					ci.draw_line(r.position + Vector2(0, 14), r.position + Vector2(20, 14), Color("#3d5f9a"), 1)
		elif zaad < 0.65:
			var r := Rect2(px + s * 0.55, py + s * 0.55, 46, 34)
			ci.draw_rect(r, Color("#9fd3ec"))
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 8)), Color(1, 1, 1, 0.5))
			ci.draw_rect(r, Color("#5b6470"), false, 3)
		else:
			var p := Vector2(px + s * 0.68, py + s * 0.68)
			ci.draw_circle(p, 18, Color("#8b8f96"))
			ci.draw_circle(p, 14, Color("#a6aab0"))
			ci.draw_arc(p, 18, 0, TAU, 20, Color("#5b6470"), 2)
	# Airco-kastjes op het dak
	for ac in b.ac:
		var p := Vector2(px + 14 + ac[0] * (s - 44), py + 14 + ac[1] * (s - 44))
		ci.draw_rect(Rect2(p + Vector2(2, 3), Vector2(14, 10)), Color(0, 0, 0, 0.2))
		ci.draw_rect(Rect2(p, Vector2(14, 10)), Color("#9aa1ab"))
		ci.draw_circle(p + Vector2(7, 5), 3, Color("#6b7280"))
		ci.draw_rect(Rect2(p, Vector2(14, 10)), Color("#6b7280"), false, 1)
	# Bord met de naam van een bijzonder gebouw
	if Stad.GEBOUW_INFO.has(b.soort):
		var info: Array = Stad.GEBOUW_INFO[b.soort]
		var bord := Rect2(px + 16, py + s / 2.0 - 20, s - 32, 40)
		ci.draw_rect(Rect2(bord.position + Vector2(3, 4), bord.size), Color(0, 0, 0, 0.25))
		ci.draw_rect(bord, Color(info[1]))
		ci.draw_rect(Rect2(bord.position, Vector2(bord.size.x, 6)), Color(1, 1, 1, 0.2))
		_tekst(ci, Vector2(bord.position.x, bord.position.y + 28), bord.size.x, info[0], 22)


func _teken_ellips(ci: CanvasItem, midden: Vector2, straal: Vector2, kleur: Color) -> void:
	var punten := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		punten.append(midden + Vector2(cos(a) * straal.x, sin(a) * straal.y))
	ci.draw_colored_polygon(punten, kleur)


func _tekst(ci: CanvasItem, links_onder: Vector2, breedte: float, tekst: String, grootte: int, kleur := Color.WHITE) -> void:
	ci.draw_string(ThemeDB.fallback_font, links_onder, tekst, HORIZONTAL_ALIGNMENT_CENTER, breedte, grootte, kleur)
