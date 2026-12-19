class_name Stad
extends RefCounted
## De stadskaart van Turbo Stad: een raster van N x N tegels.
##
## Dit is een directe vertaling van de kaartcode uit het HTML-spel.
## Omdat we dezelfde "willekeurige" getallen gebruiken (seed 7),
## ziet de stad er precies hetzelfde uit als in het origineel.

const T := 56   ## grootte van één tegel in pixels
const N := 90   ## aantal tegels in de breedte en hoogte
const NB := 11  ## aantal bouwblokken per rij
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

## Soorten tegels
enum { WEG = 0, STOEP = 1, GEBOUW = 2, PARK = 3, WATER = 4, VLIEGVELD = 5, CIRCUIT = 6, MUUR = 9 }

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
}

## Blokken die nooit een park worden (hier staan bijzondere gebouwen)
const GEEN_PARK := [
	Vector2i(0, 2), Vector2i(1, 1), Vector2i(3, 2), Vector2i(4, 4), Vector2i(2, 0),
	Vector2i(6, 1), Vector2i(9, 6), Vector2i(8, 2), Vector2i(1, 8), Vector2i(10, 1),
	Vector2i(5, 7), Vector2i(2, 6), Vector2i(3, 5), Vector2i(6, 5), Vector2i(4, 9), Vector2i(6, 6),
]

var tiles := PackedByteArray()
var blokken: Array[Dictionary] = []
var _seed := 7


## Zelfde "random" generator als het origineel (Park-Miller).
func rnd() -> float:
	_seed = (_seed * 16807) % 2147483647
	return float(_seed) / 2147483647.0


func _init() -> void:
	tiles.resize(N * N)
	# 1. Wegen (elke 8 tegels een weg van 2 breed), stoepen en gebouwen
	for y in N:
		for x in N:
			var t := GEBOUW
			if x % 8 < 2 or y % 8 < 2:
				t = WEG
			else:
				var a := x % 8
				var b := y % 8
				if a == 2 or a == 7 or b == 2 or b == 7:
					t = STOEP
			tiles[y * N + x] = t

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
				if soort == "vliegveld2":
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
			if bx >= 7 and bx <= 9 and by >= 8 and by <= 10:
				blk.circuit = true
			blokken.append(blk)

			var x0: int = blk.x0
			var y0: int = blk.y0
			if park:
				for y in range(y0, y0 + 4):
					for x in range(x0, x0 + 4):
						tiles[y * N + x] = PARK
			if soort == "vliegveld":
				for y in range(y0 - 1, y0 + 5):
					for x in range(x0 - 1, x0 + 5):
						tiles[y * N + x] = VLIEGVELD

	# 3. Vliegveld en circuit
	for y in range(50, 56):
		for x in range(74, 88):
			tiles[y * N + x] = VLIEGVELD
	for y in range(CY0, CY0 + CS):
		for x in range(CX0, CX0 + CS):
			tiles[y * N + x] = CIRCUIT


func _bijzonder_gebouw(bx: int, by: int) -> String:
	match Vector2i(bx, by):
		Vector2i(9, 6): return "vliegveld"
		Vector2i(10, 6): return "vliegveld2"
		Vector2i(6, 1): return "garage"
		Vector2i(8, 2), Vector2i(1, 8), Vector2i(4, 4): return "politie"
		Vector2i(3, 5), Vector2i(6, 5), Vector2i(4, 9): return "woonhuis"
		Vector2i(6, 6): return "bank"
		Vector2i(5, 7): return "villa"
		Vector2i(2, 6): return "rhuis"
		Vector2i(10, 1): return "gevangenis"
		Vector2i(2, 0): return "depot"
		Vector2i(3, 2): return "ziekenhuis"
		Vector2i(1, 1): return "thuis"
		Vector2i(0, 2): return "winkel"
	return ""


## Soort tegel op tegelpositie (x, y). Buiten de stad is het zee of een muur.
func tegel(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= N or y >= N:
		if x >= ISL_X0 and x <= ISL_X1 and y >= ISL_Y0 and y <= ISL_Y1:
			return MUUR
		var d := maxi(-x if x < 0 else x - N + 1, -y if y < 0 else y - N + 1)
		return WATER if d <= WM else MUUR
	return tiles[y * N + x]


## Soort tegel op een positie in pixels.
func tegel_op(p: Vector2) -> int:
	return tegel(floori(p.x / T), floori(p.y / T))


func is_weg(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < N and y < N and tiles[y * N + x] == WEG


static func is_vast(t: int) -> bool:
	return t == GEBOUW or t == MUUR


## Ligt er een zebrapad op deze tegel?
func is_zebra(tx: int, ty: int) -> bool:
	if not is_weg(tx, ty):
		return false
	var v := tx % 8 < 2 and ty % 8 >= 2 and (ty % 8 == 2 or ty % 8 == 7)
	var h := ty % 8 < 2 and tx % 8 >= 2 and (tx % 8 == 2 or tx % 8 == 7)
	return v or h
