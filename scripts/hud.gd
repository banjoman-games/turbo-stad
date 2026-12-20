extends CanvasLayer
## De HUD: geld, klok, je spullen, de opdracht, balkjes (leven, stamina, slaap, auto),
## turbometer, meldingen en knoppen voor menu, telefoon en muziek.
## De opmaak staat in scenes/hud.tscn; open die in de editor om te kijken.

signal menu_knop
signal telefoon_knop
signal muziek_knop

@export var spel: Spel

@onready var geld: Label = %Geld
@onready var klok: Label = %Klok
@onready var spullen: Label = %Spullen
@onready var tijd: Label = %Tijd
@onready var bezorgd: Label = %Bezorgd
@onready var weergave: Label = %Weergave
@onready var opdracht: Label = %Opdracht
@onready var melding: Label = %Melding
@onready var turbo: ProgressBar = %Turbo
@onready var turbo_tekst: Label = %TurboTekst
@onready var hint: Label = %Hint
@onready var minikaart: Control = %Minikaart
@onready var sterren: Control = %Sterren
@onready var gadget: Label = %Gadget
@onready var bust: ProgressBar = %Bust
@onready var gepakt: ColorRect = %Gepakt
@onready var gepakt_titel: Label = %GepaktTitel
@onready var gepakt_tekst: Label = %GepaktTekst
@onready var balken: GridContainer = %Balken
@onready var dj: Label = %DJ
@onready var telefoon_knop_: Button = %TelefoonKnop
@onready var muziek_knop_: Button = %MuziekKnop

var overlay: Control
var _melding_tween: Tween
var _dj_tween: Tween
var _bericht := ""
var _balk := {}
var _sta_label: Label
var _auto_label: Label
var _opdracht_kleur := Color.WHITE


func _ready() -> void:
	layer = 10
	melding.modulate.a = 0
	dj.modulate.a = 0
	minikaart.koppel(spel)
	sterren.spel = spel
	%MenuKnop.pressed.connect(func(): menu_knop.emit())
	telefoon_knop_.pressed.connect(func(): telefoon_knop.emit())
	muziek_knop_.pressed.connect(func(): muziek_knop.emit())
	for b in [["leven", "Leven", "#e8412c"], ["eten", "Stamina", "#ff9f1c"], ["energie", "Slaap", "#5d8cff"], ["auto", "Auto", "#7dff8a"]]:
		var l := Label.new()
		l.text = b[1]
		l.add_theme_font_size_override("font_size", 15)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 5)
		balken.add_child(l)
		var p := ProgressBar.new()
		p.custom_minimum_size = Vector2(140, 14)
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		p.show_percentage = false
		var achter := StyleBoxFlat.new()
		achter.bg_color = Color(0, 0, 0, 0.55)
		achter.set_corner_radius_all(7)
		var vul := StyleBoxFlat.new()
		vul.bg_color = Color(b[2])
		vul.set_corner_radius_all(7)
		p.add_theme_stylebox_override("background", achter)
		p.add_theme_stylebox_override("fill", vul)
		balken.add_child(p)
		_balk[b[0]] = p
		if b[0] == "auto":
			_auto_label = l
		if b[0] == "eten":
			_sta_label = l
	overlay = preload("res://scripts/hud_overlay.gd").new()
	overlay.spel = spel
	add_child(overlay)
	move_child(overlay, 0)


func _process(_delta: float) -> void:
	geld.text = "€ %d" % spel.geld
	klok.text = ("Nacht " if spel.donker() > 0.5 else "Dag ") + spel.klok_tekst() + "  " + spel.weer_icoon()
	spullen.text = ("Kluis: €%d  " % spel.kluis if spel.kluis > 0 else "") + "Tas: %d  Koelkast: %d" % [spel.tas, spel.koelkast]
	tijd.text = "Tijd: %ds" % ceili(spel.tijd_over / 60.0) if spel.fase == 1 else "Tijd: --"
	bezorgd.text = "Bezorgd: %d" % spel.bezorgd
	turbo.value = spel.turbo * 100
	turbo_tekst.text = "RENNEN" if spel.te_voet else "TURBO"
	hint.text = spel.hint if spel.kamer == "" else ""
	var k: String = Spel.GOOI_GADGETS[spel.gekozen]
	if spel.voorraad[k] > 0:
		gadget.text = "%s ×%d" % [Spel.GADGET_NAMEN[k], spel.voorraad[k]]
	else:
		gadget.text = "Gadgets: koop ze in de winkel"
	bust.visible = spel.bust > 0
	bust.value = spel.bust
	# Opdracht: taxi, race en missie gaan voor de bezorgopdracht
	var o: Array = spel.opdracht_tekst()
	var kleur: Color = o[1] if o[0] != "" else Color.WHITE
	opdracht.text = o[0] if o[0] != "" else _bericht
	# Geen tekst? Dan ook geen leeg vakje
	opdracht.visible = spel.kamer == "" and opdracht.text.strip_edges() != ""
	if kleur != _opdracht_kleur:
		# Alleen aanpassen als de kleur echt verandert: een thema-kleur zetten is duur
		_opdracht_kleur = kleur
		opdracht.add_theme_color_override("font_color", kleur)
	_balk.leven.value = spel.leven
	# Stamina: hoe ver je bent naar het volgende niveau (vol = hoogste niveau)
	_balk.eten.value = 100.0 if spel.fit.sta >= Spel.FIT_MAX else spel.sta_xp / spel.sta_nodig() * 100
	_sta_label.text = "Stamina %d" % spel.fit.sta
	_balk.energie.value = spel.energie
	var in_auto := not spel.te_voet
	_balk.auto.visible = in_auto
	_auto_label.visible = in_auto
	_balk.auto.value = spel.auto_hp
	var n := spel.aantal_ongelezen()
	telefoon_knop_.text = "Telefoon" + (" (%d)" % n if n > 0 else "")


func toon_opdracht(tekst: String) -> void:
	_bericht = tekst


func toon_weergave(in_3d: bool) -> void:
	weergave.text = "3D" if in_3d else "2D"
	overlay.in_3d = in_3d


func toon_muziek(aan: bool) -> void:
	muziek_knop_.text = "Muziek aan" if aan else "Muziek uit"


## Laat een korte melding zien die even blijft staan en dan wegvaagt.
## Een Tween is een klein "animatie-recept": wacht even, vervaag dan in 0,4 s.
func toon_melding(tekst: String) -> void:
	melding.text = tekst
	melding.modulate.a = 1
	if _melding_tween:
		_melding_tween.kill()
	_melding_tween = create_tween()
	_melding_tween.tween_interval(1.0 + minf(2.0, tekst.length() / 30.0))
	_melding_tween.tween_property(melding, "modulate:a", 0.0, 0.4)


## Tekst van de radio-dj: blijft 4,5 seconde staan.
func toon_dj(tekst: String) -> void:
	dj.text = tekst
	dj.modulate.a = 1
	if _dj_tween:
		_dj_tween.kill()
	_dj_tween = create_tween()
	_dj_tween.tween_interval(4.5)
	_dj_tween.tween_property(dj, "modulate:a", 0.0, 0.4)


func toon_gepakt(titel: String, tekst: String) -> void:
	gepakt_titel.text = titel
	gepakt_tekst.text = tekst
	gepakt.show()


func verberg_gepakt() -> void:
	gepakt.hide()
