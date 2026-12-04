extends SceneTree
## Captures d'écran des ordinateurs HELIOS-9 posés dans l'atelier (04/12/2026), pour montrer ce qui a été fait
## sans lancer le jeu à la main. Parcours : le catalogue (catégorie Calculateurs) et l'ordinateur qui suit la
## souris, avec sa jumelle (symétrie) → la fiche de l'ordinateur posé (masse, adresse sur le réseau) → le jeu,
## lancé depuis l'atelier : F7, la liste des ordinateurs (▣ = posés dans l'atelier) → un programme sur
## l'ordinateur posé est installé (UPLOAD) et envoie un message à l'ordinateur de bord.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_atelier_ordinateurs.gd -- <dossier>
## Les images vont dans <dossier> (par défaut user://captures_atelier_ordinateurs/). Vaisseaux, programmes et
## catalogues du parcours vont dans des dossiers à part (pas avec ceux du joueur).

const Partie = preload("res://scripts/partie.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const OrdinateursBord = preload("res://scripts/helios9/ordinateurs_bord.gd")
const EcranHelios9 = preload("res://scripts/helios9/ecran_helios9.gd")
const PROGRAMMES := "user://captures_ordinateurs_programmes"

var dossier := "user://captures_atelier_ordinateurs/"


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


func _parcours() -> void:
	_vider(PROGRAMMES)
	OrdinateursBord.dossier_catalogues = "user://captures_ordinateurs_catalogues"
	_vider(OrdinateursBord.dossier_catalogues)
	if Engine.has_meta(EcranHelios9.CLE_ETAT):
		Engine.remove_meta(EcranHelios9.CLE_ETAT)
	Input.warp_mouse(Vector2(1598, 898))
	Engine.set_meta("partie", {"plan": Plan.PLAN_PAR_DEFAUT, "depart": "", "plan_lu": true})
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.dossier_vaisseaux = "user://captures_vaisseaux/"
	at.case_symetrie.button_pressed = true
	at.case_neutre.button_pressed = false
	at.case_poussees.button_pressed = false
	at.case_cg.button_pressed = false
	# 1. le catalogue (recherche « ordinateur » : catégorie Calculateurs) ; l'ordinateur suit la souris sur le dos
	at.recherche.text = "ordinateur"
	at.remplir_catalogue()
	var dos := AABB(Vector3(-1.6, -0.4, -1.2), Vector3(3.2, 2.4, 4.4))
	at.camera.cadrer(at.corps.global_transform * dos)
	at.camera.lacet = deg_to_rad(140.0)
	at.camera.tangage = deg_to_rad(-32.0)
	at.camera.distance *= 0.75
	at.camera.appliquer()
	await _attendre(8)
	at.commencer_pose("ordinateur", {})
	var pt := _ecran_dessus(at, 0.45, 2.2)
	Input.warp_mouse(pt)
	at.calculer_pose(pt)
	await _attendre(6)
	await _capture("01_catalogue_calculateurs_ordinateur_qui_suit_la_souris")
	# 2. posé (et sa jumelle) : la fiche de l'ordinateur, son adresse sur le réseau
	at.valider_pose()
	Input.warp_mouse(Vector2(1598, 898))
	await _attendre(8)
	for i in 6:
		await physics_frame
	await _attendre(4)
	var poses: Array = at.edition.ajouts().filter(func(e): return String(e["modele"]) == "ordinateur")
	print("posés : ", poses.map(func(e): return "%s (%s)" % [e["nom"], e["id"]]))
	if poses.size() > 0:
		at.choisir("ajout", String(poses[0]["id"]))
	at.bulle.visible = false
	await _attendre(6)
	await _capture("02_ordinateurs_poses_fiche_adresse")
	# 3. le jeu, lancé depuis l'atelier : F7, la liste des ordinateurs du vaisseau
	at.deselectionner()
	at.lancer_jeu(true)
	await _attendre(4)
	var t0 := Time.get_ticks_msec()
	while not (current_scene != null and current_scene.has_method("ouvrir_ecran_helios")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var jeu = current_scene
	await _attendre(10)
	jeu.aide.visible = false
	jeu.helios.dossier = PROGRAMMES
	jeu.clics["remettre_orbite"] = true
	await _attendre(3)
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	jeu.tete = Vector2(0.15, deg_to_rad(-90.0))
	await _attendre(20)
	print("ordinateurs du jeu : ", jeu.helios.ordis.map(func(o): return "%s %s" % [o["nom"], o["ip"]]))
	# l'ordinateur de bord écoute
	jeu.helios.choisi = 0
	jeu.helios.installer("ecoute.program", "always repeat\n    receive\n")
	jeu.clics["helios9_ecran"] = true
	await _attendre(10)
	var e = jeu.ecran_helios
	e.choisir_ordinateur(1)
	e.editeur.release_focus()
	await _attendre(4)
	e.choix_ordi.show_popup()
	await _attendre(6)
	await _capture("03_jeu_F7_liste_des_ordinateurs")
	e.choix_ordi.get_popup().hide()
	# 4. un programme sur l'ordinateur posé : il parle à l'ordinateur de bord par son adresse
	print("nouveau fichier : ", e.creer_fichier("salut.program"))
	e.editeur.text = "# sur l'ordinateur posé dans l'atelier\nlog \"Bonjour depuis l'atelier\"\nsend \"CAP OK\" to 166.016.900\n"
	e._texte_change()
	e.verifier()
	e.effacer_terminal()
	e.upload()
	await _attendre(20)
	await _capture("04_programme_installe_sur_l_ordinateur_pose")
	e.fermer()
	await _attendre(60)
	for l in jeu.helios.journal:
		if String(l["text"]).contains("CAP OK"):
			print("reçu par l'ordinateur de bord : ", l["text"])
	print("état : ", jeu.helios.ligne_etat())
	await _attendre(3)
	_vider(PROGRAMMES)
	_vider(OrdinateursBord.dossier_catalogues)
	quit(0)
