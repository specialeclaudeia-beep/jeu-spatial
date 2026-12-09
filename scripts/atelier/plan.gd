extends RefCounted
## Le PLAN d'un vaisseau : la liste de ses pièces (type, place, orientation, matière, réglages, pièces
## mobiles), sans aucun dessin. C'est ce que l'atelier écrira, et ce que le jeu lit pour construire le
## vaisseau : la physique (scripts/physique/vaisseau_physique.gd) ne connaît plus aucun vaisseau « en dur ».
##
## Fichier texte JSON (lisible et modifiable à la main) :
##   {"format": "plan-vaisseau", "version": 1, "nom": "…",
##    "commandes": {"ailes": {…}, "train": {…}, "vertical": {…}},   durées des mouvements
##    "articulations": [ … ],                                          pièces mobiles (charnières, vérins…)
##    "coque": {…}, "air": {…},                                        réglages d'ensemble de la coque
##    "vie": {…},                                                      cabine, pression, oxygène (étape 8)
##    "circuits": {"fils": [ … ]},                                     l'électronique (étape 9)
##    "modules": {clé: nom lisible},                                   morceaux du vaisseau (atelier)
##    "pieces": [ {"id": …, "type": …, …}, … ]}
## Les types de pièces et d'articulations sont décrits dans scripts/atelier/catalogue.gd.
##
## Une pièce de type « ensemble » contient elle-même des pièces (et ses propres articulations) : c'est un
## petit plan dans le plan, qu'on peut placer, tourner et retourner en miroir (miroir_x), ou lire dans un
## autre fichier ("plan": "res://…"). Au chargement, tout est « mis à plat » : chaque pièce reçoit sa place
## dans le repère du vaisseau, et un id complet « ensemble/pièce ».
##
## La masse, le centre de gravité et l'inertie (tableau complet 3×3) sont toujours RECALCULÉS à partir des
## pièces (théorème de Huygens : inertie propre de chaque pièce + masse × distance²). Rien n'est recopié.

const Catalogue = preload("res://scripts/atelier/catalogue.gd")
const FORMAT := "plan-vaisseau"
## Version 2 (atelier, étape 3) : pièces toutes faites (ensembles avec « modele » et « reglages »), type
## « bloc », modules. Version 3 (étape 6) : l'ARMATURE (connecteurs, poutres entre deux connecteurs, panneaux
## remplis entre 3 ou 4 connecteurs : scripts/atelier/armature.gd), types « panneau », bloc en « boule »,
## poutres en tube. Version 4 (étape 8) : la VIE À BORD (section « vie » : cabine, parois qui tiennent la
## pression, réserves d'air, volumes de l'armature pressurisés : scripts/physique/vie_a_bord.gd). Un plan de
## version 1, 2 ou 3 se lit toujours. Version 5 (étape 9) : l'ÉLECTRONIQUE. Des boutons, des leviers et des
## voyants (pièces toutes faites) et la section « circuits » : les FILS qui les relient à ce qu'ils commandent
## (scripts/physique/circuits.gd) :
##   "circuits": {"fils": [{"id": "fil_1", "de": "bouton_1", "vers": "propulseur_1"}]}
## Version 6 (09/12/2026, VRAI COURANT, demande de Gwenaël) : chaque appareil a des BORNES (BORNES : batterie plus ;
## bouton entree/sortie ; levier alim/curseur ; voyant plus ; capteur alim/analogique/alarme/bus ; ordinateur alim/bus ;
## moteur et propulseur commande/bus) et chaque fil relie deux bornes :
##   {"id": "fil_1", "de": "batterie_bord", "borne_de": "plus", "vers": "bouton_1", "borne_vers": "entree",
##    "section_mm2": 0.5, "fusible_a": 2.0, "couleur": "rouge", "points": [[x, y, z], …]}
## Le seuil d'un capteur est un réglage du capteur (sa sortie alarme). Un fil « bus » ↔ « bus » porte des données
## (HELIOS-9 ne voit que ce que ses câbles atteignent). « points » : son trajet (collé aux parois ou dans le
## vaisseau) ; sans points, il suit le faisceau, le long de l'axe du vaisseau. Il est lissé (courbe qui passe par
## chaque point) et pèse son cuivre et sa gaine sur toute sa longueur (kg_par_m) : une pièce « fil » du plan (id
## « circuits/fil_1 »). Un plan plus ancien reçoit à la lecture ses bornes et son câblage d'office
## (scripts/atelier/cablage.gd). Un fil dont un bout n'existe plus est ignoré (le contrôle avant le vol le dit).
const VERSION := 6
const PLAN_PAR_DEFAUT := "res://vaisseaux/chasseur_v27.plan.json"

var donnees := {}                  # le plan tel qu'il est écrit
var chemin := ""
var erreurs := PackedStringArray()  # vide = plan valide
var pieces: Array = []             # pièces mises à plat, dans l'ordre du fichier (repère du vaisseau)
var articulations := {}            # id → articulation mise à plat (repère du vaisseau)
var _masse_cache = null            # propriétés de masse du plan entier (calculées une fois)

## Fichiers déjà lus (le jeu et les tests créent beaucoup de vaisseaux : on ne relit pas le disque).
static var _textes := {}
static var _par_defaut = null


## Le plan du vaisseau de départ (lu une seule fois, puis partagé : ne pas le modifier).
static func par_defaut():
	if _par_defaut == null:
		var p = load("res://scripts/atelier/plan.gd").new()
		p.charger(PLAN_PAR_DEFAUT)
		_par_defaut = p
	return _par_defaut


func charger(chemin_fichier: String) -> bool:
	chemin = chemin_fichier
	var texte := _lire(chemin_fichier)
	if texte == "":
		erreurs = PackedStringArray(["fichier introuvable ou vide : " + chemin_fichier])
		return false
	if not lire_texte(texte):
		return false
	# 09/12/2026 : un vaisseau d'avant la version 6 reçoit son câblage d'office (batterie, ordinateur de bord, fils
	# vers ses propulseurs et ses capteurs : scripts/atelier/cablage.gd), puis il est relu
	if int(donnees.get("version", 0)) < 6:
		if load("res://scripts/atelier/cablage.gd").mettre_a_jour(donnees, self):
			return lire_dictionnaire(donnees)
	return true


func lire_texte(texte: String) -> bool:
	var d = JSON.parse_string(texte)
	if not d is Dictionary:
		erreurs = PackedStringArray(["le fichier n'est pas un plan lisible (JSON invalide)"])
		return false
	return lire_dictionnaire(d)


func lire_dictionnaire(d: Dictionary) -> bool:
	donnees = d
	erreurs = PackedStringArray()
	pieces = []
	articulations = {}
	_masse_cache = null
	if String(d.get("format", "")) != FORMAT:
		erreurs.append("ce n'est pas un plan de vaisseau (format « %s »)" % d.get("format", ""))
		return false
	var version := int(d.get("version", 0))
	if version > VERSION:
		erreurs.append("plan en version %d, fait par un jeu plus récent (ce jeu lit jusqu'à la version %d)" % [version, VERSION])
		return false
	if version < 1:
		erreurs.append("version du plan manquante")
		return false
	_aplatir(d.get("pieces", []), d.get("articulations", []), Transform3D.IDENTITY, "", "", 0)
	_poses_ecrites()
	_aplatir_fils()
	_verifier()
	return erreurs.is_empty()


func vers_texte() -> String:
	return JSON.stringify(donnees, "\t", false)


func sauver(chemin_fichier: String) -> Error:
	var f := FileAccess.open(chemin_fichier, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(vers_texte() + "\n")
	f.close()
	_textes.erase(chemin_fichier)
	return OK


func valide() -> bool:
	return erreurs.is_empty() and not donnees.is_empty()


func pieces_de_type(t: String) -> Array:
	return pieces.filter(func(p): return p["type"] == t)


## Valeur (0 à 1) d'une commande (ailes, train, vertical) dans la pose de référence du plan.
func valeur_reference(commande: String) -> float:
	return float((donnees.get("commandes", {}) as Dictionary).get(commande, {}).get("reference", 0.0))


## Valeur d'une commande au départ du jeu.
func valeur_depart(commande: String) -> float:
	return float((donnees.get("commandes", {}) as Dictionary).get(commande, {}).get("depart", valeur_reference(commande)))


## Durée (s) d'un mouvement complet d'une commande.
func duree_commande(commande: String) -> float:
	var defaut := float(Catalogue.COMMANDES.get(commande, {}).get("duree_s", 1.0))   # (plan sans « commandes »)
	return float((donnees.get("commandes", {}) as Dictionary).get(commande, {}).get("duree_s", defaut))


## Avancement (0 à 1) d'une articulation quand sa commande vaut c : la commande ramenée à sa phase.
static func progression(a: Dictionary, c: float) -> float:
	var ph: Array = a.get("phase", [0.0, 1.0])
	var debut := float(ph[0])
	var fin := float(ph[1])
	return clampf((c - debut) / (fin - debut), 0.0, 1.0) if fin > debut else (1.0 if c >= fin else 0.0)


# =====================================================================
# MISE À PLAT DES ENSEMBLES
# =====================================================================
const POINTS := ["centre", "point", "position", "pivot"]
const VECTEURS := ["direction", "normale", "course"]
const LISTES_POINTS := ["sommets"]   # listes de points (coins d'un panneau)


func _aplatir(liste: Array, arts: Array, xf: Transform3D, prefixe: String, art_herite: String, profondeur: int) -> void:
	if profondeur > 8:
		erreurs.append("ensembles imbriqués trop profondément (plus de 8 niveaux) : " + prefixe)
		return
	var locales := {}
	var nouvelles := []
	for a in arts:
		if not a is Dictionary or not a.has("id"):
			erreurs.append("articulation sans id dans « %s »" % (prefixe if prefixe != "" else "le plan"))
			continue
		var id := prefixe + String(a["id"])
		if articulations.has(id):
			erreurs.append("articulation « %s » en double" % id)
		locales[String(a["id"])] = id
		articulations[id] = _placer_articulation(a, xf, id)
		nouvelles.append(id)
	# étape 7 : une articulation est portée par celle qu'elle dit (nom local ou complet), sinon par la pièce
	# mobile sur laquelle son ensemble est posé (une charnière posée sur une aile qui se replie)
	for id in nouvelles:
		var q: Dictionary = articulations[id]
		var porteur := String(q.get("porte_par", "")) if q.get("porte_par", null) != null else ""
		if porteur != "":
			q["porte_par"] = String(locales.get(porteur, porteur))
		elif art_herite != "":
			q["porte_par"] = art_herite
		else:
			q.erase("porte_par")
	for i in liste.size():
		var p = liste[i]
		if not p is Dictionary:
			erreurs.append("pièce n° %d de « %s » illisible" % [i + 1, prefixe if prefixe != "" else "le plan"])
			continue
		var art := art_herite
		if p.has("articulation") and p["articulation"] != null and String(p["articulation"]) != "":
			var nom_art := String(p["articulation"])
			art = String(locales.get(nom_art, nom_art))
		var id := prefixe + String(p.get("id", "piece_%d" % (i + 1)))
		if String(p.get("type", "")) == "ensemble":
			var sous_pieces: Array = p.get("pieces", [])
			var sous_arts: Array = p.get("articulations", [])
			if p.has("plan"):
				var autre = load("res://scripts/atelier/plan.gd").new()
				var texte := _lire(String(p["plan"]))
				var dd = JSON.parse_string(texte) if texte != "" else null
				if not dd is Dictionary:
					erreurs.append("ensemble « %s » : plan « %s » illisible" % [id, p["plan"]])
					continue
				sous_pieces = dd.get("pieces", [])
				sous_arts = dd.get("articulations", [])
			var b := Catalogue.rotation(p.get("rotation_deg", [0.0, 0.0, 0.0]))
			if bool(p.get("miroir_x", false)):
				b = b * Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
			var xf2 := xf * Transform3D(b, Catalogue.vecteur(p.get("position", [0.0, 0.0, 0.0])))
			var debut := pieces.size()
			_aplatir(sous_pieces, sous_arts, xf2, id + "/", art, profondeur + 1)
			if p.has("modele"):
				# pièce toute faite (ou élément d'armature) posée dans l'atelier : ses morceaux savent de quelle
				# pièce ils viennent
				for k in range(debut, pieces.size()):
					pieces[k]["ajout"] = id
					pieces[k]["nom_ajout"] = String(p.get("nom", id))
					pieces[k]["modele_ajout"] = String(p["modele"])
			continue
		pieces.append(_placer_piece(p, xf, id, art))


## Copie de la pièce, placée dans le repère du vaisseau, avec sa masse calculée (« masse_calculee »).
func _placer_piece(p: Dictionary, xf: Transform3D, id: String, art: String) -> Dictionary:
	var q := p.duplicate(true)
	q["id"] = id
	q["articulation"] = art
	var mp := {"masse": 0.0, "centre": Vector3.ZERO, "inertie": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]}
	var t := String(p.get("type", ""))
	if Catalogue.TYPES.has(t) and _champs_presents(p, t, id):
		mp = Catalogue.masse_piece(p)
	var b := xf.basis
	for k in POINTS:
		if q.has(k):
			q[k] = xf * Catalogue.vecteur(q[k])
	for k in VECTEURS:
		if q.has(k):
			q[k] = b * Catalogue.vecteur(q[k])
	for k in LISTES_POINTS:
		if q.has(k) and q[k] is Array:
			var placees := []
			for x in q[k]:
				placees.append(xf * Catalogue.vecteur(x))
			q[k] = placees
	for k in ["direction", "normale"]:
		if q.has(k) and (q[k] as Vector3).length() > 0.0:
			q[k] = (q[k] as Vector3).normalized()
	if q.has("normales") and q["normales"] is Array:   # coque lisse : normales de sa grille (dessin)
		var tournees := []
		for x in q["normales"]:
			tournees.append((b * Catalogue.vecteur(x)).normalized())
		q["normales"] = tournees
	# masse : centre placé, inertie tournée (B·I·Bᵀ, vrai aussi pour un miroir)
	# orientation complète de la pièce dans le vaisseau (ensembles compris) : sert à la DESSINER
	# (scripts/dessin_vaisseau.gd, étape 5) ; « position » est déjà placée, « rotation_deg » reste locale
	var rot = p.get("rotation_deg", [0.0, 0.0, 0.0])
	q["base"] = b * (Catalogue.rotation(rot) if rot is Array and (rot as Array).size() == 3 else Basis.IDENTITY)
	var c: Vector3 = xf * (mp["centre"] as Vector3)
	var inertie: Array = mp["inertie"]
	if xf.basis != Basis.IDENTITY:
		inertie = Catalogue.de_basis(b * Catalogue.vers_basis(inertie) * b.transposed())
	q["masse_calculee"] = {"masse": float(mp["masse"]), "centre": c, "inertie": inertie}
	return q


func _placer_articulation(a: Dictionary, xf: Transform3D, id: String) -> Dictionary:
	var q := a.duplicate(true)
	q["id"] = id
	var b := xf.basis
	for k in ["point", "pivot"]:
		if q.has(k):
			q[k] = xf * Catalogue.vecteur(q[k])
	if q.has("course"):
		q["course"] = b * Catalogue.vecteur(q["course"])
	if q.has("axe"):
		# un axe de rotation est retourné par un miroir (la rotation change de sens) : signe du déterminant
		q["axe"] = ((b * Catalogue.vecteur(q["axe"])) * signf(b.determinant())).normalized()
	if String(q.get("type", "")) == "tuyere_anneaux":
		# sens de la tuyère droite (du pivot vers la sortie du jet) ; par défaut vers l'arrière (+Z)
		q["direction"] = (b * Catalogue.vecteur(q.get("direction", [0.0, 0.0, 1.0]))).normalized()
	return q


## Pose dans laquelle les pièces de chaque articulation sont écrites (étape 7) : « angle_ref » (charnière,
## degrés) et « progression_ref » (toutes, de 0 à 1 dans sa phase). Par défaut, la pose de référence du plan.
func _poses_ecrites() -> void:
	for id in articulations:
		var a: Dictionary = articulations[id]
		var c := String(a.get("commande", ""))
		var p_ref := progression(a, valeur_reference(c))
		if a.has("progression_pose"):
			p_ref = float(a["progression_pose"])
		a["progression_ref"] = p_ref
		if String(a.get("type", "")) == "charniere" and a.has("angle_0_deg") and a.has("angle_1_deg"):
			a["angle_ref"] = float(a["angle_pose_deg"]) if a.has("angle_pose_deg") \
				else lerpf(float(a["angle_0_deg"]), float(a["angle_1_deg"]), p_ref)


func _champs_presents(p: Dictionary, t: String, id: String) -> bool:
	var ok := true
	for c in Catalogue.TYPES[t]["champs"]:
		if not p.has(c):
			erreurs.append("pièce « %s » (%s) : réglage « %s » manquant" % [id, t, c])
			ok = false
	if ok and p.has("matiere") and p["matiere"] != null and not Catalogue.MATIERES.has(String(p["matiere"])):
		erreurs.append("pièce « %s » : matière « %s » inconnue" % [id, p["matiere"]])
		ok = false
	if ok and t == "panneau" and p.has("triangles"):
		# coque lisse : une grille de points et ses triangles (indices dans la grille)
		var tr = p["triangles"]
		var ns: int = (p["sommets"] as Array).size() if p["sommets"] is Array else 0
		if not tr is Array or (tr as Array).size() < 3 or (tr as Array).size() % 3 != 0 or ns < 3 \
				or (tr as Array).any(func(i): return int(i) < 0 or int(i) >= ns):
			erreurs.append("panneau « %s » : triangles de la coque lisse illisibles" % id)
			ok = false
	elif ok and t == "panneau" and (not p["sommets"] is Array or not ((p["sommets"] as Array).size() in [3, 4])):
		erreurs.append("panneau « %s » : il faut 3 ou 4 coins" % id)
		ok = false
	return ok


func _verifier() -> void:
	var vus := {}
	for p in pieces:
		var id: String = p["id"]
		var t := String(p.get("type", ""))
		if vus.has(id):
			erreurs.append("pièce « %s » en double" % id)
		vus[id] = true
		if not Catalogue.TYPES.has(t):
			erreurs.append("pièce « %s » : type « %s » inconnu" % [id, t])
			continue
		var art: String = p["articulation"]
		if art != "" and not articulations.has(art):
			erreurs.append("pièce « %s » : articulation « %s » introuvable" % [id, art])
		for k in ["direction", "normale"]:
			if p.has(k) and (p[k] as Vector3).length() == 0.0:
				erreurs.append("pièce « %s » : %s nulle" % [id, k])
		if float(p["masse_calculee"]["masse"]) < 0.0:
			erreurs.append("pièce « %s » : masse négative" % id)
	for id in articulations:
		var a: Dictionary = articulations[id]
		var t := String(a.get("type", ""))
		if not Catalogue.ARTICULATIONS.has(t):
			erreurs.append("articulation « %s » : type « %s » inconnu" % [id, t])
			continue
		for c in Catalogue.ARTICULATIONS[t]["champs"]:
			if not a.has(c):
				erreurs.append("articulation « %s » (%s) : réglage « %s » manquant" % [id, t, c])
		var cmd := String(a.get("commande", ""))   # une commande du plan, ou du catalogue (plan sans « commandes »)
		if not ((donnees.get("commandes", {}) as Dictionary).has(cmd) or Catalogue.COMMANDES.has(cmd)):
			erreurs.append("articulation « %s » : commande « %s » inconnue" % [id, a.get("commande", "")])
		elif t == "tuyere_anneaux" and float(a.get("progression_ref", 0.0)) > 0.0:
			erreurs.append("tuyère « %s » : elle doit être droite dans la pose de référence du plan" % id)
		# chaîne d'articulations (étape 7) : chacune porte la suivante, sans boucle
		var vues := {id: true}
		var porteur := String(a.get("porte_par", ""))
		while porteur != "":
			if not articulations.has(porteur):
				erreurs.append("articulation « %s » : portée par « %s », introuvable" % [id, porteur])
				break
			if vues.has(porteur) or vues.size() > PROFONDEUR_CHAINE:
				erreurs.append("articulation « %s » : chaîne d'articulations qui tourne en rond" % id)
				break
			vues[porteur] = true
			porteur = String((articulations[porteur] as Dictionary).get("porte_par", ""))
	# la vie à bord (étape 8)
	var vie = donnees.get("vie", null)
	if vie != null:
		if not vie is Dictionary:
			erreurs.append("section « vie » illisible")
		else:
			var p_kpa := float(vie.get("pression_kpa", 101.325))
			if p_kpa < 20.0 or p_kpa > 110.0:
				erreurs.append("vie : pression de la cabine %s kPa (de 20 à 110)" % p_kpa)
			var cab = vie.get("cabine", {})
			if not cab is Dictionary or (not (cab as Dictionary).is_empty() and float(cab.get("volume_m3", 0.0)) <= 0.0):
				erreurs.append("vie : volume de la cabine nul")


# =====================================================================
# L'ÉLECTRONIQUE (étape 9)
# =====================================================================
## Version 6 (09/12/2026, Gwenaël : « que l'électricité passe vraiment dedans ») : chaque appareil a des BORNES, et
## un fil relie une borne à une autre (« borne_de », « borne_vers »). Le courant y passe vraiment (calcul dans
## scripts/physique/circuits.gd) ; le retour se fait par la structure du vaisseau (la masse), comme dans les avions.
##   batterie : plus · bouton : entree, sortie · levier : alim, curseur · voyant : plus
##   capteur : alim, analogique (0 à 5 V), alarme (le + de son alim quand la mesure passe le seuil), bus (données)
##   ordinateur : alim, bus · moteur, propulseur : commande (une tension : 0 V arrêt, 24 V plein gaz), bus
## Les bornes « bus » portent des DONNÉES (un fil de données relie un ordinateur HELIOS-9 à ce qu'il lit et commande).
## Un fil a aussi sa section (mm² de cuivre), son fusible (A, 0 = aucun), sa couleur et son TRAJET : « points »
## (passages choisis dans l'atelier, collés aux parois ou dans le vaisseau). Sans points, il suit le faisceau du
## vaisseau (le long de l'axe, comme les vrais câbles d'avion). Le trajet est lissé (courbe qui passe par tous
## les points) : sa vraie longueur donne sa masse et sa résistance.
const TYPES_ELECTRIQUES := ["batterie", "bouton", "levier", "voyant", "capteur", "ordinateur", "propulseur", "moteur"]
const TYPES_SOURCES := TYPES_ELECTRIQUES   # (anciens noms : un fil part de n'importe quel appareil électrique)
const TYPES_CIBLES := TYPES_ELECTRIQUES
const BORNES := {"batterie": ["plus"], "bouton": ["entree", "sortie"], "levier": ["alim", "curseur"], "voyant": ["plus"],
	"capteur": ["alim", "analogique", "alarme", "bus"], "ordinateur": ["alim", "bus"], "propulseur": ["commande", "bus"],
	"moteur": ["commande", "bus"]}
## Ce que donne une borne (une tension) et ce qui en reçoit une.
const BORNES_QUI_DONNENT := ["plus", "sortie", "curseur", "analogique", "alarme"]
const BORNES_QUI_RECOIVENT := ["entree", "alim", "commande"]
## Fils : sections possibles (mm²) et ce qu'on prend d'office.
const SECTIONS := [0.35, 0.5, 1.0, 2.5]
const SECTION_COURANT := 0.5
const SECTION_DONNEES := 0.35
const FUSIBLE_D_OFFICE := 5.0       # A, sur les fils qui partent de la batterie
const COULEURS_FIL := {"rouge": Color(0.78, 0.12, 0.1), "blanc": Color(0.88, 0.88, 0.84), "bleu": Color(0.15, 0.35, 0.8),
	"jaune": Color(0.9, 0.75, 0.1), "vert": Color(0.15, 0.6, 0.25), "noir": Color(0.08, 0.08, 0.08)}
## Cuivre : 8 960 kg/m³ ; gaine : environ 2 g/m + 2,4 g/m par mm² (fils d'avion, isolant fin).
const CUIVRE_KG_M3 := 8960.0
## Le faisceau : les fils sans trajet suivent l'axe du vaisseau ; écart entre deux fils du faisceau.
const ECART_FAISCEAU := 0.006
const ECHANTILLONS_PAR_TRONCON := 10
const SORTIE_PRISE := 0.03          # m : un fil sort tout droit de sa prise

var fils_lus: Array = []           # fils dont les deux bouts existent (voir _aplatir_fils)
var fils_ignores: Array = []       # {id, de, vers, raison}


## Les fils écrits dans le plan (section « circuits »), tels quels.
func fils() -> Array:
	var c = donnees.get("circuits", {})
	if not c is Dictionary:
		return []
	var f = (c as Dictionary).get("fils", [])
	return f if f is Array else []


## Les pièces mises à plat qui sont l'élément « id » (une pièce du plan, ou les morceaux d'une pièce posée) et
## dont le type est dans « types ».
func pieces_de_l_element(id: String, types: Array) -> Array:
	var sortie := []
	if id == "":
		return sortie
	for p in pieces:
		if types.has(String(p.get("type", ""))) and (String(p["id"]) == id or String(p.get("ajout", "")) == id):
			sortie.append(p)
	return sortie


## Le type électrique d'un élément (« batterie », « bouton »… ; "" : ce n'est pas un appareil électrique).
func type_electrique(id: String) -> String:
	var a := pieces_de_l_element(id, TYPES_ELECTRIQUES)
	return String(a[0]["type"]) if not a.is_empty() else ""


## Les bornes qu'on prend d'office pour un fil de « type_de » vers « type_vers » : [borne_de, borne_vers], ou [] si
## ces deux appareils ne se relient pas. Ce qui donne une tension va vers ce qui en reçoit ; un ordinateur se relie
## par les données (bus) aux capteurs, aux moteurs et aux propulseurs.
static func bornes_d_office(type_de: String, type_vers: String) -> Array:
	var donne := ""
	match type_de:
		"batterie":
			donne = "plus"
		"bouton":
			donne = "sortie"
		"levier":
			donne = "curseur"
		"capteur":
			if type_vers == "ordinateur":
				return ["bus", "bus"]
			donne = "alarme"
		"ordinateur":
			if type_vers in ["capteur", "propulseur", "moteur"]:
				return ["bus", "bus"]
			return []
		_:
			return []
	match type_vers:
		"bouton":
			return [donne, "entree"]
		"levier", "capteur", "ordinateur":
			return [donne, "alim"]
		"voyant":
			return [donne, "plus"]
		"propulseur", "moteur":
			return [donne, "commande"]
	return []


## Genre d'un fil : « donnees » s'il relie deux bornes bus, sinon « courant ».
static func genre_fil(borne_de: String, borne_vers: String) -> String:
	return "donnees" if borne_de == "bus" and borne_vers == "bus" else "courant"


## Les deux bornes se relient-elles ? (données avec données ; une tension vers ce qui en reçoit, ou entre deux
## bornes qui en donnent — deux sorties en parallèle, c'est permis comme dans la vraie vie, pas malin.)
static func bornes_compatibles(borne_de: String, borne_vers: String) -> bool:
	if borne_de == "bus" or borne_vers == "bus":
		return borne_de == borne_vers
	return borne_de in BORNES_QUI_DONNENT or borne_vers in BORNES_QUI_DONNENT


## Masse d'un fil (kg par mètre) selon sa section (mm²) : cuivre + gaine.
static func kg_par_m(section_mm2: float) -> float:
	return CUIVRE_KG_M3 * section_mm2 * 1e-6 + (2.0 + 2.4 * section_mm2) * 1e-3


## Diamètre d'un fil (m) avec sa gaine.
static func diametre_fil(section_mm2: float) -> float:
	return 2.0 * sqrt(section_mm2 / PI) * 1e-3 + 2.0 * (0.25 + 0.06 * section_mm2) * 1e-3


## Où est une borne d'un appareil (repère du vaisseau) : à son point, les bornes côte à côte (1 cm d'écart).
func point_borne(element: String, borne: String, rang := 0) -> Variant:
	var pr := _prise(element, borne, rang)
	if not pr.is_empty():
		return pr["pos"]
	var a := pieces_de_l_element(element, TYPES_ELECTRIQUES)
	if a.is_empty():
		return null
	var q: Dictionary = a[0]
	var bornes: Array = BORNES.get(String(q["type"]), [])
	var k := bornes.find(borne)
	var centre: Vector3 = q.get("point", q.get("position", Vector3.ZERO))
	if k < 0 or bornes.size() <= 1:
		return centre
	var base: Basis = q.get("base", Basis.IDENTITY)
	return centre + base * Vector3(0.012 * (k - (bornes.size() - 1) * 0.5), 0.0, 0.0)


## (09/12) La prise d'un appareil où se branche cette borne (repère du plan) : {"pos", "dir"} ; {} si l'appareil
## n'a pas de prises dessinées (pièces du chasseur d'origine). rang : quel port, quand il y en a plusieurs (ordinateur).
func _prise(element: String, borne: String, rang := 0) -> Dictionary:
	var a := pieces_de_l_element(element, TYPES_ELECTRIQUES)
	if a.is_empty():
		return {}
	var q: Dictionary = a[0]
	var liste = q.get("prises", null)
	if not liste is Array:
		# (09/12) propulseurs et moteurs du chasseur d'origine : prises posées à côté de leur tuyère
		var brutes: Array = load("res://scripts/atelier/pieces_toutes_faites.gd").prises_brutes(q).filter(func(x): return String(x["borne"]) == borne)
		if brutes.is_empty():
			return {}
		return {"pos": brutes[0]["pos"], "dir": brutes[0]["dir"]}
	var bons := (liste as Array).filter(func(x): return x is Dictionary and String(x.get("borne", "")) == borne)
	if bons.is_empty():
		return {}
	var x: Dictionary = bons[rang % bons.size()]
	var d: Array = x.get("decalage", [0.0, 0.0, 0.0])
	var o: Array = x.get("dir", [0.0, 0.0, 0.0])
	var base: Basis = q.get("base", Basis.IDENTITY)
	var centre: Vector3 = q.get("point", q.get("position", Vector3.ZERO))
	return {"pos": centre + base * Vector3(float(d[0]), float(d[1]), float(d[2])),
		"dir": (base * Vector3(float(o[0]), float(o[1]), float(o[2]))).normalized()}


## Le trajet lissé d'un fil (courbe de Catmull-Rom centripète qui passe par tous ses points), échantillonné.
static func trajet_lisse(points: PackedVector3Array) -> PackedVector3Array:
	var n := points.size()
	if n <= 2:
		return points
	var sortie := PackedVector3Array()
	for k in range(n - 1):
		var p0: Vector3 = points[maxi(k - 1, 0)]
		var p1: Vector3 = points[k]
		var p2: Vector3 = points[k + 1]
		var p3: Vector3 = points[mini(k + 2, n - 1)]
		if k == 0:
			p0 = p1 + (p1 - p2)
		if k + 2 > n - 1:
			p3 = p2 + (p2 - p1)
		var t0 := 0.0
		var t1 := t0 + sqrt(maxf(p0.distance_to(p1), 1e-6))
		var t2 := t1 + sqrt(maxf(p1.distance_to(p2), 1e-6))
		var t3 := t2 + sqrt(maxf(p2.distance_to(p3), 1e-6))
		# un tronçon presque droit (les deux virages de ses bouts sous 3°) n'a pas besoin d'être découpé
		var droit := (p1 - p0).normalized().dot((p2 - p1).normalized()) > 0.9986 and (p2 - p1).normalized().dot((p3 - p2).normalized()) > 0.9986
		var m := ECHANTILLONS_PAR_TRONCON if p1.distance_to(p2) > 0.03 and not droit else 1
		for j in range(m):
			var t := lerpf(t1, t2, float(j) / m)
			var a1 := p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
			var a2 := p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
			var a3 := p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
			var b1 := a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
			var b2 := a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
			sortie.append(b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1)))
	sortie.append(points[n - 1])
	return sortie


static func longueur_trajet(t: PackedVector3Array) -> float:
	var l := 0.0
	for k in range(1, t.size()):
		l += t[k - 1].distance_to(t[k])
	return l


## Le faisceau : un fil sans trajet choisi part de sa borne, rejoint l'axe du vaisseau (x = 0, à la hauteur
## « y_axe » : 0, l'axe du repère du plan), le suit et en ressort en face de l'autre borne. Deux bornes proches : tout droit, un peu détendu.
## « rang » écarte les fils du faisceau les uns des autres.
static func trajet_faisceau(a: Vector3, b: Vector3, y_axe: float, rang: int) -> PackedVector3Array:
	var pts := PackedVector3Array([a])
	var d := a.distance_to(b)
	var ecart := Vector3(cos(rang * 2.4), sin(rang * 2.4), 0.0) * ECART_FAISCEAU * (1.0 + float(rang % 5))
	if d < 0.8 or (absf(a.x) < 0.3 and absf(b.x) < 0.3 and absf(a.y - b.y) < 0.4 and d < 2.0):
		pts.append((a + b) * 0.5 + Vector3(0.0, -minf(0.04 + 0.03 * d, 0.15), 0.0))   # il pend un peu
	else:
		var axe_a := Vector3(0.0, y_axe, a.z) + ecart
		var axe_b := Vector3(0.0, y_axe, b.z) + ecart
		if a.distance_to(axe_a) > 0.15:
			pts.append(a.lerp(axe_a, 0.85) + ecart)
		if axe_a.distance_to(axe_b) > 0.3:
			pts.append(axe_a)
			pts.append(axe_b)
		if b.distance_to(axe_b) > 0.15:
			pts.append(b.lerp(axe_b, 0.85) + ecart)
	pts.append(b)
	return pts


## Chaque fil (dont les deux bouts existent) devient une pièce « fil » qui pèse, le long de son vrai trajet.
## Structure illisible : erreur ; bout introuvable : le fil est seulement ignoré (fils_ignores).
func _aplatir_fils() -> void:
	fils_lus = []
	fils_ignores = []
	var c = donnees.get("circuits", null)
	if c == null:
		return
	if not c is Dictionary or not (c as Dictionary).get("fils", []) is Array:
		erreurs.append("section « circuits » illisible")
		return
	var y_axe := 0.0   # l'axe du vaisseau (repère du plan : il passe par le cockpit) ; il ne bouge pas quand on pose une pièce
	var vus := {}
	var rang := 0
	var ports_pris := {}
	for f in fils():
		if not f is Dictionary or not f.has("id") or not f.has("de") or not f.has("vers"):
			erreurs.append("circuits : un fil sans « id », « de » ou « vers »")
			continue
		var id := String(f["id"])
		if vus.has(id):
			erreurs.append("circuits : fil « %s » en double" % id)
			continue
		vus[id] = true
		var de := String(f["de"])
		var vers := String(f["vers"])
		var td := type_electrique(de)
		var tv := type_electrique(vers)
		if td == "" or tv == "":
			fils_ignores.append({"id": id, "de": de, "vers": vers, "raison": "il %s « %s », qui n'est plus un appareil électrique du vaisseau"
				% ["part de" if td == "" else "va vers", de if td == "" else vers]})
			continue
		var office := bornes_d_office(td, tv)
		var bd := String(f.get("borne_de", office[0] if not office.is_empty() else ""))
		var bv := String(f.get("borne_vers", office[1] if not office.is_empty() else ""))
		if not (BORNES[td] as Array).has(bd) or not (BORNES[tv] as Array).has(bv) or not bornes_compatibles(bd, bv):
			fils_ignores.append({"id": id, "de": de, "vers": vers, "raison": "ses bornes (%s → %s) ne vont pas ensemble" % [bd, bv]})
			continue
		var genre := genre_fil(bd, bv)
		var section := float(f.get("section_mm2", SECTION_DONNEES if genre == "donnees" else SECTION_COURANT))
		section = clampf(section, 0.05, 50.0)
		# (09/12) chaque fil se branche sur une prise de l'appareil ; un ordinateur répartit ses câbles sur ses ports
		var cle_de := de + "|" + bd
		var cle_vers := vers + "|" + bv
		var pd := _prise(de, bd, int(ports_pris.get(cle_de, 0)))
		var pv := _prise(vers, bv, int(ports_pris.get(cle_vers, 0)))
		ports_pris[cle_de] = int(ports_pris.get(cle_de, 0)) + 1
		ports_pris[cle_vers] = int(ports_pris.get(cle_vers, 0)) + 1
		var a: Vector3 = pd["pos"] if not pd.is_empty() else point_borne(de, bd)
		var b: Vector3 = pv["pos"] if not pv.is_empty() else point_borne(vers, bv)
		# il sort de sa prise tout droit sur quelques centimètres, comme un vrai connecteur
		var a2 := a + (pd["dir"] as Vector3) * SORTIE_PRISE if not pd.is_empty() else a
		var b2 := b + (pv["dir"] as Vector3) * SORTIE_PRISE if not pv.is_empty() else b
		var pts := PackedVector3Array()
		var choisis = f.get("points", [])
		if choisis is Array and not (choisis as Array).is_empty():
			pts.append(a2)
			for x in choisis:
				var v = _point_du_trajet(x)
				if v != null:
					pts.append(v)
			pts.append(b2)
		else:
			pts = trajet_faisceau(a2, b2, y_axe, rang)
			rang += 1
		if a2 != a:
			pts.insert(0, a)
		if b2 != b:
			pts.append(b)
		var trajet := trajet_lisse(pts)
		var longueur := maxf(longueur_trajet(trajet), 0.01)
		var lu := {"id": id, "de": de, "vers": vers, "type_de": td, "type_vers": tv, "borne_de": bd, "borne_vers": bv,
			"genre": genre, "section_mm2": section, "fusible_a": maxf(float(f.get("fusible_a", 0.0)), 0.0),
			"couleur": String(f.get("couleur", _couleur_d_office(td, bd, genre))), "trajet": trajet, "points": pts,
			"longueur": longueur, "diametre": diametre_fil(section), "auto": not (choisis is Array and not (choisis as Array).is_empty())}
		fils_lus.append(lu)
		var q := {"id": "circuits/" + id, "type": "fil", "fil": id, "trajet": trajet, "depart": a, "arrivee": b,
			"masse_kg": kg_par_m(section) * longueur, "point": trajet[trajet.size() / 2],
			"nom": "fil « %s »" % id, "articulation": ""}
		q["masse_calculee"] = Catalogue.masse_piece(q)
		q["base"] = Basis.IDENTITY
		pieces.append(q)
	_masse_cache = null


static func _couleur_d_office(type_de: String, borne_de: String, genre: String) -> String:
	if genre == "donnees":
		return "bleu"
	if type_de == "batterie":
		return "rouge"
	if type_de == "capteur":
		return "jaune"
	return "blanc"


## Un point de trajet écrit dans le plan : [x, y, z] ou {"p": [x, y, z], …}.
static func _point_du_trajet(x) -> Variant:
	var v = x.get("p", null) if x is Dictionary else x
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	if v is Vector3:
		return v
	return null


# =====================================================================
# PIÈCES MOBILES : OÙ EN EST CHAQUE ARTICULATION (étape 7)
# =====================================================================
const PROFONDEUR_CHAINE := 16   # articulations portées l'une par l'autre, au plus


## Valeurs des commandes dans la pose de référence du plan : {ailes, train, vertical}.
func valeurs_reference() -> Dictionary:
	var d := {}
	for c in Catalogue.COMMANDES:
		d[c] = valeur_reference(c)
	return d


## Déplacement d'UNE articulation (sans celle qui la porte), de la pose où ses pièces sont écrites à la pose
## où la commande vaut c (repère du vaisseau, pose d'écriture de l'articulation qui la porte). La tuyère est
## comptée d'un seul bloc (ses anneaux : vaisseau_physique.gd).
static func transformation_locale(a: Dictionary, c: float) -> Transform3D:
	var p := progression(a, c)
	match String(a.get("type", "")):
		"charniere":
			var angle := lerpf(float(a["angle_0_deg"]), float(a["angle_1_deg"]), p) - float(a.get("angle_ref", 0.0))
			if angle == 0.0:
				return Transform3D.IDENTITY
			var rot := Basis(a["axe"], deg_to_rad(angle))
			var pt: Vector3 = a["point"]
			return Transform3D(rot, pt - rot * pt)
		"tuyere_anneaux":
			var angle2 := float(a["angle_1_deg"]) * (p - float(a.get("progression_ref", 0.0)))
			if angle2 == 0.0:
				return Transform3D.IDENTITY
			var rot2 := Basis(a["axe"], deg_to_rad(angle2))
			var pv: Vector3 = a["pivot"]
			return Transform3D(rot2, pv - rot2 * pv)
		"verin":
			var k := p - float(a.get("progression_ref", 0.0))
			if k == 0.0:
				return Transform3D.IDENTITY
			return Transform3D(Basis.IDENTITY, (a["course"] as Vector3) * k)
	return Transform3D.IDENTITY


## Déplacement complet d'une articulation (elle, puis celles qui la portent) pour ces valeurs des commandes
## ({ailes, train, vertical}) : une pièce posée dessus, écrite en r dans le plan, est en
## transformation(…) × r. Identité pour "" (pièce fixe). anneau ≥ 0 (tuyère) : le déplacement de cet anneau
## (chacun tourne d'une part de l'angle par rapport au précédent), au lieu de la tuyère d'un seul bloc.
static func transformation(arts: Dictionary, id: String, valeurs: Dictionary, anneau := -1) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n := 0
	while id != "" and arts.has(id) and n < PROFONDEUR_CHAINE:
		var a: Dictionary = arts[id]
		var c := float(valeurs.get(String(a.get("commande", "")), 0.0))
		if n == 0 and anneau >= 0 and String(a.get("type", "")) == "tuyere_anneaux":
			xf = transformation_anneau(a, c, anneau) * xf
		else:
			xf = transformation_locale(a, c) * xf
		id = String(a.get("porte_par", ""))
		n += 1
	return xf


## Tuyère à anneaux : l'anneau (0 = celui du pivot) où se trouve un point de la tuyère écrite droite.
static func anneau_de(a: Dictionary, point: Vector3) -> int:
	var anneaux: Array = a.get("anneaux_m", [])
	if anneaux.is_empty():
		return 0
	var s := (point - (a["pivot"] as Vector3)).dot(a.get("direction", Vector3.BACK))
	var fin := 0.0
	for k in anneaux.size():
		fin += float(anneaux[k])
		if s < fin:
			return k
	return anneaux.size() - 1


## Tuyère à anneaux : déplacement de l'anneau k quand la commande vaut c. Comme le moteur au bout de la
## tuyère (vaisseau_physique.gd, _placer_propulseurs) : l'anneau k tourne de (k + 1) parts de l'angle, au bout
## des anneaux qui le précèdent.
static func transformation_anneau(a: Dictionary, c: float, k: int) -> Transform3D:
	var xf := _anneau_droit(a, float(a["angle_1_deg"]) * progression(a, c), k)
	var p_ref := float(a.get("progression_ref", 0.0))
	if p_ref != 0.0:
		xf = xf * _anneau_droit(a, float(a["angle_1_deg"]) * p_ref, k).affine_inverse()
	return xf


static func _anneau_droit(a: Dictionary, angle_deg: float, k: int) -> Transform3D:
	if angle_deg == 0.0:
		return Transform3D.IDENTITY
	var anneaux: Array = a.get("anneaux_m", [1.0])
	var part := deg_to_rad(angle_deg) / maxi(anneaux.size(), 1)
	var axe: Vector3 = a["axe"]
	var u: Vector3 = a.get("direction", Vector3.BACK)
	var debut: Vector3 = a["pivot"]   # début de l'anneau k, déplacé
	var debut_droit: Vector3 = a["pivot"]   # le même, tuyère droite
	for j in mini(k, anneaux.size()):
		debut += Basis(axe, part * (j + 1)) * (u * float(anneaux[j]))
		debut_droit += u * float(anneaux[j])
	var rot := Basis(axe, part * (k + 1))
	return Transform3D(rot, debut - rot * debut_droit)


## Les articulations d'une chaîne, de celle-ci à la première (celle qui porte toutes les autres).
static func chaine(arts: Dictionary, id: String) -> Array:
	var sortie := []
	while id != "" and arts.has(id) and sortie.size() < PROFONDEUR_CHAINE:
		sortie.append(id)
		id = String((arts[id] as Dictionary).get("porte_par", ""))
	return sortie


# =====================================================================
# MASSE, CENTRE DE GRAVITÉ, INERTIE
# =====================================================================
## Calculés à partir des pièces, en double précision, dans la pose de référence du plan.
## Renvoie {masse (kg), centre (Vector3), inertie (Basis 3×3 autour du centre de gravité, kg·m²),
## inertie_liste ([Ixx, Iyy, Izz, Ixy, Ixz, Iyz]), masse_par_matiere ({matière: kg}), pieces_pesantes}.
func proprietes_masse(liste := []) -> Dictionary:
	if liste.is_empty():
		if _masse_cache != null:
			return _masse_cache
		_masse_cache = _calculer_masse(pieces)
		return _masse_cache
	return _calculer_masse(liste)


func _calculer_masse(liste: Array) -> Dictionary:
	var m := 0.0
	var s := [0.0, 0.0, 0.0]
	var par_matiere := {}
	var n := 0
	for p in liste:
		var mp: Dictionary = p["masse_calculee"]
		var mi: float = mp["masse"]
		if mi <= 0.0:
			continue
		n += 1
		var c: Vector3 = mp["centre"]
		m += mi
		s[0] += mi * c.x
		s[1] += mi * c.y
		s[2] += mi * c.z
		var mat := String(p.get("matiere", "")) if p.get("matiere", null) != null else ""
		if mat == "":
			mat = "équipements"
		par_matiere[mat] = float(par_matiere.get(mat, 0.0)) + mi
	if m <= 0.0:
		return {"masse": 0.0, "centre": Vector3.ZERO, "inertie": Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO),
			"inertie_liste": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "masse_par_matiere": {}, "pieces_pesantes": 0}
	var g := [s[0] / m, s[1] / m, s[2] / m]
	var i6 := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]   # xx, yy, zz, xy, xz, yz
	for p in liste:
		var mp: Dictionary = p["masse_calculee"]
		var mi: float = mp["masse"]
		if mi <= 0.0:
			continue
		var c: Vector3 = mp["centre"]
		var dx: float = c.x - g[0]
		var dy: float = c.y - g[1]
		var dz: float = c.z - g[2]
		var propre: Array = mp["inertie"]
		# Huygens : I = I_propre + m · (d² · 1 − d · dᵀ)
		i6[0] += float(propre[0]) + mi * (dy * dy + dz * dz)
		i6[1] += float(propre[1]) + mi * (dx * dx + dz * dz)
		i6[2] += float(propre[2]) + mi * (dx * dx + dy * dy)
		i6[3] += float(propre[3]) - mi * dx * dy
		i6[4] += float(propre[4]) - mi * dx * dz
		i6[5] += float(propre[5]) - mi * dy * dz
	return {"masse": m, "centre": Vector3(g[0], g[1], g[2]), "inertie": Catalogue.vers_basis(i6), "inertie_liste": i6,
		"masse_par_matiere": par_matiere, "pieces_pesantes": n}


static func _lire(chemin_fichier: String) -> String:
	if _textes.has(chemin_fichier):
		return _textes[chemin_fichier]
	if not FileAccess.file_exists(chemin_fichier):
		return ""
	var texte := FileAccess.get_file_as_string(chemin_fichier)
	_textes[chemin_fichier] = texte
	return texte
