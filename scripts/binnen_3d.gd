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
		_speler.mesh = wereld_3d._poppetje_mesh(Color(o.shirt), Color(o.pants), Color(o.hair))
	_speler.position = _p3(spel.kpos, absf(sin(spel.kloop * 0.12)) * 1.5)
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

	# Vloer + meubels: met het plaatje erop
	var tex := SurfaceTool.new()
	tex.begin(Mesh.PRIMITIVE_TRIANGLES)
	_vlak(tex, Rect2(0, 0, RW, RH), 0.0)
	for blok: Rect2 in fl.vast:
		_meubel(tex, blok, _hoogte_van(blok))
	if not slot and not r.get("geen_trap", false):
		_trap(tex, Spel.TRAP)
	var mi := MeshInstance3D.new()
	mi.mesh = tex.commit()
	mi.material_override = _tex_mat
	_kamer.add_child(mi)

	# Muren (effen kleur) met de uitgang onderin
	var kl := SurfaceTool.new()
	kl.begin(Mesh.PRIMITIVE_TRIANGLES)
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
	var muren := MeshInstance3D.new()
	muren.mesh = kl.commit()
	muren.material_override = _kleur_mat
	_kamer.add_child(muren)


## Hoe hoog is een meubel? Lange dunne dingen zijn tussenmuren, de rest tafelhoogte tot kasthoogte.
func _hoogte_van(r: Rect2) -> float:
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
