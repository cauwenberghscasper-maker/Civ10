# Slagorde: game design document

> Werktitel. "Slagorde" betekent de opstelling van een leger voor een veldslag, en dat is precies wat dit spel anders maakt.
> Versie 0.2, december 2026. Bijgewerkt na de 20 vragen: veldslagen zijn nu **real-time**, er is **magie**, de wereldkaart is **recht van boven**, de veldslag **schuin van boven**, en het eerste doel is een **online 1v1 met een vriend** (iPhone tegen Android).

## 0. Wat er nu speelbaar is (versie 0.2)

- Wereldkaart van 22x14 hexen, recht van boven, met slepen en knijpen om te zoomen.
- Twee volkeren (Valdren, Sereth), steden met 6 gebouwen van 3 niveaus, stadsniveaus met muren.
- Mijnen, hoeves en houthakkerijen (3 niveaus), 4 zeldzame ertsen op vaste plekken.
- Goud, productie, wetenschap en cultuur. Cultuur geeft beleidskaarten en grotere grenzen.
- 5 tijdperken met elk 3 vondsten: Vuur, Brons, IJzer, Arcana (magie) en Stoom.
- Real-time veldslag in 3D: blinde opstelfase van 30 seconden, daarna tik je groepen aan en stuur je ze. Formaties (lijn, blok, wig), houd stand, strijdkreet, flank- en rugaanvallen, speermuur tegen ruiters, moreel en vluchten.
- Overwinning door verovering, cultuur (1500), het Monument der Eeuwen of de hoogste score na 120 beurten.
- Solo tegen de computer, of online met een kamercode van 4 letters.

## 1. Visie in één zin

Een turn-based strategiespel voor mobiel waarin je een rijk opbouwt over de eeuwen heen, en waarin elke oorlog beslist wordt door **hoe jij je leger opstelt**, niet door wie toevallig de meeste eenheden op een vakje heeft.

## 2. Wat het is, en wat het bewust niet is

| Is | Is niet |
|---|---|
| Een 4X-spel: verkennen, uitbreiden, uitbuiten, overwinnen | Een kopie van een bestaand spel. Geen bestaande namen, leiders, eenheden, wonderen of kunst |
| Een eigen verzonnen wereld met eigen volkeren | Een spel over echte landen of historische figuren |
| Een potje van 3 tot 5 uur, op de telefoon | Een spel van 20 uur per potje |
| Gevechten als klein tactisch bordspel met een opstelfase | Gevechten die je alleen ziet als twee getallen die tegen elkaar worden afgetrokken |

**Kwaliteitsregel (hard):** geen 3D-modellen die in code uit blokjes worden opgebouwd. Alles wat je ziet is een echt modelbestand uit Blender, een Hugging Face-generator, of een gratis CC0-pakket als placeholder. Zie [tech-stack.md](tech-stack.md#harde-regel-geen-code-modellen).

**Originaliteitsregel:** alles (namen, volkeren, eenheden, gebouwen, ertsen, iconen, muziek) bedenken of genereren we zelf, of halen we uit vrije CC0-bronnen. We noemen geen bestaand spel in de game zelf.

## 3. De wereld: Aerdhal (werknaam)

Een continent op een kaart van **zeshoeken (hexen)**. Elk potje wordt de kaart opnieuw gegenereerd: kust, vlaktes, bossen, heuvels, bergen, moeras.

Startvolkeren voor de MVP (twee), uit te breiden naar zes:

| Volk | Gevoel | Eigen eenheid | Eigen voordeel |
|---|---|---|---|
| **Valdren** | Bergvolk, mijnbouwers | *Schildmuur van Basalt*: zware infanterie die niet wijkt in de frontlinie | +1 opbrengst uit mijnen |
| **Sereth** | Rivierdelta, handelaars | *Rietlopers*: lichte boogschutters die na het schieten een vak terug mogen | Goedkopere marktgebouwen |
| Ostmar | Steppenruiters | *Windruiters*: cavalerie die de flank kan omtrekken | Later (6-spelersversie) |
| Kael-Ruun | Woudvolk | *Doornwachters*: verstoppen zich in bosvakken van het slagveld | Later |
| Imbrael | Eilandrijk | *Haakbootmannen*: landen vanuit zee in de achterhoede | Later |
| Thorvane | Vulkaanvolk | *Sintelwerpers*: vuur dat een vak een beurt blokkeert | Later |

## 4. De core loop

Eén beurt duurt in een 1v1 zo'n 30 tot 60 seconden. Een potje is ongeveer 150 tot 200 beurten.

```
Beurt start
  -> Steden leveren opbrengst (voedsel, productie, goud, kennis, ertsen)
  -> Jij kiest: bouwen / upgraden / onderzoek / eenheden verplaatsen
  -> Botst een leger op een vijand? -> Veldslag (opstelfase + gevecht)
Beurt eindigt -> volgende speler
```

De vier X'en:

1. **Verkennen**: verkenners onthullen de kaart en vinden zeldzame ertsvakken.
2. **Uitbreiden**: kolonisten stichten nieuwe steden; steden claimen hexen eromheen.
3. **Uitbuiten**: mijnen, boerderijen, zagerijen op hexen; gebouwen in steden upgraden.
4. **Overwinnen**: legers vormen en veldslagen winnen.

## 5. Economie

### Grondstoffen

| Soort | Waar | Waarvoor |
|---|---|---|
| Voedsel | Vlaktes, rivieren | Stadsgroei |
| Productie | Bossen, heuvels | Bouwen, eenheden |
| Goud | Handel, markten | Upkeep, snel kopen |
| Kennis | Bibliotheken, academies | Technologie |
| **Zeldzame ertsen** | Alleen op vaste, zeldzame hexen | Sterke eenheden en gebouwen |

### Zeldzame ertsen

Ertsen staan op **vaste plekken** die de kaartgenerator eerlijk verdeelt (elke speler heeft er minstens één binnen bereik, maar de beste liggen in het midden, zodat je erom moet vechten).

| Erts | Tijdperk nodig om te zien | Gebruik |
|---|---|---|
| Koperader | Steentijd van het rijk (tijdperk 1) | Bronzen wapens |
| IJzersteen | Tijdperk 2 | Zware infanterie, ridders |
| Zonnekwarts | Tijdperk 3 | Lenzen, kanonnen, verrekijkers (meer zicht in veldslag) |
| Sterrenstaal | Tijdperk 4 | Elite-eenheden van elk volk |

Een ertsvak geeft pas iets als je er een **mijn** op bouwt. Mijnen kun je upgraden (houten schacht, stenen schacht, diepe mijn).

### Gebouwen upgraden

Elk gebouw heeft 3 niveaus. Voorbeeld:

- Kazerne I: rekruten → Kazerne II: +1 ervaring voor nieuwe eenheden → Kazerne III: eenheden starten met 1 vaardigheid
- Werkplaats I → II → III: elke stap meer productie
- Wachttoren I → II → III: meer zicht, en in een veldslag bij je stad extra opstelrijen

## 6. Tijdperken en technologie

Vijf tijdperken. Je komt in een volgend tijdperk als je genoeg technologieën uit het huidige hebt.

| # | Tijdperk (eigen namen) | Typische ontgrendelingen |
|---|---|---|
| 1 | Tijd van Vuur | Speervechters, slingers, eerste mijnen |
| 2 | Tijd van Brons | Boogschutters, bronzen schilden, wegen |
| 3 | Tijd van IJzer | Zware infanterie, cavalerie, belegeringstorens |
| 4 | Tijd van Lenzen | Kruisbogen, kanonnen, verrekijkers |
| 5 | Tijd van Stoom | Stoomwagens, geweren, spoorwegen |

**Tech-voorsprong in de oorlog:** wie verder staat, brengt dingen mee naar de veldslag die de ander niet heeft, zoals een kanon dat drie rijen ver schiet, of een verrekijker die de vijandelijke opstelling eerder toont. Dit is bewust sterk, maar nooit onoverwinnelijk: een goede opstelling met oudere eenheden kan een slordige opstelling met nieuwere winnen (zie 7.5).

## 7. Het slagorde-systeem (de kern)

### 7.1 Wanneer

Een veldslag start wanneer een leger een hex met vijandelijke eenheden of een vijandelijke stad aanvalt. Op de wereldkaart is een leger één stapel (max. 8 eenheden in de MVP).

### 7.2 Het slagveld

Een klein rooster van **7 kolommen x 6 rijen** (3 rijen per kant). Het terrein komt van de hex waar gevochten wordt:

- Bos-hex → enkele bosvakken (dekking tegen pijlen)
- Heuvel-hex → een heuvelrij (boogschutters op een heuvel schieten verder)
- Rivier-hex → een rivier in het midden (oversteken kost een beurt)
- Stad → muren aan de kant van de verdediger

### 7.3 De opstelfase

Beide spelers stellen **tegelijk en blind** op (je ziet de opstelling van de ander pas als allebei op "Klaar" drukken). Tijdslimiet: 45 seconden.

- Sleep eenheden naar je drie rijen: voorhoede, midden, achterhoede.
- Links, midden, rechts maakt uit: cavalerie op de flank, boogschutters achter een schildmuur, enz.
- **Bevelen** per eenheid (één tik): *Houd stand*, *Val aan*, *Omtrek flank*, *Vuur op dichtstbijzijnde*.
- Snelknoppen: "Vorige opstelling" en drie zelf opgeslagen sjablonen, zodat het tempo hoog blijft.
- Verrekijker-tech: je ziet de vijandelijke opstelling 10 seconden voor de jouwe vastligt.

### 7.4 Het gevecht (gewijzigd: real-time)

Na de opstelling vecht je **real-time** (maximaal 3 minuten 20). Je ziet je soldaten van dichtbij vechten en stuurt ze zelf: tik een groep, tik dan een plek om te lopen of een vijand om aan te vallen. Knoppen: Alles, Lijn, Blok, Wig, Houd stand en Strijdkreet (+30% schade, om de 40 seconden).

Waarom je met zwakkere troepen kunt winnen: flank (+50%) en rug (+100%), een stilstaande speermuur breekt een ruiterlading, blok-formatie houdt flanken tegen, boogschutters op heuvels schieten verder, en een groep onder 20% slaat op de vlucht. In de automatische test wint een goed bestuurd leger 19 van de 20 keer van een even sterk leger dat de computer stuurt.

### 7.5 Steen-papier-schaar met diepte

| Soort | Sterk tegen | Zwak tegen | Opstelregel |
|---|---|---|---|
| Speer / piek | Cavalerie | Boogschutters | Voorhoede |
| Zware infanterie | Speer, lichte infanterie | Belegering, flankaanval | Voorhoede |
| Boogschutters | Infanterie op afstand | Cavalerie die ze bereikt | Achterhoede, schieten over eigen rijen |
| Cavalerie | Boogschutters, flanken | Speren van voren | Flanken |
| Belegering | Muren, zware infanterie | Alles van dichtbij | Achterste rij |

Plus bonussen: **flankaanval** (+50% schade van opzij), **hoogte** (+1 bereik op heuvel), **dekking** (-30% pijlschade in bos), **moreel** (een eenheid die naast twee gesneuvelde buren staat, kan vluchten).

### 7.6 Na de slag

Winnaar behoudt de hex; overlevende eenheden krijgen ervaring (max. 3 sterren, elke ster een kleine bonus). Verliezers trekken zich terug naar de dichtstbijzijnde eigen hex, als dat kan.

## 8. Overwinning

Eén van:

- **Verovering**: neem alle hoofdsteden in.
- **Erfenis**: bouw als eerste het Monument van Tijdperk 5 (vergt veel sterrenstaal, dus dwingt conflict).
- **Tijdslimiet** (beurt 200): hoogste score (land, tech, steden, gewonnen veldslagen).

## 9. Duur: hoe houden we het op 3 tot 5 uur

- Beurtlimiet per speler: 60 seconden in 1v1, 45 seconden in 6 spelers.
- **Gelijktijdige beurten** in de 6-spelersversie (iedereen plant tegelijk, het spel voert uit), zodat je niet 5 keer moet wachten.
- Kleinere kaarten dan je gewend bent: 1v1 ongeveer 30x20 hexen.
- Opslaan en later verder spelen (handig op mobiel).

## 10. MVP (1v1) tegenover einddoel (6 spelers)

| Onderdeel | MVP: 1v1 testversie | Einddoel |
|---|---|---|
| Spelers | 2 (of 1 tegen eenvoudige AI) | 6, iedereen tegen iedereen |
| Volkeren | 2 (Valdren, Sereth) | 6 |
| Kaart | 30x20 hexen, 1 kaarttype | Meerdere groottes en kaarttypes |
| Tijdperken | 3 | 5 |
| Ertsen | 2 (koper, ijzer) | 4 |
| Eenheden | 6 + 1 eigen per volk | ~20 + 1 tot 2 eigen per volk |
| Veldslag | Opstelfase, 4 bevelen, auto-gevecht | + tactisch moment, sjablonen, verrekijker, belegering |
| Multiplayer | 2 spelers in één online kamer, beurt om beurt | Lobby, matchmaking, gelijktijdige beurten, reconnect |
| Diplomatie | Geen | Vrede, bondgenootschap, handel |
| Platform | Speelbaar in de mobiele browser | App Store en Google Play |

### Klaar-criterium voor de MVP

Twee mensen kunnen op hun telefoon een volledig potje van begin tot eind spelen, inclusief minstens drie veldslagen waarin de opstelling het verschil maakte.

## 11. Open vragen voor de brainstorm

1. Moet het gevecht volledig automatisch zijn, of wil je per ronde zelf bevelen geven? (Langer, maar meer controle.)
2. Mag een leger meer dan 8 eenheden hebben in latere tijdperken?
3. Welke kunststijl precies binnen 3D: gestileerd (zoals KayKit) of realistischer?
4. Definitieve naam van het spel en de wereld.
