extends SceneTree
## Captures d'écran de l'ÉLECTRONIQUE de l'atelier (étape 9, 09/12/2026), pour montrer ce qui a été fait sans
## lancer le jeu à la main. Parcours : depuis la place du pilote, un bouton poussoir, un interrupteur, un levier et
## deux voyants posés sur le tableau de bord (ils suivent la souris) ; un altimètre radar sous le ventre ; les
## fils (poussoir → propulseur du nez, interrupteur → voyant vert, radar → voyant rouge) ; la fiche du bouton,
## l'outil « Tirer un fil », la fiche du radar (sa condition) et la page des circuits ; puis le jeu : vue cockpit,
## voyants allumés, et dehors la ligne CIRCUITS du tableau.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_electronique.gd -- <dossier>

const Partie = preload("res://scripts/partie.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const ControleVol = preload("res://scripts/atelier/controle_vol.gd")

var dossier := "user://captures_electronique/"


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
	var img := root.get_texture().get_image()
	img.save_png(dossier + nom + ".png")
	print("capture : ", dossier + nom + ".png")


## Le point du ventre du vaisseau sous (x, z) (repère du vaisseau), à l'écran.
func _ecran_dessous(at, x: float, z: float) -> Vector2:
	var xf: Transform3D = at.corps.global_transform
	var r: Dictionary = at._rayon_monde(xf * Vector3(x, -6.0, z), (xf.basis.y).normalized())
	var p: Vector3 = r["position"] if not r.is_empty() else xf * Vector3(x, -0.6, z)
	return at.camera.unproject_position(p)


## Pose une pièce là où la souris vise (vue de la place du pilote) ; renvoie son id ("" si rien).
func _poser(at, modele: String, reglages: Dictionary, ecran: Vector2) -> String:
	var avant: Array = at.edition.ajouts().map(func(e): return String(e["id"]))
	at.commencer_pose(modele, reglages)
	Input.warp_mouse(ecran)
	at.calculer_pose(ecran)
	await _attendre(3)
	at.valider_pose()
	await _attendre(4)
	for e in at.edition.ajouts():
		if not avant.has(String(e["id"])):
			return String(e["id"])
	return ""


func _parcours() -> void:
	Input.warp_mouse(Vector2(1598, 898))
	Engine.set_meta("partie", {"plan": Plan.PLAN_PAR_DEFAUT, "depart": "", "plan_lu": true})
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.dossier_vaisseaux = "user://captures_vaisseaux/"
	at.case_symetrie.button_pressed = false
	at.case_neutre.button_pressed = false
	at.case_poussees.button_pressed = false
	at.case_cg.button_pressed = false
	# 1. la place du pilote : on pose les commandes sur le tableau de bord, devant lui
	at.place_du_pilote()
	await _attendre(6)
	var c := Vector2(800, 520)
	var ids := {}
	ids["poussoir"] = await _poser(at, "bouton", {}, c + Vector2(-170, 0))
	ids["inter"] = await _poser(at, "bouton", {"mode": "interrupteur"}, c + Vector2(-90, 0))
	ids["levier"] = await _poser(at, "levier", {}, c + Vector2(0, 10))
	ids["vert"] = await _poser(at, "voyant", {"couleur": "vert"}, c + Vector2(90, 0))
	ids["rouge"] = await _poser(at, "voyant", {"couleur": "rouge"}, c + Vector2(170, 0))
	print("posés : ", ids)
	# l'altimètre radar sous le ventre (vu d'en bas, il suit la souris comme les autres)
	at.camera.cadrer(at.corps.global_transform * AABB(Vector3(-1.6, -1.4, -1.5), Vector3(3.2, 2.0, 4.5)))
	at.camera.lacet = deg_to_rad(150.0)
	at.camera.tangage = deg_to_rad(12.0)
	at.camera.distance *= 0.7
	at.camera.appliquer()
	await _attendre(6)
	ids["radar"] = await _poser(at, "altimetre_radar", {}, _ecran_dessous(at, 0.0, 0.6))
	at.edition.relier(ids["poussoir"], "rcs_nez_haut")
	at.edition.relier(ids["inter"], ids["vert"])
	at.edition.relier(ids["levier"], "rcs_queue_haut")
	at.edition.relier(ids["radar"], ids["rouge"])
	at.edition.cabler_d_office()   # (09/12 : le courant de la batterie vers les commandes et le radar)
	# le fil du levier passe par deux points de passage (collé sous le plancher), au lieu du faisceau
	var f_lev := ""
	for f in at.edition.fils():
		if String(f["de"]) == ids["levier"]:
			f_lev = String(f["id"])
	at.edition.ajouter_point_fil(f_lev, Vector3(0.25, -0.35, -0.9))
	at.edition.ajouter_point_fil(f_lev, Vector3(0.3, -0.4, 3.5))
	Input.warp_mouse(Vector2(1598, 898))
	await _attendre(10)
	at.avis.visible = false
	at.place_du_pilote()
	at.choisir("ajout", ids["poussoir"])
	at.bulle.visible = false
	await _attendre(8)
	await _capture("01_tableau_de_bord_boutons_et_fiche")
	# 2. l'outil « Tirer un fil » depuis l'interrupteur : les points bleus (propulseurs, voyants), vus de dessus
	at.deselectionner()
	at.camera.cadrer(at.corps.global_transform * AABB(Vector3(-2.5, -1.0, -6.0), Vector3(5.0, 2.5, 8.0)))
	at.camera.lacet = deg_to_rad(150.0)
	at.camera.tangage = deg_to_rad(-40.0)
	at.camera.appliquer()
	at.commencer_fil(ids["inter"])
	await _attendre(8)
	await _capture("02_tirer_un_fil_points_bleus")
	at.finir_fil()
	at.avis.visible = false
	# 3. la fiche du radar : son fil vers le voyant rouge, « en dessous de 50 m »
	at.choisir("ajout", ids["radar"])
	await _attendre(8)
	await _capture("03_fiche_radar_reglages_alarme_courant")
	# 4. la page des circuits (la batterie, les appareils, les fils et leur courant)
	at.choisir("analyse", "circuits")
	await _attendre(8)
	await _capture("04_page_des_circuits")
	# 4 bis. les fils dessinés en vrai (tubes de couleur), vus sous le vaisseau, et la fiche du fil du levier (son
	#     chemin, son cuivre, sa résistance, son fusible)
	at.camera.cadrer(at.corps.global_transform * AABB(Vector3(-2.0, -1.2, -5.5), Vector3(4.0, 2.0, 10.0)))
	at.camera.lacet = deg_to_rad(200.0)
	at.camera.tangage = deg_to_rad(-25.0)
	at.camera.appliquer()
	at.choisir("fil", f_lev)
	at.bulle.visible = false
	await _attendre(10)
	await _capture("04b_fil_du_levier_son_chemin_et_sa_fiche")
	at.deselectionner()
	at.camera.cadrer(at.corps.global_transform * AABB(Vector3(-1.0, -0.6, -5.5), Vector3(2.0, 1.0, 3.0)))
	at.camera.lacet = deg_to_rad(210.0)
	at.camera.tangage = deg_to_rad(-15.0)
	at.camera.distance *= 0.6
	at.camera.appliquer()
	await _attendre(8)
	await _capture("04c_baie_avionique_batterie_ordinateur_faisceau")
	# 5. le jeu, devant le hangar : vue cockpit, l'interrupteur enclenché (voyant vert), le radar près du sol
	#    (voyant rouge), le poussoir tenu (le propulseur du nez pousse)
	at.deselectionner()
	at.lancer_jeu(true)
	await _attendre(4)
	var t0 := Time.get_ticks_msec()
	while not (current_scene != null and current_scene.has_method("ligne_circuits")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var jeu = current_scene
	await _attendre(40)
	jeu.aide.visible = false
	var circ = jeu.vaisseau.circuits
	circ.appuyer(ids["inter"], true)
	for i in 3:
		await physics_frame
	circ.appuyer(ids["inter"], false)
	circ.regler_levier(ids["levier"], 0.6)
	await _attendre(20)
	print("circuits : ", jeu.ligne_circuits())
	await _capture("05_jeu_cockpit_voyants_allumes")
	# 5 bis. le zoom du pilote (maintenir) sur le tableau de bord, la tête un peu baissée
	Input.action_press("zoom")
	Input.action_press("regard_bas")
	await _attendre(12)
	Input.action_release("regard_bas")
	jeu.tete = Vector2(-0.42, 0.0)
	await _attendre(2)
	jeu.tete = Vector2(-0.42, 0.0)
	await _capture("05b_jeu_cockpit_zoom_sur_les_boutons")
	Input.action_release("zoom")
	await _attendre(10)
	# 6. dehors : la ligne CIRCUITS du tableau, le poussoir tenu (clic sur le bouton : appuyé un instant)
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	await _attendre(10)
	jeu._clics_circuits[ids["poussoir"]] = 5.0
	await _attendre(20)
	print("circuits : ", jeu.ligne_circuits())
	await _capture("06_jeu_dehors_ligne_circuits")
	quit(0)
