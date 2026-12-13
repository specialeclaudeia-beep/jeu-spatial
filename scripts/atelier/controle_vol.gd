extends RefCounted
## Atelier, étape 5 : le CONTRÔLE AVANT LE VOL. Avant que « Lancer » (atelier) ou « Jouer » (accueil)
## charge le jeu, on vérifie le vaisseau avec le même code que le jeu (plan, physique, dessin) :
##   - PLAN : erreurs du fichier, pièces qui ne touchent rien ;
##   - VITESSE DU PC : ce que la carte graphique devra dessiner (surfaces, triangles, vitres, comptés comme le
##     jeu les dessine, pièces posées fusionnées) et ce que coûte la physique (le calcul des poussées grandit
##     avec le nombre de moteurs et de propulseurs) → images par seconde estimées sur le PC de Gwenaël ;
##     nombre de pièces posées et longueur (limites prévues au début, Q7 : 500 pièces, 30 m) ;
##   - LUMIÈRE : couleurs que la vraie lumière ne peut pas montrer (plus blanc que la neige, plus noir que
##     le charbon), vitres, lueurs des moteurs posés (elles brillent mais n'éclairent rien : le système de
##     lumière a deux lampes, le projecteur et la lampe du cockpit), pièce devant la verrière (elle cache la
##     vue du pilote et met le cockpit à l'ombre) ;
##   - AU SOL (le vol commence posé devant le hangar) : le vaisseau tient-il sur ses roues (centre de gravité
##     au-dessus des roues), chaque amortisseur porte-t-il sa part du poids sans aller en butée ;
##   - EN VOL : moteurs, décollage, rotation possible sur chaque axe, poussée réduite par un couple ;
##   - CABINE (étape 8) : parois qui cassent dans le vide (avertit), marge sous ×2 (information), fuites (une
##     paroi enlevée, une matière qui laisse passer l'air), système de survie enlevé ;
##   - SYMÉTRIE : centre de gravité sur le côté, pièces sans jumelle (pour information) ;
##   - ÉLECTRONIQUE (étape 9) : bouton ou levier relié à rien, fil dont un bout n'existe plus, touche déjà
##     prise par le pilotage (ou par un autre bouton), moteurs principaux tous reliés (les gaz ne poussent
##     plus rien), axe de rotation perdu parce que ses propulseurs sont reliés à des boutons (avertit) ;
##     appareil sans courant (pas de fil depuis la batterie, ou moins de 18 V), fil trop fin ou fusible trop
##     petit pour son courant ; propulseurs sortis du pilotage automatique, batterie, commande sans touche
##     (information).
## Étape 6, l'ARMATURE : un morceau d'armature posé à la fois sur deux pièces qui bougent l'une par rapport
## à l'autre (une aile et le fuselage) reste avec le fuselage, et avertit (il bloquerait l'aile dans la
## réalité) ; ses connecteurs (fabriqués tout seuls) ne comptent pas dans les pièces posées ; dans l'air,
## ses panneaux « portants » y sont des ailes ; le reste de la coque construite freine comme un fuselage
## (mesuré sur sa forme, scripts/physique/air_coque.gd) (pour information).
## Chaque point a un NIVEAU (réponse de Gwenaël, Q21) :
##   - "bloque" : ce qui casserait le jeu (plan illisible, pièce qui flotte, vaisseau trop lourd pour le PC) :
##     le vol ne part pas ;
##   - "avertit" : un avertissement expliqué ; une fenêtre s'ouvre et on choisit de partir quand même ;
##   - "info" : seulement dans la page du contrôle (tuile AVANT LE VOL) ; "ok" : ce qui va bien.
## Le chasseur de départ n'a ni blocage ni avertissement : « Lancer » part tout de suite, comme avant.
##
## Les images par seconde sont une ESTIMATION à partir de la référence mesurée sur le PC de Gwenaël (le
## chasseur v27 : environ 60 images/s en cockpit). À vérifier sur le PC (compteur en haut à droite du
## cockpit, ou « -- --mesure --plan <fichier> »), puis corriger les constantes ci-dessous si besoin.

const Analyse = preload("res://scripts/atelier/analyse.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const Catalogue = preload("res://scripts/atelier/catalogue.gd")
const DessinVaisseau = preload("res://scripts/dessin_vaisseau.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const VieABord = preload("res://scripts/physique/vie_a_bord.gd")
const Atmosphere = preload("res://scripts/physique/atmosphere.gd")
const Style = preload("res://scripts/atelier/style.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const AirCoque = preload("res://scripts/physique/air_coque.gd")

const BLOQUE := "bloque"
const AVERTIT := "avertit"
const INFO := "info"
const OK := "ok"
const ORDRE_NIVEAUX := [BLOQUE, AVERTIT, INFO, OK]
const CATEGORIES := ["Plan", "Vitesse du PC", "Lumière", "Au sol", "En vol", "Cabine", "Pièces mobiles", "Électronique", "Symétrie"]
## Étape 7 : le centre de gravité qui bouge de plus que ça quand une pièce mobile bouge avertit.
const CG_MOBILE_AVERTIT := 0.3       # m
const CG_MOBILE_INFO := 0.05         # m

## Vitesse du PC (référence : le chasseur v27 sur le PC de Gwenaël, i3-1005G1 + Intel UHD).
const IPS_REFERENCE := 60.0          # images/s du chasseur en cockpit (objectif atteint le 19/11, synchro écran)
const PART_VAISSEAU := 0.4           # part d'une image passée à dessiner le vaisseau (40 % des appels de dessin)
const US_PAR_POUSSEE := 4.2          # µs par moteur ou propulseur et par pas de physique (mesuré : 0,33 ms le pas)
const FACTEUR_PC := 1.5              # le processeur du PC de Gwenaël, comparé à celui de la mesure
const PAS_PAR_IMAGE := 2.0           # 120 pas de physique par seconde, 60 images
const TRIANGLES_PAR_UNITE := 1000.0  # 1 000 triangles coûtent comme un appel de dessin
const POIDS_VITRE := 3.0             # une vitre relit l'image derrière elle (plus cher qu'une surface)
const IPS_AVERTIT := 50.0
const IPS_BLOQUE := 20.0             # en dessous : le jeu n'est plus jouable (et la physique ralentit)
## Limites prévues au début (Q7 : « jusqu'à 500 pièces et 30 m de long, avec un compteur qui prévient »).
const PIECES_POSEES_MAX := 500
const PIECES_POSEES_PREVIENT := 400
const LONGUEUR_MAX := 30.0
const ZONE_OMBRE_FINE := 20.0        # m : la carte d'ombre fine du Soleil (lumiere_jeu.gd, 1re zone de 200 m × 0,1)
## Lumière : un albédo (part de lumière renvoyée) au-delà de ces bornes n'existe pas pour une peinture ou un
## métal (neige fraîche : 0,9 ; charbon : 0,04). Le système de lumière calcule la vraie luminance : une pièce
## plus blanche que la neige aurait l'air d'une lampe.
const ALBEDO_MIN := 0.02
const ALBEDO_MAX := 0.9
## Vue du pilote : l'œil (cockpit, point Oeil_pilote du modèle) et ce qu'il voit par la verrière.
const OEIL_PILOTE := Vector3(0.0, 0.58, 0.38)
const VUE_LACET := 50.0              # degrés à gauche et à droite
const VUE_BAS := -4.0                # degrés (plus bas : le nez du vaisseau cache déjà la vue)
const VUE_HAUT := 32.0
const VUE_PORTEE := 40.0             # m
## Au sol : marge minimale entre le centre de gravité et le bord du polygone des roues.
const MARGE_SOL := 0.05

var plan
var analyse
var v
var options := {}
var elements: Array = []             # [{niveau, categorie, titre, texte, valeur, choix}]
var charge := {}                     # vitesse du PC (voir _vitesse_pc)
var sol := {}                        # au sol (voir _au_sol)

static var _reference := {}          # charge du chasseur de départ (calculée une fois)


## options : "flottantes" (ids des pièces qui ne touchent rien, vu par l'atelier ; sans elle : la liste
## enregistrée dans le plan par l'atelier, et les modules sans fuselage), "oeil" (Vector3).
func _init(p_plan, p_analyse = null, p_options := {}) -> void:
	plan = p_plan
	options = p_options
	elements = []
	if not plan.valide():
		_ajouter(BLOQUE, "Plan", "Le plan du vaisseau a des erreurs",
			"Le jeu ne peut pas le construire : " + "; ".join(Array(plan.erreurs).slice(0, 3)) + ".", "illisible")
		return
	analyse = p_analyse if p_analyse != null else Analyse.new(plan)
	v = analyse.v
	_plan_tient()
	_armature()
	_vitesse_pc()
	_lumiere()
	_au_sol()
	_en_vol()
	_cabine()
	_pieces_mobiles()
	_electronique()
	_symetrie()
	elements.sort_custom(func(a, b): return ORDRE_NIVEAUX.find(a["niveau"]) < ORDRE_NIVEAUX.find(b["niveau"]))


func _ajouter(niveau: String, categorie: String, titre: String, texte: String, valeur := "", choix := {}) -> void:
	elements.append({"niveau": niveau, "categorie": categorie, "titre": titre, "texte": texte, "valeur": valeur, "choix": choix})


func nombre_de(niveau: String) -> int:
	return elements.filter(func(e): return e["niveau"] == niveau).size()


func bloque() -> bool:
	return nombre_de(BLOQUE) > 0


func avertit() -> bool:
	return nombre_de(AVERTIT) > 0


## Ce qu'il faut montrer avant de partir (fenêtre) : les blocages, puis les avertissements.
func a_montrer() -> Array:
	return elements.filter(func(e): return e["niveau"] == BLOQUE or e["niveau"] == AVERTIT)


static func _groupe(liste: Array) -> Dictionary:
	if liste.is_empty():
		return {}
	if liste.size() == 1:
		return liste[0]
	return {"genre": "groupe", "elements": liste}


static func _pluriel(n: int, mot: String, mots := "") -> String:
	return "%d %s" % [n, mot if n <= 1 else (mots if mots != "" else mot + "s")]


# =====================================================================
# PLAN : tout tient ensemble
# =====================================================================
func _plan_tient() -> void:
	var ids: Array = []
	if options.has("flottantes"):
		ids = options["flottantes"]
	else:
		# sans l'atelier (accueil) : ce que l'atelier a vu au dernier enregistrement, et les modules du
		# chasseur qui ne tiennent plus sans fuselage
		ids = ((plan.donnees.get("atelier", {}) as Dictionary).get("flottantes", []) as Array).duplicate()
		if analyse.pieces_module("fuselage").is_empty():
			for cle in (plan.donnees.get("modules", {}) as Dictionary):
				if cle != "fuselage" and not Edition.MODULES_INDISPENSABLES.has(cle) and not analyse.pieces_module(cle).is_empty():
					ids.append("module:" + cle)
	if ids.is_empty():
		return
	var elts := []
	var vus := {}
	for i in ids:
		var s := String(i)
		var e := {}
		if s.begins_with("module:"):
			e = {"genre": "module", "id": s.substr(7)}
		elif analyse.ajouts.has(s):
			e = {"genre": "ajout", "id": s}
		elif analyse.a_piece(s):
			var p: Dictionary = analyse.piece(s)
			e = {"genre": "module", "id": String(p["module"])} if p.has("module") and not p.has("ajout") else Analyse.element_de(p)
		else:
			continue
		var cle := String(e["genre"]) + ":" + String(e["id"])
		if not vus.has(cle):
			vus[cle] = true
			elts.append(e)
	if elts.is_empty():
		return
	_ajouter(BLOQUE, "Plan", "%s ne %s rien" % [_pluriel(elts.size(), "pièce"), "touche" if elts.size() == 1 else "touchent"],
		"En rouge dans l'atelier. Une pièce qui flotte tomberait du vaisseau au départ : pose-la contre le vaisseau (G), ou enlève-la (Suppr).",
		"%d" % elts.size(), _groupe(elts))


# =====================================================================
# VITESSE DU PC
# =====================================================================
## Unités de charge du dessin : une par appel de dessin (une surface, et encore une si elle fait de
## l'ombre), plus les triangles, plus les vitres.
static func unites(c: Dictionary, ck: Dictionary) -> float:
	return float(c["surfaces"] + c["surfaces_ombre"] + ck["surfaces"] + ck["surfaces_ombre"]) \
		+ float(c["triangles"] + c["triangles_ombre"] + ck["triangles"] + ck["triangles_ombre"]) / TRIANGLES_PAR_UNITE \
		+ POIDS_VITRE * float(c["vitres"])


static func charge_reference() -> Dictionary:
	if _reference.is_empty():
		var p = Plan.par_defaut()
		var vr = VaisseauPhysique.new(p)
		_reference = {"unites": unites(DessinVaisseau.compter(p), DessinVaisseau.compter_cockpit()),
			"poussees": vr.moteurs.size() + vr.rcs.size(), "compte": DessinVaisseau.compter(p)}
	return _reference


## Images par seconde estimées sur le PC de Gwenaël pour ce vaisseau.
static func images_par_seconde(u: float, poussees: int) -> float:
	var ref := charge_reference()
	var t := (1.0 / IPS_REFERENCE) * (1.0 + PART_VAISSEAU * (u / float(ref["unites"]) - 1.0))
	t += PAS_PAR_IMAGE * FACTEUR_PC * US_PAR_POUSSEE * 1e-6 * float(poussees - int(ref["poussees"]))
	return minf(IPS_REFERENCE, 1.0 / maxf(t, 1e-4))


func _vitesse_pc() -> void:
	var c := DessinVaisseau.compter(plan)
	var ck := DessinVaisseau.compter_cockpit()
	var sans_fusion := DessinVaisseau.compter(plan, false)
	var ref := charge_reference()
	var u := unites(c, ck)
	var poussees: int = v.moteurs.size() + v.rcs.size()
	var ips := images_par_seconde(u, poussees)
	var part := u / float(ref["unites"])
	var phys_ms := PAS_PAR_IMAGE * FACTEUR_PC * US_PAR_POUSSEE * 1e-3 * float(poussees - int(ref["poussees"]))
	var longueur := _boite().size
	charge = {"compte": c, "sans_fusion": sans_fusion, "cockpit": ck, "unites": u, "part": part, "ips": ips,
		"poussees": poussees, "physique_ms": phys_ms, "pieces_posees": _nb_posees(), "taille": longueur,
		"surfaces": int(c["surfaces"]) + int(ck["surfaces"]), "triangles": int(c["triangles"]) + int(ck["triangles"])}
	var texte := "Dessin : %s %% du chasseur de départ (%s surfaces, %s triangles%s). Physique : %s moteurs et propulseurs%s. " % [
		Analyse.nombre(100.0 * part), Analyse.nombre(charge["surfaces"]), Analyse.nombre(charge["triangles"]),
		(", %s" % _pluriel(int(c["vitres"]), "vitre")) if int(c["vitres"]) > 0 else "", poussees,
		(" (+%s ms par image)" % Analyse.nombre(phys_ms, 1)) if phys_ms > 0.05 else ""]
	if int(sans_fusion["surfaces"]) > int(c["surfaces"]):
		texte += "Les pièces posées de même matière sont fusionnées : %s surfaces au lieu de %s. " % [
			Analyse.nombre(c["surfaces"]), Analyse.nombre(sans_fusion["surfaces"])]
	texte += "Estimation à vérifier sur ton PC (compteur en haut à droite dans le cockpit)."
	var valeur := "≈ %d i/s" % roundi(ips)
	if ips < IPS_BLOQUE:
		_ajouter(BLOQUE, "Vitesse du PC", "Trop lourd pour ton PC : environ %d images par seconde" % roundi(ips),
			texte + " En dessous de %d images/s, le jeu n'est plus jouable : enlève des pièces, ou donne-leur la même matière (elles sont fusionnées)." % roundi(IPS_BLOQUE), valeur)
	elif ips < IPS_AVERTIT:
		_ajouter(AVERTIT, "Vitesse du PC", "Le jeu risque de ralentir : environ %d images par seconde" % roundi(ips), texte, valeur)
	else:
		_ajouter(OK, "Vitesse du PC", "Vitesse du PC : environ %d images par seconde" % roundi(ips), texte, valeur)
	var n: int = _nb_posees()
	if n > PIECES_POSEES_MAX:
		_ajouter(AVERTIT, "Vitesse du PC", "%d pièces posées : plus que les %d prévues au début" % [n, PIECES_POSEES_MAX],
			"La limite de départ était de %d pièces posées (question 7). Le jeu peut aller au-delà si ton PC suit : essaie, et regarde le compteur d'images." % PIECES_POSEES_MAX, "%d" % n)
	elif n >= PIECES_POSEES_PREVIENT:
		_ajouter(INFO, "Vitesse du PC", "%d pièces posées sur %d prévues au début" % [n, PIECES_POSEES_MAX],
			"Tu approches de la limite de départ (question 7).", "%d / %d" % [n, PIECES_POSEES_MAX])
	var l := maxf(longueur.x, maxf(longueur.y, longueur.z))
	if l > LONGUEUR_MAX:
		_ajouter(AVERTIT, "Vitesse du PC", "%s m de long : plus que les %d m prévus au début" % [Analyse.nombre(l, 1), roundi(LONGUEUR_MAX)],
			"La limite de départ était de %d m (question 7). Au-delà de %d m de la caméra, les ombres du Soleil sont moins fines ; le hangar fait 64 m." % [roundi(LONGUEUR_MAX), roundi(ZONE_OMBRE_FINE)],
			"%s m" % Analyse.nombre(l, 1))


## Boîte (repère du plan) qui contient le vaisseau : les points des pièces et les pièces posées.
func _boite() -> AABB:
	var b := AABB()
	var premier := true
	for p in plan.pieces:
		for k in ["centre", "point", "position"]:
			if p.has(k) and p[k] is Vector3:
				if premier:
					b = AABB(p[k], Vector3.ZERO)
					premier = false
				else:
					b = b.expand(p[k])
	for id in analyse.ajouts:
		var e: Dictionary = analyse.ajouts[id]
		var bb := Analyse.boite_ajout(e)
		var xf := Edition.xf_de(e)
		for k in 8:
			b = b.expand(xf * bb.get_endpoint(k))
	return b


## Pièces posées (toutes faites, poutres et panneaux ; les connecteurs se fabriquent tout seuls).
func _nb_posees() -> int:
	return analyse.ajouts.keys().filter(func(i): return String(analyse.ajouts[i].get("modele", "")) != Armature.CONNECTEUR).size()


# =====================================================================
# ARMATURE
# =====================================================================
## Un morceau d'armature tenu par deux pièces qui bougent l'une par rapport à l'autre ; ce que voit l'air.
func _armature() -> void:
	if analyse.armature.is_empty():
		return
	var g := Armature.graphe(plan.donnees)
	for m in Armature.morceaux(g):
		var arts: Array = (m["articulations"] as Dictionary).keys()
		if arts.size() < 2:
			continue
		var noms := PackedStringArray()
		for a in arts:
			noms.append(Analyse._majuscule(Analyse._mots(String(a)))
				if String(a) != "" else "le fuselage")
		var elts: Array = (m["connecteurs"] as Array).filter(func(c): return String(g["connecteurs"][c].get("fixe_a", "")) != "") \
			.map(func(c): return {"genre": "ajout", "id": String(c)})
		_ajouter(AVERTIT, "Plan", "Une armature relie des pièces qui bougent l'une par rapport à l'autre",
			"Ses connecteurs sont posés sur %s : elle reste avec le fuselage, et dans un vrai vaisseau elle empêcherait la pièce mobile de bouger. Enlève une poutre, ou pose ce morceau sur une seule pièce." % " et ".join(noms),
			_pluriel((m["poutres"] as Array).size(), "poutre"), _groupe(elts))
	var portants: Array = analyse.armature.keys().filter(func(i): return String(analyse.armature[i].get("modele", "")) == Armature.PANNEAU \
		and String((analyse.armature[i].get("reglages", {}) as Dictionary).get("portant", "non")) == "oui")
	var air: Dictionary = AirCoque.calculer(plan)
	if air.is_empty():
		_ajouter(INFO, "En vol", "L'air voit les surfaces d'aile de l'armature",
			"%s porte dans l'air comme une aile." % _pluriel(portants.size(), "panneau"), "%d" % portants.size())
	else:
		_ajouter(INFO, "En vol", "L'air voit le fuselage construit",
			"%s porte dans l'air comme une aile. Le fuselage construit freine comme le vrai, mesuré sur sa forme : %s m² vus de face, %s m² de côté, %s m² de dessus%s." % [
			_pluriel(portants.size(), "panneau"), Analyse.nombre(float(air["face"]), 2), Analyse.nombre(float(air["cote"]), 2),
			Analyse.nombre(float(air["dessus"]), 2), "" if bool(air["remplace"]) else " (ajoutés au fuselage du chasseur)"],
			"%s m²" % Analyse.nombre(float(air["face"]), 2))


# =====================================================================
# CABINE (étape 8)
# =====================================================================
const RAYON_PLANETE := 600000.0      # m, la planète du jeu (jeu.gd)


func _cabine() -> void:
	var a: Dictionary = analyse.vie()
	var b: Dictionary = analyse.bilan_cabine()
	var page := {"genre": "analyse", "id": "cabine"}
	if not bool(b["a_cabine"]):
		_ajouter(INFO, "Cabine", "Pas de cabine sous pression", "Le pilote respire l'air du dehors : dans le vide, il n'a que quelques secondes.", "", page)
		return
	var p := float(b["consigne"])
	var rouges := []
	var oranges := []
	for c in a["compartiments"]:
		if not bool(c["pressurise"]):
			continue
		for i in c["parois"]:
			var w: Dictionary = a["parois"][i]
			if not bool(w["presente"]) or not bool(w["etanche"]):
				continue
			if float(w["marge"]) < 1.0:
				rouges.append(w)
			elif float(w["marge"]) < VieABord.MARGE_SURE:
				oranges.append(w)
	if not rouges.is_empty():
		rouges.sort_custom(func(x, y): return float(x["marge"]) < float(y["marge"]))
		var w: Dictionary = rouges[0]   # la plus faible
		var dehors := p - float(w["p_rupture_pa"])
		var titre := ("%s casse dans le vide" % Analyse._majuscule(String(w["nom"]))) if rouges.size() == 1 \
			else "%d parois cassent dans le vide" % rouges.size()
		var qui := "Elle tient" if rouges.size() == 1 else "La plus faible (%s) tient" % String(w["nom"])
		_ajouter(AVERTIT, "Cabine", titre,
			"%s %s, l'air la pousse avec %s : en montant, elle cède quand l'air du dehors descend sous %s (%s), et le volume se vide d'un coup. Épaissis-la, prends une matière plus solide, ou baisse la pression de la cabine." % [
			qui, Analyse.kpa_txt(float(w["p_rupture_pa"])), Analyse.kpa_txt(p), Analyse.kpa_txt(maxf(dehors, 0.0)), _altitude_txt(dehors)],
			Analyse.marge_txt(float(w["marge"])), _groupe(rouges.map(func(x): return x["element"])))
	if not oranges.is_empty():
		var noms := PackedStringArray()
		for w in oranges:
			noms.append("%s %s" % [String(w["nom"]), Analyse.marge_txt(float(w["marge"]))])
		_ajouter(INFO, "Cabine", "%s sous la marge de ×2" % _pluriel(oranges.size(), "paroi"),
			"Elles tiennent, mais une cabine habitée doit tenir au moins deux fois sa pression (règle des structures sous pression) : %s." % ", ".join(noms),
			"%d" % oranges.size(), _groupe(oranges.map(func(w): return w["element"])))
	if float(b["surface_trous"]) > 0.0:
		var noms2 := PackedStringArray()
		for t in b["trous"]:
			noms2.append("%s (%s)" % [String(t["nom"]), String(t.get("raison", "trou"))])
		var suite := ("le régulateur compense, les réserves sont vides en %s" % Analyse.duree_txt(float(b["temps_reserve"]))) if bool(b["compense"]) \
			else ("dans le vide, la cabine se vide en %s" % Analyse.duree_txt(float(b["temps_vide"])))
		_ajouter(AVERTIT, "Cabine", "La cabine fuit : %s ouverts" % Analyse.surface_trou_txt(float(b["surface_trous"])),
			"%s : %s." % [", ".join(noms2), suite], Analyse.surface_trou_txt(float(b["surface_trous"])), page)
	for o in a["ouverts"]:
		if bool(o["pressurise"]):
			_ajouter(INFO, "Cabine", "Un volume pressurisé n'est plus fermé",
				"%s de ses panneaux n'%s pas de voisin : il ne tient plus d'air (il n'est pas compté)." % [_pluriel(int(o["bords_ouverts"]), "bord"),
				"a" if int(o["bords_ouverts"]) <= 1 else "ont"], "%d" % int(o["bords_ouverts"]),
				_groupe((o["panneaux"] as Array).map(func(id): return {"genre": "ajout", "id": String(id)})))
	if not bool(b["survie"]):
		_ajouter(INFO, "Cabine", "Pas de système de survie",
			"Sans lui, pas de régulateur ni de réserves : le pilote respire l'air de la cabine (%s d'oxygène), qui n'est pas renouvelé." % Analyse.masse_txt(float(b["masse_o2"])),
			"", page)
	if rouges.is_empty() and float(b["surface_trous"]) <= 0.0:
		_ajouter(OK, "Cabine", "Cabine à %s, parois %s, oxygène pour %s" % [Analyse.kpa_txt(p), Analyse.marge_txt(float(b["pire_marge"])),
			Analyse.duree_txt(float(b["jours_o2"]) * 86400.0) if bool(b["survie"]) else "quelques heures"],
			"%s m³ d'air ; la paroi la plus faible tient %s fois la pression de la cabine." % [Analyse.nombre(float(b["volume"]), 1),
			Analyse.nombre(float(b["pire_marge"]), 1)], Analyse.marge_txt(float(b["pire_marge"])), page)


## Vers quelle altitude de la planète du jeu l'air a cette pression (Pa).
static func _altitude_txt(p: float) -> String:
	if p <= 0.0:
		return "dans le vide seulement"
	var atm = Atmosphere.new(RAYON_PLANETE, 0.0)
	if float(atm.etat(0.0)[2]) <= p:
		return "dès le sol"
	var bas := 0.0
	var haut := 200000.0
	for i in 40:
		var z := 0.5 * (bas + haut)
		if float(atm.etat(z)[2]) > p:
			bas = z
		else:
			haut = z
	return "vers %s km d'altitude" % Analyse.nombre(bas / 1000.0, 1 if bas < 10000.0 else 0)


# =====================================================================
# LUMIÈRE
# =====================================================================
func _lumiere() -> void:
	var els := DessinVaisseau.elements(plan)
	var trop_clair := []
	var trop_sombre := []
	var vitres := 0
	var moteurs_poses := 0
	var lampes := 0
	for el in els:
		var elt := {"genre": el["genre"], "id": el["id"]}
		var a_lueur := false
		for f in el["formes"]:
			var role := String(f["role"])
			if role == "lueur" and f.has("lueur_forte"):
				lampes += 1   # étape 9 : la lampe d'un bouton, d'un levier ou d'un voyant
			elif role == "lueur":
				a_lueur = true
			if role != "":
				continue
			if bool(f.get("vitre", false)):
				vitres += 1
				continue
			var c := (f["couleur"] as Color).srgb_to_linear()
			var y := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			if y > ALBEDO_MAX and not trop_clair.has(elt):
				trop_clair.append(elt)
			elif y < ALBEDO_MIN and not trop_sombre.has(elt):
				trop_sombre.append(elt)
		if a_lueur and el["genre"] == "ajout":
			moteurs_poses += 1
	if not trop_clair.is_empty():
		_ajouter(AVERTIT, "Lumière", "%s plus %s que la neige" % [_pluriel(trop_clair.size(), "pièce"), "blanche" if trop_clair.size() == 1 else "blanches"],
			"La vraie lumière ne renvoie jamais plus de 90 % de ce qu'elle reçoit : ces pièces auraient l'air de lampes au Soleil.",
			"", _groupe(trop_clair))
	if not trop_sombre.is_empty():
		_ajouter(AVERTIT, "Lumière", "%s plus %s que le charbon" % [_pluriel(trop_sombre.size(), "pièce"), "noire" if trop_sombre.size() == 1 else "noires"],
			"Moins de 2 % de la lumière renvoyée : on ne les verrait jamais, même au Soleil.", "", _groupe(trop_sombre))
	var caches := _pieces_devant_la_verriere(els)
	if not caches.is_empty():
		var noms := caches.map(func(e): return analyse.nom_element(String(e["id"])) if e["genre"] == "ajout" else Analyse.nom_lisible(analyse.piece(String(e["id"]))))
		_ajouter(AVERTIT, "Lumière", "%s devant la verrière" % (String(noms[0]) if noms.size() == 1 else _pluriel(noms.size(), "pièce")),
			"Vu du siège du pilote, %s cache%s une partie du ciel et met de l'ombre dans le cockpit." % [
				", ".join(noms.slice(0, 4)) + ("…" if noms.size() > 4 else ""), "" if noms.size() == 1 else "nt"], "", _groupe(caches))
	if vitres > 0:
		_ajouter(INFO, "Lumière", _pluriel(vitres, "vitre"),
			"Une plaque en verre est une vraie vitre dans le jeu : on voit à travers, elle renvoie la lumière selon l'angle (loi de Fresnel, comme la verrière) et ne fait pas d'ombre.", "%d" % vitres)
	if moteurs_poses > 0:
		_ajouter(INFO, "Lumière", "Lueurs de %s" % _pluriel(moteurs_poses, "moteur posé", "moteurs posés"),
			"Leurs sorties brillent selon leur vraie poussée, mais n'éclairent pas la coque : le système de lumière a deux lampes (le projecteur du nez, touche J, et la lampe du cockpit).", "%d" % moteurs_poses)
	if lampes > 0:
		_ajouter(INFO, "Lumière", "%s du tableau de bord" % _pluriel(lampes, "lampe"),
			"Les lampes des boutons, des leviers et des voyants s'allument avec leur signal, mais n'éclairent pas le cockpit (comme les lueurs des moteurs).", "%d" % lampes)
	if trop_clair.is_empty() and trop_sombre.is_empty() and caches.is_empty():
		_ajouter(OK, "Lumière", "Lumière : couleurs possibles, vue du pilote dégagée",
			"Toutes les couleurs existent sous une vraie lumière, et rien ne cache la verrière.")


## Les éléments que l'œil du pilote voit par la verrière (rayons vers l'avant, au-dessus du nez).
func _pieces_devant_la_verriere(els: Array) -> Array:
	var oeil: Vector3 = options.get("oeil", OEIL_PILOTE)
	var boites := []
	for el in els:
		if el.get("prises", false):   # (09/12) les prises des propulseurs du chasseur : quelques centimètres
			continue
		if String(el["id"]) in ["Cockpit_coque", "Cockpit_vitrage", "Cockpit_arceaux"]:
			continue   # (11/12) le cockpit fabriqué lui-même : c'est la verrière et son cadre
		var bb := AABB()
		var premier := true
		for f in el["formes"]:
			if String(f["role"]) == "panache":
				continue
			var fb := _boite_forme(String(f["forme"]), f["taille"])
			var fx: Transform3D = f["xf"]
			for k in 8:
				var q := fx * fb.get_endpoint(k)
				if premier:
					bb = AABB(q, Vector3.ZERO)
					premier = false
				else:
					bb = bb.expand(q)
		if not premier:
			boites.append([el, (el["xf"] as Transform3D).affine_inverse(), bb])
	var vus := []
	var lacet := -VUE_LACET
	while lacet <= VUE_LACET + 0.01:
		var tangage := VUE_BAS
		while tangage <= VUE_HAUT + 0.01:
			var d := Basis.from_euler(Vector3(deg_to_rad(tangage), deg_to_rad(-lacet), 0.0)) * Vector3.FORWARD
			for b in boites:
				var el: Dictionary = b[0]
				var inv: Transform3D = b[1]
				var o := inv * oeil
				var dl := inv.basis * d
				if _rayon_boite(o, dl, b[2], VUE_PORTEE):
					var elt := {"genre": el["genre"], "id": el["id"]}
					if not vus.has(elt):
						vus.append(elt)
			tangage += 6.0
		lacet += 6.25
	return vus


static func _boite_forme(forme: String, t: Vector3) -> AABB:
	match forme:
		"cylindre":
			var r := maxf(t.x, t.y)
			return AABB(Vector3(-r, -t.z * 0.5, -r), Vector3(2.0 * r, t.z, 2.0 * r))
		"gelule":
			return AABB(Vector3(-t.x, -t.y * 0.5, -t.x), Vector3(2.0 * t.x, t.y, 2.0 * t.x))
		"tore":
			var e := (t.x - t.y) * 0.5
			return AABB(Vector3(-t.x, -e, -t.x), Vector3(2.0 * t.x, 2.0 * e, 2.0 * t.x))
	return AABB(-t * 0.5, t)


## Le rayon (origine o, direction d) touche-t-il la boîte avant la distance l ? (méthode des « tranches »)
static func _rayon_boite(o: Vector3, d: Vector3, b: AABB, l: float) -> bool:
	var t0 := 0.0
	var t1 := l * d.length()
	var dn := d.normalized()
	for k in 3:
		if absf(dn[k]) < 1e-9:
			if o[k] < b.position[k] or o[k] > b.end[k]:
				return false
			continue
		var ta := (b.position[k] - o[k]) / dn[k]
		var tb := (b.end[k] - o[k]) / dn[k]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
		if t0 > t1:
			return false
	return true


# =====================================================================
# AU SOL (départ devant le hangar)
# =====================================================================
func _au_sol() -> void:
	var roues: Array = plan.pieces_de_type("roue")
	var poids: float = v.masse * Analyse.G_SOL
	# étape 7 : dans la pose du départ devant le hangar (train sorti, ailes repliées) : les pièces mobiles
	# emmènent le centre de gravité, et les roues posées sur une jambe de train sont à leur place
	var avant: Dictionary = v.valeurs_commandes()
	v.regler_commande("train", 1.0)
	v.regler_commande("ailes", 0.0)
	v.placer_pieces_mobiles()
	var cg: Vector3 = v.centre_gravite
	var points_roues: Array = (v.roues as Array).duplicate()
	for c in avant:
		v.regler_commande(c, float(avant[c]))
	v.placer_pieces_mobiles()
	sol = {"roues": roues.size(), "stable": false, "marge": 0.0, "parts": []}
	if roues.is_empty():
		_ajouter(AVERTIT, "Au sol", "Pas de train d'atterrissage",
			"Au départ devant le hangar, il est posé sur le ventre (la coque frotte le sol). %s" % (
				"Il peut décoller à la verticale." if v.poussee_verticale_max > poids else "Il ne peut pas décoller à la verticale : il glissera sur le ventre."),
			"0 roue")
		return
	if roues.size() < 3:
		_ajouter(AVERTIT, "Au sol", "Seulement %s" % _pluriel(roues.size(), "roue"),
			"Il faut au moins trois roues pour tenir debout : il va pencher et poser la coque.", "%d" % roues.size())
		return
	var pts := points_roues.map(func(q): return (q as Vector3) - cg)
	var n := VaisseauPhysique._normale_points(pts, Vector3.UP)
	if n.length() < 0.5:
		n = Vector3.UP
	var u := (Vector3.RIGHT - n * n.dot(Vector3.RIGHT)).normalized()
	var w := n.cross(u).normalized()
	var p2 := pts.map(func(q): return Vector2((q as Vector3).dot(u), (q as Vector3).dot(w)))
	var coque := _enveloppe(p2)
	# distance (signée) du centre de gravité (0, 0) au bord : positive dedans
	var marge := INF
	var sortie := Vector2.ZERO
	for i in coque.size():
		var a: Vector2 = coque[i]
		var b: Vector2 = coque[(i + 1) % coque.size()]
		var ab := b - a
		var dehors := Vector2(ab.y, -ab.x).normalized()   # enveloppe dans le sens inverse des aiguilles d'une montre
		var dd := -(Vector2.ZERO - a).dot(dehors)
		if dd < marge:
			marge = dd
			sortie = dehors
	sol["marge"] = marge
	sol["stable"] = marge >= MARGE_SOL
	var roues_ids := roues.map(func(p): return {"genre": "piece", "id": p["id"]})
	if marge < MARGE_SOL:
		var d3 := (u * sortie.x + w * sortie.y)
		var cote := ("vers l'arrière" if d3.z > 0.0 else "vers l'avant") if absf(d3.z) >= absf(d3.x) else ("vers la droite" if d3.x > 0.0 else "vers la gauche")
		_ajouter(AVERTIT, "Au sol", "Il bascule %s" % cote,
			("Son centre de gravité est %s en dehors des roues : au départ devant le hangar, il va tomber %s sur la coque. Déplace des pièces lourdes, ou le train." % [Analyse.longueur_txt(-marge), cote]) if marge < 0.0
				else ("Son centre de gravité est à seulement %s du bord des roues : il tient à peine, et basculera %s au premier freinage." % [Analyse.longueur_txt(marge), cote]),
			Analyse.longueur_txt(marge), _groupe(roues_ids))
		return
	# part du poids sur chaque roue (trois roues : coordonnées barycentriques, exactes ; plus : on ne dit
	# que la marge) ; un amortisseur qui porte plus que raideur × course arrive en butée
	var lignes := []
	if roues.size() == 3:
		var a2: Vector2 = p2[0]
		var b2: Vector2 = p2[1]
		var c2: Vector2 = p2[2]
		var det := (b2 - a2).cross(c2 - a2)
		var parts := [(b2 - Vector2.ZERO).cross(c2 - Vector2.ZERO) / det, (c2 - Vector2.ZERO).cross(a2 - Vector2.ZERO) / det,
			(a2 - Vector2.ZERO).cross(b2 - Vector2.ZERO) / det]
		var gn := n.dot(Vector3.UP)
		for k in 3:
			var p: Dictionary = roues[k]
			var f := float(parts[k]) * poids * gn
			var tient := float(p["raideur_n_m"]) * float(p["course_m"])
			(sol["parts"] as Array).append(float(parts[k]))
			lignes.append("%s %s %%" % [Analyse.nom_lisible(p), Analyse.nombre(100.0 * float(parts[k]))])
			if f > tient:
				_ajouter(AVERTIT, "Au sol", "%s : amortisseur en butée" % Analyse.nom_lisible(p),
					"Il porte %s kN, son ressort en tient %s kN avant d'arriver au bout de sa course (%s) : le train touche presque la coque, et le moindre choc le casse." % [
						Analyse.nombre(f / 1000.0, 1), Analyse.nombre(tient / 1000.0, 1), Analyse.longueur_txt(float(p["course_m"]))],
					"%s kN" % Analyse.nombre(f / 1000.0, 1), {"genre": "piece", "id": p["id"]})
	_ajouter(OK, "Au sol", "Au sol : il tient sur ses roues",
		"Centre de gravité à %s du bord des roues.%s" % [Analyse.longueur_txt(marge), (" Part du poids : " + ", ".join(lignes) + ".") if not lignes.is_empty() else ""],
		Analyse.longueur_txt(marge), _groupe(roues_ids))


# =====================================================================
# PIÈCES MOBILES (étape 7)
# =====================================================================
## Combien le centre de gravité bouge avec chaque commande ; pièces mobiles posées qui ne portent rien.
func _pieces_mobiles() -> void:
	if plan.articulations.is_empty():
		return
	var m: Dictionary = analyse.mobiles()
	for c in m["commandes"]:
		var d := float(c["deplacement"])
		var els := []
		for x in m["articulations"]:
			if x["commande"] == c["commande"] and not (x["element"] as Dictionary).is_empty():
				els.append(x["element"])
		var texte := "Quand « %s » passe de 0 (%s) à 1 (%s), %s bougent avec elles et le centre de gravité se déplace de %s." % [
			String(c["nom"]), String(c["a_0"]), String(c["a_1"]), Analyse.masse_txt(float(c["masse"])), Analyse.longueur_txt(d)]
		if d > CG_MOBILE_AVERTIT:
			_ajouter(AVERTIT, "Pièces mobiles", "Le centre de gravité bouge beaucoup (%s)" % String(c["nom"]),
				texte + " Les moteurs, réglés pour l'autre pose, feront tourner le vaisseau : les petits propulseurs devront compenser. Rapproche les masses de l'axe, ou équilibre de l'autre côté.",
				Analyse.longueur_txt(d), _groupe(els))
		else:
			_ajouter(INFO if d > CG_MOBILE_INFO else OK, "Pièces mobiles", "%s : %s" % [Analyse._majuscule(String(c["nom"])),
				"le centre de gravité bouge de " + Analyse.longueur_txt(d) if d > CG_MOBILE_INFO else "le centre de gravité bouge à peine"],
				texte, Analyse.longueur_txt(d), _groupe(els))
	# une charnière (ou un vérin…) posée qui ne porte rien d'autre que son battant : pour information
	for x in m["articulations"]:
		var el: Dictionary = x["element"]
		if String(el.get("genre", "")) != "ajout":
			continue
		var a_elle := 0
		for i in x["pieces"]:
			if String(analyse.piece(i).get("ajout", "")) != String(el["id"]):
				a_elle += 1
		if a_elle == 0 and String(analyse.ajouts.get(el["id"], {}).get("modele", "")) in ["charniere", "verin"]:
			_ajouter(INFO, "Pièces mobiles", "%s ne porte rien" % String(x["nom"]),
				"Rien n'est posé sur sa partie qui bouge : elle bouge à vide. Pose une pièce dessus (elle suivra le mouvement).", "à vide", el)


## Enveloppe convexe (sens inverse des aiguilles d'une montre) : méthode de la « chaîne monotone ».
static func _enveloppe(points: Array) -> Array:
	var p := points.duplicate()
	p.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	if p.size() < 3:
		return p
	var bas := []
	for q in p:
		while bas.size() >= 2 and ((bas[-1] as Vector2) - (bas[-2] as Vector2)).cross((q as Vector2) - (bas[-2] as Vector2)) <= 0.0:
			bas.pop_back()
		bas.append(q)
	var haut := []
	for i in range(p.size() - 1, -1, -1):
		var q: Vector2 = p[i]
		while haut.size() >= 2 and ((haut[-1] as Vector2) - (haut[-2] as Vector2)).cross(q - (haut[-2] as Vector2)) <= 0.0:
			haut.pop_back()
		haut.append(q)
	bas.pop_back()
	haut.pop_back()
	return bas + haut


# =====================================================================
# EN VOL
# =====================================================================
## La plus petite vitesse (m/s, air du niveau de la mer, de 100 à 400 m/s) où l'air, arrivant de 5° sur le
## côté, fait tourner le vaisseau en lacet plus fort que ses petits propulseurs ne le retiennent ; 0 : jamais.
func vitesse_en_travers() -> float:
	if v == null or v.aero == null:
		return 0.0
	var retenue := float(v.couple_max.y)
	var b := deg_to_rad(5.0)
	var vit := 100.0
	while vit <= 400.0:
		var f: Array = v.aero.forces(Vector3(-vit * sin(b), 0.0, vit * cos(b)), Vector3.ZERO, 1.225, 340.3, 1.0, 0.0)
		# air venu de la droite (+X) : un couple positif autour de +Y tourne le nez vers la gauche, loin du vent
		if float((f[1] as Vector3).y) > maxf(retenue, 1.0):
			return vit
		vit += 25.0
	return 0.0


func _en_vol() -> void:
	var t: Dictionary = analyse.tableau()
	var poids := float(t["poids"])
	var ok := true
	if int(t["moteurs_principaux"]) == 0:
		ok = false
		_ajouter(AVERTIT, "En vol", "Aucun moteur principal",
			"Seuls les petits propulseurs et les moteurs de levage poussent : il avancera très lentement.", "0")
	var ailes: int = plan.pieces_de_type("surface_air").size()
	if not bool(t["peut_decoller"]):
		var r := Analyse.nombre(float(t["rapport_vertical"]), 2)
		if ailes == 0 or float(t["poussee_poids"]) < 0.3:
			ok = false
			_ajouter(AVERTIT, "En vol", "Il ne peut pas quitter le sol",
				"À la verticale, ses moteurs ne portent que %s fois son poids, et %s." % [r,
					"il n'a pas d'aile pour décoller en roulant" if ailes == 0 else "il pousse trop peu vers l'avant pour décoller en roulant"],
				"× %s" % r)
		else:
			_ajouter(INFO, "En vol", "Pas de décollage vertical",
				"À la verticale, ses moteurs ne portent que %s fois son poids : il faudra décoller en roulant, avec les ailes." % r, "× %s" % r)
	var cm: Vector3 = t["couple_max"]
	var axes := []
	for k in 3:
		if cm[k] < 1.0:
			axes.append(["le tangage", "le lacet", "le roulis"][k])
	if not axes.is_empty():
		ok = false
		_ajouter(AVERTIT, "En vol", "Il ne peut pas tourner sur un axe",
			"Aucun petit propulseur pour %s : %s." % [" ni ".join(axes),
				"le roulis n'est possible qu'avec eux" if axes.has("le roulis") else "il ne pourra pas viser"], ", ".join(axes))
	# (11/12) stabilité en lacet : l'air qui arrive un peu de côté (5°) tourne-t-il le nez DANS le vent
	# (stable : les dérives l'emportent) ou l'en éloigne-t-il plus fort que les petits propulseurs ne peuvent
	# le retenir ? (un grand cockpit à l'avant, des dérives trop petites : il part en travers et tournoie)
	var v_travers := vitesse_en_travers()
	if v_travers > 0.0:
		ok = false
		_ajouter(AVERTIT, "En vol", "Il part en travers au-dessus de %s m/s" % Analyse.nombre(v_travers),
			"Au-dessus de %s m/s (au niveau de la mer), si l'air arrive un peu de côté, il pousse le nez plus loin du vent que les petits propulseurs ne peuvent le retenir : il se met en travers et tournoie. Agrandis les dérives à l'arrière (ou recule-les), ou prends un cockpit moins haut." % Analyse.nombre(v_travers),
			"%s m/s" % Analyse.nombre(v_travers))
	var a_fond := float(t["poussee_moteurs"])
	var avant := float(t["poussee_avant"])
	if a_fond > 0.0 and avant < 0.99 * a_fond:
		var niveau := AVERTIT if avant < 0.5 * a_fond else INFO
		if niveau == AVERTIT:
			ok = false
		_ajouter(niveau, "En vol", "Poussée réduite à %s %%" % Analyse.nombre(100.0 * avant / a_fond),
			"La poussée des moteurs ne passe pas par le centre de gravité : pour ne pas faire tourner le vaisseau, le pilotage les réduit à %s kN (%s kN à fond)." % [
				Analyse.nombre(avant / 1000.0), Analyse.nombre(a_fond / 1000.0)], "%s kN" % Analyse.nombre(avant / 1000.0))
	if ok:
		_ajouter(OK, "En vol", "En vol : il pousse, décolle et tourne",
			"Poussée / poids : %s ; à la verticale : %s fois son poids ; il tourne sur les trois axes." % [
				Analyse.nombre(float(t["poussee_poids"]), 1), Analyse.nombre(float(t["rapport_vertical"]), 2)],
			"%s" % Analyse.nombre(float(t["poussee_poids"]), 1))


# =====================================================================
# ÉLECTRONIQUE (étape 9)
# =====================================================================
## (09/12 : HELIOS-9 passe par des câbles) Les capteurs posés qu'aucun ordinateur n'atteint par un câble de données.
func _capteurs_sans_cable(c) -> void:
	if int(analyse.plan.donnees.get("version", 0)) < 6:
		return
	var vus := {}
	if c != null:
		for id in c.ordre:
			if String(c.composants[id]["type"]) == "ordinateur":
				for k in c.reseau_de(id)["capteurs"]:
					vus[String(k)] = true
	var seuls := []
	for k in load("res://scripts/physique/capteurs.gd").du_plan(analyse.plan.pieces):
		if not vus.has(String(k["id"])):
			seuls.append({"genre": "ajout", "id": String(k["id"])})
	if not seuls.is_empty():
		_ajouter(INFO, "Électronique", "%s que HELIOS-9 ne voit pas" % _noms(seuls),
			"Aucun câble de données ne va de %s vers un ordinateur : les programmes ne peuvent pas %s lire. Tire un fil vers l'ordinateur de bord (ou « Câbler d'office », page Circuits)." % [
				"ce capteur" if seuls.size() == 1 else "ces capteurs", "le" if seuls.size() == 1 else "les"], "%d" % seuls.size(), _groupe(seuls))

func _electronique() -> void:
	var c = v.circuits
	_capteurs_sans_cable(c)
	if c == null:
		return
	var nb_avant := elements.size()
	# une commande reliée à rien ne fait rien ; une commande sans courant non plus (09/12 : vrai courant)
	var seuls := []
	var sans_courant := []
	var sans_touche := []
	for id in c.ordre:
		var comp: Dictionary = c.composants[id]
		var t_c := String(comp["type"])
		if not (t_c in ["bouton", "levier"]):
			continue
		var sortie_b := "sortie" if t_c == "bouton" else "curseur"
		var entree_b := "entree" if t_c == "bouton" else "alim"
		var touche_fils: Array = c.fils_de_l_element(id)
		if not touche_fils.any(func(f): return (f["de"] == id and f["borne_de"] == sortie_b) or (f["vers"] == id and f["borne_vers"] == sortie_b)):
			seuls.append({"genre": "ajout", "id": id})
		elif c.tension(id, entree_b) < 18.0:
			sans_courant.append({"genre": "ajout", "id": id})
		var t: Array = c.touches().filter(func(x): return x[0] == id)
		if t.is_empty():
			sans_touche.append({"genre": "ajout", "id": id})
	if not seuls.is_empty():
		_ajouter(AVERTIT, "Électronique", "%s relié%s à rien" % [_noms(seuls), "" if seuls.size() == 1 else "s"],
			"Aucun fil ne part de sa sortie : %s ne fera rien dans le jeu. Choisis-le, puis « Tirer un fil » vers un propulseur ou un voyant." % (
				"il" if seuls.size() == 1 else "ils"), "%d" % seuls.size(), _groupe(seuls))
	if not sans_courant.is_empty():
		_ajouter(AVERTIT, "Électronique", "%s sans courant" % _noms(sans_courant),
			"Rien n'arrive sur %s borne d'entrée : tire un fil de la batterie vers %s (ou « Câbler d'office », page Circuits)." % [
				"sa" if sans_courant.size() == 1 else "leur", "lui" if sans_courant.size() == 1 else "eux"], "%d" % sans_courant.size(), _groupe(sans_courant))
	for id in c.ordre:
		var comp2: Dictionary = c.composants[id]
		if String(comp2["type"]) in ["capteur", "ordinateur"] and not c.fils_de_l_element(id).filter(func(f): return f["genre"] == "courant").is_empty() \
				and not c.alimente(id):
			_ajouter(AVERTIT, "Électronique", "%s sans courant" % analyse.nom_element(id),
				"Il lui faut au moins 18 V sur sa borne alim : relie-la à la batterie.", "", {"genre": "ajout", "id": id})
	_capacites(c)
	# fils trop fins, fusibles trop petits (courants au repos, tout éteint)
	for f in c.fils:
		var i := absf(float(f["courant"]))
		var max_a := 15.0 * float(f["section_mm2"]) if float(f["section_mm2"]) < 1.0 else 13.0 * float(f["section_mm2"])
		if i > max_a:
			_ajouter(AVERTIT, "Électronique", "Fil %s trop fin" % String(f["id"]),
				"Il porte %s A pour %s mm² : il chaufferait. Prends une section plus grosse dans sa fiche." % [Analyse.nombre(i, 1), Analyse.nombre(float(f["section_mm2"]), 2)],
				"", {"genre": "fil", "id": String(f["id"])})
		if float(f["fusible_a"]) > 0.0 and i > float(f["fusible_a"]):
			_ajouter(AVERTIT, "Électronique", "Fusible du fil %s trop petit" % String(f["id"]),
				"Il porte %s A, son fusible est de %s A : il grillera dès le départ." % [Analyse.nombre(i, 1), Analyse.nombre(float(f["fusible_a"]), 1)],
				"", {"genre": "fil", "id": String(f["id"])})
	for x in c.fils_ignores:
		_ajouter(AVERTIT, "Électronique", "Fil %s ignoré" % String(x["id"]),
			"Ce fil ne mène nulle part : %s. Enlève-le (page Circuits du vaisseau)." % String(x["raison"]), "", {"genre": "fil", "id": String(x["id"])})
	# la batterie : ce qu'elle donne au repos, et combien de temps
	var bat: Dictionary = c.batterie()
	if not bat.is_empty():
		var i_bat := float(bat["courant"])
		_ajouter(INFO, "Électronique", "Batterie : %s V, %s A au repos" % [Analyse.nombre(float(bat["tension"]), 1), Analyse.nombre(i_bat, 2)],
			("Elle tiendrait environ %s h sans recharge." % Analyse.nombre(float(bat["capacite_ah"]) / i_bat, 0)) if i_bat > 0.001 else "Rien ne lui tire de courant au repos.",
			"%s V" % Analyse.nombre(float(bat["tension"]), 1))
	# touches : prises par le pilotage, ou par deux commandes à la fois
	var jeu: Dictionary = _touches_du_jeu()
	var vues := {}
	for t in c.touches():
		var code := String(t[2])
		var choix := {"genre": "ajout", "id": String(t[0])}
		for cj in jeu:
			if Edition.meme_touche(String(cj), code):
				_ajouter(AVERTIT, "Électronique", "Touche %s prise deux fois" % Analyse.touche_txt(code),
					"%s utilise la touche %s, qui sert aussi au pilotage (« %s ») : un appui fera les deux. Choisis une autre touche dans sa fiche." % [
						String(c.composants[t[0]]["nom"]), Analyse.touche_txt(code), String(jeu[cj])], "", choix)
		for autre in vues:
			if Edition.meme_touche(String(autre), code) and vues[autre] != t[0]:
				_ajouter(AVERTIT, "Électronique", "Touche %s prise deux fois" % Analyse.touche_txt(code),
					"%s et %s ont la même touche : un appui fera les deux." % [String(c.composants[vues[autre]]["nom"]),
						String(c.composants[t[0]]["nom"])], "", choix)
		vues[code] = t[0]
	# les gaz ne commandent plus aucun moteur principal
	var principaux: Array = v.moteurs.filter(func(m): return m["role"] != "levage")
	if not principaux.is_empty() and principaux.all(func(m): return m.get("circuit", false)):
		_ajouter(AVERTIT, "Électronique", "Les gaz ne poussent plus aucun moteur",
			"Tous les moteurs principaux sont reliés à des boutons ou à des leviers : ils n'obéissent plus qu'à eux (ni les gaz, ni le pilote automatique ne s'en servent).",
			"%d" % principaux.size())
	# un axe de rotation perdu parce que ses propulseurs sont reliés
	var sans_fils := _couple_max_sans_fils()
	var perdus := []
	for k in 3:
		if v.couple_max[k] < 1.0 and sans_fils[k] >= 1.0:
			perdus.append(["le tangage", "le lacet", "le roulis"][k])
	if not perdus.is_empty():
		_ajouter(AVERTIT, "Électronique", "Le stabilisateur perd %s" % " et ".join(perdus),
			"Les propulseurs qui tournaient le vaisseau sur cet axe sont reliés à des boutons : le pilotage (manche, stabilisateur, pilote automatique) ne peut plus s'en servir.",
			", ".join(perdus))
	# pour information : les propulseurs sortis du pilotage automatique, les fils inversés, sans touche
	var commandes := []
	for t in v.moteurs + v.rcs:
		if t.get("circuit", false):
			commandes.append(t)
	if not commandes.is_empty():
		var noms := commandes.map(func(t): return String(t.get("nom_ajout", t["nom"])))
		_ajouter(INFO, "Électronique", "%s commandé%s par des fils" % [_pluriel(commandes.size(), "propulseur"), "" if commandes.size() == 1 else "s"],
			"%s n'obéi%s plus qu'à leurs boutons : le calcul des poussées du pilote ne s'en sert plus." % [", ".join(noms.slice(0, 5)) + ("…" if noms.size() > 5 else ""),
				"t" if commandes.size() == 1 else "ssent"], "%d" % commandes.size())
	if not sans_touche.is_empty():
		_ajouter(INFO, "Électronique", "%s sans touche" % _noms(sans_touche),
			"Dans le jeu, on clique dessus depuis le cockpit (vue intérieure, touche V).", "%d" % sans_touche.size(), _groupe(sans_touche))
	if elements.slice(nb_avant).all(func(e): return e["niveau"] == INFO or e["niveau"] == OK):
		_ajouter(OK, "Électronique", "Électronique : %s, %s, tout est relié" % [_pluriel(c.ordre.size(), "commande"), _pluriel(c.fils.size(), "fil")],
			"Chaque bouton et chaque levier a du courant et commande quelque chose, et aucune touche n'est prise deux fois.", "%d" % c.fils.size())


## (09/12) Ce que la taille d'un appareil permet : un bouton trop petit pour ce qu'il allume, un ordinateur qui a
## plus d'appareils que ses ports n'en acceptent.
func _capacites(c) -> void:
	for id in c.ordre:
		var comp: Dictionary = c.composants[id]
		match String(comp["type"]):
			"bouton":
				# on le ferme pour de faux, sur une copie des circuits, et on mesure ce qui passe
				var essai = load("res://scripts/physique/circuits.gd").pour(analyse.plan)
				if essai == null or not essai.composants.has(id):
					continue
				var b: Dictionary = essai.composants[id]
				b["appuye"] = String(b["mode"]) != "poussoir_coupe"
				b["enclenche"] = true
				essai._calculer()
				var i := float(b["courant"])
				if i > float(comp["calibre_a"]):
					_ajouter(AVERTIT, "Électronique", "%s trop petit" % analyse.nom_element(id),
						"Fermé, il laisserait passer %s A pour %s A permis%s. Agrandis-le dans sa fiche (réglage Taille)." % [
							Analyse.nombre(i, 1), Analyse.nombre(float(comp["calibre_a"]), 1),
							" : il brûlerait" if i > 2.0 * float(comp["calibre_a"]) else " : il chaufferait"], "", {"genre": "ajout", "id": id})
			"ordinateur":
				var p: Dictionary = analyse.piece(id + "/contact")
				if p.is_empty():
					continue
				var ports := int(p.get("ports", 2))
				var r: Dictionary = c.reseau_de(id)
				var n := (r["propulseurs"] as Array).size() + (r["capteurs"] as Array).size()
				if n > ports * Pieces.APPAREILS_PAR_PORT:
					_ajouter(AVERTIT, "Électronique", "%s débordé" % analyse.nom_element(id),
						"Ses câbles de données mènent à %d appareils, mais ses %d ports n'en acceptent que %d. Agrandis-le (réglage Taille) ou ajoute un autre ordinateur." % [
							n, ports, ports * Pieces.APPAREILS_PAR_PORT], "%d" % n, {"genre": "ajout", "id": id})


## « Bouton 1 », « 3 commandes ».
func _noms(liste: Array) -> String:
	if liste.size() == 1:
		return analyse.nom_element(String(liste[0]["id"]))
	return _pluriel(liste.size(), "commande")


func _touches_du_jeu() -> Dictionary:
	var ed = Edition.new({}, "")
	return ed.touches_du_jeu()


## La rotation maximale sur chaque axe si aucun propulseur n'était relié par un fil (même calcul que la
## physique : scripts/physique/vaisseau_physique.gd, _preparer_repartition).
func _couple_max_sans_fils() -> Vector3:
	var plus := Vector3.ZERO
	var moins := Vector3.ZERO
	for t in v.rcs:
		var k: int = t["axe"]
		if k < 0:
			continue
		var cpl: float = (t["position"] as Vector3 - v.centre_gravite).cross(t["direction"])[k] * float(t["poussee_max"])
		if int(t["signe"]) > 0:
			plus[k] += maxf(0.0, cpl)
		else:
			moins[k] += maxf(0.0, -cpl)
	return Vector3(minf(plus.x, moins.x), minf(plus.y, moins.y), minf(plus.z, moins.z))


# =====================================================================
# SYMÉTRIE (pour information)
# =====================================================================
func _symetrie() -> void:
	var s: Dictionary = analyse.symetrie()
	var x := float(s["cg_x"])
	if absf(x) >= 0.05:
		_ajouter(INFO, "Symétrie", "Centre de gravité %s %s" % [Analyse.longueur_txt(absf(x)), "à droite" if x > 0.0 else "à gauche"],
			"Il est plus lourd d'un côté : les propulseurs devront compenser (voir la page Symétrie).", Analyse.longueur_txt(absf(x)))
	var elts: Array = (s["elements"] as Array).map(func(e): return {"genre": e["genre"], "id": e["id"]})
	if not elts.is_empty():
		_ajouter(INFO, "Symétrie", "%s sans jumelle" % _pluriel(elts.size(), "pièce"),
			"Pas forcément une erreur (le chasseur a le levier des gaz à gauche, le manche à droite, et ses deux buses de montée ne sont pas tout à fait en miroir).",
			"%d" % elts.size(), _groupe(elts))


# =====================================================================
# AFFICHAGE (tuile, page de l'atelier, fenêtre)
# =====================================================================
## La tuile du tableau ingénieur : [titre, valeur, détail, couleur de la valeur].
func tuile() -> Array:
	var nb := nombre_de(BLOQUE)
	var na := nombre_de(AVERTIT)
	var detail := "≈ %d images/s sur ton PC · dessin %s %% du chasseur" % [roundi(float(charge.get("ips", 0.0))), Analyse.nombre(100.0 * float(charge.get("part", 0.0)))] if not charge.is_empty() else "plan illisible"
	if nb > 0:
		return ["AVANT LE VOL", "BLOQUÉ", "%s · %s" % [_pluriel(nb, "blocage"), detail], couleur(BLOQUE)]
	if na > 0:
		return ["AVANT LE VOL", _pluriel(na, "avertissement"), detail, couleur(AVERTIT)]
	return ["AVANT LE VOL", "prêt", detail, couleur(OK)]


static func couleur(niveau: String) -> Color:
	match niveau:
		BLOQUE:
			return Color(1.0, 0.42, 0.38)
		AVERTIT:
			return Color(1.0, 0.72, 0.28)
		OK:
			return Color(0.42, 0.86, 0.55)
	return Color(0.58, 0.63, 0.71)


static func symbole(niveau: String) -> String:
	match niveau:
		BLOQUE:
			return "✕"
		AVERTIT:
			return "⚠"
		OK:
			return "✓"
	return "•"


## La page détaillée (fiche de l'atelier) : une section par catégorie.
func fiche() -> Dictionary:
	var nb := nombre_de(BLOQUE)
	var na := nombre_de(AVERTIT)
	var etat := "prêt à voler" if nb == 0 and na == 0 else (("BLOQUÉ : %s" % _pluriel(nb, "blocage")) if nb > 0 else _pluriel(na, "avertissement"))
	var lignes := [["Résultat", etat]]
	if not charge.is_empty():
		var c: Dictionary = charge["compte"]
		lignes.append(["Vitesse du PC", "≈ %d images/s (estimation ; le chasseur : %d)" % [roundi(float(charge["ips"])), roundi(IPS_REFERENCE)]])
		lignes.append(["Dessin", "%s %% du chasseur : %s surfaces, %s triangles%s" % [Analyse.nombre(100.0 * float(charge["part"])),
			Analyse.nombre(charge["surfaces"]), Analyse.nombre(charge["triangles"]),
			(", %s" % _pluriel(int(c["vitres"]), "vitre")) if int(c["vitres"]) > 0 else ""]])
		lignes.append(["Pièces posées", "%d (limite prévue : %d)" % [int(charge["pieces_posees"]), PIECES_POSEES_MAX]])
		var tl: Vector3 = charge["taille"]
		lignes.append(["Taille", "%s × %s × %s m (longueur prévue : %d m au plus)" % [Analyse.nombre(tl.z, 1), Analyse.nombre(tl.x, 1),
			Analyse.nombre(tl.y, 1), roundi(LONGUEUR_MAX)]])
	var sections := []
	for cat in CATEGORIES:
		var liste := []
		for e in elements:
			if e["categorie"] != cat:
				continue
			var l := Analyse.ligne_liste("%s  %s" % [symbole(e["niveau"]), e["titre"]], String(e["valeur"]), -1.0, e["choix"])
			l["detail"] = e["texte"]
			l["couleur"] = couleur(e["niveau"])
			liste.append(l)
		if not liste.is_empty():
			sections.append({"titre": String(cat).to_upper(), "liste": liste})
	return {"titre": "Contrôle avant le vol", "sous_titre": "ce que le jeu vérifie avant « Lancer »",
		"lignes": lignes, "sections": sections,
		"note": "✕ bloque le départ (ce qui casserait le jeu) · ⚠ avertit (une fenêtre s'ouvre, tu peux partir quand même) · • pour information · ✓ va bien.\nLes images par seconde sont estimées à partir du chasseur de départ sur ton PC (environ 60) : à vérifier en vol avec le compteur en haut à droite. Clique sur une ligne pour voir les pièces concernées."}


## La fenêtre « Contrôle avant le vol » (atelier : Lancer ; accueil : Jouer), sur un fond assombri qui
## couvre l'écran : ce qui bloque ou avertit, expliqué. boutons : [[texte, Callable, principal (bool)]].
func fenetre(boutons: Array, note := "") -> Control:
	var fond := ColorRect.new()
	fond.name = "FenetreControle"
	fond.color = Color(0, 0, 0, 0.45)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	fond.mouse_filter = Control.MOUSE_FILTER_STOP
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.add_child(centre)
	var b := bloque()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.boite(Color(Style.FOND_CLAIR, 0.98), couleur(BLOQUE if b else AVERTIT), 8, 18.0))
	centre.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size = Vector2(560, 0)
	p.add_child(v)
	v.add_child(Style.label("CONTRÔLE AVANT LE VOL", 12, Style.TEXTE_DOUX))
	var na := nombre_de(AVERTIT)
	v.add_child(_texte("Le vol ne peut pas partir" if b else ("Avant de partir, " + ("un point à savoir" if na == 1 else "%d points à savoir" % na)),
		Color.WHITE, 22))
	if b:
		v.add_child(_texte("Ce qui est en rouge casserait le jeu : corrige-le dans l'atelier, puis relance.%s" % (
			"" if na == 0 else " Le reste est un avertissement."), Style.TEXTE_DOUX, 13))
	var defil := ScrollContainer.new()
	defil.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defil.custom_minimum_size = Vector2(0, mini(80 * a_montrer().size(), 420))
	v.add_child(defil)
	var liste := VBoxContainer.new()
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	liste.add_theme_constant_override("separation", 12)
	defil.add_child(liste)
	for e in a_montrer():
		var bloc := VBoxContainer.new()
		bloc.add_theme_constant_override("separation", 2)
		bloc.add_child(_texte("%s  %s" % [symbole(e["niveau"]), e["titre"]], couleur(e["niveau"]), 16))
		bloc.add_child(_texte(String(e["texte"]), Style.TEXTE, 13))
		liste.add_child(bloc)
	if not charge.is_empty():
		v.add_child(_texte("Estimation : ≈ %d images par seconde sur ton PC.%s" % [roundi(float(charge["ips"])),
			(" " + note) if note != "" else ""], Style.TEXTE_DOUX, 12))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
	for bt in boutons:
		var bouton: Button = Style.bouton_principal(String(bt[0]), 16) if bool(bt[2]) else Style.bouton(String(bt[0]), 14)
		bouton.name = "Bouton_" + String(bt[0]).replace(" ", "_")
		bouton.pressed.connect(bt[1])
		h.add_child(bouton)
	return fond


static func _texte(texte: String, c: Color, taille: int) -> Label:
	var l := Style.label(texte, taille, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(520, 0)
	return l
