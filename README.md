# Turbo Stad

Een open-wereld-stadspel gemaakt met [Godot 4](https://godotengine.org/), met zowel een **2D**- als een **3D**-weergave (wisselen met `V`).

Rijd door een stad van 90×90 tegels, verzamel munten, bezorg pakketjes, ontloop de politie en voer de 15 missies van Baas Bram uit. Het spel is oorspronkelijk gemaakt als HTML-spel (`origineel/TurboStad.html`) en daarna omgezet naar Godot.

## Wat zit erin

- Rijden, uitstappen, lopen en auto's stelen; verkeer en voetgangers met zebrapaden
- Politie en sterren, gepakt worden, gevangenis en een eiland
- Huis met 3 verdiepingen, winkel, bank, gym, garage met upgrades en eigen garages
- Honger, slaap, leven, ziekenhuis en een dag-en-nachtritme
- Circuitrace, trein, vliegtuig, helikopter, parachute, RC-vliegtuig, boot, taxi
- Telefoon met chat, bestellen en missies
- Muziek en radio, volledig in code gemaakt
- Opslaan en laden in 3 opslagvakken

## Spelen

1. Installeer [Godot 4.8](https://godotengine.org/download) (of nieuwer).
2. Download deze repository (groene knop **Code → Download ZIP**, of `git clone`).
3. Open Godot, klik op **Importeren** en kies het bestand `project.godot`.
4. Druk op **F5** (of de afspeelknop rechtsboven).

## Besturing

| Toets | Actie |
|---|---|
| `W` / `↑` | Gas |
| `S` / `↓` | Rem / achteruit |
| `A` `D` / `←` `→` | Sturen |
| `Spatie` / `Shift` | Turbo |
| `V` | Wisselen tussen 2D en 3D |
| `E` | Uitstappen / instappen / auto stelen |
| `F` | Gadget gebruiken |
| `Q` / `Tab` | Volgende gadget |
| `R` | Beroven |
| `B` | Omkleden |
| `C` | Personages |
| `H` | Toeteren |
| `K` | Grote kaart (of klik op de minikaart) |
| `G` | RC-vliegtuig |
| `P` | Telefoon |
| `T` | Radio |
| `M` | Muziek |
| `Esc` | Menu |

## Projectopbouw

| Map | Inhoud |
|---|---|
| `scenes/` | Hoofdscène (`main.tscn`), HUD en menu |
| `scripts/` | Alle GDScript-code: spellogica (`spel_*.gd`), 2D-weergave, 3D-weergave (`wereld_3d.gd`), panelen, muziek |
| `origineel/` | Het oorspronkelijke HTML-spel |

De spellogica is een keten van scripts die elkaar uitbreiden:
`spel_basis.gd` → `spel_leven.gd` → `spel_binnen.gd` → `spel_vervoer.gd` → `spel.gd`.

## Plannen

- De 3D-versie mooier maken: belichting, verlichte ramen, koplampen 's nachts, particles.
