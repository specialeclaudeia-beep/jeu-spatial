extends RefCounted
## Atelier, étape 9 : L'ÉLECTRONIQUE du vaisseau. Des BOUTONS, des LEVIERS et des VOYANTS (pièces toutes
## faites : scripts/atelier/pieces_toutes_faites.gd), et des FILS qui les relient à ce qu'ils commandent
## (section « circuits » du plan : scripts/atelier/plan.gd). Vision Notion §2 : la liaison logique (ce fil
## va de ce bouton à ce propulseur) est à part du trajet du câble ; un bouton peut commander plusieurs
## appareils ; les commandes vont dans le cockpit.
##
## Ce que fait chaque pièce (un signal va de 0 à 1 : ce ne sont pas encore des volts, l'alimentation
## électrique viendra plus tard) :
##   - BOUTON POUSSOIR : 1 tant qu'on appuie, 0 sinon ;
##   - INTERRUPTEUR (bouton à bascule) : chaque appui fait passer de 0 à 1, ou de 1 à 0 ;
##   - LEVIER : une valeur de 0 à 1 qui reste où on la met ; deux touches le poussent ou le tirent, à
##     vitesse constante (« course_s » : le temps pour aller de 0 à 1) ;
##   - FIL : porte le signal de son bouton (ou levier) à un moteur, un propulseur ou un voyant, avec deux
##     réglages : « gain » (la part de la poussée maximale quand le signal vaut 1 : un fil à 0,5 ne fait
##     pousser qu'à moitié) et « inverse » (le signal est retourné : 1 − signal, le propulseur pousse quand on
##     n'appuie PAS) ;
##   - quand plusieurs fils arrivent au même appareil, c'est le plus fort qui compte (comme deux interrupteurs
##     en parallèle sur une même lampe) ;
##   - VOYANT : sa lampe s'allume avec le signal qui y arrive. La lampe d'un bouton montre s'il est
##     enclenché, celle d'un levier où il en est.
##   - CAPTEUR (09/12/2026 : les capteurs de l'étape 10, scripts/physique/capteurs.gd) : un fil peut aussi partir
##     d'un capteur. Il porte 1 quand la mesure choisie (« mesure » : son nom HEL, radar1, accel1_y…) passe
##     au-dessus (« au_dessus » vrai) ou en dessous d'un « seuil », sinon 0. Exemple : altimètre radar sous
##     50 m → voyant rouge. Une mesure absente (radar qui ne voit pas le sol : −1) ne déclenche rien. Les
##     capteurs sont lus 20 fois par seconde (comme les vrais boîtiers d'alarme), avec leur bruit.
##
## Un moteur ou un propulseur relié par un fil n'obéit plus qu'à ses fils : le calcul des poussées du pilote
## (gaz, stabilisateur, pilote automatique : scripts/physique/vaisseau_physique.gd) ne s'en sert plus. Il
## pousse vraiment, à sa vraie place : la force et le couple viennent de là, comme pour tous les autres. Un
## moteur suit son niveau en un petit temps de réponse (comme avec les gaz), un petit propulseur tout de suite.

const Plan = preload("res://scripts/atelier/plan.gd")
const Capteurs = preload("res://scripts/physique/capteurs.gd")
## Les capteurs reliés par un fil sont lus tous les 1/20 s.
const PERIODE_CAPTEURS := 0.05

const POUSSOIR := "poussoir"
const INTERRUPTEUR := "interrupteur"

var composants := {}       # id de l'élément (« bouton_1 ») → état : voir _composant()
var ordre: Array = []      # les ids des composants, dans l'ordre du plan
var fils: Array = []       # fils dont les deux bouts existent : {id, de, vers, gain, inverse, cibles, longueur}
var fils_ignores: Array = []   # fils dont un bout n'existe pas : {id, de, vers, raison}
var commandes := {}        # id d'un moteur ou d'un propulseur relié par un fil → true
var niveaux := {}          # id d'un moteur ou d'un propulseur relié → niveau demandé par ses fils (0..1)
var etats := {}            # id du contact d'une pièce à lampe → {"actuel": 0..1, "poussee_max": 1.0} (lueurs du jeu)
var _types_cibles := {}    # id d'une cible → son type (moteur, propulseur, voyant)
var capteurs = null        # les capteurs du plan (scripts/physique/capteurs.gd), si un fil part d'un capteur
var valeurs_capteurs := {} # nom HEL → dernière mesure lue (pour les fils qui partent d'un capteur)
var _t_capteurs := 0.0     # temps depuis la dernière lecture
var _canaux_capteur := {}  # id d'un capteur posé → [noms HEL de ses mesures]
var _absent_possible := {} # nom HEL → vrai si −1 veut dire « pas de mesure » (radar)


## L'électronique d'un plan, ou null s'il n'en a pas (ni bouton, ni levier, ni voyant, ni fil).
static func pour(plan):
	var c = load("res://scripts/physique/circuits.gd").new()
	c._lire(plan)
	if c.composants.is_empty() and c.fils.is_empty() and c.fils_ignores.is_empty():
		return null
	return c


func _lire(plan) -> void:
	for c in Capteurs.du_plan(plan.pieces):
		var noms := []
		for k in c["canaux"]:
			noms.append(String(k["hel"]))
			if float(k["min"]) == -1.0:
				_absent_possible[String(k["hel"])] = true
		_canaux_capteur[String(c["id"])] = noms
	for p in plan.pieces:
		var t := String(p.get("type", ""))
		if not (t in ["bouton", "levier", "voyant", "capteur"]):
			continue
		var id := String(p.get("ajout", p["id"]))
		if composants.has(id):
			continue
		if t == "capteur":
			continue   # (un capteur devient un composant seulement si un fil en part : plus bas)
		composants[id] = _composant(p, id, t)
		ordre.append(id)
		etats[String(p["id"])] = {"actuel": 0.0, "poussee_max": 1.0}
	for f in plan.fils():
		if not f is Dictionary or not f.has("id") or not f.has("de") or not f.has("vers"):
			continue
		var de := String(f["de"])
		var vers := String(f["vers"])
		var a: Array = plan.pieces_de_l_element(de, Plan.TYPES_SOURCES)
		var b: Array = plan.pieces_de_l_element(vers, Plan.TYPES_CIBLES)
		if a.is_empty() or b.is_empty():
			fils_ignores.append({"id": String(f["id"]), "de": de, "vers": vers,
				"raison": ("il part de « %s », qui n'est ni un bouton ni un levier du vaisseau" % de) if a.is_empty() \
					else ("il va vers « %s », qui n'est ni un moteur, ni un propulseur, ni un voyant du vaisseau" % vers)})
			continue
		var source := String(a[0].get("ajout", a[0]["id"]))
		var mesure := ""
		if String(a[0]["type"]) == "capteur":
			var noms: Array = _canaux_capteur.get(source, [])
			if noms.is_empty():
				fils_ignores.append({"id": String(f["id"]), "de": de, "vers": vers, "raison": "le capteur « %s » ne mesure rien" % de})
				continue
			mesure = String(f.get("mesure", ""))
			if not noms.has(mesure):
				mesure = String(noms[0])   # (mesure absente ou d'un autre capteur : la première du capteur)
			if not composants.has(source):
				composants[source] = _composant(a[0], source, "capteur")
				ordre.append(source)
			if capteurs == null:
				capteurs = Capteurs.new(plan.pieces)
		var cibles := []
		for q in b:
			var qid := String(q["id"])
			cibles.append(qid)
			_types_cibles[qid] = String(q["type"])
			if String(q["type"]) != "voyant":
				commandes[qid] = true
				niveaux[qid] = 0.0
		var fi := {"id": String(f["id"]), "de": source, "vers": vers,
			"gain": clampf(float(f.get("gain", 1.0)), 0.0, 1.0), "inverse": bool(f.get("inverse", false)), "cibles": cibles,
			"longueur": (a[0]["point"] as Vector3).distance_to(b[0]["point"])}
		if mesure != "":
			fi["mesure"] = mesure
			fi["seuil"] = float(f.get("seuil", 0.0))
			fi["au_dessus"] = bool(f.get("au_dessus", true))
		fils.append(fi)
	pas(0.0)   # les fils inversés poussent dès le départ


static func _composant(p: Dictionary, id: String, t: String) -> Dictionary:
	return {"id": id, "type": t, "nom": String(p.get("nom_ajout", p.get("nom", id))), "contact": String(p["id"]),
		"point": p["point"], "mode": String(p.get("mode", POUSSOIR)), "touche": String(p.get("touche", "")),
		"touche_plus": String(p.get("touche_plus", "")), "touche_moins": String(p.get("touche_moins", "")),
		"course_s": maxf(float(p.get("course_s", 2.0)), 0.05), "couleur": String(p.get("couleur", "vert")),
		"appuye": false, "enclenche": false, "valeur": 0.0, "sens": 0, "entree": 0.0}


# =====================================================================
# CE QUE FAIT LE PILOTE
# =====================================================================
## Un bouton est appuyé (oui) ou relâché. À appeler à chaque image avec l'état de sa touche (ou de la
## souris) : un interrupteur bascule seulement au moment où on appuie.
func appuyer(id: String, oui: bool) -> void:
	var c: Dictionary = composants.get(id, {})
	if c.is_empty() or c["type"] != "bouton":
		return
	if oui and not bool(c["appuye"]) and String(c["mode"]) == INTERRUPTEUR:
		c["enclenche"] = not bool(c["enclenche"])
	c["appuye"] = oui


## Un levier est poussé (+1), tiré (−1) ou laissé (0) : il avance à vitesse constante pendant le pas.
func pousser(id: String, sens: int) -> void:
	var c: Dictionary = composants.get(id, {})
	if not c.is_empty() and c["type"] == "levier":
		c["sens"] = clampi(sens, -1, 1)


## Met un levier à une valeur (0..1) d'un coup (essais, souris).
func regler_levier(id: String, valeur: float) -> void:
	var c: Dictionary = composants.get(id, {})
	if not c.is_empty() and c["type"] == "levier":
		c["valeur"] = clampf(valeur, 0.0, 1.0)


## Tout éteint (recommencer) : boutons relâchés, interrupteurs à 0, leviers tirés à fond.
func remettre() -> void:
	for id in composants:
		var c: Dictionary = composants[id]
		c["appuye"] = false
		c["enclenche"] = false
		c["valeur"] = 0.0
		c["sens"] = 0
	valeurs_capteurs = {}   # (relus au prochain pas)
	_t_capteurs = 0.0
	pas(0.0)


# =====================================================================
# LE SIGNAL
# =====================================================================
## Signal de sortie d'un bouton ou d'un levier (0..1).
func sortie(id: String) -> float:
	var c: Dictionary = composants.get(id, {})
	if c.is_empty():
		return 0.0
	match String(c["type"]):
		"bouton":
			if String(c["mode"]) == INTERRUPTEUR:
				return 1.0 if bool(c["enclenche"]) else 0.0
			return 1.0 if bool(c["appuye"]) else 0.0
		"levier":
			return float(c["valeur"])
	return 0.0


## Ce que porte un fil (0..1) : le signal de son bouton, retourné s'il est inversé, fois son gain.
func signal_fil(f: Dictionary) -> float:
	var s := condition(f) if f.has("mesure") else sortie(String(f["de"]))
	if bool(f["inverse"]):
		s = 1.0 - s
	return float(f["gain"]) * s


## Un fil qui part d'un capteur : 1 si sa mesure a passé le seuil (au-dessus ou en dessous), 0 sinon (et 0 si
## la mesure n'est pas encore lue, ou absente : −1 d'un radar qui ne voit pas le sol).
func condition(f: Dictionary) -> float:
	var nom := String(f["mesure"])
	if not valeurs_capteurs.has(nom):
		return 0.0
	var x := float(valeurs_capteurs[nom])
	if x == -1.0 and _absent_possible.has(nom):
		return 0.0
	var oui: bool = x > float(f["seuil"]) if bool(f["au_dessus"]) else x < float(f["seuil"])
	return 1.0 if oui else 0.0


## Les noms HEL des mesures d'un capteur posé (vide : ce n'est pas un capteur).
func mesures_de(id_capteur: String) -> Array:
	return _canaux_capteur.get(id_capteur, [])


## Avance de dt secondes : les capteurs reliés sont lus (tous les 1/20 s, sur le vaisseau v), les leviers
## bougent, puis chaque appareil relié reçoit le plus fort de ses fils.
func pas(dt: float, v = null) -> void:
	if capteurs != null and v != null:
		_t_capteurs += dt
		if _t_capteurs >= PERIODE_CAPTEURS or valeurs_capteurs.is_empty():
			valeurs_capteurs = capteurs.lire(v, _t_capteurs)
			_t_capteurs = 0.0
	for id in composants:
		var c: Dictionary = composants[id]
		if c["type"] == "levier" and int(c["sens"]) != 0:
			c["valeur"] = clampf(float(c["valeur"]) + float(c["sens"]) * dt / float(c["course_s"]), 0.0, 1.0)
	for k in niveaux:
		niveaux[k] = 0.0
	var voyants := {}
	for f in fils:
		var s := signal_fil(f)
		for cible in f["cibles"]:
			if _types_cibles.get(cible, "") == "voyant":
				voyants[cible] = maxf(float(voyants.get(cible, 0.0)), s)
			else:
				niveaux[cible] = maxf(float(niveaux[cible]), s)
	# les lampes : un voyant montre ce qui lui arrive, un bouton s'il est enclenché, un levier où il en est
	for id in composants:
		var c: Dictionary = composants[id]
		if c["type"] == "capteur":
			continue
		var x := float(voyants.get(c["contact"], 0.0)) if c["type"] == "voyant" else sortie(id)
		c["entree"] = x
		if etats.has(c["contact"]):
			(etats[c["contact"]] as Dictionary)["actuel"] = x


## Les fils qui partent de ce composant (ou qui arrivent à cet élément).
func fils_de(id: String) -> Array:
	return fils.filter(func(f): return f["de"] == id)


func fils_vers(id_cible: String) -> Array:
	return fils.filter(func(f): return (f["cibles"] as Array).has(id_cible) or f["vers"] == id_cible)


## Les touches du clavier à écouter : [[id du composant, "appui" / "plus" / "moins", code]] (codes de
## scripts/commandes.gd ; un composant sans touche n'y est pas : on clique dessus depuis le cockpit).
func touches() -> Array:
	var sortie_t := []
	for id in ordre:
		var c: Dictionary = composants[id]
		match String(c["type"]):
			"bouton":
				if String(c["touche"]) != "":
					sortie_t.append([id, "appui", String(c["touche"])])
			"levier":
				if String(c["touche_plus"]) != "":
					sortie_t.append([id, "plus", String(c["touche_plus"])])
				if String(c["touche_moins"]) != "":
					sortie_t.append([id, "moins", String(c["touche_moins"])])
	return sortie_t


## Combien de composants sont enclenchés en ce moment (boutons appuyés ou à 1, leviers au-dessus de 0).
func actifs() -> int:
	var n := 0
	for id in composants:
		if not (composants[id]["type"] in ["voyant", "capteur"]) and sortie(id) > 0.001:
			n += 1
	return n
