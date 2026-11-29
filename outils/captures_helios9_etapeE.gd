extends SceneTree
## Captures d'écran de l'étape E de HELIOS-9 (le moteur du langage branché dans le jeu), pour montrer ce qui a été
## fait sans lancer le jeu à la main. Parcours : le jeu, remis en orbite (O) → F6 : le programme d'exemple
## tangage.program est installé et lancé (en haut à droite) → stick gauche vers le haut : le programme allume les
## propulseurs « nez bas » et « queue haut », le nez se lève → stick vers le bas : le nez baisse → F6 : STOP.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_helios9_etapeE.gd -- <dossier>
## Les images sont écrites dans <dossier> (par défaut user://captures_helios9_etapeE/). Les programmes du parcours
## vont dans user://captures_helios9_programmes/ (pas avec ceux du joueur).

const Partie = preload("res://scripts/partie.gd")

var dossier := "user://captures_helios9_etapeE/"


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


func _parcours() -> void:
	change_scene_to_file(Partie.SCENE_JEU)
	var t0 := Time.get_ticks_msec()
	while not (current_scene != null and current_scene.has_method("_poser_devant_hangar")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var jeu = current_scene
	await _attendre(10)
	jeu.aide.visible = false
	jeu.helios.dossier = "user://captures_helios9_programmes"
	_vider(jeu.helios.dossier)
	jeu.clics["remettre_orbite"] = true
	await _attendre(3)
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	jeu.tete = Vector2(0.15, deg_to_rad(-90.0))   # vu de côté : on voit le nez monter ou descendre
	await _attendre(20)
	# 1. F6 : le programme d'exemple est installé et lancé
	jeu.clics["helios9"] = true
	await _attendre(30)
	await _capture("01_F6_programme_lance")
	# 2. stick gauche vers le haut (60 %) pendant 2 s : nez bas et queue haut à 60 %, le nez se lève
	Input.action_press("tangage_haut", 0.6)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2000:
		jeu.tete = Vector2(0.15, deg_to_rad(-90.0))
		await process_frame
	print("stick haut : tangage %.3f rad/s | " % jeu.vaisseau.omega.x, jeu.helios.texte_hud().replace("\n", " | "))
	await _capture("02_stick_en_haut_le_nez_se_leve")
	Input.action_release("tangage_haut")
	# 3. stick vers le bas, à fond, pendant 2 s : nez haut et queue bas à fond, le nez baisse
	Input.action_press("tangage_bas", 1.0)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2000:
		jeu.tete = Vector2(0.15, deg_to_rad(-90.0))
		await process_frame
	print("stick bas : tangage %.3f rad/s | " % jeu.vaisseau.omega.x, jeu.helios.texte_hud().replace("\n", " | "))
	await _capture("03_stick_en_bas_le_nez_baisse")
	Input.action_release("tangage_bas")
	# 4. F6 : STOP, les propulseurs reviennent au calcul automatique
	jeu.clics["helios9"] = true
	await _attendre(30)
	print("STOP : ", jeu.helios.texte_hud().replace("\n", " | "))
	await _capture("04_F6_stop")
	_vider(jeu.helios.dossier)
	quit()
