extends RefCounted
## Atelier, étape 3 : l'ÉDITION du plan d'un vaisseau. Tout ce qu'on fait dans l'atelier passe par ici :
## poser une pièce toute faite, la déplacer, la régler, la supprimer (et enlever des pièces ou des modules
## du chasseur), annuler et refaire, renommer, enregistrer.
##
## On travaille sur une copie du plan (donnees, le texte du fichier) ; après chaque changement, le plan est
## relu (plan()) et l'atelier refait la physique, le dessin et le tableau ingénieur avec le même code que le
## jeu. Rien n'est écrit sur le disque avant « Enregistrer » (ou la sauvegarde automatique, ou « Lancer »).
##
## Symétrie : une pièce posée en symétrie a une jumelle, de l'autre côté du plan gauche-droite du vaisseau
## (x = 0). Les deux sont liées (« symetrique ») : déplacer, régler ou supprimer l'une fait pareil pour l'autre.
## Positions et orientations : repère du plan, dans sa pose de référence (ailes ouvertes, train rentré).
##
## Étape 6 : l'ARMATURE (scripts/atelier/armature.gd). On trace des poutres d'un point à un autre (un
## connecteur se fabrique à chaque bout ; finir sur une poutre la coupe et fait un connecteur en T), on
## remplit une zone fermée par 3 ou 4 poutres d'un panneau, on déplace un connecteur (ses poutres et ses
## panneaux suivent). En symétrie, tout a sa jumelle de l'autre côté. Enlever un connecteur enlève ses
## poutres ; enlever une poutre enlève les panneaux qu'elle bordait.
##
## Étape 8 : la VIE À BORD (section « vie » du plan) : pression de la cabine, recycleur, volumes fermés de
## l'armature pressurisés ou non (scripts/physique/vie_a_bord.gd).
##
## Étape 9 : l'ÉLECTRONIQUE (section « circuits » du plan : scripts/physique/circuits.gd). On pose des
## boutons, des leviers et des voyants (sans jumelle : ce sont des commandes) ; chacun reçoit une touche du
## clavier libre ; on tire des FILS d'un bouton (ou d'un levier) vers un moteur, un propulseur ou un voyant.
## En symétrie, un fil vers une pièce qui a une jumelle va aussi vers la jumelle (le bouton fait pousser la
## paire). Enlever une pièce enlève les fils qui y arrivent ou qui en partent.

signal change

const Plan = preload("res://scripts/atelier/plan.gd")
const Catalogue = preload("res://scripts/atelier/catalogue.gd")
const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const VieABord = preload("res://scripts/physique/vie_a_bord.gd")
const Commandes = preload("res://scripts/commandes.gd")
const Capteurs = preload("res://scripts/physique/capteurs.gd")
const Cockpits = preload("res://scripts/atelier/cockpits.gd")

const DOSSIER := "user://vaisseaux/"
const HISTOIRE_MAX := 80                          # nombre de retours en arrière possibles
const MIROIR := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))   # gauche ↔ droite (x → −x)
const SUR_L_AXE := 0.05                           # m : une pièce posée à moins de 5 cm du milieu n'a pas de jumelle
## Modules qu'on ne peut pas enlever : le jeu en a besoin (le pilote est dans le cockpit).
const MODULES_INDISPENSABLES := ["cockpit"]

var donnees := {}
var chemin := ""          # fichier où le vaisseau est enregistré (user://vaisseaux/…) ; "" = pas encore
var source := ""          # fichier d'où il a été ouvert
var modifie := false      # changé depuis le dernier enregistrement
var _passe: Array = []    # états d'avant (pour annuler)
var _futur: Array = []    # états annulés (pour refaire)
var _plan = null          # le plan relu (gardé jusqu'au prochain changement)
var _nom_source := ""     # nom du vaisseau ouvert (celui du jeu ne s'écrase pas : la copie s'appelle « … modifié »)


func _init(d: Dictionary = {}, chemin_source := "") -> void:
	donnees = d.duplicate(true)
	source = chemin_source
	chemin = chemin_source if chemin_source.begins_with(DOSSIER) else ""
	if not donnees.has("pieces"):
		donnees["pieces"] = []
	_nom_source = nom()
	# 09/12/2026 : un vaisseau d'avant la version 6 reçoit son câblage d'office (scripts/atelier/cablage.gd)
	if int(donnees.get("version", 6)) < 6 and donnees.has("format"):
		var p0 = Plan.new()
		p0.lire_dictionnaire(donnees)
		if p0.valide():
			load("res://scripts/atelier/cablage.gd").mettre_a_jour(donnees, p0)
	# les pièces toutes faites sont refabriquées à partir de leurs réglages (si le catalogue a changé)
	for e in donnees["pieces"]:
		if e is Dictionary and e.has("modele") and Pieces.existe(String(e["modele"])):
			e["reglages"] = Pieces.reglages_complets(String(e["modele"]), e.get("reglages", {}))
			Pieces.remplir(e, String(e["modele"]), e["reglages"])
	if Armature.a_armature(donnees):
		Armature.refaire(donnees)


## Le plan relu à partir du texte actuel (scripts/atelier/plan.gd).
func plan():
	if _plan == null:
		_plan = Plan.new()
		_plan.lire_dictionnaire(donnees.duplicate(true))
		_plan.chemin = chemin if chemin != "" else source
	return _plan


func nom() -> String:
	return String(donnees.get("nom", "Vaisseau"))


# =====================================================================
# HISTOIRE : annuler / refaire
# =====================================================================
func _avant() -> void:
	_passe.append(donnees.duplicate(true))
	if _passe.size() > HISTOIRE_MAX:
		_passe.pop_front()
	_futur.clear()


func _apres() -> void:
	# le vaisseau du jeu (res://) ne peut pas être écrit : ses changements deviennent un vaisseau à toi
	if chemin == "" and source.begins_with("res://") and nom() == _nom_source:
		donnees["nom"] = _nom_source + " modifié"
	modifie = true
	_plan = null
	change.emit()


func peut_annuler() -> bool:
	return not _passe.is_empty()


func peut_refaire() -> bool:
	return not _futur.is_empty()


func annuler() -> bool:
	if _passe.is_empty():
		return false
	_futur.append(donnees)
	donnees = _passe.pop_back()
	_apres()
	return true


func refaire() -> bool:
	if _futur.is_empty():
		return false
	_passe.append(donnees)
	donnees = _futur.pop_back()
	_apres()
	return true


# =====================================================================
# LES PIÈCES DU PLAN (premier niveau)
# =====================================================================
func pieces_racine() -> Array:
	return donnees["pieces"]


## La pièce de premier niveau qui a cet id (vide si aucune).
func element(id: String) -> Dictionary:
	for e in donnees["pieces"]:
		if e is Dictionary and String(e.get("id", "")) == id:
			return e
	return {}


func est_ajout(id: String) -> bool:
	var e := element(id)
	return not e.is_empty() and e.has("modele")


## Les pièces toutes faites posées (ensembles avec un modèle, sans l'armature), dans l'ordre du plan.
func ajouts() -> Array:
	return (donnees["pieces"] as Array).filter(func(e): return e is Dictionary and e.has("modele") and not Armature.est(e))


## L'armature (connecteurs, poutres, panneaux), dans l'ordre du plan ; modele : seulement ceux-là.
func armature(modele := "") -> Array:
	return (donnees["pieces"] as Array).filter(func(e): return Armature.est(e) and (modele == "" or String(e["modele"]) == modele))


## Les modules du chasseur : {clé: {"nom": …, "ids": [pièces de premier niveau]}} (dans l'ordre du plan).
func modules() -> Dictionary:
	var noms: Dictionary = donnees.get("modules", {})
	var d := {}
	for e in donnees["pieces"]:
		if not e is Dictionary or e.has("modele") or not e.has("module"):
			continue
		var m := String(e["module"])
		if not d.has(m):
			d[m] = {"nom": String(noms.get(m, m)), "ids": []}
		(d[m]["ids"] as Array).append(String(e["id"]))
	return d


func nom_module(cle: String) -> String:
	return String((donnees.get("modules", {}) as Dictionary).get(cle, cle))


# =====================================================================
# PLACE ET ORIENTATION D'UNE PIÈCE TOUTE FAITE
# =====================================================================
## Transformation d'un ensemble (repère du plan) : position, rotation, miroir.
static func xf_de(e: Dictionary) -> Transform3D:
	var b := Catalogue.rotation(e.get("rotation_deg", [0.0, 0.0, 0.0]))
	if bool(e.get("miroir_x", false)):
		b = b * MIROIR
	return Transform3D(b, Catalogue.vecteur(e.get("position", [0.0, 0.0, 0.0])))


## Écrit une transformation dans un ensemble (une orientation « en miroir » devient rotation + miroir_x).
static func ecrire_xf(e: Dictionary, xf: Transform3D) -> void:
	var b := xf.basis.orthonormalized()
	var miroir := b.determinant() < 0.0
	if miroir:
		b = b * MIROIR
	var eu := b.get_euler()
	e["position"] = [snappedf(xf.origin.x, 0.0001), snappedf(xf.origin.y, 0.0001), snappedf(xf.origin.z, 0.0001)]
	e["rotation_deg"] = [snappedf(rad_to_deg(eu.x), 0.001), snappedf(rad_to_deg(eu.y), 0.001), snappedf(rad_to_deg(eu.z), 0.001)]
	for i in 3:
		if absf(float(e["rotation_deg"][i])) < 0.0005:
			e["rotation_deg"][i] = 0.0
	if miroir:
		e["miroir_x"] = true
	else:
		e.erase("miroir_x")


## La même place, de l'autre côté (gauche ↔ droite).
static func miroir(xf: Transform3D) -> Transform3D:
	return Transform3D(MIROIR * xf.basis, MIROIR * xf.origin)


## Le nom de la pièce (ou de l'articulation) qui est de l'autre côté : « Aile_haut_gauche » ↔
## « Aile_haut_droit », « Aileron_g » ↔ « Aileron_d ». Pour une pièce toute faite : sa jumelle. S'il n'y
## en a pas (pièce du milieu, comme le fuselage), le même nom.
func nom_miroir(id: String) -> String:
	if id == "":
		return ""
	var e := element(id)
	if not e.is_empty() and e.has("symetrique") and not element(String(e["symetrique"])).is_empty():
		return String(e["symetrique"])
	var candidats := []
	for paire in [["gauche", "droite"], ["gauche", "droit"]]:
		if id.contains(paire[0]):
			candidats.append(id.replace(paire[0], paire[1]))
		if id.contains(paire[1]):
			candidats.append(id.replace(paire[1], paire[0]))
	if id.ends_with("_g"):
		candidats.append(id.trim_suffix("_g") + "_d")
	if id.ends_with("_d"):
		candidats.append(id.trim_suffix("_d") + "_g")
	var p = plan()
	for c in candidats:
		if not element(c).is_empty() or p.articulations.has(c) or _a_piece(p, c):
			return c
	# étape 7 : partie d'une pièce posée (« charniere_1/mouvement ») : la même partie de sa jumelle
	var i := id.rfind("/")
	if i > 0:
		var base := id.substr(0, i)
		var m := nom_miroir(base)
		if m != base:
			return m + id.substr(i)
	return id


static func _a_piece(p, id: String) -> bool:
	for q in p.pieces:
		if q["id"] == id:
			return true
	return false


func _numero_libre(prefixe: String) -> int:
	var n := 1
	var pris := {}
	for e in donnees["pieces"]:
		if e is Dictionary:
			pris[String(e.get("id", ""))] = true
	while pris.has("%s_%d" % [prefixe, n]):
		n += 1
	return n


# =====================================================================
# OPÉRATIONS (chacune peut être annulée)
# =====================================================================
## Pose une pièce toute faite. xf : sa place (repère du plan) ; fixe_a : la pièce sur laquelle elle est
## posée ; articulation : la pièce mobile qu'elle suit (aile…) ; symetrie : poser aussi sa jumelle de
## l'autre côté. Renvoie les ids des pièces posées.
func ajouter(modele: String, reglages: Dictionary, xf: Transform3D, fixe_a := "", articulation := "", symetrie := false) -> Array:
	if not Pieces.existe(modele):
		return []
	_avant()
	var r := Pieces.reglages_complets(modele, reglages)
	# étape 9 : un bouton (un levier) reçoit une touche libre ; il n'a pas de jumelle
	var donnees_ici := []
	for cle in Pieces.cles_touches(modele):
		if String(r[cle]) == "":
			r[cle] = touche_libre(donnees_ici)   # (un levier : deux touches différentes)
		donnees_ici.append(String(r[cle]))
	var jumelle := symetrie and absf(xf.origin.x) > SUR_L_AXE and not Pieces.electronique(modele)
	var n := _numero_libre(modele)
	var id := "%s_%d" % [modele, n]
	var e := _nouvel_ensemble(id, modele, r, xf, fixe_a, articulation)
	e["nom"] = _nom_ajout(modele, n, xf.origin.x if jumelle else 0.0)
	pieces_racine().append(e)
	var ids := [id]
	if jumelle:
		var id2 := "%s_%d" % [modele, _numero_libre(modele)]
		var e2 := _nouvel_ensemble(id2, modele, r, miroir(xf), nom_miroir(fixe_a), nom_miroir(articulation))
		e2["nom"] = _nom_ajout(modele, n, -xf.origin.x)
		e["symetrique"] = id2
		e2["symetrique"] = id
		pieces_racine().append(e2)
		ids.append(id2)
	_apres()
	return ids


func _nouvel_ensemble(id: String, modele: String, r: Dictionary, xf: Transform3D, fixe_a: String, articulation: String) -> Dictionary:
	var e := {"id": id, "type": "ensemble", "modele": modele, "nom": Pieces.nom(modele), "reglages": r.duplicate()}
	ecrire_xf(e, xf)
	if fixe_a != "":
		e["fixe_a"] = fixe_a
	if articulation != "":
		e["articulation"] = articulation
	Pieces.remplir(e, modele, r)
	return e


static func _nom_ajout(modele: String, n: int, x: float) -> String:
	var cote := ""
	if x < -SUR_L_AXE:
		cote = " gauche"
	elif x > SUR_L_AXE:
		cote = " droite"
	return "%s %d%s" % [Pieces.nom(modele), n, cote]


## Déplace (et tourne) une pièce toute faite ; sa jumelle suit, de l'autre côté.
func placer(id: String, xf: Transform3D, fixe_a := "", articulation := "") -> void:
	var e := element(id)
	if e.is_empty() or not e.has("modele") or Armature.est(e):
		return   # (l'armature se déplace par ses connecteurs : deplacer_noeud)
	_avant()
	_poser(e, xf, fixe_a, articulation)
	var j := element(String(e.get("symetrique", "")))
	if not j.is_empty():
		_poser(j, miroir(xf), nom_miroir(fixe_a), nom_miroir(articulation))
	_apres()


func _poser(e: Dictionary, xf: Transform3D, fixe_a: String, articulation: String) -> void:
	ecrire_xf(e, xf)
	if fixe_a != "":
		e["fixe_a"] = fixe_a
	else:
		e.erase("fixe_a")
	if articulation != "":
		e["articulation"] = articulation
	else:
		e.erase("articulation")


## Change la place sans changer la fixation (réglage à la main des coordonnées dans la fiche).
func deplacer_a_la_main(id: String, xf: Transform3D) -> void:
	var e := element(id)
	if e.is_empty():
		return
	placer(id, xf, String(e.get("fixe_a", "")), String(e.get("articulation", "")))


## Change un réglage (poussée, dimension, matière…) ; la jumelle prend le même.
func regler(id: String, cle: String, valeur) -> void:
	var e := element(id)
	if e.is_empty() or not e.has("modele"):
		return
	if Armature.est(e):
		regler_armature([id], {cle: valeur})
		return
	var modele := String(e["modele"])
	var r: Dictionary = (e.get("reglages", {}) as Dictionary).duplicate()
	r[cle] = valeur
	r = Pieces.reglages_complets(modele, r)
	if r == e.get("reglages", {}):
		return
	if Pieces.cles_touches(modele).has(cle) and String(r[cle]) != "" and not touche_permise(String(r[cle]), id, cle).is_empty():
		return   # étape 9 : touche déjà prise (l'atelier explique pourquoi avant de demander)
	_avant()
	for x in [e, element(String(e.get("symetrique", "")))]:
		if (x as Dictionary).is_empty():
			continue
		x["reglages"] = r.duplicate()
		Pieces.remplir(x, modele, r)
	_apres()


## Supprime des pièces de premier niveau (une pièce toute faite part avec sa jumelle) ou des modules entiers
## du chasseur (« module:clé »). Les pièces qui étaient posées dessus restent (elles ne touchent plus rien).
func supprimer(ids: Array) -> int:
	var a_enlever := {}
	var mods := modules()
	for id in ids:
		var s := String(id)
		if s.begins_with("module:"):
			if MODULES_INDISPENSABLES.has(s.trim_prefix("module:")):
				continue
			for i in mods.get(s.trim_prefix("module:"), {}).get("ids", []):
				a_enlever[i] = true
			continue
		var e := element(s)
		if e.is_empty() or MODULES_INDISPENSABLES.has(String(e.get("module", ""))):
			continue
		a_enlever[s] = true
		if e.has("symetrique"):
			a_enlever[String(e["symetrique"])] = true
	_cascade_armature(a_enlever)
	if a_enlever.is_empty():
		return 0
	_avant()
	var reste := []
	for e in donnees["pieces"]:
		if e is Dictionary and a_enlever.has(String(e.get("id", ""))):
			continue
		reste.append(e)
	donnees["pieces"] = reste
	# étape 9 : les fils qui partaient de ces pièces ou y arrivaient partent avec elles
	_garder_fils(func(f): return not a_enlever.has(String(f.get("de", ""))) and not a_enlever.has(String(f.get("vers", ""))))
	# une jumelle dont l'autre a disparu devient une pièce seule
	for e in reste:
		if e is Dictionary and e.has("symetrique") and a_enlever.has(String(e["symetrique"])):
			e.erase("symetrique")
		# étape 7 : posée sur une pièce mobile enlevée (« charniere_1/mouvement ») : elle ne bouge plus
		if e is Dictionary and e.has("articulation"):
			var art := String(e["articulation"])
			var k := art.rfind("/")
			if k > 0 and a_enlever.has(art.substr(0, k)):
				e.erase("articulation")
	if Armature.a_armature(donnees):
		Armature.refaire(donnees)   # les connecteurs qui n'ont plus de poutre partent aussi
	_apres()
	return a_enlever.size()


## Étape 7 : durée (s) d'un mouvement complet d'une commande (ailes, train, vol vertical), dans le plan.
func regler_duree_commande(c: String, s: float) -> void:
	if not Catalogue.COMMANDES.has(c):
		return
	s = clampf(s, 0.2, 30.0)
	var cmds: Dictionary = donnees.get("commandes", {})
	var d: Dictionary = cmds.get(c, {})
	if is_equal_approx(float(d.get("duree_s", -1.0)), s):
		return
	_avant()
	if not donnees.has("commandes"):
		donnees["commandes"] = {}
	if not (donnees["commandes"] as Dictionary).has(c):
		donnees["commandes"][c] = {"nom": String(Catalogue.COMMANDES[c]["nom"])}
	donnees["commandes"][c]["duree_s"] = snappedf(s, 0.1)
	_apres()


# =====================================================================
# ÉTAPE 8 : LA VIE À BORD
# =====================================================================
## La section « vie » du plan (un vaisseau enregistré avant l'étape 8 reçoit celle du chasseur).
func _section_vie() -> Dictionary:
	if not donnees.get("vie", null) is Dictionary:
		donnees["vie"] = VieABord.section(plan()).duplicate(true)
	return donnees["vie"]


## « pression_kpa » (de 20 à 110) ou « recycleur » (vrai / faux).
func regler_vie(cle: String, valeur) -> void:
	var nouvelle = null
	if cle == "pression_kpa":
		nouvelle = snappedf(clampf(float(valeur), VieABord.PRESSION_MIN_KPA, VieABord.PRESSION_MAX_KPA), 0.001)
	elif cle == "recycleur":
		nouvelle = bool(valeur)
	else:
		return
	var avant = (donnees.get("vie", {}) as Dictionary).get(cle, null) if donnees.get("vie", null) is Dictionary else null
	if avant != null and (is_equal_approx(float(avant), float(nouvelle)) if cle == "pression_kpa" else bool(avant) == nouvelle):
		return
	_avant()
	_section_vie()[cle] = nouvelle
	_apres()


## Pressurise (ou non) un volume fermé de l'armature, donné par ses panneaux.
func pressuriser(panneaux: Array, oui: bool) -> void:
	if panneaux.is_empty():
		return
	_avant()
	var vie := _section_vie()
	var soutes: Array = (vie.get("soutes", []) as Array).duplicate()
	for id in panneaux:
		soutes.erase(String(id))
	if oui:
		for id in panneaux:
			soutes.append(String(id))
	vie["soutes"] = soutes
	_apres()


## Délie une pièce de sa jumelle (elles deviennent deux pièces indépendantes).
func separer_symetrie(id: String) -> void:
	var e := element(id)
	if e.is_empty() or not e.has("symetrique"):
		return
	_avant()
	var j := element(String(e["symetrique"]))
	e.erase("symetrique")
	if not j.is_empty():
		j.erase("symetrique")
	_apres()


# =====================================================================
# L'ÉLECTRONIQUE : touches, fils (étape 9)
# =====================================================================
## Les touches proposées d'office aux boutons et aux leviers, dans l'ordre : toutes les lettres et les
## chiffres servent déjà au pilotage (scripts/commandes.gd). Le pavé numérique d'abord, puis F5 à F12, puis
## les touches de déplacement du texte. On peut toujours en choisir une autre dans la fiche.
const TOUCHES_LIBRES := [KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6, KEY_KP_7, KEY_KP_8, KEY_KP_9,
	KEY_KP_0, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_KP_MULTIPLY, KEY_KP_DIVIDE, KEY_KP_PERIOD, KEY_KP_ENTER,
	KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12,
	KEY_INSERT, KEY_HOME, KEY_END, KEY_PAGEUP, KEY_PAGEDOWN]
## Touches que le jeu garde pour lui (Échap : quitter, Ctrl : souris…).
const TOUCHES_GARDEES := [KEY_ESCAPE]

var _commandes_jeu = null   # les touches du pilotage (scripts/commandes.gd), lues une fois


## Les touches du jeu (pilotage) : code → titre de l'action.
func touches_du_jeu() -> Dictionary:
	if _commandes_jeu == null:
		_commandes_jeu = Commandes.new()
		_commandes_jeu.charger()
	var d := {}
	for nom_action in _commandes_jeu.liaisons:
		var code := String(_commandes_jeu.liaisons[nom_action]["clavier"])
		if code != "":
			d[code] = Commandes.titre(nom_action)
	return d


## Les touches déjà données aux boutons et aux leviers du vaisseau : code → [id, clé du réglage].
func touches_des_circuits() -> Dictionary:
	var d := {}
	for e in donnees["pieces"]:
		if not (e is Dictionary and e.has("modele") and Pieces.electronique(String(e["modele"]))):
			continue
		for cle in Pieces.cles_touches(String(e["modele"])):
			var code := String((e.get("reglages", {}) as Dictionary).get(cle, ""))
			if code != "":
				d[code] = [String(e["id"]), cle]
	return d


## Deux écritures de la même touche (« p:… » sa place, « l:… » ce qui est écrit dessus) : même touche ?
static func meme_touche(a: String, b: String) -> bool:
	if a == b:
		return true
	var ea := Commandes.evenement_depuis_code(a)
	var eb := Commandes.evenement_depuis_code(b)
	if not (ea is InputEventKey and eb is InputEventKey):
		return false
	var ka := ea as InputEventKey
	var kb := eb as InputEventKey
	var la := ka.key_label if ka.key_label != KEY_NONE else ka.physical_keycode
	var lb := kb.key_label if kb.key_label != KEY_NONE else kb.physical_keycode
	return la == lb


## Peut-on donner cette touche à ce réglage (id, cle) ? "" si oui, sinon pourquoi (en français simple).
func touche_permise(code: String, id := "", cle := "") -> String:
	var ev := Commandes.evenement_depuis_code(code)
	if not ev is InputEventKey:
		return "ce n'est pas une touche du clavier"
	var k := ev as InputEventKey
	if TOUCHES_GARDEES.has(k.physical_keycode) or TOUCHES_GARDEES.has(k.key_label):
		return "le jeu garde cette touche pour lui"
	var jeu := touches_du_jeu()
	for c in jeu:
		if meme_touche(String(c), code):
			return "elle sert déjà au pilotage (« %s »)" % String(jeu[c])
	var circ := touches_des_circuits()
	for c in circ:
		if meme_touche(String(c), code) and not (circ[c][0] == id and circ[c][1] == cle):
			var autre := element(String(circ[c][0]))
			return "elle est déjà à « %s »" % String(autre.get("nom", circ[c][0]))
	return ""


## La première touche proposée d'office qui n'est prise par rien ("" s'il n'y en a plus).
func touche_libre(deja_prises := []) -> String:
	for k in TOUCHES_LIBRES:
		var code := "p:%d" % k
		if touche_permise(code).is_empty() and not deja_prises.any(func(x): return meme_touche(String(x), code)):
			return code
	return ""


## Les fils du plan (section « circuits »).
func fils() -> Array:
	var c = donnees.get("circuits", {})
	return (c.get("fils", []) as Array) if c is Dictionary and c.get("fils", []) is Array else []


func fil(id: String) -> Dictionary:
	for f in fils():
		if f is Dictionary and String(f.get("id", "")) == id:
			return f
	return {}


func _garder_fils(garder: Callable) -> void:
	if not donnees.get("circuits", null) is Dictionary:
		return
	donnees["circuits"]["fils"] = fils().filter(garder)
	if (donnees["circuits"]["fils"] as Array).is_empty():
		donnees.erase("circuits")


## Peut-on tirer un fil de « de » vers « vers » ? "" si oui, sinon pourquoi. (Le sens n'a pas d'importance : un fil
## de la batterie vers un bouton se tire aussi en cliquant d'abord le bouton.)
func fil_possible(de: String, vers: String) -> String:
	var p = plan()
	var td: String = p.type_electrique(de)
	var tv: String = p.type_electrique(vers)
	if td == "":
		return "un fil part d'un appareil électrique (batterie, bouton, levier, voyant, capteur, ordinateur, propulseur)"
	if de == vers:
		return "un fil ne revient pas sur lui-même"
	if tv == "":
		return "un fil va vers un appareil électrique (batterie, bouton, levier, voyant, capteur, ordinateur, propulseur, moteur)"
	if Plan.bornes_d_office(td, tv).is_empty() and Plan.bornes_d_office(tv, td).is_empty():
		return "%s et %s ne se relient pas directement (il faut du courant d'une batterie, d'un bouton, d'un levier ou d'une alarme de capteur ; un ordinateur se relie aux capteurs et aux propulseurs)" % [td, tv]
	for f in fils():
		if (String(f.get("de", "")) == de and String(f.get("vers", "")) == vers) or (String(f.get("de", "")) == vers and String(f.get("vers", "")) == de):
			return "ce fil existe déjà"
	return ""


## Tire un fil (et, en symétrie, celui vers la jumelle de la cible). Ses bornes sont prises d'office (Plan.bornes_d_office) ;
## reglages : section_mm2, fusible_a, couleur, borne_de, borne_vers. Renvoie les ids des fils tirés.
func relier(de: String, vers: String, sym := false, reglages := {}) -> Array:
	var paires := [[de, vers]]
	if sym:
		var v2 := nom_miroir(vers)
		if v2 != vers:
			paires.append([de, v2])
	paires = paires.filter(func(pr): return fil_possible(pr[0], pr[1]).is_empty())
	if paires.is_empty():
		return []
	_avant()
	if not donnees.get("circuits", null) is Dictionary:
		donnees["circuits"] = {}
	if not donnees["circuits"].get("fils", null) is Array:
		donnees["circuits"]["fils"] = []
	var ids := []
	for pr in paires:
		var a := String(pr[0])
		var b := String(pr[1])
		var ta: String = plan().type_electrique(a)
		var tb: String = plan().type_electrique(b)
		var bornes := Plan.bornes_d_office(ta, tb)
		if bornes.is_empty():
			var t := a
			a = b
			b = t
			bornes = Plan.bornes_d_office(tb, ta)
			ta = tb
		var n := 1
		var pris := {}
		for f in fils():
			pris[String(f.get("id", ""))] = true
		while pris.has("fil_%d" % n):
			n += 1
		var genre := Plan.genre_fil(String(bornes[0]), String(bornes[1]))
		var f := {"id": "fil_%d" % n, "de": a, "borne_de": String(reglages.get("borne_de", bornes[0])), "vers": b,
			"borne_vers": String(reglages.get("borne_vers", bornes[1])),
			"section_mm2": float(reglages.get("section_mm2", Plan.SECTION_DONNEES if genre == "donnees" else Plan.SECTION_COURANT))}
		var fusible := float(reglages.get("fusible_a", Plan.FUSIBLE_D_OFFICE if ta == "batterie" else 0.0))
		if fusible > 0.0:
			f["fusible_a"] = fusible
		if reglages.has("couleur"):
			f["couleur"] = String(reglages["couleur"])
		(donnees["circuits"]["fils"] as Array).append(f)
		ids.append(f["id"])
	_apres()
	return ids


## Enlève des fils.
func delier(ids: Array) -> int:
	var avant := fils().size()
	var a_enlever := {}
	for i in ids:
		a_enlever[String(i)] = true
	if not fils().any(func(f): return a_enlever.has(String(f.get("id", "")))):
		return 0
	_avant()
	_garder_fils(func(f): return not a_enlever.has(String(f.get("id", ""))))
	_apres()
	return avant - fils().size()


## Règle un fil : « section_mm2 » (une de Plan.SECTIONS), « fusible_a » (0 = aucun, jusqu'à 50 A), « couleur »
## (Plan.COULEURS_FIL), « borne_de », « borne_vers » (une borne de l'appareil qui va avec l'autre bout).
func regler_fil(id: String, cle: String, valeur) -> void:
	var f := fil(id)
	if f.is_empty():
		return
	var nv = null
	match cle:
		"section_mm2":
			nv = float(valeur)
			if not Plan.SECTIONS.has(nv):
				return
		"fusible_a":
			nv = clampf(snappedf(float(valeur), 0.5), 0.0, 50.0)
		"couleur":
			nv = String(valeur)
			if not Plan.COULEURS_FIL.has(nv):
				return
		"borne_de", "borne_vers":
			nv = String(valeur)
			var el := String(f["de"] if cle == "borne_de" else f["vers"])
			var t: String = plan().type_electrique(el)
			if not (Plan.BORNES.get(t, []) as Array).has(nv):
				return
			var autre := String(f.get("borne_vers" if cle == "borne_de" else "borne_de", ""))
			if autre != "" and not Plan.bornes_compatibles(nv, autre):
				return
		_:
			return
	if f.get(cle, null) != null and f[cle] == nv:
		return
	_avant()
	if cle == "fusible_a" and float(nv) <= 0.0:
		fil(id).erase("fusible_a")
	else:
		fil(id)[cle] = nv
	_apres()


## Le trajet d'un fil : ajoute un point de passage (repère du plan ; collé à une paroi ou dans le vaisseau). « apres » :
## sa place dans la liste (−1 : à la fin, juste avant l'arrivée).
func ajouter_point_fil(id: String, p: Vector3, apres := -1) -> void:
	var f := fil(id)
	if f.is_empty():
		return
	_avant()
	var pts: Array = fil(id).get("points", [])
	var x := [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001)]
	if apres < 0 or apres >= pts.size():
		pts.append(x)
	else:
		pts.insert(apres + 1, x)
	fil(id)["points"] = pts
	_apres()


## Enlève le dernier point de passage d'un fil (tous : tout = vrai ; il revient alors dans le faisceau).
func enlever_point_fil(id: String, tout := false) -> void:
	var f := fil(id)
	if f.is_empty() or (f.get("points", []) as Array).is_empty():
		return
	_avant()
	if tout:
		fil(id).erase("points")
	else:
		(fil(id)["points"] as Array).pop_back()
		if (fil(id)["points"] as Array).is_empty():
			fil(id).erase("points")
	_apres()


## Pose la batterie et l'ordinateur de bord s'ils manquent et tire les fils qui manquent (scripts/atelier/cablage.gd).
## Renvoie le nombre de fils tirés.
func cabler_d_office() -> int:
	_avant()
	var n: int = load("res://scripts/atelier/cablage.gd").cabler_d_office(donnees, plan())
	var avant := _passe.size()
	_apres()
	if n == 0 and avant > 0:
		_passe.pop_back()   # rien n'a changé : pas de retour en arrière inutile
	return n


# =====================================================================
# L'ARMATURE : poutres, connecteurs, panneaux (étape 6)
# =====================================================================
## Le connecteur à cette place (à 1 cm près), ou "".
func connecteur_a(p: Vector3, sauf := "") -> String:
	var meilleur := ""
	var d_min := Armature.MEME_POINT
	for e in armature(Armature.CONNECTEUR):
		var d := Armature.position(e).distance_to(p)
		if d <= d_min and String(e["id"]) != sauf:
			d_min = d
			meilleur = String(e["id"])
	return meilleur


## La poutre qui passe à moins de 2 cm de ce point (loin de ses bouts), ou "".
func poutre_par(p: Vector3) -> String:
	var g := Armature.graphe(donnees)
	var meilleur := ""
	var d_min := 0.02
	for id in g["poutres"]:
		var n: Array = g["poutres"][id]["noeuds"]
		var a := Armature.position(g["connecteurs"][String(n[0])])
		var b := Armature.position(g["connecteurs"][String(n[1])])
		var q := Geometry3D.get_closest_point_to_segment(p, a, b)
		if q.distance_to(a) < Armature.LONGUEUR_MIN or q.distance_to(b) < Armature.LONGUEUR_MIN:
			continue
		if q.distance_to(p) <= d_min:
			d_min = q.distance_to(p)
			meilleur = String(id)
	return meilleur


func _nouveau_connecteur(p: Vector3, fixe_a: String, art: String) -> String:
	var n := _numero_libre(Armature.CONNECTEUR)
	var id := "%s_%d" % [Armature.CONNECTEUR, n]
	var e := {"id": id, "type": "ensemble", "modele": Armature.CONNECTEUR, "nom": "Connecteur %d" % n,
		"position": [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)], "rotation_deg": [0.0, 0.0, 0.0],
		"reglages": {}, "pieces": []}
	if fixe_a != "":
		e["fixe_a"] = fixe_a
		if art != "":
			e["articulation_appui"] = art
	pieces_racine().append(e)
	return id


func _nouvelle_poutre(a: String, b: String, r: Dictionary) -> String:
	var n := _numero_libre(Armature.POUTRE)
	var id := "%s_%d" % [Armature.POUTRE, n]
	pieces_racine().append({"id": id, "type": "ensemble", "modele": Armature.POUTRE, "nom": "Poutre %d" % n,
		"noeuds": [a, b], "reglages": Armature.reglages_complets(Armature.POUTRE, r), "pieces": []})
	return id


## Coupe une poutre au point le plus proche de p : un connecteur (en T) au milieu, deux poutres de part et
## d'autre (mêmes réglages). Renvoie le connecteur (ou le bout de la poutre, si p en est tout près).
func _couper(pid: String, p: Vector3) -> String:
	var e := element(pid)
	var n: Array = e["noeuds"]
	var a := Armature.position(element(String(n[0])))
	var b := Armature.position(element(String(n[1])))
	var q := Geometry3D.get_closest_point_to_segment(p, a, b)
	if q.distance_to(a) < Armature.LONGUEUR_MIN:
		return String(n[0])
	if q.distance_to(b) < Armature.LONGUEUR_MIN:
		return String(n[1])
	var c := _nouveau_connecteur(q, "", "")
	var fin := String(n[1])
	e["noeuds"] = [String(n[0]), c]
	var id2 := _nouvelle_poutre(c, fin, e.get("reglages", {}))
	# la jumelle de la poutre coupée sera coupée au même endroit (de l'autre côté) : les morceaux se
	# retrouvent par leur place (_lier_poutres)
	if e.has("symetrique"):
		element(id2)["symetrique"] = "?"
	return c


## Un bout de poutre → l'id de son connecteur (créé s'il le faut). Bout : {"noeud": id} (un connecteur
## qui existe), {"point": Vector3, "fixe_a", "articulation"} (un nouveau, posé sur cette pièce), ou
## {"point": Vector3, "poutre": id} (sur une poutre : elle est coupée là).
func _connecteur_du_bout(b: Dictionary, sym: bool) -> String:
	if b.has("noeud"):
		return String(b["noeud"]) if not element(String(b["noeud"])).is_empty() else ""
	var p: Vector3 = b["point"]
	if sym and absf(p.x) <= Armature.SUR_L_AXE:
		p.x = 0.0   # sur l'axe du vaisseau : le connecteur est sa propre jumelle
	var deja := connecteur_a(p)
	if deja != "":
		return deja
	var par := poutre_par(p)   # (celle d'un bout « poutre » a pu être coupée par l'autre bout)
	if par != "":
		return _couper(par, p)
	if b.has("poutre") and not element(String(b["poutre"])).is_empty():
		return _couper(String(b["poutre"]), p)
	return _nouveau_connecteur(p, String(b.get("fixe_a", "")), String(b.get("articulation", "")))


static func _point_du_bout(b: Dictionary, donnees_: Dictionary) -> Variant:
	if b.has("point"):
		return b["point"]
	for e in donnees_["pieces"]:
		if Armature.est(e) and String(e["id"]) == String(b.get("noeud", "")):
			return Armature.position(e)
	return null


## Le jumeau d'un connecteur (de l'autre côté du vaisseau) : lui-même s'il est sur l'axe ; sinon celui qui
## est déjà au point miroir, ou une poutre coupée là, ou un nouveau, posé sur la pièce miroir de la sienne.
func _jumeau_noeud(id: String) -> String:
	var e := element(id)
	var p := Armature.position(e)
	if absf(p.x) <= Armature.SUR_L_AXE:
		return id
	if e.has("symetrique") and not element(String(e["symetrique"])).is_empty():
		return String(e["symetrique"])
	var q := Vector3(-p.x, p.y, p.z)
	var c := connecteur_a(q, id)
	if c == "":
		var par := poutre_par(q)
		if par != "":
			c = _couper(par, q)
		else:
			c = _nouveau_connecteur(q, nom_miroir(String(e.get("fixe_a", ""))), nom_miroir(String(e.get("articulation_appui", ""))))
	if c != id:
		e["symetrique"] = c
		element(c)["symetrique"] = id
	return c


## Les jumelles des poutres (et des connecteurs) retrouvées par leur place : après une coupe, les deux
## morceaux de chaque côté se reconnaissent.
func _lier_poutres() -> void:
	var g := Armature.graphe(donnees)
	for id in g["connecteurs"]:
		var e: Dictionary = g["connecteurs"][id]
		var p := Armature.position(e)
		if String(e.get("symetrique", "")) == "" and absf(p.x) > Armature.SUR_L_AXE:
			var c := connecteur_a(Vector3(-p.x, p.y, p.z), id)
			if c != "" and String(g["connecteurs"][c].get("symetrique", "")) == "":
				e["symetrique"] = c
				g["connecteurs"][c]["symetrique"] = id
	# chaque poutre qui avait une jumelle (ou un morceau de poutre coupée, « ? ») retrouve celle qui est
	# vraiment à sa place miroir ; sinon elle devient seule
	for id in g["poutres"]:
		var e: Dictionary = g["poutres"][id]
		if not e.has("symetrique"):
			continue
		var n: Array = e["noeuds"]
		var ja := _sym_noeud(String(n[0]))
		var jb := _sym_noeud(String(n[1]))
		var j := Armature.poutre_entre(g, ja, jb) if ja != "" and jb != "" else ""
		if j == "" or j == id:
			e.erase("symetrique")
		else:
			e["symetrique"] = j
			g["poutres"][j]["symetrique"] = id


## La jumelle d'un connecteur s'il en a une (lui-même s'il est sur l'axe), sinon "".
func _sym_noeud(id: String) -> String:
	var e := element(id)
	if e.is_empty():
		return ""
	if absf(Armature.position(e).x) <= Armature.SUR_L_AXE:
		return id
	var s := String(e.get("symetrique", ""))
	return s if not element(s).is_empty() else ""


## Trace une poutre de a à b (bouts : voir _connecteur_du_bout), avec ces réglages (matière, profil,
## section, paroi) ; symetrie : sa jumelle aussi, de l'autre côté. Renvoie {"poutres": [ids], "debut":
## connecteur de départ, "fin": connecteur d'arrivée (pour enchaîner), "erreur": texte ("" : posée)}.
func tracer_poutre(a: Dictionary, b: Dictionary, reglages := {}, sym := false) -> Dictionary:
	var pa = _point_du_bout(a, donnees)
	var pb = _point_du_bout(b, donnees)
	if pa == null or pb == null:
		return {"poutres": [], "erreur": "connecteur introuvable"}
	var l := (pa as Vector3).distance_to(pb)
	if l < Armature.LONGUEUR_MIN:
		return {"poutres": [], "erreur": "trop courte (5 cm au moins)"}
	if l > Armature.LONGUEUR_MAX:
		return {"poutres": [], "erreur": "trop longue (25 m au plus)"}
	_avant()
	var ida := _connecteur_du_bout(a, sym)
	var idb := _connecteur_du_bout(b, sym)
	var g := Armature.graphe(donnees)
	if ida == "" or idb == "" or ida == idb or Armature.poutre_entre(g, ida, idb) != "":
		donnees = _passe.pop_back()   # rien n'a changé
		return {"poutres": [], "erreur": "il y a déjà une poutre entre ces deux connecteurs" if ida != idb else "les deux bouts sont au même endroit"}
	var r := Armature.reglages_complets(Armature.POUTRE, reglages)
	var id := _nouvelle_poutre(ida, idb, r)
	var ids := [id]
	if sym:
		var ja := _jumeau_noeud(ida)
		var jb := _jumeau_noeud(idb)
		if Armature.cle([ja, jb]) != Armature.cle([ida, idb]) and ja != jb:
			var g2 := Armature.graphe(donnees)
			var j := Armature.poutre_entre(g2, ja, jb)
			if j == "":
				j = _nouvelle_poutre(ja, jb, r)
				ids.append(j)
			element(id)["symetrique"] = j
			element(j)["symetrique"] = id
	_lier_poutres()
	Armature.refaire(donnees)
	_apres()
	return {"poutres": ids, "debut": ida, "fin": idb, "erreur": ""}


## Remplit une zone fermée de l'armature (ses 3 ou 4 connecteurs) d'un panneau ; symetrie : la zone
## jumelle aussi. Renvoie les panneaux posés (vide : ce n'est pas une zone libre).
func remplir(noeuds: Array, reglages := {}, sym := false) -> Array:
	var zones := Armature.zones(donnees)
	var z := _zone(zones, Armature.cle(noeuds))
	if z.is_empty() or String(z["rempli"]) != "":
		return []
	_avant()
	var ids := [_nouveau_panneau(z["noeuds"], reglages)]
	if sym:
		var jn: Array = (z["noeuds"] as Array).map(func(i): return _sym_noeud(String(i)))
		if not jn.has("") and Armature.cle(jn) != String(z["cle"]):
			var zj := _zone(zones, Armature.cle(jn))
			if not zj.is_empty() and String(zj["rempli"]) == "":
				ids.append(_nouveau_panneau(zj["noeuds"], reglages))
				element(ids[0])["symetrique"] = ids[1]
				element(ids[1])["symetrique"] = ids[0]
	Armature.refaire(donnees)
	_apres()
	return ids


## Remplit toutes les zones libres de l'armature (une seule fois Ctrl + Z pour tout enlever).
func remplir_tout(reglages := {}, sym := false) -> int:
	var libres := Armature.zones(donnees).filter(func(z): return String(z["rempli"]) == "")
	if libres.is_empty():
		return 0
	_avant()
	var faits := {}
	for z in libres:
		faits[String(z["cle"])] = _nouveau_panneau(z["noeuds"], reglages)
	if sym:
		for z in libres:
			var jn: Array = (z["noeuds"] as Array).map(func(i): return _sym_noeud(String(i)))
			var k := Armature.cle(jn)
			if not jn.has("") and k != String(z["cle"]) and faits.has(k):
				element(faits[String(z["cle"])])["symetrique"] = faits[k]
	Armature.refaire(donnees)
	_apres()
	return faits.size()


## HABILLER LE CHÂSSIS (06/12/2026) : pose le fuselage, c'est-à-dire remplit les zones libres qui sont DEHORS
## (vues de l'extérieur : d'un côté au moins, rien de l'armature ne les cache), pas les cloisons à
## l'intérieur. Réglages : ceux des prochains panneaux (forme lisse par défaut). Une seule fois Ctrl + Z pour
## tout enlever. Renvoie le nombre de panneaux posés.
func habiller(reglages := {}, sym := false) -> int:
	var r := reglages.duplicate()
	if not r.has("forme"):
		r["forme"] = "lisse"
	var g := Armature.graphe(donnees)
	var zones := Armature.zones(donnees, g)
	var libres := zones.filter(func(z): return String(z["rempli"]) == "" and zone_dehors(z, zones, g))
	if libres.is_empty():
		return 0
	_avant()
	var faits := {}
	for z in libres:
		faits[String(z["cle"])] = _nouveau_panneau(z["noeuds"], r)
	if sym:
		for z in libres:
			var jn: Array = (z["noeuds"] as Array).map(func(i): return _sym_noeud(String(i)))
			var k := Armature.cle(jn)
			if not jn.has("") and k != String(z["cle"]) and faits.has(k):
				element(faits[String(z["cle"])])["symetrique"] = faits[k]
	Armature.refaire(donnees)
	_apres()
	return faits.size()


## Vrai si cette zone de l'armature est DEHORS : depuis son milieu, d'un côté ou de l'autre, aucune autre
## zone (libre ou remplie) n'est sur le chemin (une cloison au milieu d'un fuselage en a des deux côtés).
static func zone_dehors(z: Dictionary, zones: Array, g: Dictionary) -> bool:
	var pts := (z["noeuds"] as Array).map(func(i): return Armature.position(g["connecteurs"][String(i)]))
	var n := Armature.normale(pts)
	if n.length() < 1e-9:
		return false
	n = n.normalized()
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	for sens in [1.0, -1.0]:
		var d: Vector3 = n * sens
		var cache := false
		for autre in zones:
			if String(autre["cle"]) == String(z["cle"]):
				continue
			var q := (autre["noeuds"] as Array).map(func(i): return Armature.position(g["connecteurs"][String(i)]))
			for t in Catalogue.triangles_panneau(q):
				if Geometry3D.ray_intersects_triangle(c + d * 0.001, d, q[t[0]], q[t[1]], q[t[2]]) != null:
					cache = true
					break
			if cache:
				break
		if not cache:
			return true
	return false


static func _zone(zones: Array, k: String) -> Dictionary:
	for z in zones:
		if String(z["cle"]) == k:
			return z
	return {}


func _nouveau_panneau(noeuds: Array, r: Dictionary) -> String:
	var n := _numero_libre(Armature.PANNEAU)
	var id := "%s_%d" % [Armature.PANNEAU, n]
	pieces_racine().append({"id": id, "type": "ensemble", "modele": Armature.PANNEAU, "nom": "Panneau %d" % n,
		"noeuds": noeuds.duplicate(), "reglages": Armature.reglages_complets(Armature.PANNEAU, r), "pieces": []})
	return id


## PEINTURE du fuselage (10/12/2026) : une seule couleur pour tout le vaisseau (null : pas de peinture). Ne
## change que le dessin (voir DessinVaisseau.couleur_peinture). Ctrl + Z l'enlève.
func peindre(couleur) -> void:
	var avant = donnees.get("peinture", null)
	var apres = null if couleur == null else {"couleur": [snappedf((couleur as Color).r, 0.001), snappedf((couleur as Color).g, 0.001), snappedf((couleur as Color).b, 0.001)]}
	if str(avant) == str(apres):
		return
	_avant()
	if apres == null:
		donnees.erase("peinture")
	else:
		donnees["peinture"] = apres
	_apres()


## 11/12/2026 : change le cockpit (réglages de scripts/atelier/cockpits.gd ; null : le cockpit d'origine).
## Le poste du pilote reste ; la coque, la verrière et les arceaux sont fabriqués. Annulable.
func changer_cockpit(reglages) -> void:
	var avant := Cockpits.reglages_du_plan(donnees)
	var apres := {} if reglages == null else Cockpits.reglages_complets(reglages)
	if str(avant) == str(apres):
		return
	_avant()
	Cockpits.appliquer(donnees, null if reglages == null else apres)
	_apres()


## Repeint un panneau (et sa jumelle) avec d'autres réglages : matière, épaisseur, porte dans l'air.
func repeindre(id: String, reglages: Dictionary) -> void:
	var e := element(id)
	if e.is_empty() or String(e.get("modele", "")) != Armature.PANNEAU:
		return
	var r := Armature.reglages_complets(Armature.PANNEAU, reglages)
	if r == e.get("reglages", {}):
		return
	_avant()
	for x in [e, element(String(e.get("symetrique", "")))]:
		if not (x as Dictionary).is_empty():
			x["reglages"] = r.duplicate()
	Armature.refaire(donnees)
	_apres()


## Déplace un connecteur (repère du plan, ailes ouvertes) ; ses poutres et ses panneaux suivent, sa
## jumelle aussi (en miroir). fixe_a : la pièce sur laquelle il est maintenant posé ("" : sur rien). Renvoie
## "" ou ce qui l'empêche.
func deplacer_noeud(id: String, p: Vector3, fixe_a := "", art := "") -> String:
	var e := element(id)
	if e.is_empty() or String(e.get("modele", "")) != Armature.CONNECTEUR:
		return "ce n'est pas un connecteur"
	var j := _sym_noeud(id)
	var sur_axe := j == id
	if sur_axe and absf(p.x) <= Armature.SUR_L_AXE:
		p.x = 0.0
	var autre := connecteur_a(p, id)
	if autre != "" and autre != j:
		return "il y a déjà un connecteur à cet endroit"
	_avant()
	_poser_noeud(e, p, fixe_a, art)
	if j != "" and j != id:
		_poser_noeud(element(j), Vector3(-p.x, p.y, p.z), nom_miroir(fixe_a), nom_miroir(art))
	var g := Armature.graphe(donnees)
	for pid in g["poutres"]:
		var n: Array = g["poutres"][pid]["noeuds"]
		var l := Armature.position(g["connecteurs"][String(n[0])]).distance_to(Armature.position(g["connecteurs"][String(n[1])]))
		if l < Armature.LONGUEUR_MIN or l > Armature.LONGUEUR_MAX:
			donnees = _passe.pop_back()
			return "une de ses poutres serait trop courte ou trop longue"
	Armature.refaire(donnees)
	_apres()
	return ""


func _poser_noeud(e: Dictionary, p: Vector3, fixe_a: String, art: String) -> void:
	e["position"] = [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)]
	if fixe_a != "" and fixe_a != String(e["id"]):
		e["fixe_a"] = fixe_a
	else:
		e.erase("fixe_a")
	if fixe_a != "" and art != "":
		e["articulation_appui"] = art
	else:
		e.erase("articulation_appui")


## Change des réglages de plusieurs éléments de l'armature à la fois (et de leurs jumelles) : un seul
## Ctrl + Z. Chacun ne prend que les réglages qu'il a (une poutre n'a pas d'épaisseur de panneau).
func regler_armature(ids: Array, reglages: Dictionary) -> int:
	var a_changer := []
	for id in ids:
		for x in [element(String(id)), element(String(element(String(id)).get("symetrique", "")))]:
			var e := x as Dictionary
			if not Armature.est(e) or a_changer.has(e):
				continue
			if _nouveaux_reglages(e, reglages) != Armature.reglages_complets(String(e["modele"]), e.get("reglages", {})):
				a_changer.append(e)
	if a_changer.is_empty():
		return 0
	_avant()
	for x in a_changer:
		var e := x as Dictionary
		e["reglages"] = _nouveaux_reglages(e, reglages)
	Armature.refaire(donnees)
	_apres()
	return a_changer.size()


static func _nouveaux_reglages(e: Dictionary, reglages: Dictionary) -> Dictionary:
	var r: Dictionary = (e.get("reglages", {}) as Dictionary).duplicate()
	for cle in reglages:
		if not Armature.definition_reglage(String(e["modele"]), String(cle)).is_empty():
			r[cle] = reglages[cle]
	return Armature.reglages_complets(String(e["modele"]), r)


## Ce qui part avec un élément de l'armature qu'on enlève : un connecteur emmène ses poutres et les
## panneaux dont il est un coin ; une poutre, les panneaux qu'elle borde ; et les jumelles de tout ça.
func _cascade_armature(a_enlever: Dictionary) -> void:
	if not Armature.a_armature(donnees):
		return
	var g := Armature.graphe(donnees)
	var encore := true
	while encore:
		encore = false
		var avant := a_enlever.size()
		for id in a_enlever.keys():
			if g["connecteurs"].has(id):
				for pid in Armature.poutres_de(g, id):
					a_enlever[pid] = true
				for qid in g["panneaux"]:
					if (g["panneaux"][qid]["noeuds"] as Array).has(id):
						a_enlever[qid] = true
			elif g["poutres"].has(id):
				var n: Array = g["poutres"][id]["noeuds"]
				for qid in g["panneaux"]:
					var c: Array = g["panneaux"][qid]["noeuds"]
					for k in c.size():
						if Armature.cle([c[k], c[(k + 1) % c.size()]]) == Armature.cle(n):
							a_enlever[qid] = true
			var e := element(String(id))
			if Armature.est(e) and e.has("symetrique"):
				a_enlever[String(e["symetrique"])] = true
		encore = a_enlever.size() != avant


func renommer(nouveau: String) -> void:
	nouveau = nouveau.strip_edges()
	if nouveau == "" or nouveau == nom():
		return
	_avant()
	donnees["nom"] = nouveau
	_apres()


# =====================================================================
# FICHIERS
# =====================================================================
## « Chasseur v27 modifié » → « chasseur_v27_modifie » (nom de fichier sans accents ni espaces).
static func nom_fichier(t: String) -> String:
	var s := t.to_lower()
	for paire in [["àâä", "a"], ["éèêë", "e"], ["îï", "i"], ["ôö", "o"], ["ùûü", "u"], ["ç", "c"], ["ÿ", "y"]]:
		for ch in String(paire[0]):
			s = s.replace(ch, paire[1])
	var sortie := ""
	for ch in s:
		sortie += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while sortie.contains("__"):
		sortie = sortie.replace("__", "_")
	sortie = sortie.strip_edges().trim_prefix("_").trim_suffix("_").left(48)
	return sortie if sortie != "" else "vaisseau"


## Texte du fichier : JSON lisible, listes de nombres sur une seule ligne.
func texte() -> String:
	var t := JSON.stringify(donnees, "\t", false)
	var re := RegEx.new()
	re.compile("\\[\\s*(-?[0-9][-0-9.eE+]*(?:,\\s*-?[0-9][-0-9.eE+]*)*)\\s*\\]")
	var sortie := ""
	var debut := 0
	for m in re.search_all(t):
		sortie += t.substr(debut, m.get_start() - debut)
		var nombres := PackedStringArray()
		for x in m.get_string(1).split(","):
			nombres.append(x.strip_edges())
		sortie += "[" + ", ".join(nombres) + "]"
		debut = m.get_end()
	return sortie + t.substr(debut)


## Points de la coque du vaisseau vide : les 4 coins du fond du cockpit (mesurés sur le modèle v27 : fond
## à −0,45 m, baignoire de ±0,78 m de large, de −1,3 à +0,9 m de long).
const APPUIS_COCKPIT := [["avant_gauche", [-0.75, -0.45, -1.3]], ["avant_droit", [0.75, -0.45, -1.3]],
	["arriere_gauche", [-0.75, -0.45, 0.9]], ["arriere_droit", [0.75, -0.45, 0.9]]]


## NOUVEAU VAISSEAU (04/12/2026). base "" : un vaisseau VIDE, seulement le cockpit du chasseur (le pilote
## est dedans : le jeu en a besoin) ; on y pose ensuite moteurs, ailes, armature… Sinon : une copie du plan
## « base » (un vaisseau du jeu ou un des tiens). Le vaisseau est tout de suite enregistré dans dossier, sous
## nom (« _2 », « _3 »… si ce nom est déjà pris). Rend {"chemin": fichier} ou {"erreur": texte}.
static func creer_nouveau(nom_vaisseau: String, base := "", dossier := DOSSIER) -> Dictionary:
	var source_plan := base if base != "" else Plan.PLAN_PAR_DEFAUT
	var d = JSON.parse_string(FileAccess.get_file_as_string(source_plan))
	if not d is Dictionary or String(d.get("format", "")) != Plan.FORMAT:
		return {"erreur": "plan de départ illisible : " + source_plan}
	if base == "":
		var gardees := []
		var arts_utilisees := {}
		for e in d.get("pieces", []):
			if e is Dictionary and not e.has("modele") and MODULES_INDISPENSABLES.has(String(e.get("module", ""))):
				gardees.append(e)
				if e.has("articulation"):
					arts_utilisees[String(e["articulation"])] = true
		# le fond de la baignoire du cockpit touche le sol (sans eux, rien ne tiendrait le vaisseau : les points
		# de coque du chasseur sont sur le fuselage, parti avec lui)
		for c in APPUIS_COCKPIT:
			gardees.append({"id": "Cockpit_appui_" + String(c[0]), "type": "contact_coque", "point": c[1], "module": "cockpit"})
		d["pieces"] = gardees
		# les articulations du chasseur (ailes, tuyère, vérins) partent avec leurs pièces
		var arts := []
		for a in d.get("articulations", []):
			if a is Dictionary and arts_utilisees.has(String(a.get("id", ""))):
				arts.append(a)
		d["articulations"] = arts
		var noms_modules := {}
		for m in MODULES_INDISPENSABLES:
			noms_modules[m] = String((d.get("modules", {}) as Dictionary).get(m, m))
		d["modules"] = noms_modules
		d["description"] = "Vaisseau neuf : seulement le cockpit (le pilote, la verrière, les écrans). À toi de poser le reste."
	d.erase("atelier")
	var nom_propre := nom_vaisseau.strip_edges()
	if nom_propre == "":
		nom_propre = "Nouveau vaisseau"
	d["nom"] = nom_propre
	var ed = load("res://scripts/atelier/edition.gd").new(d, "")
	ed.modifie = true
	var err: Error = ed.enregistrer(dossier)
	if err != OK:
		return {"erreur": "impossible d'enregistrer (%s)" % error_string(err)}
	return {"chemin": ed.chemin}


## Enregistre une COPIE du vaisseau (« … (copie) ») dans un nouveau fichier ; l'original reste.
func enregistrer_copie(dossier := DOSSIER) -> Error:
	_avant()
	donnees["nom"] = nom() + " (copie)"
	chemin = ""
	_plan = null
	return enregistrer(dossier)


## Enregistre le vaisseau dans user://vaisseaux/<nom>.plan.json. Renommer puis enregistrer renomme le
## fichier ; un autre vaisseau qui a déjà ce nom n'est jamais écrasé (le nouveau prend « _2 », « _3 »…).
func enregistrer(dossier := DOSSIER) -> Error:
	DirAccess.make_dir_recursive_absolute(dossier)
	var base := dossier + nom_fichier(nom())
	var nouveau := base + ".plan.json"
	var k := 2
	while FileAccess.file_exists(nouveau) and nouveau != chemin:
		nouveau = "%s_%d.plan.json" % [base, k]
		k += 1
	donnees["format"] = Plan.FORMAT
	donnees["version"] = Plan.VERSION
	var f := FileAccess.open(nouveau, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(texte() + "\n")
	f.close()
	if chemin != "" and chemin != nouveau and chemin.begins_with(dossier) and FileAccess.file_exists(chemin):
		DirAccess.remove_absolute(chemin)   # le vaisseau a été renommé : l'ancien fichier part
		Plan._textes.erase(chemin)
	chemin = nouveau
	Plan._textes.erase(nouveau)
	modifie = false
	if _plan != null:
		_plan.chemin = chemin
	return OK
