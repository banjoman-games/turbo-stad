extends Node
## Het hoofdscript: start het spel vanuit het menu, wisselt tussen 2D en 3D,
## opent vensters (en pauzeert dan het spel), en slaat elke 5 seconden op.

@onready var spel: Spel = $Spel
@onready var wereld_2d: Node2D = $Wereld2D
@onready var wereld_3d: Node3D = $Wereld3D
@onready var camera_2d: Camera2D = $Wereld2D/Camera2D
@onready var hud: CanvasLayer = $HUD
@onready var menu: CanvasLayer = $Menu

var paneel: CanvasLayer
var binnen: CanvasLayer
var nacht: Node
var weer_2d: CanvasLayer   ## regen en mist in 2D (scripts/weer_2d.gd)
var muziek: Node
var geluiden: Node   ## motor, banden, botsingen... (scripts/geluiden.gd)
var in_3d := false
var gestart := false
var _opslaan_t := 0.0


func _ready() -> void:
	# Deze onderdelen maken we in code, zodat je ze in de editor niet hoeft te koppelen
	paneel = preload("res://scripts/paneel.gd").new()
	paneel.spel = spel
	add_child(paneel)
	binnen = preload("res://scripts/binnen_2d.gd").new()
	binnen.spel = spel
	binnen.wereld_3d = wereld_3d
	add_child(binnen)
	nacht = preload("res://scripts/nacht_2d.gd").new()
	nacht.spel = spel
	nacht.camera = camera_2d
	add_child(nacht)
	# Deeltjes in 2D: rook en vonken boven het verkeer, de bandensporen eronder
	var deeltjes_2d := preload("res://scripts/deeltjes_2d.gd").new()
	deeltjes_2d.spel = spel
	wereld_2d.add_child(deeltjes_2d)
	wereld_2d.add_child(deeltjes_2d.sporen)
	wereld_2d.move_child(deeltjes_2d, $Wereld2D/Verkeer2D.get_index() + 1)
	wereld_2d.move_child(deeltjes_2d.sporen, $Wereld2D/Verkeer2D.get_index())
	weer_2d = preload("res://scripts/weer_2d.gd").new()
	weer_2d.spel = spel
	add_child(weer_2d)
	move_child(weer_2d, hud.get_index())  # vóór de HUD, dan regent het niet over de knoppen
	muziek = preload("res://scripts/muziek.gd").new()
	muziek.spel = spel
	add_child(muziek)
	geluiden = preload("res://scripts/geluiden.gd").new()
	geluiden.spel = spel
	add_child(geluiden)
	hud.overlay.wereld_3d = wereld_3d

	# Signalen koppelen: als het spel iets meldt, laat de HUD het zien
	spel.bericht.connect(hud.toon_opdracht)
	spel.melding.connect(hud.toon_melding)
	spel.gepakt.connect(_gepakt)
	spel.paneel.connect(_open_paneel)
	spel.geluid.connect(func(naam: String):
		if naam.begins_with("toeter_"):
			muziek.toeter(naam.trim_prefix("toeter_"))
		elif naam.begins_with("donder"):  # "donder0.73": het getal is hoe hard
			geluiden.speel("donder", float(naam.trim_prefix("donder")))
		else:
			geluiden.speel(naam))
	paneel.gesloten.connect(func(): get_tree().paused = false)
	spel.reizen.connect(func(): _herlaad_voor_land(in_3d, spel.verkenmodus, spel.opslag))
	muziek.dj.connect(hud.toon_dj)
	menu.spelen.connect(_start)
	hud.menu_knop.connect(func(): _open_paneel("pauze"))
	paneel.actie.connect(func(naam: String):
		if naam == "startmenu":
			_naar_menu()
		elif naam == "muziek":
			_wissel_muziek())
	hud.telefoon_knop.connect(func():
		if gestart and not get_tree().paused and spel.kamer == "":
			_open_paneel("telefoon"))
	hud.muziek_knop.connect(_wissel_muziek)
	hud.toon_muziek(muziek.aan)

	# De 3D-wereld halen we uit de scene zolang we in 2D spelen,
	# zodat de computer hem niet voor niets hoeft te tekenen.
	remove_child(wereld_3d)
	hud.hide()
	get_tree().paused = true

	# Na een vliegreis (of een opgeslagen spel in een ander land) meteen verder spelen
	if not _direct.is_empty():
		var d := _direct
		_direct = {}
		_start.call_deferred(d.d3, d.verk, d.vak)
		return

	# Handig om te testen: godot --path . -- --start3d (of --start2d)
	var args := OS.get_cmdline_user_args()
	if "--start3d" in args or "--start2d" in args:
		_start.call_deferred("--start3d" in args, "--verkennen" in args, 9)


func _exit_tree() -> void:
	if not wereld_3d.is_inside_tree():
		wereld_3d.free()


## Blijft bewaard als de scene opnieuw geladen wordt (bij het wisselen van land): zo starten we meteen.
static var _direct := {}


## Een ander land heeft een andere kaart: dan laden we de hele scene opnieuw, met de kaart van dat land.
func _herlaad_voor_land(met_3d: bool, verkennen: bool, vak: int) -> void:
	_direct = {"d3": met_3d, "verk": verkennen, "vak": vak}
	get_tree().paused = false
	get_tree().reload_current_scene()


func _start(met_3d: bool, verkennen: bool, vak: int) -> void:
	var info = Spel.opslag_info(vak)
	var land := int(info.get("land", 0)) if info != null else 0
	if land != Stad.land:
		Stad.land = land
		_herlaad_voor_land(met_3d, verkennen, vak)
		return
	var geladen := spel.laad(vak)
	spel.verkenmodus = verkennen
	gestart = true
	_zet_weergave(met_3d)
	menu.hide()
	hud.show()
	get_tree().paused = false
	muziek.actief = true
	geluiden.actief = true
	if not Spel.thuisland():
		spel.melding.emit("Welkom in %s!" % Stad.LANDEN[Stad.land].naam)
	elif geladen:
		spel.melding.emit("Welkom terug!")
	await get_tree().create_timer(0.3).timeout
	spel.begin_modus()


func _zet_weergave(met_3d: bool) -> void:
	in_3d = met_3d
	spel.besturing_3d = met_3d
	wereld_2d.visible = not met_3d
	nacht.zet_zichtbaar(not met_3d)
	weer_2d.zet_zichtbaar(not met_3d)
	if met_3d and not wereld_3d.is_inside_tree():
		add_child(wereld_3d)
		wereld_3d.camera.make_current()
	elif not met_3d and wereld_3d.is_inside_tree():
		remove_child(wereld_3d)
	hud.toon_weergave(met_3d)


func _process(delta: float) -> void:
	if not gestart or get_tree().paused:
		return
	_opslaan_t += delta
	if _opslaan_t >= 5.0:
		_opslaan_t = 0
		if not spel._over:
			spel.opslaan()


func _unhandled_input(event: InputEvent) -> void:
	if not gestart or menu.visible or paneel.visible:
		return
	if event.is_action_pressed("wissel_weergave"):
		_zet_weergave(not in_3d)
		spel.melding.emit("3D-weergave" if in_3d else "2D-weergave")
	elif event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		_open_paneel("pauze")
	elif event.is_action_pressed("muziek"):
		_wissel_muziek()
	elif event.is_action_pressed("radio") and not get_tree().paused:
		muziek.volgende_zender()


## Net als in het origineel: opslaan en het spel opnieuw laden, dan zie je het menu.
func _naar_menu() -> void:
	if not gestart:
		return
	if not spel._over:
		spel.opslaan()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _wissel_muziek() -> void:
	muziek.wissel_aan()
	hud.toon_muziek(muziek.aan)


func _open_paneel(soort: String) -> void:
	paneel.open(soort)
	if paneel.visible:
		get_tree().paused = true


## Even "GEPAKT!" of "K.O.!" laten zien, dan verder (bureau, ziekenhuis of gevangenis).
func _gepakt(titel: String, tekst: String) -> void:
	paneel.sluit()
	hud.toon_gepakt(titel, tekst)
	await get_tree().create_timer(2.6).timeout
	hud.verberg_gepakt()
	spel.na_einde()
