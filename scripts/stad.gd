class_name Stad
extends RefCounted
## De stadskaart van Turbo Stad: een raster van N x N tegels.
##
## Dit is een directe vertaling van de kaartcode uit het HTML-spel.
## Omdat we dezelfde "willekeurige" getallen gebruiken (seed 7),
## ziet de stad er precies hetzelfde uit als in het origineel.

const T := 56   ## grootte van één tegel in pixels
const NX := 130 ## aantal tegels in de breedte (de oude stad is 90 breed, daarnaast ligt Oost)
const NY := 90  ## aantal tegels in de hoogte
const N_OUD := 90  ## breedte van de oude stad
const NB := 11  ## aantal bouwblokken per rij in de oude stad
const NB_X := 16  ## aantal bouwblokken per rij, met Oost erbij
const WM := 6   ## breedte van de zee rond de stad (in tegels)

## Het circuit (in tegels)
const CX0 := 58
const CY0 := 66
const CS := 22

## Het gevangeniseiland ligt links buiten de stad (in tegels)
const ISL_X0 := -5
const ISL_Y0 := 41
const ISL_X1 := -2
const ISL_Y1 := 47

## Het nieuwe deel (Oost), in tegels: rechthoeken als Rect2i(x, y, breedte, hoogte)
const LUCHTHAVEN := Rect2i(106, 2, 24, 38)   ## grote luchthaven rechtsboven
const BASIS := Rect2i(106, 50, 24, 38)       ## militair vliegveld rechtsonder
const LH_BAAN := Rect2i(123, 4, 4, 34)       ## landingsbaan van de luchthaven
const BASIS_BAAN := Rect2i(124, 52, 4, 34)   ## landingsbaan van de basis
const PARKEERPLAATS := Rect2i(74, 50, 14, 6)  ## grote parkeerplaats in de oude stad (vroeger het kleine vliegveld)
const LH_POORT := Rect2i(116, 39, 3, 1)      ## inrit in het hek van de luchthaven (onderkant)
const FASTFOOD_BLOK := Vector2i(-1, -1)      ## Turbo Burger zit nu in het winkelcentrum (geen eigen blok meer)

## Een straaljager is een vliegtuig met precies deze kleur (zo gaat hij vanzelf mee
## bij instappen, uitstappen en opslaan). Weergaven tekenen hem dan als straaljager.
const JET_KLEUR := Color("#5b6573")
## Net zo: een vliegtuig met deze kleur is het grote passagiersvliegtuig van Turbo Air.
const JUMBO_KLEUR := Color("#eef2f7")
## Drie gates langs de terminal (y in tegels). Bij elke gate staat een passagiersvliegtuig (neus naar het noorden)
## met een loopbrug (slurf) van de terminal naar de deur. Gate 1 = Turbo Stad, 2 = Megastad, 3 = Palmeiland.
const GATE_Y := [12.5, 21.0, 29.5]


static func jumbo_plek(gate: int) -> Vector2:
	return Vector2(115.5 * T, GATE_Y[gate] * T)


static func slurf(gate: int) -> Rect2:
	return Rect2(111 * T - 8, (GATE_Y[gate] - 1.34) * T - 9, 4.5 * T - 6, 18)

## Soorten tegels
enum { WEG = 0, STOEP = 1, GEBOUW = 2, PARK = 3, WATER = 4, VLIEGVELD = 5, CIRCUIT = 6, HEK = 7, ZAND = 8, MUUR = 9 }

## De landen waar je met het vliegtuig heen kunt. Elk land heeft een eigen kaart,
## maar de luchthaven (terminal, hangar, heliplatforms) ligt overal op dezelfde plek.
const LANDEN := [
	{"naam": "Turbo Stad", "uitleg": "Thuis! Je huis, je missies en Baas Bram.", "prijs": 150},
	{"naam": "Megastad", "uitleg": "Een gigantische wereldstad met torens tot in de wolken en een groot stadspark.", "prijs": 150},
	{"naam": "Palmeiland", "uitleg": "Een tropisch eiland met palmbomen, witte stranden en vrolijke huisjes.", "prijs": 150},
]
## Villa Bram staat op Palmeiland, het huis van Rappe Ronnie in Megastad (bouwblokken).
const VILLA_LAND := 2
const VILLA_BLOK := Vector2i(5, 2)
const RHUIS_LAND := 1
const RHUIS_BLOK := Vector2i(2, 7)
## In Megastad en op Palmeiland staan het pakketdepot, het winkelcentrum en de sportschool
## op dezelfde blokken als in Turbo Stad: dan kloppen de ingangen (Spel.DEPOT, WINKEL, GYM) overal.
const LAND_GEBOUWEN := {Vector2i(2, 0): ["depot", 60, "#d97706", "#7c2d12"], Vector2i(5, 5): ["winkelcentrum", 70, "#c026d3", "#4a044e"],
	Vector2i(3, 1): ["gym", 55, "#f97316", "#3b2a1a"],
	Vector2i(8, 2): ["politie", 70, "#3b5bdb", "#1e3a8a"], Vector2i(1, 8): ["politie", 70, "#3b5bdb", "#1e3a8a"],
	Vector2i(4, 4): ["politie", 70, "#3b5bdb", "#1e3a8a"], Vector2i(3, 2): ["ziekenhuis", 120, "#f8fafc", "#e8412c"],
	Vector2i(10, 1): ["gevangenis", 60, "#6b7280", "#374151"]}

## Het land waar je nu bent. Een static var blijft bewaard als de scene opnieuw wordt geladen.
static var land := 0

const BLOK_KLEUREN := ["#c95b4a", "#4a7fc9", "#d9a441", "#7a6bc4", "#5aa58a", "#c7c2b8", "#e07a5f", "#3d5a80"]

## Bijzondere gebouwen: [tekst op het bord, kleur van het bord, hoogte in pixels]
const GEBOUW_INFO := {
	"bank": ["BANK", "#14532d", 90],
	"woonhuis": ["WOONHUIS", "#7c2d12", 40],
	"villa": ["VILLA BRAM", "#111827", 70],
	"rhuis": ["TE KOOP", "#c2410c", 45],
	"thuis": ["THUIS", "#2f8a4a", 60],
	"winkel": ["WINKEL", "#d9a441", 70],
	"politie": ["POLITIE", "#1f3f8f", 80],
	"ziekenhuis": ["ZIEKENHUIS", "#e8412c", 120],
	"depot": ["DEPOT", "#ff8a1f", 60],
	"garage": ["GARAGE", "#0e7490", 55],
	"gevangenis": ["GEVANGENIS", "#6b7280", 75],
	"winkelcentrum": ["WINKELCENTRUM", "#a21caf", 80],
}

## Blokken die nooit een park worden (hier staan bijzondere gebouwen)
const GEEN_PARK := [
	Vector2i(0, 2), Vector2i(1, 1), Vector2i(3, 2), Vector2i(4, 4), Vector2i(2, 0),
	Vector2i(6, 1), Vector2i(9, 6), Vector2i(8, 2), Vector2i(1, 8), Vector2i(10, 1),
	Vector2i(5, 7), Vector2i(2, 6), Vector2i(3, 5), Vector2i(6, 5), Vector2i(4, 9), Vector2i(6, 6),
	Vector2i(5, 5),  # winkelcentrum (kost net als een park één random-getal, dus de rest van de stad blijft gelijk)
]

var tiles := PackedByteArray()
var blokken: Array[Dictionary] = []
## Gebouwen in Oost (zelfde lijst voor 2D en 3D): rect (pixels), h (hoogte in pixels),
## kleur, soort ("toren", "huis", "terminal", "verkeerstoren", "hangar"), dak (kleur), zaad (0..1)
var extra: Array[Dictionary] = []
var tuinen: Array[Rect2] = []   ## grasvelden achter de huizen (pixels)
## Parken in de andere landen: {"rect": Rect2 (pixels), "bomen": [[x, y, grootte], ...]}. Op Palmeiland zijn het palmbomen.
var parken: Array[Dictionary] = []
var _seed := 7


## Zelfde "random" generator als het origineel (Park-Miller).
func rnd() -> float:
	_seed = (_seed * 16807) % 2147483647
	return float(_seed) / 2147483647.0


func _init() -> void:
	tiles.resize(NX * NY)
	# 1. Wegen (elke 8 tegels een weg van 2 breed), stoepen en gebouwen
	for y in NY:
		for x in NX:
			var t := GEBOUW
			if x % 8 < 2 or y % 8 < 2:
				t = WEG
			else:
				var a := x % 8
				var b := y % 8
				if a == 2 or a == 7 or b == 2 or b == 7:
					t = STOEP
			tiles[y * NX + x] = t

	if land != 0:
		_maak_ander_land()
		return
	# 2. Bouwblokken: parken, gekleurde gebouwen en bijzondere gebouwen
	for by in NB:
		for bx in NB:
			var park := false
			if Vector2i(bx, by) in GEEN_PARK:
				rnd()
			else:
				park = rnd() < 0.2
			var blk := {
				"x0": bx * 8 + 3, "y0": by * 8 + 3,
				"park": park,
				"kleur": Color(BLOK_KLEUREN[int(rnd() * BLOK_KLEUREN.size())]),
				"gesplitst": rnd() < 0.5,
				"kleur2": Color(BLOK_KLEUREN[int(rnd() * BLOK_KLEUREN.size())]),
				"dakplaats": rnd() < 0.15,
				"soort": "",
				"circuit": false,
			}
			var ac := []
			for i in 5:
				ac.append([rnd(), rnd()])
			blk["ac"] = ac
			var bomen := []
			for i in 7:
				bomen.append([rnd(), rnd(), 0.5 + rnd() * 0.5])
			blk["bomen"] = bomen

			var soort := _bijzonder_gebouw(bx, by)
			if soort != "":
				blk.soort = soort
				blk.gesplitst = false
				blk.dakplaats = false
				if soort == "parkeer2":
					blk.park = false
			match soort:
				"garage": blk.kleur = Color("#4a5260")
				"politie": blk.kleur = Color("#1f3f8f")
				"woonhuis": blk.kleur = Color(["#a3c4f3", "#f4b6c2", "#c8e6a0"][(bx + by) % 3])
				"bank": blk.kleur = Color("#e7e5e4")
				"villa": blk.kleur = Color("#f5f5f4")
				"rhuis": blk.kleur = Color("#e9a15b")
				"gevangenis": blk.kleur = Color("#6b7280")
				"depot": blk.kleur = Color("#b07a3a")
				"ziekenhuis": blk.kleur = Color("#eef2f5")
				"thuis": blk.kleur = Color("#c95b4a")
				"winkel": blk.kleur = Color("#3d5a80")
				"winkelcentrum": blk.kleur = Color("#f5d0fe")
			if bx >= 7 and bx <= 9 and by >= 8 and by <= 10:
				blk.circuit = true
			blokken.append(blk)

			var x0: int = blk.x0
			var y0: int = blk.y0
			if park:
				for y in range(y0, y0 + 4):
					for x in range(x0, x0 + 4):
						tiles[y * NX + x] = PARK
			if soort == "parkeer":
				for y in range(y0 - 1, y0 + 5):
					for x in range(x0 - 1, x0 + 5):
						tiles[y * NX + x] = VLIEGVELD

	# 3. Grote parkeerplaats (vroeger het kleine vliegveld) en circuit
	for y in range(PARKEERPLAATS.position.y, PARKEERPLAATS.end.y):
		for x in range(PARKEERPLAATS.position.x, PARKEERPLAATS.end.x):
			tiles[y * NX + x] = VLIEGVELD
	for y in range(CY0, CY0 + CS):
		for x in range(CX0, CX0 + CS):
			tiles[y * NX + x] = CIRCUIT
	_maak_oost()


## Oost: wolkenkrabbers, een huizenwijk, de grote luchthaven en het militaire vliegveld.
## Met een eigen random-generator, zodat de oude stad (en alles wat seed 7 daarna doet) gelijk blijft.
func _maak_oost() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 2024
	var s := 4.0 * T
	var glas := ["#6b8fb5", "#4a6a8a", "#8ab4d4", "#2f4f6f", "#a8c0d0", "#5d7f99", "#c9d6df", "#3b5b7b"]
	var gevels := ["#f4e4c1", "#e9c9a7", "#cfe0e8", "#f2d0d0", "#dfe8c9", "#fff3d6", "#d8d0e8"]
	var daken := ["#a4442f", "#7a3b2b", "#4b5563", "#8a5a3a", "#2f4858"]
	for by in NY / 8:
		for bx in range(NB, NB_X):
			var x0 := bx * 8 + 3
			var y0 := by * 8 + 3
			var blok := Rect2i(x0 - 1, y0 - 1, 6, 6)
			if LUCHTHAVEN.intersects(blok) or BASIS.intersects(blok):
				continue
			var px := x0 * T
			var py := y0 * T
			if Vector2i(bx, by) == FASTFOOD_BLOK:
				extra.append({"rect": Rect2(px + 8, py + 8, s - 16, s - 16), "h": 50, "kleur": Color("#e8412c"),
					"soort": "fastfood", "zaad": 0.5, "dak": Color("#ffd23f")})
			elif bx <= 12 and by <= 4:
				# Wolkenkrabbers: één hoge toren of twee slanke torens
				if r.randf() < 0.55:
					var h := r.randf_range(300, 560)
					extra.append({"rect": Rect2(px + 10, py + 10, s - 20, s - 20), "h": h, "kleur": Color(glas[r.randi() % glas.size()]),
						"soort": "toren", "zaad": r.randf(), "dak": Color("#3a4250")})
				else:
					for k in 2:
						var h := r.randf_range(220, 480)
						extra.append({"rect": Rect2(px + 8 + k * s / 2, py + 8 + r.randf_range(0, 40), s / 2 - 16, s - 56), "h": h,
							"kleur": Color(glas[r.randi() % glas.size()]), "soort": "toren", "zaad": r.randf(), "dak": Color("#3a4250")})
			else:
				# Huizenwijk: vier huizen met een tuin per blok
				tuinen.append(Rect2(px, py, s, s))
				for k in 4:
					var lot := Rect2(px + (k % 2) * s / 2, py + (k / 2) * s / 2, s / 2, s / 2)
					var huis := Rect2(lot.position + Vector2(18, 16 if k < 2 else 30), Vector2(lot.size.x - 36, lot.size.y - 46))
					extra.append({"rect": huis, "h": r.randf_range(30, 40), "kleur": Color(gevels[r.randi() % gevels.size()]),
						"soort": "huis", "zaad": r.randf(), "dak": Color(daken[r.randi() % daken.size()])})
	_maak_luchthaven(true)


## De luchthaven (in elk land op dezelfde plek) en in Turbo Stad ook de militaire basis.
func _maak_luchthaven(met_basis: bool) -> void:
	var gebieden := [LUCHTHAVEN, BASIS] if met_basis else [LUCHTHAVEN]
	for gebied in gebieden:
		for y in range(gebied.position.y, gebied.end.y):
			for x in range(gebied.position.x, gebied.end.x):
				tiles[y * NX + x] = VLIEGVELD
	_gebouw_op(Rect2i(106, 9, 5, 24), 64, Color("#cfe0ea"), "terminal", Color("#6b7280"))  # voorkant aan de straat
	_gebouw_op(Rect2i(108, 4, 2, 2), 170, Color("#e5e7eb"), "verkeerstoren", Color("#5df2ff"))
	_gebouw_op(Rect2i(107, 34, 4, 4), 62, Color("#8a5a3a"), "hangar", Color("#6b4a2a"))  # hier koop je een vliegtuig
	if met_basis:
		for k in 4:
			_gebouw_op(Rect2i(107, 53 + k * 8, 4, 4), 62, Color("#6b7a5a"), "hangar", Color("#56634a"))
		_gebouw_op(Rect2i(108, 85, 2, 2), 120, Color("#9ca38f"), "verkeerstoren", Color("#7dff8a"))
	# Hekken rondom (op de buitenste rij tegels), met een inrit onderaan de luchthaven
	for gebied in gebieden:
		for y in range(gebied.position.y, gebied.end.y):
			for x in range(gebied.position.x, gebied.end.x):
				var rand: bool = x == gebied.position.x or x == gebied.end.x - 1 or y == gebied.position.y or y == gebied.end.y - 1
				if rand and tiles[y * NX + x] == VLIEGVELD and not LH_POORT.has_point(Vector2i(x, y)):
					tiles[y * NX + x] = HEK


## Megastad (land 1) of Palmeiland (land 2): een eigen kaart met dezelfde wegen,
## maar alle gebouwen in `extra` (net als Oost) en parken in `parken`.
func _maak_ander_land() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 100 + land
	var s := 4.0 * T
	var glas := ["#6b8fb5", "#4a6a8a", "#8ab4d4", "#2f4f6f", "#a8c0d0", "#5d7f99", "#c9d6df", "#3b5b7b", "#7a8a9a", "#b0c4de"]
	var pastel := ["#ffd6a5", "#fdffb6", "#caffbf", "#9bf6ff", "#a0c4ff", "#ffc6ff", "#ffadad", "#fff1e6"]
	var daken := ["#e76f51", "#2a9d8f", "#f4a261", "#e9c46a", "#264653"]
	for by in range(0, NY / 8 + 1):
		for bx in range(0, NX / 8 + 1):
			var x0 := bx * 8 + 3
			var y0 := by * 8 + 3
			if x0 + 4 >= NX or y0 + 4 >= NY:
				continue
			var blok := Rect2i(x0 - 1, y0 - 1, 6, 6)
			if LUCHTHAVEN.intersects(blok):
				continue
			var px := x0 * T
			var py := y0 * T
			if LAND_GEBOUWEN.has(Vector2i(bx, by)):
				var g: Array = LAND_GEBOUWEN[Vector2i(bx, by)]
				_vul_blok(x0, y0)
				extra.append({"rect": Rect2(px + 6, py + 6, s - 12, s - 12), "h": g[1], "kleur": Color(g[2]),
					"soort": g[0], "zaad": 0.3, "dak": Color(g[3])})
				continue
			if land == VILLA_LAND and Vector2i(bx, by) == VILLA_BLOK:
				_vul_blok(x0, y0)
				extra.append({"rect": Rect2(px + 6, py + 6, s - 12, s - 12), "h": 70, "kleur": Color("#f5f5f4"),
					"soort": "villa", "zaad": 0.5, "dak": Color("#e9e4d8")})
				continue
			if land == RHUIS_LAND and Vector2i(bx, by) == RHUIS_BLOK:
				_vul_blok(x0, y0)
				extra.append({"rect": Rect2(px + 6, py + 6, s - 12, s - 12), "h": 45, "kleur": Color("#e9a15b"),
					"soort": "rhuis", "zaad": 0.4, "dak": Color("#7a3b2b")})
				continue
			if land == 1:
				# Groot stadspark in het midden (ook over de wegen ertussen)
				if bx >= 6 and bx <= 8 and by >= 4 and by <= 6:
					_maak_park(Rect2i(x0 - 1, y0 - 1, 6, 6), r, 14)
					continue
				if r.randf() < 0.08:
					_maak_park(Rect2i(x0, y0, 4, 4), r, 6)
					continue
				# Wolkenkrabbers: hoger in het centrum
				var midden := 1.0 - clampf(Vector2(bx - 7.5, (by - 5.0) * 1.4).length() / 9.0, 0, 1)
				_vul_blok(x0, y0)
				if r.randf() < 0.5:
					var h := r.randf_range(220, 380) + midden * r.randf_range(150, 420)
					extra.append({"rect": Rect2(px + 10, py + 10, s - 20, s - 20), "h": h, "kleur": Color(glas[r.randi() % glas.size()]),
						"soort": "toren", "zaad": r.randf(), "dak": Color("#3a4250")})
				else:
					for k in 2:
						var h := r.randf_range(160, 320) + midden * r.randf_range(100, 300)
						extra.append({"rect": Rect2(px + 8 + k * s / 2, py + 8 + r.randf_range(0, 40), s / 2 - 16, s - 56), "h": h,
							"kleur": Color(glas[r.randi() % glas.size()]), "soort": "toren", "zaad": r.randf(), "dak": Color("#3a4250")})
			else:
				var kans := r.randf()
				if kans < 0.35:
					_maak_park(Rect2i(x0, y0, 4, 4), r, 9)
				elif kans < 0.5:
					# Hotel aan het strand: een lage, brede toren in een pastelkleur
					_vul_blok(x0, y0)
					extra.append({"rect": Rect2(px + 14, py + 14, s - 28, s - 28), "h": r.randf_range(80, 150),
						"kleur": Color(pastel[r.randi() % pastel.size()]), "soort": "toren", "zaad": 0.62 + r.randf() * 0.3, "dak": Color("#e9e4d8")})
				else:
					# Vier vrolijke huisjes met een tuin
					_vul_blok(x0, y0)
					tuinen.append(Rect2(px, py, s, s))
					for k in 4:
						var lot := Rect2(px + (k % 2) * s / 2, py + (k / 2) * s / 2, s / 2, s / 2)
						var huis := Rect2(lot.position + Vector2(18, 16 if k < 2 else 30), Vector2(lot.size.x - 36, lot.size.y - 46))
						extra.append({"rect": huis, "h": r.randf_range(28, 36), "kleur": Color(pastel[r.randi() % pastel.size()]),
							"soort": "huis", "zaad": r.randf(), "dak": Color(daken[r.randi() % daken.size()])})
	if land == 2:
		# Strand langs de hele kust (vier tegels breed)
		for y in NY:
			for x in NX:
				if mini(mini(x, y), mini(NX - 1 - x, NY - 1 - y)) < 4:
					tiles[y * NX + x] = ZAND
	_maak_luchthaven(false)


## Maakt de tegels van een bouwblok vast (gebouwen staan erop).
func _vul_blok(x0: int, y0: int) -> void:
	for y in range(y0, y0 + 4):
		for x in range(x0, x0 + 4):
			tiles[y * NX + x] = GEBOUW


## Een park met bomen (in tegels). Op Palmeiland worden het palmbomen.
func _maak_park(t: Rect2i, r: RandomNumberGenerator, aantal: int) -> void:
	for y in range(t.position.y, t.end.y):
		for x in range(t.position.x, t.end.x):
			tiles[y * NX + x] = PARK
	var rect := Rect2(Vector2(t.position) * T, Vector2(t.size) * T)
	var bomen := []
	for i in aantal:
		bomen.append([rect.position.x + 24 + r.randf() * (rect.size.x - 48), rect.position.y + 24 + r.randf() * (rect.size.y - 48), 0.6 + r.randf() * 0.5])
	parken.append({"rect": rect, "bomen": bomen})


## Een gebouw op vliegveldgrond: de tegels worden weer vast.
func _gebouw_op(t: Rect2i, h: float, kleur: Color, soort: String, dak: Color) -> void:
	for y in range(t.position.y, t.end.y):
		for x in range(t.position.x, t.end.x):
			tiles[y * NX + x] = GEBOUW
	extra.append({"rect": Rect2(t.position * T, t.size * T).grow(-6), "h": h, "kleur": kleur, "soort": soort, "zaad": 0.5, "dak": dak})


func _bijzonder_gebouw(bx: int, by: int) -> String:
	match Vector2i(bx, by):
		Vector2i(9, 6): return "parkeer"
		Vector2i(10, 6): return "parkeer2"
		Vector2i(6, 1): return "garage"
		Vector2i(8, 2), Vector2i(1, 8), Vector2i(4, 4): return "politie"
		Vector2i(3, 5), Vector2i(6, 5), Vector2i(4, 9): return "woonhuis"
		Vector2i(6, 6): return "bank"
		Vector2i(10, 1): return "gevangenis"
		Vector2i(2, 0): return "depot"
		Vector2i(3, 2): return "ziekenhuis"
		Vector2i(1, 1): return "thuis"
		Vector2i(5, 5): return "winkelcentrum"
	return ""


## Soort tegel op tegelpositie (x, y). Buiten de stad is het zee of een muur.
func tegel(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= NX or y >= NY:
		if x >= ISL_X0 and x <= ISL_X1 and y >= ISL_Y0 and y <= ISL_Y1:
			return MUUR
		var d := maxi(-x if x < 0 else x - NX + 1, -y if y < 0 else y - NY + 1)
		return WATER if d <= WM else MUUR
	return tiles[y * NX + x]


## Soort tegel op een positie in pixels.
## Hoe hoog is het gebouw op plek p (in pixels, 0 = geen gebouw)? Zelfde getallen als het 3D-model.
func gebouw_hoogte(p: Vector2) -> float:
	if tegel_op(p) != GEBOUW:
		return 0.0
	for e in extra:
		if e.rect.has_point(p):
			return e.h
	var tx := int(p.x / T)
	var ty := int(p.y / T)
	if blokken.is_empty():
		return 60.0
	var bx := (tx - 3) / 8
	var by := (ty - 3) / 8
	if tx < 3 or ty < 3 or bx >= NB or by >= NB:
		return 60.0
	var b: Dictionary = blokken[by * NB + bx]
	var info: Array = GEBOUW_INFO.get(b.soort, [])
	var willekeurig := fmod(b.ac[0][0] * 97 + b.ac[1][1] * 31, 1.0)
	var h: float = info[2] if info else 40 + willekeurig * 150
	if b.gesplitst and p.x > (b.x0 + 2) * T:
		h = 30 + b.ac[2][0] * 120
	return h


func tegel_op(p: Vector2) -> int:
	return tegel(floori(p.x / T), floori(p.y / T))


func is_weg(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < NX and y < NY and tiles[y * NX + x] == WEG


## Vast voor auto's, politie en vliegtuigen. Een hek is niet vast voor jou te voet: daar klim je overheen.
static func is_vast(t: int) -> bool:
	return t == GEBOUW or t == MUUR or t == HEK


## Ligt er een zebrapad op deze tegel?
func is_zebra(tx: int, ty: int) -> bool:
	if not is_weg(tx, ty):
		return false
	var v := tx % 8 < 2 and ty % 8 >= 2 and (ty % 8 == 2 or ty % 8 == 7)
	var h := ty % 8 < 2 and tx % 8 >= 2 and (tx % 8 == 2 or tx % 8 == 7)
	return v or h
