extends Node3D
## De 3D-weergave: bouwt de stad op uit blokken en volgt jouw auto met een camera.
##
## Het spel zelf rekent in pixels (zie spel.gd). Hier zetten we dat om naar
## meters: 14 pixels = 1 meter, dus een tegel is 4 meter en een auto ongeveer 2,4 meter.
## In 2D loopt y naar beneden; in 3D wordt dat de z-as (naar je toe).
##
## Snelheidstruc: de videokaart tekent liever één groot model dan duizend kleine.
## Daarom plakken we alle gebouwen en bomen samen tot één model, en elke auto
## ook tot één model. De kleuren zitten dan in de hoekpunten ("vertex colors").

const S := 1.0 / 14.0
const T := Stad.T
const NX := Stad.NX
const NY := Stad.NY
const PX := 16  ## pixels per tegel in de grondtextuur

## Hoogte van de carrosserie per autotype (in pixels)
const AUTO_HOOGTE := {"sedan": 11, "sport": 9, "taxi": 11, "van": 19, "truck": 16, "bus": 27}
const POP_SCHAAL := 0.75   ## poppetjes buiten zijn kleiner dan binnen (binnen_3d gebruikt 1.0)

## Shader voor de muren van gebouwen: tekent de ramen er zelf op, dus geen extra blokjes.
## UV telt in "ramen": (2.5, 1.0) is het midden van het 3e raam op de 2e verdieping.
## UV2.x is een willekeurig getal per gebouw, UV2.y = 1 voor muren en 0 voor het dak.
const GEVEL_SHADER := """
shader_type spatial;

uniform float nacht = 0.0;  // 0 = dag, 1 = nacht

// Vertex colors staan in sRGB; de belichting rekent "lineair".
vec3 naar_lineair(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

float toeval(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 muur = naar_lineair(COLOR.rgb);
	ALBEDO = muur;
	ROUGHNESS = 0.85;
	if (UV2.y > 0.5) {
		vec2 cel = floor(UV);
		vec2 f = fract(UV);
		// Zachte randjes (fwidth = hoeveel UV er in één pixel past), anders flikkeren ze
		vec2 w = fwidth(UV);
		vec2 lo = vec2(0.2, 0.25);
		vec2 hi = vec2(0.8, 0.8);
		vec2 r = smoothstep(lo - w, lo + w, f) * (1.0 - smoothstep(hi - w, hi + w, f));
		float raam = r.x * r.y;
		// Ver weg: ramen vervagen, anders krijg je een rommelig moirépatroon
		raam *= 1.0 - smoothstep(0.25, 0.5, max(w.x, w.y));
		float t = toeval(cel + UV2.x * 91.0);
		// Overdag: donker glas, bovenin wat lichter (alsof de lucht erin spiegelt)
		vec3 glas = mix(vec3(0.05, 0.07, 0.11), vec3(0.32, 0.42, 0.55), f.y * 0.7);
		// 's Nachts gaan er steeds meer lampen aan (warm geel, soms koel wit van een tv)
		float aan = step(t, 0.55 * nacht);
		vec3 lamp = mix(vec3(1.0, 0.72, 0.35), vec3(0.75, 0.85, 1.0), step(0.85, toeval(cel.yx + UV2.x)));
		ALBEDO = mix(muur, mix(glas, lamp * 0.5, aan), raam);
		ROUGHNESS = mix(0.85, 0.25, raam);
		// Ramen die aan zijn gaan ook gloeien (glow pikt alles boven de 1.0 op)
		EMISSION = lamp * raam * aan * (0.35 + 0.7 * t / max(0.55 * nacht, 0.01));
	}
}
"""

## Lichtvlek op de grond onder een lantaarn: "nep-licht" dat wordt opgeteld bij wat
## er al staat (blend_add). Veel goedkoper dan echte lampen.
const POEL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform float nacht = 0.0;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = pow(max(0.0, 1.0 - d), 2.0);
	ALBEDO = vec3(1.0, 0.78, 0.45) * 0.8;
	ALPHA = a * nacht;
}
"""

## Lampjes van auto's: de kleur komt uit het model, 's nachts gaan ze gloeien.
## Een alpha van 0.5 in de vertex color betekent "altijd aan" (zwaailichten), 0.25 = knipperlicht.
const AUTOLAMP_SHADER := """
shader_type spatial;

uniform float nacht = 0.0;

vec3 naar_lineair(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	vec3 c = naar_lineair(COLOR.rgb);
	ALBEDO = c;
	ROUGHNESS = 0.3;
	float altijd = step(COLOR.a, 0.75);
	float knipper = step(COLOR.a, 0.35);
	EMISSION = c * mix(0.1 + 3.0 * nacht, 2.5, altijd) * mix(1.0, step(0.75, fract(TIME * 1.1)), knipper);
}
"""

## Lichtbundel van koplampen op de weg (nep-licht, net als de lantaarnvlekken).
## UV.x loopt van de auto (0) naar het einde van de bundel (1), UV.y dwars erover.
const BUNDEL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;

uniform float nacht = 0.0;

void fragment() {
	float midden = 1.0 - abs(UV.y * 2.0 - 1.0);
	float a = pow(1.0 - UV.x, 1.4) * smoothstep(0.0, 0.7, midden) * smoothstep(0.0, 0.1, UV.x);
	ALBEDO = vec3(1.0, 0.93, 0.72) * 0.7;
	ALPHA = a * nacht;
}
"""

## De lucht: kleurverloop, zon, zonsondergang en 's nachts sterren en de maan.
## Godot tekent dit op een bol om de camera heen; EYEDIR is de kijkrichting.
const LUCHT_SHADER := """
shader_type sky;

uniform vec3 top_kleur : source_color = vec3(0.18, 0.44, 0.75);
uniform vec3 horizon_kleur : source_color = vec3(0.62, 0.8, 0.93);
uniform vec3 gloed_kleur : source_color = vec3(1.0, 0.55, 0.3);
uniform vec3 zon_kleur : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 zon_dir = vec3(0.0, 1.0, 0.0);   // richting naar de zon
uniform vec3 maan_dir = vec3(0.0, -1.0, 0.0);
uniform float gloed = 0.0;  // 0..1: hoe sterk de zonsondergang kleurt
uniform float nacht = 0.0;
uniform float wolken = 0.0;  // 0 = helder, 1 = helemaal grijs (regen)
uniform vec3 wolk_kleur : source_color = vec3(0.9, 0.92, 0.95);

float toeval(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

// "Value noise": vloeiende willekeurige heuvels, de basis voor wolken
float ruis(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = toeval(vec3(i, 0.0));
	float b = toeval(vec3(i + vec2(1.0, 0.0), 0.0));
	float c = toeval(vec3(i + vec2(0.0, 1.0), 0.0));
	float d = toeval(vec3(i + vec2(1.0, 1.0), 0.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 c = mix(horizon_kleur, top_kleur, sqrt(clamp(y, 0.0, 1.0)));
	if (y < 0.0) {
		c = mix(horizon_kleur, horizon_kleur * 0.6, clamp(-y * 3.0, 0.0, 1.0));
	}
	// Zonsondergang: oranje gloed laag aan de hemel, het felst aan de kant van de zon
	float naar_zon = max(dot(d, zon_dir), 0.0);
	float laag = 1.0 - clamp(abs(y) * 2.2, 0.0, 1.0);
	c = mix(c, gloed_kleur, gloed * clamp(pow(naar_zon, 4.0) + 0.3 * laag, 0.0, 1.0) * laag);
	// De zon zelf, met een stralenkrans
	float z = dot(d, zon_dir);
	c += zon_kleur * (smoothstep(0.9990, 0.9995, z) * mix(6.0, 2.0, gloed) + pow(naar_zon, 300.0) * 0.8 + pow(naar_zon, 20.0) * gloed * 0.5) * (1.0 - nacht * 0.9);
	if (!AT_CUBEMAP_PASS) {
		// Sterren: de hemel in vakjes verdelen en in een paar vakjes een sterretje zetten
		vec3 p = d * 140.0;
		vec3 cel = floor(p);
		float t = toeval(cel);
		float ster = step(0.99, t) * smoothstep(0.5, 0.1, length(fract(p) - 0.5));
		ster *= 0.6 + 0.4 * sin(TIME * (1.0 + t * 3.0) + t * 50.0);  // twinkelen
		c += vec3(0.9, 0.92, 1.0) * ster * smoothstep(0.5, 1.0, nacht) * (1.0 - gloed * 0.8) * smoothstep(0.02, 0.2, y) * 2.5;
		// De maan
		float m = dot(d, maan_dir);
		float vlek = toeval(floor(d * 900.0)) * 0.15;
		c += vec3(0.85, 0.88, 1.0) * (smoothstep(0.99955, 0.9998, m) * (1.3 - vlek)
			+ pow(max(m, 0.0), 120.0) * 0.12) * nacht;
		// Wolken: ruis op een plat vlak hoog boven de stad, die langzaam meedrijft
		if (y > 0.0) {
			vec2 uv = d.xz / (y + 0.08) * 0.7 + vec2(TIME * 0.012, TIME * 0.005);
			float w = ruis(uv) * 0.55 + ruis(uv * 2.3) * 0.3 + ruis(uv * 5.1) * 0.15;
			float dekking = smoothstep(0.62 - 0.4 * wolken, 0.82 - 0.2 * wolken, w);
			dekking *= smoothstep(0.0, 0.12, y);  // vlak bij de horizon vervagen
			c = mix(c, wolk_kleur * (0.8 + 0.35 * w), dekking * 0.92);
		}
	}
	// Bewolkt: de hele lucht wordt grijzer
	c = mix(c, wolk_kleur * mix(0.95, 0.8, clamp(y, 0.0, 1.0)), wolken * 0.75);
	COLOR = c;
}
"""

## Water: golfjes in de normaal (het vlak zelf blijft plat, dat is goedkoop),
## glinsteringen van de zon en schuim langs het strand.
const WATER_SHADER := """
shader_type spatial;

uniform vec3 diep : source_color = vec3(0.05, 0.25, 0.5);
uniform vec3 ondiep : source_color = vec3(0.1, 0.42, 0.62);
uniform vec3 lucht : source_color = vec3(0.62, 0.8, 0.93);
uniform vec2 midden = vec2(0.0);   // midden van de stad (meters)
uniform vec2 kust = vec2(1e9);     // halve breedte en hoogte van het strand (meters); 1e9 = geen schuim
uniform float nacht = 0.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Een golf: geeft de helling (afgeleide) terug, daar maken we de normaal van
vec2 golf(vec2 p, vec2 dir, float freq, float hoog, float snel) {
	return dir * cos(dot(p, dir) * freq + TIME * snel) * freq * hoog;
}

void fragment() {
	vec2 p = wpos.xz;
	float afstand = length(wpos - CAMERA_POSITION_WORLD);
	// Ver weg de golfjes uitdoven, anders gaan ze flikkeren
	float fijn = exp(-afstand / 60.0);
	vec2 g = golf(p, normalize(vec2(1.0, 0.3)), 0.35, 0.10, 1.1);
	g += golf(p, normalize(vec2(-0.4, 1.0)), 0.55, 0.06, 1.6);
	g += golf(p, normalize(vec2(0.7, -0.8)), 1.3, 0.025 * fijn, 2.3) ;
	g += golf(p, normalize(vec2(-1.0, -0.2)), 2.1, 0.015 * fijn, 3.1);
	g += golf(p, normalize(vec2(0.2, 1.0)), 3.7, 0.008 * fijn, 4.0);
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Fresnel: schuin kijken = meer lucht weerspiegeld
	float fres = pow(1.0 - clamp(dot(n, normalize(CAMERA_POSITION_WORLD - wpos)), 0.0, 1.0), 4.0);
	vec3 kleur = mix(diep, ondiep, 0.5 + 0.5 * sin(p.x * 0.05 + p.y * 0.04));
	kleur = mix(kleur, lucht, fres * 0.45);

	// Schuim langs het strand: een witte rand die heen en weer schuift
	vec2 q = abs(p - midden);
	float rand = max(q.x - kust.x, q.y - kust.y);
	float schuim = smoothstep(1.6, 0.0, rand + 0.3 * sin(TIME * 1.3 + (q.x + q.y) * 0.4));
	schuim *= 0.6 + 0.4 * sin(p.x * 3.0 + p.y * 2.0 + TIME * 2.0);
	kleur = mix(kleur, vec3(0.95), clamp(schuim, 0.0, 1.0) * (1.0 - nacht * 0.6));

	ALBEDO = kleur * (1.0 - nacht * 0.5);
	ROUGHNESS = 0.12;
	SPECULAR = 0.35;
}
"""

## Bomen: gewone belichting met vertex colors, maar als een boom tussen de camera en
## jou in staat, wordt hij doorzichtig (met een rasterpatroon). Dan zit de camera er
## in bochten niet in vast en verdwijnt je auto niet achter een boom.
const BOOM_SHADER := """
shader_type spatial;

uniform vec3 speler = vec3(0.0);  // waar jij bent (meters), gezet door wereld_3d

varying vec3 wpos;

vec3 naar_lineair(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Afstand van dit stukje boom tot de lijn camera -> speler
	vec3 a = CAMERA_POSITION_WORLD;
	vec3 ab = speler - a;
	float t = clamp(dot(wpos - a, ab) / max(dot(ab, ab), 0.001), 0.0, 1.0);
	float d = length(wpos - (a + ab * t));
	float zicht = clamp((d - 1.2) / 2.5, 0.0, 1.0);
	// 4x4 rasterpatroon: hoe dichter bij de lijn, hoe meer pixels we weglaten
	vec2 f = mod(floor(FRAGCOORD.xy), 4.0);
	float drempel = (mod(f.x + f.y * 2.0, 4.0) * 4.0 + mod(f.y + f.x * 3.0, 4.0)) / 16.0;
	if (zicht < drempel + 0.03) {
		discard;
	}
	ALBEDO = naar_lineair(COLOR.rgb);
	ROUGHNESS = 0.9;
}
"""

## De grond (wegen, stoepen, gras): de kaart als plaatje, maar als het regent wordt hij
## donkerder en glimmender, en op de weg komen plassen die de lucht weerspiegelen.
const GROND_SHADER := """
shader_type spatial;

uniform sampler2D kaart : filter_linear_mipmap_anisotropic;  // gewone sRGB-kleuren, zie naar_lineair
uniform float nat = 0.0;
uniform vec3 lucht : source_color = vec3(0.6, 0.7, 0.8);

varying vec3 wpos;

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

vec3 naar_lineair(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 srgb = texture(kaart, UV).rgb;
	vec3 c = naar_lineair(srgb);
	ROUGHNESS = 1.0;
	SPECULAR = 0.5;
	if (nat > 0.0) {
		// Plassen alleen op de weg (die is donker, dus: lage helderheid)
		float weg = 1.0 - smoothstep(0.3, 0.42, dot(srgb, vec3(0.3, 0.55, 0.15)));
		float r = ruis(wpos.xz * 0.3) * 0.7 + ruis(wpos.xz * 1.1) * 0.3;
		float plas = smoothstep(0.6, 0.66, r) * weg * smoothstep(0.3, 0.9, nat);
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		c *= 1.0 - 0.3 * nat;  // nat = donkerder
		c = mix(c, lucht * 0.6, plas * (0.35 + 0.65 * fres));
		ROUGHNESS = mix(1.0, 0.45, nat) * (1.0 - 0.85 * plas);
		SPECULAR = 0.5 + 0.3 * nat;
	}
	ALBEDO = c;
}
"""

## Regen: duizenden dunne streepjes in een doos rond de camera. Alles gebeurt in de
## vertex shader (vallen, en terugspringen naar boven), dus het kost geen rekenwerk in GDScript.
## VERTEX = willekeurige plek in de doos (0..1), UV = hoek van het streepje, COLOR.a = toeval.
const REGEN_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;

uniform float regen = 0.0;   // hoeveel van de streepjes zichtbaar zijn
uniform float licht = 1.0;
const vec3 DOOS = vec3(26.0, 16.0, 26.0);
const vec3 VAL = vec3(1.6, -11.0, 0.6);  // meters per seconde (een beetje wind)

void vertex() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 p = VERTEX * DOOS + VAL * TIME;
	p = mod(p - cam + DOOS * 0.5, DOOS) + cam - DOOS * 0.5;  // altijd rond de camera
	vec3 rechts = normalize(INV_VIEW_MATRIX[0].xyz);
	p += rechts * (UV.x - 0.5) * 0.025 + normalize(VAL) * UV.y * 0.7;
	if (COLOR.a > regen) {
		p = vec3(0.0, -1000.0, 0.0);  // dit streepje doet nu niet mee
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.75, 0.8, 0.9) * licht;
	ALPHA = 0.32 * (1.0 - UV.y * 0.6);
}
"""

## Bliksemschicht: fel blauwwit, door de mist heen zichtbaar, en feller dan 1.0 zodat de gloed hem oppikt.
const SCHICHT_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float flits = 0.0;

void fragment() {
	float midden = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = vec3(0.8, 0.85, 1.0) * (1.0 + 3.0 * midden) * flits;
	ALPHA = smoothstep(0.0, 0.5, midden) * min(flits * 2.0, 1.0);
}
"""

@export var spel: Spel

var camera: Camera3D
var _speler_model: MeshInstance3D
var _speler_sleutel := ""            ## welk automodel de speler nu heeft
var _poppetje: MeshInstance3D        ## jij te voet
var _geparkeerd_modellen: Array[MeshInstance3D] = []
var _ped_shirts: MultiMeshInstance3D  ## alle shirts van voetgangers (elk een eigen kleur)
var _ped_rest: MultiMeshInstance3D    ## de rest van de voetgangers (huid, broek, haar)
var _tekst_labels: Array[Label3D] = []
var _politie_modellen: Array[MeshInstance3D] = []
var _ballon_modellen: Array[MeshInstance3D] = []
var _olie_modellen: Array[MeshInstance3D] = []
var _rook_modellen: Array[MeshInstance3D] = []
var _winkel_ring: MeshInstance3D
const MAX_PEDS := 150
var _auto_modellen: Array[MeshInstance3D] = []
var _munten: MultiMeshInstance3D
var _doel_baken: MeshInstance3D
var _kleur_mat: StandardMaterial3D  ## één materiaal dat de kleuren uit het model haalt
var _auto_meshes := {}               ## kant-en-klare automodellen, per type en kleur
var _doos_arrays: Array              ## de hoekpunten van een kubus van 1 x 1 x 1
var _cam_hoek := 0.0
var cam_hoek := 0.0                  ## voor de richtingspijl in de HUD
var _cam_nieuw := true
var _pool_3d := {}                   ## sleutel -> Node3D (zie _zet)
var _beeld := 0                      ## telt de beeldjes, om ongebruikte modellen te verbergen
var _zon: DirectionalLight3D
var _env: Environment
var _lucht: ShaderMaterial             ## de lucht (zie LUCHT_SHADER)
var _water_mat: ShaderMaterial        ## zee en vijvers (zie WATER_SHADER)
var _lucht_uur := -99.0               ## voor welk uur de lucht het laatst is bijgewerkt
var _lucht_weer := -1.0               ## en voor welk weer
var _grond_mat: ShaderMaterial        ## zie GROND_SHADER
var _regen_mat: ShaderMaterial        ## zie REGEN_SHADER
var _regen: MeshInstance3D
var _schicht: MeshInstance3D          ## de bliksemschicht (wordt bij elke inslag opnieuw gemaakt)
var _schicht_mat: ShaderMaterial
var _schicht_nr := 0
var _mist_kleur := Color.WHITE         ## fog-kleur zonder bliksem
var _koplamp: OmniLight3D
var _gevel_mat: ShaderMaterial       ## muren met ramen (zie GEVEL_SHADER)
var _lamp_mat: StandardMaterial3D    ## de kapjes van de lantaarnpalen
var _poel_mat: ShaderMaterial        ## de lichtvlekken onder de lantaarns
var _lampen: MeshInstance3D
var _autolamp_mat: ShaderMaterial    ## koplampen, achterlichten en zwaailichten
var _bundel_mat: ShaderMaterial      ## lichtbundels van koplampen op de weg
var _koplamp_spot: SpotLight3D       ## echte koplamp van jouw auto ('s nachts)
var _poelen: MeshInstance3D
var _poppetje_sleutel := ""
var _vorige_loop_fase := 0.0
var _zwaai := 0.0                     ## hoe ver de benen zwaaien (0 = stil, 1 = rennen)
var _rotor: MeshInstance3D            ## de grote wieken van jouw heli (draaien)
var _staartrotor: MeshInstance3D
var _rotor_hoek := 0.0
var _boom_mat: ShaderMaterial        ## alle bomen (zie BOOM_SHADER)


func _ready() -> void:
	_kleur_mat = StandardMaterial3D.new()
	_kleur_mat.vertex_color_use_as_albedo = true
	_kleur_mat.vertex_color_is_srgb = true
	_kleur_mat.roughness = 0.85
	var kubus := BoxMesh.new()
	_doos_arrays = kubus.get_mesh_arrays()

	_maak_materialen()
	_maak_omgeving()
	_maak_grond()
	_maak_stad()
	_maak_voertuigen()
	_maak_munten()
	_maak_voetgangers()
	_maak_winkel_ring()
	_maak_schijven()
	var deeltjes := preload("res://scripts/deeltjes_3d.gd").new()
	deeltjes.spel = spel
	add_child(deeltjes)
	camera = Camera3D.new()
	camera.fov = 60
	camera.far = 500
	add_child(camera)


func _enter_tree() -> void:
	_cam_nieuw = true  # camera meteen achter de auto zetten na het wisselen


func _process(delta: float) -> void:
	# Verkeer: alleen zichtbaar maken wat in de buurt is (scheelt rekenwerk)
	for i in spel.autos.size():
		var c := spel.autos[i]
		var model := _auto_modellen[i]
		var p := Vector2(c.x, c.y)
		model.visible = p.distance_squared_to(spel.pos) < 1600 * 1600
		if model.visible:
			_zet_op(model, p, c.a)
	_werk_speler_bij()
	_werk_geparkeerd_bij()
	_werk_voetgangers_bij()
	_werk_teksten_bij()
	_werk_politie_bij()
	_werk_gadgets_bij()
	_werk_extra_bij()
	_werk_dag_nacht_bij()
	_winkel_ring.rotation.y += delta

	# Muntjes laten ronddraaien
	var draai := Basis.from_euler(Vector3(PI / 2, Time.get_ticks_msec() / 1000.0 * 3.0, 0))
	for i in spel.munten.size():
		_munten.multimesh.set_instance_transform(i, Transform3D(draai, naar_3d(spel.munten[i], 14)))

	# Lichtbaken boven het doel (missie, taxiklant of pakketje)
	var doel = spel.m_doel if spel.m_doel != null else (spel.rit.doel if spel.rit != null else (spel.doel if spel.heeft_doel and spel.missie == null else null))
	_doel_baken.visible = doel != null
	if doel != null:
		_doel_baken.position = naar_3d(doel, 200)
		var mat: StandardMaterial3D = _doel_baken.material_override
		var kl := Color("#c77dff") if spel.m_doel != null else (Color("#7dff8a") if spel.rit != null else (Color("#ff8a1f") if spel.fase == 0 else Color("#7dff8a")))
		mat.albedo_color = Color(kl, 0.35)

	_volg_camera(delta)


## Zet een 2D-positie (pixels) om naar een 3D-positie (meters).
func naar_3d(p: Vector2, hoogte := 0.0) -> Vector3:
	return Vector3(p.x * S, hoogte * S, p.y * S)


func _zet_op(model: Node3D, p: Vector2, hoek: float) -> void:
	model.position = naar_3d(p)
	if spel.stad.tegel_op(p) == Stad.WATER:
		model.position.y = -0.35  # half onder water
	model.rotation.y = -hoek  # de modellen kijken langs +x, net als in 2D


func _werk_speler_bij() -> void:
	var lopen: bool = spel.te_voet and spel.gevangenis == null and spel.boot_rit == null and not (spel.trein_rit != null and spel.trein_rit.fase == "rit")
	_speler_model.visible = not spel.te_voet and spel.gevangenis == null
	_poppetje.visible = lopen
	if lopen:
		var o: Dictionary = spel.outfit
		var sl := "%s %s %s" % [o.shirt, o.pants, o.hair]
		if sl != _poppetje_sleutel:
			_poppetje_sleutel = sl
			maak_pop(_poppetje, Color(o.shirt), Color(o.pants), Color(o.hair), POP_SCHAAL)
		_zet_op(_poppetje, spel.pos, spel.hoek)
		# Benen en armen zwaaien als je loopt, verder en sneller als je rent
		var loopt: bool = spel.loop_fase != _vorige_loop_fase
		_vorige_loop_fase = spel.loop_fase
		var rent: bool = spel.in_turbo and spel.turbo > 0.02
		_zwaai = move_toward(_zwaai, (1.0 if rent else 0.6) if loopt else 0.0, 0.12)
		zwaai_pop(_poppetje, spel.loop_fase * 0.25, _zwaai)
		# een klein huppeltje tijdens het lopen
		_poppetje.position.y += absf(sin(spel.loop_fase * 0.25)) * (2.5 if rent else 1.5) * S * _zwaai
		if spel.parachute >= 0:
			_poppetje.position.y = spel.parachute * 160 * S
		elif spel.op_dak:
			_poppetje.position.y = 120 * S
		elif spel.perron >= 0:
			_poppetje.position.y = spel.station_hoogte() * S
		elif spel.klimt:
			_poppetje.position.y = spel.klim * 42 * S  # omhoog langs het hek (de bovenste leuning zit op 40)
		return
	if not _speler_model.visible:
		return
	# Ander soort auto gestolen? Dan een ander model laten zien
	var sleutel := "%s %s %s" % [spel.soort, spel.auto_type, spel.auto_kleur.to_html()]
	if sleutel != _speler_sleutel:
		_speler_sleutel = sleutel
		_speler_model.mesh = _voertuig_mesh(spel.soort, spel.auto_type, spel.auto_kleur, true)
	_zet_op(_speler_model, spel.pos, spel.hoek)
	# Heli-wieken: langzaam op de grond, heel snel in de lucht
	var heli: bool = spel.soort == "heli"
	_rotor.visible = heli
	_staartrotor.visible = heli
	if heli:
		_rotor_hoek += (0.9 if spel.hoogte > 0 else 0.25)
		_rotor.rotation.y = _rotor_hoek
		_staartrotor.rotation.z = _rotor_hoek * 1.6
	if Spel.is_lucht(spel.soort):
		_speler_model.position.y = (spel.hoogte * 160 + 6) * S


## Zorgt dat er net zoveel geparkeerde automodellen zijn als geparkeerde auto's.
func _werk_geparkeerd_bij() -> void:
	var lijst: Array = spel.geparkeerd.duplicate()
	if spel.mijn_auto != null:
		lijst.append(spel.mijn_auto)
	while _geparkeerd_modellen.size() < lijst.size():
		var mi := MeshInstance3D.new()
		add_child(mi)
		_geparkeerd_modellen.append(mi)
	for i in _geparkeerd_modellen.size():
		var mi := _geparkeerd_modellen[i]
		mi.visible = i < lijst.size()
		if mi.visible:
			var a: Dictionary = lijst[i]
			mi.mesh = _voertuig_mesh(a.get("soort", "auto"), a.type, a.kleur, is_same(a, spel.mijn_auto))
			_zet_op(mi, a.pos, a.hoek)


func _volg_camera(delta: float) -> void:
	var p := spel.pos
	var a := spel.hoek
	var alt := 0.0
	var J = spel.gevangenis
	if J != null and spel.kamer == "":
		p = Vector2(J.x, J.y)
		a = J.a
	elif spel.rc != null:
		p = Vector2(spel.rc.x, spel.rc.y)
		a = spel.rc.a
		alt = 70.0
	elif not spel.te_voet and Spel.is_lucht(spel.soort):
		alt = spel.hoogte * 160
	elif spel.te_voet and spel.parachute >= 0:
		alt = spel.parachute * 160
	elif spel.te_voet and spel.op_dak:
		alt = 120
	elif spel.te_voet and spel.perron >= 0:
		alt = spel.station_hoogte()
	var in_trein: bool = spel.trein_rit != null and spel.trein_rit.fase == "rit"
	if in_trein:
		# In de trein: de camera hangt boven de trein en kijkt in de rijrichting
		var sp: Dictionary = spel.spoor_punt(spel.trein_rit.tr.s)
		p = sp.p
		a = Vector2(sp.n.y, -sp.n.x).angle()
		alt = 46
	if _cam_nieuw:
		_cam_hoek = a
	var lucht := not spel.te_voet and Spel.is_lucht(spel.soort)
	# Langzaam meedraaien met de auto (te voet wat sneller)
	var draaisnelheid := 0.88 if spel.te_voet else 0.92
	_cam_hoek += wrapf(a - _cam_hoek, -PI, PI) * (1.0 - pow(draaisnelheid, delta * 60))
	cam_hoek = _cam_hoek
	var afstand := 90.0 if spel.te_voet else (200.0 if lucht else 130.0)
	var hoogte := 55.0 if spel.te_voet else (100.0 if lucht else 70.0)
	if in_trein:
		afstand = 45.0   # vlak achter de trein
		hoogte = 34.0
	var doel := Vector3(
		(p.x - cos(_cam_hoek) * afstand) * S,
		(alt + hoogte) * S,
		(p.y - sin(_cam_hoek) * afstand) * S)
	if _cam_nieuw:
		camera.position = doel
		_cam_nieuw = false
	else:
		camera.position = camera.position.lerp(doel, 1.0 - pow(0.8, delta * 60))
	if in_trein:
		camera.look_at(naar_3d(p + Vector2.from_angle(_cam_hoek) * 300, alt + 14))  # ver vooruit kijken
	else:
		camera.look_at(naar_3d(p, alt + 12))
	_boom_mat.set_shader_parameter("speler", naar_3d(p, alt + 12))
	_koplamp.position = naar_3d(p + Vector2.from_angle(a) * 60, alt + 40)
	# In een auto schijnt de koplamp vooruit en een beetje omlaag
	var voor := Vector2.from_angle(a)
	_koplamp_spot.position = naar_3d(p + voor * 18, alt + 14)
	if lucht and alt > 1:
		# Landingslicht: schuin omlaag, naar de grond voor je
		_koplamp_spot.look_at(naar_3d(p + voor * (120 + alt * 0.4), 0), Vector3.UP)
		_koplamp_spot.spot_range = (alt * 1.6 + 260) * S
	else:
		_koplamp_spot.look_at(naar_3d(p + voor * 220, alt), Vector3.UP)
		_koplamp_spot.spot_range = 360 * S


# ------------------------------------------------------------------ bouwstenen

## Voegt een vorm (kubus, cilinder...) met een kleur toe aan een SurfaceTool.
func _voeg_toe(st: SurfaceTool, arrays: Array, kleur: Color, xf: Transform3D) -> void:
	var punten: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normalen: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indexen: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in indexen:
		st.set_color(kleur)
		st.set_normal((xf.basis * normalen[i]).normalized())
		st.add_vertex(xf * punten[i])


## Een doos van `maat` (in pixels) met het midden op `plek` (in pixels).
func _doos(st: SurfaceTool, maat: Vector3, kleur: Color, plek: Vector3) -> void:
	_voeg_toe(st, _doos_arrays, kleur, Transform3D(Basis.from_scale(maat * S), plek * S))


func _cilinder_arrays(onder: float, boven: float, hoogte: float, zijden := 10) -> Array:
	var c := CylinderMesh.new()
	c.bottom_radius = onder * S
	c.top_radius = boven * S
	c.height = hoogte * S
	c.radial_segments = zijden
	c.rings = 1
	return c.get_mesh_arrays()


## Maakt het model af en geeft het het gewone kleurenmateriaal mee.
## Dan heeft de MeshInstance geen material_override nodig, en kan een model
## ook delen met een ander materiaal hebben (zoals de lampjes van auto's).
func _commit(st: SurfaceTool) -> ArrayMesh:
	st.set_material(_kleur_mat)
	return st.commit()


func _maak_mesh_instance(st: SurfaceTool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _kleur_mat
	return mi


func _bord(tekst: String, kleur: Color, plek_px: Vector3) -> void:
	var label := Label3D.new()
	label.text = tekst
	label.font_size = 96
	label.outline_size = 24
	label.outline_modulate = kleur.darkened(0.2)
	label.pixel_size = 0.02
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = plek_px * S
	add_child(label)


## Een gebouw met ramen: zoals _doos, maar met UV's die tellen in ramen en verdiepingen.
func _gebouw(st: SurfaceTool, maat: Vector3, kleur: Color, plek: Vector3, zaad: float) -> void:
	var m := maat * S
	var ramen_x := maxf(1, roundf(m.x / 2.6))
	var ramen_z := maxf(1, roundf(m.z / 2.6))
	var verdiepingen := maxf(1, floorf(m.y / 2.6))
	var punten: PackedVector3Array = _doos_arrays[Mesh.ARRAY_VERTEX]
	var normalen: PackedVector3Array = _doos_arrays[Mesh.ARRAY_NORMAL]
	var xf := Transform3D(Basis.from_scale(m), plek * S)
	for i: int in _doos_arrays[Mesh.ARRAY_INDEX]:
		var p := punten[i]
		var n := normalen[i]
		var muur := absf(n.y) < 0.5
		# Op een muur langs x tellen we ramen langs z, en andersom
		var u := (p.z + 0.5) * ramen_z if absf(n.x) > 0.5 else (p.x + 0.5) * ramen_x
		st.set_color(kleur)
		st.set_uv(Vector2(u, (p.y + 0.5) * verdiepingen))
		st.set_uv2(Vector2(zaad, 1.0 if muur else 0.0))
		st.set_normal(n)
		st.add_vertex(xf * p)


# ------------------------------------------------------------------ Oost

## De witte vakken van de grote parkeerplaats in de grondtextuur.
func _teken_parkeerplaats_in(img: Image) -> void:
	var k := float(PX) / T
	var naar := func(r: Rect2) -> Rect2i: return Rect2i(Vector2i(r.position * k), Vector2i((r.size * k).ceil().max(Vector2.ONE)))
	var r := Rect2(Vector2(Stad.PARKEERPLAATS.position) * T, Vector2(Stad.PARKEERPLAATS.size) * T)
	var wit := Color("#d8d8d0")
	for v in Spel.parkeervakken():
		var p: Vector2 = v[0]
		img.fill_rect(naar.call(Rect2(p.x - 18, p.y - 23, 3, 46)), wit)
	for y in [r.position.y + 53, r.position.y + 263]:
		img.fill_rect(naar.call(Rect2(r.position.x + 6, y - 2, r.size.x - 12, 3)), wit)


## Tuinen, landingsbanen en taxilijnen van Oost in de grondtextuur.
func _teken_oost_in(img: Image) -> void:
	var k := float(PX) / T  # pixels in de stad -> pixels in de textuur
	var naar := func(r: Rect2) -> Rect2i: return Rect2i(Vector2i(r.position * k), Vector2i((r.size * k).ceil()))
	for t: Rect2 in spel.stad.tuinen:
		img.fill_rect(naar.call(t), Color("#5fb35a"))
		var m := t.get_center()
		img.fill_rect(naar.call(Rect2(m.x - 3, t.position.y, 6, t.size.y)), Color("#2f7a3a"))
		img.fill_rect(naar.call(Rect2(t.position.x, m.y - 3, t.size.x, 6)), Color("#2f7a3a"))
	var velden := [[Stad.LH_BAAN, Stad.LUCHTHAVEN, Color("#ffd23f")]]
	if Spel.thuisland():
		velden.append([Stad.BASIS_BAAN, Stad.BASIS, Color("#7dff8a")])
	for info in velden:
		var baan := Rect2(info[0].position * T, info[0].size * T)
		img.fill_rect(naar.call(baan), Color("#2b2f36"))
		var mx := baan.get_center().x
		for y in range(int(baan.position.y) + 200, int(baan.end.y) - 200, 90):
			img.fill_rect(naar.call(Rect2(mx - 4, y, 8, 50)), Color.WHITE)
		for kant in [baan.position.y + 30, baan.end.y - 130]:
			for j in 8:
				img.fill_rect(naar.call(Rect2(baan.position.x + 16 + j * 26, kant, 14, 100)), Color.WHITE)
		for x in [baan.position.x + 4, baan.end.x - 8]:
			img.fill_rect(naar.call(Rect2(x, baan.position.y, 4, baan.size.y)), Color.WHITE)
		var gebied := Rect2(info[1].position * T, info[1].size * T)
		for j in 4:
			var y: float = gebied.position.y + (8.5 + j * 8) * T
			img.fill_rect(naar.call(Rect2(gebied.position.x + 5.5 * T, y - 2, baan.position.x - gebied.position.x - 5.5 * T, 4)), info[2])
		img.fill_rect(naar.call(Rect2(baan.position.x - T - 2, gebied.position.y + 3 * T, 4, gebied.size.y - 6 * T)), info[2])


## De gebouwen van Oost: wolkenkrabbers, huizen met een schuin dak, de terminal,
## verkeerstorens en hangars met een gebogen dak. Plus bomen in de tuinen.
func _maak_oost(st: SurfaceTool, gevels: SurfaceTool, bomen: SurfaceTool) -> void:
	var kroon := _cilinder_arrays(1, 0, 1, 8)
	var stam := _cilinder_arrays(3, 4, 14, 6)
	for e in spel.stad.extra:
		var r: Rect2 = e.rect
		var h: float = e.h
		var m := r.get_center()
		var kleur: Color = e.kleur
		var zaad: float = e.zaad
		match e.soort:
			"toren":
				if zaad > 0.6:
					# Trapsgewijs: een brede onderkant en een smallere bovenkant
					_gebouw(gevels, Vector3(r.size.x, h * 0.55, r.size.y), kleur, Vector3(m.x, h * 0.275, m.y), zaad)
					_doos(st, Vector3(r.size.x + 2, 3, r.size.y + 2), e.dak, Vector3(m.x, h * 0.55, m.y))
					_gebouw(gevels, Vector3(r.size.x - 36, h, r.size.y - 36), kleur.lightened(0.08), Vector3(m.x, h / 2, m.y), zaad + 0.3)
				else:
					_gebouw(gevels, Vector3(r.size.x, h, r.size.y), kleur, Vector3(m.x, h / 2, m.y), zaad)
				_doos(st, Vector3(r.size.x - 10, 5, r.size.y - 10), e.dak, Vector3(m.x, h + 1, m.y))
				if zaad < 0.35 and minf(r.size.x, r.size.y) > 120:
					_voeg_toe(st, _cilinder_arrays(42, 42, 2, 20), Color("#2b2f38"), Transform3D(Basis(), Vector3(m.x, h + 4, m.y) * S))
					_voeg_toe(st, _cilinder_arrays(30, 30, 2.4, 20), Color("#ffd23f"), Transform3D(Basis(), Vector3(m.x, h + 4, m.y) * S))
					_voeg_toe(st, _cilinder_arrays(26, 26, 2.8, 20), Color("#2b2f38"), Transform3D(Basis(), Vector3(m.x, h + 4, m.y) * S))
				elif zaad < 0.6:
					_doos(st, Vector3(4, 70, 4), Color("#9aa1ab"), Vector3(m.x, h + 38, m.y))  # antenne
					_doos(st, Vector3(7, 4, 7), Color("#e8412c"), Vector3(m.x, h + 74, m.y))
			"huis":
				_gebouw(gevels, Vector3(r.size.x, h, r.size.y), kleur, Vector3(m.x, h / 2, m.y), zaad)
				_schuin_dak(st, r.grow(5), h, r.size.y * 0.45, e.dak)
				_doos(st, Vector3(10, 22, 10), Color("#7a3b2b"), Vector3(r.position.x + 5 + r.size.x * (0.2 + 0.5 * zaad), h + 14, r.position.y + 12))
				# Een boom in de tuin achter het huis
				var boven := fposmod(r.position.y - 3 * T, 8 * T) < 2 * T  # huis in de bovenste helft: boom erachter (eronder)
				var bp := Vector2(r.position.x + r.size.x * (0.15 + 0.7 * zaad), r.end.y + 22 if boven else r.position.y - 20)
				var bh := 34.0 + zaad * 16
				_voeg_toe(bomen, stam, Color("#7a5230"), Transform3D(Basis(), Vector3(bp.x, 7, bp.y) * S))
				_voeg_toe(bomen, kroon, Color("#3f9b4f"), Transform3D(Basis.from_scale(Vector3(13, bh, 13)), Vector3(bp.x, 12 + bh / 2, bp.y) * S))
			"fastfood":
				_gebouw(gevels, Vector3(r.size.x, h, r.size.y), kleur, Vector3(m.x, h / 2, m.y), 0.77)
				_doos(st, Vector3(r.size.x + 10, 8, r.size.y + 10), e.dak, Vector3(m.x, h + 2, m.y))      # gele dakrand
				_doos(st, Vector3(r.size.x * 0.6, 4, 14), Color("#ffd23f"), Vector3(m.x, h * 0.75, r.position.y - 6))  # luifel boven de deur
				_doos(st, Vector3(6, 150, 6), Color("#9aa1ab"), Vector3(r.position.x + 20, 75, r.position.y - 12))     # paal
				_voeg_toe(st, _cilinder_arrays(26, 26, 8, 16), Color("#d9a441"), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(r.position.x + 20, 160, r.position.y - 12) * S))
				_voeg_toe(st, _cilinder_arrays(27, 27, 5, 16), Color("#7a3b2b"), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(r.position.x + 20, 160, r.position.y - 6) * S))
				_bord("TURBO BURGER", Color("#e8412c"), Vector3(m.x, h + 40, m.y))
			"depot", "winkelcentrum", "gym", "politie", "ziekenhuis", "gevangenis":
				_gebouw(gevels, Vector3(r.size.x, h, r.size.y), kleur, Vector3(m.x, h / 2, m.y), zaad)
				_doos(st, Vector3(r.size.x + 10, 8, r.size.y + 10), e.dak, Vector3(m.x, h + 2, m.y))   # dakrand
				if e.soort == "winkelcentrum":
					_doos(st, Vector3(80, 24, 50), Color("#9fd8ff"), Vector3(m.x, h + 14, m.y))         # glazen koepel
				elif e.soort == "depot":
					for k in 4:
						_doos(st, Vector3(26, 20, 22), Color("#c08a4a"), Vector3(r.position.x + 37 + k * 40, h + 12, r.position.y + 41))
				elif e.soort == "politie":
					_doos(st, Vector3(r.size.x + 1, 14, r.size.y + 1), Color("#f8fafc"), Vector3(m.x, h * 0.55, m.y))   # witte band
					_doos(st, Vector3(16, 12, 16), Color("#60a5fa"), Vector3(m.x, h + 12, m.y))                     # zwaailicht
				elif e.soort == "ziekenhuis":
					_voeg_toe(st, _cilinder_arrays(46, 46, 3, 20), Color("#2b2f38"), Transform3D(Basis(), Vector3(m.x, h + 6, m.y) * S))
					_doos(st, Vector3(56, 2, 18), Color("#e8412c"), Vector3(m.x, h + 8, m.y))
					_doos(st, Vector3(18, 2, 56), Color("#e8412c"), Vector3(m.x, h + 8, m.y))
				elif e.soort == "gevangenis":
					var wm := Rect2(r.position - Vector2(14, 14), r.size + Vector2(28, 28))   # hoge muur eromheen
					for zij in [[Vector3(wm.size.x, 40, 6), Vector3(m.x, 20, wm.position.y)], [Vector3(wm.size.x, 40, 6), Vector3(m.x, 20, wm.end.y)],
							[Vector3(6, 40, wm.size.y), Vector3(wm.position.x, 20, m.y)], [Vector3(6, 40, wm.size.y), Vector3(wm.end.x, 20, m.y)]]:
						_doos(st, zij[0], Color("#9ca3af"), zij[1])
				var naam: String = {"depot": "PAKKETDEPOT", "winkelcentrum": "WINKELCENTRUM", "gym": "SPORTSCHOOL",
					"politie": "POLITIE", "ziekenhuis": "ZIEKENHUIS", "gevangenis": "GEVANGENIS"}[e.soort]
				_bord(naam, e.dak, Vector3(m.x, h + 46, m.y))
			"villa":
				var huis := Rect2(r.position, Vector2(r.size.x * 0.62, r.size.y))
				var hm := huis.get_center()
				_gebouw(gevels, Vector3(huis.size.x, h, huis.size.y), kleur, Vector3(hm.x, h / 2, hm.y), 0.81)
				_doos(st, Vector3(huis.size.x + 16, 5, huis.size.y + 16), e.dak, Vector3(hm.x, h + 2, hm.y))   # plat dak met overstek
				var bad := Rect2(r.position.x + r.size.x * 0.66, r.position.y + 30, r.size.x * 0.3, r.size.y - 60)
				var bm := bad.get_center()
				_doos(st, Vector3(bad.size.x + 12, 3, bad.size.y + 12), Color("#e9e4d8"), Vector3(bm.x, 1.5, bm.y))
				_doos(st, Vector3(bad.size.x, 3.4, bad.size.y), Color("#38bdf8"), Vector3(bm.x, 1.7, bm.y))
				for k in 3:
					_doos(st, Vector3(12, 4, 26), Color("#ff7ab0") if k % 2 else Color("#ffd23f"), Vector3(bad.position.x + 10 + k * 18, 3, bad.end.y + 23))
				_bord("VILLA BRAM", Color("#111827"), Vector3(hm.x, h + 40, hm.y))
			"rhuis":
				_gebouw(gevels, Vector3(r.size.x, h, r.size.y), kleur, Vector3(m.x, h / 2, m.y), zaad)
				_schuin_dak(st, r.grow(5), h, r.size.y * 0.45, e.dak)
				_doos(st, Vector3(18, 30, 18), Color("#5b3a29"), Vector3(r.position.x + r.size.x * 0.75, h + 22, r.position.y + 30))
				_bord("HUIS VAN RONNIE" if spel.ronnie_huis else "TE KOOP", Color("#c2410c"), Vector3(m.x, h + r.size.y * 0.45 + 30, m.y))
			"terminal":
				_gebouw(gevels, Vector3(r.size.x, h, r.size.y), kleur, Vector3(m.x, h / 2, m.y), 0.21)
				_doos(st, Vector3(r.size.x + 16, 5, r.size.y + 8), Color("#9aa1ab"), Vector3(m.x, h + 2, m.y))
				_bord("LUCHTHAVEN", Color("#2f80ed"), Vector3(m.x, h + 40, m.y))
			"verkeerstoren":
				_voeg_toe(st, _cilinder_arrays(r.size.x * 0.32, r.size.x * 0.26, h - 30), Color("#d1d5db"), Transform3D(Basis(), Vector3(m.x, (h - 30) / 2, m.y) * S))
				_doos(st, Vector3(r.size.x + 14, 24, r.size.y + 14), e.dak, Vector3(m.x, h - 18, m.y))
				_doos(st, Vector3(r.size.x + 20, 5, r.size.y + 20), Color("#4b5563"), Vector3(m.x, h - 3, m.y))
			"hangar":
				var muur := h * 0.45
				_doos(st, Vector3(r.size.x, muur, r.size.y), kleur, Vector3(m.x, muur / 2, m.y))
				_boog_dak(st, r, muur, r.size.y / 2, e.dak)
				_doos(st, Vector3(2, muur * 0.9 + r.size.y * 0.3, r.size.y * 0.7), Color("#3a4230"), Vector3(r.end.x + 1, (muur * 0.9 + r.size.y * 0.3) / 2, m.y))  # grote deur
	_maak_hekken(st)
	_maak_parken(st, bomen)
	if not Spel.thuisland():
		return
	var basis := Rect2(Stad.BASIS.position * T, Stad.BASIS.size * T)
	_bord("LUCHTMACHTBASIS", Color("#3a5a2a"), Vector3(basis.position.x + 9 * T, 120, basis.position.y + 2 * T))


## Parken in de andere landen: gewone bomen in Megastad, palmbomen op Palmeiland. Plus een paar bankjes.
func _maak_parken(st: SurfaceTool, bomen: SurfaceTool) -> void:
	var kroon := _cilinder_arrays(1, 0, 1, 8)
	var stam := _cilinder_arrays(3, 4, 14, 6)
	var palmstam := _cilinder_arrays(2.2, 3.4, 1, 6)
	for park in spel.stad.parken:
		for boom in park.bomen:
			var g: float = boom[2]
			if Stad.land == 2:
				var hoogte := 50.0 + g * 30
				var buig := Vector3(g * 8 - 4, 0, 4 - g * 8)  # palmen staan een beetje scheef
				var top := Vector3(boom[0], hoogte, boom[1]) + buig
				_voeg_toe(bomen, palmstam, Color("#8a6a45"), Transform3D(Basis.from_scale(Vector3(1, hoogte, 1)), (Vector3(boom[0], hoogte / 2, boom[1]) + buig / 2) * S))
				for k in 6:
					var a := TAU * k / 6.0 + g * 3
					var richting := Vector3(cos(a), 0, sin(a))
					var b := Basis(Vector3.UP, -a) * Basis(Vector3.BACK, -0.45) * Basis.from_scale(Vector3(30, 2, 8) * S)
					_voeg_toe(bomen, _doos_arrays, Color("#2f9a4a") if k % 2 else Color("#3fb35a"), Transform3D(b, (top + richting * 13 - Vector3(0, 4, 0)) * S))
				_voeg_toe(bomen, kroon, Color("#6b4a2a"), Transform3D(Basis.from_scale(Vector3(5, 6, 5)), (top + Vector3(0, -2, 0)) * S))  # kokosnoten
			else:
				var h := 46.0 * g + 16
				var straal := 16.0 * g + 6
				_voeg_toe(bomen, stam, Color("#7a5230"), Transform3D(Basis(), Vector3(boom[0], 7, boom[1]) * S))
				_voeg_toe(bomen, kroon, Color("#2f8a4a"), Transform3D(Basis.from_scale(Vector3(straal, h, straal)), Vector3(boom[0], 12 + h / 2, boom[1]) * S))
		var m: Vector2 = park.rect.get_center()
		_doos(st, Vector3(40, 3, 12), Color("#8a5a3a"), Vector3(m.x, 8, m.y + 30))   # bankje
		_doos(st, Vector3(40, 10, 3), Color("#8a5a3a"), Vector3(m.x, 13, m.y + 36))


## Hekken: palen, twee leuningen, gaas (dunne latjes) en prikkeldraad bovenop, midden over elke hek-tegel.
func _maak_hekken(st: SurfaceTool) -> void:
	var stad := spel.stad
	var grijs := Color("#9aa1ab")
	var gaas := Color("#c3c8ce")
	for y in Stad.NY:
		for x in Stad.NX:
			if stad.tegel(x, y) != Stad.HEK:
				continue
			var m := Vector2((x + 0.5) * T, (y + 0.5) * T)
			for richting: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
				var buur1 := stad.tegel(x + int(richting.x), y + int(richting.y)) == Stad.HEK
				var buur2 := stad.tegel(x - int(richting.x), y - int(richting.y)) == Stad.HEK
				if not (buur1 or buur2):
					continue
				var van := -T / 2.0 if buur2 else 0.0
				var tot := T / 2.0 if buur1 else 0.0
				var lengte := tot - van
				var mid := m + richting * (van + tot) / 2
				var maat := func(l: float, h: float, d: float) -> Vector3: return Vector3(l, h, d) if richting.x != 0 else Vector3(d, h, l)
				_doos(st, maat.call(lengte, 2, 2), grijs, Vector3(mid.x, 40, mid.y))   # leuning boven
				_doos(st, maat.call(lengte, 2, 2), grijs, Vector3(mid.x, 4, mid.y))    # leuning onder
				_doos(st, maat.call(lengte, 1, 1), Color("#6b7280"), Vector3(mid.x, 46, mid.y))  # prikkeldraad
				var k := van + 7.0
				while k < tot:
					var p := m + richting * k
					_doos(st, maat.call(0.8, 36, 0.8), gaas, Vector3(p.x, 22, p.y))  # gaas
					k += 7.0
			_doos(st, Vector3(3, 48, 3), grijs, Vector3(m.x, 24, m.y))  # paal


## Heliplatforms: een verhoogd rond platform met een gele ring en een grote H.
func _maak_heliplatforms(st: SurfaceTool) -> void:
	for hp: Vector2 in Spel.HELIPLATFORMS:
		_voeg_toe(st, _cilinder_arrays(44, 46, 2, 24), Color("#3a3f47"), Transform3D(Basis(), Vector3(hp.x, 1, hp.y) * S))
		_voeg_toe(st, _cilinder_arrays(40, 40, 0.3, 24), Color("#ffd23f"), Transform3D(Basis(), Vector3(hp.x, 2.1, hp.y) * S))
		_voeg_toe(st, _cilinder_arrays(36, 36, 0.3, 24), Color("#2b2f38"), Transform3D(Basis(), Vector3(hp.x, 2.3, hp.y) * S))
		var geel := Color("#ffd23f")
		_doos(st, Vector3(4, 0.4, 26), geel, Vector3(hp.x - 9, 2.5, hp.y))   # de H
		_doos(st, Vector3(4, 0.4, 26), geel, Vector3(hp.x + 9, 2.5, hp.y))
		_doos(st, Vector3(18, 0.4, 4), geel, Vector3(hp.x, 2.5, hp.y))


## Echte deuren in de muren (dezelfde lijst als in 2D: spel.deuren()), met een lampje dat 's nachts brandt.
func _maak_deuren(st: SurfaceTool) -> void:
	var lampen := SurfaceTool.new()
	lampen.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hoogtes := {"deur": 34.0, "dubbel": 38.0, "garage": 40.0, "hangar": 62.0}
	for d in spel.deuren():
		if d.soort == "hangar":
			continue  # de hangar heeft in 3D al een grote deur
		var uit: Vector2 = d.uit
		var langs := Vector2(-uit.y, uit.x)
		var b: float = d.breed
		var h: float = hoogtes[d.soort]
		# maat(breedte langs de muur, hoogte, dikte) -> Vector3 in x/z
		var maat := func(br: float, ho: float, di: float) -> Vector3:
			return Vector3(di, ho, br) if absf(uit.x) > 0.5 else Vector3(br, ho, di)
		var plek := func(l: float, y: float, naar_buiten: float) -> Vector3:
			var q: Vector2 = d.pos + langs * l + uit * naar_buiten
			return Vector3(q.x, y, q.y)
		match d.soort:
			"garage", "hangar":
				_doos(st, maat.call(b + 6, h + 4, 3), Color("#3a3f47"), plek.call(0, (h + 4) / 2, 1))
				var y := 4.0
				while y < h:
					_doos(st, maat.call(b, 4, 4), Color("#9aa1ab") if int(y / 5) % 2 == 0 else Color("#7c838d"), plek.call(0, y, 1.5))
					y += 5
			_:
				_doos(st, maat.call(b + 6, h + 4, 3), Color("#1d0f05"), plek.call(0, (h + 4) / 2, 1))   # kozijn
				if d.soort == "dubbel":
					for kant in [-1.0, 1.0]:
						_doos(st, maat.call(b / 2 - 2, h - 2, 4), d.kleur, plek.call(kant * b / 4, h / 2, 1.5))
						_doos(st, maat.call(b / 2 - 8, h - 12, 4.6), Color("#9fd8ff"), plek.call(kant * b / 4, h / 2 + 2, 1.5))
				else:
					_doos(st, maat.call(b - 2, h - 2, 4), d.kleur, plek.call(0, h / 2, 1.5))
					_doos(st, maat.call(b - 10, 8, 4.6), Color("#9fd8ff"), plek.call(0, h - 9, 1.5))      # raampje
					_doos(st, maat.call(3, 3, 6), Color("#ffd23f"), plek.call(b / 2 - 5, h / 2, 1.5))       # deurknop
				_doos(st, maat.call(b + 4, 1, 14), Color("#7a5a3a"), plek.call(0, 0.5, 9))                 # deurmat
				_doos(st, maat.call(b + 14, 2, 10), Color("#4b5563"), plek.call(0, h + 6, 5))              # afdakje
		_doos(lampen, maat.call(4, 5, 4), Color("#fff3b0"), plek.call(b / 2 + 8, h - 4, 3))           # lampje
	var mi := MeshInstance3D.new()
	mi.mesh = lampen.commit()
	mi.material_override = _autolamp_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Loopbrug (slurf) van de terminal naar de deur van het passagiersvliegtuig, op pootjes.
func _maak_slurf(st: SurfaceTool) -> void:
	for gate in Stad.GATE_Y.size():
		_maak_een_slurf(st, Stad.slurf(gate))
		var sl := Stad.slurf(gate)
		_bord("GATE %d" % (gate + 1), Color("#2f80ed"), Vector3(sl.position.x + 30, 60, sl.get_center().y))


func _maak_een_slurf(st: SurfaceTool, sl: Rect2) -> void:
	var m := sl.get_center()
	_doos(st, Vector3(sl.size.x, 16, sl.size.y), Color("#c9d2dc"), Vector3(m.x, 30, m.y))
	_doos(st, Vector3(sl.size.x + 1, 3, sl.size.y + 1), Color("#6b7280"), Vector3(m.x, 39, m.y))
	_doos(st, Vector3(sl.size.x - 20, 4, sl.size.y + 0.6), Color("#9fd8ff"), Vector3(m.x - 6, 31, m.y))  # ramen
	for x in [sl.position.x + 40, sl.end.x - 30]:
		_doos(st, Vector3(4, 22, 4), Color("#6b7280"), Vector3(x, 11, m.y))
		_doos(st, Vector3(10, 4, 14), Color("#2b2f36"), Vector3(x, 2, m.y))


## Een P-bord bij de parkeerplaats en twee paaltjes bij de inrit van de luchthaven.
func _maak_parkeer_en_poort(st: SurfaceTool) -> void:
	var poort := Rect2(Vector2(Stad.LH_POORT.position) * T, Vector2(Stad.LH_POORT.size) * T)
	for x in [poort.position.x, poort.end.x]:
		_doos(st, Vector3(10, 26, 10), Color("#e8412c"), Vector3(x, 13, poort.position.y + 28))
		_doos(st, Vector3(10.4, 4, 10.4), Color.WHITE, Vector3(x, 18, poort.position.y + 28))
	if not Spel.thuisland():
		# Klussenbord tegenover de terminal
		var kb := Spel.LAND_BORD
		for dx in [-16.0, 16.0]:
			_doos(st, Vector3(3, 30, 3), Color("#6b4a2a"), Vector3(kb.x + dx, 15, kb.y - 30))
		_doos(st, Vector3(44, 26, 3), Color("#8a5a3a"), Vector3(kb.x, 36, kb.y - 30))
		_doos(st, Vector3(36, 18, 3.6), Color("#f5e6c8"), Vector3(kb.x, 36, kb.y - 30))
		_bord("KLUSSEN", Color("#7c3aed"), Vector3(kb.x, 66, kb.y - 30))
		return
	var r := Rect2(Vector2(Stad.PARKEERPLAATS.position) * T, Vector2(Stad.PARKEERPLAATS.size) * T)
	var bord := Vector2(r.position.x + 24, r.position.y + 158)
	_doos(st, Vector3(3, 50, 3), Color("#9ca3af"), Vector3(bord.x, 25, bord.y))
	_doos(st, Vector3(4, 26, 26), Color("#2f80ed"), Vector3(bord.x, 58, bord.y))
	_bord("P", Color("#2f80ed"), Vector3(bord.x, 90, bord.y))


## De rode brievenbus bij je huis (op dezelfde plek als in 2D). Het vlaggetje staat los, zie `_werk_extra_bij`.
func _maak_brievenbus(st: SurfaceTool) -> void:
	var p := Spel.BRIEVENBUS + Vector2(14, 0)
	var rood := Color("#e11d48")
	_doos(st, Vector3(3, 12, 3), Color("#5b5f66"), Vector3(p.x, 6, p.y))          # paal
	_doos(st, Vector3(16, 9, 12), rood, Vector3(p.x, 16, p.y))                     # kast
	# Ronde bovenkant: een liggende cilinder
	_voeg_toe(st, _cilinder_arrays(6, 6, 16, 12), rood, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(p.x, 20.5, p.y) * S))
	for z in [-6.1, 6.1]:
		_doos(st, Vector3(9, 1.5, 0.4), Color("#1d0f05"), Vector3(p.x, 17, p.y + z))  # gleuf voor en achter
	_doos(st, Vector3(10, 0.5, 0.4), Color.WHITE, Vector3(p.x, 13, p.y + 6.1))       # wit streepje


## Lichtjes op de startbanen en rond de heliplatforms ('s nachts goed te zien).
## Wit langs de randen, groen aan het begin en rood aan het eind. Eén model met het lampjes-materiaal.
func _maak_baanlichten() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wit := Color("#fff6d8")
	var groen := Color(0.3, 1, 0.4)
	var rood := Color(1, 0.25, 0.2)
	var lamp := Vector3(2.5, 1.2, 2.5)
	# Nieuwe banen (verticaal) op de luchthaven en de basis
	for baan_t: Rect2i in ([Stad.LH_BAAN, Stad.BASIS_BAAN] if Spel.thuisland() else [Stad.LH_BAAN]):
		var r := Rect2(Vector2(baan_t.position) * T, Vector2(baan_t.size) * T)
		var y := r.position.y + 20
		while y < r.end.y - 10:
			for x in [r.position.x + 6, r.end.x - 6]:
				_doos(st, lamp, wit, Vector3(x, 1, y))
			y += 56
		var x := r.position.x + 12
		while x < r.end.x - 6:
			_doos(st, lamp, groen, Vector3(x, 1, r.position.y + 6))
			_doos(st, lamp, rood, Vector3(x, 1, r.end.y - 6))
			x += 22
	# Een kring van groene lampjes rond elk heliplatform
	for hp: Vector2 in Spel.HELIPLATFORMS:
		for k in 8:
			var a := TAU * k / 8.0
			_doos(st, Vector3(2.5, 2, 2.5), groen, Vector3(hp.x + cos(a) * 42, 2.5, hp.y + sin(a) * 42))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _autolamp_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Een zadeldak: twee schuine vlakken met de nok langs x, en twee driehoekige puntgevels.
func _schuin_dak(st: SurfaceTool, r: Rect2, h: float, nok: float, kleur: Color) -> void:
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	var zm := r.get_center().y
	var a := Vector3(x0, h, z0) * S
	var b := Vector3(x1, h, z0) * S
	var c := Vector3(x1, h + nok, zm) * S
	var d := Vector3(x0, h + nok, zm) * S
	var e := Vector3(x0, h, z1) * S
	var f := Vector3(x1, h, z1) * S
	_vier(st, a, b, c, d, kleur.lightened(0.1))
	_vier(st, d, c, f, e, kleur.darkened(0.1))
	_drie(st, a, d, e, kleur.darkened(0.25))
	_drie(st, b, f, c, kleur.darkened(0.25))


## Een gebogen hangardak: een halve cilinder langs x, met straal `straal`, op hoogte h.
func _boog_dak(st: SurfaceTool, r: Rect2, h: float, straal: float, kleur: Color) -> void:
	var zm := r.get_center().y
	var stukken := 8
	for i in stukken:
		var a0 := PI * i / stukken
		var a1 := PI * (i + 1) / stukken
		var p0 := Vector2(zm + cos(a0) * straal, h + sin(a0) * straal)
		var p1 := Vector2(zm + cos(a1) * straal, h + sin(a1) * straal)
		var kl := kleur.lightened(0.1) if i % 2 == 0 else kleur
		_vier(st, Vector3(r.position.x, p0.y, p0.x) * S, Vector3(r.end.x, p0.y, p0.x) * S, Vector3(r.end.x, p1.y, p1.x) * S, Vector3(r.position.x, p1.y, p1.x) * S, kl)
		for x in [r.position.x, r.end.x]:
			_drie(st, Vector3(x, h, zm) * S, Vector3(x, p0.y, p0.x) * S, Vector3(x, p1.y, p1.x) * S, kleur.darkened(0.2))


## Een vierhoek (a-b-c-d) en een driehoek, met de normaal uit de hoekpunten. Beide kanten zichtbaar.
func _vier(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, kleur: Color) -> void:
	_drie(st, a, b, c, kleur)
	_drie(st, a, c, d, kleur)


func _drie(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, kleur: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_color(kleur)
	for kant in [1.0, -1.0]:
		st.set_normal(n * kant)
		for p in ([a, b, c] if kant > 0 else [a, c, b]):
			st.add_vertex(p)


## Lantaarnpalen op de hoeken van de stoepen (dezelfde plekken als in 2D).
## De palen gaan in het gewone stadsmodel; de kapjes en lichtvlekken krijgen eigen modellen.
func _maak_lantaarns(st: SurfaceTool) -> void:
	var kapjes := SurfaceTool.new()
	kapjes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var poelen := SurfaceTool.new()
	poelen.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paal := _cilinder_arrays(1.5, 1.2, 60, 6)
	var grijs := Color("#3a3f47")
	var r := 75.0  # straal van de lichtvlek in pixels
	for y in NY:
		var b := y % 8
		if b != 2 and b != 7:
			continue
		for x in NX:
			var a := x % 8
			if (a != 2 and a != 7) or spel.stad.tegel(x, y) != Stad.STOEP:
				continue
			var p := Vector2(x * T + (10 if a == 2 else T - 10), y * T + (10 if b == 2 else T - 10))
			var naar_weg := Vector2(-1 if a == 2 else 1, -1 if b == 2 else 1).normalized()
			var kop := p + naar_weg * 10
			_voeg_toe(st, paal, grijs, Transform3D(Basis(), Vector3(p.x, 30, p.y) * S))
			_voeg_toe(st, _doos_arrays, grijs, Transform3D(
				Basis(Vector3.UP, -naar_weg.angle()) * Basis.from_scale(Vector3(14, 2, 2) * S), Vector3((p.x + kop.x) / 2, 60, (p.y + kop.y) / 2) * S))
			_voeg_toe(kapjes, _doos_arrays, Color.WHITE, Transform3D(Basis.from_scale(Vector3(10, 3, 10) * S), Vector3(kop.x, 58.5, kop.y) * S))
			# Lichtvlek: een plat vierkant op de grond met UV van 0 tot 1
			var mid := naar_weg * 20 + kop
			for hoek in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				poelen.set_uv(hoek)
				poelen.add_vertex(Vector3(mid.x + (hoek.x * 2 - 1) * r, 1.0, mid.y + (hoek.y * 2 - 1) * r) * S)
	_lampen = MeshInstance3D.new()
	_lampen.mesh = kapjes.commit()
	_lampen.material_override = _lamp_mat
	_lampen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lampen)
	_poelen = MeshInstance3D.new()
	_poelen.mesh = poelen.commit()
	_poelen.material_override = _poel_mat
	_poelen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_poelen)


## Bomen langs de weg: midden op elke stoep tussen twee lantaarnpalen.
## Daarna wordt `st` (met ook de parkbomen) één model met de BOOM_SHADER.
## Ronde kruinen (anders dan de puntige parkbomen), in een paar groentinten.
func _maak_straatbomen(st: SurfaceTool) -> void:
	var bol := SphereMesh.new()
	bol.radial_segments = 7
	bol.rings = 4
	var kruin := bol.get_mesh_arrays()  # bol met straal 0,5 en hoogte 1
	var stam := _cilinder_arrays(2, 2.5, 22, 5)
	var groen := [Color("#3f9b4f"), Color("#4fae55"), Color("#358a46"), Color("#5bb35e")]
	var stad := spel.stad
	for y in NY:
		for x in NX:
			var a := x % 8
			var b := y % 8
			var p: Vector2
			# Linker- en rechterstoep (tegel 2 of 7 van het blok), op de grens van tegel 4 en 5
			if (a == 2 or a == 7) and b == 4 and stad.tegel(x, y) == Stad.STOEP and stad.tegel(x, y + 1) == Stad.STOEP:
				p = Vector2(x * T + (12 if a == 2 else T - 12), (y + 1) * T)
			elif (b == 2 or b == 7) and a == 4 and stad.tegel(x, y) == Stad.STOEP and stad.tegel(x + 1, y) == Stad.STOEP:
				p = Vector2((x + 1) * T, y * T + (12 if b == 2 else T - 12))
			else:
				continue
			var zaad := fmod(x * 0.37 + y * 0.71, 1.0)
			var r := 13.0 + zaad * 6.0
			_voeg_toe(st, stam, Color("#6b4a2b"), Transform3D(Basis(), Vector3(p.x, 11, p.y) * S))
			_voeg_toe(st, kruin, groen[int(zaad * 4) % 4],
				Transform3D(Basis.from_scale(Vector3(r * 2, r * 2.2, r * 2) * S), Vector3(p.x, 22 + r, p.y) * S))
	_boom_mat = ShaderMaterial.new()
	_boom_mat.shader = Shader.new()
	_boom_mat.shader.code = BOOM_SHADER
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _boom_mat
	add_child(mi)


# ------------------------------------------------------------------ opbouw

func _maak_materialen() -> void:
	var sh := Shader.new()
	sh.code = GEVEL_SHADER
	_gevel_mat = ShaderMaterial.new()
	_gevel_mat.shader = sh
	var sh2 := Shader.new()
	sh2.code = POEL_SHADER
	_poel_mat = ShaderMaterial.new()
	_poel_mat.shader = sh2
	_autolamp_mat = ShaderMaterial.new()
	_autolamp_mat.shader = Shader.new()
	_autolamp_mat.shader.code = AUTOLAMP_SHADER
	_bundel_mat = ShaderMaterial.new()
	_bundel_mat.shader = Shader.new()
	_bundel_mat.shader.code = BUNDEL_SHADER
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = Color("#d8d4c8")
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color("#ffd98a")
	_lamp_mat.emission_energy_multiplier = 0.0


func _maak_omgeving() -> void:
	var lucht := ShaderMaterial.new()
	lucht.shader = Shader.new()
	lucht.shader.code = LUCHT_SHADER
	_lucht = lucht
	var sky := Sky.new()
	sky.sky_material = lucht
	sky.radiance_size = Sky.RADIANCE_SIZE_32  # klein houden: alleen voor de weerspiegeling in het water
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b8c4d0")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color("#9fcdee")
	env.fog_density = 0.004
	env.fog_sky_affect = 0.3
	# Gloed (bloom): alles wat feller is dan 1.0 (lampen, verlichte ramen) krijgt een stralenkrans
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var zon := DirectionalLight3D.new()
	zon.rotation_degrees = Vector3(-55, -35, 0)
	zon.light_energy = 0.8
	zon.shadow_enabled = true
	zon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	zon.directional_shadow_max_distance = 90
	add_child(zon)
	_zon = zon
	_koplamp = OmniLight3D.new()
	_koplamp.light_color = Color("#fff2c0")
	_koplamp.omni_range = 520 * S
	_koplamp.light_energy = 0
	add_child(_koplamp)
	_koplamp_spot = SpotLight3D.new()
	_koplamp_spot.light_color = Color("#fff2c0")
	_koplamp_spot.spot_range = 360 * S
	_koplamp_spot.spot_angle = 32
	_koplamp_spot.spot_attenuation = 0.6
	_koplamp_spot.light_energy = 0
	add_child(_koplamp_spot)


func _maak_grond() -> void:
	var stad := spel.stad
	# Eén groot plaatje van de hele stad, 16 pixels per tegel
	var img := Image.create_empty(NX * PX, NY * PX, false, Image.FORMAT_RGB8)
	var kleuren := {
		Stad.WEG: Color("#3b4048"), Stad.STOEP: Color("#b9b4a8"), Stad.GEBOUW: Color("#8a8f98"),
		Stad.PARK: Color("#5fb35a"), Stad.VLIEGVELD: Color("#4a4f57"), Stad.CIRCUIT: Color("#4f9a4a"), Stad.HEK: Color("#5a9a50"),
		Stad.ZAND: Color("#f0d9a0"),
	}
	var streep := Color("#e8e4d0")
	for ty in NY:
		for tx in NX:
			var t := stad.tegel(tx, ty)
			img.fill_rect(Rect2i(tx * PX, ty * PX, PX, PX), kleuren.get(t, Color.GRAY))
			if t != Stad.WEG:
				continue
			if tx % 8 == 0 and ty % 8 >= 2:
				img.fill_rect(Rect2i(tx * PX + PX - 1, ty * PX + 4, 2, 6), streep)
			if ty % 8 == 0 and tx % 8 >= 2:
				img.fill_rect(Rect2i(tx * PX + 4, ty * PX + PX - 1, 6, 2), streep)
			if stad.is_zebra(tx, ty):
				for k in range(2, PX, 4):
					if tx % 8 < 2:
						img.fill_rect(Rect2i(tx * PX + k, ty * PX + 3, 2, PX - 6), Color.WHITE)
					else:
						img.fill_rect(Rect2i(tx * PX + 3, ty * PX + k, PX - 6, 2), Color.WHITE)
	if Spel.thuisland():
		_teken_circuit_in(img)
		_teken_parkeerplaats_in(img)
	_teken_oost_in(img)
	img.generate_mipmaps()

	_grond_mat = ShaderMaterial.new()
	_grond_mat.shader = Shader.new()
	_grond_mat.shader.code = GROND_SHADER
	_grond_mat.set_shader_parameter("kaart", ImageTexture.create_from_image(img))
	var grootte := Vector2(NX, NY) * T * S
	_vlak(grootte, Vector3(grootte.x / 2, 0, grootte.y / 2), _grond_mat)
	_maak_regen()
	# Strand en zee
	var zand := StandardMaterial3D.new()
	zand.albedo_color = Color("#f0d9a0")
	zand.roughness = 1.0
	_vlak(grootte + Vector2.ONE * 28 * S, Vector3(grootte.x / 2, -0.03, grootte.y / 2), zand)
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = Shader.new()
	_water_mat.shader.code = WATER_SHADER
	_water_mat.set_shader_parameter("midden", grootte / 2)
	_water_mat.set_shader_parameter("kust", (grootte + Vector2.ONE * 28 * S) / 2)
	if Stad.land == 2:  # Palmeiland: tropisch blauwe zee
		_water_mat.set_shader_parameter("diep", Color("#0a8fb0"))
		_water_mat.set_shader_parameter("ondiep", Color("#35d4cf"))
	_vlak(Vector2(3000, 3000), Vector3(grootte.x / 2, -0.15, grootte.y / 2), _water_mat)


## Regen: 2500 streepjes met elk 4 hoekpunten (zie REGEN_SHADER).
func _maak_regen() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for i in 2500:
		var plek := Vector3(randf(), randf(), randf())
		var kans := randf()
		for hoek in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(hoek)
			st.set_color(Color(1, 1, 1, kans))
			st.add_vertex(plek)
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_index(n + k)
		n += 4
	_regen_mat = ShaderMaterial.new()
	_regen_mat.shader = Shader.new()
	_regen_mat.shader.code = REGEN_SHADER
	_regen = MeshInstance3D.new()
	_regen.mesh = st.commit()
	_regen.material_override = _regen_mat
	_regen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_regen.custom_aabb = AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))  # nooit wegknippen
	_regen.visible = false
	add_child(_regen)


func _vlak(maat: Vector2, plek: Vector3, mat: Material) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = maat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = plek
	add_child(mi)


## Alle gebouwen, bomen, vijvers en het eiland samen in één model.
func _maak_stad() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gevels := SurfaceTool.new()   # alle muren met ramen: één model met de raam-shader
	gevels.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kroon := _cilinder_arrays(1, 0, 1, 8)    # kegel van 1 x 1 pixel, schalen we op
	var stam := _cilinder_arrays(3, 4, 14, 6)
	var vijver := _cilinder_arrays(30, 30, 1, 16)
	var vijvers := SurfaceTool.new()  # apart model, met de water-shader
	vijvers.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bomen := SurfaceTool.new()   # alle bomen: apart model, worden doorzichtig bij de camera
	bomen.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s := 4.0 * T

	for b in spel.stad.blokken:
		var x0 := float(b.x0 * T)
		var z0 := float(b.y0 * T)
		var mx := x0 + s / 2
		var mz := z0 + s / 2
		if b.circuit or b.soort == "parkeer2":
			continue
		if b.park:
			_voeg_toe(vijvers, vijver, Color("#4ab3e8"), Transform3D(Basis(), Vector3(x0 + s * 0.72, 0.5, z0 + s * 0.28) * S))
			for boom in b.bomen:
				var bx: float = x0 + 20 + boom[0] * (s - 40)
				var bz: float = z0 + 20 + boom[1] * (s - 40)
				var straal: float = 16 * boom[2] + 6
				var hoogte: float = 46 * boom[2] + 16
				_voeg_toe(bomen, stam, Color("#7a5230"), Transform3D(Basis(), Vector3(bx, 7, bz) * S))
				_voeg_toe(bomen, kroon, Color("#2f8a4a"),
					Transform3D(Basis.from_scale(Vector3(straal, hoogte, straal)), Vector3(bx, 12 + hoogte / 2, bz) * S))
			continue
		if b.soort == "parkeer":
			continue

		var info: Array = Stad.GEBOUW_INFO.get(b.soort, [])
		var willekeurig := fmod(b.ac[0][0] * 97 + b.ac[1][1] * 31, 1.0)
		var h: float = info[2] if info else 40 + willekeurig * 150
		var kleur: Color = b.kleur
		if b.gesplitst:
			# Twee gebouwen naast elkaar, met verschillende hoogtes
			var h2: float = 30 + b.ac[2][0] * 120
			_gebouw(gevels, Vector3(s / 2 - 6, h, s - 8), kleur, Vector3(x0 + s * 0.25 + 2, h / 2, mz), willekeurig)
			_gebouw(gevels, Vector3(s / 2 - 6, h2, s - 8), b.kleur2, Vector3(x0 + s * 0.75 - 2, h2 / 2, mz), willekeurig + 0.5)
		else:
			_gebouw(gevels, Vector3(s - 8, h, s - 8), kleur, Vector3(mx, h / 2, mz), willekeurig)
			_doos(st, Vector3(s - 2, 4, s - 2), kleur.darkened(0.3), Vector3(mx, h, mz))  # dakrand
			for ac in b.ac.slice(0, 3):
				_doos(st, Vector3(14, 8, 10), Color("#9aa1ab"), Vector3(x0 + 14 + ac[0] * (s - 44), h + 6, z0 + 14 + ac[1] * (s - 44)))
		if info:
			_bord(info[0], Color(info[1]), Vector3(mx, h + 30, mz))

	_maak_oost(st, gevels, bomen)
	_maak_heliplatforms(st)
	_maak_baanlichten()
	_maak_parkeer_en_poort(st)
	_maak_deuren(st)
	_maak_slurf(st)
	# Gevangeniseiland (in elk land)
	var ex := (Stad.ISL_X0 + 2) * T
	var ez := (Stad.ISL_Y0 + 3.5) * T
	_voeg_toe(st, _cilinder_arrays(150, 170, 6, 24), Color("#6fae5a"), Transform3D(Basis(), Vector3(ex, 1, ez) * S))
	_gebouw(gevels, Vector3(170, 50, 280), Color("#6b7280"), Vector3(ex, 28, ez), 0.37)
	_bord("GEVANGENIS", Color("#6b7280"), Vector3(ex, 75, ez))
	if not Spel.thuisland():
		_maak_lantaarns(st)
		_maak_straatbomen(bomen)
		_maak_stad_af(st, gevels, vijvers)
		return
	_maak_brievenbus(st)

	_maak_spoor(st)
	_maak_lantaarns(st)
	_maak_straatbomen(bomen)
	_maak_stad_af(st, gevels, vijvers)


func _maak_stad_af(st: SurfaceTool, gevels: SurfaceTool, vijvers: SurfaceTool) -> void:
	add_child(_maak_mesh_instance(st))
	var gevel_model := MeshInstance3D.new()
	gevel_model.mesh = gevels.commit()
	gevel_model.material_override = _gevel_mat
	add_child(gevel_model)
	var vijver_model := MeshInstance3D.new()
	vijver_model.mesh = vijvers.commit()
	vijver_model.material_override = _water_mat
	add_child(vijver_model)


func _maak_voertuigen() -> void:
	for c in spel.autos:
		var mi := MeshInstance3D.new()
		mi.mesh = _auto_mesh(c.type, c.kleur, false)
		add_child(mi)
		_auto_modellen.append(mi)
	_speler_model = MeshInstance3D.new()
	add_child(_speler_model)
	_poppetje = MeshInstance3D.new()
	_poppetje.material_override = _kleur_mat
	maak_pop(_poppetje, Color("#e8412c"), Color("#2b2b3a"), Color("#5a3a1a"), POP_SCHAAL)
	add_child(_poppetje)
	# Draaiende wieken voor jouw heli (de heli zelf heeft dan geen vaste wieken)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_doos(st, Vector3(70, 1.5, 4), Color("#1d0f05"), Vector3.ZERO)
	_doos(st, Vector3(4, 1.5, 70), Color("#1d0f05"), Vector3.ZERO)
	_rotor = MeshInstance3D.new()
	_rotor.mesh = _schaal_mesh(_commit(st), 1.4, 0)
	_rotor.position = Vector3(0, 27 * 1.4, 0) * S
	_speler_model.add_child(_rotor)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_doos(st, Vector3(1.5, 9, 1.5), Color("#2b2f36"), Vector3.ZERO)
	_doos(st, Vector3(9, 1.5, 1.5), Color("#2b2f36"), Vector3.ZERO)
	_staartrotor = MeshInstance3D.new()
	_staartrotor.mesh = _schaal_mesh(_commit(st), 1.4, 0)
	_staartrotor.position = Vector3(-40, 19, 3.5) * 1.4 * S
	_speler_model.add_child(_staartrotor)

	_doel_baken = MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 18 * S
	cil.bottom_radius = 18 * S
	cil.height = 400 * S
	_doel_baken.mesh = cil
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_doel_baken.material_override = mat
	_doel_baken.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_doel_baken)


## Bouwt een auto uit blokjes, als één model. De voorkant wijst naar +x.
## Auto's met hetzelfde type en dezelfde kleur delen hetzelfde model.
## politie: -1 = gewone auto, 0 of 1 = politieauto (de twee standen van het zwaailicht).
## lichten: false voor wrakken (die hebben geen werkende lampen meer).
## Het model heeft drie delen: de carrosserie, de lampjes (gloeien 's nachts)
## en de lichtbundel van de koplampen op de weg.
func _auto_mesh(type: String, kleur: Color, speler: bool, politie := -1, lichten := true) -> Mesh:
	var sleutel := "%s %s %s %d %s" % [type, kleur.to_html(), speler, politie, lichten]
	if _auto_meshes.has(sleutel):
		return _auto_meshes[sleutel]

	var maat: Dictionary = Spel.AUTO_TYPES[type]
	var l: float = maat.L
	var w: float = maat.W
	var h: float = AUTO_HOOGTE[type]
	var z := 4.0  # hoogte van de bodem boven de weg
	var raam := Color("#1b2a3a")
	var zwart := Color("#25282e")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lampen := SurfaceTool.new()
	lampen.begin(Mesh.PRIMITIVE_TRIANGLES)
	var met_cabine: bool = type in ["sedan", "sport", "taxi"]
	var cl := l * 0.5

	if type == "truck":
		_doos(st, Vector3(l - 15, h + 6, w), Color("#d9dde3"), Vector3(-7.5, z + (h + 6) / 2, 0))
		_doos(st, Vector3(14, h, w - 2), kleur, Vector3(l / 2 - 7, z + h / 2, 0))
		_doos(st, Vector3(2, h * 0.45, w - 4), raam, Vector3(l / 2, z + h * 0.7, 0))
	else:
		_doos(st, Vector3(l, h, w), kleur, Vector3(0, z + h / 2, 0))
		if not met_cabine:
			_doos(st, Vector3(l + 0.5, h * 0.3, w + 0.5), raam, Vector3(0, z + h * 0.72, 0))  # ramen rondom
		else:
			_doos(st, Vector3(cl, 7, w - 3), raam, Vector3(-2, z + h + 3.5, 0))      # cabine
			_doos(st, Vector3(cl - 4, 1.5, w - 3), kleur, Vector3(-3, z + h + 7.5, 0))  # dak
			for kant in [-1, 1]:  # spiegels
				_doos(st, Vector3(2, 2, 2.5), kleur.darkened(0.2), Vector3(cl / 2 - 3, z + h + 1, kant * (w / 2 + 1)))
		if type == "taxi":
			_doos(lampen, Vector3(5, 4, 9), Color("#fff4c4"), Vector3(-3, z + h + 10, 0))
		if type == "sport":
			_doos(st, Vector3(3, 2, w), Color("#111111"), Vector3(-l / 2 + 1, z + h + 4, 0))
		if speler:
			_doos(st, Vector3(l + 0.2, h + 0.2, 4), Color.WHITE, Vector3(0, z + h / 2, 0))  # racestreep

	# Bumpers, grille en kenteken (geel, zoals in Nederland)
	_doos(st, Vector3(2, 2.5, w + 0.6), zwart, Vector3(l / 2 + 0.5, z + 1, 0))
	_doos(st, Vector3(2, 2.5, w + 0.6), zwart, Vector3(-l / 2 - 0.5, z + 1, 0))
	_doos(st, Vector3(0.6, h * 0.3, maxf(4, w - 14)), zwart, Vector3(l / 2 + 0.1, z + h * 0.45, 0))
	_doos(st, Vector3(0.5, 2.5, 7), Color("#f2c400"), Vector3(-l / 2 - 0.2, z + 3.8, 0))

	# Koplampen en achterlichten (in het lampen-deel, zodat ze 's nachts gloeien)
	var voor_kleur := Color("#fffbd0") if lichten else Color("#55555a")
	var achter_kleur := Color("#ff3030") if lichten else Color("#55555a")
	for kant in [-1, 1]:
		_doos(lampen, Vector3(1, 3, 4), voor_kleur, Vector3(l / 2, z + h * 0.6, kant * (w / 2 - 4)))
		_doos(lampen, Vector3(1, 3, 4), achter_kleur, Vector3(-l / 2, z + h * 0.6, kant * (w / 2 - 4)))

	# Vier wielen (een cilinder die op zijn kant ligt) met wieldoppen
	var wiel := _cilinder_arrays(4, 4, 3, 10)
	var dop := _cilinder_arrays(2, 2, 0.6, 8)
	var op_zijn_kant := Basis(Vector3.RIGHT, PI / 2)
	for wx in [-l / 2 + 8, l / 2 - 8]:
		for wz in [-w / 2, w / 2]:
			_voeg_toe(st, wiel, Color("#1a1a1a"), Transform3D(op_zijn_kant, Vector3(wx, 4, wz) * S))
			_voeg_toe(st, dop, Color("#c0c4ca"), Transform3D(op_zijn_kant, Vector3(wx, 4, wz + signf(wz) * 1.6) * S))

	if politie >= 0:
		var rood := Color(1, 0.13, 0.13, 0.5)   # alpha 0.5 = altijd fel
		var blauw := Color(0.13, 0.38, 1, 0.5)
		_doos(st, Vector3(l * 0.6, 3, w + 0.4), Color("#1f3f8f"), Vector3(0, z + h * 0.5, 0))     # blauwe streep
		_doos(lampen, Vector3(4, 2.5, 7), rood if politie == 0 else blauw, Vector3(-3, z + h + 9.5, -4))  # zwaailicht
		_doos(lampen, Vector3(4, 2.5, 7), blauw if politie == 0 else rood, Vector3(-3, z + h + 9.5, 4))

	var mesh := _commit(st)
	lampen.set_material(_autolamp_mat)
	lampen.commit(mesh)
	if lichten:
		_voeg_bundel_toe(mesh, l, w)
	_auto_meshes[sleutel] = mesh
	return mesh


## Een plat trapezium op de weg voor de auto: de lichtbundel van de koplampen.
func _voeg_bundel_toe(mesh: ArrayMesh, l: float, w: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := l / 2 + 1
	var x1 := x0 + 170.0
	var y := 1.2
	# Vier hoeken met hun UV: smal bij de auto, breed aan het eind
	var punten := [Vector3(x0, y, -w / 2 + 2), Vector3(x1, y, -w / 2 - 40), Vector3(x1, y, w / 2 + 40), Vector3(x0, y, w / 2 - 2)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.add_vertex(punten[i] * S)
	st.set_material(_bundel_mat)
	st.commit(mesh)


## Een poppetje van blokjes (ongeveer 1,9 meter lang). Het kijkt langs +x.
## deel: 0 = alles, 1 = alleen het shirt (in het wit), 2 = alles behalve het shirt.
## Met deel 1 en 2 kunnen we voetgangers elk een eigen shirtkleur geven.
## Een poppetje met losse benen en armen die kunnen zwaaien: het lijf is het model zelf,
## de benen en armen zijn kinderen die draaien rond de heup en de schouder.
func maak_pop(pop: MeshInstance3D, shirt: Color, broek: Color, haar: Color, schaal := 1.0) -> void:
	pop.mesh = _poppetje_mesh(shirt, broek, haar, 0, schaal, true)
	for c in pop.get_children():
		pop.remove_child(c)
		c.queue_free()
	var huid := Color("#f1c27d")
	for kant in [-1, 1]:
		var st := SurfaceTool.new()   # been: draait rond de heup (12 hoog)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_doos(st, Vector3(4, 12, 5) * schaal, broek, Vector3(0, -6, 0) * schaal)
		var been := MeshInstance3D.new()
		been.mesh = _commit(st)
		been.position = Vector3(0, 12, kant * 3.5) * schaal * S
		been.name = "been%d" % (kant + 1)
		st = SurfaceTool.new()        # arm met hand: draait rond de schouder (23 hoog)
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_doos(st, Vector3(4, 11, 3) * schaal, shirt, Vector3(0, -5.5, 0) * schaal)
		_doos(st, Vector3(4, 3, 3) * schaal, huid, Vector3(0, -12.5, 0) * schaal)
		var arm := MeshInstance3D.new()
		arm.mesh = _commit(st)
		arm.position = Vector3(0, 23, kant * 9.5) * schaal * S
		arm.name = "arm%d" % (kant + 1)
		for d in [been, arm]:
			d.material_override = pop.material_override
			pop.add_child(d)


## Laat benen en armen zwaaien. `fase` telt op tijdens het lopen, `hoeveel` = 0 (stil) tot 1 (rennen).
static func zwaai_pop(pop: MeshInstance3D, fase: float, hoeveel: float) -> void:
	var a := sin(fase) * 0.8 * hoeveel
	for c in pop.get_children():
		var kant := 1.0 if c.name.ends_with("0") else -1.0
		c.rotation.z = a * kant * (0.8 if c.name.begins_with("arm") else 1.0) * (-1.0 if c.name.begins_with("arm") else 1.0)


func _poppetje_mesh(shirt: Color, broek: Color, haar: Color, deel := 0, schaal := 1.0, zonder_ledematen := false) -> Mesh:
	var huid := Color("#f1c27d")
	var oog := Color("#1d0f05")
	var stukken := [  # [maat, kleur, plek, is_shirt]
		[Vector3(7, 12, 16), shirt, Vector3(0, 18, 0), true],          # lijf
		[Vector3(9, 9, 9), huid, Vector3(0.5, 28.5, 0), false],        # hoofd
		[Vector3(9.6, 3, 9.6), haar, Vector3(0, 33.5, 0), false],      # haar bovenop
		[Vector3(3, 7, 9.6), haar, Vector3(-3.5, 30, 0), false],       # haar achter
		[Vector3(1, 1.5, 1.5), oog, Vector3(5, 29.5, -2), false],      # ogen
		[Vector3(1, 1.5, 1.5), oog, Vector3(5, 29.5, 2), false],
	]
	for kant in ([] if zonder_ledematen else [-1, 1]):
		stukken.append([Vector3(4, 12, 5), broek, Vector3(0, 6, kant * 3.5), false])     # benen
		stukken.append([Vector3(4, 11, 3), shirt, Vector3(0, 17.5, kant * 9.5), true])   # armen
		stukken.append([Vector3(4, 3, 3), huid, Vector3(0, 10.5, kant * 9.5), false])    # handen
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stuk in stukken:
		var is_shirt: bool = stuk[3]
		if deel == 1 and is_shirt:
			_doos(st, stuk[0] * schaal, Color.WHITE, stuk[2] * schaal)
		elif deel == 0 or (deel == 2 and not is_shirt):
			_doos(st, stuk[0] * schaal, stuk[1], stuk[2] * schaal)
	return _commit(st)


func _maak_voetgangers() -> void:
	_ped_shirts = _ped_multimesh(_poppetje_mesh(Color.WHITE, Color("#2b2b3a"), Color("#3a2a1a"), 1, POP_SCHAAL), true)
	_ped_rest = _ped_multimesh(_poppetje_mesh(Color.WHITE, Color("#2b2b3a"), Color("#3a2a1a"), 2, POP_SCHAAL), false)
	# Een paar zwevende tekstlabels die we steeds opnieuw gebruiken
	for i in 10:
		var label := Label3D.new()
		label.font_size = 64
		label.outline_size = 16
		label.pixel_size = 0.012
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.visible = false
		add_child(label)
		_tekst_labels.append(label)


func _ped_multimesh(mesh: Mesh, met_kleuren: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = met_kleuren
	mm.mesh = mesh
	mm.instance_count = MAX_PEDS
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _kleur_mat
	add_child(mmi)
	return mmi


func _werk_voetgangers_bij() -> void:
	var peds := spel.voetgangers
	var n := mini(peds.size(), MAX_PEDS)
	var shirts := _ped_shirts.multimesh
	var rest := _ped_rest.multimesh
	shirts.visible_instance_count = n
	rest.visible_instance_count = n
	var klein := Basis.from_scale(Vector3.ONE * 0.92)  # voetgangers zijn iets kleiner dan jij
	for i in n:
		var p := peds[i]
		var plek := naar_3d(Vector2(p.x, p.y))
		var b: Basis
		if p.down > 0:
			# op de grond liggen: 90 graden gekanteld
			b = Basis(Vector3.UP, -p.rot) * Basis(Vector3.BACK, PI / 2) * klein
			plek.y += 4 * S
		else:
			b = Basis(Vector3.UP, -p.a) * klein
			plek.y += absf(sin(p.loop * 0.3)) * 1.0 * S
		var xf := Transform3D(b, plek)
		if p.in_auto:
			xf = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
		shirts.set_instance_transform(i, xf)
		shirts.set_instance_color(i, p.kleur)
		rest.set_instance_transform(i, xf)


func _werk_teksten_bij() -> void:
	for i in _tekst_labels.size():
		var label := _tekst_labels[i]
		label.visible = i < spel.teksten.size()
		if label.visible:
			var t: Dictionary = spel.teksten[i]
			label.text = t.tekst
			label.position = naar_3d(t.pos, 45 + (50 - t.t) * 0.8)


func _maak_munten() -> void:
	var vorm := CylinderMesh.new()
	vorm.top_radius = 9 * S
	vorm.bottom_radius = 9 * S
	vorm.height = 2.5 * S
	vorm.radial_segments = 16
	vorm.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#ffd23f")
	mat.metallic = 0.6
	mat.roughness = 0.3
	mat.emission_enabled = true
	mat.emission = Color("#ffb000")
	mat.emission_energy_multiplier = 0.4
	vorm.material = mat
	# Een MultiMesh tekent hetzelfde model heel vaak in één keer
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = vorm
	mm.instance_count = spel.munten.size()
	_munten = MultiMeshInstance3D.new()
	_munten.multimesh = mm
	add_child(_munten)



# ------------------------------------------------------------------ politie en gadgets

## Geeft een lijst met precies `aantal` zichtbare modellen terug.
## Te weinig? Dan maken we er bij met `maak`. Te veel? Die worden onzichtbaar.
func _pool(lijst: Array[MeshInstance3D], aantal: int, maak: Callable) -> void:
	while lijst.size() < aantal:
		var mi: MeshInstance3D = maak.call()
		add_child(mi)
		lijst.append(mi)
	for i in lijst.size():
		lijst[i].visible = i < aantal


func _werk_politie_bij() -> void:
	var alle: Array = spel.politie + spel.npc_politie
	_pool(_politie_modellen, alle.size(), func():
		var mi := MeshInstance3D.new()
		return mi)
	var flits := int(Time.get_ticks_msec() / 250.0) % 2
	for i in alle.size():
		var c = alle[i]
		var mi := _politie_modellen[i]
		mi.mesh = _auto_mesh("sedan", Color("#f4f6fb"), false, flits)
		_zet_op(mi, Vector2(c.x, c.y), c.a)


func _werk_gadgets_bij() -> void:
	# Waterballonnen: blauwe bollen
	_pool(_ballon_modellen, spel.ballonnen.size(), func():
		var mi := MeshInstance3D.new()
		var bol := SphereMesh.new()
		bol.radius = 9 * S
		bol.height = 18 * S
		mi.mesh = bol
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#4ab3e8")
		mat.roughness = 0.2
		mi.material_override = mat
		return mi)
	for i in spel.ballonnen.size():
		_ballon_modellen[i].position = naar_3d(spel.ballonnen[i].pos, 16)

	# Olievlekken: platte zwarte schijven
	_pool(_olie_modellen, spel.olievlekken.size(), func():
		var mi := MeshInstance3D.new()
		var schijf := CylinderMesh.new()
		schijf.top_radius = 26 * S
		schijf.bottom_radius = 26 * S
		schijf.height = 0.02
		mi.mesh = schijf
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.05, 0.05, 0.08)
		mat.roughness = 0.05
		mat.metallic = 0.5
		mi.material_override = mat
		mi.scale = Vector3(1, 1, 0.7)
		return mi)
	for i in spel.olievlekken.size():
		_olie_modellen[i].position = naar_3d(spel.olievlekken[i].pos, 0.4)

	# Rookwolken: doorzichtige grijze bollen die groter worden
	_pool(_rook_modellen, spel.rookwolken.size(), func():
		var mi := MeshInstance3D.new()
		var bol := SphereMesh.new()
		bol.radius = 1.0
		bol.height = 1.6
		mi.mesh = bol
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi)
	for i in spel.rookwolken.size():
		var w: Dictionary = spel.rookwolken[i]
		var mi := _rook_modellen[i]
		var r: float = (60 + (240 - w.t) * 0.8) * S
		mi.position = naar_3d(w.pos, 20)
		mi.scale = Vector3.ONE * r
		var mat: StandardMaterial3D = mi.material_override
		mat.albedo_color = Color(0.86, 0.88, 0.92, minf(0.85, w.t / 120.0))


## Een draaiende gele ring met een euroteken bij de deur van de winkel.
func _maak_winkel_ring() -> void:
	_winkel_ring = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 22 * S
	ring.outer_radius = 27 * S
	_winkel_ring.mesh = ring
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#ffd23f")
	mat.emission_enabled = true
	mat.emission = Color("#ffd23f")
	mat.emission_energy_multiplier = 0.6
	_winkel_ring.material_override = mat
	_winkel_ring.position = naar_3d(Spel.WINKEL, 2)
	add_child(_winkel_ring)
	var euro := Label3D.new()
	euro.text = "€"
	euro.font_size = 96
	euro.outline_size = 16
	euro.modulate = Color("#ffd23f")
	euro.pixel_size = 0.012
	euro.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	euro.position = naar_3d(Spel.WINKEL, 30)
	add_child(euro)


# ------------------------------------------------------------------ vliegtuigen, treinen en de rest

## Kies het juiste model: auto, vliegtuig of helikopter.
func _voertuig_mesh(soort: String, type: String, kleur: Color, speler: bool) -> Mesh:
	match soort:
		"vliegtuig": return _vliegtuig_mesh(kleur, false)
		"heli": return _heli_mesh(kleur, not speler)
	return _auto_mesh(type, kleur, speler)


func _vliegtuig_mesh(kleur: Color, politie: bool) -> Mesh:
	var sleutel := "vliegtuig %s %s" % [kleur.to_html(), politie]
	if _auto_meshes.has(sleutel):
		return _auto_meshes[sleutel]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lampen := SurfaceTool.new()
	lampen.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kleur == Stad.JUMBO_KLEUR:
		_passagiersvliegtuig(st, lampen)
		var jumbo := _commit(st)
		lampen.set_material(_autolamp_mat)
		lampen.commit(jumbo)
		_auto_meshes[sleutel] = _schaal_mesh(jumbo, 1.6, 7.5)
		return _auto_meshes[sleutel]
	if kleur == Stad.JET_KLEUR:
		_straaljager(st)
		_landingsgestel(st, 24, -8, 6, 2.5)
		_lampjes(lampen, -22, 27.3, Vector3(-22, 19.8, 4), Vector3(36.5, 6, 0))
		var jet := _commit(st)
		lampen.set_material(_autolamp_mat)
		lampen.commit(jet)
		_auto_meshes[sleutel] = _schaal_mesh(jet, 1.5, 7.5)
		return _auto_meshes[sleutel]
	var romp := Color("#f4f6fb") if politie else kleur
	_doos(st, Vector3(56, 9, 10), romp, Vector3(0, 6, 0))
	_doos(st, Vector3(14, 3, 50), romp, Vector3(4, 6, 0))
	_doos(st, Vector3(8, 10, 3), kleur if not politie else Color("#1f3f8f"), Vector3(-24, 13, 0))
	_doos(st, Vector3(8, 2, 20), kleur if not politie else Color("#1f3f8f"), Vector3(-24, 8, 0))
	_doos(st, Vector3(8, 5, 8), Color("#1b2a3a"), Vector3(14, 11, 0))
	_landingsgestel(st, 18, 2, 9, 1.5)
	_lampjes(lampen, 4, 25.5, Vector3(-24, 18.8, 0), Vector3(28.5, 6, 0))
	var romp_mesh := _commit(st)
	lampen.set_material(_autolamp_mat)
	lampen.commit(romp_mesh)
	var mesh := _schaal_mesh(romp_mesh, 1.6, 7.5)
	_auto_meshes[sleutel] = mesh
	return mesh


## Landingsgestel: een neuswiel op x = `neus` en twee hoofdwielen op x = `hoofd`, z = ±`breed`.
## `onder` = onderkant van de romp. Het vliegtuig wordt daarna opgetild (zie _schaal_mesh).
## Passagiersvliegtuig (neus naar +x): lange witte romp met ramen, schuine vleugels, vier motoren en een rode staart.
func _passagiersvliegtuig(st: SurfaceTool, lampen: SurfaceTool) -> void:
	var wit := Stad.JUMBO_KLEUR
	var grijs := Color("#c9d2dc")
	_doos(st, Vector3(116, 15, 15), wit, Vector3(0, 10, 0))                 # romp
	_doos(st, Vector3(10, 11, 11), wit, Vector3(62, 9, 0))                  # neus
	_doos(st, Vector3(6, 7, 7), wit, Vector3(69, 8, 0))
	_doos(st, Vector3(14, 10, 10), wit, Vector3(-64, 13, 0))                # staartkegel
	_doos(st, Vector3(5, 4, 12), Color("#1b2a3a"), Vector3(64, 13, 0))      # cockpitramen
	_doos(st, Vector3(96, 2.2, 15.4), Color("#2b3a4a"), Vector3(-2, 13, 0)) # rij ramen
	_doos(st, Vector3(110, 2, 15.3), Color("#2f80ed"), Vector3(0, 8, 0))    # blauwe streep
	for kant in [-1.0, 1.0]:
		for i in 6:  # schuine vleugel van blokjes
			_doos(st, Vector3(16, 2, 9), grijs, Vector3(6 - i * 4.4, 5, kant * (11 + i * 8.5)))
		for z in [22.0, 38.0]:  # motoren onder de vleugel
			var x: float = 12.0 - z * 0.45
			_voeg_toe(st, _cilinder_arrays(4, 3.6, 16, 10), Color("#9aa3ad"), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(x, 0.5, kant * z) * S))
			_voeg_toe(st, _cilinder_arrays(2.6, 2.6, 16.4, 10), Color("#2b2f36"), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(x, 0.5, kant * z) * S))
		_doos(st, Vector3(12, 2, 20), grijs, Vector3(-60, 14, kant * 12))      # stabilo
	_doos(st, Vector3(16, 24, 2.4), Color("#e8412c"), Vector3(-60, 30, 0))    # staartvin
	_doos(st, Vector3(10, 8, 2.6), Color.WHITE, Vector3(-60, 32, 0))          # logo
	_landingsgestel(st, 50, -6, 10, 2.5)
	_lampjes(lampen, -16, 58, Vector3(-62, 43, 0), Vector3(73, 6, 0))


func _landingsgestel(st: SurfaceTool, neus: float, hoofd: float, breed: float, onder: float) -> void:
	var grijs := Color("#9aa1ab")
	var band := Color("#1d1d26")
	var wiel := _cilinder_arrays(2.4, 2.4, 2.2, 8)
	var draai := Basis(Vector3.RIGHT, PI / 2)  # cilinder op zijn kant: as langs z
	var grond := -7.5 + 2.4  # midden van een wiel (de romp gaat 7,5 omhoog)
	for p in [Vector3(neus, 0, 0), Vector3(hoofd, 0, breed), Vector3(hoofd, 0, -breed)]:
		var lengte := onder - grond
		_doos(st, Vector3(1.4, lengte, 1.4), grijs, Vector3(p.x, grond + lengte / 2, p.z))
		_voeg_toe(st, wiel, band, Transform3D(draai, Vector3(p.x, grond, p.z + 1.2) * S))
		_voeg_toe(st, wiel, band, Transform3D(draai, Vector3(p.x, grond, p.z - 1.2) * S))


## Navigatielichten: rood links en groen rechts op de vleugelpunten (x = `vleugel_x`, z = ±`span`),
## een rood knipperlicht op de staart en een witte landingslamp voorop.
func _lampjes(lampen: SurfaceTool, vleugel_x: float, span: float, staart: Vector3, neus: Vector3) -> void:
	_doos(lampen, Vector3(3, 2.5, 1.2), Color(1, 0.2, 0.2), Vector3(vleugel_x, 6, -span))
	_doos(lampen, Vector3(3, 2.5, 1.2), Color(0.2, 1, 0.3), Vector3(vleugel_x, 6, span))
	_doos(lampen, Vector3(2, 2, 2), Color(1, 0.15, 0.15, 0.25), staart)
	_doos(lampen, Vector3(1, 3, 4), Color("#fffbd0"), neus)


## Maakt een model groter en tilt het op (zodat het op zijn wielen of ski's staat). Alle delen schalen mee.
func _schaal_mesh(mesh: ArrayMesh, factor: float, optillen: float) -> ArrayMesh:
	var nieuw := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var punten: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in punten.size():
			punten[i] = (punten[i] + Vector3(0, optillen * S, 0)) * factor
		arrays[Mesh.ARRAY_VERTEX] = punten
		nieuw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		nieuw.surface_set_material(s, mesh.surface_get_material(s))
	return nieuw


## Straaljager: slanke romp met puntige neus, deltavleugels, twee schuine staartvinnen.
func _straaljager(st: SurfaceTool) -> void:
	var k := Stad.JET_KLEUR
	_doos(st, Vector3(50, 7, 8), k, Vector3(-2, 6, 0))
	_plat(st, [Vector2(23, -4), Vector2(23, 4), Vector2(36, 0)], 6, 4, k)                         # neus
	_plat(st, [Vector2(8, 0), Vector2(-18, -27), Vector2(-26, -27), Vector2(-22, 0)], 5, 1.5, k.darkened(0.15))
	_plat(st, [Vector2(8, 0), Vector2(-22, 0), Vector2(-26, 27), Vector2(-18, 27)], 5, 1.5, k.darkened(0.15))
	for kant in [-1.0, 1.0]:
		_doos(st, Vector3(10, 11, 1.5), k.darkened(0.3), Vector3(-22, 14, kant * 4))           # staartvinnen
	_doos(st, Vector3(12, 4, 5), Color("#ffcf5a"), Vector3(12, 11, 0))                         # cockpit
	_doos(st, Vector3(3, 5, 6), Color("#2b2f36"), Vector3(-28, 6, 0))                          # uitlaat


## Een platte vorm (bovenaanzicht `punten`: x vooruit, y opzij) op hoogte h met dikte d.
func _plat(st: SurfaceTool, punten: Array, h: float, d: float, kleur: Color) -> void:
	var n := punten.size()
	var p3 := func(q: Vector2, y: float) -> Vector3: return Vector3(q.x, y, q.y) * S
	for i in range(1, n - 1):
		for y in [h + d / 2, h - d / 2]:
			_drie(st, p3.call(punten[0], y), p3.call(punten[i], y), p3.call(punten[i + 1], y), kleur)
	for i in n:
		var a: Vector2 = punten[i]
		var b: Vector2 = punten[(i + 1) % n]
		_vier(st, p3.call(a, h - d / 2), p3.call(b, h - d / 2), p3.call(b, h + d / 2), p3.call(a, h + d / 2), kleur.darkened(0.2))


func _heli_mesh(kleur: Color, met_wieken := true) -> Mesh:
	var sleutel := "heli %s %s" % [kleur.to_html(), met_wieken]
	if _auto_meshes.has(sleutel):
		return _auto_meshes[sleutel]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var donker := Color("#2b2f36")
	# Landingsgestel: twee ski's met elk twee pootjes
	for kant in [-1.0, 1.0]:
		_doos(st, Vector3(30, 1.6, 1.8), donker, Vector3(0, 0.8, kant * 10))
		_doos(st, Vector3(3, 1.6, 1.8), donker, Vector3(15.5, 1.8, kant * 10))   # opgebogen puntje
		for x in [-7.0, 7.0]:
			_doos(st, Vector3(1.3, 6, 1.3), Color("#9aa1ab"), Vector3(x, 4.5, kant * 9))
	_doos(st, Vector3(28, 14, 18), kleur, Vector3(0, 14, 0))
	_doos(st, Vector3(30, 4, 4), kleur, Vector3(-26, 16, 0))
	_doos(st, Vector3(7, 9, 1.5), kleur.darkened(0.2), Vector3(-40, 20, 0))          # staartvin
	if met_wieken:
		_doos(st, Vector3(1.5, 7, 1.5), donker, Vector3(-40, 17, 3))                 # staartrotor
	_doos(st, Vector3(8, 8, 14), Color("#9fd8ff"), Vector3(12, 16, 0))
	_doos(st, Vector3(3, 4, 3), donker, Vector3(0, 23, 0))                            # rotoras
	if met_wieken:  # jouw eigen heli krijgt losse, draaiende wieken (_rotor)
		_doos(st, Vector3(70, 1.5, 4), Color("#1d0f05"), Vector3(0, 25, 0))
		_doos(st, Vector3(4, 1.5, 70), Color("#1d0f05"), Vector3(0, 25, 0))
	var lampen := SurfaceTool.new()
	lampen.begin(Mesh.PRIMITIVE_TRIANGLES)
	_doos(lampen, Vector3(2, 2, 2), Color(1, 0.15, 0.15, 0.25), Vector3(-40, 25, 0))   # knipperlicht op de staart
	_doos(lampen, Vector3(1.5, 2, 2), Color(1, 0.2, 0.2), Vector3(3, 14, -9.2))       # rood links
	_doos(lampen, Vector3(1.5, 2, 2), Color(0.2, 1, 0.3), Vector3(3, 14, 9.2))        # groen rechts
	_doos(lampen, Vector3(1, 2.5, 4), Color("#fffbd0"), Vector3(14.2, 9, 0))          # landingslamp
	var mesh := _commit(st)
	lampen.set_material(_autolamp_mat)
	lampen.commit(mesh)
	mesh = _schaal_mesh(mesh, 1.4, 2.0)  # iets groter, en hij staat op het platform (2 hoog)
	_auto_meshes[sleutel] = mesh
	return mesh


func _blok_mesh(sleutel: String, delen: Array) -> Mesh:
	if _auto_meshes.has(sleutel):
		return _auto_meshes[sleutel]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in delen:
		_doos(st, d[0], d[1], d[2])
	var mesh := _commit(st)
	_auto_meshes[sleutel] = mesh
	return mesh


## Zet een model uit een pool neer (net als put() in het origineel).
## Modellen die dit beeldje niet gebruikt worden, worden aan het eind verborgen.
func _zet(sleutel: String, mesh: Mesh, p: Vector2, hoek := 0.0, hoogte := 0.0) -> MeshInstance3D:
	var mi: MeshInstance3D = _pool_3d.get(sleutel)
	if mi == null:
		mi = MeshInstance3D.new()
		add_child(mi)
		_pool_3d[sleutel] = mi
	mi.mesh = mesh
	mi.visible = true
	mi.set_meta("beeld", _beeld)
	mi.position = naar_3d(p, hoogte)
	mi.rotation = Vector3(0, -hoek, 0)
	return mi


func _werk_extra_bij() -> void:
	_beeld += 1
	var dichtbij := func(p: Vector2, r := 1200.0) -> bool: return absf(p.x - spel.pos.x) < r and absf(p.y - spel.pos.y) < r
	var nu := Time.get_ticks_msec() / 1000.0
	# Treinen: 4 wagons per trein, op het verhoogde spoor
	for ti in spel.treinen.size():
		var tr: Dictionary = spel.treinen[ti]
		for k in 4:
			var s0: float = tr.s - k * 66
			var p: Vector2 = spel.spoor_punt(s0).p
			if not dichtbij.call(p, 1500):
				continue
			var a: float = (spel.spoor_punt(s0 + 18).p - spel.spoor_punt(s0 - 18).p).angle()
			var kl: Color = tr.kleur if k == 0 else Color("#2563eb")
			_zet("trein%d_%d" % [ti, k], _blok_mesh("wagon" + kl.to_html(), [[Vector3(60, 20, 24), kl, Vector3(0, 12, 0)], [Vector3(52, 6, 25), Color("#9fd8ff"), Vector3(0, 16, 0)]]), p, a, 48)
	# Bezorgbusje, wrakken, racers, boten, politiebusje
	# Vlaggetje van de brievenbus: omhoog (geel) als er post in ligt
	var bus_p := Spel.BRIEVENBUS + Vector2(14, 0)
	if Spel.thuisland() and dichtbij.call(bus_p):
		if spel.brievenbus.is_empty():
			_zet("bbvlag", _blok_mesh("bbvlag_neer", [[Vector3(1, 1.5, 10), Color("#9ca3af"), Vector3(8.6, 15, -2)],
				[Vector3(1, 4, 4), Color("#9ca3af"), Vector3(8.6, 15, -7)]]), bus_p)
		else:
			_zet("bbvlag", _blok_mesh("bbvlag_op", [[Vector3(1, 16, 1), Color("#d1d5db"), Vector3(8.6, 22, 0)],
				[Vector3(1, 6, 8), Color("#ffd23f"), Vector3(8.6, 27, -4.5)]]), bus_p)
	if spel.bezorgbus != null:
		_zet("bus", _auto_mesh("van", Color("#ffb703"), false), Vector2(spel.bezorgbus.x, spel.bezorgbus.y), spel.bezorgbus.a)
	for i in spel.wrakken.size():
		var w: Dictionary = spel.wrakken[i]
		if dichtbij.call(w.pos):
			_zet("wrak%d" % i, _auto_mesh(w.type, Color("#3a3a3a"), false, -1, false), w.pos, w.hoek)
	if spel.race != null:
		for i in spel.race.rs.size():
			var o: Dictionary = spel.race.rs[i]
			_zet("racer%d" % i, _auto_mesh("sport", Color(o.c), false), Vector2(o.x, o.y), o.a)
	if spel.boot_rit != null:
		_zet("boot", _auto_mesh("van", Color("#8a5a3a"), false), Vector2(spel.boot_rit.x, spel.boot_rit.y), spel.boot_rit.a, -4)
	var J = spel.gevangenis
	if J != null and spel.kamer == "":
		_zet("busje", _auto_mesh("van", Color("#f4f6fb"), false, int(nu * 4) % 2), Vector2(J.x, J.y), J.a, 0 if J.fase == "rit" else -4)
	# Vliegtuigen
	if spel.politie_vliegtuig != null:
		var pv: Dictionary = spel.politie_vliegtuig
		_zet("politievliegtuig", _vliegtuig_mesh(Color("#1f3f8f"), true), Vector2(pv.x, pv.y), pv.a, 160)
	var f = spel.val_vliegtuig
	if f != null:
		var m := _heli_mesh(f.kleur) if f.soort == "heli" else _vliegtuig_mesh(f.kleur, false)
		_zet("valvliegtuig", m, Vector2(f.x, f.y), f.a, maxf(0, f.hoogte) * 160)
	if spel.rc != null:
		var mi := _zet("rc", _vliegtuig_mesh(Color(Spel.RCM[spel.rc.m].c), false), Vector2(spel.rc.x, spel.rc.y), spel.rc.a, 70)
		mi.scale = Vector3.ONE * 0.25
	if spel.te_voet and spel.parachute >= 0:
		_zet("parachute", _blok_mesh("parachute", [[Vector3(60, 6, 50), Color("#e8412c"), Vector3(0, 50, 0)], [Vector3(30, 8, 50), Color.WHITE, Vector3(0, 55, 0)]]), spel.pos, spel.hoek, spel.parachute * 160)
	if spel.haai != null:
		_zet("haai", _blok_mesh("vin", [[Vector3(18, 12, 3), Color("#4a5866"), Vector3(0, 4, 0)]]), Vector2(spel.haai.x, spel.haai.y), spel.haai.a, -2)
	# Bewakers op het militaire vliegveld
	for i in spel.bewakers.size():
		var g: Dictionary = spel.bewakers[i]
		if dichtbij.call(g.pos, 900):
			_zet("bewaker%d" % i, _poppetje_mesh_kort(Spel.BEWAKER_OUTFIT), g.pos, g.hoek)
	# De andere personages
	for i in 3:
		var c: Dictionary = spel.personages[i]
		if i == spel.personage or not spel.personage_vrij(i) or c.pos == null or not dichtbij.call(c.pos, 700):
			continue
		var o: Dictionary = c.out if c.out != null else spel.outfit
		_zet("personage%d" % i, _poppetje_mesh_kort(o), c.pos, c.hoek)
	# Ongebruikte modellen verbergen
	for k in _pool_3d:
		var mi: MeshInstance3D = _pool_3d[k]
		if mi.visible and mi.get_meta("beeld", -1) != _beeld:
			mi.visible = false


func _poppetje_mesh_kort(o: Dictionary) -> Mesh:
	var sleutel := "pop %s %s %s" % [o.shirt, o.pants, o.hair]
	if not _auto_meshes.has(sleutel):
		_auto_meshes[sleutel] = _poppetje_mesh(Color(o.shirt), Color(o.pants), Color(o.hair), 0, POP_SCHAAL)
	return _auto_meshes[sleutel]


## Dag en nacht: de zon draait mee met de klok (op om 7 uur, onder om 18 uur),
## de lucht kleurt bij zonsondergang en 's nachts schijnt de maan.
func _werk_dag_nacht_bij() -> void:
	var dk := spel.donker()
	var uur := fmod(spel.spel_min, 1440) / 60.0
	var weer_nu: float = spel.bewolking + spel.regen * 2.0 + spel.mist * 4.0
	# De lucht hoeft niet elk beeldje opnieuw: alleen als de klok of het weer genoeg veranderd is
	if absf(uur - _lucht_uur) > 0.02 or absf(weer_nu - _lucht_weer) > 0.02:
		_lucht_uur = uur
		_lucht_weer = weer_nu
		_werk_lucht_bij(uur, dk)
	# Regen en natte grond (goedkoop, dus wel elk beeldje)
	var regen: float = spel.regen if spel.kamer == "" else 0.0
	_regen.visible = regen > 0.01
	_regen_mat.set_shader_parameter("regen", regen)
	_regen_mat.set_shader_parameter("licht", 1.0 - 0.6 * dk)
	_grond_mat.set_shader_parameter("nat", spel.nat)
	_werk_bliksem_bij(dk)
	# Te voet een lampje om je heen, in een auto een echte koplampbundel
	var in_auto := not spel.te_voet and spel.gevangenis == null  # ook vliegtuig/heli: landingslicht
	_koplamp.light_energy = 0.0 if in_auto else dk * 1.6
	_koplamp.visible = dk > 0 and not in_auto
	_koplamp_spot.light_energy = dk * 6.0 if in_auto else 0.0
	_koplamp_spot.visible = dk > 0 and in_auto
	_autolamp_mat.set_shader_parameter("nacht", dk)
	_bundel_mat.set_shader_parameter("nacht", dk)
	_gevel_mat.set_shader_parameter("nacht", dk)
	_poel_mat.set_shader_parameter("nacht", dk)
	_lamp_mat.emission_energy_multiplier = 4.0 * dk
	_poelen.visible = dk > 0  # overdag hoeft de videokaart ze niet te tekenen


## Bliksem: alles licht even op (lucht, mist en omgevingslicht) en er verschijnt een schicht.
func _werk_bliksem_bij(dk: float) -> void:
	var b: float = spel.bliksem if spel.kamer == "" else 0.0
	_env.ambient_light_energy = 0.5 - 0.35 * dk + b * 1.3
	_env.background_energy_multiplier = 1.0 + b * (1.5 + 3.0 * dk)  # de lucht opeens fel (goedkoper dan de shader aanpassen)
	_env.fog_light_color = _mist_kleur.lerp(Color(0.85, 0.88, 1.0), b * 0.6)
	if spel.bliksem_nr != _schicht_nr:
		_schicht_nr = spel.bliksem_nr
		_maak_schicht()
	if _schicht != null:
		_schicht.visible = b > 0.25
		_schicht_mat.set_shader_parameter("flits", b)


## Een nieuwe zigzaggende bliksemschicht, ergens in de verte rond de camera.
func _maak_schicht() -> void:
	if _schicht == null:
		_schicht_mat = ShaderMaterial.new()
		_schicht_mat.shader = Shader.new()
		_schicht_mat.shader.code = SCHICHT_SHADER
		_schicht = MeshInstance3D.new()
		_schicht.material_override = _schicht_mat
		_schicht.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_schicht)
	var cam := camera.global_position
	# Ergens vóór de camera (anders zie je hem bijna nooit), tussen 100 en 190 meter ver.
	# Niet te hoog: de camera kijkt schuin omlaag en ziet maar een strookje lucht
	var voor := -camera.global_basis.z
	var kant := Vector2.from_angle(atan2(voor.z, voor.x) + randf_range(-0.5, 0.5)) * randf_range(100, 190)
	var boven := Vector3(cam.x + kant.x, 60, cam.z + kant.y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_schicht_tak(st, boven, Vector3(0, -1, 0), 12, 3.0, cam, true)
	_schicht.mesh = st.commit()


## Een tak van de schicht: stukjes met een willekeurige knik. Soms splitst er een zijtak af.
func _schicht_tak(st: SurfaceTool, p: Vector3, richting: Vector3, stukken: int, dik: float, cam: Vector3, hoofd: bool) -> void:
	for i in stukken:
		var q := p + (richting + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))).normalized() * randf_range(4, 7)
		if q.y < 0:
			q.y = 0
		# Een plat strookje van p naar q dat naar de camera kijkt
		var opzij := (q - p).cross(cam - p).normalized() * dik * 0.5
		for hoek in [[p - opzij, 0.0], [p + opzij, 1.0], [q + opzij, 1.0], [p - opzij, 0.0], [q + opzij, 1.0], [q - opzij, 0.0]]:
			st.set_uv(Vector2(hoek[1], 0))
			st.add_vertex(hoek[0])
		p = q
		if p.y <= 0:
			return
		if hoofd and randf() < 0.2:
			var zij := Vector3(randf_range(-1, 1), -0.6, randf_range(-1, 1)).normalized()
			_schicht_tak(st, p, zij, randi_range(3, 6), dik * 0.5, cam, false)


## Zet zon/maan, luchtkleuren en mist voor dit uur.
func _werk_lucht_bij(uur: float, dk: float) -> void:
	# Zonnebaan: t = 0 bij zonsopkomst (7 uur), 1 bij zonsondergang (18 uur)
	var t := (uur - 7.0) / 11.0
	var zon_hoogte := sin(t * PI) * deg_to_rad(62)     # negatief = onder de horizon
	var zon_draai := lerpf(deg_to_rad(100), deg_to_rad(-100), t)
	var zon_dir := Basis.from_euler(Vector3(-zon_hoogte, zon_draai, 0)) * Vector3(0, 0, 1)
	# De maan staat er ongeveer tegenover
	var tm := fposmod(uur - 18.5, 24.0) / 12.5
	var maan_hoogte := sin(clampf(tm, 0, 1) * PI) * deg_to_rad(50)
	var maan_draai := lerpf(deg_to_rad(80), deg_to_rad(-80), tm)
	var maan_dir := Basis.from_euler(Vector3(-maan_hoogte, maan_draai, 0)) * Vector3(0, 0, 1)
	# Zonsondergang: hoe dichter de zon bij de horizon, hoe meer oranje
	var gloed := 0.0
	if t > -0.2 and t < 1.2:
		gloed = smoothstep(0.0, 1.0, clampf(1.0 - absf(rad_to_deg(zon_hoogte) - 2.0) / 22.0, 0, 1))
	var oranje := Color("#ff8a4c")

	var dag := zon_hoogte > deg_to_rad(-2)
	if dag:
		# Overdag schijnt het licht vanuit de zon; laag bij de horizon niet te plat (lange schaduwen)
		_zon.rotation = Vector3(-maxf(zon_hoogte, deg_to_rad(14)), zon_draai, 0)
		_zon.light_color = Color("#fff4e0").lerp(Color("#ffa060"), gloed)
		_zon.light_energy = (0.8 - 0.7 * dk) * (1.0 - 0.65 * spel.bewolking)
		_zon.shadow_enabled = spel.bewolking < 0.85  # bij zware bewolking geen schaduw (scheelt ook rekenwerk)
	else:
		# 's Nachts geeft de maan een zwak blauw licht, zonder schaduw (scheelt rekenwerk)
		_zon.rotation = Vector3(-maxf(maan_hoogte, deg_to_rad(25)), maan_draai, 0)
		_zon.light_color = Color("#9fb4ff")
		_zon.light_energy = 0.12 * (1.0 - 0.8 * spel.bewolking)
		_zon.shadow_enabled = false

	var horizon := Color("#9fcdee").lerp(Color("#0b1030"), dk).lerp(oranje, gloed * 0.75)
	var top := Color("#2f6fc0").lerp(Color("#05081a"), dk).lerp(Color("#4a3a7a"), gloed * 0.4)
	_lucht.set_shader_parameter("top_kleur", top)
	_lucht.set_shader_parameter("horizon_kleur", horizon)
	_lucht.set_shader_parameter("gloed_kleur", Color("#ff6a3a"))
	_lucht.set_shader_parameter("gloed", gloed)
	_lucht.set_shader_parameter("zon_kleur", Color("#fff2d0").lerp(Color("#ff7a30"), gloed))
	_lucht.set_shader_parameter("zon_dir", zon_dir)
	_lucht.set_shader_parameter("maan_dir", maan_dir)
	_lucht.set_shader_parameter("nacht", dk)
	# Wolken: wit overdag, oranje bij zonsondergang, donker 's nachts, grijs bij regen
	var wolk := Color("#eef2f7").lerp(Color("#ffb486"), gloed * 0.7).lerp(Color("#1a2035"), dk)
	wolk = wolk.lerp(wolk.darkened(0.45), spel.regen)
	_lucht.set_shader_parameter("wolken", spel.bewolking)
	_lucht.set_shader_parameter("wolk_kleur", wolk)
	# Mist en regen: de fog wordt dikker en grijzer
	var grijs := Color("#b8c0c8").lerp(Color("#20242c"), dk)
	horizon = horizon.lerp(grijs, clampf(spel.mist + spel.regen * 0.6, 0, 1))
	_env.fog_density = 0.004 + 0.06 * spel.mist + 0.01 * spel.regen
	_env.fog_sky_affect = 0.3 + 0.7 * spel.mist
	_env.fog_light_color = horizon
	_mist_kleur = horizon
	_grond_mat.set_shader_parameter("lucht", horizon)
	_water_mat.set_shader_parameter("lucht", horizon.lerp(top, 0.3))
	_water_mat.set_shader_parameter("nacht", dk)


## Schijven bij de belangrijke deuren, zodat je ze in 3D ook ziet.
func _maak_schijven() -> void:
	var plekken := [[Spel.THUIS, "#7dff8a"], [Spel.ZIEKENHUIS, "#ff4d5e"], [Spel.GARAGE, "#5df2ff"],
		[Spel.GYM, "#ff9f1c"], [Spel.MISSIEBORD, "#c77dff"], [Spel.HANGAR, "#ffd23f"], [Spel.RACE_START, "#ff8a1f"],
		[Spel.HELIWINKEL, "#ffd23f"], [Spel.BANK, "#14532d"], [Spel.BRIEVENBUS, "#e11d48"], [Spel.TERMINAL, "#2f80ed"]]
	if not Spel.thuisland():
		plekken = [[Spel.HANGAR, "#ffd23f"], [Spel.HELIWINKEL, "#ffd23f"], [Spel.TERMINAL, "#2f80ed"], [Spel.LAND_BORD, "#c77dff"],
			[Spel.GYM, "#ff9f1c"], [Spel.ZIEKENHUIS, "#ff4d5e"]]
	if Stad.land == Stad.VILLA_LAND:
		plekken.append([Spel.VILLA, "#ffd23f"])
	if Stad.land == Stad.RHUIS_LAND:
		plekken.append([Spel.RHUIS, "#ff8a1f"])
	for g in spel.garages:
		if g.land == Stad.land:
			plekken.append([g.pos, "#9ca3af"])
	for st in spel.stations:
		plekken.append([st.pos, "#ff5dd2"])
		plekken.append([st.c, "#ff5dd2", Spel.PERRON_H + 1])   # instappen: het roze rondje op het perron
	if Spel.thuisland():
		for hp in Spel.INBRAAK_HUIZEN:
			plekken.append([hp, "#e8412c"])
	var schijf := CylinderMesh.new()
	schijf.top_radius = 20 * S
	schijf.bottom_radius = 20 * S
	schijf.height = 2 * S
	schijf.radial_segments = 20
	schijf.rings = 1
	var materialen := {}
	for pl in plekken:
		if not materialen.has(pl[1]):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(pl[1], 0.6)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			materialen[pl[1]] = mat
		var mi := MeshInstance3D.new()
		mi.mesh = schijf
		mi.material_override = materialen[pl[1]]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = naar_3d(pl[0], pl[2] if pl.size() > 2 else 1.5)
		add_child(mi)
	for st in spel.stations:
		_bord("STATION " + str(st.n).to_upper(), Color("#1f3f8f"), Vector3(st.c.x, 90, st.c.y))


## Het Turbo Circuit tekenen we in de grondtextuur (net als het origineel).
func _teken_circuit_in(img: Image) -> void:
	var k := float(PX) / T
	var lagen := [[Spel.BAAN_BREED + 20, Color("#d9c79a")], [Spel.BAAN_BREED + 6, Color("#e8412c")], [Spel.BAAN_BREED, Color("#3b3f46")]]
	var x0 := Stad.CX0 * PX
	var y0 := Stad.CY0 * PX
	var cs := Stad.CS * PX
	for y in range(0, cs, int(40 * k) * 2):
		img.fill_rect(Rect2i(x0, y0 + y, cs, int(20 * k)), Color("#5aa855"))
	for laag in lagen:
		var r := int(laag[0] * k)
		for i in range(0, spel.baan.size(), 2):
			var c := Vector2i(spel.baan[i] * k)
			for dy in range(-r, r + 1):
				var w := int(sqrt(r * r - dy * dy))
				img.fill_rect(Rect2i(c.x - w, c.y + dy, 2 * w + 1, 1), laag[1])


## Het verhoogde spoor met pilaren en de perrons van de stations.
func _maak_spoor(st: SurfaceTool) -> void:
	var H := 46.0
	var x0 := Spel.SPOOR_X0
	var y0 := Spel.SPOOR_Y0
	var x1 := Spel.SPOOR_X1
	var y1 := Spel.SPOOR_Y1
	for zijde in [[x0, y0, x1, y0], [x1, y0, x1, y1], [x1, y1, x0, y1], [x0, y1, x0, y0]]:
		var a := Vector2(zijde[0], zijde[1])
		var b := Vector2(zijde[2], zijde[3])
		var L := a.distance_to(b) + 24
		var horizontaal := a.y == b.y
		var m := (a + b) / 2
		_doos(st, Vector3(L if horizontaal else 24.0, 5, 24.0 if horizontaal else L), Color("#6b7280"), Vector3(m.x, H, m.y))
		var n := floori((L - 24) / (4 * T))
		for k in n + 1:
			var p := a.lerp(b, float(k) / n)
			_doos(st, Vector3(8, H, 8), Color("#9ca3af"), Vector3(p.x, H / 2, p.y))
	for s in spel.stations:
		var c: Vector2 = s.p + s.r * 32
		var langs: bool = s.r.x == 0
		_doos(st, Vector3(5 * T if langs else 40.0, 4, 40.0 if langs else 5 * T), Color("#c8b89a"), Vector3(c.x, H, c.y))
		_maak_station_trap(st, s, H)


## Loopbrug van het perron over de weg, een trap langs de stoep naar beneden en een loket.
func _maak_station_trap(st: SurfaceTool, s: Dictionary, H: float) -> void:
	var r: Vector2 = s.r
	var l: Vector2 = s.langs
	var dik := func(v: Vector2, a: float, b: float) -> Vector3:  # maat in x/z: a langs l, b langs r
		var d := (l * a + r * b).abs()
		return Vector3(d.x, 0, d.y)
	# Loopbrug: van de rand van het perron (r*50) tot boven de stoep (r*96)
	var bm: Vector2 = s.p + r * 73 + l * 60
	var bmaat: Vector3 = dik.call(bm, 24, 46)
	_doos(st, Vector3(bmaat.x, 4, bmaat.z), Color("#9ca3af"), Vector3(bm.x, H, bm.y))
	for kant in [-1.0, 1.0]:  # leuningen
		var lp: Vector2 = bm + l * 12 * kant
		var lm: Vector3 = dik.call(lp, 1.5, 46)
		_doos(st, Vector3(lm.x, 10, lm.z), Color("#e5e7eb"), Vector3(lp.x, H + 7, lp.y))
	# Trap: 12 treden van boven (bij de loopbrug) naar beneden (langs het spoor)
	var n := 12
	for k in n:
		var t := float(k) / n
		var tp: Vector2 = s.p + r * 92 + l * lerpf(72, 165, t)
		var h := H * (1.0 - t)
		var tm: Vector3 = dik.call(tp, 93.0 / n + 1, 26)
		_doos(st, Vector3(tm.x, h + 2, tm.z), Color("#9ca3af") if k % 2 else Color("#b8bec6"), Vector3(tp.x, (h + 2) / 2, tp.y))
	var top: Vector2 = s.p + r * 92 + l * 60      # bordes bovenaan de trap
	var om: Vector3 = dik.call(top, 26, 26)
	_doos(st, Vector3(om.x, 4, om.z), Color("#9ca3af"), Vector3(top.x, H, top.y))
	_doos(st, Vector3(6, H, 6), Color("#6b7280"), Vector3(top.x, H / 2, top.y))
	# Loket: een hokje tegen de gebouwen met een raampje en een bord
	var lk: Vector2 = s.loket
	var km: Vector3 = dik.call(lk, 50, 30)
	_doos(st, Vector3(km.x, 34, km.z), Color("#1f3f8f"), Vector3(lk.x, 17, lk.y))
	var raam: Vector2 = lk - r * 15
	var rm: Vector3 = dik.call(raam, 30, 1.5)
	_doos(st, Vector3(rm.x, 12, rm.z), Color("#9fd8ff"), Vector3(raam.x, 22, raam.y))
	var bank: Vector3 = dik.call(raam, 34, 6)
	_doos(st, Vector3(bank.x, 3, bank.z), Color("#e5e7eb"), Vector3(raam.x - r.x * 3, 14, raam.y - r.y * 3))
	_bord("KAARTJES", Color("#ffd23f"), Vector3(lk.x, 52, lk.y))
