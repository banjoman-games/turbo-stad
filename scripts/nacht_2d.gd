extends Node
## De nacht in 2D: het scherm wordt donkerblauw, behalve waar licht is
## (lantaarnpalen, koplampen, jijzelf, belangrijke gebouwen).
##
## Hoe werkt het?
## 1. In een kleine SubViewport (een kwart van de schermgrootte) tekenen we alle lichtjes
##    als witte vlekken op een zwarte achtergrond: de "lichtkaart".
## 2. Een shader op een ColorRect over het hele scherm kijkt in die lichtkaart:
##    waar het wit is, laat hij de stad zien; waar het zwart is, wordt het donker.
## 3. Daarbovenop tekenen we nog de gele lampjes en verlichte ramen.

var spel: Spel
var camera: Camera2D

var _lichtkaart: SubViewport
var _lichten: Node2D
var _donker: ColorRect
var _laag_donker: CanvasLayer
var _laag_lampen: CanvasLayer
var _lampen: Node2D
var _vlek: Texture2D

const SCHAAL := 4  ## de lichtkaart is 4 keer zo klein als het scherm (lichtvlekken zijn toch wazig)

const SHADER := """
shader_type canvas_item;
uniform sampler2D licht : filter_linear;
uniform float donker = 0.0;
void fragment() {
	float l = clamp(texture(licht, SCREEN_UV).r, 0.0, 1.0);
	COLOR = vec4(8.0 / 255.0, 12.0 / 255.0, 40.0 / 255.0, 0.72 * donker * (1.0 - l));
}
"""


func _ready() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	_vlek = tex

	_lichtkaart = SubViewport.new()
	_lichtkaart.transparent_bg = false
	_lichtkaart.disable_3d = true
	_lichtkaart.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_lichtkaart)
	var zwart := ColorRect.new()
	zwart.color = Color.BLACK
	zwart.size = Vector2(4000, 4000)
	_lichtkaart.add_child(zwart)
	_lichten = Node2D.new()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lichten.material = mat
	_lichtkaart.add_child(_lichten)
	_lichten.draw.connect(_teken_lichten)

	_laag_donker = CanvasLayer.new()
	_laag_donker.layer = 1
	add_child(_laag_donker)
	_donker = ColorRect.new()
	_donker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_donker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = SHADER
	sm.set_shader_parameter("licht", _lichtkaart.get_texture())
	_donker.material = sm
	_laag_donker.add_child(_donker)

	_laag_lampen = CanvasLayer.new()
	_laag_lampen.layer = 2
	_laag_lampen.follow_viewport_enabled = true
	add_child(_laag_lampen)
	_lampen = Node2D.new()
	_laag_lampen.add_child(_lampen)
	_lampen.draw.connect(_teken_lampen)


func zet_zichtbaar(aan: bool) -> void:
	_laag_donker.visible = aan
	_laag_lampen.visible = aan
	set_process(aan)


func _process(_delta: float) -> void:
	var dk := spel.donker()
	var aan := dk > 0 and spel.kamer == ""
	_laag_donker.visible = aan
	_laag_lampen.visible = aan
	_lichtkaart.render_target_update_mode = SubViewport.UPDATE_ALWAYS if aan else SubViewport.UPDATE_DISABLED
	if not aan:
		return
	var scherm := get_viewport().get_visible_rect().size
	_lichtkaart.size = Vector2i(maxi(1, int(scherm.x / SCHAAL)), maxi(1, int(scherm.y / SCHAAL)))
	_donker.material.set_shader_parameter("donker", dk)
	_lichten.queue_redraw()
	_lampen.queue_redraw()


## Van een plek in de stad naar een plek op de (kleine) lichtkaart.
func _scherm(p: Vector2) -> Vector2:
	var scherm := get_viewport().get_visible_rect().size
	return ((p - camera.get_screen_center_position()) * camera.zoom + scherm / 2) / SCHAAL


func _gloed(p: Vector2, r: float, a := 1.0) -> void:
	var s := _scherm(p)
	var rr := r * camera.zoom.x / SCHAAL
	_lichten.draw_texture_rect(_vlek, Rect2(s - Vector2(rr, rr), Vector2(rr, rr) * 2), false, Color(1, 1, 1, a))


func _kegel(p: Vector2, hoek: float, lengte: float, breedte: float, a: float) -> void:
	var s := _scherm(p)
	var l := lengte * camera.zoom.x / SCHAAL
	var pts := PackedVector2Array([s, s + Vector2.from_angle(hoek - breedte) * l, s + Vector2.from_angle(hoek + breedte) * l])
	_lichten.draw_polygon(pts, PackedColorArray([Color(1, 1, 1, a), Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))


func _zicht() -> Rect2:
	var scherm := get_viewport().get_visible_rect().size / camera.zoom
	return Rect2(camera.get_screen_center_position() - scherm / 2, scherm)


func _teken_lichten() -> void:
	var z := _zicht().grow(120)
	for p in _lamp_plekken(z):
		_gloed(p, 110, 0.85)
	if not spel.te_voet:
		_kegel(spel.pos + Vector2.from_angle(spel.hoek) * 16, spel.hoek, 230, 0.38, 1.0)
	_gloed(spel.pos, 70 if spel.te_voet else 50, 0.9)
	if spel.mijn_auto != null:
		_gloed(spel.mijn_auto.pos, 40, 0.6)
	for c in spel.autos:
		var p := Vector2(c.x, c.y)
		if z.has_point(p):
			_kegel(p + Vector2.from_angle(c.a) * 16, c.a, 150, 0.35, 0.8)
	for c in spel.politie:
		var p := Vector2(c.x, c.y)
		if z.has_point(p):
			_kegel(p + Vector2.from_angle(c.a) * 16, c.a, 150, 0.35, 0.8)
			_gloed(p, 60, 0.7)
	if spel.heeft_doel:
		_gloed(spel.doel, 70, 0.9)
	for p in ([Spel.WINKEL, Spel.ZIEKENHUIS, Spel.GARAGE, Spel.THUIS] if Spel.thuisland() else [Spel.WINKEL, Spel.ZIEKENHUIS]):
		_gloed(p, 65, 0.8)
	for d in spel.deuren():  # lampjes naast de deuren
		if z.has_point(d.pos):
			_gloed(d.pos + d.uit * 14, 34, 0.6)
	if Spel.thuisland():
		_gloed(Spel.GEVANGENIS_DEUR, 90, 0.8)
	for st in spel.stations:
		_gloed(st.pos, 70, 0.8)
	if spel.politie_vliegtuig != null:
		_gloed(Vector2(spel.politie_vliegtuig.x, spel.politie_vliegtuig.y), 80, 0.8)


func _lamp_plekken(z: Rect2) -> Array[Vector2]:
	var T := Stad.T
	var uit: Array[Vector2] = []
	var x0 := maxi(0, floori(z.position.x / T))
	var y0 := maxi(0, floori(z.position.y / T))
	var x1 := mini(Stad.NX - 1, floori(z.end.x / T))
	var y1 := mini(Stad.NY - 1, floori(z.end.y / T))
	for y in range(y0, y1 + 1):
		var b := y % 8
		if b != 2 and b != 7:
			continue
		for x in range(x0, x1 + 1):
			var a := x % 8
			if a == 2 or a == 7:
				uit.append(Vector2(x * T + (10 if a == 2 else T - 10), y * T + (10 if b == 2 else T - 10)))
	return uit


func _teken_lampen() -> void:
	var dk := spel.donker()
	var z := _zicht().grow(60)
	for p in _lamp_plekken(z):
		_lampen.draw_circle(p, 40, Color(1, 0.86, 0.47, 0.18 * dk))
		_lampen.draw_circle(p, 4, Color("#fff3c0"))
	var s := 4 * Stad.T
	var raam := Color(1, 0.84, 0.43, 0.55 * dk)
	for b in spel.stad.blokken:
		if b.park or b.circuit:
			continue
		var bx: float = b.x0 * Stad.T
		var by: float = b.y0 * Stad.T
		if not z.intersects(Rect2(bx, by, s, s)):
			continue
		for k in 6:
			var ac: Array = b.ac[k % b.ac.size()] if b.ac.size() > 0 else [0.3, 0.6]
			var r := fmod(ac[0] * 7 + k * 3, 1.0)
			var q := fmod(ac[1] * 5 + k * 7, 1.0)
			_lampen.draw_rect(Rect2(bx + 14 + r * (s - 40), by + 14 + q * (s - 40), 12, 8), raam)
