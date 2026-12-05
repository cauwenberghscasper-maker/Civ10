# Slagorde (werktitel)

Een origineel turn-based 4X-strategiespel voor mobiel. Je bouwt een rijk op over vijf tijdperken (mijnen, zeldzame ertsen, gebouwen upgraden, technologie) en elke oorlog draait om **hoe je je leger opstelt**: boogschutters achter de schildmuur, cavalerie op de flank, en technologie die je tegenstander misschien nog niet heeft.

- Potje van 3 tot 5 uur
- Eerst 1 tegen 1 (testversie), einddoel 6 spelers iedereen tegen iedereen
- Eigen wereld, eigen volkeren, eigen kunst

## Documenten

| Document | Inhoud |
|---|---|
| [docs/game-design.md](docs/game-design.md) | Visie, core loop, economie, tijdperken, het slagorde-systeem, MVP tegenover einddoel |
| [docs/tech-stack.md](docs/tech-stack.md) | Advies: Godot 4.6, Blender + Hugging Face + CC0-assets, Nakama, plan voor de eerste bouwdag |

## Harde regels

1. **Origineel.** Geen namen, eenheden, kunst of muziek uit bestaande spellen.
2. **Geen code-modellen.** Elk zichtbaar 3D-object is een echt modelbestand (Blender, Hugging Face of een gratis CC0-pakket), nooit opgebouwd uit blokjes in code of opgeslagen als JavaScript-object.
3. **Bronnen bijhouden.** Elk extern asset krijgt een regel in `assets/CREDITS.md`.

## Spelen

**Online:** https://cauwenberghscasper-maker.github.io/Civ10/ (op je telefoon liggend; "Zet op beginscherm" werkt ook).

Online met een vriend: de een kiest *Online: nieuwe kamer maken* en deelt de code van 4 letters, de ander vult die in bij *Meedoen met code*.

## Status

Versie 0.2: speelbaar, solo en online 1v1. Zie [docs/game-design.md](docs/game-design.md) voor wat erin zit.

## Ontwikkelen

```
cd game
godot --headless -s tests/sim_test.gd   # 3 volledige AI-potjes + veldslag-balans
godot --headless -s tests/net_test.gd   # host en gast via JSON, met een veldslag
python ../tools/blender/build_assets.py # eigen modellen opnieuw bouwen (pip install bpy)
```
