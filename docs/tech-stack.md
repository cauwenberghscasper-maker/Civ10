# Tech stack-advies: zo mooi mogelijk, op één dag

> Geschreven in december 2026 voor een junior ontwikkelaar die veel met Claude Code bouwt. Bronnen onderaan.

## De aanbeveling in het kort

| Onderdeel | Keuze | Waarom, in één zin |
|---|---|---|
| **Game-engine** | **Godot 4.6** (GDScript) | Gratis, licht, exporteert naar Android en iOS, en alles is tekstbestanden die Claude goed kan lezen en schrijven |
| **3D-modellen** | **Blender** + gratis CC0-pakketten + **Hugging Face**-generatoren | Echte modellen met echte materialen in plaats van blokjes die in code worden opgebouwd |
| **Placeholder-kunst** | **KayKit Medieval Hexagon Pack** (CC0) | Kant-en-klare hex-tegels, gebouwen en eenheden in één stijl, zodat het vanaf dag 1 mooi oogt |
| **Multiplayer (nu)** | **Supabase Realtime**: een kamer per code van 4 letters | Gratis, geen eigen server nodig, werkt in de browser op iPhone en Android. De host-telefoon rekent alles uit |
| **Multiplayer (later, 6 spelers)** | **Nakama** (open source, Heroic Labs) | Officiële Godot 4-client, server-autoritatieve matches, lobby en matchmaking ingebouwd |
| **AI-hulp** | Claude Code + een **Godot MCP-server** + **Blender MCP** | Claude kan dan scènes openen, het spel draaien, fouten lezen en Blender aansturen |
| **Versiebeheer** | GitHub. Modellen staan gewoon in git (samen ~10 MB) | Git LFS is uitgezet: zo kan GitHub Pages ze zonder extra stap bouwen |
| **Online zetten** | **GitHub Actions + Pages** | Elke push test de regels (AI tegen AI, host tegen gast) en zet de webversie online |

## Harde regel: geen "code-modellen"

Uit eerdere projecten weten we dat modellen die in JavaScript of code uit kubussen en cilinders worden opgebouwd er goedkoop uitzien, en het hele spel daardoor ook. Daarom:

1. **Elk zichtbaar 3D-object is een echt modelbestand** (`.glb` of `.blend`), gemaakt in Blender, gegenereerd met een Hugging Face-model, of uit een gratis (CC0) asset pack.
2. **Nooit modellen als JavaScript-objecten of base64-tekst** in de code. Modellen staan als bestanden in `assets/models/` en de engine importeert ze.
3. **Geen geometrie bouwen in scripts**, behalve onzichtbare hulpvormen (klikzones, botsingsvormen) en de hex-rasterlijnen.
4. Een placeholder is altijd een **echt model uit een pakket**, nooit een grijs blokje.
5. Elk model gaat door Blender voor een controle: schaal (1 eenheid = 1 meter), oorsprong onderaan, maximaal ~5.000 driehoeken per eenheid op mobiel, materialen als PBR, export als `.glb`.
6. Bij elk extern model noteren we de bron en licentie in `assets/CREDITS.md`.

## Waarom Godot en niet iets anders

Simpel uitgelegd:

- **Unity** kan alles en is de grote standaard voor mobiel, maar het is zwaar, je moet een account en licentievoorwaarden regelen, en veel staat in de editor in plaats van in tekstbestanden. Op één dag met een AI-assistent verlies je daar tijd.
- **Unreal** geeft de mooiste graphics, maar is te zwaar voor telefoons in een strategiespel en te moeilijk om in één dag op te zetten.
- **Een webstack (three.js)** ken je al van je brawler. Het werkt, maar je moet licht, schaduwen, post-processing, import en mobiele prestaties allemaal zelf regelen. Dat is precies waar het eerder "cheap" uitzag.
- **Godot 4.6** zit ertussenin: een echte engine met een editor, goede belichting en schaduwen, direct importeren van Blender-bestanden, en export naar Android en iOS. De scènes (`.tscn`) en scripts (`.gd`) zijn gewone tekst, dus Claude kan ze lezen, aanpassen en via een MCP-server ook draaien en testen.

Wat je moet weten: GDScript lijkt op Python. Dat leer je snel.

## Waarom Nakama voor multiplayer

Een turn-based spel heeft geen supersnelle netwerkcode nodig, maar wel **eerlijkheid**: de server moet de regels controleren, zodat niemand vals speelt (bijvoorbeeld de opstelling van de ander bekijken voor de blinde opstelfase). Nakama:

- draait de spellogica op de server ("server-autoritatief"), in TypeScript of Lua;
- heeft lobby, matchmaking, accounts, opslag en reconnect al ingebouwd;
- heeft een officiële Godot 4-client;
- is open source: je kunt het gratis zelf hosten (Docker), of later betalen voor hun cloud.

**Voor de eerste dag** heb je nog geen server nodig: 1v1 kan eerst als "hot seat" (beurt om beurt op één telefoon) of tegen een simpele AI. De spelregels schrijven we zo dat ze later één-op-één naar de server kunnen.

Alternatief als je liever alles in TypeScript doet: **Colyseus** (versie 0.18). Ook prima, maar de Godot-ondersteuning is minder officieel.

## Wat er nu echt gebruikt wordt

- `tools/blender/build_assets.py` bouwt in Blender (via `pip install bpy`) alle hex-tegels, bergen, ertsen, steden (3 tijdperken), mijnen (3 niveaus), ruïnes, hoeves, het legervaandel, pijlen en de slagvelden.
- `tools/blender/restyle_cc0.py` haalt de CC0-props van Kenney door Blender en geeft ze onze warme kleuren.
- Personages en dieren: Quaternius (CC0), met hun eigen animaties (lopen, aanvallen, sterven).
- Hugging Face (TRELLIS) werkt om 3D te genereren, maar mijn werkomgeving mag de bestanden van hf.space niet downloaden. Zodra je computer gekoppeld is, kan dat wel: dan vervangen we de eenheden een voor een door gegenereerde modellen.

## De asset-pipeline

```
Idee / schets
   |
   v
Concept-afbeelding  -> Hugging Face (bv. FLUX of Z-Image) voor concept art en iconen
   |
   v
3D-model            -> Hugging Face TRELLIS (tekst/beeld naar 3D) of zelf in Blender
   |                   of een CC0-pakket (KayKit, Quaternius) als placeholder
   v
Blender             -> opschonen, schaal, oorsprong, minder driehoeken, materialen,
   |                   animaties (rig met Mixamo of Blender's Rigify)
   v
Export .glb         -> assets/models/<soort>/<naam>.glb
   |
   v
Godot importeert    -> stijl gelijk trekken met één gedeelde belichting en kleurgradatie
```

Gratis bronnen voor placeholders:

- KayKit Medieval Hexagon Pack (hex-terrein, gebouwen) — CC0
- KayKit Adventurers / Skeletons (personages met animaties) — CC0
- Quaternius (eenheden, dieren, natuur) — CC0
- Kenney (UI, iconen, geluid) — CC0

## Plan voor de eerste bouwdag (doel: speelbare 1v1-schets)

| Uur | Wat | Klaar als |
|---|---|---|
| 0-1 | Godot 4.6 installeren, Android-export instellen, Godot MCP koppelen, project openen | Lege scène draait op je telefoon |
| 1-3 | Hex-kaart met KayKit-tegels, camera (slepen, knijpen om te zoomen) | Je kunt over een mooie kaart scrollen |
| 3-5 | Steden, één mijn op een ertsvak, beurt-knop, opbrengst | Twee spelers kunnen om beurt bouwen |
| 5-8 | **Slagorde-scherm**: 7x6 rooster, eenheden slepen, 4 bevelen, auto-gevecht | Eerste veldslag waarin opstelling uitmaakt |
| 8-10 | Twee volkeren, eigen eenheid, tech-boom met 3 tijdperken | Tech-voorsprong merk je in de slag |
| 10-12 | UI oppoetsen, geluid, belichting, build naar telefoon | Je kunt het iemand laten spelen |

Nakama en 6 spelers komen in een volgende stap.

## Projectstructuur (voorstel)

```
slagorde/
  README.md
  docs/              ontwerp en advies
  game/              het Godot-project (project.godot komt hier)
    scenes/          .tscn-scènes (kaart, slagveld, menu)
    scripts/         .gd-scripts
    rules/           spelregels, los van beeld (zodat de server ze later kan gebruiken)
  assets/
    models/          .glb-bestanden (via Git LFS)
    blender/         .blend-bronbestanden (via Git LFS)
    textures/
    CREDITS.md       bron en licentie van elk extern bestand
  server/            Nakama-module (later)
```

## Bronnen

- [Godot 4.6 release](https://godotengine.org/releases/4.6/) en [Godot mobile update april 2026](https://godotengine.org/article/godot-mobile-update-apr-2026/)
- [Unity vs Godot vs Unreal voor mobiel (Ocean View Games)](https://oceanviewgames.co.uk/blog/posts/unity-vs-godot-vs-unreal-mobile-games)
- [Turn-based game server options in 2026](https://dev.to/turnkit-dev/turn-based-game-server-options-in-2026-an-honest-comparison-for-indie-developers-4ona)
- [Nakama Godot-client](https://github.com/heroiclabs/nakama-godot) en [docs](https://heroiclabs.com/docs/nakama/client-libraries/godot/)
- [Colyseus 0.18](https://colyseus.io/blog/colyseus-018-is-here/)
- [KayKit Medieval Hexagon Pack](https://kaylousberg.itch.io/kaykit-medieval-hexagon)
- [Godot MCP-server (Coding-Solo)](https://mcpservers.org/servers/Coding-Solo/godot-mcp)
- [Capacitor games guide](https://capacitorjs.com/docs/v8/guides/games) (alleen relevant als je toch voor web kiest)
