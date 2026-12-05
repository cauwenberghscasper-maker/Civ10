extends RefCounted
class_name Rules
## Alle spelregels als data. Geen beeld, geen netwerk: de host en de tests gebruiken dit.

const MAP_W := 22
const MAP_H := 14
const MAX_TURNS := 120
const ARMY_MAX := 8
const CITY_MIN_DIST := 3
const CULTURE_WIN := 1500
const START_GOLD := 60
const START_PROD := 30

const ERAS := [
	{"id": 1, "name": "Tijd van Vuur", "color": Color("e8833a")},
	{"id": 2, "name": "Tijd van Brons", "color": Color("c98f4a")},
	{"id": 3, "name": "Tijd van IJzer", "color": Color("9aa4b0")},
	{"id": 4, "name": "Tijd van Arcana", "color": Color("8f7bff")},
	{"id": 5, "name": "Tijd van Stoom", "color": Color("b07a3b")},
]

# terrein: opbrengst per beurt, bewegingskosten (0 = onbegaanbaar), slagveld
const TERRAIN := {
	"grass":    {"name": "Grasland", "gold": 1, "prod": 1, "sci": 0, "cult": 0, "move": 1, "field": "grass"},
	"plains":   {"name": "Vlakte", "gold": 1, "prod": 1, "sci": 0, "cult": 0, "move": 1, "field": "plains"},
	"forest":   {"name": "Woud", "gold": 0, "prod": 2, "sci": 0, "cult": 0, "move": 2, "field": "forest"},
	"hills":    {"name": "Heuvels", "gold": 0, "prod": 2, "sci": 0, "cult": 0, "move": 2, "field": "hills"},
	"mountain": {"name": "Gebergte", "gold": 0, "prod": 0, "sci": 1, "cult": 0, "move": 0, "field": "hills"},
	"desert":   {"name": "Woestijn", "gold": 1, "prod": 0, "sci": 0, "cult": 0, "move": 1, "field": "desert"},
	"water":    {"name": "Water", "gold": 2, "prod": 0, "sci": 0, "cult": 0, "move": 0, "field": "grass"},
	"snow":     {"name": "Toendra", "gold": 0, "prod": 1, "sci": 0, "cult": 0, "move": 1, "field": "snow"},
}

# zeldzame ertsen: pas zichtbaar vanaf een tijdperk, alleen bruikbaar met een mijn
const ORES := {
	"copper":    {"name": "Koperader", "era": 1, "gold": 2, "color": Color("d9773b")},
	"iron":      {"name": "IJzersteen", "era": 2, "gold": 2, "color": Color("9aa4b0")},
	"sunquartz": {"name": "Zonnekwarts", "era": 3, "gold": 3, "color": Color("ffd75a")},
	"starsteel": {"name": "Sterrenstaal", "era": 4, "gold": 4, "color": Color("8fd6ff")},
}

# verbeteringen op een vak (3 niveaus). kost: goud, productie
const IMPROVEMENTS := {
	"mine": {"name": "Mijn", "on": ["hills", "ore"], "levels": [
		{"gold": 2, "prod": 1, "cost_g": 30, "cost_p": 20, "era": 1},
		{"gold": 4, "prod": 2, "cost_g": 60, "cost_p": 40, "era": 2},
		{"gold": 7, "prod": 3, "cost_g": 110, "cost_p": 70, "era": 4}]},
	"farm": {"name": "Hoeve", "on": ["grass", "plains"], "levels": [
		{"gold": 1, "prod": 1, "cost_g": 20, "cost_p": 10, "era": 1},
		{"gold": 2, "prod": 2, "cost_g": 45, "cost_p": 25, "era": 2},
		{"gold": 3, "prod": 3, "cost_g": 80, "cost_p": 50, "era": 3}]},
	"lumber": {"name": "Houthakkerij", "on": ["forest"], "levels": [
		{"gold": 0, "prod": 2, "cost_g": 25, "cost_p": 10, "era": 1},
		{"gold": 1, "prod": 3, "cost_g": 50, "cost_p": 25, "era": 2},
		{"gold": 2, "prod": 5, "cost_g": 90, "cost_p": 50, "era": 3}]},
}

# stadsgebouwen (3 niveaus): per niveau opbrengst
const BUILDINGS := {
	"workshop": {"name": "Werkplaats", "icon": "⚒", "yield": "prod", "per": [3, 6, 10], "cost_g": [40, 90, 160], "cost_p": [30, 60, 110], "era": [1, 2, 4]},
	"library":  {"name": "Bibliotheek", "icon": "✎", "yield": "sci", "per": [3, 6, 10], "cost_g": [50, 100, 170], "cost_p": [25, 55, 100], "era": [1, 2, 4]},
	"temple":   {"name": "Tempel", "icon": "✦", "yield": "cult", "per": [3, 6, 10], "cost_g": [45, 95, 165], "cost_p": [25, 55, 100], "era": [1, 3, 4]},
	"market":   {"name": "Markt", "icon": "◎", "yield": "gold", "per": [4, 8, 13], "cost_g": [40, 85, 150], "cost_p": [30, 60, 100], "era": [1, 2, 3]},
	"barracks": {"name": "Kazerne", "icon": "⚔", "yield": "", "per": [0, 0, 0], "cost_g": [35, 80, 140], "cost_p": [35, 70, 120], "era": [1, 2, 3]},
	"arcanum":  {"name": "Arcanum", "icon": "✺", "yield": "sci", "per": [2, 4, 7], "cost_g": [90, 150, 220], "cost_p": [60, 100, 150], "era": [4, 4, 5]},
}

const CITY_LEVELS := [
	{"radius": 1, "cost_g": 0, "cost_p": 0, "era": 1, "walls": 0},
	{"radius": 2, "cost_g": 90, "cost_p": 70, "era": 2, "walls": 1},
	{"radius": 2, "cost_g": 200, "cost_p": 150, "era": 4, "walls": 2},
]

# technologie: 3 per tijdperk. tijdperk n+1 opent als alle 3 van tijdperk n klaar zijn
const TECHS := [
	{"id": "fire_craft", "era": 1, "name": "Vuursmeden", "cost": 20, "desc": "Speerdragers sterker (+10% schade)"},
	{"id": "slings", "era": 1, "name": "Werptuigen", "cost": 25, "desc": "Ontgrendelt Boogschutters"},
	{"id": "masonry", "era": 1, "name": "Metselwerk", "cost": 30, "desc": "Stad niveau 2 mogelijk (in Brons)"},
	{"id": "bronze", "era": 2, "name": "Bronsgieten", "cost": 55, "desc": "Ontgrendelt Zwaardvechters, koper telt dubbel"},
	{"id": "bows", "era": 2, "name": "Composietboog", "cost": 60, "desc": "Boogschutters +2 bereik"},
	{"id": "roads", "era": 2, "name": "Wegenbouw", "cost": 65, "desc": "Legers +1 beweging"},
	{"id": "iron_work", "era": 3, "name": "IJzerwerk", "cost": 100, "desc": "Ontgrendelt Wolfruiters en het eigen volk-elite"},
	{"id": "tactics", "era": 3, "name": "Slagordeleer", "cost": 110, "desc": "Flankaanvallen +25% extra"},
	{"id": "banners", "era": 3, "name": "Krijgsbanieren", "cost": 115, "desc": "Leger max 10 groepen"},
	{"id": "arcana", "era": 4, "name": "Arcane Lenzen", "cost": 170, "desc": "Ontgrendelt Magiërs en het Arcanum"},
	{"id": "spyglass", "era": 4, "name": "Verrekijker", "cost": 180, "desc": "Zie de vijandelijke opstelling vooraf"},
	{"id": "runes", "era": 4, "name": "Runenstaal", "cost": 190, "desc": "Alle eenheden +15% pantser"},
	{"id": "steam", "era": 5, "name": "Stoomkracht", "cost": 260, "desc": "Ontgrendelt de Stoomkolos"},
	{"id": "rails", "era": 5, "name": "Spoorwegen", "cost": 280, "desc": "Legers +1 beweging, mijnen +2 goud"},
	{"id": "legacy", "era": 5, "name": "Erfgoed der Eeuwen", "cost": 320, "desc": "Bouw het Monument: overwinning"},
]

const MONUMENT_COST := {"gold": 600, "prod": 400, "starsteel": 3}

# eenheden. hp = per groep. soldiers = aantal figuren
# class: inf, spear, ranged, cav, mage, siege
const UNITS := {
	"spear":   {"name": "Speerdragers", "model": "hooded_adventurer", "class": "spear", "era": 1, "tech": "", "hp": 120, "soldiers": 8, "dmg": 10.0, "range": 1.4, "speed": 3.2, "armor": 0.15, "cost_g": 20, "cost_p": 20, "ore": "", "scale": 0.55, "tint": Color(0.95, 0.9, 0.8)},
	"archer":  {"name": "Boogschutters", "model": "rogue", "class": "ranged", "era": 1, "tech": "slings", "hp": 80, "soldiers": 8, "dmg": 8.0, "range": 9.0, "speed": 3.4, "armor": 0.0, "cost_g": 25, "cost_p": 20, "ore": "", "scale": 0.55, "tint": Color(1, 1, 1)},
	"sword":   {"name": "Zwaardvechters", "model": "hooded_adventurer", "class": "inf", "era": 2, "tech": "bronze", "hp": 155, "soldiers": 8, "dmg": 14.0, "range": 1.4, "speed": 2.8, "armor": 0.3, "cost_g": 40, "cost_p": 35, "ore": "copper", "scale": 0.62, "tint": Color(0.85, 0.85, 1.0)},
	"wolf":    {"name": "Wolfruiters", "model": "wolf", "class": "cav", "era": 3, "tech": "iron_work", "hp": 150, "soldiers": 6, "dmg": 15.0, "range": 1.6, "speed": 6.5, "armor": 0.15, "cost_g": 55, "cost_p": 40, "ore": "iron", "scale": 0.5, "tint": Color(1, 1, 1)},
	"mage":    {"name": "Magiërs", "model": "adventurer", "class": "mage", "era": 4, "tech": "arcana", "hp": 90, "soldiers": 6, "dmg": 13.0, "range": 8.0, "speed": 3.0, "armor": 0.05, "cost_g": 70, "cost_p": 45, "ore": "sunquartz", "scale": 0.55, "tint": Color(0.75, 0.65, 1.0)},
	"golem":   {"name": "Stoomkolos", "model": "tank", "class": "siege", "era": 5, "tech": "steam", "hp": 260, "soldiers": 2, "dmg": 30.0, "range": 12.0, "speed": 2.2, "armor": 0.45, "cost_g": 110, "cost_p": 90, "ore": "starsteel", "scale": 0.32, "tint": Color(1, 0.9, 0.75)},
	# eigen eenheden per volk
	"brute":   {"name": "Basaltreuzen", "model": "orc_brute", "class": "inf", "era": 2, "tech": "iron_work", "hp": 240, "soldiers": 5, "dmg": 18.0, "range": 1.6, "speed": 2.6, "armor": 0.4, "cost_g": 60, "cost_p": 50, "ore": "iron", "scale": 0.6, "tint": Color(0.8, 0.8, 0.85), "folk": "valdren"},
	"drake":   {"name": "Deltadraakjes", "model": "dragon_whelp", "class": "ranged", "era": 3, "tech": "iron_work", "hp": 110, "soldiers": 4, "dmg": 12.0, "range": 7.0, "speed": 5.0, "armor": 0.1, "cost_g": 60, "cost_p": 45, "ore": "copper", "scale": 0.55, "tint": Color(1, 1, 1), "folk": "sereth"},
	# stadsmilitie, niet te koop
	"militia": {"name": "Militie", "model": "worker", "class": "spear", "era": 1, "tech": "-", "hp": 90, "soldiers": 6, "dmg": 7.0, "range": 1.4, "speed": 3.0, "armor": 0.1, "cost_g": 0, "cost_p": 0, "ore": "", "scale": 0.55, "tint": Color(1, 1, 1)},
}

const SETTLER := {"name": "Kolonist", "cost_g": 60, "cost_p": 40}

# schade-vermenigvuldiger: aanvaller-klasse -> doel-klasse
const COUNTER := {
	"spear":  {"cav": 2.0, "inf": 0.8},
	"inf":    {"spear": 1.15, "ranged": 1.3, "mage": 1.3},
	"ranged": {"inf": 1.1, "spear": 1.2, "cav": 0.6, "siege": 0.5},
	"cav":    {"ranged": 2.0, "mage": 2.0, "siege": 1.6, "spear": 0.5},
	"mage":   {"inf": 1.4, "spear": 1.4, "cav": 1.0, "siege": 0.8},
	"siege":  {"inf": 1.5, "spear": 1.5, "cav": 0.6},
}

const FOLKS := {
	"valdren": {"name": "Valdren", "desc": "Bergvolk. Mijnen +1 goud.", "color": Color("d24b3c"), "unique": "brute"},
	"sereth":  {"name": "Sereth", "desc": "Delta-handelaars. Markten 25% goedkoper.", "color": Color("2f8fd8"), "unique": "drake"},
}

# cultuur: drempels geven een beleidskaart en grotere grenzen
const CULTURE_STEPS := [40, 100, 190, 320, 500, 750, 1050]
const POLICIES := [
	{"id": "tithe", "name": "Tiende", "desc": "+15% goud"},
	{"id": "drill", "name": "Drilmeesters", "desc": "Eenheden 15% goedkoper"},
	{"id": "scholars", "name": "Geleerdengilde", "desc": "+20% wetenschap"},
	{"id": "festivals", "name": "Feesten", "desc": "+25% cultuur"},
	{"id": "forges", "name": "Diepe smidsen", "desc": "+20% productie"},
	{"id": "march", "name": "Snelmars", "desc": "Legers +1 beweging"},
	{"id": "shieldwall", "name": "Schildmuur", "desc": "Speerdragers en Zwaardvechters +20% pantser"},
	{"id": "patrons", "name": "Beschermheren", "desc": "Gebouwen 20% goedkoper"},
]


static func tech(id: String) -> Dictionary:
	for t in TECHS:
		if t.id == id:
			return t
	return {}


static func techs_of_era(era: int) -> Array:
	return TECHS.filter(func(t): return t.era == era)


static func policy(id: String) -> Dictionary:
	for p in POLICIES:
		if p.id == id:
			return p
	return {}
