extends RefCounted
## L'ÉLECTRICITÉ du vaisseau (atelier, étape 9 ; vrai courant depuis le 09/12/2026, demande de Gwenaël : « que
## l'électricité passe vraiment dedans, et que les signaux que les appareils émettent soient réalistes »).
##
## Chaque appareil a des BORNES (scripts/atelier/plan.gd, BORNES) et chaque FIL est un vrai conducteur en cuivre
## entre deux bornes : sa résistance vient de sa longueur et de sa section (R = ρ·L/S, ρ = 1,72·10⁻⁸ Ω·m). Le retour
## du courant passe par la structure du vaisseau (la « masse », 0 V), comme dans les avions et les voitures.
## À chaque changement (bouton, levier, alarme, batterie qui baisse), on calcule la tension de chaque borne avec les
## lois de Kirchhoff (analyse nodale : la somme des courants qui arrivent à un point est nulle), puis le courant de
## chaque fil. Ce que fait chaque appareil :
##   - BATTERIE (borne plus) : une source de 25,6 à 28,6 V selon sa charge, avec sa résistance interne
##     (0,5 Ω·Ah ÷ capacité : 20 mΩ pour 25 Ah). Elle se vide du courant qu'on lui tire ; vide, elle ne donne plus rien.
##   - BOUTON (entrée, sortie) : un vrai contact. Fermé : 10 mΩ ; ouvert : plus rien ne passe. Poussoir : fermé tant
##     qu'on appuie ; interrupteur : un appui ferme, un autre ouvre ; poussoir qui coupe : ouvert tant qu'on appuie.
##   - LEVIER (alim, curseur) : un potentiomètre de 5 kΩ entre son alim et la masse ; le curseur donne une part de la
##     tension d'alim (0 % tiré à fond, 100 % poussé à fond).
##   - VOYANT (plus) : une lampe 28 V / 1,2 W (653 Ω) ; elle brille selon la puissance qu'elle reçoit.
##   - MOTEUR, PROPULSEUR (commande) : l'entrée de leur commande (10 kΩ) ; poussée = (tension − 2 V) ÷ 22 V, entre 0
##     et 1 : 24 V et plus, plein gaz ; moins de 2 V, arrêt (une petite tension parasite ne fait rien partir).
##   - CAPTEUR (alim, analogique, alarme) : il lui faut au moins 18 V sur son alim (il consomme quelques watts). Sa
##     sortie ANALOGIQUE donne 0 à 5 V selon sa mesure (son échelle : ECHELLES), par une résistance de 100 Ω ; sa
##     sortie ALARME donne le + de son alim (interrupteur électronique de 0,5 Ω) quand la mesure passe le seuil,
##     comme le « contact de hauteur de décision » d'un radioaltimètre d'avion. Lu 20 fois par seconde.
##   - ORDINATEUR (alim) : il consomme 2 W par kg et s'arrête sous 18 V.
## Les bornes « bus » portent des données (scripts/helios9/ordinateurs_bord.gd) : elles ne comptent pas ici, mais
## reseau_de() dit quels propulseurs et quels capteurs un ordinateur peut atteindre par ses câbles.
## FUSIBLES : un fil qui a un fusible (fusible_a) le grille quand le courant le dépasse trop longtemps (I²t : à 2 fois
## son calibre, en 1/3 de seconde ; à 10 fois, en 10 ms). Un fil grillé ne conduit plus.
##
## Un moteur ou un propulseur dont la borne « commande » est reliée n'obéit plus qu'à elle : le calcul des poussées
## du pilote (scripts/physique/vaisseau_physique.gd) ne s'en sert plus (comme avant).

const Plan = preload("res://scripts/atelier/plan.gd")
const Capteurs = preload("res://scripts/physique/capteurs.gd")
const PERIODE_CAPTEURS := 0.05      # s : capteurs lus 20 fois par seconde
const PERIODE_CALCUL := 0.25        # s : le calcul est refait au moins 4 fois par seconde (la batterie baisse)
const RHO_CUIVRE := 1.72e-8         # Ω·m
const R_CONTACT := 0.002            # Ω : chaque bout de fil (cosse)
const R_FERME := 0.01               # Ω : contact d'un bouton fermé
const G_FUITE := 1e-9               # S : un point relié à rien ne flotte pas (isolant parfait = 1 GΩ)
const R_POTENTIOMETRE := 5000.0
const R_LAMPE := 653.0              # Ω : 28 V / 1,2 W (voyant de taille 1 ; sa puissance suit sa taille²)
const P_LAMPE := 1.2
const R_COMMANDE := 10000.0         # Ω : entrée de commande d'un moteur ou d'un propulseur
const V_MIN_COMMANDE := 2.0
const V_PLEIN_COMMANDE := 24.0
const V_MIN_ALIM := 18.0            # sous 18 V, un capteur ou un ordinateur s'arrête
const R_SORTIE_ANALOGIQUE := 100.0
const V_ANALOGIQUE := 5.0
const R_ALARME := 0.5
const E_VIDE := 25.6
const E_PLEINE := 28.6
const R_INTERNE_AH := 0.5           # Ω·Ah
## Puissance de chaque capteur (W) : un radar émet, il consomme plus.
const PUISSANCE_CAPTEUR := {"jambe_train": 0.5, "accelerometre": 1.5, "gyroscope": 3.0, "altimetre_radar": 12.0, "barometre": 1.0, "pitot": 8.0,
	"thermometre": 0.5, "capteur_cabine": 2.0, "centrale_navigation": 25.0}
## Échelle de la sortie analogique (0 V → bas, 5 V → haut), par capteur et par mesure (suffixe).
const ECHELLES := {"accelerometre": [-100.0, 100.0], "gyroscope": [-400.0, 400.0], "altimetre_radar": [0.0, 1500.0],
	"barometre": [0.0, 120.0], "pitot": [0.0, 500.0], "thermometre": [-100.0, 1000.0], "capteur_cabine": [0.0, 120.0],
	"centrale_navigation:alt": [0.0, 20000.0], "centrale_navigation:vv": [-200.0, 200.0], "centrale_navigation:v": [0.0, 3000.0],
	"centrale_navigation:tangage": [-180.0, 180.0], "centrale_navigation:roulis": [-180.0, 180.0]}

const POUSSOIR := "poussoir"
const INTERRUPTEUR := "interrupteur"
const POUSSOIR_COUPE := "poussoir_coupe"

var composants := {}       # id de l'élément → son état (voir _composant)
var ordre: Array = []      # les ids des composants, dans l'ordre du plan
var fils: Array = []       # fils dont les deux bouts existent (plan.fils_lus + courant, grille…)
var fils_ignores: Array = []
var commandes := {}        # id d'un moteur ou d'un propulseur dont la commande est reliée → true
var niveaux := {}          # id d'un moteur ou d'un propulseur → niveau donné par sa commande (0..1)
var etats := {}            # id du contact d'une pièce à lampe → {"actuel": 0..1, "poussee_max": 1.0} (lueurs du jeu)
var tensions := {}         # « element|borne » → tension (V)
var capteurs = null        # les capteurs du plan (scripts/physique/capteurs.gd), si un capteur est relié
var valeurs_capteurs := {} # nom HEL → dernière mesure (capteurs alimentés seulement)
var cablage_oblige := false   # plan de version 6 : HELIOS-9 ne voit que ce qui est relié par des câbles
var _t_capteurs := 0.0
var _t_calcul := 0.0
var _sale := true
var _noeuds := {}          # « element|borne » → numéro
var _cibles := {}          # id d'un moteur / propulseur relié (élément) → [ids des pièces qui poussent]
var _absent_possible := {} # nom HEL → vrai si −1 veut dire « pas de mesure »
var _canaux_capteur := {}  # id d'un capteur → [{"hel", "suffixe", …}]
var _reseaux := {}         # id d'un appareil → ce que ses câbles de données atteignent (reseau_de)


## L'électricité d'un plan, ou null s'il n'a aucun appareil électrique relié ni commande.
static func pour(plan):
	var c = load("res://scripts/physique/circuits.gd").new()
	c._lire(plan)
	if c.composants.is_empty() and c.fils.is_empty() and c.fils_ignores.is_empty():
		return null
	return c


func _lire(plan) -> void:
	cablage_oblige = int(plan.donnees.get("version", 0)) >= 6
	for c in Capteurs.du_plan(plan.pieces):
		_canaux_capteur[String(c["id"])] = c["canaux"]
		for k in c["canaux"]:
			if float(k["min"]) == -1.0:
				_absent_possible[String(k["hel"])] = true
	# les commandes et les lampes existent même sans fil (on peut appuyer : rien ne s'allume)
	for p in plan.pieces:
		var t := String(p.get("type", ""))
		if t in ["batterie", "bouton", "levier", "voyant"]:
			var id := String(p.get("ajout", p["id"]))
			if not composants.has(id):
				composants[id] = _composant(p, id, t)
				ordre.append(id)
				if t != "batterie":
					etats[String(p["id"])] = {"actuel": 0.0, "poussee_max": 1.0}
	fils_ignores = plan.fils_ignores.duplicate(true)
	for lu in plan.fils_lus:
		var f: Dictionary = (lu as Dictionary).duplicate()
		f["resistance"] = RHO_CUIVRE * float(f["longueur"]) / (float(f["section_mm2"]) * 1e-6) + 2.0 * R_CONTACT
		f["courant"] = 0.0
		f["grille"] = false
		f["chaleur"] = 0.0
		for bout in [["de", "type_de"], ["vers", "type_vers"]]:
			var id := String(f[bout[0]])
			if not composants.has(id):
				var a: Array = plan.pieces_de_l_element(id, Plan.TYPES_ELECTRIQUES)
				composants[id] = _composant(a[0], id, String(f[bout[1]]))
				ordre.append(id)
				if String(f[bout[1]]) in ["moteur", "propulseur"]:
					var qs := []
					for q in a:
						qs.append(String(q["id"]))
					_cibles[id] = qs
			if String(f[bout[1]]) == "capteur" and capteurs == null:
				capteurs = Capteurs.new(plan.pieces)
		fils.append(f)
	# un moteur, un propulseur dont la commande est reliée par un fil de courant
	for f in fils:
		for bout in [["de", "borne_de"], ["vers", "borne_vers"]]:
			if String(f[bout[1]]) == "commande":
				for q in _cibles.get(String(f[bout[0]]), []):
					commandes[q] = true
					niveaux[q] = 0.0
	_sale = true
	pas(0.0)


static func _composant(p: Dictionary, id: String, t: String) -> Dictionary:
	var c := {"id": id, "type": t, "nom": String(p.get("nom_ajout", p.get("nom", id))), "contact": String(p["id"]),
		"point": p.get("point", Vector3.ZERO), "mode": String(p.get("mode", POUSSOIR)), "touche": String(p.get("touche", "")),
		"touche_plus": String(p.get("touche_plus", "")), "touche_moins": String(p.get("touche_moins", "")),
		"course_s": maxf(float(p.get("course_s", 2.0)), 0.05), "couleur": String(p.get("couleur", "vert")),
		"appuye": false, "enclenche": false, "valeur": 0.0, "sens": 0, "entree": 0.0, "alimente": false}
	# (09/12 : leur taille change ce qu'ils font) contact d'un bouton (calibre, résistance), lampe, potentiomètre
	var calibre := maxf(float(p.get("calibre_a", 5.0)), 0.01)
	c["calibre_a"] = calibre
	c["g_ferme"] = calibre / (5.0 * R_FERME)          # contact plus gros : moins résistant
	c["p_lampe"] = maxf(float(p.get("puissance_w", P_LAMPE)), 0.001) if t == "voyant" else P_LAMPE
	c["r_lampe"] = 28.0 * 28.0 / float(c["p_lampe"])
	c["r_pot"] = maxf(float(p.get("r_potentiometre", R_POTENTIOMETRE)), 1.0)
	match t:
		"batterie":
			c["capacite_ah"] = maxf(float(p.get("capacite_ah", 25.0)), 0.1)
			c["charge"] = 1.0        # 0..1
			c["courant"] = 0.0       # A (tiré de la batterie)
			c["tension"] = E_PLEINE  # V à ses bornes
		"capteur":
			c["modele"] = String(p.get("modele", ""))
			c["suffixe"] = String(p.get("mesure", ""))
			c["seuil"] = float(p.get("seuil", 0.0))
			c["au_dessus"] = String(p.get("alarme", "au_dessus")) != "en_dessous"
			c["alarme"] = false
			c["mesure"] = 0.0
		"ordinateur":
			c["puissance_w"] = maxf(float(p.get("puissance_w", 24.0)), 0.1)
	return c


# =====================================================================
# CE QUE FAIT LE PILOTE
# =====================================================================
## Un bouton est appuyé (oui) ou relâché. À appeler à chaque image avec l'état de sa touche (ou de la souris) : un
## interrupteur bascule seulement au moment où on appuie.
func appuyer(id: String, oui: bool) -> void:
	var c: Dictionary = composants.get(id, {})
	if c.is_empty() or c["type"] != "bouton" or bool(c["appuye"]) == oui:
		return
	if oui and String(c["mode"]) == INTERRUPTEUR:
		c["enclenche"] = not bool(c["enclenche"])
	c["appuye"] = oui
	_sale = true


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
		_sale = true


## Tout éteint (recommencer) : boutons relâchés, interrupteurs ouverts, leviers tirés, batteries pleines, fusibles neufs.
func remettre() -> void:
	for id in composants:
		var c: Dictionary = composants[id]
		c["appuye"] = false
		c["enclenche"] = false
		c["valeur"] = 0.0
		c["sens"] = 0
		if c["type"] == "batterie":
			c["charge"] = 1.0
		if c["type"] == "capteur":
			c["alarme"] = false
	for f in fils:
		f["grille"] = false
		f["chaleur"] = 0.0
	valeurs_capteurs = {}
	_t_capteurs = 0.0
	_sale = true
	pas(0.0)


## Ce qu'il faut garder dans une sauvegarde du vol (et reprendre()).
func etat() -> Dictionary:
	var e := {"composants": {}, "grilles": []}
	for id in composants:
		var c: Dictionary = composants[id]
		e["composants"][id] = {"enclenche": c["enclenche"], "valeur": c["valeur"], "charge": c.get("charge", 1.0)}
	for f in fils:
		if bool(f["grille"]):
			(e["grilles"] as Array).append(f["id"])
	return e


func reprendre(e: Dictionary) -> void:
	var cs: Dictionary = e.get("composants", {})
	for id in cs:
		if composants.has(id):
			var c: Dictionary = composants[id]
			c["enclenche"] = bool(cs[id].get("enclenche", false))
			c["valeur"] = clampf(float(cs[id].get("valeur", 0.0)), 0.0, 1.0)
			if c.has("charge"):
				c["charge"] = clampf(float(cs[id].get("charge", 1.0)), 0.0, 1.0)
	var g: Array = e.get("grilles", [])
	for f in fils:
		f["grille"] = g.has(f["id"])
	_sale = true
	pas(0.0)


# =====================================================================
# L'ÉTAT DES COMMANDES
# =====================================================================
## Position d'une commande (0..1) : un bouton fermé (1) ou ouvert (0), un levier où il en est.
func sortie(id: String) -> float:
	var c: Dictionary = composants.get(id, {})
	if c.is_empty():
		return 0.0
	match String(c["type"]):
		"bouton":
			return 1.0 if _ferme(c) else 0.0
		"levier":
			return float(c["valeur"])
	return 0.0


static func _ferme(c: Dictionary) -> bool:
	if bool(c.get("brule", false)):
		return false
	match String(c["mode"]):
		INTERRUPTEUR:
			return bool(c["enclenche"])
		POUSSOIR_COUPE:
			return not bool(c["appuye"])
	return bool(c["appuye"])


## La tension d'une borne (V ; 0 si rien n'y est relié).
func tension(element: String, borne: String) -> float:
	return float(tensions.get(element + "|" + borne, 0.0))


## Vrai si cet appareil (capteur, ordinateur) a assez de courant pour marcher.
func alimente(element: String) -> bool:
	var c: Dictionary = composants.get(element, {})
	return not c.is_empty() and bool(c["alimente"])


## La batterie (la première) : {"id", "tension", "courant", "charge", "capacite_ah"} ; {} s'il n'y en a pas.
func batterie() -> Dictionary:
	for id in ordre:
		if composants[id]["type"] == "batterie":
			return composants[id]
	return {}


func fils_grilles() -> Array:
	return fils.filter(func(f): return bool(f["grille"]))


## Les noms HEL des mesures d'un capteur posé (vide : ce n'est pas un capteur).
func mesures_de(id_capteur: String) -> Array:
	var out := []
	for k in _canaux_capteur.get(id_capteur, []):
		out.append(String(k["hel"]))
	return out


# =====================================================================
# LE RÉSEAU DE DONNÉES (bornes « bus »)
# =====================================================================
## Ce qu'un élément atteint par les câbles de données (de proche en proche) : {"propulseurs": [ids des pièces qui
## poussent], "capteurs": [ids des capteurs], "ordinateurs": [ids]}.
func reseau_de(element: String) -> Dictionary:
	# (les câbles de données ne changent pas en vol : calculé une fois par appareil)
	if _reseaux.has(element):
		return _reseaux[element]
	var voisins := {}
	for f in fils:
		if f["genre"] != "donnees":
			continue
		var a := String(f["de"])
		var b := String(f["vers"])
		if not voisins.has(a):
			voisins[a] = []
		if not voisins.has(b):
			voisins[b] = []
		(voisins[a] as Array).append(b)
		(voisins[b] as Array).append(a)
	var vus := {element: true}
	var file := [element]
	while not file.is_empty():
		var x: String = file.pop_back()
		for y in voisins.get(x, []):
			if not vus.has(y):
				vus[y] = true
				file.append(y)
	var out := {"propulseurs": [], "capteurs": [], "ordinateurs": []}
	for id in vus:
		var c: Dictionary = composants.get(id, {})
		if c.is_empty() or id == element:
			continue
		match String(c["type"]):
			"moteur", "propulseur":
				(out["propulseurs"] as Array).append_array(_cibles.get(id, []))
			"capteur":
				(out["capteurs"] as Array).append(id)
			"ordinateur":
				(out["ordinateurs"] as Array).append(id)
	_reseaux[element] = out
	return out


# =====================================================================
# LE CALCUL
# =====================================================================
## Avance de dt secondes : capteurs lus (tous les 1/20 s, sur le vaisseau v), leviers qui bougent, tensions et
## courants recalculés si quelque chose a changé, batteries qui se vident, fusibles qui chauffent.
func pas(dt: float, v = null) -> void:
	for id in composants:
		var c: Dictionary = composants[id]
		if c["type"] == "levier" and int(c["sens"]) != 0:
			var avant := float(c["valeur"])
			c["valeur"] = clampf(avant + float(c["sens"]) * dt / float(c["course_s"]), 0.0, 1.0)
			if float(c["valeur"]) != avant:
				_sale = true
	if capteurs != null and v != null:
		_t_capteurs += dt
		if _t_capteurs >= PERIODE_CAPTEURS or valeurs_capteurs.is_empty():
			_lire_capteurs(v, _t_capteurs)
			_t_capteurs = 0.0
	_t_calcul += dt
	if _sale or _t_calcul >= PERIODE_CALCUL:
		_calculer()
		_t_calcul = 0.0
		_sale = false
	# la batterie se vide, les fusibles chauffent (avec les courants du dernier calcul)
	if dt > 0.0:
		for id in composants:
			var c: Dictionary = composants[id]
			if c["type"] == "batterie" and float(c["courant"]) > 0.0:
				c["charge"] = maxf(float(c["charge"]) - float(c["courant"]) * dt / (3600.0 * float(c["capacite_ah"])), 0.0)
		for f in fils:
			var calibre := float(f["fusible_a"])
			if calibre <= 0.0 or bool(f["grille"]):
				continue
			var i := absf(float(f["courant"]))
			f["chaleur"] = maxf(float(f["chaleur"]) + (i * i - calibre * calibre) * dt, 0.0)
			if float(f["chaleur"]) > calibre * calibre:
				f["grille"] = true
				f["courant"] = 0.0
				_sale = true


func _lire_capteurs(v, dt: float) -> void:
	var tout: Dictionary = capteurs.lire(v, dt)
	valeurs_capteurs = {}
	for id in _canaux_capteur:
		var c: Dictionary = composants.get(id, {})
		if c.is_empty() or not bool(c["alimente"]):
			continue   # un capteur sans courant ne mesure rien
		for k in _canaux_capteur[id]:
			var nom := String(k["hel"])
			if tout.has(nom):
				valeurs_capteurs[nom] = tout[nom]
		var nom_suivi := _nom_suivi(c)
		if valeurs_capteurs.has(nom_suivi):
			var x := float(valeurs_capteurs[nom_suivi])
			c["mesure"] = x
			var oui := false
			if not (x == -1.0 and _absent_possible.has(nom_suivi)):
				oui = x > float(c["seuil"]) if bool(c["au_dessus"]) else x < float(c["seuil"])
			if oui != bool(c["alarme"]):
				c["alarme"] = oui
				_sale = true
			_sale = _sale or _a_sortie_analogique(String(c["id"]))


func _nom_suivi(c: Dictionary) -> String:
	var canaux: Array = _canaux_capteur.get(String(c["id"]), [])
	if canaux.is_empty():
		return ""
	for k in canaux:
		if String(k["suffixe"]) == String(c["suffixe"]):
			return String(k["hel"])
	return String(canaux[0]["hel"])


func _a_sortie_analogique(id: String) -> bool:
	return _noeuds.has(id + "|analogique")


## Tension de la sortie analogique d'un capteur (0..5 V) selon sa mesure et son échelle.
func _volts_analogiques(c: Dictionary) -> float:
	var modele := String(c["modele"])
	var e: Array = ECHELLES.get(modele + ":" + String(c["suffixe"]), ECHELLES.get(modele, [0.0, 1.0]))
	var nom := _nom_suivi(c)
	if nom == "" or not valeurs_capteurs.has(nom):
		return 0.0
	var x := float(valeurs_capteurs[nom])
	if x == -1.0 and _absent_possible.has(nom):
		return 0.0
	return clampf((x - float(e[0])) / (float(e[1]) - float(e[0])), 0.0, 1.0) * V_ANALOGIQUE


## Les tensions de toutes les bornes reliées (analyse nodale, masse = 0 V), refaites tant qu'un capteur ou un
## ordinateur s'allume ou s'éteint (son courant change le reste).
func _calculer() -> void:
	_noeuds = {}
	for f in fils:
		if f["genre"] != "courant":
			continue
		for bout in [["de", "borne_de"], ["vers", "borne_vers"]]:
			_noeud(String(f[bout[0]]), String(f[bout[1]]))
	# l'autre borne d'un bouton ou d'un levier compte aussi (un contact relie deux points)
	for id in composants:
		var c: Dictionary = composants[id]
		if c["type"] == "bouton" and (_noeuds.has(id + "|entree") or _noeuds.has(id + "|sortie")):
			_noeud(id, "entree")
			_noeud(id, "sortie")
		elif c["type"] == "levier" and (_noeuds.has(id + "|alim") or _noeuds.has(id + "|curseur")):
			_noeud(id, "alim")
			_noeud(id, "curseur")
	var x := PackedFloat64Array()
	for essai in 4:
		x = _resoudre()
		var change := false
		for id in composants:
			var c: Dictionary = composants[id]
			if c["type"] in ["capteur", "ordinateur"]:
				var k := String(id) + "|alim"
				var oui := _noeuds.has(k) and x[_noeuds[k]] >= V_MIN_ALIM
				if oui != bool(c["alimente"]):
					c["alimente"] = oui
					change = true
		if not change:
			break
	tensions = {}
	for k in _noeuds:
		tensions[k] = x[_noeuds[k]]
	# courants dans les fils
	for f in fils:
		if f["genre"] != "courant" or bool(f["grille"]):
			f["courant"] = 0.0
			continue
		var va := float(tensions.get(String(f["de"]) + "|" + String(f["borne_de"]), 0.0))
		var vb := float(tensions.get(String(f["vers"]) + "|" + String(f["borne_vers"]), 0.0))
		f["courant"] = (va - vb) / float(f["resistance"])
	# ce que donnent les appareils
	for k in niveaux:
		niveaux[k] = 0.0
	for id in composants:
		var c: Dictionary = composants[id]
		match String(c["type"]):
			"batterie":
				var e := _fem(c)
				var r := _r_interne(c)
				var v := tension(id, "plus") if _noeuds.has(id + "|plus") else e
				c["tension"] = v
				c["courant"] = (e - v) / r
			"voyant":
				var vl := tension(id, "plus")
				c["entree"] = sqrt(clampf(vl * vl / float(c["r_lampe"]) / float(c["p_lampe"]), 0.0, 1.0))
			"bouton":
				# sa petite lampe : allumée quand sa sortie a du courant
				c["entree"] = clampf(tension(id, "sortie") / 28.0, 0.0, 1.0) if _ferme(c) else 0.0
				# (09/12) son contact supporte son calibre (il suit sa taille) ; à plus de 2 fois, il brûle et reste ouvert
				c["courant"] = absf(tension(id, "entree") - tension(id, "sortie")) * float(c["g_ferme"]) if _ferme(c) else 0.0
				if float(c["courant"]) > 2.0 * float(c["calibre_a"]):
					c["brule"] = true
					_sale = true
			"levier":
				c["entree"] = clampf(tension(id, "curseur") / 28.0, 0.0, 1.0)
			"moteur", "propulseur":
				var niv := clampf((tension(id, "commande") - V_MIN_COMMANDE) / (V_PLEIN_COMMANDE - V_MIN_COMMANDE), 0.0, 1.0)
				c["entree"] = niv
				for q in _cibles.get(id, []):
					if niveaux.has(q):
						niveaux[q] = niv
		if etats.has(c["contact"]):
			(etats[c["contact"]] as Dictionary)["actuel"] = float(c["entree"])


func _noeud(element: String, borne: String) -> int:
	var k := element + "|" + borne
	if not _noeuds.has(k):
		_noeuds[k] = _noeuds.size()
	return _noeuds[k]


static func _fem(c: Dictionary) -> float:
	return lerpf(E_VIDE, E_PLEINE, float(c["charge"])) if float(c["charge"]) > 0.0 else 0.0


static func _r_interne(c: Dictionary) -> float:
	return R_INTERNE_AH / float(c["capacite_ah"])


## Résout G·V = I (G : conductances entre les bornes et vers la masse, I : courants des sources).
func _resoudre() -> PackedFloat64Array:
	var n := _noeuds.size()
	var g := PackedFloat64Array()
	g.resize(n * n)
	g.fill(0.0)
	var i := PackedFloat64Array()
	i.resize(n)
	i.fill(0.0)
	for k in n:
		g[k * n + k] = G_FUITE
	var entre := func(a: int, b: int, gg: float) -> void:
		g[a * n + a] += gg
		g[b * n + b] += gg
		g[a * n + b] -= gg
		g[b * n + a] -= gg
	var masse := func(a: int, gg: float) -> void:
		g[a * n + a] += gg
	for f in fils:
		if f["genre"] != "courant" or bool(f["grille"]):
			continue
		entre.call(_noeuds[String(f["de"]) + "|" + String(f["borne_de"])], _noeuds[String(f["vers"]) + "|" + String(f["borne_vers"])],
			1.0 / float(f["resistance"]))
	for id in composants:
		var c: Dictionary = composants[id]
		var t := String(c["type"])
		match t:
			"batterie":
				if _noeuds.has(id + "|plus"):
					var r := _r_interne(c)
					var a: int = _noeuds[id + "|plus"]
					masse.call(a, 1.0 / r)
					i[a] += _fem(c) / r
			"bouton":
				if _noeuds.has(id + "|entree"):
					entre.call(_noeuds[id + "|entree"], _noeuds[id + "|sortie"], float(c["g_ferme"]) if _ferme(c) else G_FUITE)
			"levier":
				if _noeuds.has(id + "|alim"):
					var x := float(c["valeur"])
					entre.call(_noeuds[id + "|alim"], _noeuds[id + "|curseur"], 1.0 / ((1.0 - x) * float(c["r_pot"]) + 1.0))
					masse.call(_noeuds[id + "|curseur"], 1.0 / (x * float(c["r_pot"]) + 1.0))
			"voyant":
				if _noeuds.has(id + "|plus"):
					masse.call(_noeuds[id + "|plus"], 1.0 / float(c["r_lampe"]))
			"moteur", "propulseur":
				if _noeuds.has(id + "|commande"):
					masse.call(_noeuds[id + "|commande"], 1.0 / R_COMMANDE)
			"capteur", "ordinateur":
				var on := bool(c["alimente"])
				if _noeuds.has(id + "|alim") and on:
					var p := float(c["puissance_w"]) if t == "ordinateur" else float(PUISSANCE_CAPTEUR.get(String(c["modele"]), 2.0))
					masse.call(_noeuds[id + "|alim"], p / (28.0 * 28.0))
				if t == "capteur":
					if _noeuds.has(id + "|analogique"):
						var an: int = _noeuds[id + "|analogique"]
						masse.call(an, 1.0 / R_SORTIE_ANALOGIQUE)
						if on:
							i[an] += _volts_analogiques(c) / R_SORTIE_ANALOGIQUE
					if _noeuds.has(id + "|alarme") and _noeuds.has(id + "|alim") and on and bool(c["alarme"]):
						entre.call(_noeuds[id + "|alim"], _noeuds[id + "|alarme"], 1.0 / R_ALARME)
	return _gauss(g, i, n)


## Élimination de Gauss avec choix du pivot (n est petit : quelques dizaines de bornes).
static func _gauss(g: PackedFloat64Array, b: PackedFloat64Array, n: int) -> PackedFloat64Array:
	for col in n:
		var piv := col
		var best := absf(g[col * n + col])
		for r in range(col + 1, n):
			var v := absf(g[r * n + col])
			if v > best:
				best = v
				piv = r
		if piv != col:
			for k in n:
				var t := g[col * n + k]
				g[col * n + k] = g[piv * n + k]
				g[piv * n + k] = t
			var tb := b[col]
			b[col] = b[piv]
			b[piv] = tb
		var d := g[col * n + col]
		if absf(d) < 1e-30:
			continue
		for r in range(col + 1, n):
			var f := g[r * n + col] / d
			if f == 0.0:
				continue
			for k in range(col, n):
				g[r * n + k] -= f * g[col * n + k]
			b[r] -= f * b[col]
	var x := PackedFloat64Array()
	x.resize(n)
	for r in range(n - 1, -1, -1):
		var s := b[r]
		for k in range(r + 1, n):
			s -= g[r * n + k] * x[k]
		var d := g[r * n + r]
		x[r] = s / d if absf(d) > 1e-30 else 0.0
	return x


# =====================================================================
# POUR L'ATELIER ET LE JEU
# =====================================================================
## Les fils qui partent de ce composant (ou qui arrivent à cet élément).
func fils_de(id: String) -> Array:
	return fils.filter(func(f): return f["de"] == id)


func fils_vers(id: String) -> Array:
	return fils.filter(func(f): return f["vers"] == id or (_cibles.get(String(f["vers"]), []) as Array).has(id))


## Tous les fils qui touchent cet élément (dans un sens ou dans l'autre).
func fils_de_l_element(id: String) -> Array:
	var out := []
	for f in fils:
		if f["de"] == id or f["vers"] == id or (_cibles.get(String(f["vers"]), []) as Array).has(id) or (_cibles.get(String(f["de"]), []) as Array).has(id):
			out.append(f)
	return out


## Les touches du clavier à écouter : [[id du composant, "appui" / "plus" / "moins", code]].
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


## Combien de commandes sont enclenchées en ce moment (boutons fermés, leviers au-dessus de 0).
func actifs() -> int:
	var n := 0
	for id in composants:
		if composants[id]["type"] in ["bouton", "levier"] and sortie(id) > 0.001:
			n += 1
	return n
