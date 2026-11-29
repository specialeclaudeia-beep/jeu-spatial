extends SceneTree
## Captures d'écran de l'étape F de HELIOS-9 (l'écran de programmation dans Godot), pour montrer ce qui a été fait
## sans lancer le jeu à la main, et pour comparer avec l'interface d'Arena. Parcours :
##   l'accueil et son bouton HELIOS-9 → l'écran au hangar (le programme d'exemple ouvert) → TEST, stick vers le haut
##   (simulé) → TEST fini → une faute de frappe, marquée en rouge pendant qu'on écrit → UPLOAD au hangar (refusé :
##   hors ligne) → « ADD NEW FILE » → le jeu : F7 → UPLOAD sur le vrai ordinateur de bord → retour au vol, le
##   programme commande ses propulseurs → F7 à nouveau : le journal du vol, STOP.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1280x720x24" Godot --rendering-driver opengl3 --path . -s outils/captures_helios9_etapeF.gd -- <dossier>
## Les images sont écrites dans <dossier> (par défaut user://captures_helios9_etapeF/). Les programmes du parcours
## vont dans user://captures_helios9_programmes/ (pas avec ceux du joueur).

const Partie = preload("res://scripts/partie.gd")
const OrdinateursBord = preload("res://scripts/helios9/ordinateurs_bord.gd")
const EcranHelios9 = preload("res://scripts/helios9/ecran_helios9.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const PROGRAMMES := "user://captures_helios9_programmes"

var dossier := "user://captures_helios9_etapeF/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(dossier)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	_parcours.call_deferred()


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _attendre_ms(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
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
	_vider(PROGRAMMES)
	if Engine.has_meta(EcranHelios9.CLE_ETAT):
		Engine.remove_meta(EcranHelios9.CLE_ETAT)
	# 1. l'accueil : le bouton HELIOS-9
	change_scene_to_file(Partie.SCENE_ACCUEIL)
	await _attendre(20)
	await _capture("01_accueil_bouton_helios9")

	# 2. l'écran au hangar (comme le bouton de l'accueil, mais avec le dossier des captures)
	var bord = OrdinateursBord.new(VaisseauPhysique.new(Plan.par_defaut()), false)
	bord.dossier = PROGRAMMES
	var e: Control = EcranHelios9.new()
	e.bord = bord
	e.en_vol = false
	e.nom_vaisseau = String(Plan.par_defaut().donnees.get("nom", ""))
	current_scene.queue_free()
	root.add_child(e)
	current_scene = e
	await _attendre(20)
	e.editeur.release_focus()
	await _capture("02_ecran_au_hangar")

	# 3. TEST, stick vers le haut (60 %) : le programme allume nez bas et queue haut, 60 % de leur poussée
	e.joystick_impose = Vector2(0, 600)
	e.lancer_test()
	await _attendre_ms(1500)
	await _capture("03_test_en_cours_stick_en_haut")
	# 4. 10 s plus tard, le moteur arrête le TEST (sa durée)
	while e.test_en_cours():
		await process_frame
	await _attendre(5)
	await _capture("04_test_fini")

	# 5. une faute de frappe : la ligne est marquée en rouge pendant qu'on écrit, le message est en bas
	e.effacer_terminal()
	e.editeur.set_caret_line(13)
	e.editeur.set_caret_column(e.editeur.get_line(13).length())
	e.editeur.insert_text_at_caret("\n        start moteur imaginaire")
	await _attendre_ms(700)
	e.editeur.set_caret_line(14)
	await _attendre(5)
	await _capture("05_faute_marquee_en_rouge")

	# 6. UPLOAD au hangar : refusé par le moteur (hors ligne)
	e.editeur.text = FileAccess.get_file_as_string(OrdinateursBord.EXEMPLES.path_join("tangage.program"))
	e._texte_change()
	e.verifier()
	e.effacer_terminal()
	e.upload()
	await _attendre(5)
	await _capture("06_upload_au_hangar_refuse")

	# 7. ADD NEW FILE
	e.demander_nouveau_fichier()
	await _attendre(5)
	await _capture("07_nouveau_fichier")
	e._fermer_fenetre()
	e.fermer(true)
	e.queue_free()
	await _attendre(3)

	# 8. le jeu : F7, l'écran par-dessus le vol, avec le vrai ordinateur de bord
	if Engine.has_meta(EcranHelios9.CLE_ETAT):
		Engine.remove_meta(EcranHelios9.CLE_ETAT)
	change_scene_to_file(Partie.SCENE_JEU)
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
	jeu.clics["helios9_ecran"] = true
	await _attendre(10)
	e = jeu.ecran_helios
	e.editeur.release_focus()
	await _capture("08_jeu_F7_en_vol")
	# 9. UPLOAD sur le vrai ordinateur de bord
	e.upload()
	await _attendre(5)
	await _capture("09_upload_en_vol")
	# 10. Échap : retour au vol ; stick vers le haut, le programme lève le nez
	e.fermer()
	await _attendre(3)
	Input.action_press("tangage_haut", 0.6)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2500:
		jeu.tete = Vector2(0.15, deg_to_rad(-90.0))
		await process_frame
	print("retour au vol : tangage %.3f rad/s | " % jeu.vaisseau.omega.x, jeu.helios.texte_hud().replace("\n", " | "))
	await _capture("10_retour_au_vol_le_programme_commande")
	# 11. F7 à nouveau : ce que le programme a écrit en vol, puis STOP
	jeu.clics["helios9_ecran"] = true
	await _attendre(10)
	e = jeu.ecran_helios
	e.editeur.release_focus()
	e.stop()
	await _attendre(5)
	await _capture("11_journal_du_vol_puis_stop")
	Input.action_release("tangage_haut")
	e.fermer()
	await _attendre(3)
	_vider(PROGRAMMES)
	quit()
