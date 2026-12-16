extends Node
## Tests de l'atelier, étape 1 : le PLAN du vaisseau (scripts/atelier/plan.gd), son catalogue de pièces
## (scripts/atelier/catalogue.gd), et la physique construite à partir du plan.
## Étape 2 : l'écran de l'atelier (tableau ingénieur, catalogue, fiches, caméra, choix d'une pièce dans la
## vue 3D), le départ posé au sol devant le hangar, et le passage accueil / atelier / jeu.
## Étape 3 : construire. Pièces toutes faites (scripts/atelier/pieces_toutes_faites.gd), édition du plan
## (scripts/atelier/edition.gd : poser, symétrie, régler, enlever, annuler / refaire, enregistrer), dessin
## partagé atelier / jeu (scripts/dessin_vaisseau.gd), et dans l'écran : poser à la souris, pièces qui
## flottent, « Lancer » refusé.
## Étape 4 : l'analyse ingénieur (scripts/atelier/analyse.gd : répartition des masses, poussées et couple
## axe par axe, défauts de symétrie, analyse d'une sélection et « le vaisseau sans elle »), et dans l'écran :
## plusieurs pièces à la fois (Ctrl + clic), tuiles cliquables, flèche du couple, salle à part.
## Étape 5 : le jeu dessine TOUT le plan (scripts/dessin_vaisseau.gd : pièces faites à la main, vraies vitres,
## pièces posées fusionnées par matière, compte de ce que la carte graphique dessine) et le CONTRÔLE AVANT LE
## VOL (scripts/atelier/controle_vol.gd : vitesse du PC, lumière, au sol, en vol, symétrie), et dans l'écran :
## la tuile AVANT LE VOL, sa page, la fenêtre de « Lancer » (atelier) et de « Jouer » (accueil).
## Étape 6 : l'armature (poutres, connecteurs, panneaux). Étape 7 : les PIÈCES MOBILES générales (chaînes
## d'articulations, masses et roues qui suivent, moment cinétique gardé, pièces toutes faites mobiles, dessin
## qui suit, analyse, contrôle) et dans l'écran : poser sur un battant, « Mouvements », la page.
## Ligne de commande :
##   Godot_console.exe --headless --path . res://scenes/tests_atelier.tscn
## Les valeurs « d'avant » viennent du code d'avant l'atelier (vaisseau écrit en dur), gardées dans
## outils/plan/ancien_code_v27.json : le vaisseau construit par le plan doit faire la même chose.

const Plan = preload("res://scripts/atelier/plan.gd")
const Catalogue = preload("res://scripts/atelier/catalogue.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const Aerodynamique = preload("res://scripts/physique/aerodynamique.gd")
const ANCIEN := "res://outils/plan/ancien_code_v27.json"
const Analyse = preload("res://scripts/atelier/analyse.gd")
const CameraAtelier = preload("res://scripts/atelier/camera_atelier.gd")
const Partie = preload("res://scripts/partie.gd")
const Atmosphere = preload("res://scripts/physique/atmosphere.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const DessinVaisseau = preload("res://scripts/dessin_vaisseau.gd")
const ModeleVaisseau = preload("res://scripts/modele_vaisseau.gd")
const AtelierScript = preload("res://scripts/atelier/atelier.gd")
const ControleVol = preload("res://scripts/atelier/controle_vol.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const Vignettes = preload("res://scripts/atelier/vignettes.gd")
const Objets = preload("res://scripts/lumiere/objets.gd")
const VieABord = preload("res://scripts/physique/vie_a_bord.gd")
const Capteurs = preload("res://scripts/physique/capteurs.gd")
const Circuits = preload("res://scripts/physique/circuits.gd")
const Commandes = preload("res://scripts/commandes.gd")
const AirCoque = preload("res://scripts/physique/air_coque.gd")
const Cockpits = preload("res://scripts/atelier/cockpits.gd")
const SCENE_ACCUEIL := "res://scenes/accueil.tscn"
const DOSSIER_ESSAI := "user://essais_atelier_etape3/"
const SCENE_ATELIER := "res://scenes/atelier.tscn"
## Mêmes valeurs que scripts/jeu.gd (le test ne charge pas le jeu, trop lourd)
const RAYON_PLANETE := 6371000.0
const GRAVITE_SURFACE := 3.986004418e14 / (6371000.0 * 6371000.0)
const DUREE_JOUR := 86164.0905
const Piste = preload("res://scripts/piste.gd")
const LIEU_HANGAR := Piste.CENTRE
const VERS_SOLEIL := Vector3(1.0, 0.25, 0.2)

## Rôles des 22 petits propulseurs dans l'ancien code (écrits à la main) : [axe, signe]
const ROLES_ANCIENS := {
	"nez bas": [0, 1], "queue haut": [0, 1], "nez haut": [0, -1], "queue bas": [0, -1],
	"nez droit": [1, 1], "queue gauche": [1, 1], "nez gauche": [1, -1], "queue droit": [1, -1],
	"bout aile haut droit": [2, 1], "bout aile bas gauche": [2, 1], "bout aile haut gauche": [2, -1],
	"bout aile bas droit": [2, -1],
}

var reussis := 0
var rates := 0
var ancien := {}


func _ready() -> void:
	var f := FileAccess.open(ANCIEN, FileAccess.READ)
	if f != null:
		var d = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			ancien = d
	_tests_plan()
	_tests_ensembles()
	_tests_erreurs()
	_tests_vaisseau()
	_tests_pose_au_sol()
	_tests_piste()
	_tests_analyse()
	_tests_camera()
	_tests_partie()
	_tests_pieces_toutes_faites()
	_tests_edition()
	_tests_fichiers()
	_tests_dessin()
	_tests_vaisseaux_limites()
	_tests_pose_calcul()
	_tests_analyse_etape4()
	_tests_dessin_etape5()
	_tests_controle_vol()
	_tests_armature()
	_tests_pieces_mobiles()
	_tests_vie_a_bord()
	_tests_ordinateurs()
	_tests_nouveau_vaisseau()
	_tests_capteurs()
	_tests_de_a_a_z()
	_tests_electronique()
	_tests_appareils()
	_tests_sterne_et_peinture()
	_tests_cockpits()
	_tests_moteurs_chasseur()
	# l'écran de l'atelier s'ouvre sur le chasseur de départ, et ce que les tests enregistrent ne touche pas
	# aux vaisseaux ni au dernier vaisseau ouvert du joueur
	var partie_avant = Engine.get_meta("partie") if Engine.has_meta("partie") else null
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	Engine.set_meta("partie", {"plan": Plan.PLAN_PAR_DEFAUT, "depart": "", "plan_lu": true})
	await _tests_ecran_atelier()
	await _tests_ecran_etape3()
	await _tests_ecran_etape4()
	await _tests_ecran_etape5()
	await _tests_ecran_etape6()
	await _tests_ecran_etape7()
	await _tests_ecran_etape8()
	await _tests_ecran_nouveau()
	await _tests_ecran_electronique()
	if partie_avant != null:
		Engine.set_meta("partie", partie_avant)
	else:
		Engine.remove_meta("partie")
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	elif FileAccess.file_exists(Partie.FICHIER):
		DirAccess.remove_absolute(Partie.FICHIER)
	_vider_dossier(DOSSIER_ESSAI)
	print("=== Atelier : %d / %d réussis ===" % [reussis, reussis + rates])
	get_tree().quit(0 if rates == 0 else 1)


func _resultat(ok: bool, nom: String, detail: String) -> void:
	if ok:
		reussis += 1
		print("[OK] %s : %s" % [nom, detail])
	else:
		rates += 1
		print("[ÉCHEC] %s : %s" % [nom, detail])


static func _v(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


# =====================================================================
# 1. LE PLAN DU CHASSEUR
# =====================================================================
## La masse du chasseur de départ : 8 534,6 kg, plus ses fils posés d'office (09/12 : 1,2 kg ; la batterie et
## l'ordinateur de bord sont sortis de la masse d'avionique, qui les comptait déjà).
const MASSE_CHASSEUR := 8535.8
## Les pièces posées d'office sur le chasseur (09/12) : la batterie de bord et l'ordinateur de bord.
const AJOUTS_DEPART := 2


## Les pièces posées à la main (sans celles posées d'office dans la baie d'avionique).
static func _poses(ed) -> Array:
	return ed.ajouts().filter(func(e): return not bool(e.get("dedans", false)))


func _tests_plan() -> void:
	var p = Plan.new()
	var lu: bool = p.charger(Plan.PLAN_PAR_DEFAUT)
	var compte := {}
	for q in p.pieces:
		compte[q["type"]] = int(compte.get(q["type"], 0)) + 1
	var ok: bool = lu and p.valide() and p.pieces.size() == 187 and compte.get("batterie", 0) == 1 and compte.get("ordinateur", 0) == 1 and compte.get("fil", 0) == 30 \
		and int(p.donnees["version"]) == 6 and compte.get("moteur", 0) == 7 and compte.get("propulseur", 0) == 22 \
		and compte.get("roue", 0) == 3 and compte.get("contact_coque", 0) == 31 and compte.get("surface_air", 0) == 14 \
		and p.articulations.size() == 7
	_resultat(ok, "Le plan du chasseur se lit",
		"%d pièces (%s), %d pièces mobiles, erreurs : %s." % [p.pieces.size(), str(compte), p.articulations.size(),
			"aucune" if p.erreurs.is_empty() else "; ".join(p.erreurs)])

	# masse, centre de gravité, inertie : recalculés à la main (Huygens, en double précision) et comparés
	var mp: Dictionary = p.proprietes_masse()
	var m := 0.0
	var sx := 0.0
	var sy := 0.0
	var sz := 0.0
	# (09/12 : avec la batterie, l'ordinateur de bord et les fils posés d'office : leur masse est dans masse_calculee)
	for q in p.pieces:
		var mi := float(q.get("masse_kg", 0.0)) if q["type"] in ["structure", "masse"] else float(q["masse_calculee"]["masse"])
		var c := _v(q["centre"]) if q["type"] in ["structure", "masse"] else (q["masse_calculee"]["centre"] as Vector3)
		m += mi
		sx += mi * c.x
		sy += mi * c.y
		sz += mi * c.z
	var g := Vector3(sx / m, sy / m, sz / m)
	var izz := 0.0
	for q in p.pieces:
		var mi2 := float(q.get("masse_kg", 0.0)) if q["type"] in ["structure", "masse"] else float(q["masse_calculee"]["masse"])
		if mi2 <= 0.0:
			continue
		var c := (_v(q["centre"]) if q["type"] in ["structure", "masse"] else (q["masse_calculee"]["centre"] as Vector3)) - g
		var propre: Array = q.get("inertie_propre", [0, 0, 0, 0, 0, 0]) if q["type"] in ["structure", "masse"] else q["masse_calculee"]["inertie"]
		izz += float(propre[2]) + mi2 * (c.x * c.x + c.y * c.y)
	var ib: Basis = mp["inertie"]
	var sym := absf(ib.x.y - ib.y.x) < 1e-6 and absf(ib.x.z - ib.z.x) < 1e-6 and absf(ib.y.z - ib.z.y) < 1e-6
	# tenseur « défini positif » (toute rotation coûte de l'énergie) : mineurs principaux positifs
	var d1 := ib.x.x
	var d2 := ib.x.x * ib.y.y - ib.x.y * ib.x.y
	var d3 := ib.determinant()
	var cg: Vector3 = mp["centre"]
	ok = absf(float(mp["masse"]) - m) < 1e-6 and (cg - g).length() < 1e-5 and absf(ib.z.z - izz) < 0.05 * 1.0 \
		and absf(float(mp["masse"]) - MASSE_CHASSEUR) < 0.3 and absf(cg.z - 1.4367) < 0.001 and absf(cg.x) < 0.001 \
		and sym and d1 > 0.0 and d2 > 0.0 and d3 > 0.0 and absf(ib.x.x - 68711.0) < 100.0 and absf(ib.y.y - 83462.0) < 100.0 \
		and absf(ib.z.z - 21141.0) < 100.0 and absf(ib.x.y) < 50.0 and absf(ib.x.z) < 50.0 and absf(ib.y.z) < 50.0
	_resultat(ok, "Masse, centre de gravité et inertie calculés à partir des pièces",
		"%.1f kg (refait à la main : %.1f), centre de gravité (%.4f ; %.4f ; %.4f) m, inertie tangage %.0f, lacet %.0f, roulis %.0f kg·m² (roulis refait à la main : %.0f), croisés %.1f / %.1f / %.1f, symétrique : %s." % [
			float(mp["masse"]), m, cg.x, cg.y, cg.z, ib.x.x, ib.y.y, ib.z.z, izz, ib.x.y, ib.x.z, ib.y.z, "oui" if sym else "non"])

	# masse par matière (pour la fiche de chaque pièce, plus tard dans l'atelier)
	var pm: Dictionary = mp["masse_par_matiere"]
	var somme := 0.0
	for k in pm:
		somme += float(pm[k])
	ok = absf(somme - float(mp["masse"])) < 1e-6 and pm.has("composite_carbone") and absf(float(pm["composite_carbone"]) - 1480.7) < 1.0
	_resultat(ok, "Masse par matière", str(pm))

	# poutre et plaque : formules connues (barre pleine m·L²/12, plaque m·(a²+b²)/12)
	var poutre := {"type": "poutre", "matiere": "titane", "position": [0, 0, 0], "longueur_m": 2.0, "largeur_m": 0.1,
		"hauteur_m": 0.1}
	var mpo: Dictionary = Catalogue.masse_piece(poutre)
	var m_att := 4430.0 * 2.0 * 0.01
	var i_att := m_att / 12.0 * (0.01 + 4.0)
	var poutre_y := poutre.duplicate()
	poutre_y["rotation_deg"] = [0.0, 90.0, 0.0]   # couchée le long de X
	var mpy: Dictionary = Catalogue.masse_piece(poutre_y)
	var plaque := {"type": "plaque", "matiere": "aluminium", "position": [1, 2, 3], "longueur_m": 2.0, "largeur_m": 1.0,
		"epaisseur_m": 0.01}
	var mpl: Dictionary = Catalogue.masse_piece(plaque)
	var m_pl := 2700.0 * 0.02
	ok = absf(float(mpo["masse"]) - m_att) < 1e-9 and absf(float(mpo["inertie"][0]) - i_att) < 1e-6 \
		and absf(float(mpo["inertie"][2]) - m_att / 6.0 * 0.01) < 1e-6 \
		and absf(float(mpy["inertie"][1]) - i_att) < 1e-3 and absf(float(mpy["inertie"][2]) - i_att) < 1e-3 \
		and absf(float(mpl["masse"]) - m_pl) < 1e-9 and absf(float(mpl["inertie"][1]) - m_pl / 12.0 * 5.0) < 1e-6 \
		and (mpl["centre"] as Vector3) == Vector3(1, 2, 3)
	_resultat(ok, "Poutre et plaque : masse et inertie",
		"Poutre de titane 2 m × 10 cm × 10 cm : %.1f kg (attendu %.1f), inertie de travers %.3f kg·m² (attendu %.3f), couchée sur X : %.3f / %.3f. Plaque d'aluminium 2 m × 1 m × 1 cm : %.1f kg, %.3f kg·m² (attendu %.3f)." % [
			float(mpo["masse"]), m_att, float(mpo["inertie"][0]), i_att, float(mpy["inertie"][1]), float(mpy["inertie"][2]),
			float(mpl["masse"]), float(mpl["inertie"][1]), m_pl / 12.0 * 5.0])

	# sauvegarde et relecture : même plan, mêmes masses
	var chemin := "user://essai_plan_atelier.json"
	var err: Error = p.sauver(chemin)
	var p2 = Plan.new()
	var relu: bool = p2.charger(chemin)
	var mp2: Dictionary = p2.proprietes_masse()
	ok = err == OK and relu and p2.pieces.size() == p.pieces.size() and absf(float(mp2["masse"]) - float(mp["masse"])) < 1e-9 \
		and (mp2["centre"] as Vector3).is_equal_approx(mp["centre"]) and (mp2["inertie"] as Basis).is_equal_approx(mp["inertie"])
	_resultat(ok, "Sauvegarde et relecture du plan", "Écrit puis relu : %d pièces, %.1f kg." % [p2.pieces.size(), float(mp2["masse"])])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(chemin))


# =====================================================================
# 2. LES SOUS-ENSEMBLES (une aile avec ses pièces, réutilisable)
# =====================================================================
func _aile_essai() -> Dictionary:
	# une petite « aile » : une plaque de carbone, un réacteur (masse), un propulseur au bout
	return {"pieces": [
		{"id": "panneau", "type": "plaque", "matiere": "composite_carbone", "position": [2.0, 0.0, 0.0],
			"longueur_m": 2.0, "largeur_m": 3.0, "epaisseur_m": 0.02},
		{"id": "reacteur", "type": "masse", "masse_kg": 300.0, "centre": [1.0, 0.0, 1.0]},
		{"id": "rcs", "type": "propulseur", "point": [3.5, 0.0, 0.0], "direction": [0.0, 1.0, 0.0], "poussee_n": 6000.0},
	]}


func _tests_ensembles() -> void:
	var aile := _aile_essai()
	var d := {"format": "plan-vaisseau", "version": 1, "nom": "essai", "commandes": {}, "pieces": [
		{"id": "corps", "type": "masse", "masse_kg": 1000.0, "centre": [0.0, 0.0, 0.0]},
		{"id": "aile_d", "type": "ensemble", "position": [0.5, 0.0, 0.0], "rotation_deg": [0.0, 0.0, 30.0],
			"pieces": aile["pieces"]},
		{"id": "aile_g", "type": "ensemble", "position": [-0.5, 0.0, 0.0], "rotation_deg": [0.0, 0.0, -30.0],
			"miroir_x": true, "pieces": aile["pieces"]},
	]}
	var p = Plan.new()
	var lu: bool = p.lire_dictionnaire(d)
	var par_id := {}
	for q in p.pieces:
		par_id[q["id"]] = q
	var rot := Catalogue.rotation([0.0, 0.0, 30.0])
	var att_rcs_d: Vector3 = Vector3(0.5, 0, 0) + rot * Vector3(3.5, 0, 0)
	var att_dir_d: Vector3 = rot * Vector3(0, 1, 0)
	var rcs_d: Dictionary = par_id.get("aile_d/rcs", {})
	var rcs_g: Dictionary = par_id.get("aile_g/rcs", {})
	var ok: bool = lu and p.pieces.size() == 7 and not rcs_d.is_empty() and not rcs_g.is_empty() \
		and (rcs_d["point"] as Vector3).is_equal_approx(att_rcs_d) and (rcs_d["direction"] as Vector3).is_equal_approx(att_dir_d) \
		and (rcs_g["point"] as Vector3).is_equal_approx(Vector3(-att_rcs_d.x, att_rcs_d.y, att_rcs_d.z)) \
		and (rcs_g["direction"] as Vector3).is_equal_approx(Vector3(-att_dir_d.x, att_dir_d.y, att_dir_d.z))
	_resultat(ok, "Sous-ensemble placé, tourné et retourné en miroir",
		"Aile droite (tournée de 30°) : propulseur en %s (attendu %s) ; aile gauche (miroir) : %s. Ids : %s." % [
			str(rcs_d.get("point", "?")), str(att_rcs_d), str(rcs_g.get("point", "?")), ", ".join(par_id.keys())])

	# masse : les deux ailes en miroir gardent le centre de gravité sur l'axe, et l'inertie est la même
	# que celle calculée pièce par pièce, sans sous-ensemble
	var mp: Dictionary = p.proprietes_masse()
	var plat := {"format": "plan-vaisseau", "version": 1, "commandes": {}, "pieces": [d["pieces"][0]]}
	for q in p.pieces:
		if q["id"] != "corps" and float(q["masse_calculee"]["masse"]) > 0.0:
			var mc: Dictionary = q["masse_calculee"]
			plat["pieces"].append({"id": q["id"], "type": "structure", "masse_kg": mc["masse"], "centre": [mc["centre"].x,
				mc["centre"].y, mc["centre"].z], "inertie_propre": mc["inertie"]})
	var p_plat = Plan.new()
	p_plat.lire_dictionnaire(plat)
	var mq: Dictionary = p_plat.proprietes_masse()
	var ib: Basis = mp["inertie"]
	ok = absf((mp["centre"] as Vector3).x) < 1e-5 and absf(ib.x.y) < 1e-3 and (ib.x - (mq["inertie"] as Basis).x).length() < 1e-3 \
		and absf(float(mp["masse"]) - (1000.0 + 2.0 * (300.0 + 1600.0 * 0.12))) < 1e-6
	_resultat(ok, "Sous-ensembles : masse et inertie",
		"%.1f kg, centre de gravité x = %.6f m (attendu 0 : ailes en miroir), produit croisé xy %.4f kg·m² (attendu 0)." % [
			float(mp["masse"]), (mp["centre"] as Vector3).x, ib.x.y])

	# un sous-ensemble sauvé seul (salle à part) puis réutilisé dans un autre plan, deux fois
	var chemin := "user://essai_aile_atelier.json"
	var fa := FileAccess.open(chemin, FileAccess.WRITE)
	fa.store_string(JSON.stringify({"format": "plan-vaisseau", "version": 1, "nom": "aile d'essai", "commandes": {},
		"pieces": aile["pieces"]}))
	fa.close()
	var d2 := {"format": "plan-vaisseau", "version": 1, "commandes": {}, "pieces": [
		{"id": "corps", "type": "masse", "masse_kg": 1000.0, "centre": [0.0, 0.0, 0.0]},
		{"id": "aile_d", "type": "ensemble", "plan": chemin, "position": [0.5, 0.0, 0.0], "rotation_deg": [0.0, 0.0, 30.0]},
		{"id": "aile_g", "type": "ensemble", "plan": chemin, "position": [-0.5, 0.0, 0.0], "rotation_deg": [0.0, 0.0, -30.0],
			"miroir_x": true},
	]}
	var p2 = Plan.new()
	var lu2: bool = p2.lire_dictionnaire(d2)
	var mp2: Dictionary = p2.proprietes_masse()
	ok = lu2 and p2.pieces.size() == 7 and absf(float(mp2["masse"]) - float(mp["masse"])) < 1e-9 \
		and (mp2["inertie"] as Basis).is_equal_approx(mp["inertie"])
	_resultat(ok, "Sous-ensemble sauvé à part et réutilisé",
		"Aile lue dans son propre fichier, posée deux fois : %d pièces, %.1f kg (comme le plan écrit d'un bloc : %.1f kg)." % [
			p2.pieces.size(), float(mp2["masse"]), float(mp["masse"])])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(chemin))


# =====================================================================
# 3. ERREURS LISIBLES
# =====================================================================
func _tests_erreurs() -> void:
	var cas := [
		[{"format": "image"}, "pas un plan de vaisseau"],
		[{"format": "plan-vaisseau", "version": 9}, "plus récent"],
		[{"format": "plan-vaisseau", "version": 1, "commandes": {}, "pieces": [{"id": "x", "type": "fusee"}]}, "type « fusee » inconnu"],
		[{"format": "plan-vaisseau", "version": 1, "commandes": {}, "pieces": [{"id": "x", "type": "moteur", "point": [0, 0, 0]}]},
			"réglage « direction » manquant"],
		[{"format": "plan-vaisseau", "version": 1, "commandes": {}, "pieces": [{"id": "x", "type": "poutre", "matiere": "bois",
			"position": [0, 0, 0], "longueur_m": 1, "largeur_m": 1, "hauteur_m": 1}]}, "matière « bois » inconnue"],
		[{"format": "plan-vaisseau", "version": 1, "commandes": {}, "pieces": [{"id": "x", "type": "masse", "masse_kg": 1,
			"centre": [0, 0, 0], "articulation": "charniere_fantome"}]}, "articulation « charniere_fantome » introuvable"],
		[{"format": "plan-vaisseau", "version": 1, "commandes": {}, "pieces": [{"id": "x", "type": "masse", "masse_kg": 1,
			"centre": [0, 0, 0]}, {"id": "x", "type": "masse", "masse_kg": 1, "centre": [0, 0, 0]}]}, "en double"],
	]
	var trouves := 0
	var details := PackedStringArray()
	for c in cas:
		var p = Plan.new()
		var lu: bool = p.lire_dictionnaire(c[0])
		var texte := "; ".join(p.erreurs)
		if not lu and texte.contains(String(c[1])):
			trouves += 1
		else:
			details.append("« %s » attendu, reçu « %s »" % [c[1], texte])
	_resultat(trouves == cas.size(), "Erreurs du plan expliquées en français",
		"%d / %d plans faux reconnus avec la bonne explication. %s" % [trouves, cas.size(), " ".join(details)])


# =====================================================================
# 4. LE VAISSEAU CONSTRUIT PAR LE PLAN FAIT COMME AVANT
# =====================================================================
func _tests_vaisseau() -> void:
	if ancien.is_empty():
		_resultat(false, "Valeurs de l'ancien code", "fichier %s illisible" % ANCIEN)
		return
	# a. positions, directions et poussées des 29 propulseurs, ailes ouvertes, à moitié, repliées, et pendant
	#    toute la séquence du vol vertical (moteurs de levage qui sortent, tuyère qui tourne)
	var ecart_pos := 0.0
	var ecart_dir := 0.0
	var ecart_p := 0.0
	var ecart_angle := 0.0
	var noms_ok := true
	for cfg in ancien["configurations"]:
		var v = VaisseauPhysique.new()
		v.ailes = float(cfg["ailes"])
		v.vertical = float(cfg["vertical"])
		v._placer_propulseurs()
		var tous: Array = v.moteurs + v.rcs
		var props: Array = cfg["propulseurs"]
		if tous.size() != props.size():
			noms_ok = false
			continue
		for i in props.size():
			var a: Dictionary = props[i]
			var t: Dictionary = tous[i]
			noms_ok = noms_ok and String(t["nom"]) == String(a["nom"]) and String(t["aile"]) == String(a["aile"])
			ecart_pos = maxf(ecart_pos, ((t["position"] as Vector3) - _v(a["position"])).length())
			ecart_dir = maxf(ecart_dir, ((t["direction"] as Vector3) - _v(a["direction"])).length())
			ecart_p = maxf(ecart_p, absf(float(t["poussee_max"]) - float(a["poussee_max"])))
		ecart_angle = maxf(ecart_angle, absf(v.angle_tuyere() - float(cfg["angle_tuyere"])))
		ecart_angle = maxf(ecart_angle, absf(v.sortie_levage() - float(cfg["sortie_levage"])))
		ecart_dir = maxf(ecart_dir, (v.direction_poussee() - _v(cfg["direction_poussee"])).length())
	for a in ancien["angles_ailes"]:
		var v = VaisseauPhysique.new()
		v.ailes = float(a)
		for nom in ancien["angles_ailes"][a]:
			ecart_angle = maxf(ecart_angle, absf(v.angle_aile(nom) - float(ancien["angles_ailes"][a][nom])))
	var ok := noms_ok and ecart_pos < 1e-5 and ecart_dir < 1e-5 and ecart_p < 1e-6 and ecart_angle < 1e-6
	_resultat(ok, "Moteurs et propulseurs placés comme avant",
		"7 configurations (ailes ouvertes, à moitié, repliées ; vol vertical à 20, 40, 70, 100 %%) : plus grand écart de position %.7f m, de direction %.7f, de poussée %.3f N, d'angle %.7f (attendu : rien). Noms et ailes : %s." % [
			ecart_pos, ecart_dir, ecart_p, ecart_angle, "identiques" if noms_ok else "DIFFÉRENTS"])

	# b. rôles des petits propulseurs trouvés par le calcul du couple = ceux écrits à la main avant
	var v = VaisseauPhysique.new()
	var differents := PackedStringArray()
	var effets := PackedStringArray()
	var buse_max := 0.0
	var rotation_min := INF
	for t in v.rcs:
		var att: Array = ROLES_ANCIENS.get(String(t["nom"]), [-1, 0])
		if int(t["axe"]) != int(att[0]) or int(t["signe"]) != int(att[1]):
			differents.append("%s (%d, %d au lieu de %d, %d)" % [t["nom"], t["axe"], t["signe"], att[0], att[1]])
		if int(t["axe"]) < 0:
			buse_max = maxf(buse_max, float(t["effet_rotation"]))
		else:
			rotation_min = minf(rotation_min, float(t["effet_rotation"]))
	_resultat(differents.is_empty(), "Rôle des petits propulseurs trouvé par le calcul",
		"22 propulseurs : %s. Effet de rotation des propulseurs qui tournent : %.2f au moins ; des buses : %.2f au plus (seuil %.1f)." % [
			"tous comme avant (12 qui tournent, 10 buses)" if differents.is_empty() else "DIFFÉRENTS : " + ", ".join(differents),
			rotation_min, buse_max, VaisseauPhysique.SEUIL_ROTATION])

	# c. rotation maximale et poussées maximales : comme avant (la rotation maximale vient de paires qui ne
	#    poussent pas : elle ne dépend pas du centre de gravité, qui a bougé de 6 mm avec le nouveau calcul)
	var cm := _v(ancien["configurations"][0]["couple_max"])
	var e_cm: float = (v.couple_max - cm).length() / cm.length()
	var pv_ancien := float(ancien["poussee_verticale_max"])
	ok = e_cm < 1e-4 and absf(v.poussee_avant_max - float(ancien["poussee_avant_max"])) < 1.0 \
		and v.poussee_verticale_max / pv_ancien > 0.98 and v.poussee_verticale_max / pv_ancien < 1.06
	# (29/11/2026 : le calcul des poussées cherche mieux l'équilibre des gros moteurs : en vol vertical il trouve
	#  environ 4 % de plus, toujours sans faire tourner le vaisseau ; « avant » était un peu en dessous du vrai maximum)
	_resultat(ok, "Rotation et poussée maximales comme avant",
		"Rotation maximale %.0f / %.0f / %.0f N·m (avant %.0f / %.0f / %.0f). Poussée vers l'avant %.0f kN (avant %.0f), en vol vertical %.1f kN (avant %.1f : le centre de gravité recalculé a bougé de 6 mm ; depuis le 29/11 le calcul trouve un peu plus)." % [
			v.couple_max.x, v.couple_max.y, v.couple_max.z, cm.x, cm.y, cm.z, v.poussee_avant_max / 1000.0,
			float(ancien["poussee_avant_max"]) / 1000.0, v.poussee_verticale_max / 1000.0, pv_ancien / 1000.0])

	# d. train et coque : roues, amortisseurs, hauteurs, empattement, braquage
	var sol: Dictionary = ancien["sol"]
	var e_sol := 0.0
	for k in 3:
		e_sol = maxf(e_sol, ((v.roues[k] as Vector3) - _v(sol["roues"][k])).length())
		e_sol = maxf(e_sol, absf(float(v.course_train[k]) - float(sol["course"][k])))
		e_sol = maxf(e_sol, absf(float(v.raideur_train[k]) - float(sol["raideur"][k])) / 1e5)
		e_sol = maxf(e_sol, absf(float(v.amorti_train[k]) - float(sol["amorti"][k])) / 1e5)
	for k in 6:
		e_sol = maxf(e_sol, ((v.coque_points[k] as Vector3) - _v(sol["coque"][k])).length())
	e_sol = maxf(e_sol, absf(v.hauteur_train - float(sol["hauteur_train"])))
	# (10/12/2026 : 25 points de coque en plus, bouts des ailes, dessus, flancs ; ailes ouvertes, le plus bas est
	# maintenant le bout des ailes du bas, 2,55 m sous le centre, au lieu du ventre à 1 m)
	e_sol = maxf(e_sol, absf(v.hauteur_ventre - 2.55))
	e_sol = maxf(e_sol, absf(v.empattement - float(sol["empattement"])))
	e_sol = maxf(e_sol, absf(v.braquage_max - float(sol["braquage_max"])))
	e_sol = maxf(e_sol, absf(v.vitesse_braquage - float(sol["vitesse_braquage"])))
	_resultat(e_sol < 1e-5 and v.roue_orientable == 0 and v.prise_points == 34, "Train et coque comme avant",
		"3 roues, 6 points de coque (+ 25 nouveaux) : plus grand écart %.7f. Hauteur train %.2f m, ventre %.2f m, empattement %.2f m (calculés à partir des pièces), roue orientable n° %d." % [
			e_sol, v.hauteur_train, v.hauteur_ventre, v.empattement, v.roue_orientable])

	# e. l'air : mêmes plaques, mêmes forces (sans rotation, la force ne dépend pas du centre de gravité)
	var aero = Aerodynamique.new()
	var e_f := 0.0
	var e_pt := 0.0
	var e_prise := 0.0
	for c in ancien["aero"]:
		var r: Array = aero.forces(_v(c["vent"]), Vector3.ZERO, 0.5, 300.0, float(c["ailes"]), float(c["train"]))
		var f_a := _v(c["force"])
		e_f = maxf(e_f, ((r[0] as Vector3) - f_a).length() / f_a.length())
		for k in (c["points"] as Array).size():
			e_pt = maxf(e_pt, (aero.prise_point[k] - _v(c["points"][k])).length())
			e_pt = maxf(e_pt, absf(aero.prise_surface[k] - float(c["surfaces"][k])))
			e_pt = maxf(e_pt, absf(aero.prise_corde[k] - float(c["cordes"][k])))
			e_pt = maxf(e_pt, absf(aero.prise_alpha[k] - float(c["alpha"][k])))
		for g in (c["prise_f"] as Array).size():
			e_prise = maxf(e_prise, (aero.prise_f[g] - _v(c["prise_f"][g])).length() / maxf(f_a.length(), 1.0))
	ok = e_f < 1e-5 and e_pt < 1e-5 and e_prise < 1e-5 and aero.prise_surfaces == 9 and aero.prise_plaques == 14
	_resultat(ok, "Air : mêmes plaques et mêmes forces",
		"6 vents (ailes ouvertes, à moitié, au quart, repliées ; train sorti) : écart de force %.8f (relatif), de plaque %.8f, par surface %.8f. %d surfaces, %d plaques." % [
			e_f, e_pt, e_prise, aero.prise_surfaces, aero.prise_plaques])

	# f. un autre plan donne un autre vaisseau : sans les 4 moteurs d'aile, plus léger de 1 520 kg (réacteurs)
	var d: Dictionary = (Plan.par_defaut().donnees as Dictionary).duplicate(true)
	var garde := []
	for q in d["pieces"]:
		if not (String(q["id"]).begins_with("moteur_haut") or String(q["id"]).begins_with("moteur_bas")
				or String(q["id"]).begins_with("Masse_reacteur_aile")):
			garde.append(q)
	d["pieces"] = garde
	var p2 = Plan.new()
	p2.lire_dictionnaire(d)
	var w = VaisseauPhysique.new(p2)
	ok = p2.valide() and w.moteurs.size() == 3 and absf(w.masse - (v.masse - 1520.0)) < 0.5 \
		and absf(w.poussee_avant_max - 200000.0) < 1.0 and w.centre_gravite.z > v.centre_gravite.z - 0.5
	_resultat(ok, "Un autre plan donne un autre vaisseau",
		"Plan sans les 4 moteurs d'aile : %d moteurs, %.1f kg (au lieu de %.1f), poussée vers l'avant %.0f kN (au lieu de %.0f), centre de gravité à %.3f m (au lieu de %.3f)." % [
			w.moteurs.size(), w.masse, v.masse, w.poussee_avant_max / 1000.0, v.poussee_avant_max / 1000.0,
			w.centre_gravite.z, v.centre_gravite.z])

	# g. la rotation suit l'inertie complète : moment cinétique conservé sans couple, même en tournant
	#    autour d'un axe quelconque (le vaisseau « vacille », l'énergie et le moment cinétique restent)
	v = VaisseauPhysique.new()
	v.gradient_gravite = false
	v.omega = Vector3(0.3, -0.2, 0.5)
	var l0: Vector3 = v.moment_cinetique_monde()
	var e0: float = 0.5 * v.omega.dot(v.tenseur_inertie * v.omega)
	for i in 1200:
		v._tourner(Vector3.ZERO, 1.0 / 120.0)
	var l1: Vector3 = v.moment_cinetique_monde()
	var e1: float = 0.5 * v.omega.dot(v.tenseur_inertie * v.omega)
	ok = (l1 - l0).length() < 1e-4 * l0.length() and absf(e1 - e0) < 1e-3 * e0
	_resultat(ok, "Rotation avec l'inertie complète",
		"10 s de rotation libre : moment cinétique %.1f → %.1f kg·m²/s (écart relatif %.8f), énergie %.1f → %.1f J." % [
			l0.length(), l1.length(), (l1 - l0).length() / l0.length(), e0, e1])


# =====================================================================
# ÉTAPE 2 — A. POSÉ AU SOL (atelier et départ « devant le hangar »)
# =====================================================================
## Un vaisseau sur la planète du jeu (sol lisse si relief est vide).
static func _vaisseau_planete(relief := Callable(), tourne := false):
	var v = VaisseauPhysique.new()
	v.gm = GRAVITE_SURFACE * RAYON_PLANETE * RAYON_PLANETE
	v.rayon_planete = RAYON_PLANETE
	v.relief = relief
	if tourne:
		v.omega_planete = TAU / DUREE_JOUR
		v.atmosphere = Atmosphere.new(RAYON_PLANETE, v.omega_planete)
	return v


## Position du centre de gravité dans le repère de la planète (qui tourne), en 64 bits.
static func _pos_planete(v) -> PackedFloat64Array:
	return v._vers_planete_64(v.px, v.py, v.pz)


## Vitesse par rapport au sol (m/s).
static func _vitesse_par_sol(v) -> float:
	return (Vector3(v.vx, v.vy, v.vz) - v.vitesse_sol(v.px, v.py, v.pz)).length()


## Laisse le vaisseau au repos pendant « secondes » ; renvoie le déplacement par rapport au sol (m).
static func _attendre_au_sol(v, secondes: float) -> float:
	var p0 := _pos_planete(v)
	for i in roundi(secondes * 240.0):
		v.commander(0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 240.0)
	var p1 := _pos_planete(v)
	return sqrt(pow(p1[0] - p0[0], 2) + pow(p1[1] - p0[1], 2) + pow(p1[2] - p0[2], 2))


## Plus petit écart entre le bas d'une roue (amortisseur écrasé) et le sol (m) : ≈ 0 quand il est posé.
static func _ecart_roues_sol(v) -> float:
	var b := Basis(v.orientation)
	var e := INF
	for k in v.roues.size():
		var bas: Vector3 = (v.roues[k] as Vector3) + Vector3(0.0, v.compression_roues[k], 0.0)
		var d: Vector3 = b * (bas - v.centre_gravite)
		# en 64 bits (un Vector3 à 600 km ne voit que des pas de 6 cm)
		var qx: float = v.px + d.x
		var qy: float = v.py + d.y
		var qz: float = v.pz + d.z
		e = minf(e, sqrt(qx * qx + qy * qy + qz * qz) - (v.rayon_planete + v.hauteur_sol(qx, qy, qz)))
	return e


func _verifier_pose(v, nom: String, endroit: String) -> void:
	var vit := _vitesse_par_sol(v)
	var e := _ecart_roues_sol(v)
	var impact: float = v.vitesse_impact   # le calage n'est pas un atterrissage : 0
	var comp_ok := true
	for k in v.roues.size():
		comp_ok = comp_ok and v.compression_roues[k] > 0.005 and v.compression_roues[k] < float(v.course_train[k])
	var derive := _attendre_au_sol(v, 5.0)
	var ok: bool = v.au_sol and not v.ecrase and vit < 0.01 and absf(e) < 0.03 and comp_ok and derive < 0.05 \
		and v.train == 1.0 and v.ailes == 0.0 and impact == 0.0
	_resultat(ok, nom, "%s : posé %s, écrasé %s, vitesse %.4f m/s par rapport au sol, roues à %.1f mm du sol, amortisseurs écrasés de %s cm, train sorti, ailes repliées, pas d'« impact » (%.1f) ; 5 s plus tard il a bougé de %.1f mm." % [
		endroit, v.au_sol, v.ecrase, vit, e * 1000.0, ", ".join(Array(v.compression_roues).map(func(x): return "%.1f" % (x * 100.0))),
		impact, derive * 1000.0])


func _tests_pose_au_sol() -> void:
	# a. sol lisse (comme dans le hangar de l'atelier)
	var v = _vaisseau_planete()
	v.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	_verifier_pose(v, "Posé au sol : sol lisse", "Pôle de la planète, sol plat")
	# b. sol bosselé et en pente (3°), planète qui tourne, avec l'air
	var bosses := func(x: float, y: float, z: float) -> float:
		var r := sqrt(x * x + y * y + z * z)
		var u := Vector3(x, y, z) / r
		return 0.35 * sin(u.x * 9000.0) * cos(u.z * 7000.0) + u.z * RAYON_PLANETE * tan(deg_to_rad(3.0))
	v = _vaisseau_planete(bosses, true)
	v.poser_au_sol(Vector3(0.2, 1.0, 0.1), Vector3(1.0, 0.0, -0.3), 2.0)
	_verifier_pose(v, "Posé au sol : bosses et pente", "Sol bosselé (±35 cm) en pente de 3°, planète qui tourne")
	# c. le vrai endroit du hangar, sur le vrai relief de la planète (partie C++ de la lumière)
	if not ClassDB.class_exists("ArbreLumiere"):
		_resultat(false, "Départ devant le hangar", "partie C++ de la planète absente : relief introuvable")
		return
	var arbre = ClassDB.instantiate("ArbreLumiere")
	arbre.configurer(RAYON_PLANETE, 7, 1024)   # même planète que le jeu (lumiere_jeu.gd : GRAINE 7)
	Piste.tracer(arbre)                        # avec sa piste, comme dans le jeu
	var relief := func(x: float, y: float, z: float) -> float: return arbre.hauteur_sol(PackedFloat64Array([x, y, z]))
	v = _vaisseau_planete(relief, true)
	v.poser_au_sol(LIEU_HANGAR, Piste.AXE, 2.0)
	var haut := Vector3(v.px, v.py, v.pz).normalized()
	var n: Vector3 = v.normale_sol(v.px, v.py, v.pz)
	var pente := rad_to_deg(haut.angle_to(n))
	var soleil := 90.0 - rad_to_deg(haut.angle_to(VERS_SOLEIL.normalized()))
	var altitude: float = sqrt(v.px * v.px + v.py * v.py + v.pz * v.pz) - RAYON_PLANETE
	var nez: Vector3 = -(Basis(v.orientation).z)
	var dos_au_soleil := nez.dot(VERS_SOLEIL.normalized()) < 0.0
	_resultat(pente < 4.0 and soleil > 20.0 and dos_au_soleil, "Départ devant le hangar : l'endroit",
		"Pente %.1f° sous le vaisseau, altitude %.0f m, Soleil à %.0f° au-dessus de l'horizon (de jour), nez à l'opposé du Soleil : %s." % [
			pente, altitude, soleil, dos_au_soleil])
	_verifier_pose(v, "Départ devant le hangar : posé", "Vrai relief de la planète")


## Fil « hangar et piste » (06/12/2026) : la piste d'atterrissage devant le hangar. Avant, le départ se
## faisait sur le sol naturel (bosses et cailloux de 1 à 2 m) : le vaisseau cassait en quelques mètres.
func _tests_piste() -> void:
	if not ClassDB.class_exists("ArbreLumiere"):
		_resultat(false, "Piste", "partie C++ de la planète absente")
		return
	var arbre = ClassDB.instantiate("ArbreLumiere")
	arbre.configurer(RAYON_PLANETE, 7, 1024)
	var brut = ClassDB.instantiate("ArbreLumiere")
	brut.configurer(RAYON_PLANETE, 7, 1024)
	Piste.tracer(arbre)
	var h := func(a, s: float, t: float) -> float:
		var d: Vector3 = Piste.direction(s, t, RAYON_PLANETE)
		return a.hauteur_sol(PackedFloat64Array([d.x, d.y, d.z]))
	# a. plate : pas une bosse, tous les mètres, au milieu et près des bords, de l'aire au bout de la piste
	var bosse := 0.0
	var bosse_brut := 0.0
	for t in [0.0, -20.0, 20.0]:
		var p1 := 0.0
		var p2 := 0.0
		var b1 := 0.0
		var b2 := 0.0
		for i in range(-100, int(Piste.PISTE_FIN) + 1):
			var v: float = h.call(arbre, float(i), t)
			var w: float = h.call(brut, float(i), t)
			if i >= -98:
				bosse = maxf(bosse, absf(v - 2.0 * p1 + p2))
				bosse_brut = maxf(bosse_brut, absf(w - 2.0 * b1 + b2))
			p2 = p1
			p1 = v
			b2 = b1
			b1 = w
	var h0: float = h.call(arbre, Piste.PISTE_DEBUT, 0.0)
	var h1: float = h.call(arbre, Piste.PISTE_FIN, 0.0)
	var pente := absf(h1 - h0) / (Piste.PISTE_FIN - Piste.PISTE_DEBUT)
	var travers := absf(float(h.call(arbre, 500.0, -24.0)) - float(h.call(arbre, 500.0, 24.0)))
	_resultat(bosse < 0.01 and pente <= Piste.PENTE_MAX + 1e-4 and travers < 0.05 and bosse_brut > 0.2, "Piste : sol plat",
		"Plus grande bosse (écart à la ligne droite d'un mètre à l'autre) %.1f mm sur la piste, contre %.0f cm au même endroit avant ; pente %.2f %% d'un bout à l'autre ; %.1f cm d'un bord à l'autre." % [
			bosse * 1000.0, bosse_brut * 100.0, pente * 100.0, travers * 100.0])
	# b. le reste de la planète n'a pas changé ; le talus est en pente douce
	var ecart_loin := 0.0
	for p in [[0.0, 400.0], [1000.0, -400.0], [2400.0, 0.0], [-450.0, 0.0]]:
		ecart_loin = maxf(ecart_loin, absf(float(h.call(arbre, p[0], p[1])) - float(h.call(brut, p[0], p[1]))))
	var talus := 0.0
	for s in [0.0, 500.0, 1000.0, 1500.0, 2000.0]:
		for cote in [-1.0, 1.0]:
			var t0: float = cote * Piste.PISTE_DEMI_LARGEUR if s > Piste.AIRE_FIN else cote * Piste.AIRE_DEMI_LARGEUR
			for k in 15:
				var ta: float = t0 + cote * k * 10.0
				talus = maxf(talus, absf(float(h.call(arbre, s, ta + cote * 10.0)) - float(h.call(arbre, s, ta))) / 10.0)
	_resultat(ecart_loin == 0.0 and talus < 0.35, "Piste : talus et reste du terrain",
		"Hors de la piste et de sa marge de %.0f m, le sol est exactement celui d'avant (écart %.3f m) ; talus le plus raide sur les côtés : %.0f %%." % [
			Piste.MARGE, ecart_loin, talus * 100.0])
	# c. rouler : 5 s de gaz à 10 % puis freins, dans l'axe, sans rien casser (avant, sur le sol naturel :
	#    cassé après 7 à 8 m, à 15 ou 30 % de gaz)
	var relief := func(x: float, y: float, z: float) -> float: return arbre.hauteur_sol(PackedFloat64Array([x, y, z]))
	var v = _vaisseau_planete(relief, true)
	v.poser_au_sol(LIEU_HANGAR, Piste.AXE, 2.0)
	var p0 := _pos_planete(v)
	var v_max := 0.0
	for i in roundi(20.0 * 240.0):
		var roule := i < 5 * 240
		v.frein = 0.0 if roule else 1.0
		v.commander(0.1 if roule else 0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 240.0)
		v_max = maxf(v_max, _vitesse_par_sol(v))
		if v.ecrase:
			break
	var p1 := _pos_planete(v)
	var dist := sqrt(pow(p1[0] - p0[0], 2) + pow(p1[1] - p0[1], 2) + pow(p1[2] - p0[2], 2))
	var lieu: PackedFloat64Array = arbre.lieu_piste(p1)
	_resultat(not v.ecrase and v.au_sol and dist > 100.0 and absf(lieu[1]) < 5.0 and _vitesse_par_sol(v) < 1.0,
		"Piste : rouler et freiner",
		"Gaz à 10 %% pendant 5 s puis freins : %.0f m parcourus jusqu'à %.0f km/h, arrêté à %.0f m du début de la piste, %.1f m du milieu ; écrasé %s." % [
			dist, v_max * 3.6, lieu[0] - Piste.PISTE_DEBUT, lieu[1], v.ecrase])


# =====================================================================
# ÉTAPE 2 — B. TABLEAU INGÉNIEUR, CATALOGUE, RECHERCHE, FICHES
# =====================================================================
func _tests_analyse() -> void:
	var a = Analyse.new()
	var v = VaisseauPhysique.new()
	var t: Dictionary = a.tableau()
	var ok: bool = absf(float(t["masse"]) - v.masse) < 0.001 and absf(float(t["masse"]) - MASSE_CHASSEUR) < 0.3 \
		and absf(float(t["poussee_avant"]) - 1.0e6) < 1.0 and int(t["moteurs_principaux"]) == 5 \
		and absf(float(t["poussee_verticale"]) - v.poussee_verticale_max) < 0.001 \
		and float(t["poussee_verticale"]) > 200000.0 and float(t["poussee_verticale"]) < 220000.0 \
		and bool(t["peut_decoller"]) and absf(float(t["poussee_poids"]) - 1.0e6 / (v.masse * 9.81)) < 1e-6
	_resultat(ok, "Tableau ingénieur = physique du jeu",
		"masse %.1f kg, poussée vers l'avant %.0f kN (5 moteurs), décollage vertical %.1f kN (× %.2f le poids), poussée / poids %.2f." % [
			t["masse"], float(t["poussee_avant"]) / 1000.0, float(t["poussee_verticale"]) / 1000.0, t["rapport_vertical"], t["poussee_poids"]])
	var tu: Array = a.tuiles()
	ok = tu.size() == 8 and String(tu[0][1]) == Analyse.nombre(v.masse, 1) + " kg" and String(tu[1][1]) == "1 000 kN"
	_resultat(ok, "Tuiles du tableau", " | ".join(tu.map(func(x): return "%s : %s" % [x[0], x[1]])))
	# couple : la poussée des 5 moteurs passe presque par le centre de gravité, les propulseurs compensent
	var c: Vector3 = t["couple_moteurs"]
	ok = float(t["decalage_poussee"]) < 0.05 and bool(t["couple_compense"])
	_resultat(ok, "Couple des moteurs", "%.0f N·m : poussée à %.1f cm du centre de gravité, compensée par les propulseurs : %s." % [
		c.length(), float(t["decalage_poussee"]) * 100.0, t["couple_compense"]])
	# chaque pièce dans une seule catégorie, et les bonnes au bon endroit
	var pc: Dictionary = a.pieces_par_categorie()
	var total := 0
	var vus := {}
	var doublon := false
	for k in pc:
		total += (pc[k] as Array).size()
		for i in pc[k]:
			doublon = doublon or vus.has(i)
			vus[i] = true
	ok = total == a.plan.pieces.size() and not doublon and (pc["moteurs"] as Array).has("moteur_central") \
		and (pc["propulseurs"] as Array).filter(func(i): return a.piece(i)["type"] == "propulseur").size() == v.rcs.size() and (pc["ailes"] as Array).has("Aile_haut_gauche") \
		and (pc["train"] as Array).has("Roue_avant") and (pc["cockpit"] as Array).has("Verriere")
	_resultat(ok, "Catégories du catalogue", " · ".join(Analyse.CATEGORIES.map(func(x): return "%s %d" % [x[1], (pc[x[0]] as Array).size()])))
	# recherche : sans accents, plusieurs mots, rien trouvé
	var trouve := func(r: String) -> Array: return a.plan.pieces.filter(func(p): return a.correspond(p["id"], r)).map(func(p): return p["id"])
	var r1: Array = trouve.call("tuyere")
	var r2: Array = trouve.call("Tuyère")
	var r3: Array = trouve.call("aile haut gauche")
	var r4: Array = trouve.call("zzzz")
	var r5: Array = trouve.call("titane")
	ok = r1.size() > 0 and r1 == r2 and r3.has("Aile_haut_gauche") and not r3.has("Aile_bas_droit") and r4.is_empty() and r5.size() > 0
	_resultat(ok, "Recherche dans le catalogue", "« tuyere » %d pièces (= « Tuyère »), « aile haut gauche » %d, « titane » %d, « zzzz » %d." % [
		r1.size(), r3.size(), r5.size(), r4.size()])
	# fiches
	var f: Dictionary = a.fiche_piece("moteur_central")
	var texte := " ".join(f["lignes"].map(func(l): return "%s=%s" % [l[0], l[1]]))
	ok = String(f["titre"]) == "Poussée du moteur central" and texte.contains("200") and texte.contains("Poussée")
	_resultat(ok, "Fiche d'un moteur", "%s — %s" % [f["titre"], texte.left(160)])
	var rcs_id := String(v.rcs[0]["id"])
	f = a.fiche_piece(rcs_id)
	texte = " ".join(f["lignes"].map(func(l): return "%s=%s" % [l[0], l[1]]))
	ok = texte.contains("Rôle") and Analyse.role_propulseur(v.rcs[0]) != ""
	_resultat(ok, "Fiche d'un propulseur (rôle calculé)", "%s — rôle : %s" % [f["titre"], Analyse.role_propulseur(v.rcs[0])])
	f = a.fiche_piece("Fuselage")
	texte = " ".join(f["lignes"].map(func(l): return "%s=%s" % [l[0], l[1]]))
	ok = texte.contains("kg") and texte.contains("%")
	_resultat(ok, "Fiche d'une pièce de structure", "%s — %s" % [f["titre"], texte.left(160)])
	ok = Analyse.nombre(8534.6, 1) == "8 534,6" and Analyse.nombre(-0.5, 2) in ["−0,50", "-0,50"]
	_resultat(ok, "Nombres à la française", "%s ; %s ; %s" % [Analyse.nombre(8534.6, 1), Analyse.nombre(1.0e6), Analyse.nombre(-0.5, 2)])


# =====================================================================
# ÉTAPE 2 — C. CAMÉRA DE L'ATELIER
# =====================================================================
func _tests_camera() -> void:
	var c = CameraAtelier.new()
	add_child(c)
	c.cible = Vector3(0, 1.5, 0)
	c.distance = 20.0
	c.vue("face")
	var face: Vector3 = c.global_position
	c.vue("droite")
	var droite: Vector3 = c.global_position
	c.vue("dessus")
	var dessus: Vector3 = c.global_position
	# devant = −Z (le nez) ; vue de droite : caméra du côté +X ; dessus : au-dessus
	var ok: bool = face.z < -19.0 and absf(face.x) < 0.01 and droite.x > 19.0 and dessus.y > 21.0
	_resultat(ok, "Caméra : vues toutes faites", "face %s, droite %s, dessus %s" % [face.round(), droite.round(), dessus.round()])
	# jamais sous le sol, même en tirant vers le haut
	c.vue("trois_quarts")
	c.tourner(0.0, -5000.0)
	var bas: float = c.global_position.y
	c.vitesse = 4.0
	var d0: float = c.distance
	c.zoomer(1.0)
	var d1: float = c.distance
	c.vitesse = 0.25
	c.zoomer(1.0)
	var d2: float = c.distance
	ok = bas >= c.sol_min - 0.001 and d1 < d0 and absf(d0 / d1 - pow(1.12, 4.0)) < 1e-3 and absf(d1 / d2 - pow(1.12, 0.25)) < 1e-3
	_resultat(ok, "Caméra : sol et vitesse", "plus bas : %.2f m (limite %.2f) ; un cran de molette à ×4 : %.1f → %.1f m, à ×0,25 : → %.2f m" % [
		bas, c.sol_min, d0, d1, d2])
	# cadrer une boîte : tout est dans le champ
	c.vitesse = 1.0
	var boite := AABB(Vector3(-5, 0, -8), Vector3(10, 4, 16))
	c.cadrer(boite)
	var dedans := true
	for i in 8:
		var coin := boite.get_endpoint(i)
		var vers: Vector3 = (coin - c.global_position).normalized()
		dedans = dedans and rad_to_deg(vers.angle_to(c.direction())) < c.fov * 0.5 + 0.5
	_resultat(dedans, "Caméra : cadrer", "boîte de 10 × 4 × 16 m vue en entier à %.1f m" % c.distance)
	c.queue_free()


# =====================================================================
# ÉTAPE 2 — D. PASSAGE ENTRE LES ÉCRANS
# =====================================================================
## Scripts chargés par un script (preload / load de .gd), de proche en proche.
static func _scripts_charges(chemin: String, vus: Dictionary) -> void:
	if vus.has(chemin) or not FileAccess.file_exists(chemin):
		return
	vus[chemin] = true
	var texte := FileAccess.get_file_as_string(chemin)
	var re := RegEx.new()
	re.compile("(?:preload|load)\\(\"(res://[^\"]+\\.gd)\"\\)")
	for m in re.search_all(texte):
		_scripts_charges(m.get_string(1), vus)


func _tests_partie() -> void:
	var avant = Engine.get_meta("partie") if Engine.has_meta("partie") else null
	Partie.choisir_depart(Partie.DEPART_HANGAR)
	var ok := Partie.depart() == Partie.DEPART_HANGAR
	Partie.choisir_depart("")
	ok = ok and Partie.depart() == ""
	var plans: Array = Partie.plans_disponibles()
	var v27 := plans.filter(func(p): return p["chemin"] == Plan.PLAN_PAR_DEFAUT)
	ok = ok and v27.size() == 1 and String(v27[0]["nom"]) == "Chasseur v27"
	_resultat(ok, "Accueil / atelier / jeu : ce qui passe d'un écran à l'autre", "départ gardé, %d plan(s) de vaisseau trouvé(s) : %s" % [
		plans.size(), ", ".join(plans.map(func(p): return p["nom"]))])
	if avant != null:
		Engine.set_meta("partie", avant)
	# l'atelier et l'accueil ne chargent rien du jeu (planète, lumière, son) : la mémoire reste libre
	var lourds := ["res://scripts/jeu.gd", "res://scripts/lumiere_jeu.gd", "res://scripts/son/moteur_audio.gd", "res://scripts/droide.gd"]
	for depart in ["res://scripts/atelier/atelier.gd", "res://scripts/accueil.gd"]:
		var vus := {}
		_scripts_charges(depart, vus)
		var pris := lourds.filter(func(x): return vus.has(x))
		_resultat(pris.is_empty(), "%s ne charge pas le jeu" % depart.get_file(), "%d scripts chargés, dont du jeu : %s" % [
			vus.size(), "aucun" if pris.is_empty() else ", ".join(pris)])
	var scene := String(ProjectSettings.get_setting("application/run/main_scene", ""))
	_resultat(scene == Partie.SCENE_ACCUEIL, "Le jeu s'ouvre sur l'accueil", "scène de départ : %s" % scene)


# =====================================================================
# ÉTAPE 2 — E. L'ÉCRAN DE L'ATELIER
# =====================================================================
func _tests_ecran_atelier() -> void:
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	add_child(at)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	# le vaisseau est posé sur le sol du hangar (y = 0), sur ses roues
	var h: float = at.hauteur_roues()
	var boite: AABB = at.boite_vaisseau()
	var ok: bool = absf(h) < 0.02 and at.vaisseau_pose.au_sol and boite.position.y > -0.05
	_resultat(ok, "Atelier : vaisseau posé dans le hangar", "roues à %.1f mm du sol, point le plus bas du dessin à %.2f m, %d pièces dessinées sur %d" % [
		h * 1000.0, boite.position.y, at.maillages.size(), at.plan.pieces.size()])
	# toutes les pièces de structure ont leur dessin (on peut les choisir dans la vue 3D)
	var sans: Array = at.plan.pieces.filter(func(p): return p["type"] == "structure" and not at.maillages.has(p["id"]))
	_resultat(sans.is_empty(), "Atelier : chaque pièce de structure a son dessin", "sans dessin : %s" % (
		"aucune" if sans.is_empty() else ", ".join(sans.map(func(p): return p["id"]))))
	# clic dans la vue 3D : la pièce sous la souris
	at.camera.vue("face")
	at.camera.cadrer(boite)
	await get_tree().process_frame
	await get_tree().physics_frame
	var fus: MeshInstance3D = at.maillages["Fuselage"][0]
	var centre: Vector3 = (fus.global_transform * fus.get_aabb()).get_center()
	var pos_ecran: Vector2 = at.camera.unproject_position(centre)
	var sous: String = at.piece_sous(pos_ecran)
	var a_cote: String = at.piece_sous(Vector2(2, 2))
	_resultat(sous != "" and a_cote == "", "Atelier : clic sur une pièce", "au centre du fuselage (%s) : « %s » ; dans un coin de l'écran : « %s »" % [
		pos_ecran.round(), sous, a_cote])
	# choisir une pièce : fiche ouverte, pièce surlignée, sélectionnée dans la liste
	at.choisir("piece", "Fuselage")
	await get_tree().process_frame
	var surlignee: bool = fus.material_overlay != null
	var item = at.arbre.get_selected()
	ok = at.fiche.visible and String(at.fiche_titre.text) == "Fuselage" and surlignee and item != null \
		and String(item.get_metadata(0)["id"]) == "Fuselage"
	_resultat(ok, "Atelier : fiche d'une pièce", "fiche « %s » (%d lignes), surlignée : %s, choisie dans la liste : %s" % [
		at.fiche_titre.text, roundi(at.fiche_grille.get_child_count() * 0.5), surlignee, item != null])
	# une pièce sans dessin (moteur) : flèche dans la vue
	at.choisir("piece", "moteur_central")
	await get_tree().process_frame
	_resultat(at._repere_selection.get_child_count() == 1, "Atelier : pièce sans dessin montrée par une flèche",
		"%d repère(s) pour le moteur central" % at._repere_selection.get_child_count())
	# une catégorie entière
	at.choisir("categorie", "propulseurs")
	await get_tree().process_frame
	_resultat(at._repere_selection.get_child_count() == at.vaisseau_pose.rcs.size(), "Atelier : choisir une catégorie",
		"%d flèches pour %d petits propulseurs" % [at._repere_selection.get_child_count(), at.vaisseau_pose.rcs.size()])
	at.deselectionner()
	_resultat(not at.fiche.visible and fus.material_overlay == null, "Atelier : Échap / rien choisir", "fiche fermée, plus rien de surligné")
	# recherche : la liste ne garde que ce qui correspond
	at.recherche.text = "tuyere"
	at.remplir_catalogue()
	var feuilles := []
	_feuilles(at.arbre.get_root(), feuilles)
	var pieces_trouvees := feuilles.filter(func(m): return m["genre"] == "piece")
	ok = pieces_trouvees.size() > 0 and pieces_trouvees.all(func(m): return String(m["id"]).to_lower().contains("tuyere"))
	_resultat(ok, "Atelier : recherche dans la liste", "« tuyere » : %d pièces dans la liste" % pieces_trouvees.size())
	# 09/12 : les pièces à poser sont des IMAGES (une par proposition), la recherche les filtre aussi
	var images_tuyere: int = at._boutons_pieces.size()
	at.recherche.text = ""
	at.remplir_catalogue()
	var toutes: int = at._boutons_pieces.size()
	var sans_texte_liste := true
	var itl: TreeItem = at.arbre.get_root()
	while itl != null:
		var ml = itl.get_metadata(0)
		if ml is Dictionary and String(ml["genre"]) in ["modele", "modele_armature"]:
			sans_texte_liste = false
		itl = itl.get_next_in_tree()
	ok = toutes == Pieces.PROPOSITIONS.size() + Armature.PROPOSITIONS.size() and images_tuyere < toutes and sans_texte_liste
	_resultat(ok, "Atelier : pièces à poser en images", "%d images (%d pièces + %d d'armature), %d avec « tuyere » ; plus de noms dans la liste : %s" % [
		toutes, Pieces.PROPOSITIONS.size(), Armature.PROPOSITIONS.size(), images_tuyere, sans_texte_liste])
	# un clic sur l'image du moteur ionique moyen : sa carte (nom, poussée, masse) ; rien n'est encore posé
	var k_moteur := -1
	for k in Pieces.PROPOSITIONS.size():
		if Pieces.PROPOSITIONS[k][2] == "moteur_ionique" and float(Pieces.PROPOSITIONS[k][3].get("poussee_kn", 0.0)) == 200.0:
			k_moteur = k
	var b_moteur: Button = at._boutons_pieces[Vignettes.cle("modele", k_moteur)][0]
	b_moteur.button_pressed = true
	b_moteur.pressed.emit()
	await get_tree().process_frame
	var carte_ok: bool = at.carte_piece.visible and at.carte_nom.text == "Moteur ionique moyen (200 kN)" \
		and at.carte_stats.text.contains("200 kN") and at.carte_stats.text.contains("kg") and at.pose.is_empty()
	_resultat(carte_ok, "Atelier : clic sur une image = nom et stats", "carte « %s » : %s" % [at.carte_nom.text, at.carte_stats.text.replace("\n", " / ")])
	# 2e clic sur la même image : la carte se referme ; « Poser » commence la pose
	b_moteur.button_pressed = false
	b_moteur.pressed.emit()
	var fermee: bool = not at.carte_piece.visible
	b_moteur.button_pressed = true
	b_moteur.pressed.emit()
	at.carte_poser.pressed.emit()
	await get_tree().process_frame
	ok = fermee and not at.pose.is_empty() and String(at.pose["modele"]) == "moteur_ionique"
	_resultat(ok, "Atelier : « Poser » depuis la carte", "carte refermée au 2e clic : %s ; pose en cours : %s" % [fermee, at.pose.get("modele", "")])
	at.finir_pose()
	at.fermer_carte_catalogue()
	# chaque image a quelque chose à dessiner (le vrai dessin de la pièce, ou un bout d'armature)
	var vides := []
	for k in Pieces.PROPOSITIONS.size():
		if Vignettes.formes_pieces(k).is_empty():
			vides.append(Pieces.PROPOSITIONS[k][1])
	for k in Armature.PROPOSITIONS.size():
		if Vignettes.formes_armature(k).is_empty():
			vides.append(Armature.PROPOSITIONS[k][1])
	var cles := {}
	for k in Pieces.PROPOSITIONS.size():
		cles[Vignettes.cle("modele", k)] = true
	for k in Armature.PROPOSITIONS.size():
		cles[Vignettes.cle("modele_armature", k)] = true
	_resultat(vides.is_empty() and cles.size() == toutes, "Atelier : chaque pièce a son image", "sans dessin : %s ; %d noms d'images différents" % [vides, cles.size()])
	# 10/12 : la PEINTURE ne change que la couleur du fuselage (la coque du chasseur, les panneaux posés)
	var coques := []
	for mi in at.exterieur.find_children("*", "MeshInstance3D", true, false):
		var mm: Mesh = (mi as MeshInstance3D).mesh
		if mm == null or (at.droide != null and at.droide.is_ancestor_of(mi)):
			continue   # (le droïde a son modèle à lui : pas peint)
		for si in mm.get_surface_count():
			var mo := mm.surface_get_material(si)
			if mo != null and String(mo.resource_name).begins_with("Coque"):
				coques.append([mi, si])
	var rouge := Color(0.68, 0.08, 0.07)
	var masse_avant: float = at.analyse.v.masse
	at.peindre(rouge)
	at._rafraichir()
	var peintes := 0
	for c in coques:
		var om := (c[0] as MeshInstance3D).get_surface_override_material(int(c[1])) as BaseMaterial3D
		if om != null and om.albedo_color.is_equal_approx(rouge):
			peintes += 1
	var masse_apres: float = at.analyse.v.masse
	at.edition.annuler()
	at._rafraichir()
	var remises := 0
	for c in coques:
		if (c[0] as MeshInstance3D).get_surface_override_material(int(c[1])) == null:
			remises += 1
	ok = coques.size() > 0 and peintes == coques.size() and remises == coques.size() and masse_apres == masse_avant \
		and not at.edition.donnees.has("peinture")
	_resultat(ok, "Atelier : peinture du chasseur", "%d surfaces de coque peintes en rouge sur %d, masse inchangée (%s), Ctrl + Z la retire (%d remises)" % [
		peintes, coques.size(), masse_apres == masse_avant, remises])
	# 11/12 : le bouton « Cockpit ▾ » : modèles en images, cockpit sur mesure, Ctrl + Z
	var bck: Button = null
	for b in at.ui.find_children("*", "Button", true, false):
		if (b as Button).text == "Cockpit ▾":
			bck = b
	var masse_ck: float = at.analyse.v.masse
	at._ouvrir_menu_cockpit(bck)
	var cases: int = at._boutons_cockpit.size()
	var menu_ouvert: bool = at.menu_cockpit != null and at.menu_cockpit.visible
	at.menu_cockpit.hide()
	at.changer_cockpit(Cockpits.MODELES[5]["reglages"])
	at._rafraichir()
	var vitre_cachee: bool = (at.cockpit.find_child("Cockpit_verriere", true, false) as MeshInstance3D).mesh == null
	var dessinee: bool = at.dessin.bruts.has("Cockpit_vitrage") and at.dessin.bruts.has("Cockpit_coque")
	var masse_cabine: float = at.analyse.v.masse
	at.edition.annuler()
	at._rafraichir()
	var vitre_remise: bool = (at.cockpit.find_child("Cockpit_verriere", true, false) as MeshInstance3D).mesh != null
	ok = bck != null and menu_ouvert and cases == Cockpits.MODELES.size() and vitre_cachee and dessinee and masse_cabine > masse_ck + 300.0 \
		and vitre_remise and is_equal_approx(at.analyse.v.masse, masse_ck) and not at.edition.donnees.has("cockpit")
	_resultat(ok, "Atelier : changer de cockpit", "menu %s, %d images de cockpits ; cabine de navette : ancienne verrière cachée %s, nouvelle dessinée %s, masse %.0f → %.0f kg ; Ctrl + Z : verrière d'origine %s, masse %.0f kg" % [
		menu_ouvert, cases, vitre_cachee, dessinee, masse_ck, masse_cabine, vitre_remise, at.analyse.v.masse])
	at.recherche.text = ""
	at.remplir_catalogue()
	# fond neutre, centre de gravité, flèches de poussée
	at.case_neutre.button_pressed = true
	at.case_poussees.button_pressed = true
	ok = not at.hangar.decor.visible and at._fleches_poussee.visible and at._fleches_poussee.get_child_count() == 6
	at.case_neutre.button_pressed = false
	at.case_poussees.button_pressed = false
	_resultat(ok and at.hangar.decor.visible, "Atelier : fond neutre et flèches de poussée", "5 moteurs + la résultante : %d flèches" % at._fleches_poussee.get_child_count())
	# le hangar embelli (06/12/2026) reste léger : les centaines de poutres des charpentes sont réunies en
	# quelques MultiMesh (un ordre de dessin par matière), et une seule lumière fait des ombres
	var dessins := 0
	var ombres := 0
	for n in at.hangar.find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).is_visible_in_tree():
			dessins += 1
	for n in at.hangar.find_children("*", "Light3D", true, false):
		if (n as Light3D).shadow_enabled:
			ombres += 1
	var poutres: int = at.hangar.nb_poutres()
	_resultat(dessins <= 160 and poutres >= 500 and ombres == 1, "Atelier : hangar embelli et léger",
		"%d poutres (tours, passerelles, fermes du toit, pont roulant) dans %d objets dessinés en tout ; %d lumière avec ombres." % [poutres, dessins, ombres])
	at.queue_free()
	await get_tree().process_frame


func _feuilles(it: TreeItem, sortie: Array) -> void:
	if it == null:
		return
	var m = it.get_metadata(0)
	if m is Dictionary and it.get_child_count() == 0:
		sortie.append(m)
	var e := it.get_first_child()
	while e != null:
		_feuilles(e, sortie)
		e = e.get_next()


# =====================================================================
# ÉTAPE 3 — A. LES PIÈCES TOUTES FAITES
# =====================================================================
static func _plan_de(d: Dictionary):
	var p = Plan.new()
	p.lire_dictionnaire(d.duplicate(true))
	return p


static func _ed_depart():
	var base = Plan.par_defaut()
	return Edition.new(base.donnees, base.chemin)


func _tests_pieces_toutes_faites() -> void:
	# chaque pièce du catalogue se pose : le plan reste valide, la physique gagne exactement sa masse
	var lignes: Array = []
	var ok := true
	var m0: float = VaisseauPhysique.new().masse
	for modele in Pieces.MODELES:
		var ed = _ed_depart()
		var ids: Array = ed.ajouter(modele, {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 2.0)), "Fuselage")
		var p = ed.plan()
		var v = VaisseauPhysique.new(p)
		var attendu: float = Pieces.masse(modele, {})
		var dm: float = v.masse - m0
		var bon: bool = p.valide() and ids.size() == 1 and absf(dm - attendu) < 0.01 and attendu > 0.0 and is_finite(v.inertie.x)
		ok = ok and bon
		lignes.append("%s +%.1f kg%s" % [modele, dm, "" if bon else " (FAUX)"])
	_resultat(ok, "Pièces toutes faites : chacune se pose et pèse", ", ".join(lignes))
	# moteurs : 3 tailles et poussée réglable ; plus il pousse, plus il est gros et lourd (4,5 kg par kN)
	var tailles := []
	ok = true
	var d_avant := 0.0
	for kn in [100.0, 200.0, 400.0, 600.0]:
		var dl: Vector2 = Pieces.dimensions_ionique(kn)
		var m: float = Pieces.masse("moteur_ionique", {"poussee_kn": kn})
		ok = ok and dl.x > d_avant and absf(m - 4.5 * kn) < 0.01
		d_avant = dl.x
		tailles.append("%d kN : Ø %.2f m, %.2f m de long, %.0f kg" % [kn, dl.x, dl.y, m])
	var r: Dictionary = Pieces.reglages_complets("moteur_ionique", {"poussee_kn": 5000.0})
	ok = ok and float(r["poussee_kn"]) == 600.0 and Pieces.reglages_complets("plaque", {"matiere": "fromage"})["matiere"] == "aluminium_lithium"
	_resultat(ok, "Moteurs : 3 tailles, poussée réglable (plus gros quand il pousse plus)", "; ".join(tailles) + " ; réglage hors bornes ramené à 600 kN")
	# réservoir : eau ou air, la masse du contenu compte (pas de carburant : elle ne change jamais)
	var eau: float = Pieces.masse("reservoir", {"volume_l": 400.0, "contenu": "eau"})
	var air: float = Pieces.masse("reservoir", {"volume_l": 400.0, "contenu": "air"})
	ok = eau > 400.0 and eau < 480.0 and air > 140.0 and air < eau
	_resultat(ok, "Réservoirs d'eau et d'air", "400 L d'eau : %.0f kg ; 400 L d'air à 300 bar : %.0f kg (enveloppe comprise)" % [eau, air])
	# bloc : inertie d'un cylindre plein (formule) tournée avec la pièce
	var mp: Dictionary = Catalogue.masse_piece({"type": "bloc", "forme": "cylindre", "dimensions_m": [1.0, 2.0], "masse_kg": 100.0, "position": [0, 0, 0]})
	var i6: Array = mp["inertie"]
	var ix := 100.0 * (3.0 * 0.25 + 4.0) / 12.0
	var iz := 100.0 * 0.25 / 2.0
	ok = absf(float(i6[0]) - ix) < 1e-4 and absf(float(i6[1]) - ix) < 1e-4 and absf(float(i6[2]) - iz) < 1e-4
	var mp2: Dictionary = Catalogue.masse_piece({"type": "bloc", "forme": "cylindre", "dimensions_m": [1.0, 2.0], "masse_kg": 100.0,
		"position": [0, 0, 0], "rotation_deg": [90.0, 0.0, 0.0]})
	var j6: Array = mp2["inertie"]
	ok = ok and absf(float(j6[1]) - iz) < 1e-3 and absf(float(j6[2]) - ix) < 1e-3
	_resultat(ok, "Bloc : inertie d'un cylindre plein, tournée avec lui", "Ixx = Iyy = %.2f, Izz = %.2f kg·m² ; couché (90°) : Iyy = %.2f, Izz = %.2f" % [i6[0], i6[2], j6[1], j6[2]])


# =====================================================================
# ÉTAPE 3 — B. ÉDITION DU PLAN : poser, symétrie, régler, enlever, annuler
# =====================================================================
func _tests_edition() -> void:
	var v0 = VaisseauPhysique.new()
	# une paire de moteurs en symétrie : le centre de gravité reste au milieu, les deux poussent pareil
	var ed = _ed_depart()
	var xf := Transform3D(Basis.IDENTITY, Vector3(2.2, 0.0, 2.6))
	var ids: Array = ed.ajouter("moteur_ionique", {"poussee_kn": 200.0}, xf, "Aile_haut_droit", "aile_haut_droit", true)
	var p = ed.plan()
	var v = VaisseauPhysique.new(p)
	var e1: Dictionary = ed.element(ids[0])
	var e2: Dictionary = ed.element(ids[1]) if ids.size() > 1 else {}
	var couple := Vector3.ZERO
	var force := Vector3.ZERO
	for m in v.moteurs:
		if String(m["id"]).begins_with("moteur_ionique"):
			var f: Vector3 = (m["dir_ref"] as Vector3) * float(m["poussee_n"])
			force += f
			couple += ((m["pos_ref"] as Vector3) - v.centre_gravite).cross(f)
	var ti: Basis = v.tenseur_inertie
	var bras_max := 1e-4 * force.length() + 1.0   # 0,1 mm de bras de levier
	var ok: bool = ids.size() == 2 and String(e2.get("articulation", "")) == "aile_haut_gauche" and String(e2.get("fixe_a", "")) == "Aile_haut_gauche" \
		and String(e1.get("symetrique", "")) == ids[1] and String(e2.get("symetrique", "")) == ids[0] \
		and absf(v.centre_gravite.x - v0.centre_gravite.x) < 0.0001 and absf(couple.y) < bras_max and absf(couple.z) < bras_max and absf(v.masse - v0.masse - 1800.0) < 0.01 \
		and absf(ti.x.y) < 1.0 and absf(ti.x.z) < 1.0 and String(e1["nom"]).ends_with("droite") and String(e2["nom"]).ends_with("gauche")
	_resultat(ok, "Symétrie : deux moteurs en miroir", "%s / %s, centre de gravité x = %.3f mm (%.3f avant), couple des deux moteurs (%.0f kN) : lacet %.1f, roulis %.1f N·m ; posés sur %s et %s ; masse +%.0f kg" % [
		e1.get("nom", ""), e2.get("nom", ""), v.centre_gravite.x * 1000.0, v0.centre_gravite.x * 1000.0, force.length() / 1000.0, couple.y, couple.z, e1.get("fixe_a", ""), e2.get("fixe_a", ""), v.masse - v0.masse])
	# la jumelle est vraiment l'image en miroir (une pièce tournée : sa jumelle tourne dans l'autre sens)
	var ed2 = _ed_depart()
	var b := Basis(Vector3.UP, deg_to_rad(30.0)) * Basis(Vector3.BACK, deg_to_rad(-90.0))
	var ids2: Array = ed2.ajouter("propulseur", {}, Transform3D(b, Vector3(1.0, 0.3, -2.0)), "Fuselage", "", true)
	var p2 = ed2.plan()
	var t1: Dictionary = {}
	var t2: Dictionary = {}
	for q in p2.pieces:
		if q["id"] == ids2[0] + "/poussee":
			t1 = q
		elif q["id"] == ids2[1] + "/poussee":
			t2 = q
	var s := Vector3(-1, 1, 1)
	ok = not t1.is_empty() and not t2.is_empty() and ((t1["point"] as Vector3) * s).distance_to(t2["point"]) < 1e-4 \
		and ((t1["direction"] as Vector3) * s).distance_to(t2["direction"]) < 1e-4 and bool(ed2.element(ids2[1]).get("miroir_x", false))
	_resultat(ok, "Symétrie : la jumelle est l'image en miroir", "propulseur en %s pousse vers %s ; jumelle en %s pousse vers %s" % [
		Analyse.vecteur_txt(t1.get("point", Vector3.ZERO)), Analyse.vecteur_txt(t1.get("direction", Vector3.ZERO)),
		Analyse.vecteur_txt(t2.get("point", Vector3.ZERO)), Analyse.vecteur_txt(t2.get("direction", Vector3.ZERO))])
	# sur l'axe du vaisseau : pas de jumelle
	var ids3: Array = ed2.ajouter("boite", {}, Transform3D(Basis.IDENTITY, Vector3(0.02, 1.0, 1.0)), "Fuselage", "", true)
	_resultat(ids3.size() == 1, "Symétrie : une pièce posée au milieu n'a pas de jumelle", "%d pièce posée à 2 cm du milieu" % ids3.size())
	# régler : la jumelle suit, la masse et la poussée suivent
	ed.regler(ids[0], "poussee_kn", 400.0)
	var v2 = VaisseauPhysique.new(ed.plan())
	var r2: Dictionary = ed.element(ids[1])["reglages"]
	var pn := 0.0
	for m in v2.moteurs:
		if String(m["id"]) == ids[1] + "/poussee":
			pn = float(m["poussee_n"])
	ok = float(r2["poussee_kn"]) == 400.0 and pn == 400000.0 and absf(v2.masse - v0.masse - 3600.0) < 0.01
	_resultat(ok, "Régler une pièce : sa jumelle suit", "poussée de la jumelle %.0f kN, masse ajoutée %.0f kg (2 × 400 kN × 4,5 kg/kN)" % [pn / 1000.0, v2.masse - v0.masse])
	# déplacer : la jumelle aussi, de l'autre côté
	ed.placer(ids[0], Transform3D(Basis.IDENTITY, Vector3(2.5, -0.3, 2.0)), "Aile_bas_droit", "aile_bas_droit")
	var e2b: Dictionary = ed.element(ids[1])
	ok = Catalogue.vecteur(e2b["position"]).distance_to(Vector3(-2.5, -0.3, 2.0)) < 1e-4 and String(e2b["articulation"]) == "aile_bas_gauche"
	_resultat(ok, "Déplacer une pièce : sa jumelle suit", "jumelle en %s sur %s" % [Analyse.vecteur_txt(e2b["position"]), e2b.get("fixe_a", "")])
	# annuler tout, refaire tout : on retrouve exactement les mêmes plans
	var texte_fin := JSON.stringify(ed.donnees)
	var n := 0
	while ed.annuler():
		n += 1
	var texte_debut := JSON.stringify(ed.donnees)
	var depart := JSON.stringify(Plan.par_defaut().donnees)
	var m_debut: float = VaisseauPhysique.new(ed.plan()).masse
	var k := 0
	while ed.refaire():
		k += 1
	ok = n == 3 and k == 3 and JSON.stringify(ed.donnees) == texte_fin and absf(m_debut - v0.masse) < 1e-6 \
		and texte_debut.replace("Chasseur v27 modifié", "Chasseur v27") == depart
	_resultat(ok, "Annuler / refaire (Ctrl + Z / Ctrl + Y)", "%d annulés → vaisseau de départ (%.1f kg) ; %d refaits → le même plan qu'avant" % [n, m_debut, k])
	# enlever : une pièce part avec sa jumelle ; un module entier ; le cockpit ne s'enlève pas
	var ed3 = _ed_depart()
	var paire: Array = ed3.ajouter("propulseur", {}, Transform3D(Basis.IDENTITY, Vector3(1.0, 0.8, 0.0)), "Fuselage", "", true)
	var enleves: int = ed3.supprimer([paire[1]])
	var reste_ajouts: int = _poses(ed3).size()
	var avant: int = ed3.plan().pieces.size()
	var n_train: int = ed3.supprimer(["module:train_avant"])
	var p3 = ed3.plan()
	var v3 = VaisseauPhysique.new(p3)
	var n_cockpit: int = ed3.supprimer(["module:cockpit", "Verriere"])
	ok = enleves == 2 and reste_ajouts == 0 and n_train == 6 and p3.valide() and p3.pieces.size() == avant - n_train \
		and v3.roues.size() == 2 and n_cockpit == 0 and not ed3.element("Verriere").is_empty()
	_resultat(ok, "Enlever : une pièce et sa jumelle, un module entier", "pièce + jumelle : %d enlevées (%d restent) ; module « train avant » : %d pièces enlevées (%d → %d), %d roues restent ; cockpit : %d (le pilote est dedans)" % [
		enleves, reste_ajouts, n_train, avant, p3.pieces.size(), v3.roues.size(), n_cockpit])
	# le vaisseau du jeu ne s'écrase jamais : le vaisseau changé prend un autre nom
	ok = String(ed3.nom()) == "Chasseur v27 modifié" and ed3.chemin == "" and ed3.modifie
	ed3.renommer("Mon chasseur")
	ok = ok and ed3.nom() == "Mon chasseur"
	_resultat(ok, "Le vaisseau du jeu reste intact", "après un changement : « Chasseur v27 modifié » (pas encore de fichier) ; renommé « %s »" % ed3.nom())


# =====================================================================
# ÉTAPE 3 — C. ENREGISTRER : plusieurs vaisseaux, chacun son nom
# =====================================================================
func _vider_dossier(dossier: String) -> void:
	var d := DirAccess.open(dossier)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(dossier)


func _tests_fichiers() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	var ed = _ed_depart()
	ed.ajouter("moteur_ionique", {"poussee_kn": 300.0}, Transform3D(Basis(Vector3.UP, 0.4), Vector3(2.0, -0.4, 2.2)), "Aile_bas_droit", "aile_bas_droit", true)
	ed.ajouter("reservoir", {"contenu": "air"}, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.9, 1.0)), "Fuselage")
	ed.supprimer(["module:canons"])
	var err: Error = ed.enregistrer(DOSSIER_ESSAI)
	var chemin: String = ed.chemin
	var relu = Plan.new()
	var lu: bool = relu.charger(chemin)
	var v1 = VaisseauPhysique.new(ed.plan())
	var v2 = VaisseauPhysique.new(relu)
	var ed_relu = Edition.new(relu.donnees, chemin)
	var ok: bool = err == OK and lu and chemin == DOSSIER_ESSAI + "chasseur_v27_modifie.plan.json" and not ed.modifie \
		and absf(v1.masse - v2.masse) < 1e-6 and v1.centre_gravite.distance_to(v2.centre_gravite) < 1e-6 \
		and v1.inertie.distance_to(v2.inertie) < 1e-3 and v1.moteurs.size() == v2.moteurs.size() and _poses(ed_relu).size() == 3 \
		and int(relu.donnees.get("version", 0)) == Plan.VERSION
	_resultat(ok, "Enregistrer puis relire un vaisseau", "%s : %.1f kg relus (%.1f), %d moteurs, %d pièces posées, version %d du plan" % [
		chemin.get_file(), v2.masse, v1.masse, v2.moteurs.size(), _poses(ed_relu).size(), int(relu.donnees.get("version", 0))])
	# renommer : le fichier suit le nom (l'ancien part) ; un autre vaisseau du même nom n'est jamais écrasé
	ed.renommer("Éclair d'été")
	ed.enregistrer(DOSSIER_ESSAI)
	var renomme: String = ed.chemin
	var ancien_parti := not FileAccess.file_exists(chemin)
	var autre = _ed_depart()
	autre.renommer("Éclair d'été")
	autre.enregistrer(DOSSIER_ESSAI)
	ok = renomme == DOSSIER_ESSAI + "eclair_d_ete.plan.json" and ancien_parti and autre.chemin == DOSSIER_ESSAI + "eclair_d_ete_2.plan.json" \
		and FileAccess.file_exists(renomme)
	# copie : un nouveau fichier, l'original reste
	ed.enregistrer_copie(DOSSIER_ESSAI)
	ok = ok and ed.chemin != renomme and FileAccess.file_exists(renomme) and FileAccess.file_exists(ed.chemin) and ed.nom() == "Éclair d'été (copie)"
	_resultat(ok, "Plusieurs vaisseaux, chacun son nom", "%s → %s (l'ancien fichier est parti) ; même nom : %s ; copie : %s" % [
		chemin.get_file(), renomme.get_file(), autre.chemin.get_file(), ed.chemin.get_file()])
	# le fichier se lit à l'œil : listes de nombres sur une ligne
	var texte := FileAccess.get_file_as_string(renomme)
	ok = texte.contains("\"position\": [") and not texte.contains("[\n\t\t\t\t\t2") and texte.length() > 1000
	_resultat(ok, "Fichier du vaisseau lisible", "%d caractères, nombres groupés : %s" % [texte.length(), texte.substr(texte.find("\"position\""), 40).replace("\n", " ")])


# =====================================================================
# ÉTAPE 3 — D. LE DESSIN (le même dans l'atelier et dans le jeu)
# =====================================================================
func _tests_dessin() -> void:
	var ed = _ed_depart()
	var ids: Array = ed.ajouter("moteur_ionique", {"poussee_kn": 200.0}, Transform3D(Basis.IDENTITY, Vector3(2.6, -0.45, 2.4)), "Aile_bas_droit", "aile_bas_droit", true)
	ed.ajouter("propulseur", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, -1.0)), "Fuselage")
	ed.supprimer(["module:aile_haut_gauche", "module:rcs_nez_haut", "module:droide"])
	var p = ed.plan()
	var v = VaisseauPhysique.new(p)
	var ext: Node3D = (load("res://modeles/vaisseau/vaisseau_exterieur.glb") as PackedScene).instantiate()
	var dr: Node3D = (load("res://modeles/vaisseau/droide.glb") as PackedScene).instantiate()
	(ext.find_child("Point_droide", true, false) as Node3D).add_child(dr)
	var mv = ModeleVaisseau.new(ext, v)
	var d = DessinVaisseau.new(ext, mv, dr)
	d.construire(p, v)
	var caches: Array = d.caches.map(func(m): return String(m.name))
	var ok: bool = caches.has("Aile_haut_gauche") and caches.has("Lueur_moteur_aile_haut_gauche") and caches.has("Panache_moteur_aile_haut_gauche") \
		and caches.has("Emplacement_droide") and not dr.visible and not caches.has("Aile_haut_droit") and not caches.has("Fuselage") \
		and (caches.has("Lueur_rcs_nez_haut") or caches.has("Lueur_rcs_nez_bas"))
	_resultat(ok, "Dessin : un module enlevé disparaît (avec ses lueurs et ses jets)", "cachés : %s ; droïde caché : %s" % [", ".join(caches), not dr.visible])
	# les pièces posées : dessinées, leurs lueurs et jets reliés au bon moteur de la physique
	var par_id := {}
	for t in v.moteurs + v.rcs:
		par_id[String(t["id"])] = t
	var relies := 0
	var brillants := 0
	for id in d.lueurs_ajouts:
		for mi in d.lueurs_ajouts[id]:
			brillants += 1
			if par_id.has(String(mi.get_meta("extras", {}).get("id_physique", ""))):
				relies += 1
	ok = d.ajouts.size() == 3 + AJOUTS_DEPART and brillants == 6 and relies == 6 and (d.maillages_ajouts[ids[0]] as Array).size() >= 3
	_resultat(ok, "Dessin : pièces posées, lueurs et jets reliés à leur moteur", "%d pièces dessinées, %d lueurs et jets, %d reliés à la physique" % [d.ajouts.size(), brillants, relies])
	# un moteur posé sur une aile la suit : dessin et physique au même endroit, ailes ouvertes et repliées
	var ecarts := []
	ok = true
	for ailes in [1.0, 0.0, 0.5]:
		v.ailes = ailes
		mv.poser(v)
		var n: Node3D = d.ajouts[ids[1]]
		var dessine: Vector3 = DessinVaisseau._relatif(n, ext).origin
		var physique: Vector3 = v.transformation_articulation("aile_bas_gauche") * Catalogue.vecteur(ed.element(ids[1])["position"])
		var poussee := {}
		for m in v.moteurs:
			if m["id"] == ids[1] + "/poussee":
				poussee = m
		v._placer_propulseurs()
		var tuyere_dessin: Vector3 = DessinVaisseau._relatif(n, ext) * Vector3(0, 0, Pieces.dimensions_ionique(200.0).y * 0.5)
		var e := dessine.distance_to(physique) + tuyere_dessin.distance_to(poussee["position"])
		ok = ok and e < 1e-3
		ecarts.append("ailes %.1f : %.2f mm" % [ailes, e * 1000.0])
	_resultat(ok, "Dessin : une pièce posée sur une aile suit l'aile", ", ".join(ecarts))
	ext.free()


# =====================================================================
# ÉTAPE 3 — E. VAISSEAUX LIMITES : rien ne casse
# =====================================================================
func _tests_vaisseaux_limites() -> void:
	var ed = _ed_depart()
	var mods: Array = ed.modules().keys()
	ed.supprimer(mods.map(func(m): return "module:" + m))
	var p = ed.plan()
	var v = VaisseauPhysique.new(p)
	v.gm = GRAVITE_SURFACE * RAYON_PLANETE * RAYON_PLANETE
	v.rayon_planete = RAYON_PLANETE
	v.poser_au_sol(Vector3.UP, Vector3.FORWARD, 1.0)
	var a = Analyse.new(p)
	var t: Dictionary = a.tableau()
	var finis: bool = is_finite(v.masse) and is_finite(v.centre_gravite.length()) and is_finite(v.py) and is_finite(v.inertie.length()) \
		and is_finite(float(t["poussee_poids"])) and is_finite(v.couple_max.length())
	v.commander(1.0, 0.5, 0.5, 0.5)
	for i in 120:
		v.pas(1.0 / 120.0)
	finis = finis and is_finite(v.py) and is_finite(v.omega.length())
	var ok: bool = p.valide() and finis and v.moteurs.is_empty() and v.masse > 0.0 and a.tuiles().size() == 8
	_resultat(ok, "Vaisseau limite : rien que le cockpit", "%d pièces, %.0f kg, aucun moteur ; posé, 1 s de vol à fond : tout reste fini (%s)" % [
		p.pieces.size(), v.masse, "oui" if finis else "NON"])
	# un seul moteur, loin du centre : le tableau le dit (couple trop fort pour les propulseurs ?)
	var ed2 = _ed_depart()
	ed2.supprimer(["module:moteur_central", "module:aile_haut_gauche", "module:aile_haut_droit", "module:aile_bas_gauche", "module:aile_bas_droit"])
	ed2.ajouter("moteur_ionique", {"poussee_kn": 600.0}, Transform3D(Basis.IDENTITY, Vector3(3.0, 0.0, 2.0)), "Fuselage")
	var a2 = Analyse.new(ed2.plan())
	var t2: Dictionary = a2.tableau()
	ok = is_finite(float(t2["poussee_avant"])) and float(t2["decalage_poussee"]) > 1.0 and not bool(t2["couple_compense"]) \
		and float(t2["poussee_avant"]) < 600000.0 and float(t2["poussee_avant"]) > 0.0
	_resultat(ok, "Vaisseau limite : un seul moteur sur le côté", "poussée à %.2f m du centre de gravité ; les propulseurs compensent : %s ; poussée utilisable sans partir en vrille %.0f kN sur 600 (%d moteur principal)" % [
		float(t2["decalage_poussee"]), "oui" if bool(t2["couple_compense"]) else "non", float(t2["poussee_avant"]) / 1000.0, int(t2["moteurs_principaux"])])


# =====================================================================
# ÉTAPE 3 — F. LE CALCUL DE LA POSE (grille, orientation, contact)
# =====================================================================
func _tests_pose_calcul() -> void:
	# repère aligné sur la surface : l'axe d'attache suit la normale, les autres restent droits
	var ok := true
	var lignes: Array = []
	for n in [Vector3.UP, Vector3.DOWN, Vector3.RIGHT, Vector3.LEFT, Vector3(0.6, 0.8, 0.0), Vector3(0.0, 0.6, -0.8)]:
		for axe in 3:
			var b: Basis = AtelierScript.base_alignee(axe, n)
			var orth: bool = absf(b.x.dot(b.y)) < 1e-5 and absf(b.x.dot(b.z)) < 1e-5 and absf(b.y.dot(b.z)) < 1e-5 \
				and absf(absf(b.determinant()) - 1.0) < 1e-5 and b[axe].distance_to(n.normalized()) < 1e-5
			ok = ok and orth
	# une aile posée à gauche est l'image en miroir de l'aile posée à droite
	var droite: Basis = AtelierScript.base_alignee(0, Vector3.RIGHT)
	var gauche: Basis = AtelierScript.base_alignee(0, Vector3.LEFT)
	ok = ok and droite.determinant() > 0.0 and gauche.determinant() < 0.0 and gauche.y.is_equal_approx(Vector3.UP) and droite.y.is_equal_approx(Vector3.UP)
	lignes.append("repères droits pour 6 surfaces × 3 axes ; aile à gauche = miroir de l'aile à droite")
	# grille de 10 cm le long de la surface, sans quitter son plan
	var g: Vector3 = AtelierScript.sur_grille(Vector3(0.537, 1.0, -2.461), Vector3.UP)
	ok = ok and g.distance_to(Vector3(0.5, 1.0, -2.5)) < 1e-6
	var n2 := Vector3(0.0, 0.6, -0.8)
	var g2: Vector3 = AtelierScript.sur_grille(Vector3(0.33, 1.0, 1.0), n2)
	ok = ok and absf((g2 - Vector3(0.33, 1.0, 1.0)).dot(n2)) < 1e-6
	lignes.append("grille : (0,537 ; 1 ; −2,461) → %s" % Analyse.vecteur_txt(g))
	# rotation par pas de 15° autour de la normale
	var b0: Basis = AtelierScript.orientation_pose("propulseur", Vector3.UP, Vector3i.ZERO)
	var b1: Basis = AtelierScript.orientation_pose("propulseur", Vector3.UP, Vector3i(1, 0, 0))
	var angle := rad_to_deg(b0.z.angle_to(b1.z))
	ok = ok and absf(angle - 15.0) < 1e-3 and b1.y.is_equal_approx(Vector3.UP)
	lignes.append("R : %.1f° autour de la normale" % angle)
	_resultat(ok, "Pose : orientation, grille de 10 cm, pas de 15°", " ; ".join(lignes))


# =====================================================================
# ÉTAPE 3 — G. L'ÉCRAN : poser, pièce qui flotte, Lancer refusé, enlever, enregistrer
# =====================================================================
func _attendre_atelier() -> void:
	for i in 2:
		await get_tree().process_frame
	for i in 5:
		await get_tree().physics_frame


## Rayon (repère du monde) qui tombe d'en haut sur le centre d'un maillage, ou qui vient de côté.
static func _rayon_vers(mi: MeshInstance3D, dir: Vector3) -> Array:
	var c: Vector3 = (mi.global_transform * mi.get_aabb()).get_center()
	return [c - dir.normalized() * 30.0, dir.normalized()]


func _tests_ecran_etape3() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	at.dossier_vaisseaux = DOSSIER_ESSAI
	add_child(at)
	await _attendre_atelier()
	at.case_symetrie.button_pressed = true
	var n_pieces: int = at.plan.pieces.size()
	var masse0: float = at.analyse.masse_totale
	# 1. poser un propulseur sur l'aile haute droite (repliée dans le hangar), à la souris : sa jumelle part
	#    sur l'aile haute gauche
	at.commencer_pose("propulseur", {})
	var aile: MeshInstance3D = at.maillages["Aile_haut_droit"][0]
	var r: Array = _rayon_vers(aile, Vector3.DOWN)
	at.calculer_pose_rayon(r[0], r[1])
	var pose_ok: bool = bool(at.pose["touche"]) and String(at.pose["fixe_a"]) == "Aile_haut_droit" and String(at.pose["articulation"]) == "aile_haut_droit"
	var fantome_vert: bool = at._fantome != null and at._fantome.visible and at._fantome_jumeau.visible
	at.valider_pose()
	await _attendre_atelier()
	var ajouts: Array = _poses(at.edition)
	var ok: bool = pose_ok and fantome_vert and ajouts.size() == 2 and at.plan.pieces.size() == n_pieces + 4 + 16 and at.pose.is_empty() \
		and at.analyse.masse_totale > masse0 and at.nb_flottantes == 0 and at.maillages.has(String(ajouts[0]["id"])) \
		and String(at.selection.get("id", "")) == String(ajouts[0]["id"]) and at.fiche.visible
	_resultat(ok, "Écran : poser une pièce à la souris (avec sa jumelle)", "posée sur %s (aile repliée), jumelle sur %s ; %d pièces posées, masse %.1f → %.1f kg ; rien ne flotte : %s ; fiche « %s »" % [
		ajouts[0].get("fixe_a", "?") if ajouts.size() > 0 else "?", ajouts[1].get("fixe_a", "?") if ajouts.size() > 1 else "?", ajouts.size(),
		masse0, at.analyse.masse_totale, at.nb_flottantes == 0, at.fiche_titre.text])
	# le dessin de la pièce posée est cliquable
	var id1 := String(ajouts[0]["id"]) if ajouts.size() > 0 else ""
	var mi1: MeshInstance3D = at.maillages[id1][0] if at.maillages.has(id1) else null
	var touche := ""
	if mi1 != null:
		var r1: Array = _rayon_vers(mi1, Vector3.DOWN)
		var rr: Dictionary = at._rayon_monde(r1[0], r1[1])
		touche = String(rr["collider"].get_meta("piece", "")) if not rr.is_empty() else ""
	_resultat(touche == id1, "Écran : une pièce posée se choisit d'un clic", "sous la souris : « %s »" % touche)
	# 2. une pièce posée dans le vide : rouge, et « Lancer » refusé
	at.commencer_pose("boite", {})
	var haut_pilote: Vector3 = at.pilote.global_position + at.corps.global_transform.basis * Vector3(7.0, 4.0, 0.0)
	at.calculer_pose_rayon(haut_pilote - Vector3(0, 0, 40.0), Vector3(0, 0, 1))   # passe loin au-dessus de l'aile : ne touche rien
	var rouge_fantome: bool = not bool(at.pose["touche"]) and (at._fantome.get_child(0) as MeshInstance3D).material_override == at._materiau_fantome_rouge
	at.valider_pose()
	await _attendre_atelier()
	var boite_id := ""
	for e in _poses(at.edition):
		if e["modele"] == "boite":
			boite_id = String(e["id"])
	var mb: MeshInstance3D = at.maillages[boite_id][0] if at.maillages.has(boite_id) else null
	at.deselectionner()
	var rouge: bool = mb != null and mb.material_overlay == at._materiau_flotte
	var lance := true
	if at.nb_flottantes > 0:   # sinon « Lancer » partirait vraiment dans le jeu
		lance = await at.lancer_jeu()
	ok = rouge_fantome and at.nb_flottantes == 2 and at.flottantes.has(boite_id) and rouge and not lance and at.avis.visible \
		and not at.chargement.visible
	_resultat(ok, "Écran : une pièce qui ne touche rien est rouge, « Lancer » refusé", "fantôme rouge : %s ; %d pièces flottent (la boîte et sa jumelle), dessinées en rouge : %s ; Lancer : %s (« %s »)" % [
		rouge_fantome, at.nb_flottantes, rouge, "refusé" if not lance else "ACCEPTÉ", at.texte_avis.text.left(70)])
	# 3. Ctrl + Z : la pièce part, plus rien ne flotte
	at.annuler()
	await _attendre_atelier()
	ok = _poses(at.edition).size() == 2 and at.nb_flottantes == 0
	_resultat(ok, "Écran : annuler (Ctrl + Z)", "%d pièces posées, %d flotte(nt)" % [_poses(at.edition).size(), at.nb_flottantes])
	# 4. enlever un module : le train avant ; le vaisseau se repose (sur son nez), la pièce sur l'aile tient toujours
	var roue: MeshInstance3D = at.maillages["Roue_avant"][0]
	at.choisir("module", "train_avant")
	var orange: bool = roue.material_overlay == at._materiau_surligne
	at.supprimer_selection()
	await _attendre_atelier()
	ok = orange and not at.maillages.has("Roue_avant") and roue.mesh == null and at.vaisseau_pose.roues.size() == 2 \
		and at.vaisseau_pose.au_sol and is_finite(at.vaisseau_pose.py) and at.nb_flottantes == 0
	_resultat(ok, "Écran : enlever un module du chasseur", "train avant enlevé (roue cachée : %s) ; posé sur %d roues et la coque : %s ; rien ne flotte : %s" % [
		roue.mesh == null, at.vaisseau_pose.roues.size(), at.vaisseau_pose.au_sol, at.nb_flottantes == 0])
	at.annuler()
	await _attendre_atelier()
	ok = at.maillages.has("Roue_avant") and roue.mesh != null and at.vaisseau_pose.roues.size() == 3 and absf(at.hauteur_roues()) < 0.02
	_resultat(ok, "Écran : le module revient (Ctrl + Z)", "roue avant de retour, posé sur 3 roues (%.1f mm du sol)" % (at.hauteur_roues() * 1000.0))
	# 5. sans fuselage, tout le reste tombe : en rouge
	at.choisir("module", "fuselage")
	at.supprimer_selection()
	await _attendre_atelier()
	var n_flotte: int = at.nb_flottantes
	var aile_rouge: bool = (at.maillages["Aile_bas_droit"][0] as MeshInstance3D).material_overlay == at._materiau_flotte
	at.annuler()
	await _attendre_atelier()
	_resultat(n_flotte > 10 and aile_rouge and at.nb_flottantes == 0, "Écran : sans fuselage, le reste ne tient plus", "%d modules et pièces flottent, ailes en rouge : %s ; remis : %d" % [
		n_flotte, aile_rouge, at.nb_flottantes])
	# 6. régler dans la fiche : le tableau ingénieur suit
	at.choisir("ajout", id1)
	var spin: SpinBox = null
	for c in at.fiche_outils.find_children("*", "SpinBox", true, false):
		spin = c
		break
	var tuile_avant := String((at.tableau.get_child(0).find_children("*", "Label", true, false)[1] as Label).text)
	var case_trouvee := spin != null
	if case_trouvee:
		spin.value = 12.0
	await _attendre_atelier()
	var tuile_apres := String((at.tableau.get_child(0).find_children("*", "Label", true, false)[1] as Label).text)
	var reglage: float = float(at.edition.element(id1)["reglages"]["poussee_kn"])
	ok = case_trouvee and absf(reglage - 12.0) < 1e-6 and tuile_avant != tuile_apres
	_resultat(ok, "Écran : régler une pièce dans sa fiche", "poussée %.3f kN (case trouvée : %s) ; masse du tableau %s → %s" % [reglage, case_trouvee, tuile_avant, tuile_apres])
	# 7. déplacer (G) : la pièce et sa jumelle changent de place ensemble
	at.deplacer_selection()
	var fus: MeshInstance3D = at.maillages["Fuselage"][0]
	var b_fus: AABB = fus.global_transform * fus.get_aabb()
	at.calculer_pose_rayon(b_fus.get_center() + Vector3(0.6, 30.0, 0.0), Vector3.DOWN)
	var sur: String = String(at.pose.get("fixe_a", ""))
	at.valider_pose()
	await _attendre_atelier()
	var e1: Dictionary = at.edition.element(id1)
	var e2: Dictionary = at.edition.element(String(e1.get("symetrique", "")))
	ok = sur != "" and not sur.begins_with("Aile") and String(e1.get("fixe_a", "")) == sur and not e2.is_empty() \
		and String(e2.get("fixe_a", "")) == sur \
		and absf(Catalogue.vecteur(e1["position"]).x + Catalogue.vecteur(e2["position"]).x) < 1e-5 and at.nb_flottantes == 0
	_resultat(ok, "Écran : déplacer une pièce (G)", "maintenant sur %s, en %s ; jumelle en %s" % [e1.get("fixe_a", ""),
		Analyse.vecteur_txt(e1.get("position", [0, 0, 0])), Analyse.vecteur_txt(e2.get("position", [0, 0, 0]))])
	# 8. enregistrer (Ctrl + S) : fichier écrit, c'est lui que le jeu chargera
	var enregistre: bool = at.enregistrer()
	var chemin: String = at.edition.chemin
	ok = enregistre and FileAccess.file_exists(chemin) and Partie.plan_choisi() == chemin and not at.edition.modifie \
		and chemin.begins_with(DOSSIER_ESSAI)
	_resultat(ok, "Écran : enregistrer", "%s (le jeu prendra ce vaisseau)" % chemin.get_file())
	at.queue_free()
	await get_tree().process_frame


# =====================================================================
# ÉTAPE 4 : L'ANALYSE INGÉNIEUR
# =====================================================================
func _tests_analyse_etape4() -> void:
	var a = Analyse.new(Plan.par_defaut())
	var v = a.v
	var tous: Array = a.plan.pieces.map(func(p): return p["id"])
	# 1. tout le vaisseau choisi = le vaisseau (masse, centre de gravité, inertie : la physique du jeu)
	var g: Dictionary = a.analyse_groupe(tous)
	var ib: Basis = g["inertie"]
	var ok: bool = absf(float(g["masse"]) - v.masse) < 1e-6 and ((g["centre"] as Vector3) - v.centre_gravite).length() < 1e-6 \
		and float(g["masse_sans"]) == 0.0 and absf(float(g["part"]) - 1.0) < 1e-9 \
		and Vector3(ib.x.x, ib.y.y, ib.z.z).distance_to(v.inertie) < 1e-6 * v.inertie.length()
	_resultat(ok, "Analyse : tout choisir = le vaisseau", "%.1f kg, centre %s, inertie %.0f / %.0f / %.0f kg·m² (physique : %.0f / %.0f / %.0f)" % [
		g["masse"], Analyse.vecteur_txt(g["centre"]), ib.x.x, ib.y.y, ib.z.z, v.inertie.x, v.inertie.y, v.inertie.z])
	# 2. « le vaisseau sans elle » = ce que donne la physique quand on l'enlève vraiment
	var ga: Dictionary = a.analyse_groupe(a.pieces_module("aile_haut_droit"))
	var ed = _ed_depart()
	ed.supprimer(["module:aile_haut_droit"])
	var v2 = VaisseauPhysique.new(ed.plan())
	# (09/12 : enlever l'aile enlève aussi pour de vrai les fils de ses moteurs : quelques dizaines de grammes)
	ok = absf(v2.masse - float(ga["masse_sans"])) < 0.3 and (v2.centre_gravite - (ga["centre_sans"] as Vector3)).length() < 1e-3 \
		and absf(float(ga["masse"]) + float(ga["masse_sans"]) - v.masse) < 1e-6 and (ga["deplacement"] as Vector3).x < -0.1
	_resultat(ok, "Analyse : le vaisseau sans une aile", "aile %.1f kg ; sans elle %.1f kg (physique %.1f), centre de gravité qui %s (physique : %s)" % [
		ga["masse"], ga["masse_sans"], v2.masse, Analyse.deplacement_txt(ga["deplacement"]), Analyse.deplacement_txt(v2.centre_gravite - v.centre_gravite)])
	# 3. répartition des masses : catégories et matières font chacune 100 %, les plus lourdes en premier
	var r: Dictionary = a.repartition_masses()
	var somme_cat := 0.0
	for c in r["par_categorie"]:
		somme_cat += float(c["masse"])
	var somme_mat := 0.0
	for c in r["par_matiere"]:
		somme_mat += float(c["masse"])
	var lourdes: Array = r["lourdes"]
	var range_ok := true
	for k in range(1, lourdes.size()):
		range_ok = range_ok and float(lourdes[k - 1]["masse"]) >= float(lourdes[k]["masse"])
	var f: Dictionary = a.fiche_masses()
	ok = absf(somme_cat - v.masse) < 1e-6 and absf(somme_mat - v.masse) < 1e-3 and range_ok and lourdes.size() == 15 \
		and (f["sections"] as Array).size() == 3 and String(f["sections"][0]["liste"][0]["choix"]["genre"]) == "categorie"
	_resultat(ok, "Analyse : répartition des masses", "catégories %.1f kg, matières %.1f kg (vaisseau %.1f) ; la plus lourde : %s (%s)" % [
		somme_cat, somme_mat, v.masse, lourdes[0]["nom"], Analyse._kg_part(lourdes[0])])
	# 4. poussées : 5 moteurs principaux, leurs couples font le couple du tableau ; chaque petit propulseur a un rôle
	var po: Dictionary = a.poussees()
	var somme_c := Vector3.ZERO
	for d in po["principaux"]:
		somme_c += d["couple"] as Vector3
	var n_roles := 0
	for g2 in po["roles"]:
		n_roles += (g2["ids"] as Array).size()
	var fp: Dictionary = a.fiche_poussees()
	var section_moteurs: Array = (fp["sections"] as Array).filter(func(x): return String(x["titre"]).begins_with("MOTEURS PRINCIPAUX"))
	ok = (po["principaux"] as Array).size() == 5 and absf(float(po["total"]) - 1.0e6) < 1.0 and somme_c.distance_to(po["couple"]) < 1.0 \
		and n_roles == v.rcs.size() and (po["axes"] as Array).size() == 3 and section_moteurs.size() == 1 \
		and (section_moteurs[0]["liste"] as Array).size() == 5 and bool(po["compense"])
	_resultat(ok, "Analyse : poussées et couple, moteur par moteur", "%d moteurs, %.0f kN ; couple %.0f N·m (somme des moteurs %.0f) ; %d propulseurs en %d rôles ; tangage %.0f %%, lacet %.0f %%, roulis %.0f %% de ce que les propulseurs compensent" % [
		(po["principaux"] as Array).size(), float(po["total"]) / 1000.0, (po["couple"] as Vector3).length(), somme_c.length(), n_roles,
		(po["roles"] as Array).size(), 100.0 * float(po["axes"][0]["part"]), 100.0 * float(po["axes"][1]["part"]), 100.0 * float(po["axes"][2]["part"])])
	# 5. symétrie du chasseur : centré ; seules quelques pièces du cockpit (manche, levier) et des buses sans jumelle
	var s: Dictionary = a.symetrie()
	var sans: Array = s["sans_jumelle"]
	var t8: Array = a.tuiles()[7]
	ok = absf(float(s["cg_x"])) < 0.001 and sans.has("Manche_piece") and sans.has("Levier_gaz_piece") and sans.size() <= 4 \
		and String(t8[0]) == "SYMÉTRIE" and String(t8[1]) == "centrée" and absf(float(s["poussee_gauche"]) - float(s["poussee_droite"])) < 1.0
	_resultat(ok, "Analyse : symétrie du chasseur", "centre de gravité à %.2f mm du milieu ; sans jumelle : %s ; tuile « %s »" % [
		float(s["cg_x"]) * 1000.0, ", ".join(sans), t8[1]])
	# 6. un moteur posé d'un seul côté : défaut de symétrie, et le vaisseau tourne vers la gauche (couple de
	#    lacet positif : moteur à droite qui pousse vers l'avant), plus que les propulseurs ne compensent.
	#    Le couple est moins que 200 kN × 3 m : le centre de gravité part aussi à droite, et les 5 moteurs du
	#    milieu, maintenant à sa gauche, tournent un peu dans l'autre sens.
	var ed3 = _ed_depart()
	var ids3: Array = ed3.ajouter("moteur_ionique", {"poussee_kn": 200.0}, Transform3D(Basis.IDENTITY, Vector3(3.0, 0.0, 2.0)), "Fuselage")
	var a3 = Analyse.new(ed3.plan())
	var s3: Dictionary = a3.symetrie()
	var t3: Dictionary = a3.tableau()
	var c3: Vector3 = t3["couple_moteurs"]
	var dans_liste: bool = (s3["elements"] as Array).any(func(e): return e["genre"] == "ajout" and e["id"] == ids3[0])
	ok = ids3.size() == 1 and float(s3["cg_x"]) > 0.01 and dans_liste and String(a3.tuiles()[7][1]).ends_with("à droite") \
		and absf(float(s3["poussee_droite"]) - float(s3["poussee_gauche"]) - 2.0e5) < 1.0 and c3.y > 1.0e5 and not bool(t3["couple_compense"]) \
		and float(a3.poussees()["axes"][1]["part"]) > 1.0
	_resultat(ok, "Analyse : un moteur d'un seul côté", "centre de gravité %s à droite ; tuile « %s » ; poussée droite − gauche %.0f kN ; couple de lacet %.0f kN·m (vers la gauche), compensé : %s" % [
		Analyse.longueur_txt(float(s3["cg_x"])), a3.tuiles()[7][1], (float(s3["poussee_droite"]) - float(s3["poussee_gauche"])) / 1000.0, c3.y / 1000.0, t3["couple_compense"]])
	# 7. la flèche courbe du couple tourne dans le bon sens (règle de la main droite), plus grande pour un plus gros couple
	var bons := 0
	for c in [Vector3(0, 0, 8000.0), Vector3(0, -2.0e5, 0), Vector3(3.0e4, 1.0e4, -5.0e3)]:
		var fc: Node3D = AtelierScript.fleche_couple(Vector3(1, 2, 3), c, Color.RED)
		var mp: Node3D = fc.get_child(1)
		var tangente: Vector3 = mp.transform.basis.y.normalized()
		var radial: Vector3 = (mp.position - tangente * 0.21 - Vector3(1, 2, 3)).normalized()
		if c.normalized().cross(radial).dot(tangente) > 0.99 and absf(radial.dot(c.normalized())) < 1e-3:
			bons += 1
		fc.free()
	ok = bons == 3 and AtelierScript.rayon_couple(1.0e3) < AtelierScript.rayon_couple(1.0e5) and AtelierScript.rayon_couple(1.0e5) < AtelierScript.rayon_couple(1.0e7)
	_resultat(ok, "Analyse : flèche du couple", "%d / 3 flèches dans le sens de rotation ; rayon %.2f / %.2f / %.2f m pour 1 kN·m / 100 kN·m / 10 MN·m" % [
		bons, AtelierScript.rayon_couple(1.0e3), AtelierScript.rayon_couple(1.0e5), AtelierScript.rayon_couple(1.0e7)])
	# 8. l'analyse de la symétrie reste rapide sur un gros vaisseau (300 pièces posées en plus)
	var ed4 = _ed_depart()
	for k in 150:
		ed4.ajouter("boite", {}, Transform3D(Basis.IDENTITY, Vector3(0.5 + 0.05 * k, -0.5, 4.0 - 0.05 * k)), "Fuselage", "", true)
	var a4 = Analyse.new(ed4.plan())
	var t0 := Time.get_ticks_usec()
	var s4: Dictionary = a4.symetrie()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	ok = a4.plan.pieces.size() > 400 and ms < 250.0 and absf(float(s4["cg_x"])) < 0.001
	_resultat(ok, "Analyse : symétrie d'un gros vaisseau", "%d pièces analysées en %.0f ms ; centre de gravité à %.2f mm du milieu" % [a4.plan.pieces.size(), ms, float(s4["cg_x"]) * 1000.0])


static func _clic_gauche() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	return ev


static func _touche(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev


static func _textes_tuile(t: Control) -> Array:
	return t.find_children("*", "Label", true, false).map(func(l): return String((l as Label).text))


func _tests_ecran_etape4() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	at.dossier_vaisseaux = DOSSIER_ESSAI
	add_child(at)
	await _attendre_atelier()
	at.case_symetrie.button_pressed = true
	# 1. Ctrl + clic : les deux ailes du haut ensemble ; leur centre de gravité (boule bleue) est au milieu
	at.choisir("piece", "Aile_haut_droit")
	at.basculer_dans_selection("piece", "Aile_haut_gauche")
	var ids: Array = at.pieces_choisies()
	var orange: bool = (at.maillages["Aile_haut_droit"][0] as MeshInstance3D).material_overlay == at._materiau_surligne \
		and (at.maillages["Aile_haut_gauche"][0] as MeshInstance3D).material_overlay == at._materiau_surligne
	var ok: bool = String(at.selection.get("genre", "")) == "groupe" and ids.size() == 2 and at.fiche_titre.text.begins_with("Sélection : 2") \
		and orange and at._cg_selection.visible and absf(at._cg_selection.position.x) < 0.01 and at.fiche_sections.get_child_count() >= 3
	_resultat(ok, "Écran : choisir plusieurs pièces (Ctrl + clic)", "« %s » ; deux ailes en orange : %s ; leur centre de gravité à %.1f cm du milieu" % [
		at.fiche_titre.text, orange, at._cg_selection.position.x * 100.0])
	# un vrai Ctrl + clic dans la vue ajoute la pièce sous la souris ; un second Ctrl + clic l'enlève
	at.camera.vue("dessus")
	await _attendre_atelier()
	var fus: MeshInstance3D = at.maillages["Fuselage"][0]
	var pos: Vector2 = at.camera.unproject_position((fus.global_transform * fus.get_aabb()).get_center())
	var sous: String = at.piece_sous(pos)
	at._demande_clic = pos
	at._demande_clic_ctrl = true
	await _attendre_atelier()
	var avec: bool = at.selection.get("genre", "") == "groupe" and (at.selection["elements"] as Array).size() == 3
	at._demande_clic = pos
	at._demande_clic_ctrl = true
	await _attendre_atelier()
	var sans: bool = at.selection.get("genre", "") == "groupe" and (at.selection["elements"] as Array).size() == 2
	_resultat(sous != "" and avec and sans, "Écran : Ctrl + clic dans la vue", "sous la souris : « %s » ; ajoutée : %s, retirée : %s" % [sous, avec, sans])
	at.camera.vue("trois_quarts")
	# 2. un clic sur une tuile ouvre sa page détaillée
	var tuiles_ok: bool = at.tableau.get_child_count() == 10   # (étape 5 : AVANT LE VOL ; étape 8 : CABINE)
	(at.tableau.get_child(7) as Control).gui_input.emit(_clic_gauche())
	var page_sym: bool = at.selection == {"genre": "analyse", "id": "symetrie"} and at.fiche.visible and at.fiche_titre.text == "Symétrie gauche-droite"
	var manche_orange: bool = not at.maillages.has("Manche_piece") or (at.maillages["Manche_piece"][0] as MeshInstance3D).material_overlay == at._materiau_surligne
	(at.tableau.get_child(0) as Control).gui_input.emit(_clic_gauche())
	var page_masses: bool = at.fiche_titre.text == "Répartition des masses" and at.fiche_sections.get_child_count() > 20
	_resultat(tuiles_ok and page_sym and manche_orange and page_masses, "Écran : tuiles cliquables", "9 tuiles : %s ; « Symétrie » ouvre « %s » (manche en orange : %s) ; « Masse » ouvre « %s » (%d lignes)" % [
		tuiles_ok, "Symétrie gauche-droite" if page_sym else at.fiche_titre.text, manche_orange, at.fiche_titre.text, at.fiche_sections.get_child_count()])
	# un clic sur une ligne de la page choisit ces pièces dans le vaisseau
	var lignes: Array = at.fiche_sections.get_children().filter(func(c): return c is PanelContainer and (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP)
	var derniere: Control = lignes[-1] if not lignes.is_empty() else null
	if derniere != null:
		derniere.gui_input.emit(_clic_gauche())
	ok = derniere != null and String(at.selection.get("genre", "")) in ["piece", "ajout", "module"] and at.fiche_titre.text != "Répartition des masses"
	_resultat(ok, "Écran : une ligne de la page choisit ses pièces", "%d lignes cliquables ; la dernière ouvre « %s »" % [lignes.size(), at.fiche_titre.text])
	# 3. « Poussées » : flèches de chaque moteur, et la flèche courbe du couple (violette : compensé)
	(at.tableau.get_child(1) as Control).gui_input.emit(_clic_gauche())
	var fl_c: Node3D = at._fleche_couple
	var couleur_avant := Color.BLACK
	if fl_c.get_child_count() > 0:
		couleur_avant = ((fl_c.get_child(0).get_child(0) as MeshInstance3D).material_override as StandardMaterial3D).albedo_color
	ok = at.fiche_titre.text == "Poussées et couple" and at.case_poussees.button_pressed and at._fleches_poussee.visible and fl_c.visible \
		and fl_c.get_child_count() == 1 and couleur_avant.b > 0.9 and at._fleches_poussee.get_child_count() == 6
	_resultat(ok, "Écran : page des poussées et flèche du couple", "« %s » ; %d flèches de poussée ; flèche du couple : %d, couleur %s" % [
		at.fiche_titre.text, at._fleches_poussee.get_child_count(), fl_c.get_child_count(), couleur_avant])
	# un gros moteur d'un seul côté : la flèche du couple devient rouge, la tuile Symétrie le dit
	at.case_symetrie.button_pressed = false
	at.edition.ajouter("moteur_ionique", {"poussee_kn": 400.0}, Transform3D(Basis.IDENTITY, Vector3(1.0, -0.2, 2.6)), "Fuselage")
	await _attendre_atelier()
	var couleur_apres := Color.BLACK
	if fl_c.get_child_count() > 0:
		couleur_apres = ((fl_c.get_child(0).get_child(0) as MeshInstance3D).material_override as StandardMaterial3D).albedo_color
	var t_sym: Array = _textes_tuile(at.tableau.get_child(7))
	ok = couleur_apres.r > 0.9 and couleur_apres.g < 0.4 and String(t_sym[1]).ends_with("à droite") and at._fleches_poussee.get_child_count() == 7
	_resultat(ok, "Écran : un moteur d'un seul côté", "flèche du couple %s ; tuile Symétrie « %s » ; %d flèches" % [couleur_apres, t_sym[1], at._fleches_poussee.get_child_count()])
	at.annuler()
	await _attendre_atelier()
	at.case_symetrie.button_pressed = true
	# 4. la salle à part : l'aile haute droite seule, le reste du vaisseau et le hangar disparaissent
	at.choisir("module", "aile_haut_droit")
	var masse_aile: float = float(at.analyse._masse_de(at.analyse.pieces_module("aile_haut_droit"))[0])
	var aile: MeshInstance3D = at.maillages["Aile_haut_droit"][0]
	var calques_fus: int = fus.layers
	var calques_aile: int = aile.layers
	var cam_avant: Vector3 = at.camera.global_position
	at.entrer_salle()
	await _attendre_atelier()
	var t0: Array = _textes_tuile(at.tableau.get_child(0))
	var r_fus: Array = _rayon_vers(fus, Vector3.DOWN)
	var touche_fus: Dictionary = at._rayon_monde(r_fus[0], r_fus[1])
	var r_aile: Array = _rayon_vers(aile, Vector3.DOWN)
	var touche_aile: Dictionary = at._rayon_monde(r_aile[0], r_aile[1])
	var aile_touchee: bool = not touche_aile.is_empty() and String(touche_aile["collider"].get_meta("piece", "")) == "Aile_haut_droit"
	var cible_ok: bool = at.camera.cible.distance_to((aile.global_transform * aile.get_aabb()).get_center()) < 2.0
	ok = not at.salle.is_empty() and at.hangar.en_salle and not at.hangar.sol.visible and at.hangar.salle.visible and at.bandeau_salle.visible \
		and fus.layers == 1 << (AtelierScript.CALQUE_CACHE - 1) and aile.layers == calques_aile and touche_fus.is_empty() and aile_touchee \
		and String(t0[0]) == "MASSE DU MORCEAU" and String(t0[1]) == "%s kg" % Analyse.nombre(masse_aile, 1) and cible_ok \
		and at._centre_gravite.position.length() > 0.5
	_resultat(ok, "Écran : la salle à part", "« %s » ; fuselage caché : %s, aile visible : %s ; la souris ne touche que l'aile : %s ; tuile « %s : %s » ; caméra sur l'aile : %s" % [
		at.texte_salle.text, fus.layers != calques_fus, aile.layers == calques_aile, touche_fus.is_empty() and aile_touchee, t0[0], t0[1], cible_ok])
	# poser une pièce dans la salle : elle y entre (sa jumelle, sur l'autre aile, reste cachée avec le vaisseau)
	at.commencer_pose("propulseur", {})
	at.calculer_pose_rayon(r_aile[0], r_aile[1])
	var sur: String = String(at.pose.get("fixe_a", ""))
	at.valider_pose()
	await _attendre_atelier()
	var ici := ""
	var la_bas := ""
	for e in _poses(at.edition):
		if String(e.get("fixe_a", "")) == "Aile_haut_droit":
			ici = String(e["id"])
		elif String(e.get("fixe_a", "")) == "Aile_haut_gauche":
			la_bas = String(e["id"])
	var m_ici: MeshInstance3D = at.maillages[ici][0] if at.maillages.has(ici) else null
	var m_la: MeshInstance3D = at.maillages[la_bas][0] if at.maillages.has(la_bas) else null
	var t0b: Array = _textes_tuile(at.tableau.get_child(0))
	ok = sur == "Aile_haut_droit" and m_ici != null and m_la != null and (at.salle["cles"] as Dictionary).has(ici) \
		and m_ici.layers != 1 << (AtelierScript.CALQUE_CACHE - 1) and m_la.layers == 1 << (AtelierScript.CALQUE_CACHE - 1) \
		and String(t0b[1]) == "%s kg" % Analyse.nombre(masse_aile + at.analyse.masse_ajout(ici), 1)
	_resultat(ok, "Écran : poser une pièce dans la salle à part", "posée sur %s, dans la salle : %s ; jumelle cachée : %s ; masse du morceau %s" % [
		sur, (at.salle.get("cles", {}) as Dictionary).has(ici), m_la != null and m_la.layers == 1 << (AtelierScript.CALQUE_CACHE - 1), t0b[1]])
	# un clic sur une tuile de la salle : la fiche du morceau
	(at.tableau.get_child(0) as Control).gui_input.emit(_clic_gauche())
	var fiche_morceau: bool = at.selection == {"genre": "module", "id": "aile_haut_droit"}
	# 5. I : remettre en place ; tout revient, la pièce posée reste sur l'aile
	at._unhandled_input(_touche(KEY_I))
	await _attendre_atelier()
	var t0c: Array = _textes_tuile(at.tableau.get_child(0))
	ok = fiche_morceau and at.salle.is_empty() and not at.hangar.en_salle and at.hangar.sol.visible and not at.bandeau_salle.visible \
		and fus.layers == calques_fus and m_la.layers != 1 << (AtelierScript.CALQUE_CACHE - 1) and at.camera.global_position.distance_to(cam_avant) < 0.01 \
		and String(t0c[0]) == "MASSE" and _poses(at.edition).size() == 2 and at._centre_gravite.position.length() < 1e-6 and at.nb_flottantes == 0
	_resultat(ok, "Écran : remettre en place (I)", "fiche du morceau : %s ; vaisseau et hangar revenus : %s ; caméra revenue : %s ; pièces posées : %d, rien ne flotte : %s" % [
		fiche_morceau, fus.layers == calques_fus and at.hangar.sol.visible, at.camera.global_position.distance_to(cam_avant) < 0.01,
		_poses(at.edition).size(), at.nb_flottantes == 0])
	# Échap : d'abord on ne choisit plus rien, puis on sort de la salle
	at.choisir("module", "canons")
	at.entrer_salle()
	at._unhandled_input(_touche(KEY_ESCAPE))
	var encore_dedans: bool = not at.salle.is_empty() and at.selection.is_empty()
	at._unhandled_input(_touche(KEY_ESCAPE))
	_resultat(encore_dedans and at.salle.is_empty(), "Écran : Échap sort de la salle à part", "1er Échap : rien de choisi, toujours dans la salle (%s) ; 2e : dehors (%s)" % [encore_dedans, at.salle.is_empty()])
	# 6. enlever une sélection d'un coup (Suppr) : pièce posée + module ; la pièce du chasseur reste ; un Ctrl + Z remet tout
	await _attendre_atelier()
	at.choisir("ajout", ici)
	at.basculer_dans_selection("module", "canons")
	at.basculer_dans_selection("piece", "Fuselage")
	var n_avant: int = at.plan.pieces.size()
	at.supprimer_selection()
	await _attendre_atelier()
	var enleve: bool = _poses(at.edition).is_empty() and at.analyse.pieces_module("canons").is_empty() and at.analyse.a_piece("Fuselage")
	var texte_avis: String = at.texte_avis.text
	at.annuler()
	await _attendre_atelier()
	ok = enleve and at.plan.pieces.size() == n_avant and _poses(at.edition).size() == 2 and not at.analyse.pieces_module("canons").is_empty()
	_resultat(ok, "Écran : enlever une sélection d'un coup", "« %s » ; un Ctrl + Z : %d pièces (avant : %d)" % [texte_avis, at.plan.pieces.size(), n_avant])
	at.queue_free()
	await get_tree().process_frame



# =====================================================================
# ÉTAPE 5 — A. LE JEU DESSINE TOUT LE PLAN
# =====================================================================
## Un plan pour les essais : le chasseur de départ (moins des modules), plus des pièces posées
## ([modèle, réglages, position, rotation en degrés]) et des pièces écrites à la main (sans ensemble).
static func _plan_essai(poses: Array, bruts := [], enlever := []):
	var ed = _ed_depart()
	if not enlever.is_empty():
		ed.supprimer(enlever.map(func(m): return "module:" + m))
	var d: Dictionary = ed.donnees.duplicate(true)
	var n := 0
	for a in poses:
		n += 1
		var id := "essai_%d" % n
		var r := Pieces.reglages_complets(String(a[0]), a[1])
		var e := {"id": id, "type": "ensemble", "modele": a[0], "nom": "%s %d" % [Pieces.nom(String(a[0])), n], "reglages": r}
		var rot: Vector3 = a[3] if a.size() > 3 else Vector3.ZERO
		Edition.ecrire_xf(e, Transform3D(Basis.from_euler(rot * PI / 180.0), a[2]))
		e["pieces"] = Pieces.pieces(String(a[0]), r, id)
		(d["pieces"] as Array).append(e)
	for b in bruts:
		(d["pieces"] as Array).append(b)
	var p = Plan.new()
	p.lire_dictionnaire(d)
	return p


## Les pièces d'un modèle tout fait, écrites à la main au premier niveau du plan (déplacées de « dx »).
static func _pieces_brutes(modele: String, reglages: Dictionary, prefixe: String, dx: Vector3) -> Array:
	var liste := []
	for q in Pieces.pieces(modele, Pieces.reglages_complets(modele, reglages), ""):
		var c: Dictionary = (q as Dictionary).duplicate(true)
		c["id"] = prefixe + String(c["id"]).trim_prefix("/")
		for k in ["centre", "point", "position"]:
			if c.has(k):
				var v := _v(c[k]) + dx
				c[k] = [v.x, v.y, v.z]
		liste.append(c)
	return liste


## Une pièce du chasseur de départ (écrite dans son fichier), d'un type donné, copiée sous un autre nom.
static func _copie_piece_depart(type: String, id: String, dx: Vector3) -> Dictionary:
	var pile: Array = (Plan.par_defaut().donnees["pieces"] as Array).duplicate()
	while not pile.is_empty():
		var q = pile.pop_front()
		if not (q is Dictionary):
			continue
		if String(q.get("type", "")) == type and not q.has("articulation"):
			var c: Dictionary = (q as Dictionary).duplicate(true)
			c["id"] = id
			for k in ["centre", "point", "position"]:
				if c.has(k):
					var v := _v(c[k]) + dx
					c[k] = [v.x, v.y, v.z]
			return c
		pile.append_array(q.get("pieces", []))
	return {}


## Ce que dessine un modèle : surfaces et triangles de chaque maillage (même ceux des jets, cachés au repos).
static func _compte_reel(racine: Node) -> Dictionary:
	var r := {"surfaces": 0, "triangles": 0, "maillages": 0}
	for n in racine.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null or m.is_queued_for_deletion():
			continue
		r["maillages"] += 1
		for s in m.mesh.get_surface_count():
			r["surfaces"] += 1
			var a := m.mesh.surface_get_arrays(s)
			var ix = a[Mesh.ARRAY_INDEX]
			r["triangles"] += ((ix as PackedInt32Array).size() if ix != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return r


## Sens des triangles (rapport des faces tournées vers leurs normales) : 1 = toutes, comme une boîte.
static func _faces_dehors(m: Mesh, signe_ref: float) -> float:
	var bons := 0
	var tous := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in range(0, ix.size() - 2, 3):
			var c := (vs[ix[k + 1]] - vs[ix[k]]).cross(vs[ix[k + 2]] - vs[ix[k]])
			if c.length() < 1e-9:
				continue
			var n := ns[ix[k]] + ns[ix[k + 1]] + ns[ix[k + 2]]
			tous += 1
			if signf(c.dot(n)) == signe_ref:
				bons += 1
	return float(bons) / maxf(tous, 1.0)


static func _signe_boite() -> float:
	var a := BoxMesh.new().get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	return signf((vs[ix[1]] - vs[ix[0]]).cross(vs[ix[2]] - vs[ix[0]]).dot(ns[ix[0]]))


func _nouveau_dessin(p, v) -> Array:
	var ext: Node3D = (load("res://modeles/vaisseau/vaisseau_exterieur.glb") as PackedScene).instantiate()
	var mv = ModeleVaisseau.new(ext, v)
	var d = DessinVaisseau.new(ext, mv, null)
	return [ext, d]


func _tests_dessin_etape5() -> void:
	# 1. des pièces écrites à la main (sans dessin Blender) : chacune est dessinée, là où la physique la voit
	var bruts := []
	bruts.append_array(_pieces_brutes("boite", {}, "brut_boite", Vector3(0.0, 2.0, 1.0)))
	bruts.append_array(_pieces_brutes("reservoir", {}, "brut_reservoir", Vector3(1.5, 1.6, 2.0)))
	bruts.append_array(_pieces_brutes("poutre", {}, "brut_poutre", Vector3(-1.5, 1.6, 2.0)))
	bruts.append_array(_pieces_brutes("plaque", {"matiere": "verre_aluminosilicate"}, "brut_vitre", Vector3(0.0, 2.6, 2.5)))
	bruts.append_array(_pieces_brutes("aile", {}, "brut_aile", Vector3(3.0, 1.0, 3.0)))
	bruts.append_array(_pieces_brutes("propulseur", {}, "brut_rcs", Vector3(0.0, 2.2, 4.0)))
	bruts.append_array(_pieces_brutes("moteur_ionique", {}, "brut_moteur", Vector3(0.0, 2.0, 6.0)))
	bruts.append(_copie_piece_depart("roue", "brut_roue", Vector3(0.0, 0.0, -2.0)))
	bruts.append(_copie_piece_depart("structure", "brut_structure", Vector3(0.0, 3.0, 0.0)))
	var p = _plan_essai([["plaque", {"matiere": "verre_aluminosilicate"}, Vector3(0.0, 1.2, 1.5)]], bruts)
	var v = VaisseauPhysique.new(p)
	var r := _nouveau_dessin(p, v)
	var ext: Node3D = r[0]
	var d = r[1]
	d.construire(p, v)
	var attendus := []
	for b in bruts:
		if DessinVaisseau.TYPES_DESSINES.has(String(b.get("type", ""))):
			attendus.append(String(b["id"]))
	var manquent := attendus.filter(func(id): return not d.bruts.has(id) or (d.maillages_bruts[id] as Array).is_empty())
	var types := {}
	for id in d.bruts:
		if String(id).ends_with("/prises"):
			continue
		types[String(p.pieces.filter(func(q): return q["id"] == id)[0]["type"])] = true
	# chaque bloc, poutre ou plaque est dessiné centré sur son centre de masse (celui de la physique)
	var ecart_max := 0.0
	for q in p.pieces:
		if d.bruts.has(String(q["id"])) and String(q["type"]) in ["bloc", "poutre", "plaque"]:
			var mi: MeshInstance3D = d.maillages_bruts[String(q["id"])][0]
			var c: Vector3 = DessinVaisseau._relatif(mi, ext) * mi.get_aabb().get_center()
			ecart_max = maxf(ecart_max, c.distance_to(q["masse_calculee"]["centre"]))
	var par_id := {}
	for t in v.moteurs + v.rcs:
		par_id[String(t["id"])] = t
	var relies := 0
	var brillants := 0
	for id in d.lueurs_bruts:
		for mi in d.lueurs_bruts[id]:
			brillants += 1
			if par_id.has(String((mi as Node).get_meta("extras", {}).get("id_physique", ""))):
				relies += 1
	var ok: bool = p.valide() and manquent.is_empty() and types.size() >= 8 and ecart_max < 0.005 and brillants >= 4 and relies == brillants
	_resultat(ok, "Dessin (étape 5) : chaque pièce du plan est dessinée", "%d pièces écrites à la main dessinées (%s) ; manquent : %s ; écart au centre de masse %.1f mm ; %d lueurs et jets reliés à la physique sur %d" % [
		d.bruts.size(), ", ".join(types.keys()), manquent, ecart_max * 1000.0, relies, brillants])
	# 2. une plaque en verre est une VITRE : transparente, sans ombre ; le système de lumière en fait une vraie
	#    vitre (loi de Fresnel, comme la verrière)
	var vitres := []
	for dico in [d.maillages_bruts, d.maillages_ajouts]:
		for id in dico:
			for mi in dico[id]:
				if bool((mi as Node).get_meta("vitre", false)):
					vitres.append(mi)
	var transparentes := vitres.filter(func(mi): return ((mi as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
		and (mi as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).size()
	var obj = Objets.new()
	obj.convertir(ext, ext)
	var vraies := vitres.filter(func(mi): return (mi as MeshInstance3D).get_surface_override_material(0) is ShaderMaterial \
		and ((mi as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial).shader == Objets.ShaderVitre).size()
	obj.liberer()
	ok = vitres.size() == 2 and transparentes == 2 and vraies == 2 and int(DessinVaisseau.compter(p)["vitres"]) == 2
	_resultat(ok, "Dessin (étape 5) : une plaque en verre est une vraie vitre", "%d vitres (une posée, une écrite à la main) : transparentes et sans ombre %d, vraies vitres du système de lumière %d" % [
		vitres.size(), transparentes, vraies])
	ext.free()
	# 3. FUSION (jeu) : les pièces posées de même matière ne font plus qu'un maillage ; les triangles sont les
	#    mêmes, une pièce vue en miroir (jumelle) garde ses faces dehors, et les lueurs restent reliées
	var ed = _ed_depart()
	for k in 12:
		ed.ajouter("boite", {}, Transform3D(Basis.IDENTITY, Vector3(-1.5 + 0.25 * k, 1.4, 1.0 + 0.1 * k)), "Fuselage")
	ed.ajouter("poutre", {}, Transform3D(Basis.from_euler(Vector3(0.3, 0.5, 0.2)), Vector3(1.2, 1.0, 2.0)), "Fuselage", "", true)
	ed.ajouter("reservoir", {}, Transform3D(Basis.from_euler(Vector3(0.0, 0.4, 0.0)), Vector3(1.4, 0.4, 3.0)), "Fuselage", "", true)
	ed.ajouter("moteur_ionique", {"poussee_kn": 150.0}, Transform3D(Basis.IDENTITY, Vector3(2.6, -0.45, 2.4)), "Aile_bas_droit", "aile_bas_droit", true)
	ed.ajouter("plaque", {"matiere": "verre_aluminosilicate"}, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.3, 2.5)), "Fuselage")
	var p2 = ed.plan()
	var v2 = VaisseauPhysique.new(p2)
	var r1 := _nouveau_dessin(p2, v2)
	var r2 := _nouveau_dessin(p2, v2)
	(r1[1]).construire(p2, v2)
	(r2[1]).construire(p2, v2, true)
	var c1 := _compte_reel(r1[0])
	var c2 := _compte_reel(r2[0])
	var d2 = r2[1]
	var signe := _signe_boite()
	var pire := 1.0
	for fm in d2.fusions:
		pire = minf(pire, _faces_dehors((fm as MeshInstance3D).mesh, signe))
	var lueurs_ok := true
	var nb_lueurs := 0
	for id in d2.lueurs_ajouts:
		for mi in d2.lueurs_ajouts[id]:
			nb_lueurs += 1
			lueurs_ok = lueurs_ok and is_instance_valid(mi) and not (mi as Node).is_queued_for_deletion() and (mi as Node).get_meta("extras", {}).has("id_physique")
	var pieces_posees: int = _poses(ed).size()
	var gain: int = int(c1["surfaces"]) - int(c2["surfaces"])
	ok = c1["triangles"] == c2["triangles"] and gain >= pieces_posees and pire > 0.999 and lueurs_ok and nb_lueurs == 4 \
		and d2.fusions.size() * 4 < int(c1["surfaces"])   # 09/12 : les appareils ont plusieurs matières (8 au plus, PALETTE_APPAREILS)
	_resultat(ok, "Dessin (étape 5) : le jeu fusionne les pièces posées", "%d pièces posées : %d surfaces → %d (%d maillages fusionnés), triangles %d → %d ; faces dehors (jumelles en miroir comprises) : %.1f %% ; %d lueurs et jets toujours reliés : %s" % [
		pieces_posees, c1["surfaces"], c2["surfaces"], d2.fusions.size(), c1["triangles"], c2["triangles"], pire * 100.0, nb_lueurs, lueurs_ok])
	# 4. le COMPTE (contrôle avant le vol) dit exactement ce que la carte graphique dessinera, avec et sans fusion
	var k1: Dictionary = DessinVaisseau.compter(p2, false)
	var k2: Dictionary = DessinVaisseau.compter(p2, true)
	var k0: Dictionary = DessinVaisseau.compter(Plan.par_defaut(), false)
	var p0 = Plan.par_defaut()
	var v0 = VaisseauPhysique.new(p0)
	var r0 := _nouveau_dessin(p0, v0)
	(r0[1]).construire(p0, v0, false)
	var c0 := _compte_reel(r0[0])
	ok = k1["surfaces"] == c1["surfaces"] and k1["triangles"] == c1["triangles"] and k2["surfaces"] == c2["surfaces"] and k2["triangles"] == c2["triangles"] \
		and k0["surfaces"] == c0["surfaces"] and k0["triangles"] == c0["triangles"]
	_resultat(ok, "Dessin (étape 5) : le compte des surfaces et triangles est exact", "chasseur %d surfaces / %d triangles (dessiné : %d / %d) ; avec les pièces posées : sans fusion %d / %d (dessiné %d / %d), fusionné %d / %d (dessiné %d / %d)" % [
		k0["surfaces"], k0["triangles"], c0["surfaces"], c0["triangles"], k1["surfaces"], k1["triangles"], c1["surfaces"], c1["triangles"],
		k2["surfaces"], k2["triangles"], c2["surfaces"], c2["triangles"]])
	for x in [r0, r1, r2]:
		(x[0] as Node).free()


# =====================================================================
# ÉTAPE 5 — B. LE CONTRÔLE AVANT LE VOL
# =====================================================================
static func _trouve(c, niveau: String, debut: String) -> Dictionary:
	for e in c.elements:
		if e["niveau"] == niveau and String(e["titre"]).begins_with(debut):
			return e
	return {}


static func _resume(c) -> String:
	return "; ".join(c.elements.filter(func(e): return e["niveau"] != ControleVol.OK).map(func(e): return "%s %s" % [ControleVol.symbole(e["niveau"]), e["titre"]]))


func _tests_controle_vol() -> void:
	# 1. le chasseur de départ : prêt (ni blocage ni avertissement), environ 60 images/s, il tient sur ses roues
	var t0 := Time.get_ticks_msec()
	var c = ControleVol.new(Plan.par_defaut())
	var duree := Time.get_ticks_msec() - t0
	var parts: Array = c.sol.get("parts", [])
	var ok: bool = not c.bloque() and not c.avertit() and c.tuile()[1] == "prêt" and float(c.charge["ips"]) >= 59.0 and bool(c.sol["stable"]) \
		and parts.size() == 3 and absf(float(parts[0]) + float(parts[1]) + float(parts[2]) - 1.0) < 1e-6 and float(parts[0]) < float(parts[1])
	_resultat(ok, "Contrôle avant le vol : le chasseur de départ est prêt", "%s ; ≈ %d images/s ; part du poids sur les roues %s ; pour information : %s (%d ms)" % [
		c.tuile()[1], roundi(float(c.charge["ips"])), parts.map(func(x): return "%.0f %%" % (100.0 * x)), _resume(c), duree])
	# 2. les couleurs de toutes les matières, et celles des pièces toutes faites, existent sous une vraie
	#    lumière (entre le charbon et la neige) : poser une pièce du catalogue ne fait jamais d'avertissement
	var hors := []
	var couleurs := []
	for m in Catalogue.MATIERES:
		couleurs.append([m, Pieces._couleur(m)])
	for modele in Pieces.MODELES:
		for fo in Pieces.dessin(modele, {}):
			if String(fo["role"]) == "":
				couleurs.append([modele, fo["couleur"]])
	for cc in couleurs:
		var col := (cc[1] as Color).srgb_to_linear()
		var y := 0.2126 * col.r + 0.7152 * col.g + 0.0722 * col.b
		if y < ControleVol.ALBEDO_MIN or y > ControleVol.ALBEDO_MAX:
			hors.append("%s %.3f" % [cc[0], y])
	_resultat(hors.is_empty(), "Contrôle avant le vol : les couleurs sont possibles", "%d couleurs (%d matières, et les pièces toutes faites) entre %.2f et %.2f d'albédo ; hors bornes : %s" % [
		couleurs.size(), Catalogue.MATIERES.size(), ControleVol.ALBEDO_MIN, ControleVol.ALBEDO_MAX, hors])
	# 3. AU SOL : un lest à l'arrière le fait basculer ; un lest énorme écrase les amortisseurs ; deux roues, pas de train
	var cg: Vector3 = VaisseauPhysique.new(Plan.par_defaut()).centre_gravite
	var lest_arriere := {"id": "lest", "type": "masse", "masse_kg": 40000.0, "centre": [0.0, 0.0, 10.0]}
	var c_bascule = ControleVol.new(_plan_essai([], [lest_arriere]))
	var lest_lourd := {"id": "lest", "type": "masse", "masse_kg": 80000.0, "centre": [cg.x, cg.y, cg.z]}
	var c_butee = ControleVol.new(_plan_essai([], [lest_lourd]))
	var c_deux = ControleVol.new(_plan_essai([], [], ["train_avant"]))
	var c_sans = ControleVol.new(_plan_essai([], [], ["train_avant", "train_arriere_gauche", "train_arriere_droit"]))
	var bascule := _trouve(c_bascule, ControleVol.AVERTIT, "Il bascule vers l'arrière")
	var butees: int = c_butee.elements.filter(func(e): return e["niveau"] == ControleVol.AVERTIT and String(e["titre"]).ends_with("amortisseur en butée")).size()
	ok = not bascule.is_empty() and butees == 3 and not _trouve(c_deux, ControleVol.AVERTIT, "Seulement 2 roues").is_empty() \
		and not _trouve(c_sans, ControleVol.AVERTIT, "Pas de train").is_empty() and not c_bascule.bloque() and not c_sans.bloque()
	_resultat(ok, "Contrôle avant le vol : au sol", "lest de 40 t à l'arrière : « %s » (%s) ; 80 t au centre : %d amortisseurs en butée ; sans train avant : %s ; sans train : %s" % [
		bascule.get("titre", "RIEN"), bascule.get("valeur", ""), butees, _resume(c_deux), _resume(c_sans)])
	# 4. LUMIÈRE : une boîte posée sur le nez, devant la verrière : la vue du pilote est cachée
	var c_vue = ControleVol.new(_plan_essai([["boite", {"hauteur_m": 0.6}, Vector3(0.0, 0.7, -2.4)]]))
	var vue := _trouve(c_vue, ControleVol.AVERTIT, "Boîte")
	var c_cote = ControleVol.new(_plan_essai([["boite", {}, Vector3(0.0, -0.8, 3.5)]]))
	ok = not vue.is_empty() and String(vue["titre"]).ends_with("devant la verrière") and String(vue["choix"].get("id", "")) == "essai_1" \
		and _trouve(c_cote, ControleVol.AVERTIT, "Boîte").is_empty() and not c_cote.avertit()
	_resultat(ok, "Contrôle avant le vol : une pièce devant la verrière", "boîte sur le nez : « %s » ; boîte sous le ventre : %s" % [
		vue.get("titre", "RIEN"), _resume(c_cote) if c_cote.avertit() else "rien à dire"])
	# 5. EN VOL : sans ailes (et leurs moteurs), ni moteur central, ni levage : aucun moteur principal, et il ne
	#    quitte pas le sol ; sans le seul moteur central, il ne décolle plus à la verticale (pour information)
	var c_sol = ControleVol.new(_plan_essai([], [], ["aile_haut_gauche", "aile_haut_droit", "aile_bas_gauche", "aile_bas_droit", "moteurs_levage", "moteur_central"]))
	var sol_e := _trouve(c_sol, ControleVol.AVERTIT, "Il ne peut pas quitter le sol")
	var sans_m := _trouve(c_sol, ControleVol.AVERTIT, "Aucun moteur principal")
	var c_moteur = ControleVol.new(_plan_essai([], [], ["moteur_central"]))
	ok = not sol_e.is_empty() and not sans_m.is_empty() and not c_sol.bloque() and c_moteur.nombre_de(ControleVol.BLOQUE) == 0 \
		and not _trouve(c_moteur, ControleVol.INFO, "Pas de décollage vertical").is_empty()
	_resultat(ok, "Contrôle avant le vol : en vol", "sans ailes, moteur central ni levage : %s (« %s ») ; sans moteur central : %s" % [_resume(c_sol), sol_e.get("texte", "RIEN"), _resume(c_moteur)])
	# 6. VITESSE DU PC : 520 petites boîtes de même matière (fusionnées : le PC suit) ; un vaisseau de 33 m ;
	#    1 000 plaques de verre (chaque vitre coûte : trop lourd, le vol est bloqué)
	var poses := []
	for k in 520:
		poses.append(["boite", {"largeur_m": 0.2, "hauteur_m": 0.2, "longueur_m": 0.2, "masse_kg": 5.0},
			Vector3(-5.0 + 0.5 * (k % 21), -2.0 - 0.3 * (k / 210), -6.0 + 0.5 * ((k / 21) % 10))])
	t0 = Time.get_ticks_msec()
	var c_520 = ControleVol.new(_plan_essai(poses))
	var duree_520 := Time.get_ticks_msec() - t0
	var e520 := _trouve(c_520, ControleVol.AVERTIT, "%d pièces posées" % (520 + AJOUTS_DEPART))
	var c_long = ControleVol.new(_plan_essai([["boite", {}, Vector3(0.0, 0.5, 18.0)], ["boite", {}, Vector3(0.0, 0.5, -14.0)]]))
	var e_long := _trouve(c_long, ControleVol.AVERTIT, "33")
	var vitres := []
	for k in 1000:
		vitres.append(["plaque", {"matiere": "verre_aluminosilicate", "longueur_m": 0.3, "largeur_m": 0.3}, Vector3(-5.0 + 0.4 * (k % 25), 3.0 + 0.2 * (k / 250), -5.0 + 0.4 * ((k / 25) % 10))])
	var c_vitres = ControleVol.new(_plan_essai(vitres))
	var trop := _trouve(c_vitres, ControleVol.BLOQUE, "Trop lourd")
	var compte: Dictionary = c_520.charge["compte"]
	var sans_fusion: Dictionary = c_520.charge["sans_fusion"]
	ok = not e520.is_empty() and float(c_520.charge["ips"]) >= ControleVol.IPS_AVERTIT and not c_520.bloque() and int(compte["surfaces"]) * 5 < int(sans_fusion["surfaces"]) \
		and not e_long.is_empty() and not trop.is_empty() and c_vitres.bloque() and float(c_vitres.charge["ips"]) < float(c_520.charge["ips"]) \
		and c_vitres.tuile()[1] == "BLOQUÉ"
	_resultat(ok, "Contrôle avant le vol : vitesse du PC", "520 boîtes : « %s », ≈ %d images/s (%d surfaces au lieu de %d grâce à la fusion, contrôle en %d ms) ; %s ; 1 000 vitres : « %s »" % [
		e520.get("titre", "RIEN"), roundi(float(c_520.charge["ips"])), compte["surfaces"], sans_fusion["surfaces"], duree_520, e_long.get("titre", "RIEN"), trop.get("titre", "RIEN")])
	# 7. PLAN : un plan illisible, et des pièces qui flottent (vues par l'atelier, ou enregistrées par lui)
	var illisible = Plan.new()
	illisible.lire_texte("{\"format\": \"plan-vaisseau\", \"pieces\": [{\"id\": \"x\", \"type\": \"inconnu\"}]}")
	var c_ill = ControleVol.new(illisible)
	var c_flotte = ControleVol.new(_plan_essai([["boite", {}, Vector3(0.0, 6.0, 0.0)]]), null, {"flottantes": ["essai_1"]})
	var p_enr = _plan_essai([["boite", {}, Vector3(0.0, 6.0, 0.0)]])
	p_enr.donnees["atelier"] = {"flottantes": ["essai_1"]}
	var c_enr = ControleVol.new(p_enr)
	var c_fuselage = ControleVol.new(_plan_essai([], [], ["fuselage"]))
	var fl := _trouve(c_flotte, ControleVol.BLOQUE, "1 pièce ne touche rien")
	ok = c_ill.bloque() and c_ill.tuile()[1] == "BLOQUÉ" and not fl.is_empty() and String(fl["choix"].get("id", "")) == "essai_1" and c_enr.bloque() \
		and c_fuselage.bloque() and not ControleVol.new(_plan_essai([["boite", {}, Vector3(0.0, 6.0, 0.0)]])).bloque()
	_resultat(ok, "Contrôle avant le vol : ce qui bloque le départ", "plan illisible : %s ; boîte qui flotte : « %s » ; enregistrée par l'atelier : %s ; sans fuselage : %s" % [
		_resume(c_ill), fl.get("titre", "RIEN"), _resume(c_enr), _resume(c_fuselage).left(90)])
	# 8. la page du contrôle : une section par sujet, chaque ligne expliquée
	var f: Dictionary = c_vue.fiche()
	var titres: Array = (f["sections"] as Array).map(func(sct): return sct["titre"])
	var expliquees := true
	for sct in f["sections"]:
		for l in sct["liste"]:
			expliquees = expliquees and String(l.get("detail", "")) != "" and l.has("couleur")
	ok = f["titre"] == "Contrôle avant le vol" and titres.has("VITESSE DU PC") and titres.has("LUMIÈRE") and titres.has("AU SOL") and titres.has("EN VOL") and expliquees
	_resultat(ok, "Contrôle avant le vol : sa page", "« %s » : %s ; chaque ligne expliquée : %s" % [f["titre"], ", ".join(titres), expliquees])


# =====================================================================
# ÉTAPE 5 — C. DANS L'ÉCRAN : tuile, page, fenêtre de Lancer, Jouer de l'accueil
# =====================================================================
# =====================================================================
# 6. L'ARMATURE (étape 6) : poutres, connecteurs, panneaux
# =====================================================================
static func _ed_vide():
	return Edition.new({"format": "plan-vaisseau", "version": Plan.VERSION, "nom": "essai armature", "commandes": {}, "pieces": []}, "")


func _tests_armature() -> void:
	# 1. masses : tubes (carré, rond) et barre pleine, panneau (plaque mince), connecteur en boule creuse
	var al := float(Catalogue.MATIERES["aluminium_lithium"]["densite"])
	var tc: Dictionary = Catalogue.masse_piece({"type": "poutre", "matiere": "aluminium_lithium", "position": [0, 0, 0],
		"longueur_m": 2.0, "largeur_m": 0.08, "hauteur_m": 0.08, "paroi_m": 0.003})
	var m_tc := al * 2.0 * (0.08 * 0.08 - 0.074 * 0.074)
	var iz_tc := al * 2.0 * (pow(0.08, 4) - pow(0.074, 4)) / 6.0
	var tr: Dictionary = Catalogue.masse_piece({"type": "poutre", "matiere": "aluminium_lithium", "position": [0, 0, 0],
		"longueur_m": 1.0, "largeur_m": 0.06, "hauteur_m": 0.06, "profil": "rond", "paroi_m": 0.002})
	var m_tr := al * PI * (0.03 * 0.03 - 0.028 * 0.028)
	var iz_tr := 0.5 * m_tr * (0.03 * 0.03 + 0.028 * 0.028)
	var pn: Dictionary = Catalogue.masse_panneau(al, [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]], 0.002)
	var m_pn := al * 0.002
	var bo: Dictionary = Catalogue.masse_piece({"type": "bloc", "masse_kg": 3.0, "position": [0, 0, 0], "forme": "boule", "dimensions_m": [0.2, 0.01]})
	var i_bo := 0.4 * 3.0 * (pow(0.1, 5) - pow(0.09, 5)) / (pow(0.1, 3) - pow(0.09, 3))
	var ok := absf(float(tc["masse"]) - m_tc) < 1e-6 and absf(float(tc["inertie"][2]) - iz_tc) < 1e-7 \
		and absf(float(tr["masse"]) - m_tr) < 1e-6 and absf(float(tr["inertie"][2]) - iz_tr) < 1e-8 \
		and absf(float(pn["masse"]) - m_pn) < 1e-6 and (pn["centre"] as Vector3).distance_to(Vector3(0.5, 0, 0.5)) < 1e-6 \
		and absf(float(pn["inertie"][1]) - m_pn / 6.0) < 1e-5 and absf(float(pn["inertie"][0]) - m_pn * (1.0 + 0.002 * 0.002) / 12.0) < 1e-5 \
		and absf(float(pn["inertie"][3])) < 1e-5 and absf(float(pn["inertie"][4])) < 1e-5 and absf(float(bo["inertie"][0]) - i_bo) < 1e-6
	_resultat(ok, "Armature : masses des tubes, panneaux et connecteurs", "tube carré 8 cm × 2 m %.3f kg (%.3f), tube rond %.3f kg (%.3f), panneau 1 m² %.3f kg, I %.4f (%.4f), boule creuse I %.6f (%.6f)" % [
		float(tc["masse"]), m_tc, float(tr["masse"]), m_tr, float(pn["masse"]), float(pn["inertie"][1]), m_pn / 6.0, float(bo["inertie"][0]), i_bo])
	# 2. tracer : un carré de poutres en symétrie (4 connecteurs, 4 poutres de chaque côté), les connecteurs
	#    prennent leur forme, une zone carrée à remplir de chaque côté
	var ed = _ed_vide()
	var a := {"point": Vector3(1.0, 0.0, 0.0)}
	var r1: Dictionary = ed.tracer_poutre(a, {"point": Vector3(1.0, 0.0, -1.0)}, {}, true)
	var r2: Dictionary = ed.tracer_poutre({"noeud": r1["fin"]}, {"point": Vector3(2.0, 0.0, -1.0)}, {}, true)
	var r3: Dictionary = ed.tracer_poutre({"noeud": r2["fin"]}, {"point": Vector3(2.0, 0.0, 0.0)}, {}, true)
	var r4: Dictionary = ed.tracer_poutre({"noeud": r3["fin"]}, {"noeud": r1["debut"]}, {}, true)
	var g := Armature.graphe(ed.donnees)
	var zones: Array = Armature.zones(ed.donnees)
	var genre: String = Armature.genre_connecteur(g, String(r1["debut"]))["nom"]
	var jumeau := String(ed.element(String(r1["debut"])).get("symetrique", ""))
	var pj: Vector3 = Armature.position(ed.element(jumeau)) if jumeau != "" else Vector3.INF
	ok = r1["erreur"] == "" and r4["erreur"] == "" and g["connecteurs"].size() == 8 and g["poutres"].size() == 8 \
		and zones.size() == 2 and genre == "connecteur d'angle (90°)" and pj.distance_to(Vector3(-1, 0, 0)) < 1e-6 \
		and String(ed.element(String(r1["poutres"][0])).get("symetrique", "")) == String(r1["poutres"][1])
	_resultat(ok, "Armature : tracer des poutres en symétrie", "%d connecteurs, %d poutres, %d zones, coin : « %s », jumeau en %s" % [
		g["connecteurs"].size(), g["poutres"].size(), zones.size(), genre, pj])
	# 3. remplir la zone (et sa jumelle) ; physique : masse exacte, centre de gravité sur l'axe
	var p1 = ed.plan()
	var masse_avant := float(p1.proprietes_masse()["masse"])
	var poses: Array = ed.remplir(zones[0]["noeuds"], {"epaisseur_m": 0.003}, true)
	var p2 = ed.plan()
	var mp: Dictionary = p2.proprietes_masse()
	var attendu := 2.0 * al * 1.0 * 0.003
	var v2 = VaisseauPhysique.new(p2)
	ok = poses.size() == 2 and p2.valide() and absf(float(mp["masse"]) - masse_avant - attendu) < 1e-6 \
		and absf((mp["centre"] as Vector3).x) < 1e-9 and absf(v2.masse - float(mp["masse"])) < 1e-6 \
		and Armature.zones(ed.donnees).filter(func(z): return z["rempli"] == "").is_empty()
	_resultat(ok, "Armature : remplir une zone d'un panneau (et sa jumelle)", "%d panneaux, +%.3f kg (attendu %.3f), centre x = %s, plan valide : %s" % [
		poses.size(), float(mp["masse"]) - masse_avant, attendu, (mp["centre"] as Vector3).x, p2.valide()])
	# 4. finir sur une poutre la coupe : connecteur en T, deux poutres ; de l'autre côté pareil ; les
	#    morceaux sont jumeaux deux à deux
	var r5: Dictionary = ed.tracer_poutre({"point": Vector3(1.5, 1.0, -0.5)}, {"point": Vector3(1.5, 0.0, -1.0), "poutre": String(r2["poutres"][0])}, {}, true)
	g = Armature.graphe(ed.donnees)
	var t_nom: String = Armature.genre_connecteur(g, String(r5["fin"]))["nom"]
	var jumelles_ok := true
	for pid in g["poutres"]:
		var j := String(g["poutres"][pid].get("symetrique", ""))
		jumelles_ok = jumelles_ok and j != "" and String(g["poutres"][j].get("symetrique", "")) == pid
	ok = r5["erreur"] == "" and g["poutres"].size() == 12 and g["connecteurs"].size() == 12 and t_nom == "connecteur en T" and jumelles_ok \
		and g["panneaux"].size() == 2
	_resultat(ok, "Armature : finir sur une poutre la coupe (connecteur en T)", "%d poutres, %d connecteurs, « %s », toutes jumelles deux à deux : %s, panneaux gardés : %d" % [
		g["poutres"].size(), g["connecteurs"].size(), t_nom, jumelles_ok, g["panneaux"].size()])
	# 5. erreurs : trop courte, en double, deux bouts au même endroit (rien ne change, pas d'annulation de trop)
	var n_avant: int = (ed.donnees["pieces"] as Array).size()
	var e1: Dictionary = ed.tracer_poutre({"noeud": r1["debut"]}, {"point": Vector3(1.0, 0.0, -0.02)}, {}, true)
	var e2: Dictionary = ed.tracer_poutre({"noeud": r1["debut"]}, {"noeud": r1["fin"]}, {}, true)
	var e3: Dictionary = ed.tracer_poutre({"noeud": r1["debut"]}, {"point": Vector3(30.0, 0.0, 0.0)}, {}, true)
	ok = e1["erreur"] != "" and e2["erreur"] != "" and e3["erreur"] != "" and (ed.donnees["pieces"] as Array).size() == n_avant
	_resultat(ok, "Armature : poutres refusées", "« %s » · « %s » · « %s »" % [e1["erreur"], e2["erreur"], e3["erreur"]])
	# 6. déplacer un connecteur : ses poutres et son panneau suivent, son jumeau aussi (en miroir)
	var coin := String(r3["fin"])
	var err: String = ed.deplacer_noeud(coin, Vector3(2.2, 0.0, 0.2))
	var jc := String(ed.element(coin).get("symetrique", ""))
	var pan: Dictionary = ed.element(String(poses[0]))
	var surf := float(pan.get("surface_m2", 0.0))
	var long_p := float(ed.element(String(r3["poutres"][0])).get("longueur_m", 0.0))
	ok = err == "" and Armature.position(ed.element(jc)).distance_to(Vector3(-2.2, 0.0, 0.2)) < 1e-6 and surf > 1.0 \
		and absf(long_p - Vector3(2.0, 0.0, -1.0).distance_to(Vector3(2.2, 0.0, 0.2))) < 1e-3 and ed.plan().valide()
	_resultat(ok, "Armature : déplacer un connecteur (et son jumeau)", "jumeau en %s, panneau %.3f m², poutre %.3f m" % [
		Armature.position(ed.element(jc)), surf, long_p])
	# 7. régler une poutre : sa jumelle aussi ; un réglage pour toute l'armature
	var pid0 := String(r1["poutres"][0])
	ed.regler(pid0, "section_m", 0.12)
	var s_j := float(ed.element(String(ed.element(pid0)["symetrique"]))["reglages"]["section_m"])
	var d_conn := float(ed.element(String(r1["debut"]))["pieces"][0]["dimensions_m"][0])
	var n_mat: int = ed.regler_armature(ed.armature(Armature.POUTRE).map(func(e): return String(e["id"])), {"matiere": "titane"})
	ok = absf(s_j - 0.12) < 1e-9 and absf(d_conn - 0.17) < 1e-9 and n_mat == 12 \
		and ed.armature(Armature.POUTRE).all(func(e): return e["reglages"]["matiere"] == "titane")
	_resultat(ok, "Armature : régler une poutre, puis toute l'armature", "jumelle %.2f m, connecteur %.3f m (1,4 × 12 cm), %d poutres en titane" % [s_j, d_conn, n_mat])
	# 8. enlever un connecteur emmène ses poutres et ses panneaux (et ceux du jumeau) ; Ctrl + Z remet tout
	var avant_suppr: Dictionary = ed.donnees.duplicate(true)
	ed.supprimer([String(r1["debut"])])
	g = Armature.graphe(ed.donnees)
	var reste_ok: bool = (g["panneaux"] as Dictionary).is_empty() and not (g["connecteurs"] as Dictionary).has(String(r1["debut"]))
	for id in g["connecteurs"]:
		reste_ok = reste_ok and not Armature.poutres_de(g, id).is_empty()
	var poutres_apres: int = g["poutres"].size()
	ed.annuler()
	ok = reste_ok and poutres_apres == 8 and ed.donnees == avant_suppr
	_resultat(ok, "Armature : enlever un connecteur (en cascade), puis annuler", "%d poutres restent, sans connecteur seul ni panneau : %s ; annulé à l'identique : %s" % [
		poutres_apres, reste_ok, ed.donnees == avant_suppr])
	# 9. sur l'axe : un connecteur au milieu est son propre jumeau, une poutre le long de l'axe n'a pas de jumelle
	var ra: Dictionary = ed.tracer_poutre({"point": Vector3(0.03, 2.0, 0.0)}, {"point": Vector3(0.0, 2.0, -1.5)}, {}, true)
	var ra2: Dictionary = ed.tracer_poutre({"noeud": ra["debut"]}, {"noeud": r1["debut"]}, {}, true)
	var milieu: Vector3 = Armature.position(ed.element(String(ra["debut"])))
	ok = ra["poutres"].size() == 1 and absf(milieu.x) == 0.0 and ra2["poutres"].size() == 2
	_resultat(ok, "Armature : connecteurs sur l'axe du vaisseau", "poutre sur l'axe : %d (sans jumelle), connecteur ramené en x = %s, poutre vers un côté : %d (avec jumelle)" % [
		ra["poutres"].size(), milieu.x, ra2["poutres"].size()])
	# 10. remplir tout ; enregistrer puis relire : même armature, même masse
	var ed2 = _ed_vide()
	var q1: Dictionary = ed2.tracer_poutre({"point": Vector3(0.5, 0.0, 0.0)}, {"point": Vector3(0.5, 0.0, -1.0)}, {}, false)
	var q2: Dictionary = ed2.tracer_poutre({"noeud": q1["fin"]}, {"point": Vector3(0.5, 1.0, -0.5)}, {}, false)
	ed2.tracer_poutre({"noeud": q2["fin"]}, {"noeud": q1["debut"]}, {}, false)
	ed2.tracer_poutre({"noeud": q2["fin"]}, {"point": Vector3(1.5, 0.5, -0.5)}, {}, false)
	ed2.tracer_poutre({"point": Vector3(1.5, 0.5, -0.5)}, {"noeud": q1["debut"]}, {}, false)
	var n_remplis: int = ed2.remplir_tout({"matiere": "verre_aluminosilicate"}, false)
	_vider_dossier(DOSSIER_ESSAI)
	var err2: Error = ed2.enregistrer(DOSSIER_ESSAI)
	var relu = Plan.new()
	var lu: bool = relu.charger(ed2.chemin)
	var ed3 = Edition.new(relu.donnees, ed2.chemin)
	var m2 := float(ed2.plan().proprietes_masse()["masse"])
	var m3 := float(ed3.plan().proprietes_masse()["masse"])
	ok = n_remplis == 2 and err2 == OK and lu and absf(m2 - m3) < 1e-9 and ed3.armature().size() == ed2.armature().size() \
		and ed3.armature().all(func(e): return JSON.stringify(e.get("noeuds", [])) == JSON.stringify(ed2.element(String(e["id"])).get("noeuds", [])))
	_resultat(ok, "Armature : remplir toutes les zones, enregistrer, relire", "%d zones remplies (vitres), %.3f kg relus (%.3f), %d éléments" % [n_remplis, m3, m2, ed3.armature().size()])
	# 11. dessin : chaque élément de l'armature a sa forme ; un panneau est fermé, ses faces vers l'extérieur
	var els: Array = DessinVaisseau.elements(ed2.plan()).filter(func(el): return el.get("armature", false))
	var f_pan: Dictionary = {}
	for el in els:
		for f in el["formes"]:
			if String(f["forme"]) == "panneau":
				f_pan = f
	var m_pan: Mesh = DessinVaisseau.maillage_forme(f_pan) if not f_pan.is_empty() else null
	var compte: Dictionary = DessinVaisseau.compter(ed2.plan())
	ok = els.size() == ed2.armature().size() and m_pan != null and _faces_dehors(m_pan, _signe_boite()) == 1.0 \
		and bool(f_pan["vitre"]) and int(compte["vitres"]) == 2 and DessinVaisseau.triangles_de(f_pan) == 8
	_resultat(ok, "Armature : dessin des poutres, connecteurs et panneaux", "%d éléments dessinés, vitre : %s, faces dehors : %.2f, %d triangles par panneau, %d vitres comptées" % [
		els.size(), f_pan.get("vitre", false), _faces_dehors(m_pan, _signe_boite()) if m_pan != null else 0.0,
		DessinVaisseau.triangles_de(f_pan) if not f_pan.is_empty() else 0, int(compte["vitres"])])



## Les images d'armature du catalogue (09/12 : des boutons-images ; la grille est refaite à chaque changement).
static func _propositions_armature(at) -> Array:
	var props := []
	for cle in at._boutons_pieces:
		var e: Array = at._boutons_pieces[cle]
		if String(e[1]) == "modele_armature" and is_instance_valid(e[0]):
			props.append(e)
	return props


static func _proposition_armature(at, modele: String) -> Button:
	for e in _propositions_armature(at):
		if Armature.PROPOSITIONS[int(e[2])][2] == modele:
			return e[0]
	return null


## Un clic sur une image du catalogue (sa carte s'ouvre), puis sur le bouton vert de la carte.
static func _cliquer_image_et_poser(at, b: Button) -> void:
	b.button_pressed = true
	b.pressed.emit()
	at.carte_poser.pressed.emit()


## Un rayon (repère du monde) qui tombe d'en haut sur un point du vaisseau (repère du vaisseau).
static func _rayon_dessus(at, p: Vector3) -> Array:
	var xf: Transform3D = at.corps.global_transform
	var bas: Vector3 = -(xf.basis * Vector3.UP).normalized()
	return [xf * p - bas * 20.0, bas]


func _viser(at, p: Vector3) -> void:
	var r: Array = _rayon_dessus(at, p)
	at.calculer_trace_rayon(r[0], r[1])


func _tests_ecran_etape6() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	Engine.set_meta("partie", {"plan": Plan.PLAN_PAR_DEFAUT, "depart": "", "plan_lu": true})
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	at.dossier_vaisseaux = DOSSIER_ESSAI
	add_child(at)
	await _attendre_atelier()
	at.case_symetrie.button_pressed = true
	# 1. le catalogue propose l'armature ; un clic sur « tube carré » lance l'outil de traçage
	var props: Array = _propositions_armature(at)
	_cliquer_image_et_poser(at, _proposition_armature(at, Armature.POUTRE))
	await get_tree().process_frame
	var ok: bool = props.size() == Armature.PROPOSITIONS.size() and not at.trace.is_empty() and at.trace["outil"] == "poutre" \
		and at.fiche_titre.text == "Tracer des poutres"
	_resultat(ok, "Écran (étape 6) : le catalogue lance le traçage", "%d propositions d'armature ; outil « %s », fiche « %s »" % [
		props.size(), at.trace.get("outil", ""), at.fiche_titre.text])
	# 2. un carré tracé à la souris dans le vide, à droite du vaisseau (le dernier clic revient sur le premier
	#    connecteur) : 4 poutres + leurs jumelles, 4 connecteurs d'angle de chaque côté
	var coins := [Vector3(9.0, 0.0, -0.5), Vector3(10.0, 0.0, -0.5), Vector3(10.0, 0.0, 0.5), Vector3(9.0, 0.0, 0.5), Vector3(9.0, 0.0, -0.5)]
	var textes: Array = []
	for c in coins:
		_viser(at, c)
		textes.append(String(at.trace["texte"]))
		at.valider_trace()
		await get_tree().process_frame
	var poutres: Array = at.edition.armature(Armature.POUTRE)
	var connecteurs: Array = at.edition.armature(Armature.CONNECTEUR)
	var g := Armature.graphe(at.edition.donnees)
	var angles := connecteurs.filter(func(e): return String(Armature.genre_connecteur(g, String(e["id"]))["nom"]).begins_with("connecteur d'angle"))
	ok = textes[0] == "départ : dans le vide" and textes[1].begins_with("1,00 m") and textes[4].begins_with("1,00 m · sur ") \
		and poutres.size() == 8 and connecteurs.size() == 8 and angles.size() == 8
	_resultat(ok, "Écran (étape 6) : tracer un carré à la souris (symétrie)", "bulles « %s » … « %s » ; %d poutres, %d connecteurs (%d d'angle)" % [
		textes[0], textes[4], poutres.size(), connecteurs.size(), angles.size()])
	# Échap lâche le départ, puis arrête l'outil
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	at._unhandled_input(ev)
	var lache: bool = not at.trace.is_empty() and (at.trace["depart"] as Dictionary).is_empty()
	at._unhandled_input(ev)
	ok = lache and at.trace.is_empty()
	_resultat(ok, "Écran (étape 6) : Échap lâche le départ, puis arrête", "départ lâché : %s ; outil arrêté : %s" % [lache, at.trace.is_empty()])
	# 3. remplir : la zone sous la souris s'allume, un clic y met un panneau (et sa jumelle)
	_cliquer_image_et_poser(at, _proposition_armature(at, Armature.PANNEAU))
	await get_tree().process_frame
	_viser(at, Vector3(9.5, 0.0, 0.0))
	var libre := String(at.trace["texte"])
	var zones: int = (at.trace["zones"] as Array).size()
	at.valider_trace()
	await get_tree().process_frame
	_viser(at, Vector3(9.5, 0.0, 0.0))
	var deja := String(at.trace["texte"])
	var panneaux: Array = at.edition.armature(Armature.PANNEAU)
	ok = zones == 2 and libre.begins_with("Zone libre · 4 coins · 1,00 m²") and panneaux.size() == 2 and deja.contains("déjà remplie")
	_resultat(ok, "Écran (étape 6) : remplir une zone à la souris", "%d zones ; « %s » ; %d panneaux ; puis « %s »" % [zones, libre, panneaux.size(), deja])
	at.finir_trace()
	await _attendre_atelier()
	await _attendre_atelier()
	# 4. ce carré ne touche pas le vaisseau : ses pièces flottent toutes ensemble (liées par leurs connecteurs)
	var ids: Array = at.analyse.armature.keys()
	ok = ids.size() == 18 and ids.all(func(i): return at.flottantes.has(i)) and at.maillages.has(String(poutres[0]["id"]))
	_resultat(ok, "Écran (étape 6) : l'armature dessinée, et vue flotter", "%d éléments, %d qui flottent ; poutre dessinée : %s" % [
		ids.size(), at.flottantes.size(), at.maillages.has(String(poutres[0]["id"]))])
	# 5. la fiche d'une poutre : ses réglages, « Appliquer ces réglages à toutes les poutres (8) »
	var pid := String(poutres[0]["id"])
	at.choisir("ajout", pid)
	await get_tree().process_frame
	var boutons: Array = _boutons(at.fiche_outils)
	ok = boutons.has("Appliquer ces réglages à toutes les poutres (8)") and boutons.has("Choisir toute l'armature")
	_resultat(ok, "Écran (étape 6) : la fiche d'une poutre", "« %s » : %s" % [at.fiche_titre.text, boutons])
	# 6. G sur un connecteur : il suit la souris, ses poutres et son panneau suivent, son jumeau aussi
	var coin := ""
	for e in connecteurs:
		if (Armature.position(e) - Vector3(10.0, 0.0, -0.5)).length() < 0.2 and Armature.position(e).x > 0.0:
			coin = String(e["id"])
	var avant: Vector3 = Armature.position(at.analyse.armature[coin])
	at.choisir("ajout", coin)
	at.deplacer_selection()
	var outil := String(at.trace.get("outil", ""))
	_viser(at, avant + Vector3(0.5, 0.0, -0.5))
	at.valider_trace()
	await get_tree().process_frame
	var apres: Vector3 = Armature.position(Armature.graphe(at.edition.donnees)["connecteurs"][coin])
	var jum := String(Armature.graphe(at.edition.donnees)["connecteurs"][coin].get("symetrique", ""))
	var p_jum: Vector3 = Armature.position(Armature.graphe(at.edition.donnees)["connecteurs"][jum]) if jum != "" else Vector3.ZERO
	ok = outil == "deplacer" and apres.is_equal_approx(avant + Vector3(0.5, 0.0, -0.5)) and p_jum.is_equal_approx(Vector3(-apres.x, apres.y, apres.z)) \
		and at.trace.is_empty() and at.edition.armature(Armature.PANNEAU).size() == 2
	_resultat(ok, "Écran (étape 6) : déplacer un connecteur (G)", "outil « %s » ; %s → %s, jumeau en %s" % [outil, Analyse.vecteur_txt(avant), Analyse.vecteur_txt(apres), Analyse.vecteur_txt(p_jum)])
	at.queue_free()
	await get_tree().process_frame

static func _boutons(n: Node) -> Array:
	return n.find_children("*", "Button", true, false).map(func(b): return (b as Button).text)


func _tests_ecran_etape5() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	Engine.set_meta("partie", {"plan": Plan.PLAN_PAR_DEFAUT, "depart": "", "plan_lu": true})
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	at.dossier_vaisseaux = DOSSIER_ESSAI
	add_child(at)
	await _attendre_atelier()
	at.case_symetrie.button_pressed = false
	# 1. la dernière tuile (10e depuis l'étape 8) : AVANT LE VOL, « prêt » pour le chasseur de départ ; un clic ouvre la page du contrôle
	var tuile: Control = at.tableau.get_child(9)
	var textes: Array = tuile.find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	tuile.gui_input.emit(_clic_gauche())
	var ok: bool = at.tableau.get_child_count() == 10 and textes[0] == "AVANT LE VOL" and textes[1] == "prêt" and at.fiche_titre.text == "Contrôle avant le vol" \
		and at.fiche_sections.get_child_count() > 8
	_resultat(ok, "Écran (étape 5) : la tuile AVANT LE VOL", "« %s » ; un clic ouvre « %s » (%d lignes)" % [" / ".join(textes), at.fiche_titre.text, at.fiche_sections.get_child_count()])
	# 2. une boîte posée (à la souris) sur le nez, devant la verrière : la tuile avertit, « Lancer » ouvre la
	#    fenêtre du contrôle (avec « Lancer quand même »), sans partir
	at.commencer_pose("boite", {"hauteur_m": 0.6})
	var haut: Vector3 = at.corps.global_transform * Vector3(0.0, 6.0, -2.4)
	at.calculer_pose_rayon(haut, -(at.corps.global_transform.basis.y.normalized()))
	var touche: bool = bool(at.pose.get("touche", false))
	at.valider_pose()
	await _attendre_atelier()
	await _attendre_atelier()
	textes = (at.tableau.get_child(9) as Control).find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	at.deselectionner()
	var lance: bool = await at.lancer_jeu()
	var fenetre: Control = at.fenetre_controle
	var boutons: Array = _boutons(fenetre) if fenetre != null else []
	ok = touche and at.nb_flottantes == 0 and textes[1] == "1 avertissement" and not lance and fenetre != null and fenetre.is_inside_tree() \
		and boutons.has("▶  Lancer quand même") and not at.chargement.visible
	_resultat(ok, "Écran (étape 5) : Lancer avec un avertissement", "boîte posée sur le nez (touche : %s, flotte : %d) ; tuile « %s » ; Lancer : %s ; fenêtre : %s" % [
		touche, at.nb_flottantes, textes[1], "PARTI" if lance else "pas parti", boutons])
	# « Voir le détail » ferme la fenêtre et ouvre la page ; la boîte est en orange
	var voir: Button = null
	for b in fenetre.find_children("*", "Button", true, false):
		if (b as Button).text == "Voir le détail":
			voir = b
	var a_voir := voir != null
	if a_voir:
		voir.pressed.emit()   # (le bouton part avec la fenêtre)
	await get_tree().process_frame
	var boite_id := ""
	for e in _poses(at.edition):
		boite_id = String(e["id"])
	var orange: bool = at.maillages.has(boite_id) and (at.maillages[boite_id][0] as MeshInstance3D).material_overlay == at._materiau_surligne
	ok = a_voir and at.fenetre_controle == null and at.fiche_titre.text == "Contrôle avant le vol" and orange
	_resultat(ok, "Écran (étape 5) : la fenêtre mène au détail", "fiche « %s » ; boîte en orange : %s" % [at.fiche_titre.text, orange])
	# 3. une boîte dans le vide : « Lancer » refusé, la fenêtre n'a pas de « Lancer quand même »
	at.commencer_pose("boite", {})
	at.calculer_pose_rayon(at.corps.global_transform * Vector3(9.0, 6.0, 0.0) - Vector3(0, 0, 40.0), Vector3(0, 0, 1))
	at.valider_pose()
	await _attendre_atelier()
	await _attendre_atelier()
	lance = await at.lancer_jeu()
	boutons = _boutons(at.fenetre_controle) if at.fenetre_controle != null else []
	textes = (at.tableau.get_child(9) as Control).find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	ok = not lance and at.nb_flottantes == 1 and at.fenetre_controle != null and not boutons.has("▶  Lancer quand même") and textes[1] == "BLOQUÉ" and at.avis.visible
	_resultat(ok, "Écran (étape 5) : Lancer refusé (pièce qui flotte)", "tuile « %s » ; fenêtre : %s" % [textes[1], boutons])
	# Échap ferme la fenêtre
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	at._unhandled_input(ev)
	var fermee: bool = at.fenetre_controle == null
	# 4. enregistrer : le fichier garde ce que l'atelier voit flotter (pour « Jouer » de l'accueil)
	at.enregistrer()
	var j = JSON.parse_string(FileAccess.get_file_as_string(at.edition.chemin))
	var gardees: Array = (j.get("atelier", {}) as Dictionary).get("flottantes", []) if j is Dictionary else []
	var chemin: String = at.edition.chemin
	ok = fermee and gardees.size() == 1 and String(gardees[0]).begins_with("boite_")
	_resultat(ok, "Écran (étape 5) : le vaisseau enregistré garde ses pièces qui flottent", "Échap ferme la fenêtre : %s ; dans le fichier : %s" % [fermee, gardees])
	at.queue_free()
	await get_tree().process_frame
	# 5. l'accueil : « Jouer » avec ce vaisseau est refusé (fenêtre avec « Ouvrir l'atelier ») ; avec seulement
	#    un avertissement, « Jouer quand même » est proposé
	Partie.choisir_plan(chemin)
	var ac = (load(SCENE_ACCUEIL) as PackedScene).instantiate()
	add_child(ac)
	await get_tree().process_frame
	var joue: bool = ac.jouer_maintenant()
	var b1: Array = _boutons(ac.fenetre_controle) if ac.fenetre_controle != null else []
	# même vaisseau, la boîte qui flotte enlevée : il reste l'avertissement de la verrière
	var ed = Edition.new(j, chemin)
	var flotte_id := String(gardees[0]) if not gardees.is_empty() else ""
	ed.supprimer([flotte_id])
	ed.donnees["atelier"] = {"flottantes": []}
	ed.enregistrer(DOSSIER_ESSAI)
	Partie.choisir_plan(ed.chemin)
	var joue2: bool = ac.jouer_maintenant()
	var b2: Array = _boutons(ac.fenetre_controle) if ac.fenetre_controle != null else []
	ok = not joue and b1.has("Ouvrir l'atelier") and not b1.has("▶  Jouer quand même") and not joue2 and b2.has("▶  Jouer quand même") and not ac.chargement.visible
	_resultat(ok, "Écran (étape 5) : Jouer (accueil) passe par le contrôle", "boîte qui flotte : %s, fenêtre %s ; avertissement seul : %s, fenêtre %s" % [
		"PARTI" if joue else "refusé", b1, "PARTI" if joue2 else "pas parti", b2])
	ac.queue_free()
	await get_tree().process_frame


# =====================================================================
# 7. LES PIÈCES MOBILES (étape 7)
# =====================================================================
const PLAN_CHAINE := {"format": "plan-vaisseau", "version": 3, "nom": "chaîne", "commandes": {},
	"articulations": [
		{"id": "bras", "type": "charniere", "commande": "ailes", "point": [0.0, 0.0, 0.0], "axe": [0.0, 0.0, 1.0],
			"angle_0_deg": 0.0, "angle_1_deg": 90.0},
		{"id": "tige", "type": "verin", "commande": "vertical", "course": [1.0, 0.0, 0.0], "porte_par": "bras"}],
	"pieces": [
		{"id": "socle", "type": "bloc", "forme": "boite", "dimensions_m": [1.0, 1.0, 1.0], "position": [0.0, 0.0, 0.0], "masse_kg": 1000.0},
		{"id": "bloc", "type": "bloc", "forme": "boite", "dimensions_m": [0.2, 0.2, 0.2], "position": [2.0, 0.0, 0.0], "masse_kg": 100.0,
			"articulation": "tige"}]}


func _tests_pieces_mobiles() -> void:
	# 1. une chaîne : la tige (vérin) est portée par le bras (charnière). Le bloc au bout de la tige sort de
	#    1 m, puis le bras tourne de 90° : (2, 0, 0) → (3, 0, 0) → (0, 3, 0)
	var p = _plan_de(PLAN_CHAINE)
	var bout: Vector3 = Plan.transformation(p.articulations, "tige", {"ailes": 1.0, "vertical": 1.0}) * Vector3(2.0, 0.0, 0.0)
	var seul: Vector3 = Plan.transformation(p.articulations, "tige", {"ailes": 0.0, "vertical": 1.0}) * Vector3(2.0, 0.0, 0.0)
	var boucle: Dictionary = PLAN_CHAINE.duplicate(true)
	boucle["articulations"][0]["porte_par"] = "tige"
	var pb = _plan_de(boucle)
	var erreur_boucle: bool = " ".join(pb.erreurs).contains("rond")
	var ok: bool = p.valide() and bout.is_equal_approx(Vector3(0.0, 3.0, 0.0)) and seul.is_equal_approx(Vector3(3.0, 0.0, 0.0)) \
		and p.articulations["tige"]["porte_par"] == "bras" and not pb.valide() and erreur_boucle and Plan.chaine(p.articulations, "tige") == ["tige", "bras"]
	_resultat(ok, "Pièces mobiles : une articulation portée par une autre", "bout de la tige %s (attendu (0 ; 3 ; 0)), sans le bras %s ; boucle refusée : %s" % [
		Analyse.vecteur_txt(bout), Analyse.vecteur_txt(seul), erreur_boucle])
	# 2. la physique suit : centre de gravité (1000 kg au centre, 100 kg au bout) et rotation gardée dans le vide
	var v = VaisseauPhysique.new(p)
	var cg0: Vector3 = v.centre_gravite
	v.regler_commande("ailes", 1.0)
	v.regler_commande("vertical", 1.0)
	v.placer_pieces_mobiles()
	var cg1: Vector3 = v.centre_gravite
	var attendu: Vector3 = Vector3(0.0, 300.0 / 1100.0, 0.0)
	ok = cg0.is_equal_approx(Vector3(200.0 / 1100.0, 0.0, 0.0)) and (cg1 - attendu).length() < 1e-5
	_resultat(ok, "Pièces mobiles : le centre de gravité suit", "replié %s, ouvert et sorti %s (attendu (0 ; 0,273 ; 0))" % [
		Analyse.vecteur_txt(cg0), Analyse.vecteur_txt(cg1)])
	v = VaisseauPhysique.new(p)
	v.omega = Vector3.ZERO
	v.ouvrir_ailes(true)
	var l_ecart: float = 0.0
	var l_int: float = 0.0
	for i in int(v.duree_ailes * 120.0) + 20:
		v.pas(1.0 / 120.0)
		l_ecart = maxf(l_ecart, (Basis(v.orientation) * (v.tenseur_inertie * v.omega + v._l_interne)).length())
		l_int = maxf(l_int, v._l_interne.length())
	var angle: float = Basis(v.orientation).get_euler().z
	ok = v.ailes == 1.0 and l_int > 10.0 and l_ecart < 1e-4 * l_int and v.omega.length() < 1e-6 and angle < -0.01
	_resultat(ok, "Pièces mobiles : moment cinétique gardé", "le bras (100 kg à 2 m) tourne de 90° en %s s : jusqu'à %s N·m·s, total gardé à %s près ; le vaisseau a tourné de %s° dans l'autre sens, puis s'est arrêté (%s rad/s)" % [
		Analyse.nombre(v.duree_ailes, 1), Analyse.nombre(l_int, 1), String.num_scientific(l_ecart), Analyse.nombre(rad_to_deg(angle), 2), String.num_scientific(v.omega.length())])
	# 3. les pièces toutes faites mobiles : articulations écrites dans l'ensemble, battant / tige / pli / jambe
	var lignes: Array = []
	ok = true
	for m in ["charniere", "verin", "aile_repliable", "jambe_train"]:
		var arts: Array = Pieces.articulations(m, {})
		var morceaux: Array = Pieces.pieces(m, {}, m + "_1")
		var bougent: Array = morceaux.filter(func(q): return String(q.get("articulation", "")) == String(arts[0]["id"]))
		var formes: Array = Pieces.dessin(m, {}).filter(func(f): return String(f.get("articulation", "")) == String(arts[0]["id"]))
		ok = ok and arts.size() == 1 and Pieces.porte(m) == String(arts[0]["id"]) and not bougent.is_empty() and not formes.is_empty() and Pieces.masse(m, {}) > 0.0
		lignes.append("%s : « %s » (%s), %d morceaux qui bougent, %s" % [Pieces.nom(m), arts[0]["id"], arts[0]["commande"], bougent.size(), Pieces.resume(m, {})])
	var cats: Array = Pieces.PROPOSITIONS.filter(func(pr): return pr[0] == "Pièces mobiles")
	ok = ok and cats.size() == 5
	_resultat(ok, "Pièces mobiles : les pièces toutes faites", " ; ".join(lignes) + " ; %d propositions" % cats.size())
	# 4. poser sur une pièce mobile : une charnière sur un socle (avec sa jumelle), une aile sur son battant,
	#    un propulseur sur le battant ; la jumelle de l'aile va sur le battant de la charnière jumelle
	var ed = _ed_vide()
	var socle: Array = ed.ajouter("boite", {"masse_kg": 2000.0, "largeur_m": 3.0, "hauteur_m": 1.0, "longueur_m": 6.0}, Transform3D.IDENTITY)
	var ch: Array = ed.ajouter("charniere", {}, Transform3D(Basis.IDENTITY, Vector3(1.0, 0.5, 0.0)), socle[0], "", true)
	var art_g: String = String(ch[0]) + "/mouvement"
	var dc: Vector3 = Pieces.dimensions_charniere(0.5)
	var sur_battant: Vector3 = Vector3(1.0, 0.5 + dc.z + dc.y * 0.5, -dc.x * 0.5)
	var aile: Array = ed.ajouter("aile", {}, Transform3D(Basis.IDENTITY, sur_battant + Vector3(0.2, 0.05, 0.0)), ch[0], art_g, true)
	var prop: Array = ed.ajouter("propulseur", {}, Transform3D(Basis.IDENTITY, sur_battant), ch[0], art_g, false)
	var pl = ed.plan()
	var art_d: String = String(ch[1]) + "/mouvement"
	var jumelle_ok: bool = ch.size() == 2 and aile.size() == 2 and String(ed.element(aile[1]).get("articulation", "")) == art_d \
		and ed.nom_miroir(art_g) == art_d
	var sur_art: Array = pl.pieces.filter(func(q): return String(q.get("articulation", "")) == art_g)
	var a_g: Dictionary = pl.articulations.get(art_g, {})
	ok = pl.valide() and jumelle_ok and not a_g.is_empty() and not a_g.has("porte_par") and float(a_g["angle_ref"]) == 0.0 \
		and sur_art.size() >= 4 and (pl.articulations[art_d]["axe"] as Vector3).is_equal_approx(Vector3.RIGHT)
	_resultat(ok, "Pièces mobiles : poser sur un battant (et sa jumelle)", "%d pièces sur « %s » (battant, aile, propulseur) ; jumelle sur « %s » : %s ; axe de la jumelle %s" % [
		sur_art.size(), art_g, art_d, jumelle_ok, Analyse.vecteur_txt(pl.articulations.get(art_d, {}).get("axe", Vector3.ZERO))])
	# 5. ce qui est posé suit : le propulseur tourne, la plaque de l'aile aussi (elle se met face au vent)
	v = VaisseauPhysique.new(pl)
	var t0: Dictionary = {}
	for t in v.rcs:
		if String(t["id"]).begins_with(String(prop[0]) + "/"):
			t0 = t
	var pos0: Vector3 = t0.get("position", Vector3.ZERO)
	var dir0: Vector3 = t0.get("direction", Vector3.ZERO)
	var vent: Vector3 = Vector3(0.0, 0.0, 80.0)
	var f0: Vector3 = v.aero.forces(vent, Vector3.ZERO, 1.2, 340.0, 0.0, 0.0)[0]
	v.regler_commande("ailes", 1.0)
	v.placer_pieces_mobiles()
	var xf_b: Transform3D = v.transformation_articulation(art_g)
	var pos1: Vector3 = t0.get("position", Vector3.ZERO)
	var f1: Vector3 = v.aero.forces(vent, Vector3.ZERO, 1.2, 340.0, 1.0, 0.0)[0]
	ok = not t0.is_empty() and pos1.is_equal_approx(xf_b * pos0) and (t0["direction"] as Vector3).is_equal_approx(xf_b.basis * dir0) \
		and (pos1 - pos0).length() > 0.05 and absf(f1.z) > 5.0 * absf(f0.z)
	_resultat(ok, "Pièces mobiles : moteurs et ailes posés suivent", "propulseur %s → %s ; traînée de l'aile %s N (à plat) → %s N (battant levé, face au vent)" % [
		Analyse.vecteur_txt(pos0), Analyse.vecteur_txt(pos1), Analyse.nombre(f0.z), Analyse.nombre(f1.z)])
	# 6. le dessin suit : un pivot par articulation, le battant et l'aile rangés dessous, placés comme la physique
	var ext: Node3D = Node3D.new()
	var d = DessinVaisseau.new(ext, null)
	v = VaisseauPhysique.new(pl)
	d.construire(pl, v)
	var pv: Node3D = d.pivots.get(art_g)
	var racines: Array = d.racines_ajouts.get(ch[0], [])
	var aile_sous: bool = pv != null and d.ajouts.has(aile[0]) and (d.ajouts[aile[0]] as Node).get_parent() == pv
	v.regler_commande("ailes", 1.0)
	d.poser(v)
	var place: bool = pv != null and pv.transform.is_equal_approx(v.transformation_articulation(art_g))
	d.montrer_ajout(ch[0], false)
	var caches: bool = racines.all(func(n): return not (n as Node3D).visible)
	ok = pv != null and racines.size() == 2 and (racines[1] as Node).get_parent() == pv and aile_sous and place and caches \
		and (d.maillages_ajouts[ch[0]] as Array).size() == Pieces.dessin("charniere", {}).size()   # (12/12 : chaque forme du dessin)
	_resultat(ok, "Pièces mobiles : le dessin suit", "%d pivots ; charnière en %d morceaux (le battant sous son pivot) ; aile sous le pivot : %s ; pivot placé comme la physique : %s ; cachée en entier : %s" % [
		d.pivots.size(), racines.size(), aile_sous, place, caches])
	ext.free()
	# 7. jambes de train : leurs roues suivent, l'amortisseur est réglé pour le poids ; posé, il tient dessus
	var ed2 = _ed_vide()
	var s2: Array = ed2.ajouter("boite", {"masse_kg": 2000.0, "largeur_m": 3.0, "hauteur_m": 1.0, "longueur_m": 6.0}, Transform3D.IDENTITY)
	ed2.ajouter("jambe_train", {}, Transform3D(Basis.IDENTITY, Vector3(1.0, -0.5, 1.5)), s2[0], "", true)
	ed2.ajouter("jambe_train", {"orientable": "oui", "charge_t": 1.5}, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.5, -2.5)), s2[0], "", true)
	var p2 = ed2.plan()
	var v2 = VaisseauPhysique.new(p2)
	var rentree: Vector3 = v2.roues[0]
	var h_train: float = v2.hauteur_train
	v2.regler_commande("train", 1.0)
	v2.placer_pieces_mobiles()
	var sortie: Vector3 = v2.roues[0]
	var ecrite: Vector3 = p2.pieces_de_type("roue")[0]["point"]
	v2.gm = GRAVITE_SURFACE * RAYON_PLANETE * RAYON_PLANETE
	v2.rayon_planete = RAYON_PLANETE
	v2.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	var penche: float = rad_to_deg(Basis(v2.orientation).y.angle_to(Vector3(v2.px, v2.py, v2.pz).normalized()))
	var c2 = ControleVol.new(p2)
	var sol_ok: bool = c2.elements.any(func(e): return e["titre"] == "Au sol : il tient sur ses roues")
	ok = p2.valide() and p2.pieces_de_type("roue").size() == 3 and v2.roue_orientable == 2 and rentree.is_equal_approx(ecrite + Vector3(0.0, 1.25, -1.25)) \
		and sortie.is_equal_approx(ecrite) and is_equal_approx(h_train, 1.75) and v2.au_sol and not v2.ecrase and penche < 1.0 and sol_ok
	_resultat(ok, "Pièces mobiles : jambes de train", "roue rentrée %s, sortie %s ; hauteur du train %s m ; posé : %s, penché %s° ; contrôle : %s" % [
		Analyse.vecteur_txt(rentree), Analyse.vecteur_txt(sortie), Analyse.nombre(h_train, 2), v2.au_sol, Analyse.nombre(penche, 2), sol_ok])
	# 8. analyse et contrôle : une lourde boîte sur un battant fait bouger le centre de gravité (avertit) ;
	#    une charnière qui ne porte rien (pour information) ; la tuile du centre de gravité ouvre leur page
	var ed3 = _ed_vide()
	var s3: Array = ed3.ajouter("boite", {"masse_kg": 50.0}, Transform3D.IDENTITY)
	var c3: Array = ed3.ajouter("charniere", {"longueur_m": 3.0}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.225, 0.0)), s3[0], "", false)
	var dc3: Vector3 = Pieces.dimensions_charniere(3.0)   # (largeur du battant, épaisseur, hauteur de l'axe)
	ed3.ajouter("boite", {"masse_kg": 2000.0}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.225 + dc3.z + dc3.y + 0.225, -1.0)), c3[0], String(c3[0]) + "/mouvement", false)
	ed3.ajouter("charniere", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.225, 0.8)), s3[0], "", false)
	var p3 = ed3.plan()
	var a3 = Analyse.new(p3)
	var m3: Dictionary = a3.mobiles()
	var dep: float = float(m3["commandes"][0]["deplacement"])
	var ctl = ControleVol.new(p3, a3)
	var avert: bool = ctl.elements.any(func(e): return e["niveau"] == ControleVol.AVERTIT and String(e["titre"]).begins_with("Le centre de gravité bouge beaucoup"))
	var vide: bool = ctl.elements.any(func(e): return e["niveau"] == ControleVol.INFO and String(e["titre"]).ends_with("ne porte rien"))
	var fiche: Dictionary = a3.fiche_mobiles()
	ok = dep > ControleVol.CG_MOBILE_AVERTIT and avert and vide and a3.details_tuiles()[6] == "mobiles" and fiche["titre"] == "Pièces mobiles" \
		and (fiche["sections"] as Array).size() == 1 and String(a3.tuiles()[6][2]).contains("pièces mobiles") \
		and Analyse.new(Plan.par_defaut()).details_tuiles()[6] == "mobiles"
	_resultat(ok, "Pièces mobiles : analyse et contrôle avant le vol", "centre de gravité déplacé de %s (avertit : %s) ; charnière à vide (info : %s) ; tuile « %s »" % [
		Analyse.longueur_txt(dep), avert, vide, a3.tuiles()[6][2]])
	# 9. le chasseur de départ : rien ne bloque ni n'avertit, ses pièces mobiles bougent à peine le centre de gravité
	var cd = ControleVol.new(Plan.par_defaut())
	var mob: Array = cd.elements.filter(func(e): return e["categorie"] == "Pièces mobiles")
	ok = not cd.bloque() and not cd.avertit() and mob.size() == 2 and mob.all(func(e): return e["niveau"] in [ControleVol.OK, ControleVol.INFO])
	_resultat(ok, "Pièces mobiles : le chasseur de départ", " ; ".join(mob.map(func(e): return "%s (%s)" % [e["titre"], e["niveau"]])))
	# 10. enlever une charnière : ce qui était posé sur son battant ne bouge plus ; la durée d'un mouvement
	#     s'enregistre dans le plan (sans « commandes » : celle du catalogue)
	ed.supprimer([ch[0]])
	var libre: bool = not ed.element(aile[0]).has("articulation") and not ed.element(prop[0]).has("articulation") and ed.plan().valide()
	var duree_defaut: float = _plan_de({"format": "plan-vaisseau", "version": 3, "pieces": []}).duree_commande("train")
	ed.regler_duree_commande("ailes", 1.7)
	ok = libre and is_equal_approx(duree_defaut, 3.0) and is_equal_approx(ed.plan().duree_commande("ailes"), 1.7)
	_resultat(ok, "Pièces mobiles : enlever, durée des mouvements", "posées libérées : %s ; durée par défaut du train %s s ; durée des ailes réglée %s s" % [
		libre, Analyse.nombre(duree_defaut, 1), Analyse.nombre(ed.plan().duree_commande("ailes"), 1)])


func _tests_ecran_etape7() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	Engine.set_meta("partie", {"plan": Plan.PLAN_PAR_DEFAUT, "depart": "", "plan_lu": true})
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	at.dossier_vaisseaux = DOSSIER_ESSAI
	add_child(at)
	await _attendre_atelier()
	at.case_symetrie.button_pressed = false
	# 1. le catalogue a la catégorie « Pièces mobiles »
	var textes: Array = []
	for c in at.grille_pieces.get_children():
		if c is Label:
			textes.append(c.text)
	for cle in at._boutons_pieces:
		textes.append(at._boutons_pieces[cle][0].tooltip_text)
	var ok: bool = textes.has("Pièces mobiles") and textes.has("Charnière motorisée (0° → 90°)") and textes.has("Jambe de train (3 t)")
	_resultat(ok, "Écran (étape 7) : le catalogue", "« Pièces mobiles » : %s" % textes.has("Pièces mobiles"))
	# 2. une charnière posée à la souris sur le dos du fuselage, puis une boîte posée sur son battant
	at.commencer_pose("charniere", {})
	var r: Array = _rayon_dessus(at, Vector3(0.0, 0.0, 0.6))
	at.calculer_pose_rayon(r[0], r[1])
	var touche: bool = bool(at.pose.get("touche", false))
	at.valider_pose()
	await _attendre_atelier()
	await _attendre_atelier()
	var ch: String = ""
	for id in at.analyse.ajouts:
		if String(at.analyse.ajouts[id]["modele"]) == "charniere":
			ch = id
	var battant: MeshInstance3D = null
	if ch != "":
		battant = (at.dessin.maillages_ajouts[ch] as Array).filter(func(m): return (m as Node).has_meta("articulation"))[0]
	var c_battant: Vector3 = (battant.global_transform * battant.get_aabb()).get_center() if battant != null else Vector3.ZERO
	at.commencer_pose("boite", {"masse_kg": 400.0, "largeur_m": 0.3, "hauteur_m": 0.2, "longueur_m": 0.2})
	var bas: Vector3 = -(at.corps.global_transform.basis.y).normalized()
	at.calculer_pose_rayon(c_battant - bas * 5.0, bas)
	var sur: String = String(at.pose.get("articulation", ""))
	var fixe: String = String(at.pose.get("fixe_a", ""))
	at.valider_pose()
	await _attendre_atelier()
	await _attendre_atelier()
	var boite: String = ""
	for id in at.analyse.ajouts:
		if String(at.analyse.ajouts[id]["modele"]) == "boite":
			boite = id
	ok = touche and ch != "" and sur == ch + "/mouvement" and fixe == ch and boite != "" \
		and String(at.edition.element(boite).get("articulation", "")) == ch + "/mouvement"
	_resultat(ok, "Écran (étape 7) : poser sur le battant d'une charnière", "charnière « %s » (touche : %s) ; boîte posée sur « %s », suit « %s »" % [ch, touche, fixe, sur])
	# 3. sa fiche : la commande, et deux boutons pour l'essayer
	at.choisir("ajout", ch)
	await get_tree().process_frame
	var boutons: Array = _boutons(at.fiche_outils)
	ok = boutons.has("Essayer : repliées (0)") and boutons.has("Essayer : ouvertes (1)")
	_resultat(ok, "Écran (étape 7) : la fiche d'une pièce mobile", "%s" % [boutons.filter(func(b): return String(b).begins_with("Essayer"))])
	# 4. « Mouvements » : ouvrir les ailes dans le hangar (durée raccourcie) ; la boîte suit le battant, les
	#    ailes du chasseur s'ouvrent (les ailes du bas passent sous le sol : avis), le centre de gravité bouge
	var menu: VBoxContainer = VBoxContainer.new()
	at._remplir_menu_mouvements(menu)
	var b_menu: Array = _boutons(menu)
	menu.free()
	at.regler_duree_mouvement("ailes", 0.3)
	await _attendre_atelier()
	at.deselectionner()
	var cg_avant: Vector3 = at.vaisseau_pose.centre_gravite
	at.essayer_mouvement("ailes", 1.0)
	for i in 300:
		await get_tree().process_frame
		if at._essai.is_empty():
			break
	await _attendre_atelier()
	var v = at.vaisseau_pose
	var xf_b: Transform3D = v.transformation_articulation(ch + "/mouvement")
	var ecrite: Vector3 = Edition.xf_de(at.edition.element(boite)).origin
	var dessinee: Vector3 = (at.dessin.ajouts[boite] as Node3D).global_transform.origin
	var attendue: Vector3 = at.corps.global_transform * (xf_b * ecrite)
	ok = b_menu.has("repliées (0)") and b_menu.has("ouvertes (1)") and b_menu.has("vol vertical (1)") and v.ailes == 1.0 \
		and float(at.commandes_essai.get("ailes", 0.0)) == 1.0 and (dessinee - attendue).length() < 0.01 and (xf_b.origin.length() > 0.01 or not xf_b.basis.is_equal_approx(Basis.IDENTITY)) \
		and at.sous_le_sol() > 0.3 and at.avis.visible and (v.centre_gravite - cg_avant).length() > 0.001
	_resultat(ok, "Écran (étape 7) : « Mouvements » ouvre les ailes", "menu %s ; ailes %s ; boîte dessinée à %s cm de sa place ; %s m sous le sol (avis : %s) ; centre de gravité déplacé de %s" % [
		b_menu.slice(0, 6), Analyse.nombre(v.ailes, 1), Analyse.nombre((dessinee - attendue).length() * 100.0, 2), Analyse.nombre(at.sous_le_sol(), 2), at.avis.visible,
		Analyse.longueur_txt((v.centre_gravite - cg_avant).length())])
	# 5. la tuile du centre de gravité ouvre la page des pièces mobiles ; retour à la pose du hangar
	(at.tableau.get_child(6) as Control).gui_input.emit(_clic_gauche())
	var page: String = String(at.fiche_titre.text)
	at.remettre_pose_hangar()
	await _attendre_atelier()
	await _attendre_atelier()
	ok = page == "Pièces mobiles" and at.vaisseau_pose.ailes == 0.0 and at.commandes_essai.is_empty()
	_resultat(ok, "Écran (étape 7) : la page, et retour à la pose du hangar", "page « %s » ; ailes %s" % [page, Analyse.nombre(at.vaisseau_pose.ailes, 1)])
	at.queue_free()
	await get_tree().process_frame



# =====================================================================
# ÉTAPE 8 : LA VIE À BORD (parois sous pression, air, oxygène, fuites)
# =====================================================================
## Un cube d'armature (12 poutres, 6 panneaux) de côté « cote », coin en bas à gauche devant : les panneaux.
static func _cube(ed, coin: Vector3, cote: float, reglages: Dictionary) -> Array:
	var ids := {}
	for a in 8:
		for k in 3:
			var b: int = a | (1 << k)
			if b == a:
				continue
			var pa := coin + Vector3(a & 1, (a >> 1) & 1, (a >> 2) & 1) * cote
			var pb := coin + Vector3(b & 1, (b >> 1) & 1, (b >> 2) & 1) * cote
			var r: Dictionary = ed.tracer_poutre({"noeud": ids[a]} if ids.has(a) else {"point": pa}, {"noeud": ids[b]} if ids.has(b) else {"point": pb}, {}, false)
			ids[a] = String(r["debut"])
			ids[b] = String(r["fin"])
	ed.remplir_tout(reglages, false)
	return ed.armature(Armature.PANNEAU).map(func(e): return String(e["id"]))


static func _avertit_cabine(c) -> bool:
	return c.elements.any(func(e): return e["categorie"] == "Cabine" and (e["niveau"] == ControleVol.AVERTIT or e["niveau"] == ControleVol.BLOQUE))


static func _avec_texte(c, niveau: String, debut: String) -> bool:
	for e in c.elements:
		if e["niveau"] == niveau and String(e["titre"]).begins_with(debut):
			return true
	return false


func _tests_vie_a_bord() -> void:
	# 1. la cabine du chasseur : 3,6 m³ (mesurés sur le modèle 3D), trois parois qui tiennent la pression ;
	#    épaisseur = masse ÷ (densité × surface), pression qui casse = résistance × épaisseur ÷ rayon
	var a = Analyse.new(Plan.par_defaut())
	var vie: Dictionary = a.vie()
	var b: Dictionary = a.bilan_cabine()
	var parois := {}
	for w in vie["parois"]:
		parois[String(w["id"])] = w
	var e_v := 211.2 / (2460.0 * 7.053)
	var ok: bool = bool(vie["a_cabine"]) and absf(float(b["volume"]) - 3.6) < 1e-9 and parois.size() == 3 \
		and absf(float(parois["Cockpit_verriere"]["epaisseur_m"]) - e_v) < 1e-6 \
		and absf(float(parois["Cockpit_verriere"]["p_rupture_pa"]) - 250.0e6 * e_v / 0.731) < 1.0 \
		and absf(float(parois["Cockpit_interieur"]["p_rupture_pa"]) - 470.0e6 * 142.2 / (2700.0 * 26.3268) / 0.952) < 1.0 \
		and String(vie["parois"][int(vie["pire_paroi"])]["id"]) == "Cockpit_interieur" and float(vie["pire_marge"]) > 9.0 \
		and absf(float(b["masse_air"]) - 4.33) < 0.03 and absf(float(b["jours_o2"]) - 20.0 / 0.084) < 0.5 \
		and absf(float(b["jours_o2_sans"]) - 20.0 / 0.84) < 0.1 and float(b["surface_trous"]) == 0.0 \
		and String(a.tuile_cabine()[1]) == "101,3 kPa"
	_resultat(ok, "Cabine du chasseur", "%s m³, %s d'air ; verrière %s (casse à %s), baignoire %s, cadre %s ; oxygène %s (%s sans recycleur) ; tuile « %s »" % [
		Analyse.nombre(float(b["volume"]), 1), Analyse.masse_txt(float(b["masse_air"])), Analyse.marge_txt(float(parois["Cockpit_verriere"]["marge"])),
		Analyse.kpa_txt(float(parois["Cockpit_verriere"]["p_rupture_pa"])), Analyse.marge_txt(float(parois["Cockpit_interieur"]["marge"])),
		Analyse.marge_txt(float(parois["Cockpit_cadre"]["marge"])), Analyse.duree_txt(float(b["jours_o2"]) * 86400.0),
		Analyse.duree_txt(float(b["jours_o2_sans"]) * 86400.0), a.tuile_cabine()[1]])
	var c0 = ControleVol.new(Plan.par_defaut(), a)
	ok = _avec_texte(c0, ControleVol.OK, "Cabine à 101,3 kPa") and not _avertit_cabine(c0)
	_resultat(ok, "Cabine : contrôle avant le vol du chasseur", "« %s », aucun avertissement : %s" % [
		c0.elements.filter(func(e): return e["categorie"] == "Cabine").map(func(e): return e["titre"]), not _avertit_cabine(c0)])

	# 2. plaque plate encastrée (formulaire de Roark, grande flèche) : une tôle d'aluminium de 2 mm et de 1 m
	#    de côté casse vers 125 kPa ; ramenée à un disque de 64 cm (même contrainte au bord qu'un carré)
	var carre := [Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1)]
	var a_eq := VieABord.rayon_equivalent(carre)
	var p_al := VieABord.rupture_plaque(470.0e6, 73.0e9, 0.33, 0.002, a_eq)
	var p_coque := VieABord.rupture_coque(470.0e6, 0.002, 1.0)
	var tri := VieABord.rayon_equivalent([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0.5, 0, sqrt(0.75))])
	ok = absf(a_eq - sqrt(0.3078 / 0.75)) < 1e-6 and absf(p_al - 124481.7) < 50.0 and absf(p_coque - 940000.0) < 1.0 \
		and absf(tri - 1.281 * sqrt(3.0) / 6.0) < 1e-6
	_resultat(ok, "Parois : plaque plate et coque courbe", "tôle d'aluminium 2 mm, 1 m × 1 m (disque de %s) : casse à %s ; la même courbée (rayon 1 m) : %s ; triangle de 1 m : disque de %s" % [
		Analyse.longueur_txt(a_eq), Analyse.kpa_txt(p_al), Analyse.kpa_txt(p_coque), Analyse.longueur_txt(tri)])

	# 3. un cube d'armature fermé (1 m, tôle d'aluminium-lithium de 2 mm) : volume de 1 m³, normales vers le
	#    dehors ; pressurisé, chaque tôle casse à 170 kPa : marge ×1,7 (orange : le contrôle prévient)
	var ed = _ed_depart()
	var panneaux := _cube(ed, Vector3(2.0, 1.5, 1.0), 1.0, {"matiere": "aluminium_lithium", "epaisseur_m": 0.002})
	var vols: Array = VieABord.volumes_armature(ed.donnees)
	var dehors := vols.size() == 1 and bool(vols[0]["ferme"])
	if dehors:
		for f in vols[0]["faces"]:
			dehors = dehors and ((f["centre"] as Vector3) - Vector3(2.5, 2.0, 1.5)).dot(f["normale"]) > 0.49
	ok = panneaux.size() == 6 and dehors and absf(float(vols[0]["volume_m3"]) - 1.0) < 1e-6
	ed.pressuriser(vols[0]["panneaux"] if not vols.is_empty() else [], true)
	var a3 = Analyse.new(ed.plan())
	var v3: Dictionary = a3.vie()
	var soute: Dictionary = v3["compartiments"][1] if (v3["compartiments"] as Array).size() > 1 else {}
	var p_tole := VieABord.rupture_plaque(580.0e6, 76.0e9, 0.33, 0.002, sqrt(0.3078 / 0.75))
	var marges := []
	if not soute.is_empty():
		for i in soute["parois"]:
			marges.append(float(v3["parois"][i]["marge"]))
	var c3 = ControleVol.new(ed.plan(), a3)
	ok = ok and bool(soute.get("pressurise", false)) and marges.size() == 6 and absf(float(marges[0]) - p_tole / 101325.0) < 1e-3 \
		and absf(p_tole - 169805.9) < 50.0 and _avec_texte(c3, ControleVol.INFO, "6 parois sous la marge") and not _avertit_cabine(c3)
	_resultat(ok, "Armature : volume fermé pressurisé", "%d panneaux, %d volume fermé de %s m³, normales vers le dehors : %s ; pressurisé : tôles à %s (%s), le contrôle le dit : %s" % [
		panneaux.size(), vols.size(), Analyse.nombre(float(vols[0]["volume_m3"]) if not vols.is_empty() else 0.0, 3), dehors,
		Analyse.kpa_txt(p_tole), Analyse.marge_txt(float(marges[0]) if not marges.is_empty() else 0.0), _avec_texte(c3, ControleVol.INFO, "6 parois sous la marge")])

	# 4. tôles de 1 mm : elles cassent dans le vide (avertissement) ; une tuile de céramique laisse passer l'air
	#    (fuite) ; un panneau enlevé : le volume n'est plus fermé (4 bords sans voisin)
	ed.regler_armature(panneaux, {"epaisseur_m": 0.001})
	var c4 = ControleVol.new(ed.plan(), Analyse.new(ed.plan()))
	var casse := _avec_texte(c4, ControleVol.AVERTIT, "6 parois cassent dans le vide")
	ed.repeindre(String(panneaux[0]), {"matiere": "ceramique", "epaisseur_m": 0.05})
	var a4 = Analyse.new(ed.plan())
	var trous: Array = a4.vie()["compartiments"][1]["trous"] if (a4.vie()["compartiments"] as Array).size() > 1 else []
	ed.supprimer([String(panneaux[1])])
	var a5 = Analyse.new(ed.plan())
	var ouverts: Array = a5.vie()["ouverts"]
	var c5 = ControleVol.new(ed.plan(), a5)
	ok = casse and trous.size() == 1 and String(trous[0]["raison"]) == "matière qui laisse passer l'air" and ouverts.size() == 1 \
		and int(ouverts[0]["bords_ouverts"]) == 4 and bool(ouverts[0]["pressurise"]) and _avec_texte(c5, ControleVol.INFO, "Un volume pressurisé n'est plus fermé")
	_resultat(ok, "Armature : tôles trop fines, céramique, volume ouvert", "1 mm : « cassent dans le vide » %s ; céramique : %s ; panneau enlevé : %d bords sans voisin" % [
		casse, trous.map(func(t): return t["raison"]), int(ouverts[0]["bords_ouverts"]) if not ouverts.is_empty() else -1])

	# 5. réglages de la cabine : 70 kPa (moins de force sur les parois : marge × 101,3/70), recycleur arrêté ;
	#    annuler revient en arrière ; enregistré et relu (version 4 du plan)
	var ed6 = _ed_depart()
	ed6.regler_vie("pression_kpa", 70.0)
	ed6.regler_vie("recycleur", false)
	var a6 = Analyse.new(ed6.plan())
	var marge6 := float(a6.vie()["pire_marge"])
	var relu = Plan.new()
	var lu: bool = relu.lire_texte(ed6.texte())
	var a6b = Analyse.new(relu)
	ed6.annuler()
	ed6.annuler()
	var a7 = Analyse.new(ed6.plan())
	ok = absf(float(a6.vie()["consigne"]) - 70000.0) < 1e-6 and absf(marge6 - float(vie["pire_marge"]) * 101325.0 / 70000.0) < 1e-6 \
		and absf(float(a6.bilan_cabine()["jours_o2"]) - 20.0 / 0.84) < 0.1 and lu and absf(float(a6b.vie()["consigne"]) - 70000.0) < 1e-6 \
		and absf(float(a7.vie()["consigne"]) - 101325.0) < 1e-6 and bool(a7.vie()["survie"]["recycleur"])
	_resultat(ok, "Cabine : pression et recycleur réglables", "70 kPa : marge %s, oxygène %s sans recycleur ; relu : %s kPa ; annulé : %s kPa, recycleur %s" % [
		Analyse.marge_txt(marge6), Analyse.duree_txt(float(a6.bilan_cabine()["jours_o2"]) * 86400.0), float(a6b.vie()["consigne"]) / 1000.0,
		float(a7.vie()["consigne"]) / 1000.0, a7.vie()["survie"]["recycleur"]])

	# 6. un ancien vaisseau (enregistré avant l'étape 8, sans section « vie ») garde la cabine du chasseur ; le
	#    même sans sa verrière (fichier écrit à la main) : trou de 7 m², le contrôle avertit ; sans le système de
	#    survie (module enlevé) : ni régulateur ni réserves
	var d := (Plan.par_defaut().donnees as Dictionary).duplicate(true)
	d.erase("vie")
	var ancien = Plan.new()
	ancien.lire_dictionnaire(d.duplicate(true))
	var a8 = Analyse.new(ancien)
	var sans_verriere := (Plan.par_defaut().donnees as Dictionary).duplicate(true)
	sans_verriere["pieces"] = (sans_verriere["pieces"] as Array).filter(func(p): return String(p.get("id", "")) != "Cockpit_verriere")
	var p9 = Plan.new()
	p9.lire_dictionnaire(sans_verriere)
	var a9 = Analyse.new(p9)
	var c9 = ControleVol.new(p9, a9)
	var ed10 = _ed_depart()
	ed10.supprimer(["module:equipements"])
	var a10 = Analyse.new(ed10.plan())
	var c10 = ControleVol.new(ed10.plan(), a10)
	ok = bool(a8.vie()["a_cabine"]) and absf(float(a8.vie()["pire_marge"]) - float(vie["pire_marge"])) < 1e-9 \
		and absf(float(a9.bilan_cabine()["surface_trous"]) - 7.053) < 1e-6 and _avec_texte(c9, ControleVol.AVERTIT, "La cabine fuit") \
		and float(a9.bilan_cabine()["temps_vide"]) < 0.5 and not bool(a10.vie()["survie"]["present"]) and _avec_texte(c10, ControleVol.INFO, "Pas de système de survie")
	_resultat(ok, "Cabine : ancien vaisseau, verrière enlevée, sans système de survie", "ancien : cabine %s ; sans verrière : %s ouverts, vide en %s ; sans survie : %s" % [
		a8.vie()["a_cabine"], Analyse.surface_trou_txt(float(a9.bilan_cabine()["surface_trous"])), Analyse.duree_txt(float(a9.bilan_cabine()["temps_vide"])),
		_avec_texte(c10, ControleVol.INFO, "Pas de système de survie")])

	# 7. dans le vide, une soute pressurisée trop fine (1 mm) cède d'un coup : un seul message ; la cabine du
	#    pilote n'est pas touchée (pas de fuite, le régulateur ne remplit pas la soute : réserves gardées)
	var ed11 = _ed_depart()
	_cube(ed11, Vector3(2.0, 1.5, 1.0), 1.0, {"matiere": "aluminium_lithium", "epaisseur_m": 0.001})
	ed11.pressuriser(VieABord.volumes_armature(ed11.donnees)[0]["panneaux"], true)
	var vie11 = VieABord.pour(ed11.plan())
	var reserve0: float = vie11.reserve_o2 + vie11.reserve_n2
	var messages := []
	for i in 600:
		vie11.pas(0.1, 0.0, 3.0)
		messages.append_array(vie11.evenements)
		vie11.evenements.clear()
	var soute_vide: bool = vie11.comps.size() == 2 and VieABord.pression_de(vie11.comps[1]) < 100.0
	var garde: float = reserve0 - (vie11.reserve_o2 + vie11.reserve_n2)
	ok = soute_vide and messages.size() == 1 and String(messages[0]) == "VOLUME FERMÉ 1 : 6 PAROIS ONT CÉDÉ (101 kPa de différence)" and not vie11.fuite() \
		and absf(vie11.pression_cabine() - 101325.0) < 1.0 and garde < 0.01 and absf(vie11.autonomie() / 86400.0 - 20.0 / 0.084) < 1.0
	_resultat(ok, "Cabine : une soute cède dans le vide, la cabine tient", "« %s » ; soute vide : %s ; cabine %s, fuite : %s ; réserves prises en 1 min : %s (l'oxygène dure encore %s)" % [
		" / ".join(messages), soute_vide, Analyse.kpa_txt(vie11.pression_cabine()), vie11.fuite(), Analyse.masse_txt(garde), Analyse.duree_txt(vie11.autonomie())])


func _tests_ecran_etape8() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	Engine.set_meta("partie", {"plan": Plan.PLAN_PAR_DEFAUT, "depart": "", "plan_lu": true})
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	at.dossier_vaisseaux = DOSSIER_ESSAI
	add_child(at)
	await _attendre_atelier()
	at.case_symetrie.button_pressed = false
	at.case_parois.button_pressed = false
	# 1. la tuile CABINE (avant AVANT LE VOL) ouvre sa page ; « Parois » colore la verrière en vert
	var textes: Array = _textes_tuile(at.tableau.get_child(8))
	(at.tableau.get_child(8) as Control).gui_input.emit(_clic_gauche())
	await _attendre_atelier()
	var verriere: Array = at.maillages.get("Cockpit_verriere", [])
	var dehors: Array = at.maillages.get("Verriere", [])
	var vert := false
	for mi in verriere + dehors:
		var m = (mi as MeshInstance3D).material_overlay
		vert = vert or (m is StandardMaterial3D and (m as StandardMaterial3D).albedo_color.g > 0.8 and (m as StandardMaterial3D).albedo_color.r < 0.5)
	var spins: Array = at.fiche_outils.find_children("*", "SpinBox", true, false)
	var ok: bool = textes[0] == "CABINE" and textes[1] == "101,3 kPa" and at.fiche_titre.text == "Cabine et vie à bord" and at.case_parois.button_pressed \
		and not verriere.is_empty() and vert and spins.size() == 1 and at.fiche_sections.get_child_count() >= 4
	_resultat(ok, "Écran (étape 8) : la tuile CABINE et sa page", "« %s » ; page « %s » ; parois en couleur : %s (verrière verte : %s) ; %d réglage de pression" % [
		" / ".join(textes), at.fiche_titre.text, at.case_parois.button_pressed, vert, spins.size()])
	# 2. régler la pression : 60 kPa, la tuile suit ; annuler revient à 101,3
	if not spins.is_empty():
		(spins[0] as SpinBox).value = 60.0
	await _attendre_atelier()
	await _attendre_atelier()
	var t2: Array = _textes_tuile(at.tableau.get_child(8))
	var vie_60 := float((at.edition.donnees.get("vie", {}) as Dictionary).get("pression_kpa", 0.0))
	at.annuler()
	await _attendre_atelier()
	await _attendre_atelier()
	var t3: Array = _textes_tuile(at.tableau.get_child(8))
	ok = absf(vie_60 - 60.0) < 1e-6 and t2[1] == "60,0 kPa" and t3[1] == "101,3 kPa"
	_resultat(ok, "Écran (étape 8) : régler la pression de la cabine", "réglée : %s kPa, tuile « %s » ; annulé : « %s »" % [vie_60, t2[1], t3[1]])
	at.case_parois.button_pressed = false
	at.queue_free()
	await get_tree().process_frame


# =====================================================================
# 04/12/2026 — LES ORDINATEURS HELIOS-9 POSÉS DANS L'ATELIER
# =====================================================================
func _tests_ordinateurs() -> void:
	# 1. la pièce : au catalogue (Calculateurs), 12 kg, taille qui suit la masse, une boîte pleine pour la physique
	var props := []
	for pr in Pieces.PROPOSITIONS:
		if pr[2] == "ordinateur":
			props.append("%s / %s" % [pr[0], pr[1]])
	var m12: float = Pieces.masse("ordinateur", {})
	var m4: float = Pieces.masse("ordinateur", {"masse_kg": 4.0})
	var t12: Vector3 = Pieces.dimensions_ordinateur(12.0)
	var morceaux: Array = Pieces.pieces("ordinateur", {})
	_resultat(Pieces.existe("ordinateur") and props.size() == 2 and String(props[0]).begins_with("Calculateurs")
		and absf(m12 - 12.0) < 0.01 and absf(m4 - 4.0) < 0.01 and t12.is_equal_approx(Vector3(0.40, 0.16, 0.32))
		and morceaux.size() == 2 and String(morceaux[0]["type"]) == "bloc" and String(morceaux[1]["type"]) == "ordinateur" and Pieces.resume("ordinateur", {}) == "HEL-Lang · 12 kg"
		and Pieces.dessin("ordinateur", {}).size() >= 4,
		"Ordinateurs : la pièce « Ordinateur HELIOS-9 »",
		"%s ; %s kg et %s kg ; boîtier %s m ; « %s »" % [props, m12, m4, t12, Pieces.resume("ordinateur", {})])

	# 2. en poser deux (symétrie) : le vaisseau pèse 24 kg de plus ; chacun a son adresse (166.016.801, 802)
	var ed = _ed_depart()
	var m_avant: float = VaisseauPhysique.new(ed.plan()).masse
	var ids: Array = ed.ajouter("ordinateur", {}, Transform3D(Basis.IDENTITY, Vector3(0.6, 0.2, 1.0)), "Fuselage", "", true)
	var p = ed.plan()
	var v = VaisseauPhysique.new(p)
	var tous: Array = Pieces.ordinateurs_du_plan(p.pieces)
	var ips := tous.map(func(o): return "%s %s" % [o["nom"], o["ip"]])
	# (le chasseur a déjà son ordinateur de bord, câblé d'office, à l'adresse 166.016.900)
	var liste: Array = tous.filter(func(o): return String(o["ip"]) != "166.016.900")
	_resultat(ids.size() == 2 and p.valide() and absf(v.masse - m_avant - 24.0) < 0.01 and liste.size() == 2 and tous.size() == 3
		and String(tous[0]["ip"]) == "166.016.900"
		and String(liste[0]["ip"]) == "166.016.801" and String(liste[1]["ip"]) == "166.016.802"
		and String(liste[0]["nom"]).begins_with("Ordinateur HELIOS-9 1"),
		"Ordinateurs : en poser deux (symétrie)",
		"%s ; masse +%s kg" % [ips, snappedf(v.masse - m_avant, 0.01)])

	# 3. la fiche de la pièce posée dit son adresse ; enlever le premier ne change pas l'adresse de l'autre
	var a = Analyse.new(p)
	var f: Dictionary = a.fiche_ajout(String(ids[1]))
	var adresse := ""
	var voit := ""
	for l in f["lignes"]:
		if l[0] == "Adresse réseau":
			adresse = String(l[1])
		if String(l[0]).begins_with("Voit"):
			voit = String(l[1])
	ed.separer_symetrie(String(ids[0]))
	ed.supprimer([ids[0]])
	var reste: Array = Pieces.ordinateurs_du_plan(ed.plan().pieces).filter(func(o): return String(o["ip"]) != "166.016.900")
	_resultat(adresse == "166.016.802" and voit.begins_with("0 propulseurs sur") and reste.size() == 1 and String(reste[0]["ip"]) == "166.016.802",
		"Ordinateurs : la fiche, et l'adresse qui ne bouge pas",
		"fiche « %s » : adresse %s, voit %s ; après en avoir enlevé un : %s" % [f["titre"], adresse, voit,
			reste.map(func(o): return "%s %s" % [o["nom"], o["ip"]])])


# =====================================================================
# 04/12/2026 — CRÉER UN VAISSEAU NEUF
# =====================================================================
## Laisse un vaisseau posé au sol pendant « secondes » ; rend [hauteur du centre de gravité au-dessus du
## sol (m), vitesse (m/s)].
static func _pose_puis(p, secondes: float) -> Array:
	var v = VaisseauPhysique.new(p)
	v.gm = GRAVITE_SURFACE * RAYON_PLANETE * RAYON_PLANETE
	v.rayon_planete = RAYON_PLANETE
	v.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	for i in roundi(secondes * 240.0):
		v.commander(0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 240.0)
	# (en 64 bits : à 6 371 km du centre, un Vector3 ne voit que des pas de 50 cm)
	return [sqrt(v.px * v.px + v.py * v.py + v.pz * v.pz) - RAYON_PLANETE, Vector3(v.vx, v.vy, v.vz).length()]


func _tests_nouveau_vaisseau() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	# 1. un vaisseau vide : seulement le cockpit (et ses 4 appuis), enregistré tout de suite, nom gardé
	var r: Dictionary = Edition.creer_nouveau("Mon cargo", "", DOSSIER_ESSAI)
	var chemin := String(r.get("chemin", ""))
	var p = Plan.new()
	var lu: bool = chemin != "" and p.charger(chemin)
	var modules := {}
	var appuis := 0
	for e in p.donnees.get("pieces", []):
		modules[String(e.get("module", "?"))] = true
		if String(e.get("type", "")) == "contact_coque":
			appuis += 1
	var ok: bool = lu and p.valide() and chemin == DOSSIER_ESSAI + "mon_cargo.plan.json" and String(p.donnees["nom"]) == "Mon cargo" \
		and modules.keys() == ["cockpit"] and appuis == 4 and p.articulations.is_empty() and p.pieces_de_type("moteur").is_empty()
	_resultat(ok, "Nouveau vaisseau : vide, seulement le cockpit", "%s : %d pièces, modules %s, %d appuis, %d articulations, erreurs %s" % [
		chemin, p.pieces.size(), modules.keys(), appuis, p.articulations.size(), p.erreurs])
	# 2. même nom encore : un autre fichier (« _2 »), le premier n'est pas écrasé ; copie du chasseur
	var r2: Dictionary = Edition.creer_nouveau("Mon cargo", "", DOSSIER_ESSAI)
	var r3: Dictionary = Edition.creer_nouveau("Chasseur à moi", Plan.PLAN_PAR_DEFAUT, DOSSIER_ESSAI)
	var p3 = Plan.new()
	p3.charger(String(r3.get("chemin", "")))
	ok = String(r2.get("chemin", "")) == DOSSIER_ESSAI + "mon_cargo_2.plan.json" and FileAccess.file_exists(chemin) \
		and p3.valide() and p3.pieces.size() == Plan.par_defaut().pieces.size() and String(p3.donnees["nom"]) == "Chasseur à moi"
	_resultat(ok, "Nouveau vaisseau : même nom, ou copie du chasseur", "%s ; copie : %s, %d pièces (chasseur : %d)" % [
		r2.get("chemin", r2.get("erreur")), r3.get("chemin", r3.get("erreur")), p3.pieces.size(), Plan.par_defaut().pieces.size()])
	# 3. posé au sol, il tient sur le fond du cockpit (sans appuis, il passait au travers du sol)
	var sol: Array = _pose_puis(p, 3.0)
	ok = sol[0] > 0.6 and sol[0] < 1.2 and sol[1] < 0.05
	_resultat(ok, "Nouveau vaisseau : il tient posé au sol", "centre de gravité à %s m du sol, vitesse %s m/s après 3 s" % [
		snappedf(sol[0], 0.001), snappedf(sol[1], 0.0001)])
	# 4. une armature tracée sous le cockpit : ses connecteurs touchent le sol, le vaisseau est posé dessus
	var ed = Edition.new(p.donnees, chemin)
	ed.tracer_poutre({"point": Vector3(-1.5, -1.5, -1.5)}, {"point": Vector3(1.5, -1.5, -1.5)})
	var rp: Dictionary = ed.tracer_poutre({"point": Vector3(-1.5, -1.5, 1.5)}, {"point": Vector3(1.5, -1.5, 1.5)})
	var pa = ed.plan()
	var sol2: Array = _pose_puis(pa, 3.0)
	ok = rp["erreur"] == "" and pa.valide() and pa.pieces_de_type("contact_coque").size() == 8 and sol2[0] > sol[0] + 0.9 and sol2[1] < 0.05
	_resultat(ok, "Nouveau vaisseau : posé sur son armature", "%d points qui touchent le sol ; centre de gravité à %s m du sol (sans armature : %s m)" % [
		pa.pieces_de_type("contact_coque").size(), snappedf(sol2[0], 0.001), snappedf(sol[0], 0.001)])
	# 4 bis. une boîte posée sous le cockpit (1 m de haut, son dessus contre le fond) : le vaisseau est posé
	#    sur ses coins ; une charnière (pièce mobile) n'a pas de coins qui touchent
	var ed2 = Edition.new(p.donnees, chemin)
	var ids_b: Array = ed2.ajouter("boite", {"hauteur_m": 1.0}, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.95, -0.2)))
	var pb = ed2.plan()
	var sol3: Array = _pose_puis(pb, 3.0)
	var coins_charniere: int = Pieces.appuis("charniere", {}).size()
	ok = ids_b.size() == 1 and pb.valide() and pb.pieces_de_type("contact_coque").size() == 12 and sol3[0] > sol[0] + 0.5 and sol3[1] < 0.05 \
		and coins_charniere == 0
	_resultat(ok, "Pièces posées : leurs coins touchent le sol", "%d points qui touchent ; posé sur la boîte : centre de gravité à %s m du sol (sans : %s m), vitesse %s m/s ; charnière : %d coins" % [
		pb.pieces_de_type("contact_coque").size(), snappedf(sol3[0], 0.001), snappedf(sol[0], 0.001), snappedf(sol3[1], 0.0001), coins_charniere])
	# 5. le contrôle avant le vol le laisse partir (avertissements seulement : pas de moteur, pas de train)
	var c = ControleVol.new(p)
	_resultat(not c.bloque(), "Nouveau vaisseau : Jouer est possible", "bloque : %s, avertit : %s" % [c.bloque(), c.avertit()])
	_vider_dossier(DOSSIER_ESSAI)


## Le parcours à l'écran : l'accueil (« Nouveau vaisseau », un nom, « Vide »), puis l'atelier qui l'ouvre,
## où l'on pose un moteur ; et le bouton « Nouveau » de l'atelier.
func _tests_ecran_nouveau() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	var ac = (load(SCENE_ACCUEIL) as PackedScene).instantiate()
	ac.dossier_vaisseaux = DOSSIER_ESSAI
	ac.ouvrir_apres_creation = false
	add_child(ac)
	await get_tree().process_frame
	ac.montrer_nouveau()
	var choix: int = ac.liste_bases.item_count
	var premier: String = ac.liste_bases.get_item_text(0)
	ac.champ_nom_nouveau.text = "Essai nouveau"
	var chemin: String = ac.creer_nouveau()
	var ok: bool = chemin == DOSSIER_ESSAI + "essai_nouveau.plan.json" and Partie.plan_choisi() == chemin and not ac.panneau_nouveau.visible \
		and premier.begins_with("Vide") and choix >= 2 and ac.texte_vaisseau.text == "Vaisseau : Essai nouveau"
	_resultat(ok, "Écran : Nouveau vaisseau (accueil)", "%d départs (« %s »…) ; créé : %s ; « %s »" % [choix, premier, chemin, ac.texte_vaisseau.text])
	ac.queue_free()
	await get_tree().process_frame
	# l'atelier s'ouvre sur lui : 22 pièces, on y pose un moteur
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	at.dossier_vaisseaux = DOSSIER_ESSAI
	at.rouvrir_apres_nouveau = false
	add_child(at)
	await _attendre_atelier()
	var n0: int = at.plan.pieces.size()
	var nom0: String = at.champ_nom.text
	var guide: String = at.fiche_titre.text if at.fiche.visible else "(pas de fiche)"
	var boite: AABB = at.boite_vaisseau()
	var r: Dictionary = at.edition.tracer_poutre({"point": Vector3(0.0, -0.45, 0.9)}, {"point": Vector3(0.0, -0.45, 3.0)})
	await _attendre_atelier()
	var ids: Array = at.edition.ajouter("moteur_ionique", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.45, 3.4)))
	await _attendre_atelier()
	ok = n0 == 22 and nom0 == "Essai nouveau" and guide == "Construire ton vaisseau de A à Z" and r["erreur"] == "" and ids.size() == 1 and at.plan.valide() and at.plan.pieces_de_type("moteur").size() == 1 \
		and boite.position.y > -2.0
	_resultat(ok, "Écran : l'atelier ouvre le vaisseau neuf, on y construit", "%d pièces au départ, « %s », fiche « %s », boîte %s ; poutre %s, moteur %s ; %d pièces" % [
		n0, nom0, guide, boite, r["erreur"] if r["erreur"] != "" else "posée", ids, at.plan.pieces.size()])
	# « Nouveau » dans l'atelier : celui-ci est enregistré, un autre vaisseau vide est créé et choisi
	var neuf: String = at.nouveau_vaisseau()
	var avant: String = at.edition.chemin   # enregistré juste avant de créer le neuf
	var j = JSON.parse_string(FileAccess.get_file_as_string(avant))
	var moteurs_gardes := 0
	for e in (j.get("pieces", []) if j is Dictionary else []):
		if String(e.get("modele", "")) == "moteur_ionique":
			moteurs_gardes += 1
	ok = neuf == DOSSIER_ESSAI + "nouveau_vaisseau.plan.json" and Partie.plan_choisi() == neuf and moteurs_gardes == 1
	_resultat(ok, "Écran : bouton Nouveau de l'atelier", "créé %s ; le précédent enregistré avec %d moteur" % [neuf, moteurs_gardes])
	at.queue_free()
	await get_tree().process_frame
	_vider_dossier(DOSSIER_ESSAI)


# =====================================================================
# 04/12/2026 — ÉTAPE 10 : LES CAPTEURS (scripts/physique/capteurs.gd)
# =====================================================================
func _tests_capteurs() -> void:
	# 1. le catalogue : 8 capteurs (catégorie Capteurs), leur masse, une boîte pleine pour la physique (+ sa prise
	#    pour les fils, 09/12/2026)
	var props := []
	var masses_ok := true
	for pr in Pieces.PROPOSITIONS:
		if pr[0] == "Capteurs":
			props.append(String(pr[2]))
			var m: float = Pieces.masse(String(pr[2]), {})
			masses_ok = masses_ok and absf(m - float(Capteurs.TYPES[pr[2]]["masse_kg"])) < 0.001 \
				and Pieces.pieces(String(pr[2]), {}).size() == 2 and Pieces.dessin(String(pr[2]), {}).size() >= 3
	_resultat(props == Capteurs.ORDRE and masses_ok and Pieces.resume("accelerometre", {}) == "m/s² · 0,5 kg",
		"Capteurs : les 8 pièces du catalogue", "%s ; « %s »" % [props, Pieces.resume("accelerometre", {})])

	# 2. en poser sur le chasseur : accéléromètre et gyroscope droits (dans le fuselage), altimètre radar sous le
	#    ventre (face vers le bas), baromètre, centrale de navigation ; leurs noms HEL
	var ed = _ed_depart()
	var droit := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5))
	ed.ajouter("accelerometre", {}, droit, "Fuselage")
	ed.ajouter("gyroscope", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.7)), "Fuselage")
	var b_radar := AtelierScript.orientation_pose("altimetre_radar", Vector3.DOWN, Vector3i.ZERO)
	ed.ajouter("altimetre_radar", {}, Transform3D(b_radar, Vector3(0.0, -0.75, 0.5)), "Fuselage")
	ed.ajouter("barometre", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.9)), "Fuselage")
	ed.ajouter("centrale_navigation", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 2.2)), "Fuselage")
	ed.ajouter("accelerometre", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -2.5)), "Fuselage")   # loin devant
	var p = ed.plan()
	var c = Capteurs.new(p.pieces)
	var noms := c.noms()
	_resultat(p.valide() and Array(noms) == ["accel1_x", "accel1_y", "accel1_z", "gyro1_x", "gyro1_y", "gyro1_z", "radar1",
		"baro1", "nav1_alt", "nav1_vv", "nav1_v", "nav1_tangage", "nav1_roulis", "accel2_x", "accel2_y", "accel2_z"],
		"Capteurs : leurs noms pour les programmes HELIOS-9", ", ".join(noms))

	# 3. au hangar (posé sur ses roues, comme dans l'atelier) : l'accéléromètre sent le sol qui porte (+9,81 vers
	#    le haut), le gyroscope rien, le radar la hauteur de sa face au-dessus du sol, le baromètre l'air du sol
	var v = VaisseauPhysique.new(p)
	v.gm = GRAVITE_SURFACE * RAYON_PLANETE * RAYON_PLANETE
	v.rayon_planete = RAYON_PLANETE
	v.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	var h: Dictionary = c.lire(v, 0.0, false)
	_resultat(absf(float(h["accel1_y"]) - 9.81) < 0.05 and absf(float(h["accel1_x"])) < 0.05 and absf(float(h["gyro1_x"])) < 0.01
		and float(h["radar1"]) > 0.3 and float(h["radar1"]) < 3.0 and absf(float(h["baro1"]) - 101.3) < 0.5
		and absf(float(h["nav1_v"])) < 0.01,
		"Capteurs : au hangar", "accel %s / %s / %s m/s², gyro %s °/s, radar %s m, baro %s kPa, alt %s m" % [h["accel1_x"], h["accel1_y"],
			h["accel1_z"], h["gyro1_x"], h["radar1"], h["baro1"], h["nav1_alt"]])

	# 4. en orbite (chute libre) : l'accéléromètre lit 0, le radar ne voit plus le sol, il n'y a plus d'air ; le
	#    vaisseau tourne en tangage à 10 °/s : le gyroscope le lit, et l'accéléromètre posé 4 m plus loin sent la
	#    force centrifuge ω²r (0,12 m/s² vers l'extérieur)
	v.placer_en_orbite(250000.0)
	v.acceleration_ressentie = Vector3.ZERO
	v.omega = Vector3(deg_to_rad(10.0), 0.0, 0.0)
	var o: Dictionary = c.lire(v, 0.0, false)
	var w := deg_to_rad(10.0)
	var r_z: float = (Vector3(0, 0, -2.5) - v.centre_gravite).z
	var r_y: float = (Vector3(0, 0, -2.5) - v.centre_gravite).y
	_resultat(absf(float(o["gyro1_x"]) - 10.0) < 0.01 and int(o["radar1"]) == -1 and float(o["baro1"]) < 0.01
		and absf(float(o["accel2_z"]) + w * w * r_z) < 0.01 and absf(float(o["accel2_y"]) + w * w * r_y) < 0.01
		and absf(float(o["nav1_alt"]) - 250000.0) < 5.0,
		"Capteurs : en orbite, vaisseau qui tourne", "gyro %s °/s, radar %s, baro %s kPa, accel loin %s / %s m/s² (attendu %s / %s), alt %s m" % [
			o["gyro1_x"], o["radar1"], o["baro1"], o["accel2_y"], o["accel2_z"], snappedf(-w * w * r_y, 0.01), snappedf(-w * w * r_z, 0.01), o["nav1_alt"]])

	# 5. le bruit : petit (écart type de la fiche), et la mesure reste bornée à sa plage
	var somme := 0.0
	var somme2 := 0.0
	for k in 200:
		var x := float(c.lire(v, 0.0, true)["accel1_x"])
		somme += x
		somme2 += x * x
	var ecart := sqrt(maxf(0.0, somme2 / 200.0 - pow(somme / 200.0, 2)))
	v.omega = Vector3(0.0, 0.0, deg_to_rad(900.0))
	var sature := float(c.lire(v, 0.0, false)["gyro1_z"])
	_resultat(ecart > 0.01 and ecart < 0.03 and sature == 400.0,
		"Capteurs : bruit et plage", "écart type %s m/s² (0,02 attendu) ; 900 °/s lu %s (plage ±400)" % [snappedf(ecart, 0.001), sature])

	# 6. la fiche de la pièce : son nom HEL, ce qu'elle lit au hangar
	var a = Analyse.new(p)
	a.vaisseau_hangar = VaisseauPhysique.new(p)
	a.vaisseau_hangar.gm = v.gm
	a.vaisseau_hangar.rayon_planete = RAYON_PLANETE
	a.vaisseau_hangar.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	var f: Dictionary = a.fiche_ajout(String(c.liste[2]["id"]))
	var mesure := ""
	for l in f["lignes"]:
		if l[0] == "Mesure":
			mesure = String(l[1])
	_resultat(mesure.begins_with("ask radar1") and mesure.contains("au hangar : ") and mesure.contains(" m"),
		"Capteurs : la fiche", "« %s »" % mesure)


# =====================================================================
# 06/12/2026 — CONSTRUIRE SON VAISSEAU DE A À Z : châssis, fuselage lisse, pièces, vol
# =====================================================================
## Un châssis : des cadres rectangulaires (largeur l, de y0 à y1) aux z donnés, reliés par 4 longerons.
static func _chassis(ed, zs: Array, l := 1.6, y0 := -0.45, y1 := 0.6, fixe_premier := "", reglages := {}) -> void:
	var cadres := []
	for i in zs.size():
		var z: float = zs[i]
		var c := [Vector3(-l * 0.5, y0, z), Vector3(l * 0.5, y0, z), Vector3(l * 0.5, y1, z), Vector3(-l * 0.5, y1, z)]
		var fixe: String = fixe_premier if i == 0 else ""
		for k in 4:
			ed.tracer_poutre({"point": c[k], "fixe_a": fixe}, {"point": c[(k + 1) % 4], "fixe_a": fixe}, reglages)
		cadres.append(c)
	for i in zs.size() - 1:
		for k in 4:
			ed.tracer_poutre({"point": cadres[i][k]}, {"point": cadres[i + 1][k]}, reglages)


## Les points d'un panneau lisse dans le repère du vaisseau (plan aplati).
static func _points_plan(p, id: String) -> Array:
	for q in p.pieces:
		if String(q["id"]) == id + "/panneau":
			return q["sommets"]
	return []


func _tests_de_a_a_z() -> void:
	# 1. une seule feuille lisse, seule : ses coins ont la normale du panneau → elle reste plate (1 m²)
	var ed = _ed_vide()
	ed.tracer_poutre({"point": Vector3(0, 0, 0)}, {"point": Vector3(1, 0, 0)})
	ed.tracer_poutre({"point": Vector3(1, 0, 0)}, {"point": Vector3(1, 0, 1)})
	ed.tracer_poutre({"point": Vector3(1, 0, 1)}, {"point": Vector3(0, 0, 1)})
	ed.tracer_poutre({"point": Vector3(0, 0, 1)}, {"point": Vector3(0, 0, 0)})
	var n1: int = ed.remplir_tout({"forme": "lisse"})
	var pan: Dictionary = ed.armature(Armature.PANNEAU)[0]
	var hauteurs := (_points_plan(ed.plan(), String(pan["id"])) as Array).map(func(q): return absf((q as Vector3).y))
	var plat: bool = hauteurs.max() < 1e-4
	_resultat(n1 == 1 and plat and absf(float(pan["surface_m2"]) - 1.0) < 1e-3 and ((pan["pieces"] as Array)[0] as Dictionary).has("triangles"),
		"Fuselage lisse : une feuille seule reste plate", "%d panneau, %d points, écart au plan %.5f m, %.4f m²" % [n1, hauteurs.size(), hauteurs.max(), float(pan["surface_m2"])])

	# 2. une cage cubique de 1 m habillée : 6 morceaux lisses, bombés vers l'extérieur, sans fente entre voisins
	var ed2 = _ed_vide()
	_chassis(ed2, [0.0, 1.0], 1.0, 0.0, 1.0)
	var n2: int = ed2.habiller({}, false)
	var p2 = ed2.plan()
	var centre := Vector3(0.0, 0.5, 0.5)
	var bombe := true
	var surface := 0.0
	var masse := 0.0
	var points := []
	for e in ed2.armature(Armature.PANNEAU):
		var pts: Array = _points_plan(p2, String(e["id"]))
		var milieu: Vector3 = Armature._milieu(pts)
		bombe = bombe and milieu.distance_to(centre) > 0.53   # une face plate : 0,5 m
		surface += float(e["surface_m2"])
		masse += Armature.masse(e)
		points.append(pts)
	# sans fente : chaque point du bord d'un morceau est aussi un point d'un voisin
	var fente := 0.0
	for i in points.size():
		for q in points[i]:
			var q3: Vector3 = q
			var sur_bord: bool = absf(absf(q3.x) - 0.5) < 0.02 and (absf(q3.y - 0.5) > 0.45 or absf(q3.z - 0.5) > 0.45) \
				or absf(q3.y - 0.5) > 0.48 and absf(q3.z - 0.5) > 0.45
			if not sur_bord:
				continue
			var d_min := INF
			for j in points.size():
				if j == i:
					continue
				for r in points[j]:
					d_min = minf(d_min, q3.distance_to(r))
			fente = maxf(fente, d_min)
	var al := float(Catalogue.MATIERES["aluminium_lithium"]["densite"])
	_resultat(n2 == 6 and bombe and surface > 6.05 and surface < 8.0 and absf(masse - surface * 0.002 * al) < 0.01 * masse and fente < 0.01 and p2.valide(),
		"Fuselage lisse : une cage habillée, bombée, sans fente", "%d morceaux, %.3f m² (plat : 6), %.2f kg, plus grande fente %.4f m, plan valide %s" % [
		n2, surface, masse, fente, p2.valide()])

	# 3. habiller : seulement le dehors (pas la cloison du milieu) ; une fois Ctrl + Z enlève tout
	var ed3 = _ed_vide()
	_chassis(ed3, [0.0, 2.0, 4.0])
	var zones_libres: int = Armature.zones(ed3.donnees).size()
	var n3: int = ed3.habiller({}, false)
	var cloison_libre := false
	for z in Armature.zones(ed3.donnees):
		var pz := (z["noeuds"] as Array).map(func(i): return Armature.position(ed3.element(String(i))))
		if String(z["rempli"]) == "" and pz.all(func(q): return absf((q as Vector3).z - 2.0) < 1e-3):
			cloison_libre = true
	var lisses := ed3.armature(Armature.PANNEAU).filter(func(e): return String(e["reglages"]["forme"]) == "lisse").size()
	ed3.annuler()
	_resultat(zones_libres == 11 and n3 == 10 and cloison_libre and lisses == 10 and ed3.armature(Armature.PANNEAU).is_empty(),
		"Habiller le châssis : le dehors seulement", "%d zones, %d habillées (lisses : %d), cloison du milieu laissée libre : %s ; Ctrl + Z : %d panneaux" % [
		zones_libres, n3, lisses, cloison_libre, ed3.armature(Armature.PANNEAU).size()])

	# 4. dessin : un morceau lisse = sa grille, des deux côtés, faces vers l'extérieur
	var f_l := {}
	for e in ed2.armature(Armature.PANNEAU):
		for f in Armature.dessin(e):
			if String(f["forme"]) == "panneau" and f.has("triangles"):
				f_l = f
	var m_l: Mesh = DessinVaisseau.maillage_forme(f_l) if not f_l.is_empty() else null
	var tri_l: int = DessinVaisseau.triangles_de(f_l) if not f_l.is_empty() else 0
	var faces_ok := m_l != null and m_l.get_faces().size() / 3 == tri_l
	_resultat(faces_ok and tri_l == 64, "Fuselage lisse : le dessin", "%d triangles (32 de chaque côté), maillage : %s" % [tri_l, "oui" if m_l != null else "non"])

	# 5. l'air voit la coque construite : le chasseur ne change pas ; un vaisseau neuf : son cockpit, puis son fuselage
	var ch = Plan.par_defaut()
	var rien: Dictionary = AirCoque.calculer(ch)
	_vider_dossier(DOSSIER_ESSAI)
	var cr: Dictionary = Edition.creer_nouveau("Essai A Z", "", DOSSIER_ESSAI)
	var ed5 = Edition.new(JSON.parse_string(FileAccess.get_file_as_string(String(cr["chemin"]))), String(cr["chemin"]))
	var a0: Dictionary = AirCoque.calculer(ed5.plan())
	var acier := {"matiere": "acier", "section_m": 0.06, "paroi_m": 0.003}
	_chassis(ed5, [0.9, 3.0, 5.5], 1.6, -0.45, 0.6, "Cockpit", acier)
	ed5.habiller({}, false)
	var p5 = ed5.plan()
	var a1: Dictionary = AirCoque.calculer(p5)
	var cockpit_face := 1.56 * 1.2
	var ae0 = Aerodynamique.new(Plan.par_defaut())
	var ae1 = Aerodynamique.new(p5)
	_resultat(rien.is_empty() and bool(a0["remplace"]) and absf(float(a0["face"]) - cockpit_face) < 0.1 and float(a1["cote"]) > float(a0["cote"]) + 4.0
		and float(a1["dessus"]) > float(a0["dessus"]) + 6.0 and absf((a1["centre"] as Vector3).x) < 0.02 and float(a1["section_max"]) > 1.0
		and absf(ae1.cote - float(a1["cote"])) < 1e-6 and absf(ae0.cote - 13.07) < 1e-6,
		"Air : il voit le fuselage construit", "chasseur : rien ne change (côté %.2f m²) ; cockpit seul : face %.2f m², côté %.2f m² ; avec le fuselage : côté %.2f, dessus %.2f, face %.2f m², plus grande section %.2f m², centre %s" % [
		ae0.cote, float(a0["face"]), float(a0["cote"]), float(a1["cote"]), float(a1["dessus"]), float(a1["face"]), float(a1["section_max"]), a1["centre"]])

	# 6. DE A À Z : châssis en acier, fuselage lisse, moteurs (un vers l'arrière, 4 de levage vers le bas), petits
	#    propulseurs, 3 jambes de train ; le contrôle avant le vol ne bloque pas ; posé, il tient sur ses roues ;
	#    en vol vertical il décolle ; puis il avance, et l'air le freine
	ed5.ajouter("moteur_ionique", {"poussee_kn": 50.0}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.07, 6.1)), "")
	var haut := Basis(Vector3.RIGHT, PI * 0.5)
	for pm in [Vector3(-0.85, 0.0, 0.3), Vector3(0.85, 0.0, 0.3), Vector3(-0.85, 0.0, 4.5), Vector3(0.85, 0.0, 4.5)]:
		ed5.ajouter("moteur_ionique", {"poussee_kn": 50.0}, Transform3D(haut, pm), "")
	for z in [0.4, 5.2]:
		for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
			ed5.ajouter("propulseur", {}, Transform3D(AtelierScript.orientation_pose("propulseur", d, Vector3i.ZERO),
				Vector3(d.x * 0.85, d.y * 0.65 + 0.07, z)), "")
	var bj := AtelierScript.orientation_pose("jambe_train", Vector3.DOWN, Vector3i.ZERO)
	ed5.ajouter("jambe_train", {"orientable": "oui", "charge_t": 1.5, "hauteur_m": 0.9}, Transform3D(bj, Vector3(0.0, -0.5, -1.0)), "Cockpit")
	ed5.ajouter("jambe_train", {}, Transform3D(bj, Vector3(-0.6, -0.55, 4.0)), "")
	ed5.ajouter("jambe_train", {}, Transform3D(bj, Vector3(0.6, -0.55, 4.0)), "")
	var p6 = ed5.plan()
	var cv = ControleVol.new(p6)
	var v = VaisseauPhysique.new(p6)
	v.gm = GRAVITE_SURFACE * RAYON_PLANETE * RAYON_PLANETE
	v.rayon_planete = RAYON_PLANETE
	v.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	for i in 240 * 3:
		v.commander(0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 240.0)
	var h_pose: float = v.altitude()
	var v_pose := Vector3(v.vx, v.vy, v.vz).length()
	v.passer_vol_vertical(true)
	for i in 240 * 5:
		v.commander(0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 240.0)
	var verticale: float = v.poussee_verticale_max
	for i in 240 * 4:
		# comme le stabilisateur du jeu (T) : il ne fait que commander les petits propulseurs
		var st: Vector3 = v.ordres_stabilisateur(1.0 / 240.0)
		v.commander(0.6, st.x, st.y, st.z)
		v.pas(1.0 / 240.0)
	var h_vol: float = v.altitude()
	var incl := rad_to_deg(v.omega.length())
	var ok: bool = p6.valide() and not cv.bloque() and p6.pieces_de_type("roue").size() == 3
	ok = ok and incl < 3.0 and h_pose > 0.3 and v_pose < 0.01 and not v.ecrase and verticale > v.masse * GRAVITE_SURFACE and h_vol > h_pose + 10.0
	_resultat(ok, "De A à Z : châssis, fuselage, pièces, vol", "%.0f kg, %d pièces ; contrôle : %s ; posé 3 s : centre à %.2f m du sol, %.4f m/s ; vol vertical : %.0f kN vers le haut pour %.0f kN de poids ; 4 s à 60 %% des gaz : %.1f m, rotation %.1f°/s, écrasé %s" % [
		v.masse, p6.pieces.size(), "bloque" if cv.bloque() else "ne bloque pas", h_pose, v_pose, verticale / 1000.0, v.masse * GRAVITE_SURFACE / 1000.0,
		h_vol, incl, v.ecrase])
	# l'air freine le fuselage construit : même vaisseau sans sa coque → moins de traînée de côté
	var sans = Edition.new(ed5.donnees.duplicate(true), "")
	sans.supprimer(sans.armature(Armature.PANNEAU).map(func(e): return String(e["id"])))
	var ae_sans = Aerodynamique.new(sans.plan())
	var ae_avec = Aerodynamique.new(p6)
	var f_avec: Array = ae_avec.forces(Vector3(60.0, 0.0, 0.0), Vector3.ZERO, 1.225, 340.0, 0.0, 0.0)
	var f_sans: Array = ae_sans.forces(Vector3(60.0, 0.0, 0.0), Vector3.ZERO, 1.225, 340.0, 0.0, 0.0)
	_resultat((f_avec[0] as Vector3).x > 1.5 * (f_sans[0] as Vector3).x and (f_sans[0] as Vector3).x > 0.0,
		"De A à Z : l'air freine le fuselage", "vent de côté 60 m/s au sol : %.0f N avec la coque, %.0f N sans" % [(f_avec[0] as Vector3).x, (f_sans[0] as Vector3).x])
	_vider_dossier(DOSSIER_ESSAI)


# =====================================================================
# 09/12/2026 — ÉTAPE 9 : L'ÉLECTRONIQUE (boutons, leviers, voyants, fils ; capteurs reliés par un fil)
# =====================================================================
## Le chasseur avec un bouton poussoir, un interrupteur, un levier, deux voyants et un altimètre radar sous le
## ventre ; les fils : poussoir → propulseur du nez (haut), interrupteur → voyant vert, levier → propulseur de
## la queue (haut), alarme du radar → voyant rouge (en dessous de 50 m, réglage d'office du capteur) ; puis
## « Câbler d'office » : la batterie de bord donne le courant au poussoir, à l'interrupteur, au levier et au radar,
## et l'ordinateur de bord a un câble de données vers le radar. Renvoie [édition, ids].
static func _ed_electronique() -> Array:
	var ed = _ed_depart()
	var tableau := Vector3(0.0, 0.1, -1.2)
	var ids := {}
	ids["poussoir"] = String(ed.ajouter("bouton", {}, Transform3D(Basis.IDENTITY, tableau + Vector3(-0.15, 0, 0)), "Fuselage")[0])
	ids["inter"] = String(ed.ajouter("bouton", {"mode": "interrupteur"}, Transform3D(Basis.IDENTITY, tableau + Vector3(-0.08, 0, 0)), "Fuselage")[0])
	ids["levier"] = String(ed.ajouter("levier", {"course_s": 2.0}, Transform3D(Basis.IDENTITY, tableau + Vector3(0.0, 0, 0)), "Fuselage")[0])
	ids["vert"] = String(ed.ajouter("voyant", {"couleur": "vert"}, Transform3D(Basis.IDENTITY, tableau + Vector3(0.08, 0, 0)), "Fuselage")[0])
	ids["rouge"] = String(ed.ajouter("voyant", {"couleur": "rouge"}, Transform3D(Basis.IDENTITY, tableau + Vector3(0.15, 0, 0)), "Fuselage")[0])
	var b_radar := AtelierScript.orientation_pose("altimetre_radar", Vector3.DOWN, Vector3i.ZERO)
	ids["radar"] = String(ed.ajouter("altimetre_radar", {}, Transform3D(b_radar, Vector3(0.0, -0.75, 0.5)), "Fuselage")[0])
	ed.relier(ids["poussoir"], "rcs_nez_haut")
	ed.relier(ids["inter"], ids["vert"])
	ed.relier(ids["levier"], "rcs_queue_haut")
	ed.relier(ids["radar"], ids["rouge"])
	ids["tires"] = str(ed.cabler_d_office())
	return [ed, ids]


## Le fil entre ces deux éléments (dans un sens ou dans l'autre), ou {}.
static func _fil_entre(ed, a: String, b: String) -> Dictionary:
	for f in ed.fils():
		if (String(f["de"]) == a and String(f["vers"]) == b) or (String(f["de"]) == b and String(f["vers"]) == a):
			return f
	return {}


func _tests_electronique() -> void:
	var r := _ed_electronique()
	var ed = r[0]
	var ids: Dictionary = r[1]
	var p = ed.plan()
	# 1. le plan : valide, version 6 ; 4 fils tirés à la main + 5 d'office (batterie → poussoir, interrupteur,
	#    levier, radar ; ordinateur de bord → radar, données) ; chaque fil pèse son cuivre et sa gaine sur la
	#    longueur de son trajet ; bornes d'office ; touches d'office (pavé numérique)
	var masses_ok := true
	var masse_fils := 0.0
	var long_fils := 0.0
	var par_id := {}
	for q in p.pieces:
		par_id[String(q["id"])] = q
	for f in p.fils_lus:
		var q: Dictionary = par_id["circuits/" + String(f["id"])]
		var attendu: float = Plan.kg_par_m(float(f["section_mm2"])) * float(f["longueur"])
		masses_ok = masses_ok and absf(float(q["masse_kg"]) - attendu) < 1e-6 and float(f["longueur"]) >= (f["trajet"][0] as Vector3).distance_to(f["trajet"][-1]) - 1e-6
		masse_fils += float(q["masse_kg"])
		long_fils += float(f["longueur"])
	var f_pous := _fil_entre(ed, ids["poussoir"], "rcs_nez_haut")
	var f_bat := _fil_entre(ed, "batterie_bord", ids["poussoir"])
	var e_pous: Dictionary = ed.element(ids["poussoir"])
	var e_lev: Dictionary = ed.element(ids["levier"])
	var touches := [String(e_pous["reglages"]["touche"]), String(e_lev["reglages"]["touche_plus"]), String(e_lev["reglages"]["touche_moins"])]
	_resultat(p.valide() and Plan.VERSION == 6 and ids["tires"] == "5" and ed.fils().size() == 30 + 4 + 5 and masses_ok and masse_fils > 0.0
		and String(f_pous.get("borne_de", "")) == "sortie" and String(f_pous.get("borne_vers", "")) == "commande"
		and String(f_bat.get("borne_de", "")) == "plus" and String(f_bat.get("borne_vers", "")) == "entree" and float(f_bat.get("fusible_a", 0.0)) > 0.0
		and touches[0] == "p:%d" % KEY_KP_1 and touches[1] != "" and touches[2] != "" and touches[1] != touches[2],
		"Électronique : le plan (bornes, fils de cuivre, touches d'office)", "%d fils (%s tirés d'office), %s m, %s g ; poussoir %s → %s ; batterie %s → %s (fusible %s A) ; touches %s ; erreurs %s" % [
			ed.fils().size(), ids["tires"], snappedf(long_fils, 0.01), snappedf(masse_fils * 1000.0, 0.1), f_pous.get("borne_de"), f_pous.get("borne_vers"),
			f_bat.get("borne_de"), f_bat.get("borne_vers"), f_bat.get("fusible_a", 0), ", ".join(touches.map(func(c): return Commandes.nom_lisible(c))), p.erreurs])
	# 2. le seuil est un réglage du CAPTEUR (sa sortie alarme : radar en dessous de 50 m) ; voyant → voyant, ou
	#    ordinateur → voyant, est refusé
	var r_radar: Dictionary = ed.element(ids["radar"])["reglages"]
	var refus: String = ed.fil_possible(ids["vert"], ids["rouge"])
	_resultat(absf(float(r_radar.get("seuil", 0.0)) - 50.0) < 1e-6 and String(r_radar.get("alarme", "")) == "en_dessous"
		and refus != "" and ed.fil_possible("ordinateur_bord", ids["vert"]) != "",
		"Électronique : le seuil est réglé sur le capteur", "réglages du radar %s ; voyant → voyant : « %s »" % [r_radar, refus])

	# 3. dans la physique : en orbite, le poussoir fait passer le courant de la batterie (≈ 28 V) vers la commande
	#    du propulseur du nez : plein gaz (et lui seul : il est sorti du calcul des gaz) ; relâché, plus rien
	var v = VaisseauPhysique.new(p)
	v.gm = GRAVITE_SURFACE * RAYON_PLANETE * RAYON_PLANETE
	v.rayon_planete = RAYON_PLANETE
	v.placer_en_orbite(250000.0)
	var c = v.circuits
	var nez: Dictionary = {}
	var queue: Dictionary = {}
	for t in v.rcs:
		if String(t["id"]) == "rcs_nez_haut":
			nez = t
		if String(t["id"]) == "rcs_queue_haut":
			queue = t
	v.commander(0.0, 0.0, 0.0, 0.0)
	var repos: float = c.tension(ids["poussoir"], "sortie")
	c.appuyer(ids["poussoir"], true)
	var w0: Vector3 = v.omega
	v.pas(0.05)
	var pousse: float = float(nez["actuel"])
	var volts: float = c.tension("rcs_nez_haut", "commande")
	var tourne: float = (v.omega - w0).x
	c.appuyer(ids["poussoir"], false)
	v.pas(0.05)
	_resultat(c != null and bool(nez.get("circuit", false)) and bool(queue.get("circuit", false)) and pousse == 1.0 and absf(tourne) > 1e-5
		and float(nez["actuel"]) == 0.0 and volts > 26.0 and volts < 28.7 and repos < 0.01,
		"Électronique : le bouton fait passer le courant vers son propulseur", "relâché : %s V ; appuyé : %s V sur la commande, poussée %s (rotation %s rad/s en 0,05 s) ; relâché : %s" % [
			snappedf(repos, 0.01), snappedf(volts, 0.01), pousse, snappedf(tourne, 1e-6), nez["actuel"]])
	# 4. l'interrupteur bascule à chaque appui et allume le voyant vert (lampe 28 V : le courant du fil suit la loi
	#    d'Ohm, I = U ÷ 653 Ω) ; le levier, poussé 1 s (course 2 s), est à mi-course : son curseur donne environ la
	#    moitié de la tension, et la poussée suit cette tension ((U − 2 V) ÷ 22 V)
	var contact_vert: String = ids["vert"] + "/contact"
	c.appuyer(ids["inter"], true)
	v.pas(0.02)
	c.appuyer(ids["inter"], false)
	v.pas(0.02)
	var vert_1 := float(c.etats[contact_vert]["actuel"])
	var u_vert: float = c.tension(ids["vert"], "plus")
	var i_vert := 0.0
	for f in c.fils:
		if String(f["vers"]) == ids["vert"]:
			i_vert = float(f["courant"])
	c.appuyer(ids["inter"], true)
	v.pas(0.02)
	c.appuyer(ids["inter"], false)
	v.pas(0.02)
	var vert_2 := float(c.etats[contact_vert]["actuel"])
	c.pousser(ids["levier"], 1)
	for k in 50:
		v.pas(0.02)
	c.pousser(ids["levier"], 0)
	v.pas(0.02)
	var lev := float(queue["actuel"])
	var u_bat: float = float(c.batterie()["tension"])
	var u_cur: float = c.tension(ids["levier"], "curseur")
	var attendu_lev := clampf((u_cur - 2.0) / 22.0, 0.0, 1.0)
	_resultat(vert_1 > 0.95 and vert_2 < 0.01 and absf(i_vert - u_vert / 653.0) < 0.002 and absf(c.sortie(ids["levier"]) - 0.5) < 0.02
		and u_cur > 0.4 * u_bat and u_cur < 0.52 * u_bat and absf(lev - attendu_lev) < 0.01,
		"Électronique : interrupteur, voyant et levier (vraies tensions)", "voyant vert : %s (%s V, %s mA) puis %s ; levier à %s : curseur %s V sur %s V, poussée %s" % [
			snappedf(vert_1, 0.001), snappedf(u_vert, 0.01), snappedf(i_vert * 1000.0, 0.1), vert_2, snappedf(c.sortie(ids["levier"]), 0.001),
			snappedf(u_cur, 0.01), snappedf(u_bat, 0.01), snappedf(lev, 0.001)])
	# 5. un programme HELIOS-9 qui prend le même propulseur gagne sur le fil ; rendu, le fil reprend
	v.piloter_par_programme(["rcs_queue_haut"])
	v.helios_niveaux = {"rcs_queue_haut": 0.0}
	v.pas(0.02)
	var pris := float(queue["actuel"])
	v.piloter_par_programme([])
	v.pas(0.02)
	_resultat(pris == 0.0 and absf(float(queue["actuel"]) - lev) < 0.02,
		"Électronique : un programme HELIOS-9 passe avant les fils", "programme à 0 : %s ; rendu au fil : %s" % [pris, snappedf(float(queue["actuel"]), 0.001)])
	# 6. le radar (alimenté par la batterie) : en orbite il ne voit pas le sol (−1) : voyant rouge éteint ; posé au
	#    hangar, il est à moins de 50 m du sol : son alarme donne le courant, voyant rouge allumé ; « recommencer »
	#    remet tout à zéro
	var contact_rouge: String = ids["rouge"] + "/contact"
	var rouge_orbite := float(c.etats[contact_rouge]["actuel"])
	v.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	for k in 4:
		v.pas(0.02)
	var rouge_sol := float(c.etats[contact_rouge]["actuel"])
	var radar := float(c.valeurs_capteurs.get("radar1", -2.0))
	var radar_alim: bool = c.alimente(ids["radar"])
	v.placer_en_orbite(250000.0)
	_resultat(radar_alim and rouge_orbite == 0.0 and rouge_sol > 0.95 and radar > 0.3 and radar < 3.0 and c.sortie(ids["levier"]) == 0.0,
		"Électronique : l'alarme de l'altimètre radar allume le voyant rouge près du sol", "radar alimenté : %s ; en orbite : %s ; au sol (radar %s m) : %s ; recommencer : levier %s" % [
			radar_alim, rouge_orbite, radar, snappedf(rouge_sol, 0.001), c.sortie(ids["levier"])])
	# 7. sans courant, rien ne marche : le fil batterie → radar enlevé, le radar s'éteint (il ne mesure plus, son
	#    alarme ne donne rien) ; un fusible de 0,5 A sur le fil de l'interrupteur, et 15 voyants allumés ensemble
	#    (≈ 0,65 A) : il grille en un peu plus d'une seconde, et tout s'éteint
	var ed2 = Edition.new(ed.donnees.duplicate(true), "")
	ed2.delier([String(_fil_entre(ed2, "batterie_bord", ids["radar"])["id"])])
	var f_inter := _fil_entre(ed2, "batterie_bord", ids["inter"])
	ed2.regler_fil(String(f_inter["id"]), "fusible_a", 0.5)
	for k in 14:
		var vid := String(ed2.ajouter("voyant", {}, Transform3D(Basis.IDENTITY, Vector3(-0.3 + 0.04 * k, 0.15, -1.25)), "Fuselage")[0])
		ed2.relier(ids["inter"], vid)
	var v2 = VaisseauPhysique.new(ed2.plan())
	v2.gm = v.gm
	v2.rayon_planete = RAYON_PLANETE
	v2.poser_au_sol(Vector3.UP, Vector3.FORWARD, 2.0)
	var c2 = v2.circuits
	for k in 4:
		v2.pas(0.02)
	var radar_mort: bool = not c2.alimente(ids["radar"]) and not c2.valeurs_capteurs.has("radar1") and float(c2.etats[contact_rouge]["actuel"]) == 0.0
	c2.appuyer(ids["inter"], true)
	v2.pas(0.02)
	c2.appuyer(ids["inter"], false)
	v2.pas(0.02)
	var i_tous := 0.0
	for f in c2.fils:
		if String(f["id"]) == String(f_inter["id"]):
			i_tous = float(f["courant"])
	var vert_avant := float(c2.etats[contact_vert]["actuel"])
	var t_grille := 0.0
	while c2.fils_grilles().is_empty() and t_grille < 3.0:
		v2.pas(0.02)
		t_grille += 0.02
	v2.pas(0.02)
	_resultat(radar_mort and i_tous > 0.6 and i_tous < 0.7 and vert_avant > 0.9 and t_grille > 0.8 and t_grille < 2.5
		and c2.fils_grilles().size() == 1 and float(c2.etats[contact_vert]["actuel"]) == 0.0,
		"Électronique : sans courant rien ne marche ; un fusible grille", "radar sans fil de courant : éteint %s ; 15 voyants : %s A ; fusible 0,5 A grillé après %s s ; voyant vert ensuite : %s" % [
			radar_mort, snappedf(i_tous, 0.001), snappedf(t_grille, 0.01), c2.etats[contact_vert]["actuel"]])
	# 8. la fiche du capteur dit son alarme et son courant ; la page des circuits dit la batterie ; enlever le radar
	#    enlève ses trois fils (alarme, courant, données)
	var a = Analyse.new(p)
	var fiche: Dictionary = a.fiche_ajout(ids["radar"])
	var ligne_alarme := ""
	var ligne_courant := ""
	for l in fiche["lignes"]:
		if String(l[0]) == "Alarme":
			ligne_alarme = String(l[1])
		if String(l[0]) == "Courant":
			ligne_courant = String(l[1])
	var page: Dictionary = a.fiche_circuits()
	var ligne_bat := ""
	for l in page["lignes"]:
		if String(l[0]) == "Batterie":
			ligne_bat = String(l[1])
	var avant: int = ed.fils().size()
	ed.supprimer([ids["radar"]])
	_resultat(ligne_alarme.begins_with("radar1 en dessous de 50 m") and ligne_courant.contains("il mesure") and ligne_bat.contains(" V")
		and ed.fils().size() == avant - 3,
		"Électronique : fiches, et enlever un capteur enlève ses fils", "« %s » ; « %s » ; batterie « %s » ; fils %d → %d" % [ligne_alarme, ligne_courant, ligne_bat, avant, ed.fils().size()])


## L'atelier ouvre le vaisseau avec son électronique (fiches, outil fil, réglage du seuil), puis le jeu : la
## touche du poussoir fait pousser, la lampe du voyant suit, la ligne CIRCUITS du tableau.
# =====================================================================
# 09/12/2026 — CHAQUE APPAREIL : SON MODÈLE, SA TAILLE (ET CE QU'ELLE CHANGE), SES PRISES
# =====================================================================
func _tests_appareils() -> void:
	# 1. chaque appareil a ses prises (rouges : courant ; bleues : données) et un dessin à lui
	var modeles := ["ordinateur", "batterie", "bouton", "levier", "voyant", "propulseur"] + Capteurs.TYPES.keys()
	var manque := []
	var dessins := {}
	for m in modeles:
		var pr: Array = Pieces.prises(m, {})
		if pr.is_empty():
			manque.append(m)
		dessins[m] = Pieces.dessin(m, {}).size()
	var p_ordi: Array = Pieces.prises("ordinateur", {})
	var bleues := p_ordi.filter(func(x): return x["genre"] == "donnees").size()
	var rouges := p_ordi.filter(func(x): return x["genre"] == "courant").size()
	var p_radar: Array = Pieces.prises("altimetre_radar", {})
	var ok := manque.is_empty() and bleues == Pieces.ports_ordinateur(12.0) and bleues == 7 and rouges == 1 \
		and p_radar.filter(func(x): return x["genre"] == "donnees").size() == 1 and p_radar.size() == 4 \
		and dessins.values().all(func(n): return n >= 5)
	_resultat(ok, "Appareils : prises rouges (courant) et bleues (données), dessin à chacun",
		"sans prise : %s ; ordinateur 12 kg : %d rouge, %d bleues ; radar : %d prises ; formes dessinées : %s" % [manque, rouges, bleues, p_radar.size(), dessins])
	# 2. les fils partent des prises : premier point = la prise, puis 3 cm tout droit hors de la prise
	var r := _ed_electronique()
	var ed = r[0]
	var ids: Dictionary = r[1]
	var p = ed.plan()
	var f_bat := _fil_entre(ed, "batterie_bord", ids["poussoir"])
	var trajet: Array = []
	for f in p.fils_lus:
		if String(f["id"]) == String(f_bat["id"]):
			trajet = f["trajet"]
	var prise: Dictionary = p._prise("batterie_bord", "plus")
	var bus_ok := true
	var ports_vus := {}
	for f in p.fils_lus:
		if String(f.get("borne_de", "")) == "bus" and String(f["de"]) == "ordinateur_bord":
			ports_vus[Analyse.vecteur_txt(f["trajet"][0])] = true
	ok = trajet.size() >= 3 and not prise.is_empty() and (trajet[0] as Vector3).distance_to(prise["pos"]) < 1e-4 \
		and absf((trajet[1] as Vector3).distance_to(trajet[0]) - Plan.SORTIE_PRISE) < 1e-4 \
		and ((trajet[1] as Vector3) - (trajet[0] as Vector3)).normalized().dot(prise["dir"]) > 0.99
	_resultat(ok, "Appareils : un fil part de sa prise", "fil batterie → poussoir : départ à %s de la prise, sort de %s cm tout droit ; câbles de données de l'ordinateur sur %d ports différents" % [
		Analyse.longueur_txt((trajet[0] as Vector3).distance_to(prise["pos"])) if not trajet.is_empty() and not prise.is_empty() else "?",
		Analyse.nombre(Plan.SORTIE_PRISE * 100.0, 0), ports_vus.size()])
	# 3. la taille change la masse ET ce que l'appareil fait
	var contact := func(m: String, reg: Dictionary) -> Dictionary:
		for q in Pieces.pieces(m, reg):
			if String(q.get("id", "")) == "contact":
				return q
		return {}
	var b_1: Dictionary = contact.call("bouton", {})
	var b_2: Dictionary = contact.call("bouton", {"taille": 2.0})
	var v_1: Dictionary = contact.call("voyant", {})
	var v_2: Dictionary = contact.call("voyant", {"taille": 2.0})
	var l_2: Dictionary = contact.call("levier", {"taille": 2.0})
	var o_40: Dictionary = contact.call("ordinateur", {"masse_kg": 40.0})
	var m1: float = Pieces.masse("bouton", {})
	var m2: float = Pieces.masse("bouton", {"taille": 2.0})
	var k16: float = Capteurs.qualite("altimetre_radar", 16.0)
	ok = absf(m2 / m1 - 8.0) < 0.05 and absf(float(b_2["calibre_a"]) - 4.0 * float(b_1["calibre_a"])) < 0.02 \
		and absf(float(v_2["puissance_w"]) - 4.0 * float(v_1["puissance_w"])) < 0.01 and float(l_2["r_potentiometre"]) < 5000.0 \
		and int(o_40["ports"]) == 16 and absf(Capteurs.portee_radar(k16) - 3000.0) < 1.0
	_resultat(ok, "Appareils : la taille change la masse et ce qu'ils font",
		"bouton ×2 : %s → %s kg, contact %s → %s A ; voyant ×2 : %s → %s W ; levier ×2 : %s Ω ; ordinateur 40 kg : %d ports ; radar 16 kg : portée %s m" % [
			Analyse.nombre(m1, 3), Analyse.nombre(m2, 3), b_1["calibre_a"], b_2["calibre_a"], v_1["puissance_w"], v_2["puissance_w"],
			l_2["r_potentiometre"], int(o_40["ports"]), Capteurs.portee_radar(k16)])
	# 3 b. les propulseurs : 5 modèles (ionique, fusée, levage, orientation, micro), chacun ses prises et sa poussée ;
	#      les 29 propulseurs et moteurs du chasseur d'origine ont aussi leurs prises (un fil part de là)
	var props := {}
	for m in ["moteur_ionique", "moteur_fusee", "moteur_levage", "propulseur", "micro_propulseur", "moteur_orientable", "levage_escamotable"]:
		var pou := 0.0
		for q in Pieces.pieces(m, {}):
			pou += float(q.get("poussee_n", 0.0))
		props[m] = [Pieces.prises(m, {}).size(), pou / 1000.0, Pieces.masse(m, {})]
	var chasseur_prises := 0
	var p0 = Plan.par_defaut()
	for q in p0.pieces:
		if Pieces.prises_brutes(q).size() == 2:
			chasseur_prises += 1
	var p_rcs: Dictionary = p._prise("rcs_nez_haut", "commande")
	var f_rcs := _fil_entre(ed, ids["poussoir"], "rcs_nez_haut")
	var depart_rcs := Vector3.INF
	for f in p.fils_lus:
		if String(f["id"]) == String(f_rcs.get("id", "")):
			depart_rcs = f["trajet"][-1] if String(f["vers"]) == "rcs_nez_haut" else f["trajet"][0]
	ok = props.values().all(func(x): return x[0] == 2 and x[1] > 0.0) and absf(float(props["moteur_fusee"][1]) - 300.0) < 0.01 \
		and float(props["moteur_fusee"][2]) < float(props["moteur_ionique"][2]) and chasseur_prises == 29 \
		and not p_rcs.is_empty() and depart_rcs.distance_to(p_rcs["pos"]) < 1e-4 \
		and Pieces.PROPOSITIONS.filter(func(x): return x[0] in ["Moteurs", "Petits propulseurs"]).size() >= 11
	_resultat(ok, "Appareils : les propulseurs (7 modèles) et ceux du chasseur ont leurs prises",
		"prises, kN, kg : %s ; prises sur les propulseurs du chasseur : %d / 29 ; fil poussoir → propulseur du nez arrivé à sa prise : %s" % [
			props, chasseur_prises, not p_rcs.is_empty() and depart_rcs.distance_to(p_rcs["pos"]) < 1e-4])
	# 3 c. la tuyère orientable tourne vers le bas en vol vertical (poussée vers le haut) ; le moteur de levage
	#      escamotable descend de sa course et ne pousse que sorti
	var ed5 = _ed_depart()
	var id_or := String(ed5.ajouter("moteur_orientable", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 2.0)), "Fuselage")[0])
	var id_le := String(ed5.ajouter("levage_escamotable", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.3, -1.0)), "Fuselage")[0])
	var v5 = VaisseauPhysique.new(ed5.plan())
	var trouve := func(debut: String) -> Dictionary:
		for t in v5.moteurs:
			if String(t["id"]).begins_with(debut):
				return t
		return {}
	var t_or: Dictionary = trouve.call(id_or)
	var t_le: Dictionary = trouve.call(id_le)
	var dir_avant: Vector3 = t_or.get("direction", Vector3.ZERO)
	var y_rentre := float((t_le.get("position", Vector3.ZERO) as Vector3).y)
	var max_rentre := float(t_le.get("poussee_max", -1.0))
	v5.regler_commande("vertical", 1.0)
	v5._placer_propulseurs()
	var dir_vert: Vector3 = t_or.get("direction", Vector3.ZERO)
	var y_sorti := float((t_le.get("position", Vector3.ZERO) as Vector3).y)
	var max_sorti := float(t_le.get("poussee_max", -1.0))
	ok = not t_or.is_empty() and not t_le.is_empty() and dir_avant.dot(Vector3.FORWARD) > 0.99 and dir_vert.dot(Vector3.UP) > 0.99 \
		and absf((y_rentre - y_sorti) - 0.32) < 0.005 and max_rentre == 0.0 and absf(max_sorti - 37500.0) < 1.0
	_resultat(ok, "Appareils : tuyère orientable et moteur de levage escamotable",
		"tuyère : poussée %s en vol normal, %s en vol vertical ; levage : descend de %s m, pousse %s N rentré et %s N sorti" % [
			Analyse.vecteur_txt(dir_avant), Analyse.vecteur_txt(dir_vert), Analyse.nombre(y_rentre - y_sorti, 2), max_rentre, max_sorti])
	# 3 d. la jambe de train a ses prises et son contacteur : HELIOS-9 lit train1 (0 rentré, 1 sorti) et sa borne
	#      alarme allume un voyant vert quand elle est sortie ; câblée d'office comme un capteur
	var ed6 = _ed_depart()
	var id_j := String(ed6.ajouter("jambe_train", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.4, 1.5)), "Fuselage")[0])
	var id_vj := String(ed6.ajouter("voyant", {"couleur": "vert"}, Transform3D(Basis.IDENTITY, Vector3(0.1, 0.1, -1.2)), "Fuselage")[0])
	ed6.relier(id_j, id_vj)
	ed6.cabler_d_office()
	var v6 = VaisseauPhysique.new(ed6.plan())
	var c6 = v6.circuits
	var prises_j: Array = Pieces.prises("jambe_train", {})
	var cap6 = Capteurs.new(ed6.plan().pieces)
	v6.regler_commande("train", 1.0)
	c6.pas(0.05, v6)
	var lu_sorti: Dictionary = cap6.lire(v6, 0.0, false)
	var vert_sorti: float = c6.tension(id_vj, "plus")
	v6.regler_commande("train", 0.0)
	var lu_rentre: Dictionary = cap6.lire(v6, 0.0, false)
	c6.pas(0.05, v6)
	var vert_rentre: float = c6.tension(id_vj, "plus")
	var nom_j := ""
	for c in cap6.liste:
		if String(c["id"]) == id_j:
			nom_j = String(c["canaux"][0]["hel"])
	var vu_par_ordi: bool = c6.reseau_de("ordinateur_bord")["capteurs"].has(id_j)
	ok = prises_j.size() == 4 and nom_j == "train1" and float(lu_sorti.get(nom_j, -9.0)) == 1.0 and float(lu_rentre.get(nom_j, -9.0)) == 0.0 \
		and c6.alimente(id_j) and vu_par_ordi and vert_sorti > 20.0 and vert_rentre < 1.0
	_resultat(ok, "Appareils : la jambe de train a ses prises, HELIOS-9 lit sa position, voyant « train sorti »",
		"%d prises ; nom %s : sorti %s, rentré %s ; alimentée %s ; câble de données vers l'ordinateur %s ; voyant vert %s V sorti, %s V rentré" % [
			prises_j.size(), nom_j, lu_sorti.get(nom_j), lu_rentre.get(nom_j), c6.alimente(id_j), vu_par_ordi,
			Analyse.nombre(vert_sorti, 1), Analyse.nombre(vert_rentre, 1)])
	# 4. un bouton trop petit pour ce qu'il allume : le contrôle avant le vol le dit, et en vol il brûle (ses voyants
	#    s'éteignent et ne se rallument plus)
	var ed3 = Edition.new(ed.donnees.duplicate(true), "")
	ed3.regler(ids["inter"], "taille", 0.5)
	ed3.regler_fil(String(_fil_entre(ed3, "batterie_bord", ids["inter"])["id"]), "fusible_a", 20.0)
	ed3.regler_fil(String(_fil_entre(ed3, "batterie_bord", ids["inter"])["id"]), "section_mm2", 2.5)
	for k in 14:
		var vid := String(ed3.ajouter("voyant", {"taille": 3.0}, Transform3D(Basis.IDENTITY, Vector3(-0.3 + 0.04 * k, 0.15, -1.25)), "Fuselage")[0])
		ed3.relier(ids["inter"], vid)
	var ctl = ControleVol.new(ed3.plan())
	var avert: bool = ctl.elements.any(func(e): return String(e["titre"]).ends_with("trop petit") and e["niveau"] == ControleVol.AVERTIT)
	var v3 = VaisseauPhysique.new(ed3.plan())
	var c3 = v3.circuits
	c3.appuyer(ids["inter"], true)
	c3.pas(0.02, null)
	var brule: bool = bool(c3.composants[ids["inter"]].get("brule", false))
	c3.appuyer(ids["inter"], false)
	c3.appuyer(ids["inter"], true)
	c3.pas(0.02, null)
	var vert_apres: float = c3.tension(ids["vert"], "plus")
	_resultat(avert and brule and vert_apres < 0.1, "Appareils : un bouton trop petit brûle",
		"bouton taille 0,5 (%s A) pour 15 gros voyants : contrôle avant le vol « trop petit » %s ; brûlé %s ; voyant ensuite %s V" % [
			c3.composants[ids["inter"]]["calibre_a"], avert, brule, Analyse.nombre(vert_apres, 2)])


func _tests_ecran_electronique() -> void:
	_vider_dossier(DOSSIER_ESSAI)
	var r := _ed_electronique()
	var ed = r[0]
	var ids: Dictionary = r[1]
	ed.donnees["nom"] = "Essai électronique"
	ed.enregistrer(DOSSIER_ESSAI)
	Engine.set_meta("partie", {"plan": ed.chemin, "depart": "", "plan_lu": true})
	var at = (load(SCENE_ATELIER) as PackedScene).instantiate()
	at.dossier_vaisseaux = DOSSIER_ESSAI
	add_child(at)
	await _attendre_atelier()
	# 1. la fiche du poussoir : sa touche, « Tirer un fil », sa ligne de fil ; la fiche du radar : la condition
	at.choisir("ajout", ids["poussoir"])
	await _attendre_atelier()
	var textes: Array = at.fiche_outils.find_children("*", "Button", true, false).map(func(b): return (b as Button).text)
	var tirer: bool = textes.any(func(t): return String(t).begins_with("Tirer un fil"))
	var pave: bool = textes.any(func(t): return String(t).begins_with("Pavé 1"))
	at.choisir("ajout", ids["radar"])
	await _attendre_atelier()
	var options: Array = at.fiche_outils.find_children("*", "OptionButton", true, false)
	var spins: Array = at.fiche_outils.find_children("*", "SpinBox", true, false)
	var seuil_vu := false
	for s in spins:
		seuil_vu = seuil_vu or absf((s as SpinBox).value - 50.0) < 1e-6
	_resultat(tirer and pave and options.size() >= 1 and seuil_vu,
		"Écran (étape 9) : fiches du bouton et du capteur", "Tirer un fil : %s ; touche Pavé 1 : %s ; menus de la condition : %d ; seuil 50 : %s" % [tirer, pave, options.size(), seuil_vu])
	# 2. changer le seuil du capteur (son alarme « en dessous de 20 m ») ; l'outil fil : commencer, viser
	at.edition.regler(ids["radar"], "seuil", 20.0)
	await _attendre_atelier()
	var seuil_20 := float(at.edition.element(ids["radar"])["reglages"]["seuil"])
	at.choisir("ajout", ids["poussoir"])
	await _attendre_atelier()
	at.commencer_fil(ids["poussoir"])
	await _attendre_atelier()
	var points: int = at._cibles_visuel.get_child_count()
	at.finir_fil()
	var fils_vus: int = at._fils_visuel.get_child_count()
	var nb_fils: int = at.plan.fils_lus.size()
	_resultat(absf(seuil_20 - 20.0) < 1e-6 and points >= 10 and fils_vus >= nb_fils,
		"Écran (étape 9) : régler le seuil, l'outil « Tirer un fil »", "seuil %s ; %d points bleus ; %d traits pour %d fils" % [seuil_20, points, fils_vus, nb_fils])
	at.edition.enregistrer(DOSSIER_ESSAI)
	var chemin: String = at.edition.chemin
	at.queue_free()
	await get_tree().process_frame
	# 3. le jeu, posé devant le hangar : la touche du poussoir (pavé 1) fait pousser le propulseur du nez, la
	#    lampe du voyant rouge est allumée (radar à moins de 20 m du sol), la ligne CIRCUITS le dit
	Engine.set_meta("partie", {"plan": chemin, "depart": Partie.DEPART_HANGAR, "plan_lu": true})
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	for k in 12:
		await get_tree().physics_frame
	var nez: Dictionary = {}
	for t in jeu.vaisseau.rcs:
		if String(t["id"]) == "rcs_nez_haut":
			nez = t
	var appui := InputEventKey.new()
	appui.physical_keycode = KEY_KP_1
	appui.pressed = true
	Input.parse_input_event(appui)
	# l'appui n'est lu qu'à l'image suivante : si la machine rame (1er lancement, dessins à préparer), plusieurs pas
	# de physique passent avant ; on attend donc qu'il soit lu (au plus 60 pas), au lieu de 3 pas fixes
	for k in 60:
		await get_tree().physics_frame
		if k >= 2 and float(nez.get("actuel", -1.0)) == 1.0:
			break
	var pousse: float = float(nez.get("actuel", -1.0))
	var ligne: String = jeu.ligne_circuits()
	var lampes := 0
	for l in jeu.lueurs:
		if l[2] is Dictionary and (l[2] as Dictionary).has("poussee_max") and not (l[2] as Dictionary).has("id"):
			lampes += 1
	var aide_ok: bool = jeu.aide_circuits().contains("Pavé 1")
	appui = appui.duplicate()
	appui.pressed = false
	Input.parse_input_event(appui)
	for k in 60:
		await get_tree().physics_frame
		if k >= 2 and float(nez.get("actuel", -1.0)) == 0.0:
			break
	var relache: float = float(nez.get("actuel", -1.0))
	_resultat(jeu.touches_circuits.size() == 4 and pousse == 1.0 and relache == 0.0 and ligne.contains("MARCHE") and ligne.contains("ALLUMÉ")
		and lampes >= 5 and aide_ok,
		"Jeu (étape 9) : touches, lampes, ligne CIRCUITS", "%d touches ; pavé 1 : poussée %s puis %s ; %d lampes ; « %s »" % [jeu.touches_circuits.size(), pousse, relache, lampes, ligne])
	jeu.queue_free()
	for k in 3:
		await get_tree().process_frame


# =====================================================================
# 11/12/2026 : les COCKPITS (scripts/atelier/cockpits.gd) : formes, tailles, cockpit sur mesure
# =====================================================================
func _tests_cockpits() -> void:
	# 1. le poste du pilote (siège, manche, écrans… : tout cockpit.glb sauf l'ancienne verrière) tient dans
	#    chaque cockpit : les modèles tout faits, et chaque forme au plus petit et au plus grand
	var glb := (load("res://modeles/vaisseau/cockpit.glb") as PackedScene).instantiate()
	var pts := []
	for mi in glb.find_children("*", "MeshInstance3D", true, false):
		if Cockpits.MAILLAGES_CACHES.has(String(mi.name)) or (mi as MeshInstance3D).mesh == null:
			continue
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != glb:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var m: Mesh = (mi as MeshInstance3D).mesh
		for si in m.get_surface_count():
			for q in m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				pts.append(t * q)
	glb.free()
	var essais := Cockpits.MODELES.map(func(x): return x["reglages"])
	for f in Cockpits.ORDRE_FORMES:
		essais.append({"forme": f, "longueur": Cockpits.LIMITES["longueur"][0], "largeur": Cockpits.LIMITES["largeur"][0], "hauteur": Cockpits.LIMITES["hauteur"][0]})
		essais.append({"forme": f, "longueur": Cockpits.LIMITES["longueur"][1], "largeur": Cockpits.LIMITES["largeur"][1], "hauteur": Cockpits.LIMITES["hauteur"][1], "arceaux": 6})
	var dehors := []
	for r in essais:
		var g := Cockpits._gabarit(Cockpits.reglages_complets(r))
		var nb := 0
		for q in pts:
			if not Cockpits._dedans(g, q):
				nb += 1
		if nb > 0:
			dehors.append("%s %.1f m : %d" % [r["forme"], float(r["longueur"]), nb])
	_resultat(pts.size() > 5000 and dehors.is_empty(), "Cockpits : le pilote tient dedans",
		"%d points du poste du pilote, %d cockpits essayés (5 formes, petits et grands) ; dépassent : %s" % [pts.size(), essais.size(), dehors])
	# 2. sur le Sterne : chaque cockpit tout fait est prêt à voler (rien ne bloque, aucun avertissement),
	#    la cabine tient la pression, la masse et l'air de la cabine suivent la taille
	var p = Plan.new()
	p.charger("res://vaisseaux/sterne.plan.json")
	var ed = Edition.new(p.donnees.duplicate(true), "")
	var depart := JSON.stringify(ed.donnees)
	var m0: float = Analyse.new(ed.plan()).v.masse
	var fautes := []
	var masses := []
	var volumes := []
	for mc in Cockpits.MODELES:
		ed.changer_cockpit(mc["reglages"])
		var pl = ed.plan()
		var cv = ControleVol.new(pl)
		var vie := VieABord.analyser(pl)
		var ids := {}
		for q in pl.pieces:
			ids[String(q["id"])] = true
		# (les deux cabines, hautes et larges, sont faites pour de plus gros vaisseaux : sur le Sterne, le
		#  contrôle doit dire qu'il part en travers à grande vitesse ; les autres : aucun avertissement)
		var avis: Array = cv.a_montrer().map(func(e): return String(e["titre"]))
		var grand: bool = String(mc["reglages"]["forme"]) == "cabine"
		var avis_ok: bool = avis.size() == 1 and avis[0].begins_with("Il part en travers") if grand else avis.is_empty()
		var bons: bool = pl.valide() and not cv.bloque() and avis_ok and bool(vie["a_cabine"]) \
			and float(vie["pire_marge"]) > 2.0 and ids.has("Cockpit_vitrage") and ids.has("Cockpit_coque") and ids.has("Cockpit_arceaux") \
			and not ids.has("Cockpit_verriere") and not ids.has("Verriere") and ids.has("Cockpit_interieur")
		if not bons:
			fautes.append("%s (%s, %s)" % [mc["id"], pl.erreurs.slice(0, 1), cv.a_montrer().map(func(e): return e["titre"])])
		masses.append(roundi(Analyse.new(pl).v.masse - m0))
		volumes.append(snappedf(float(ed.donnees["vie"]["cabine"]["volume_m3"]), 0.1))
	_resultat(fautes.is_empty() and masses[0] < masses[-1] and volumes[0] < volumes[-1], "Cockpits : le Sterne avec chacun",
		"%d cockpits ; masse en plus (kg) %s ; air de la cabine (m³) %s ; à revoir : %s" % [Cockpits.MODELES.size(), masses, volumes, fautes])
	# 3. revenir au cockpit d'origine : les mêmes pièces, la même cabine ; Ctrl + Z jusqu'au début : le plan exact
	ed.changer_cockpit(null)
	var d0 = JSON.parse_string(depart)
	var tri := func(d): var l: Array = (d["pieces"] as Array).map(func(x): return JSON.stringify(x)); l.sort(); return l
	var memes: bool = tri.call(JSON.parse_string(JSON.stringify(ed.donnees))) == tri.call(d0) and JSON.stringify(ed.donnees["vie"]) == JSON.stringify(d0["vie"]) and not ed.donnees.has("cockpit")
	for i in Cockpits.MODELES.size() + 1:
		ed.annuler()
	_resultat(memes and JSON.stringify(ed.donnees) == depart, "Cockpits : retour au cockpit d'origine",
		"mêmes pièces et même cabine : %s ; Ctrl + Z jusqu'au début : plan identique %s" % [memes, JSON.stringify(ed.donnees) == depart])
	# 4. un cockpit sur mesure : réglages tenus dans leurs limites, la verrière monte pour la tête du pilote ;
	#    il est dessiné (verrière transparente, coque peinte comme le fuselage)
	var r := Cockpits.reglages_complets({"forme": "facettes", "longueur": 99.0, "largeur": 0.5, "hauteur": 0.1, "arceaux": 40, "matiere": "plomb"})
	var tenu: bool = r["longueur"] == Cockpits.LIMITES["longueur"][1] and r["largeur"] == Cockpits.LIMITES["largeur"][0] \
		and float(r["hauteur"]) >= Cockpits.LIMITES["hauteur"][0] and r["arceaux"] == Cockpits.LIMITES["arceaux"][1] and r["matiere"] == "aluminium_lithium"
	ed.changer_cockpit(r)
	ed.peindre(Color(0.68, 0.08, 0.07))
	var vitre := false
	var peinte := false
	for el in DessinVaisseau.elements(ed.plan()):
		if String(el["id"]) == "Cockpit_vitrage":
			vitre = el["formes"].all(func(f): return bool(f["vitre"]))
		elif String(el["id"]) == "Cockpit_coque":
			peinte = (el["formes"][0]["couleur"] as Color).is_equal_approx(Color(0.68, 0.08, 0.07))
	_resultat(tenu and vitre and peinte, "Cockpits : cockpit sur mesure",
		"réglages hors limites ramenés dedans %s (%s) ; verrière transparente %s ; coque peinte %s" % [tenu, r, vitre, peinte])
	# 5. le modèle du poste : l'ancienne verrière cachée avec un cockpit fabriqué, remise sans
	var ck := (load("res://modeles/vaisseau/cockpit.glb") as PackedScene).instantiate()
	Cockpits.adapter_modele(ck, {"cockpit": Cockpits.DEFAUT})
	var cachees: bool = Cockpits.MAILLAGES_CACHES.all(func(nm): return (ck.find_child(nm, true, false) as MeshInstance3D).mesh == null)
	Cockpits.adapter_modele(ck, {})
	var remises: bool = Cockpits.MAILLAGES_CACHES.all(func(nm): return (ck.find_child(nm, true, false) as MeshInstance3D).mesh != null)
	ck.free()
	_resultat(cachees and remises, "Cockpits : l'ancienne verrière", "cachée avec un cockpit fabriqué %s, remise sans %s" % [cachees, remises])


# =====================================================================
# 10/12/2026 : le « Sterne » (vaisseau fait de A à Z, outils/construire_sterne.gd) et la PEINTURE
# =====================================================================
func _tests_sterne_et_peinture() -> void:
	# 1. le Sterne : un vaisseau du jeu, prêt à voler, qui ne fait que des pièces de l'atelier
	var p = Plan.new()
	var lu: bool = p.charger("res://vaisseaux/sterne.plan.json")
	var cv = ControleVol.new(p)
	var a = Analyse.new(p)
	var dans_liste := Partie.plans_disponibles().any(func(x): return String(x if x is String else x.get("chemin", "")).ends_with("sterne.plan.json"))
	var ok: bool = lu and p.valide() and not cv.bloque() and cv.nombre_de(ControleVol.AVERTIT) == 0 and dans_liste
	_resultat(ok, "Sterne : prêt à voler", "lu %s, valide %s, %d blocage(s), %d avertissement(s), dans la liste des vaisseaux : %s ; masse %.0f kg" % [
		lu, p.valide(), cv.nombre_de(ControleVol.BLOQUE), cv.nombre_de(ControleVol.AVERTIT), dans_liste, a.v.masse])
	# 2. la peinture : les panneaux du fuselage prennent sa couleur, pas les vitres ni la céramique du culot
	var peinture = DessinVaisseau.couleur_peinture(p.donnees)
	var peints := 0
	var pas_peints := 0
	var fautes := 0
	for el in DessinVaisseau.elements(p):
		var e: Dictionary = p.donnees["pieces"].filter(func(x): return x is Dictionary and String(x.get("id", "")) == String(el["id"])).front() \
			if el.get("armature", false) else {}
		if e.is_empty() or String(e.get("modele", "")) != Armature.PANNEAU:
			continue
		var mat := String(e["reglages"].get("matiere", ""))
		var c: Color = el["formes"][0]["couleur"]
		if DessinVaisseau.MATIERES_PAS_PEINTES.has(mat):
			pas_peints += 1
			if c.is_equal_approx(peinture):
				fautes += 1
		else:
			peints += 1
			if not c.is_equal_approx(peinture):
				fautes += 1
	_resultat(peinture != null and peints > 20 and pas_peints >= 6 and fautes == 0, "Peinture : seulement le fuselage",
		"%d panneaux peints, %d gardent leur couleur (céramique, vitres), %d erreur(s)" % [peints, pas_peints, fautes])
	# 3. peindre, repeindre, enlever : une seule clé du plan, Ctrl + Z ; la masse et l'air ne changent pas
	var ed = Edition.new(p.donnees.duplicate(true), "")
	var m0: float = Analyse.new(ed.plan()).v.masse
	ed.peindre(Color(0.68, 0.08, 0.07))
	var rouge = DessinVaisseau.couleur_peinture(ed.donnees)
	ed.peindre(null)
	var sans = DessinVaisseau.couleur_peinture(ed.donnees)
	ed.annuler()
	var revenu = DessinVaisseau.couleur_peinture(ed.donnees)
	var m1: float = Analyse.new(ed.plan()).v.masse
	ok = rouge != null and (rouge as Color).is_equal_approx(Color(0.68, 0.08, 0.07)) and sans == null and revenu != null and is_equal_approx(m0, m1)
	_resultat(ok, "Peinture : peindre, enlever, annuler", "rouge %s → sans %s → Ctrl + Z %s ; masse %.1f → %.1f kg" % [rouge, sans, revenu, m0, m1])
	# 4. les couleurs toutes prêtes de l'atelier restent de vraies couleurs (entre le charbon et la neige)
	var hors := []
	var At = load("res://scripts/atelier/atelier.gd")
	for c in At.COULEURS_PEINTURE:
		var l := (c[1] as Color).srgb_to_linear()
		var y := 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
		if y < ControleVol.ALBEDO_MIN or y > ControleVol.ALBEDO_MAX:
			hors.append(c[0])
	_resultat(hors.is_empty(), "Peinture : couleurs réalistes", "%d couleurs ; trop sombres ou trop claires : %s" % [At.COULEURS_PEINTURE.size(), hors])
	# 5. câblage d'office d'un vaisseau neuf : la batterie et l'ordinateur sont fixés au fond du cockpit
	var bat: Dictionary = p.donnees["pieces"].filter(func(x): return x is Dictionary and String(x.get("id", "")) == "batterie_bord").front()
	_resultat(String(bat.get("fixe_a", "")) == "Cockpit_interieur", "Câblage d'office d'un vaisseau neuf",
		"batterie de bord fixée à « %s »" % bat.get("fixe_a", ""))


# =====================================================================
# (12/12/2026) LES MOTEURS DU CHASSEUR DANS LE CATALOGUE
# =====================================================================
func _tests_moteurs_chasseur() -> void:
	# 1. dessinés avec les triangles du modèle du chasseur, au catalogue, poids et poussée du chasseur
	var noms := []
	for q in Pieces.PROPOSITIONS:
		noms.append(String(q[2]))
	var d_ent: Array = Pieces.dessin("moteur_aile_chasseur", {})
	var d_demi: Array = Pieces.dessin("moteur_aile_chasseur", {"forme": "demi"})
	var d_cen: Array = Pieces.dessin("moteur_central_chasseur", {})
	var tri := func(d: Array) -> int:
		var n := 0
		for f in d:
			if String(f["forme"]) == "maillage" and String(f["role"]) == "":
				n += DessinVaisseau.triangles_de(f)
		return n
	var m_ent := Pieces.masse("moteur_aile_chasseur", {})
	var m_demi := Pieces.masse("moteur_aile_chasseur", {"forme": "demi"})
	var pouss := func(modele: String, r: Dictionary) -> float:
		for p in Pieces.pieces(modele, r):
			if String(p["type"]) == "moteur":
				return float(p["poussee_n"])
		return 0.0
	var b_ent := Pieces.boite("moteur_aile_chasseur", {})
	var mesh: Mesh = DessinVaisseau.maillage_forme(d_ent[0])
	var ok: bool = noms.has("moteur_aile_chasseur") and noms.has("moteur_central_chasseur") \
		and tri.call(d_ent) > 400 and tri.call(d_demi) * 2 == tri.call(d_ent) and tri.call(d_cen) > 400 \
		and absf(m_ent - 380.0) < 1.0 and absf(m_demi - 190.0) < 1.0 \
		and pouss.call("moteur_aile_chasseur", {}) == 200000.0 and pouss.call("moteur_aile_chasseur", {"forme": "demi"}) == 100000.0 \
		and absf(b_ent.size.x - 1.29) < 0.02 and absf(b_ent.size.z - 3.21) < 0.03 and mesh.get_surface_count() == 1
	var b_mat := Pieces.boite("moteur_aile_chasseur", {"forme": "sur_mat"})
	ok = ok and noms.size() > 0 and b_mat.position.y < b_ent.position.y - 0.3 and Pieces.masse("moteur_aile_chasseur", {"forme": "sur_mat"}) > m_ent \
		and pouss.call("moteur_aile_chasseur", {"forme": "sur_mat"}) == 200000.0
	_resultat(ok, "Moteurs du chasseur : au catalogue, dessinés comme sur lui", "moteur d'aile %d triangles (demi %d), central %d ; %.0f kg (demi %.0f kg) ; boîte %s m" % [
		tri.call(d_ent), tri.call(d_demi), tri.call(d_cen), m_ent, m_demi, b_ent.size.snappedf(0.01)])
	# 2. le moteur central posé : sa tuyère (3 anneaux portés l'un par l'autre) tourne vers le bas en vol
	#    vertical, la poussée va alors vers le haut ; deux demi-moteurs font un moteur rond
	var ed = _ed_vide()
	ed.ajouter("moteur_central_chasseur", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 2.0)), "")
	var pl = ed.plan()
	var mot: Dictionary = {}
	for p in pl.pieces_de_type("moteur"):
		mot = p
	var art := String(mot.get("articulation", ""))
	var xf0: Transform3D = Plan.transformation(pl.articulations, art, {"vertical": 0.0})
	var xf1: Transform3D = Plan.transformation(pl.articulations, art, {"vertical": 1.0})
	var dir0: Vector3 = xf0.basis * Catalogue.vecteur(mot.get("direction", [0, 0, -1]))
	var dir1: Vector3 = xf1.basis * Catalogue.vecteur(mot.get("direction", [0, 0, -1]))
	var chaine := 0
	var a := art
	while a != "" and pl.articulations.has(a):
		chaine += 1
		a = String((pl.articulations[a] as Dictionary).get("porte_par", ""))
	ok = art.ends_with("anneau3") and chaine == 3 and dir0.is_equal_approx(Vector3(0, 0, -1)) and dir1.dot(Vector3.UP) > 0.99 \
		and pl.erreurs.is_empty()
	_resultat(ok, "Moteur central du chasseur : la tuyère tourne en trois anneaux", "%d anneaux ; poussée %s en vol normal, %s en vol vertical" % [
		chaine, dir0.snappedf(0.01), dir1.snappedf(0.01)])
