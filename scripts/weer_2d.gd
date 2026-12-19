extends CanvasLayer
## Het weer in 2D: regenstrepen, spetters op de grond en een grijze waas bij mist.
## Alles wordt in schermcoördinaten getekend (het waait dus "over het scherm").
## In 3D staat dit uit, daar doet wereld_3d het weer.

var spel: Spel

var _waas: ColorRect
var _flits: ColorRect  ## witte flits van de bliksem
var _tekenaar: Node2D
var _druppels := PackedVector2Array()  ## plekken van de regenstrepen (op het scherm)
var _spetters: Array[Vector3] = []     ## x, y, leeftijd van de spetters
const MAX_DRUPPELS := 260
const VAL := Vector2(140, 900)          ## hoe snel en schuin de regen valt (pixels per seconde)


func _ready() -> void:
	layer = 1
	_waas = ColorRect.new()
	_waas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_waas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_waas)
	_flits = ColorRect.new()
	_flits.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flits.color = Color(0.9, 0.93, 1.0, 0)
	add_child(_flits)
	_tekenaar = Node2D.new()
	_tekenaar.draw.connect(_teken)
	add_child(_tekenaar)
	var maat := Vector2(1920, 1080)
	for i in MAX_DRUPPELS:
		_druppels.append(Vector2(randf() * maat.x, randf() * maat.y))


func zet_zichtbaar(aan: bool) -> void:
	visible = aan
	set_process(aan)


func _process(delta: float) -> void:
	var buiten := spel.kamer == ""
	var dk := spel.donker()
	# Waas: lichtgrijs bij mist, blauwgrijs bij regen ('s nachts donkerder)
	var mist := spel.mist if buiten else 0.0
	var regen := spel.regen if buiten else 0.0
	var kleur := Color(0.78, 0.8, 0.84).lerp(Color(0.25, 0.28, 0.35), dk)
	kleur = kleur.lerp(Color(0.3, 0.34, 0.42), regen / maxf(regen + mist, 0.001))
	kleur.a = 0.55 * mist + 0.18 * regen
	_waas.color = kleur
	_waas.visible = kleur.a > 0.01
	_flits.color.a = (spel.bliksem if buiten else 0.0) * 0.55
	_flits.visible = _flits.color.a > 0.01

	var maat := get_viewport().get_visible_rect().size
	if regen > 0.01:
		for i in _druppels.size():
			var p := _druppels[i] + VAL * delta
			if p.y > maat.y or p.x > maat.x:
				p = Vector2(randf() * (maat.x + 200) - 200, -randf() * 60)
			_druppels[i] = p
		# Nieuwe spetters op willekeurige plekken
		if randf() < regen * 1.5:
			_spetters.append(Vector3(randf() * maat.x, randf() * maat.y, 0.0))
	for i in range(_spetters.size() - 1, -1, -1):
		_spetters[i].z += delta
		if _spetters[i].z > 0.3:
			_spetters.remove_at(i)
	_tekenaar.queue_redraw()


func _teken() -> void:
	var regen := spel.regen if spel.kamer == "" else 0.0
	if regen <= 0.01 and _spetters.is_empty():
		return
	var kleur := Color(0.8, 0.86, 1.0, 0.45)
	var streep := VAL.normalized() * 22.0
	# Alle streepjes in één keer: één tekenopdracht voor de videokaart in plaats van honderden
	var aantal := int(_druppels.size() * regen)
	var lijnen := PackedVector2Array()
	lijnen.resize(aantal * 2)
	for i in aantal:
		lijnen[i * 2] = _druppels[i]
		lijnen[i * 2 + 1] = _druppels[i] + streep
	if aantal > 0:
		_tekenaar.draw_multiline(lijnen, kleur, 1.5)
	for s in _spetters:
		var t := s.z / 0.3
		_tekenaar.draw_arc(Vector2(s.x, s.y), 2.0 + t * 7.0, 0, TAU, 6, Color(0.85, 0.9, 1.0, 0.5 * (1.0 - t)), 1.0)
