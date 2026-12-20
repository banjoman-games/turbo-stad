# Turbo Stad – Godot project

## Taal
- Spreek altijd in het Nederlands.

## Project
- Turbo Stad is eerder in een andere thread op Claude online gemaakt als HTML-spel.
- Doel: dit spel namaken in Godot, wederom met zowel een 2D- als een 3D-speloptie.
- In Godot kan de 3D-versie uiteindelijk veel mooier worden gemaakt.
- We beginnen met een simpele conversie van het HTML-spel naar Godot.

## Over de gebruiker
- Heeft nog geen ervaring met Godot.
- Wil stap voor stap leren hoe Godot werkt en wat je er allemaal mee kunt.
- Geef af en toe tips om nieuwe dingen uit te proberen, zowel:
  - voor features die Claude genereert, als
  - dingen die de gebruiker zelf via de Godot-UI (editor) kan doen.

## Opbouw van het Godot-project
- Origineel: `origineel/TurboStad.html` (canvas 2D + three.js 3D, ~1700 regels JS). Gebruik dit als bron voor regels, getallen en kleuren.
- `scripts/stad.gd` (`Stad`): de kaart (`NX` x `NY` = 130x90 tegels van 56 px). De oude stad (x < 90) gebruikt dezelfde seed-7 random als het origineel en is identiek. Oost (x 90-129, `_maak_oost`, eigen RNG) heeft wolkenkrabbers, een huizenwijk (`tuinen`), de grote `LUCHTHAVEN` en de militaire `BASIS` (met `LH_BAAN`/`BASIS_BAAN`). Gebouwen in Oost staan in `stad.extra` (rect, h, kleur, soort, dak, zaad); 2D (kaart_2d `_teken_oost_*`) en 3D (wereld_3d `_maak_oost`, `_teken_oost_in`) lezen die lijst. Een straaljager is een vliegtuig met kleur `Stad.JET_KLEUR` (sneller; aparte modellen in teken.gd/wereld_3d).
- Landen: `Stad.LANDEN` (0 Turbo Stad, 1 Megastad, 2 Palmeiland), `static var Stad.land`. Land 1/2 maakt `_maak_ander_land()`: zelfde wegenraster, alle gebouwen in `extra`, parken in `stad.parken` (palmen op Palmeiland), tegel `ZAND`. De luchthaven (`_maak_luchthaven`) ligt in elk land op dezelfde plek. `Spel.thuisland()` schakelt alles van Turbo Stad uit in de andere landen (missies, trein, circuit, gevangenis, basis, garages, personages, markeringen in alle weergaven). Gepakt/K.O. werkt in elk land hetzelfde (bureau, ziekenhuis, gevangenis, eiland).
- Reizen: terminal-ingang `Spel.TERMINAL` → kamer `terminal` (ticketbalie → paneel `tickets` → `koop_ticket`, beveiliging `controle` 1, paspoort `controle` 2, poortje `TERMINAL_POORTJE`, gate) → kamer `cabine` (stoel `STOEL`, `_vlucht_tik`) → `reis_naar(n)`: opslaan (met `land`), signaal `reizen`, main laadt de scene opnieuw via `static var _direct` en start meteen; `Spel.aankomst` zet je buiten bij de terminal. main `_start` herlaadt ook als een opslagvak in een ander land staat.
- In elk land: pakketdepot, winkelcentrum, sportschool, 3 politiebureaus, ziekenhuis en gevangenis op dezelfde blokken als thuis (`Stad.LAND_GEBOUWEN`, extra-soorten "depot"/"winkelcentrum"/"gym"/"politie"/"ziekenhuis"/"gevangenis"), dus `Spel.DEPOT`/`WINKEL`/`GYM`/`POLITIEBUREAUS`/`ZIEKENHUIS`/`GEVANGENIS_DEUR` kloppen overal; het gevangeniseiland wordt in elk land getekend; bezorgen werkt ook in het buitenland. Winkelcentrum heet per land anders (De Turbo / Megastad Mall / Palm Plaza).
- Vliegen boven gebouwen: `dak_hoogte(p)` (spel_vervoer) is de laagste hoogte daar, zodat vliegtuig en heli nooit in een gebouw zakken; zit je er toch in, dan mag je eruit vliegen (`_vlieg_beweeg`).
- Cabine: stoelen 3-4-3 (`STOEL_LETTERS`, `STOEL_X`, `STOEL_RIJEN`, `stoel_rect`), je kiest je stoel in paneel `tickets` (`_bouw_stoelkeuze`, `bezet`), `_maak_cabine()` maakt de andere stoelen vast. Raamstoel (A/K): E tijdens de vlucht = `raam_kijken`, binnen_2d `_teken_raam` (2D en 3D).
- In het buitenland: Villa Bram op Palmeiland (`Stad.VILLA_LAND/VILLA_BLOK` = blok (5,2), want (3,2) is het ziekenhuis, extra-soort "villa"), huis van Ronnie in Megastad (`RHUIS_LAND/RHUIS_BLOK`, soort "rhuis"); in Turbo Stad zijn die blokken gewone gebouwen. Garages hebben een `land`. Klussenbord `Spel.LAND_BORD` → paneel `landmissie` → `LAND_MIS[land]` (gemaakt met `_punten_klus`, herhaalbaar, `M.land` = geen verhaalmissie).
- Passagiersvliegtuigen: kleur `Stad.JUMBO_KLEUR`, drie stuks bij de gates (`Stad.GATE_Y`, `jumbo_plek(g)`, loopbruggen `slurf(g)`), te stelen (log en traag).
- Terminal binnen: verdieping 0 = hal (tickets, controles, "Naar de gates"), 1 = gang met loopband (`LOOPBAND`) en gates (`GATE_X`, `_gate_plek`, `mijn_gate()` = ticket + 1), 2 = slurf naar de deur van het vliegtuig → cabine. In 3D: binnen_3d `_maak_gates` (poort in de muur met bord "GATE n" erboven, Label3D via `_muurbord`) en `_maak_vliegtuigdeur` (rechtopstaande deur aan het eind van de slurf). Je kunt er niet mee naar een ander land vliegen.
- Oude stad: het kleine vliegveld is nu `Stad.PARKEERPLAATS` (blokken "parkeer"/"parkeer2", vakken `Spel.parkeervakken()`, te stelen auto's met `steel`). Hangar, heliwinkel en heliplatforms staan op de luchthaven; de luchthaven heeft een inrit `Stad.LH_POORT`.
- Sterren: omverrijden geeft pas bij elke 2e persoon een ster (`_raak_teller`), 6 sterren vanaf 12. Winkels overvallen: R binnen in `OVERVAL_WINKELS` (shop, fastfood, rcshop) → `overval_winkel()` (spel_vervoer), buit + meteen 1 ster, één keer per speldag (`overvallen`).
- Deuren: `spel.deuren()` (muur gezocht vanaf de deurplek) → 2D `_teken_deur`, 3D `_maak_deuren` (lampje met `AUTOLAMP_SHADER`), nacht_2d gloed. Vensters (paneel) worden zo hoog als hun inhoud (`_pas_hoogte_aan`).
- Hekken: tegel `Stad.HEK` rond beide vliegvelden. `is_vast` (auto's, politie, vliegtuigen) houdt je tegen; te voet gebruikt `_vrij_te_voet` en klim je er langzaam overheen (`spel.klimt`). Voetgangers lopen er niet op (loop-kaart).
- Winkelcentrum De Turbo: blok (5,5) in de oude stad (in `GEEN_PARK`, dus de seed-7 random blijft gelijk), ingang `Spel.WINKEL`, kamer `winkelcentrum` (hal met fontein). De winkeldeuren in de hal (`CENTRUM_DEUREN`) gaan naar de kamers `shop`, `rcshop` en `fastfood` (Turbo Burger); `in_centrum` zorgt dat je daarna terug in de hal komt. De oude winkel, RC-shop en Turbo Burger hebben buiten geen eigen deur meer.
- Vliegen: `hoogte` gaat van 0 tot `MAX_HOOGTE` (4 = 640 px); je kiest zelf met de acties `stijgen`/`dalen` (Z/X, Page Up/Down) via `vlieg_doel`. 2D tekent hoogte boven 1 kleiner via `Teken.zicht()`. Tegen een gebouw vliegen (`stad.gebouw_hoogte(p)`, dezelfde hoogtes als het 3D-model) geeft schade (`_vlieg_crash`); kapot in de lucht = vliegtuig stort neer en jij hangt aan een noodparachute.
- Nachtlichten 3D: `AUTOLAMP_SHADER` (vertex-alpha 1 = gloeit 's nachts, 0,5 = altijd fel, 0,25 = knipperlicht). Vliegtuigen/heli's hebben navigatielichten (`_lampjes`), `_maak_baanlichten()` zet lampjes langs alle startbanen en rond de heliplatforms. In een vliegtuig/heli is `_koplamp_spot` een landingslicht schuin omlaag. Heliplatforms: `_maak_heliplatforms` (3D) en kaart_2d; de heli heeft ski's en is 1,4x zo groot.
- Trein: elk station (`stations[i]`) heeft `pos` (voor het loket → paneel "station" = kaartje kopen), `loket`, `trap`, `c` (midden perron = roze instaprondje) en `perron`. Op het station loop je echt: `perron` = index als je op perron/loopbrug/trap staat (`STATION_VLAKKEN` in eigen coördinaten a/b via `_station_ab`, `_check_trap` vanaf de stoep, `_perron_lopen`, `station_hoogte()` loopt op langs de trap). Instappen alleen in het rondje (`bij_instap`). 3D: `_maak_station_trap` (loopbrug, 12 treden, loket); in de trein hangt de camera vlak achter/boven de voorste wagon en kijkt vooruit (`_volg_camera`).
- Poppetje in 3D (jij, buiten en binnen): `wereld_3d.maak_pop()` maakt het lijf plus losse benen/armen (kinderen "been0/2", "arm0/2"), `zwaai_pop(pop, fase, hoeveel)` laat ze zwaaien (`loop_fase` gaat bij rennen 1,5x zo snel). Jouw heli in 3D heeft losse draaiende wieken (`_rotor`, `_staartrotor` als kinderen van `_speler_model`; `_heli_mesh(kleur, met_wieken)`).
- Klimmen over een hek: `klim` 0..1 (eerst omhoog klimmen, dan eroverheen, dan springen); 3D tilt het poppetje op, 2D tekent het groter met een schaduw.
- Maten: auto's staan in `AUTO_TYPES` (L/W, 25% groter dan het origineel). Poppetjes buiten: 2D 0,85 (`Teken.poppetje`), 3D `POP_SCHAAL` 0,75; binnen blijven ze 1,0/1,2. Vliegtuigen: 2D standaard schaal 1,6; 3D via `_schaal_mesh` (1,6, straaljager 1,5) met `_landingsgestel`.
- Bewakers op de basis: `spel_vervoer._bewakers_tik()`; ballonnen met `vijand: true` in `ballonnen` raken jou (leven -2) in plaats van de politie.
- Spellogica: een keten van scripts die elkaar uitbreiden (`extends`): `spel_basis.gd` → `spel_leven.gd` → `spel_binnen.gd` → `spel_vervoer.gd` → `spel.gd` (`class_name Spel`, op de node Spel in main.tscn). Alles in pixels, 60 tikken/s in `_physics_process` (1 tik = 1 frame uit het origineel). Weergaven lezen alleen uit `Spel`.
  - `spel_basis.gd`: auto's, verkeer, voetgangers, politie/sterren, gadgets (`GAD`, `voorraad`), outfit, upgrades.
  - `spel_leven.gd`: klok (`spel_min`, `donker()`), weer (`weer`, `WEER_SOORTEN`, `zet_weer()`; weergaven lezen `bewolking`/`regen`/`mist` 0..1, en `nat` in spel_basis maakt de weg glad), slaap/leven, stamina (geen honger meer: eten = `eet(punten)` → `sta_xp`, niveau `fit.sta` tot `FIT_MAX`, laat je langer rennen in `_loop`), ziekenhuis, eigen garages, kluis, omkleden, toeteren, vaste plekken (constanten).
  - `spel_binnen.gd`: binnenruimtes (`kamers`, `kamer`, `vd` = verdieping, `kpos`), winkel, inbraken, bank, gevangenis/eiland.
  - `spel_vervoer.gd`: trein, vliegtuig/heli/parachute, RC-vliegtuig, boot, politiebusje, route + auto-rijden (AStarGrid2D over de weg), bestellen/bezorgbus, taxi, beroven.
  - `spel.gd`: hoofdlus, toetsen, circuitrace, personages (C), telefoon/chat, 15 missies (`MIS`, met lambda's setup/tick/txt), einde (gepakt/K.O./cel), opslaan/laden (JSON in `user://`, 3 vakken).
  - Verkeer en voetgangers zijn getypeerde binnenklassen (`Spel.Auto`, `Spel.Ped`), geen Dictionaries: dat is ~2x sneller.
  - Snelheid: rooster voor buren, loop-tabel voor voetgangers, en ver weg minder vaak bijwerken. Een spelstap kost ~2,5 ms headless (meten met een SceneTree-script dat `_physics_process` timet).
  - Signalen naar main: `melding`, `bericht`, `paneel(soort)` (venster openen), `gepakt(titel, tekst)` (main roept na 2,6 s `na_einde()` aan), `geluid`.
- `scripts/kaart_2d.gd` + `verkeer_2d.gd`: 2D-weergave met `_draw()`; de kaart, het circuit en de dwarsliggers zijn in stukken geknipt zodat Godot buiten beeld niets tekent. `verkeer_2d` slaat alles buiten `_zicht` over. Lagen in kaart_2d: Water (canvas-shader `WATER_SHADER`: golfjes, glinstering, schuim), strand/eiland, Grond (asfalt/stoep/gras-details, deterministisch via `_toeval`), Vijvers, Schaduwen (stukken die opnieuw tekenen als de zon draait; richting uit `spel.schaduw()` in spel_leven, dezelfde zonnebaan als 3D), Gebouwen (daken met randen, zonnepanelen enz., straatbomen op dezelfde plekken als in 3D).
- `scripts/deeltjes_2d.gd`: deeltjes in 2D (zelfde regels als deeltjes_3d) plus bandensporen in een aparte node `sporen` onder Verkeer2D; main zet ze in Wereld2D.
- `scripts/teken.gd` (`Teken`): statische tekenhulpjes (poppetje met outfit, vliegtuig, heli, boot, parachute, ster, randpijl).
- `scripts/binnen_2d.gd`: CanvasLayer die binnenruimtes tekent (één functie per verdieping, `_vloer_<kamer>_<vd>`). Alle tekenhulpjes tekenen op `_doel`. In 3D tekent hij de ruimte (zonder poppetje/teksten) in een SubViewport-"fotovel" en de teksten over het 3D-beeld (`_teken_ui_3d`).
- `scripts/binnen_3d.gd`: SubViewport met eigen 3D-wereld voor binnenruimtes: het fotovel is de vloer en de bovenkant van de meubels (`vast`-rechthoeken worden blokken, lange dunne = tussenmuur), muren in de `muur`-kleur, trap, tralies, poppetje(s) met camera erachter. Wordt alleen opnieuw gebouwd als kamer/verdieping verandert; de stad (wereld_3d) is verborgen zolang je binnen bent. Binnen stuur je in 3D ook als een auto (`_kamer_tik`).
- `scripts/weer_2d.gd`: regenstrepen, spetters en mistwaas in 2D (CanvasLayer vóór de HUD); uit in 3D.
- `scripts/nacht_2d.gd`: nacht in 2D via een kleine lichtkaart (SubViewport) + shader op een ColorRect; uit in 3D.
- `scripts/wereld_3d.gd`: 3D-weergave (14 px = 1 meter). Gebouwen en auto's zijn samengevoegde meshes met vertex colors; munten en voetgangers zijn MultiMeshes. Losse dingen (treinen, vliegtuigen, boot, wrakken, racers...) via `_zet(sleutel, mesh, pos, hoek, hoogte)`: een pool die ongebruikte modellen verbergt. Dag/nacht via `_werk_dag_nacht_bij()`; zon/maan en luchtkleuren in `_werk_lucht_bij()` (eigen sky-shader `LUCHT_SHADER` met sterren en maan, alleen bijgewerkt als het uur verandert). Zee en vijvers gebruiken `WATER_SHADER` (golfjes alleen in de normaal, schuim langs de kust). Grond = `GROND_SHADER` (nat: donkerder, glimmend, plassen op de weg; leest de kaart als sRGB, want de Compatibility-renderer zet `source_color` hier niet om). Regen = `REGEN_SHADER` (streepjes rond de camera, alles in de vertex shader). Wolken zitten in `LUCHT_SHADER`. Alle bomen (park + straat) zijn één model met `BOOM_SHADER`: doorzichtig (dithering) als ze tussen camera en speler staan.
- `scripts/deeltjes_3d.gd`: deeltjes in 3D via twee MultiMeshes (rook/stof/water en optellend vuur/vonken, binnenklasse `Bak`) plus bandensporen (ring van 400, vervagen in de shader). Leest alleen uit `Spel` (drift, `_bots_pauze`, `boost_actief`, `auto_hp`, `wrakken`, `boot_rit`). Kost ~0,2 ms per beeldje.
- `scripts/paneel.gd`: alle vensters (kluis, kast, garage, gym, rc, station, missie, race, personages, kaart, telefoon), in code opgebouwd; main pauzeert de boom zolang er een open is.
- `scripts/muziek.gd`: muziek en radio worden in code gesynthetiseerd (AudioStreamWAV), plus toeters.
- `scripts/geluiden.gd`: geluidseffecten, ook gesynthetiseerd (in een WorkerThreadPool-taak). Doorlopend (motor met schakelen via `pitch_scale`, banden, sirene, rotor) en eenmalig (`speel(naam)`: bots, krak, boem, woesj, munt, pakket). Leest uit `Spel`; alleen munt/pakket komen via het signaal `geluid` (main stuurt `toeter_*` naar muziek, de rest naar geluiden).
- `scripts/hud.gd` + `hud_overlay.gd`: HUD; de overlay tekent de vermoeidheidsrand, knipperen en in 3D de pijl naar het doel.
- `scripts/minikaart.gd`, `sterren.gd`: Controls in de HUD die zelf tekenen. De minikaart staat linksonder (het gadgetvak erboven); klik erop of druk K voor de grote kaart. De 3D-doelpijl (`hud_overlay`): hoek = richting naar het doel − `cam_hoek` (pijl omhoog = vooruit).
- Geen toetsteksten in de HUD: de besturing staat in het menu achter de knop "Besturing bekijken".
- Pauzemenu: HUD-knop "Menu" en Esc openen paneel "pauze" (verder, besturing, opslaan, muziek, naar startmenu via signaal `paneel.actie`).
- Personage wisselen (`wissel_personage`): je gaat meteen naar je eigen huis (`HUIS_LAND`, `_zet_thuis`); woont het personage in een ander land, dan reis je erheen (`static var naar_huis`, daarna `_zet_thuis` bij het laden). Niet tijdens een team-missie.
- Missies: 20 verhaalmissies (`_maak_missies` + `_maak_meer_missies`). Klussen met `_punten_klus(..., voor, klus)`: `voor` = alleen voor dat personage (⭐ in paneel `landmissie`), `klus = false` = verhaalmissie.
- `scripts/menu.gd`: startmenu met 3 opslagvakken (wissen met "Zeker?").
- `scenes/main.tscn` (hoofdscène), `hud.tscn`, `menu.tscn`. Paneel, binnen_2d, nacht_2d en muziek maakt main.gd in code aan. Toetsen staan in de Input Map (project.godot).
- Te voet: in 2D loop je in 8 richtingen, in 3D stuur je als een auto (`Spel.besturing_3d`).
- Testen zonder venster: `godot --headless --path . --quit-after 300 -- --start3d` (of `--start2d`; gebruikt opslagvak 9).

## Stappenplan
1. ✅ Basis: stad, rijden, verkeer, muntjes, pakketjes bezorgen, HUD, menu, 2D en 3D.
2. ✅ Minikaart, uitstappen/lopen/instappen/auto stelen (E), voetgangers (omverrijden, zebrapaden, wegrennen).
3. ✅ Politie en sterren (AStarGrid2D-padvinding), gepakt worden (boete, naar bureau).
4. ✅ Huis (3 verdiepingen), winkel als binnenruimte, honger/slaap/leven, dag en nacht, ziekenhuis.
5. ✅ Garage (upgrades), eigen garages, circuitrace, 15 missies van Baas Bram, telefoon (chat, RC, missies, bestellen), personages.
6. ✅ Trein, vliegtuig/heli/parachute, RC-vliegtuig, gym, inbraken, bank, gevangenis/eiland, boot, taxi, beroven, muziek/radio, opslaan (3 vakken).
   → De conversie van het HTML-spel is hiermee klaar.
7. 3D mooier maken (Godot-kracht: belichting, ramen, nacht met koplampen, particles). Pas beginnen na overleg met de gebruiker.

## Volgende sessie
- We gaan verder met **stap 7: 3D mooier maken**. Bespreek eerst met de gebruiker wat er precies mooier moet, voordat je iets bouwt.
- Let op de zwakke GPU (Intel HD 510): meet de FPS na elke grote wijziging.
