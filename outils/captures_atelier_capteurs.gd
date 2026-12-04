extends SceneTree
## Captures d'écran des CAPTEURS posés dans l'atelier (étape 10, 04/12/2026), pour montrer ce qui a été fait
## sans lancer le jeu à la main. Parcours : le catalogue (catégorie Capteurs) et l'altimètre radar qui suit la
## souris sous le ventre → sa fiche (son nom pour les programmes, ce qu'il lit au hangar) → l'accéléromètre posé
## sur le dos et sa fiche → le jeu, lancé depuis l'atelier : F7, les capteurs dans les composants, un programme
## qui les lit est installé (UPLOAD) et écrit leurs mesures, au sol puis en vol.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_atelier_capteurs.gd -- <dossier>
## Les images vont dans <dossier> (par défaut user://captures_atelier_capteurs/). Vaisseaux, programmes et
## catalogues du parcours vont dans des dossiers à part (pas avec ceux du joueur).

const Partie = preload("res://scripts/partie.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const OrdinateursBord = preload("res://scripts/helios9/ordinateurs_bord.gd")
const EcranHelios9 = preload("res://scripts/helios9/ecran_helios9.gd")
const PROGRAMMES := "user://captures_capteurs_programmes"

var dossier := "user://captures_atelier_capteurs/"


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


func _vider(chemin: String) -> void:
	if DirAccess.dir_exists_absolute(chemin):
		for f in DirAccess.get_files_at(chemin):
			DirAccess.remove_absolute(chemin.path_join(f))


## Le point du dos du vaisseau sous (x, z) (repère du vaisseau), à l'écran.
func _ecran_dessus(at, x: float, z: float) -> Vector2:
	var xf: Transform3D = at.corps.global_transform
	var r: Dictionary = at._rayon_monde(xf * Vector3(x, 8.0, z), -(xf.basis.y).normalized())
	var p: Vector3 = r["position"] if not r.is_empty() else xf * Vector3(x, 1.0, z)
	return at.camera.unproject_position(p)


## Le point du ventre du vaisseau sous (x, z) (repère du vaisseau), à l'écran.
func _ecran_dessous(at, x: float, z: float) -> Vector2:
	var xf: Transform3D = at.corps.global_transform
	var r: Dictionary = at._rayon_monde(xf * Vector3(x, -6.0, z), (xf.basis.y).normalized())
	var p: Vector3 = r["position"] if not r.is_empty() else xf * Vector3(x, -0.6, z)
	return at.camera.unproject_position(p)


func _fiche_de(at, modele: String) -> void:
	var poses: Array = at.edition.ajouts().filter(func(e): return String(e["modele"]) == modele)
	print("posés (%s) : " % modele, poses.map(func(e): return "%s (%s)" % [e["nom"], e["id"]]))
	if poses.size() > 0:
		at.choisir("ajout", String(poses[0]["id"]))
	at.bulle.visible = false


func _parcours() -> void:
	_vider(PROGRAMMES)
	OrdinateursBord.dossier_catalogues = "user://captures_capteurs_catalogues"
	_vider(OrdinateursBord.dossier_catalogues)
	if Engine.has_meta(EcranHelios9.CLE_ETAT):
		Engine.remove_meta(EcranHelios9.CLE_ETAT)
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
	# 1. le catalogue (recherche « capteurs ») ; l'altimètre radar suit la souris sous le ventre, vu d'en bas
	at.recherche.text = "capteurs"
	at.remplir_catalogue()
	var ventre := AABB(Vector3(-1.6, -1.4, -1.5), Vector3(3.2, 2.0, 4.5))
	at.camera.cadrer(at.corps.global_transform * ventre)
	at.camera.lacet = deg_to_rad(150.0)
	at.camera.tangage = deg_to_rad(12.0)
	at.camera.distance *= 0.7
	at.camera.appliquer()
	await _attendre(8)
	at.commencer_pose("altimetre_radar", {})
	var pt := _ecran_dessous(at, 0.0, 0.6)
	Input.warp_mouse(pt)
	at.calculer_pose(pt)
	await _attendre(6)
	await _capture("01_catalogue_capteurs_radar_sous_le_ventre")
	# 2. posé : sa fiche (ask radar1, ce qu'il lit au hangar)
	at.valider_pose()
	Input.warp_mouse(Vector2(1598, 898))
	await _attendre(8)
	for i in 6:
		await physics_frame
	await _attendre(4)
	_fiche_de(at, "altimetre_radar")
	await _attendre(6)
	await _capture("02_fiche_altimetre_radar")
	# 3. l'accéléromètre sur le dos, sa fiche (+9,81 en y : le sol porte le vaisseau)
	at.deselectionner()
	var dos := AABB(Vector3(-1.6, -0.4, -1.2), Vector3(3.2, 2.4, 4.4))
	at.camera.cadrer(at.corps.global_transform * dos)
	at.camera.lacet = deg_to_rad(140.0)
	at.camera.tangage = deg_to_rad(-32.0)
	at.camera.distance *= 0.75
	at.camera.appliquer()
	await _attendre(6)
	at.commencer_pose("accelerometre", {})
	var pt2 := _ecran_dessus(at, 0.0, 2.0)
	Input.warp_mouse(pt2)
	at.calculer_pose(pt2)
	await _attendre(4)
	at.valider_pose()
	Input.warp_mouse(Vector2(1598, 898))
	await _attendre(8)
	_fiche_de(at, "accelerometre")
	await _attendre(6)
	await _capture("03_fiche_accelerometre_au_hangar")
	# 4. le jeu, lancé depuis l'atelier (posé devant le hangar) : F7, les capteurs dans les composants ; un programme
	#    qui les lit
	at.deselectionner()
	at.lancer_jeu(true)
	await _attendre(4)
	var t0 := Time.get_ticks_msec()
	while not (current_scene != null and current_scene.has_method("ouvrir_ecran_helios")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var jeu = current_scene
	await _attendre(30)
	jeu.aide.visible = false
	jeu.helios.dossier = PROGRAMMES
	print("capteurs du jeu : ", jeu.helios.noms_capteurs())
	jeu.clics["helios9_ecran"] = true
	await _attendre(10)
	var e = jeu.ecran_helios
	print("nouveau fichier : ", e.creer_fichier("capteurs.program"))
	e.editeur.text = "# lit les capteurs posés dans l'atelier\nalways repeat\n    ask radar1\n    ask accel1_y\n    show radar1\n    show accel1_y\n    if radar1 = -1\n        log \"plus de sol sous le radar\"\n    wait (60)\n"
	e._texte_change()
	e.verifier()
	e.effacer_terminal()
	e.upload()
	await _attendre(10)
	e.fermer()
	await _attendre(150)   # le vol continue : le programme lit les capteurs
	jeu.clics["helios9_ecran"] = true
	await _attendre(20)
	e = jeu.ecran_helios
	e.defile_composants.scroll_vertical = 100000   # les capteurs sont en bas de la liste des composants
	await _attendre(10)
	await _capture("04_jeu_F7_capteurs_lus_au_sol")
	e.fermer()
	await _attendre(5)
	# 5. remis en orbite : le radar ne voit plus le sol, l'accéléromètre lit 0 (chute libre)
	jeu.clics["remettre_orbite"] = true
	await _attendre(120)
	jeu.clics["helios9_ecran"] = true
	await _attendre(20)
	jeu.ecran_helios.defile_composants.scroll_vertical = 100000
	await _attendre(10)
	await _capture("05_jeu_F7_capteurs_lus_en_orbite")
	print("mesures : ", jeu.helios.valeurs_capteurs)
	jeu.ecran_helios.fermer()
	await _attendre(3)
	_vider(PROGRAMMES)
	_vider(OrdinateursBord.dossier_catalogues)
	quit(0)
