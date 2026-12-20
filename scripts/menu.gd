extends CanvasLayer
## Het startmenu. Kies een opslagvak (1, 2 of 3), een spelmodus en 2D of 3D.
## Stuurt het signaal "spelen" als je op een speelknop drukt.

signal spelen(met_3d: bool, verkennen: bool, vak: int)

@onready var knop_verhaal: Button = %Verhaal
@onready var knop_verkennen: Button = %Verkennen
@onready var modus_uitleg: Label = %ModusUitleg
@onready var knop_2d: Button = %Spelen2D
@onready var knop_3d: Button = %Spelen3D
@onready var opslag: HBoxContainer = %Opslag
@onready var opslag_uitleg: Label = %OpslagUitleg

var vak := 1
var _zeker := -1   ## welk vak vraagt "Zeker?" bij wissen


func _ready() -> void:
	knop_2d.pressed.connect(func(): spelen.emit(false, knop_verkennen.button_pressed, vak))
	knop_3d.pressed.connect(func(): spelen.emit(true, knop_verkennen.button_pressed, vak))
	knop_verhaal.toggled.connect(func(_aan): _werk_uitleg_bij())
	%BesturingKnop.toggled.connect(func(aan: bool):
		%Besturing.visible = aan
		%BesturingKnop.text = "Besturing verbergen" if aan else "Besturing bekijken")
	_werk_uitleg_bij()
	_bouw_vakken()
	knop_2d.grab_focus()


func _werk_uitleg_bij() -> void:
	if knop_verkennen.button_pressed:
		modus_uitleg.text = "Rij en loop vrij rond en ontdek de stad. Geen missies of bezorgklusjes."
	else:
		modus_uitleg.text = "Doe missies voor Baas Bram. Je begint meteen met een missie!"


## De drie opslagvakken als knoppen. Een vak met een spel erin krijgt ook een wisknop.
func _bouw_vakken() -> void:
	for c in opslag.get_children():
		c.queue_free()
	for n in [1, 2, 3]:
		var d = Spel.opslag_info(n)
		var v := VBoxContainer.new()
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = n == vak
		b.custom_minimum_size = Vector2(150, 64)
		var tekst := "Opslag %d\n" % n
		if d != null:
			tekst += "€%d · %d missies" % [int(d.get("geld", 0)) + int(d.get("kluis", 0)), int(d.get("missies", 0))]
			if d.has("t"):
				tekst += "\n" + Time.get_datetime_string_from_unix_time(int(d.t) + int(Time.get_time_zone_from_system().bias * 60), true).substr(5, 11)
		else:
			tekst += "Leeg: nieuw spel"
		b.text = tekst
		b.pressed.connect(func():
			vak = n
			_zeker = -1
			_bouw_vakken())
		v.add_child(b)
		if d != null:
			var w := Button.new()
			w.text = "Zeker?" if _zeker == n else "Wissen"
			w.add_theme_color_override("font_color", Color("#ffb3b3"))
			w.pressed.connect(func():
				if _zeker == n:
					DirAccess.remove_absolute(ProjectSettings.globalize_path(Spel.opslag_pad(n)))
					_zeker = -1
				else:
					_zeker = n
				_bouw_vakken())
			v.add_child(w)
		opslag.add_child(v)
	var heeft := Spel.opslag_info(vak) != null
	knop_2d.text = "Verder in 2D" if heeft else "Spelen in 2D"
	knop_3d.text = "Verder in 3D" if heeft else "Spelen in 3D"
	opslag_uitleg.text = "Je gaat verder met opslag %d." % vak if heeft else "Opslag %d is leeg: je begint een nieuw spel." % vak
