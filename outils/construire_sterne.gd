extends SceneTree
## Construit le « Sterne » (10/12/2026), un vaisseau fait de A à Z avec les outils de l'atelier, comme un
## joueur : châssis en poutres d'aluminium-lithium autour du cockpit, fuselage lisse posé dessus (« Habiller »),
## ailes en delta et deux dérives en carbone qui portent dans l'air, deux moteurs-fusées à l'arrière, quatre
## moteurs de levage escamotables (vol vertical), petits propulseurs, train tricycle, capteurs, câblage d'office,
## et sa peinture. Le plan est écrit dans res://vaisseaux/sterne.plan.json (il est alors dans la liste des
## vaisseaux du jeu) et des captures dans <dossier>.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/construire_sterne.gd -- <dossier>

const Partie = preload("res://scripts/partie.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const PLANS := "user://construire_sterne_plans/"
const SORTIE := "res://vaisseaux/sterne.plan.json"
const PEINTURE := Color(0.12, 0.2, 0.36)

var dossier := "user://construire_sterne/"

## Cadres du fuselage (de l'avant vers l'arrière) : z, demi-largeur, hauteur du dessus, du haut des flancs,
## du bas des flancs, du dessous. Repère du plan : +X droite, +Y haut, -Z avant ; le cockpit va de z -1,3 à 0,9.
const CADRES := [
	[-1.45, 0.80, 0.12, 0.02, -0.36, -0.56],
	[1.10, 0.86, 1.02, 0.42, -0.36, -0.62],
	[3.60, 0.90, 0.80, 0.52, -0.40, -0.62],
	[6.30, 0.62, 0.48, 0.34, -0.30, -0.44],
]
const NEZ := Vector3(0.0, -0.22, -4.3)
const POUTRES := {"matiere": "aluminium_lithium", "profil": "tube_carre", "section_m": 0.06, "paroi_m": 0.002}
const COQUE := {"forme": "lisse", "matiere": "aluminium_lithium", "epaisseur_m": 0.002}
const CULOT := {"matiere": "ceramique", "epaisseur_m": 0.03}
const POUSSEE_FUSEE := 150.0
const POUSSEE_LEVAGE := 25.0
const AILE := {"matiere": "composite_carbone", "epaisseur_m": 0.004, "portant": "oui"}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(dossier)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	_parcours.call_deferred()


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _capture(nom: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dossier + nom + ".png")
	print("capture : ", dossier + nom + ".png")


## Les 6 coins d'un cadre : dessus, haut droit, bas droit, dessous, bas gauche, haut gauche.
static func coins(c: Array) -> Array:
	var z: float = c[0]
	var w: float = c[1]
	return [Vector3(0.0, c[2], z), Vector3(w, c[3], z), Vector3(w, c[4], z), Vector3(0.0, c[5], z),
		Vector3(-w, c[4], z), Vector3(-w, c[3], z)]


func _poutre(ed, a: Vector3, b: Vector3, fixe_a := "", fixe_b := "", r := POUTRES) -> Dictionary:
	var res: Dictionary = ed.tracer_poutre({"point": a, "fixe_a": fixe_a}, {"point": b, "fixe_a": fixe_b}, r)
	if String(res["erreur"]) != "":
		print("  poutre ", a, " → ", b, " : ", res["erreur"])
	return res


## Pose comme à la souris : un rayon qui vient du dehors, la pièce se pose là où il touche le vaisseau.
func _poser(at, modele: String, reglages: Dictionary, depart_plan: Vector3, dir_plan: Vector3) -> void:
	var xf: Transform3D = at.corps.global_transform
	at.commencer_pose(modele, reglages)
	at.calculer_pose_rayon(xf * depart_plan, xf.basis * dir_plan)
	if not at.pose.get("touche", false):
		print("  ", modele, " ne touche rien en ", depart_plan)
	at.valider_pose()
	at.finir_pose()
	await _attendre(2)


func _cadrer(at, vue := "trois_quarts") -> void:
	at.camera.cadrer(at.corps.global_transform * AABB(Vector3(-3.0, -1.4, -3.5), Vector3(6, 2.8, 9)))
	at.camera.vue(vue)


func _parcours() -> void:
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	if DirAccess.dir_exists_absolute(PLANS):
		for f in DirAccess.get_files_at(PLANS):
			DirAccess.remove_absolute(PLANS + f)
	DirAccess.make_dir_recursive_absolute(PLANS)
	Input.warp_mouse(Vector2(1598, 898))
	var r: Dictionary = Edition.creer_nouveau("Sterne", "", PLANS)
	print("créé : ", r)
	Partie.choisir_plan(String(r["chemin"]))
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.dossier_vaisseaux = PLANS
	at.case_neutre.button_pressed = false
	at.case_poussees.button_pressed = false
	print("ouvert : ", at.edition.chemin, " (", at.edition.nom(), ")")
	var ed = at.edition
	# 1. LE CHÂSSIS : les 4 cadres (6 coins), le nez, et les longerons qui les relient
	var cs := CADRES.map(func(c): return coins(c))
	for i in cs.size():
		var fixe := "Cockpit" if i < 2 else ""
		for k in 6:
			_poutre(ed, cs[i][k], cs[i][(k + 1) % 6], fixe, fixe)
	for k in 6:
		_poutre(ed, NEZ, cs[0][k], "", "Cockpit")
	for i in cs.size() - 1:
		for k in 6:
			if i == 0 and k == 0:
				continue   # au-dessus du cockpit : on laisse la place à la verrière
			_poutre(ed, cs[i][k], cs[i + 1][k])
	# 2. LE FUSELAGE : coque lisse sur toutes les zones du dehors
	print("fuselage : ", ed.habiller(COQUE, false), " morceaux de coque lisse")
	# 3. LES AILES (delta) : du bas des flancs jusqu'au bout de l'aile ; les DÉRIVES : du haut des flancs, penchées
	for cote in [1.0, -1.0]:
		var bout := Vector3(4.3 * cote, -0.3, 6.0)
		var b2: Vector3 = cs[1][2 if cote > 0 else 4]
		var b3: Vector3 = cs[2][2 if cote > 0 else 4]
		var b4: Vector3 = cs[3][2 if cote > 0 else 4]
		_poutre(ed, b2, bout, "", "", AILE_POUTRE)
		_poutre(ed, b3, bout, "", "", AILE_POUTRE)
		_poutre(ed, b4, bout, "", "", AILE_POUTRE)
		var d3: Vector3 = cs[2][1 if cote > 0 else 5]
		var d4: Vector3 = cs[3][1 if cote > 0 else 5]
		var haut := Vector3(1.3 * cote, 2.05, 7.3)   # (11/12 : plus grandes, il reste stable en lacet avec un grand cockpit)
		_poutre(ed, d3, haut, "", "", AILE_POUTRE)
		_poutre(ed, d4, haut, "", "", AILE_POUTRE)
	# le culot : un connecteur au milieu du dernier cadre, 6 poutres en étoile → 6 triangles (céramique sombre)
	var culot := Vector3(0.0, 0.02, CADRES[3][0])
	for k in 6:
		_poutre(ed, culot, cs[3][k])
	var libres := Armature.zones(ed.donnees).filter(func(z): return String(z["rempli"]) == "")
	var ailes := 0
	for z in libres:
		if (z["noeuds"] as Array).size() != 3:
			continue
		var milieu := Vector3.ZERO
		for n in z["noeuds"]:
			milieu += Edition.xf_de(ed.element(String(n))).origin / 3.0
		if absf(milieu.z - CADRES[3][0]) < 0.01:
			ed.remplir(z["noeuds"], CULOT, false)
		else:
			ailes += ed.remplir(z["noeuds"], AILE, false).size()
	print("ailes et dérives : ", ailes, " panneaux ; zones libres restantes : ",
		Armature.zones(ed.donnees).filter(func(z): return String(z["rempli"]) == "").size())
	await _attendre(10)
	for i in 6:
		await physics_frame
	_cadrer(at)
	await _attendre(10)
	await _capture("01_chassis_et_fuselage")
	# 4. LES MOTEURS : deux moteurs-fusées sur le culot, quatre moteurs de levage escamotables sous le ventre
	var panneaux_culot: Array = ed.armature(Armature.PANNEAU).filter(func(e): return String(e["reglages"].get("matiere", "")) == "ceramique")
	var lf := Pieces.dimensions_fusee(POUSSEE_FUSEE).y
	for x in [0.3, -0.3]:
		var proche := ""
		var d_min := 99.0
		for e in panneaux_culot:
			var d := (Edition.xf_de(e).origin - Vector3(x, 0.0, CADRES[3][0])).length()
			if d < d_min:
				d_min = d
				proche = String(e["id"])
		ed.ajouter("moteur_fusee", {"poussee_kn": POUSSEE_FUSEE}, Transform3D(Basis.IDENTITY, Vector3(x, 0.0, CADRES[3][0] + lf * 0.5)), proche)
	await _attendre(4)
	for i in 4:
		await physics_frame
	for p in [Vector3(0.36, 0.0, -0.55), Vector3(-0.36, 0.0, -0.55), Vector3(0.36, 0.0, 4.6), Vector3(-0.36, 0.0, 4.6)]:
		await _poser(at, "levage_escamotable", {"poussee_kn": POUSSEE_LEVAGE}, Vector3(p.x, -4.0, p.z), Vector3.UP)
	# 5. PETITS PROPULSEURS : nez et queue (haut, bas, gauche, droite), bouts d'ailes (haut, bas)
	for z in [-3.5, 5.2]:
		for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
			await _poser(at, "propulseur", {}, Vector3(0.0, 0.0, z) + d * 4.0, -d)
	for x in [3.6, -3.6]:
		await _poser(at, "propulseur", {}, Vector3(x, 4.0, 5.85), Vector3.DOWN)
		await _poser(at, "propulseur", {}, Vector3(x, -4.0, 5.85), Vector3.UP)
	# 6. LE TRAIN : roue avant qui tourne sous le nez, deux jambes sous les ailes
	await _poser(at, "jambe_train", {"orientable": "oui", "charge_t": 1.5, "hauteur_m": 1.0}, Vector3(0.0, -4.0, -2.4), Vector3.UP)
	for x in [1.55, -1.55]:
		await _poser(at, "jambe_train", {"charge_t": 2.5, "hauteur_m": 1.0}, Vector3(x, -4.0, 4.7), Vector3.UP)
	# 7. LES CAPTEURS : altimètre radar sous le ventre, centrale de navigation sur le dos
	await _poser(at, "altimetre_radar", {}, Vector3(0.0, -4.0, 2.4), Vector3.UP)
	await _poser(at, "centrale_navigation", {}, Vector3(0.0, 4.0, 2.6), Vector3.DOWN)
	# 8. le courant : batterie, ordinateur et fils d'office ; puis la peinture
	print("câblage d'office : ", ed.cabler_d_office())
	at.peindre(PEINTURE)
	for i in 10:
		await physics_frame
	await _attendre(10)
	print("pièces qui flottent : ", at.flottantes.keys())
	var cv = at.controle_vol()
	print("contrôle avant le vol : bloque ", cv.bloque())
	for e in cv.elements:
		print("   [%s] %s : %s — %s" % [e["niveau"], e["titre"], e["valeur"], String(e["texte"]).left(220)])
	for t in at.tableau.get_children():
		var txt := []
		for l in t.find_children("*", "Label", true, false):
			txt.append((l as Label).text)
		print("   tuile : ", " | ".join(txt))
	at.enregistrer()
	print("enregistré : ", at.edition.chemin)
	var texte := FileAccess.get_file_as_string(at.edition.chemin)
	var f := FileAccess.open(SORTIE, FileAccess.WRITE)
	f.store_string(texte)
	f.close()
	print("copié dans ", SORTIE)
	at.deselectionner()
	at.case_fils.button_pressed = false
	at.case_cg.button_pressed = false
	at.bulle.visible = false
	_cadrer(at)
	await _attendre(10)
	await _capture("02_sterne_trois_quarts")
	at.camera.vue("droite")
	await _attendre(6)
	await _capture("03_sterne_cote")
	at.camera.lacet = deg_to_rad(-150.0)
	at.camera.tangage = deg_to_rad(-18.0)
	at.camera.appliquer()
	await _attendre(6)
	await _capture("05_sterne_avant")
	# la peinture : d'autres couleurs (pas enregistrées : le Sterne du jeu reste bleu)
	for c in [["rouge", Color(0.68, 0.08, 0.07)], ["blanc", Color(0.9, 0.9, 0.88)]]:
		at.peindre(c[1])
		for i in 3:
			await physics_frame
		await _attendre(8)
		await _capture("06_peinture_" + String(c[0]))
	at.edition.annuler()
	at.edition.annuler()
	at.case_fils.button_pressed = true
	at.case_cg.button_pressed = true
	at.camera.vue("dessus")
	await _attendre(6)
	await _capture("04_sterne_dessus")
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	quit(0)


const AILE_POUTRE := {"matiere": "composite_carbone", "profil": "tube_carre", "section_m": 0.05, "paroi_m": 0.003}
