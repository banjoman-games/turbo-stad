extends SubViewport
## Binnenruimtes in 3D (huis, winkel, villa, bank, gevangenis...).
##
## Slim truc: we tekenen niet alles opnieuw. binnen_2d tekent de kamer van bovenaf
## in een plaatje (`vloer_tex`). Dat plaatje wordt hier de vloer, en de meubels
## (de rechthoeken in `vast` waar je niet doorheen kunt) worden blokken met hetzelfde
## plaatje als bovenkant. Daar zetten we muren omheen, jou als poppetje erin en een
## camera achter je. Zo krijgen alle 21 verdiepingen meteen een 3D-versie.
##
## Dit is een eigen SubViewport met een eigen 3D-wereld (own_world_3d), dus de
## stad buiten heeft er geen last van. binnen_2d laat hem zien in een SubViewportContainer.

const S := 1.0 / 14.0           ## pixels -> meters (zelfde als buiten)
const RW := Spel.RW
const RH := Spel.RH
const MUUR_HOOG := 64.0         ## pixels
const MUUR_DIK := 14.0

var spel: Spel
var _vorige_kloop := 0.0
var _zwaai := 0.0
var wereld_3d: Node3D           ## voor het poppetje-model (wereld_3d._poppetje_mesh)
var vloer_tex: Texture2D        ## de kamer van bovenaf, getekend door binnen_2d

var camera: Camera3D
var _kamer: Node3D              ## alle vaste dingen van deze verdieping (wordt opnieuw gebouwd)
var _speler: MeshInstance3D
var _gevangenen: Array[MeshInstance3D] = []
var _sleutel := ""              ## welke kamer/verdieping nu gebouwd is
var _pop_sleutel := ""
var _tex_mat: StandardMaterial3D
var _kleur_mat: StandardMaterial3D
var _cam_hoek := 0.0


func _ready() -> void:
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	msaa_3d = Viewport.MSAA_DISABLED
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#10161f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#fff1dc")
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Een lamp aan het plafond (schuin, zodat meubels een schaduw geven)
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = Vector3(-62, -30, 0)
	lamp.light_energy = 0.6
	lamp.light_color = Color("#fff4e2")
	lamp.shadow_enabled = true
	lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	lamp.directional_shadow_max_distance = 45
	add_child(lamp)
	camera = Camera3D.new()
	camera.fov = 65
	camera.near = 0.1
	add_child(camera)
	_tex_mat = StandardMaterial3D.new()
	_tex_mat.roughness = 0.9
	_tex_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_tex_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_kleur_mat = StandardMaterial3D.new()
	_kleur_mat.vertex_color_use_as_albedo = true
	_kleur_mat.vertex_color_is_srgb = true
	_kleur_mat.roughness = 0.85
	_kleur_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_speler = MeshInstance3D.new()
	add_child(_speler)


## Wordt elk beeldje aangeroepen door binnen_2d zolang je binnen bent in 3D.
func werk_bij(delta: float) -> void:
	_tex_mat.albedo_texture = vloer_tex
	var sleutel := "%s %d %s" % [spel.kamer, spel.vd, spel.gevangenis != null and spel.gevangenis.open]
	if sleutel != _sleutel:
		_sleutel = sleutel
		_bouw_kamer()
		_cam_hoek = spel.khoek
		_zet_camera(1.0)
	# Jij als poppetje (ander model als je je omkleedt)
	var o: Dictionary = spel.outfit
	var ps := "%s %s %s" % [o.shirt, o.pants, o.hair]
	if ps != _pop_sleutel:
		_pop_sleutel = ps
		wereld_3d.maak_pop(_speler, Color(o.shirt), Color(o.pants), Color(o.hair))
	_speler.position = _p3(spel.kpos, absf(sin(spel.kloop * 0.12)) * 1.5)
	# Benen en armen zwaaien als je loopt
	var loopt: bool = spel.kloop != _vorige_kloop
	_vorige_kloop = spel.kloop
	_zwaai = move_toward(_zwaai, (1.0 if spel.in_turbo else 0.6) if loopt else 0.0, 0.12)
	wereld_3d.zwaai_pop(_speler, spel.kloop * 0.12, _zwaai)
	_speler.rotation.y = -spel.khoek
	_werk_gevangenen_bij()
	_zet_camera(1.0 - pow(0.85, delta * 60))


func _p3(p: Vector2, h := 0.0) -> Vector3:
	return Vector3(p.x * S, h * S, p.y * S)


## Camera achter je, op ooghoogte-plus; hij blijft binnen de muren.
func _zet_camera(volg: float) -> void:
	_cam_hoek += wrapf(spel.khoek - _cam_hoek, -PI, PI) * volg
	var dir := Vector2.from_angle(_cam_hoek)
	var plek := spel.kpos - dir * 85.0
	plek.x = clampf(plek.x, MUUR_DIK + 8, RW - MUUR_DIK - 8)
	plek.y = clampf(plek.y, MUUR_DIK + 8, RH - MUUR_DIK - 8)
	var doel := _p3(plek, 58)
	camera.position = doel if volg >= 1.0 else camera.position.lerp(doel, volg)
	camera.look_at(_p3(spel.kpos + dir * 40.0, 14))


## Projecteert een plek in de kamer naar het scherm (voor de tekst "E: ...").
func naar_scherm(p: Vector2, h: float) -> Vector2:
	return camera.unproject_position(_p3(p, h))


func is_voor_camera(p: Vector2) -> bool:
	return not camera.is_position_behind(_p3(p, 20))


# ------------------------------------------------------------------ de kamer bouwen

func _bouw_kamer() -> void:
	if _kamer != null:
		_kamer.queue_free()
	_kamer = Node3D.new()
	add_child(_kamer)
	var r: Dictionary = spel.kamers[spel.kamer]
	var fl: Dictionary = spel.verdieping()
	var slot: bool = r.get("op_slot", false)
	var muur := Color(r.muur)

	# Vloer + meubels: met het plaatje erop. Meubels met een eigen model (koelkast,
	# kledingkast, tv) komen in de effen-kleur-mesh `kl`.
	var tex := SurfaceTool.new()
	tex.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kl := SurfaceTool.new()
	kl.begin(Mesh.PRIMITIVE_TRIANGLES)
	_vlak(tex, Rect2(0, 0, RW, RH), 0.0)
	var details: Dictionary = DETAILS.get("%s %d" % [spel.kamer, spel.vd], {})
	for i in fl.vast.size():
		if details.has(i):
			_detail(kl, fl.vast[i], _hoogte_van(fl.vast[i], i), details[i][0], Color(details[i][1]))
		else:
			_meubel(tex, fl.vast[i], _hoogte_van(fl.vast[i], i))
	if not slot and not r.get("geen_trap", false):
		_trap(tex, Spel.TRAP)
	var mi := MeshInstance3D.new()
	mi.mesh = tex.commit()
	mi.material_override = _tex_mat
	_kamer.add_child(mi)

	# Muren (effen kleur) met de uitgang onderin
	_doos(kl, Rect2(-MUUR_DIK, -MUUR_DIK, RW + 2 * MUUR_DIK, MUUR_DIK * 2), MUUR_HOOG, muur)
	_doos(kl, Rect2(-MUUR_DIK, 0, MUUR_DIK * 2, RH), MUUR_HOOG, muur)
	_doos(kl, Rect2(RW - MUUR_DIK, 0, MUUR_DIK * 2, RH), MUUR_HOOG, muur)
	var onder := Rect2(-MUUR_DIK, RH - MUUR_DIK, RW + 2 * MUUR_DIK, MUUR_DIK * 2)
	if not slot and spel.vd == 0:
		# Uitgang: een gat in het midden, met een deurpost
		_doos(kl, Rect2(onder.position, Vector2(RW / 2 - 40 + MUUR_DIK, onder.size.y)), MUUR_HOOG, muur)
		_doos(kl, Rect2(RW / 2 + 40, onder.position.y, RW / 2 - 40 + MUUR_DIK, onder.size.y), MUUR_HOOG, muur)
		_doos(kl, Rect2(RW / 2 - 40, onder.position.y, 80, onder.size.y), 14, muur.darkened(0.2), MUUR_HOOG - 14)
		_doos(kl, Rect2(RW / 2 - 40, RH + MUUR_DIK, 80, 60), 1, Color("#7dff8a"))  # mat voor de deur
	else:
		_doos(kl, onder, MUUR_HOOG, muur)
	# Tralies van de cel (in het midden open als je vrij bent)
	if slot and spel.vd == 0:
		var open: bool = spel.gevangenis != null and spel.gevangenis.open
		for x in range(20, int(RW), 22):
			if open and x > RW / 2 - 60 and x < RW / 2 + 60:
				continue
			_doos(kl, Rect2(x, RH - 34, 6, 6), MUUR_HOOG - 10, Color("#d1d5db"))
		_doos(kl, Rect2(14, RH - 36, RW - 28, 10), 6, Color("#9ca3af"), MUUR_HOOG - 16)
	if spel.kamer == "terminal" and spel.vd == 1:
		_maak_gates(kl)
	elif spel.kamer == "terminal" and spel.vd == 2:
		_maak_vliegtuigdeur(kl)
	var muren := MeshInstance3D.new()
	muren.mesh = kl.commit()
	muren.material_override = _kleur_mat
	_kamer.add_child(muren)


## Een bord tegen een muur met tekst. `richting` = de kant waar je het bord van voren ziet.
func _muurbord(tekst: String, kleur: Color, plek: Vector3, richting: float, grootte := 40) -> void:
	var l := Label3D.new()
	l.text = tekst
	l.font_size = grootte
	l.outline_size = 8
	l.modulate = kleur
	l.pixel_size = 0.006
	l.position = plek
	l.rotation.y = richting
	_kamer.add_child(l)


## De gang met gates: in de achtermuur bij elke gate een poort met een bord erboven.
func _maak_gates(kl: SurfaceTool) -> void:
	for g in 3:
		var gx: float = Spel.GATE_X[g]
		var mijn: bool = g + 1 == spel.mijn_gate()
		var y := MUUR_DIK
		_doos(kl, Rect2(gx - 26, y, 52, 2), 46, Color("#111827"))                 # de opening (donker)
		_doos(kl, Rect2(gx - 20, y + 1, 40, 2), 6, Color("#2f80ed"), 4)           # loopband in de poort
		for x in [gx - 32, gx + 26]:
			_doos(kl, Rect2(x, y, 6, 6), 50, Color("#9ca3af"))                   # deurposten
		_doos(kl, Rect2(gx - 32, y, 64, 6), 4, Color("#9ca3af"), 46)               # bovenkant
		var bordkleur := Color("#27ae60") if mijn else Color("#2f80ed")
		_doos(kl, Rect2(gx - 44, y, 88, 3), 14, bordkleur, 49)                    # bord boven de poort
		_muurbord("GATE %d" % (g + 1), Color.WHITE, _p3(Vector2(gx, y + 4), 59), 0.0, 44)
		_muurbord(Stad.LANDEN[g].naam, Color("#ffd23f"), _p3(Vector2(gx, y + 4), 52), 0.0, 26)


## Het eind van de slurf: de romp van het vliegtuig met een open deur, rechtop in de muur.
func _maak_vliegtuigdeur(kl: SurfaceTool) -> void:
	var x := RW - MUUR_DIK - 2
	_doos(kl, Rect2(x, 150, 2, 122), MUUR_HOOG, Color("#eef2f7"))                 # witte romp
	_doos(kl, Rect2(x - 1, 160, 2, 102), 6, Color("#2f80ed"), 30)                  # blauwe streep
	_doos(kl, Rect2(x - 2, 186, 2, 48), 50, Color("#1f2937"))                      # de open deur (donker)
	_doos(kl, Rect2(x - 3, 182, 3, 4), 54, Color("#d1d5db"))                       # deurpost
	_doos(kl, Rect2(x - 3, 234, 3, 4), 54, Color("#d1d5db"))
	_doos(kl, Rect2(x - 3, 182, 3, 56), 4, Color("#d1d5db"), 50)                   # bovenkant
	_doos(kl, Rect2(x - 26, 186, 24, 48), 1, Color("#2f80ed"))                     # mat voor de deur
	_muurbord("INSTAPPEN", Color.WHITE, _p3(Vector2(x - 4, 210), 58), -PI / 2, 34)


## Echte hoogte (in pixels) van elk meubel, in dezelfde volgorde als `vast` in spel_binnen.gd.
## Ter vergelijking: je poppetje is ~36 hoog, de muur 64. Pas gerust aan!
const HOOGTES := {
	"home 0": [60, 22, 16, 13, 12],          # koelkast, aanrecht, bank, salontafel, tv-meubel
	"home 1": [14, 60, 64, 56, 14, 20],      # bed, kledingkast, tussenmuur, douche, wc, wastafel
	"home 2": [40, 16, 20, 24],              # kluis, spelcomputer, oude dozen, telescoop
	"shop 0": [20, 24, 22],                  # boodschappen, snackbar, kassa
	"shop 1": [40, 40, 40, 40],              # schappen met gadgets
	"shop 2": [36, 36, 36],                  # helmen, vesten, parachutes
	"cell 0": [12, 14, 18],                  # bed, wc, tafel
	"cell 1": [40, 10, 10, 60],              # stang, bankjes, wachttoren
	"islecell 0": [12, 48, 18],              # brits, raam, eettafel
	"islecell 1": [26, 26, 22],              # twee doelen, water
	"escape 0": [60, 20],                    # wachttoren, kist
	"villa 0": [20, 40, 16, 26],             # bureau, kluis, leren bank, bar
	"villa 1": [16, 2],                      # groot bed, zwembad (rand)
	"rhome 0": [14, 60, 16, 12],             # bed, koelkast, bank, tv-meubel
	"rhome 1": [48, 50, 40, 12],             # arcadekasten, basket, darts, zitzakken
	"rhome 2": [22, 8, 26],                  # barbecue, ligbedden, telescoop
	"burgle 0": [14, 26, 20, 60],            # bed, dressoir, bureau, kast
	"gym 0": [18, 22, 44, 30, 14],           # loopbanden, gewichten, bokszak, water, bank
	"rcshop 0": [24, 46, 46],                # toonbank, vitrines
	"bank 0": [30, 56],                      # loketten, kluis
	"bank 1": [30, 30],                      # rekken met goud
	"fastfood 0": [26, 40, 8, 14, 14, 14, 14],  # toonbank, ijsmachine, ballenbak, vier tafels
	"winkelcentrum 0": [64, 14, 10, 10, 30, 30],  # winkelpuien, fontein, bankjes, planten
	"terminal 1": [64, 10, 10, 10],               # tussenmuur, wachtbankjes
	"terminal 2": [64, 64],                       # de wanden van de slurf
}


## Meubels met een eigen 3D-model: nummer in `vast` -> [soort, kleur].
const DETAILS := {
	"home 0": {0: ["koelkast", "#e9eef2"], 4: ["tv", "#3ff2ff"]},
	"home 1": {1: ["kast", "#a0703f"]},
	"rhome 0": {1: ["koelkast", "#e9eef2"], 3: ["tv", "#ff3fd8"]},
	"burgle 0": {3: ["kast", "#3a3a4a"]},
	"home 2": {0: ["kluis", "#6b7280"], 1: ["spel", "#ff3fd8"]},
	"villa 0": {1: ["kluis", "#4b5563"]},
	"bank 0": {1: ["kluis", "#6b7280"]},
	"winkelcentrum 0": {0: ["winkels", "#e5e7eb"]},
}


## Hoe hoog is meubel nummer i? Uit de tabel, anders een vuistregel:
## lange dunne dingen zijn tussenmuren, de rest tafelhoogte tot kasthoogte.
func _hoogte_van(r: Rect2, i: int) -> float:
	var lijst: Array = HOOGTES.get("%s %d" % [spel.kamer, spel.vd], [])
	if i < lijst.size():
		return lijst[i]
	var dun := minf(r.size.x, r.size.y)
	var lang := maxf(r.size.x, r.size.y)
	if dun <= 18 and lang >= 100:
		return MUUR_HOOG
	return clampf(dun * 0.35, 8, 26)


## Een vlak op hoogte h met het plaatje erop (UV = plek op de kaart van bovenaf).
func _vlak(st: SurfaceTool, r: Rect2, h: float) -> void:
	var a := r.position
	var b := Vector2(r.end.x, r.position.y)
	var c := r.end
	var d := Vector2(r.position.x, r.end.y)
	st.set_normal(Vector3.UP)
	for p in [a, b, c, a, c, d]:
		st.set_uv(Vector2(p.x / RW, p.y / RH))
		st.add_vertex(_p3(p, h))


## Een meubel: de bovenkant toont het plaatje, de zijkanten de kleur net binnen de rand
## (de rand zelf is een donker lijntje in de tekening, dat zou te somber worden).
func _meubel(st: SurfaceTool, r: Rect2, h: float) -> void:
	_vlak(st, r, h)
	var binnen := r.grow(-minf(7, minf(r.size.x, r.size.y) * 0.3))
	var hoeken := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var p: Vector2 = hoeken[i]
		var q: Vector2 = hoeken[(i + 1) % 4]
		var uv_p := Vector2(clampf(p.x, binnen.position.x, binnen.end.x), clampf(p.y, binnen.position.y, binnen.end.y))
		var uv_q := Vector2(clampf(q.x, binnen.position.x, binnen.end.x), clampf(q.y, binnen.position.y, binnen.end.y))
		st.set_normal(_naar_buiten(p, q))
		for v in [[p, 0.0, uv_p], [q, h, uv_q], [q, 0.0, uv_q], [p, 0.0, uv_p], [p, h, uv_p], [q, h, uv_q]]:
			st.set_uv(Vector2(v[2].x / RW, v[2].y / RH))
			st.add_vertex(_p3(v[0], v[1]))


## Een meubel met een eigen model. De voorkant is de kant die van de dichtstbijzijnde muur af wijst.
func _detail(st: SurfaceTool, r: Rect2, h: float, soort: String, kleur: Color) -> void:
	var muren := {Vector2.RIGHT: r.position.x, Vector2.LEFT: RW - r.end.x, Vector2.DOWN: r.position.y, Vector2.UP: RH - r.end.y}
	var n: Vector2 = Vector2.DOWN
	for richting in muren:
		if muren[richting] < muren[n]:
			n = richting
	var t := Vector2(-n.y, n.x)
	var diepte := absf(n.x) * r.size.x + absf(n.y) * r.size.y
	var breed := absf(t.x) * r.size.x + absf(t.y) * r.size.y
	var voor := r.get_center() + n * diepte / 2  # midden van de voorkant
	match soort:
		"koelkast":
			# Smal en hoog, in de hoek; de rest van de plek wordt aanrecht
			var kb := minf(56.0, breed)
			var hoek_kant := 1.0 if _bij_muur(voor + t * breed / 2) < _bij_muur(voor - t * breed / 2) else -1.0
			var km := voor + t * hoek_kant * (breed - kb) / 2  # midden voorkant koelkast
			_plaat(st, km, -n, t, 0, kb, diepte, 0, h, kleur)
			_plaat(st, km, n, t, 0, kb + 0.5, 0.6, 0, 3, Color("#6b7280"))                         # plint
			_plaat(st, km, n, t, 0, kb + 0.5, 0.8, h * 0.64, h * 0.64 + 1.5, Color("#8a949e"))     # naad tussen de deuren
			_plaat(st, km, n, t, -hoek_kant * kb * 0.34, 3, 3, h * 0.72, h * 0.92, Color("#b8c0c8"))  # greep vriesvak
			_plaat(st, km, n, t, -hoek_kant * kb * 0.34, 3, 3, h * 0.3, h * 0.56, Color("#b8c0c8"))   # greep koelvak
			if breed - kb > 4:
				var ab := breed - kb
				var am := voor - t * hoek_kant * kb / 2
				var hout := Color("#b0805a")
				_plaat(st, am, -n, t, 0, ab, diepte, 0, 20, hout)
				_plaat(st, am, -n, t, 0, ab, diepte, 20, 22, Color("#d8d2c8"))                       # werkblad
				_plaat(st, am, n, t, 0, 1.2, 0.8, 3, 18, hout.darkened(0.35))                        # naad tussen de deurtjes
		"kast":
			_doos(st, r, h, kleur)
			_plaat(st, voor, n, t, 0, breed + 0.5, 0.6, 0, 4, kleur.darkened(0.35))                    # plint
			_plaat(st, voor, n, t, 0, breed + 2, 1.5, h - 3, h, kleur.lightened(0.15))                 # rand bovenop
			_plaat(st, voor, n, t, 0, 1.5, 0.8, 4, h - 3, kleur.darkened(0.45))                        # naad tussen de deuren
			for kant in [-1.0, 1.0]:
				_plaat(st, voor, n, t, kant * 5, 2.5, 2.5, h * 0.45, h * 0.6, Color("#e8c070"))      # knopjes
		"kluis":
			_doos(st, r, h, kleur)
			var deur := kleur.darkened(0.25)
			var goud := Color("#ffd23f")
			_plaat(st, voor, n, t, 0, breed - 8, 1.5, 4, h - 4, deur)                              # zware deur
			for k in [-1.0, 1.0]:
				_plaat(st, voor, n, t, -(breed / 2 - 6), 2, 2.5, h * 0.5 + k * h * 0.28 - 2, h * 0.5 + k * h * 0.28 + 2, kleur.lightened(0.2))  # scharnieren
			var knop := maxf(9.0, h * 0.28)  # grotere kluis, grotere knop
			_plaat(st, voor + n * 1.5, n, t, 0, knop, 2, h * 0.55 - knop / 2, h * 0.55 + knop / 2, goud)  # draaiknop
			_plaat(st, voor + n * 3.5, n, t, 0, knop / 3, 1.2, h * 0.55 - knop / 6, h * 0.55 + knop / 6, goud.darkened(0.4))  # midden van de knop
			if knop > 12:  # spaken van het grote wiel
				_plaat(st, voor + n * 3.5, n, t, 0, knop * 1.5, 1, h * 0.55 - 1, h * 0.55 + 1, goud)
				_plaat(st, voor + n * 3.5, n, t, 0, 2, 1, h * 0.55 - knop * 0.75, h * 0.55 + knop * 0.75, goud)
			_plaat(st, voor + n * 1.5, n, t, breed * 0.25, 2, 4, h * 0.3, h * 0.45, Color("#d1d5db"))  # hendel
		"winkels":
			# Drie winkelpuien: deur, twee ramen, een gekleurde luifel en een naambord
			_doos(st, r, h, kleur)
			for w in [[120.0, "#d9a441"], [320.0, "#1e3a5f"], [520.0, "#e8412c"]]:
				var langs: float = (w[0] - r.get_center().x) * t.x
				var kl := Color(w[1])
				_plaat(st, voor, n, t, langs, 40, 1, 0, 38, Color("#2b2f36"))            # deur
				for kant in [-1.0, 1.0]:
					_plaat(st, voor, n, t, langs + kant * 55, 44, 1, 10, 34, Color("#bfe3fa"))  # ramen
				_plaat(st, voor, n, t, langs, 180, 10, 40, 43, kl)                    # luifel
				_plaat(st, voor, n, t, langs, 150, 1.5, 46, 58, kl.darkened(0.2))      # naambord
		"tv", "spel":
			# Vloerkleed over de hele plek, met een randje
			var rug := Color("#7a5a8a") if soort == "tv" else Color("#3a5a7a")
			_doos(st, r, 0.5, rug.darkened(0.25))
			_doos(st, r.grow(-5), 0.7, rug)
			# Een kort meubel tegen de muur
			var mb := breed * 0.7
			var md := minf(diepte, 34.0)
			var rug_mid := r.get_center() - n * diepte / 2  # midden van de achterkant (bij de muur)
			var mvoor := rug_mid + n * md                    # midden van de voorkant van het meubel
			var meubel := Color("#6b4a32")
			_plaat(st, mvoor, -n, t, 0, mb, md, 0, h, meubel)
			for k in [-1.0, 0.0, 1.0]:  # laatjes
				_plaat(st, mvoor, n, t, k * mb * 0.3, mb * 0.27, 0.6, 2.5, h - 2.5, meubel.lightened(0.12))
			var achter := rug_mid + n * 10  # het scherm staat achteraan op het meubel
			_plaat(st, achter, n, t, 0, 14, 8, h, h + 4, Color("#1d1d26"))                             # voetje
			_plaat(st, achter, n, t, 0, mb * 0.95, 4, h + 4, h + 42, Color("#1d1d26"))                 # scherm
			_plaat(st, achter + n * 4, n, t, 0, mb * 0.95 - 5, 0.8, h + 7, h + 39, kleur.darkened(0.15))  # beeld
			if soort == "spel":
				# De spelconsole vooraan op het meubel, met gekleurde knopjes
				var c := rug_mid + n * (md - 15)
				_plaat(st, c, n, t, 0, 30, 14, h, h + 6, Color("#2b2b3a"))
				var cv := c + n * 14
				_plaat(st, cv, n, t, -6, 3.5, 0.8, h + 1.5, h + 4.5, Color("#ffe23f"))
				_plaat(st, cv, n, t, 6, 3.5, 0.8, h + 1.5, h + 4.5, Color("#3ff2ff"))


## Hoe ver is een plek van de dichtstbijzijnde muur?
func _bij_muur(p: Vector2) -> float:
	return minf(minf(p.x, RW - p.x), minf(p.y, RH - p.y))


## Een plaatje of blokje tegen een vlak: `mid` = plek op het vlak, n = naar voren, t = opzij.
## `langs` schuift opzij, `diep` = hoe ver het naar voren uitsteekt, van..tot = hoogte.
func _plaat(st: SurfaceTool, mid: Vector2, n: Vector2, t: Vector2, langs: float, breed: float, diep: float, van: float, tot: float, kleur: Color) -> void:
	var midden := mid + t * langs + n * diep / 2
	var maat := Vector2(absf(t.x) * breed + absf(n.x) * diep, absf(t.y) * breed + absf(n.y) * diep)
	_doos(st, Rect2(midden - maat / 2, maat), tot - van, kleur, van)


## De normaal van een zijkant van p naar q (hoeken met de klok mee, van bovenaf gezien).
func _naar_buiten(p: Vector2, q: Vector2) -> Vector3:
	var d := (q - p).normalized()
	return Vector3(d.y, 0, -d.x)


## De trap: treden die oplopen naar de muur.
func _trap(st: SurfaceTool, r: Rect2) -> void:
	var treden := 6
	var diep := r.size.y / treden
	for k in treden:
		var tree := Rect2(r.position.x, r.end.y - (k + 1) * diep, r.size.x, diep)
		_meubel(st, tree, 6.0 + k * 8.0)


## Een doos met één kleur (muren, tralies). `vanaf` = hoogte van de onderkant.
func _doos(st: SurfaceTool, r: Rect2, h: float, kleur: Color, vanaf := 0.0) -> void:
	st.set_color(kleur)
	var y0 := vanaf
	var y1 := vanaf + h
	var hoeken := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	st.set_normal(Vector3.UP)
	for p in [hoeken[0], hoeken[1], hoeken[2], hoeken[0], hoeken[2], hoeken[3]]:
		st.add_vertex(_p3(p, y1))
	for i in 4:
		var p: Vector2 = hoeken[i]
		var q: Vector2 = hoeken[(i + 1) % 4]
		st.set_normal(_naar_buiten(p, q))
		for v in [[p, y0], [q, y1], [q, y0], [p, y0], [p, y1], [q, y1]]:
			st.add_vertex(_p3(v[0], v[1]))


## Medegevangenen op de binnenplaats, als poppetjes.
func _werk_gevangenen_bij() -> void:
	var tonen: bool = spel.vd == 1 and spel.kamers[spel.kamer].get("op_slot", false) and spel.gevangenis != null
	var lijst: Array = spel.gevangenen if tonen else []
	while _gevangenen.size() < lijst.size():
		var m := MeshInstance3D.new()
		add_child(m)
		_gevangenen.append(m)
	for i in _gevangenen.size():
		var m := _gevangenen[i]
		m.visible = i < lijst.size()
		if not m.visible:
			continue
		var g: Dictionary = lijst[i]
		if m.mesh == null:
			m.mesh = wereld_3d._poppetje_mesh(Color(g.kleur), Color("#2b2b3a"), Color("#3a2a1a"))
		m.position = _p3(Vector2(g.x, g.y))
		m.rotation.y = -g.a
