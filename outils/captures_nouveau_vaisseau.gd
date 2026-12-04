extends SceneTree
## Captures d'écran de « Nouveau vaisseau » (04/12/2026), pour montrer le parcours sans lancer le jeu à la
## main : l'accueil et son bouton → la fenêtre (un nom, « Vide : seulement le cockpit ») → l'atelier sur le
## vaisseau neuf → une armature, des moteurs et des propulseurs posés → le jeu : le vaisseau posé au sol.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_nouveau_vaisseau.gd -- <dossier>
## Les vaisseaux du parcours vont dans user://captures_nouveau_vaisseau_plans/ (pas avec ceux du joueur).

const Partie = preload("res://scripts/partie.gd")
const PLANS := "user://captures_nouveau_vaisseau_plans/"

var dossier := "user://captures_nouveau_vaisseau/"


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


func _parcours() -> void:
	# le dernier vaisseau ouvert par le joueur est remis à la fin (les tests du jeu volent avec lui)
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	if DirAccess.dir_exists_absolute(PLANS):
		for f in DirAccess.get_files_at(PLANS):
			DirAccess.remove_absolute(PLANS + f)
	Input.warp_mouse(Vector2(1598, 898))
	# 1. l'accueil : le bouton NOUVEAU VAISSEAU
	change_scene_to_file(Partie.SCENE_ACCUEIL)
	await _attendre(10)
	var ac = current_scene
	ac.dossier_vaisseaux = PLANS
	ac.ouvrir_apres_creation = false
	await _capture("01_accueil_bouton_nouveau_vaisseau")
	# 2. la fenêtre : un nom, partir de « Vide »
	ac.montrer_nouveau()
	ac.champ_nom_nouveau.text = "Mon premier vaisseau"
	ac.champ_nom_nouveau.release_focus()
	await _attendre(6)
	await _capture("02_fenetre_nom_et_depart_vide")
	var chemin: String = ac.creer_nouveau()
	print("créé : ", chemin)
	# 3. l'atelier sur le vaisseau neuf : seulement le cockpit
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.dossier_vaisseaux = PLANS
	at.rouvrir_apres_nouveau = false
	at.case_neutre.button_pressed = false
	at.case_poussees.button_pressed = false
	at.camera.cadrer(at.corps.global_transform * AABB(Vector3(-3, -1.5, -4), Vector3(6, 3, 9)))
	at.camera.vue("trois_quarts")
	await _attendre(10)
	await _capture("03_atelier_vaisseau_vide_seulement_le_cockpit")
	# 4. construire : une armature sous le cockpit (en symétrie), un panneau, deux moteurs à l'arrière
	var ed = at.edition
	# (les poutres partent du fond du cockpit, à −0,43 m : elles le touchent)
	var a: Dictionary = ed.tracer_poutre({"point": Vector3(-0.7, -0.43, -1.2)}, {"point": Vector3(-0.7, -0.43, 3.0)}, {}, true)
	var b: Dictionary = ed.tracer_poutre({"point": Vector3(-0.7, -0.43, 3.0)}, {"point": Vector3(0.7, -0.43, 3.0)})
	var c: Dictionary = ed.tracer_poutre({"point": Vector3(-0.7, -0.43, -1.2)}, {"point": Vector3(0.7, -0.43, -1.2)})
	print("poutres : ", a.get("erreur"), " / ", b.get("erreur"), " / ", c.get("erreur"))
	print("panneaux : ", ed.remplir_tout())
	var m: Array = ed.ajouter("moteur_ionique", {}, Transform3D(Basis.IDENTITY, Vector3(-0.7, -0.43, 3.0)), "", "", true)
	print("moteurs : ", m)
	await _attendre(10)
	for i in 6:
		await physics_frame
	at.camera.cadrer(at.corps.global_transform * AABB(Vector3(-3, -1.5, -4), Vector3(6, 3, 10)))
	at.camera.vue("trois_quarts")
	at.case_poussees.button_pressed = true
	await _attendre(10)
	await _capture("04_atelier_armature_et_moteurs_poses")
	at.enregistrer()
	print("enregistré : ", at.edition.chemin)
	# 5. le jeu : le vaisseau neuf posé au sol devant le hangar
	at.lancer_jeu(true)
	await _attendre(4)
	var t0 := Time.get_ticks_msec()
	while not (current_scene != null and current_scene.has_method("ouvrir_ecran_helios")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var jeu = current_scene
	await _attendre(30)
	jeu.aide.visible = false
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	await _attendre(60)
	await _capture("05_jeu_vaisseau_neuf_pose_au_sol")
	print("altitude : ", jeu.vaisseau.altitude() if "vaisseau" in jeu else "?")
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	elif FileAccess.file_exists(Partie.FICHIER):
		DirAccess.remove_absolute(Partie.FICHIER)
	quit(0)
