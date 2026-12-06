extends SceneTree
## Captures d'écran de la piste d'atterrissage devant le hangar (fil « hangar et piste », 06/12/2026) :
## le jeu lancé « devant le hangar », vue cockpit puis vue extérieure sous plusieurs angles.
## Ligne de commande (Linux, sans écran) :
##   xvfb-run -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --path . -s outils/captures_piste.gd -- <dossier>

const Partie = preload("res://scripts/partie.gd")

var dossier := "user://captures_piste/"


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
	Input.warp_mouse(Vector2(1598, 898))
	Partie.lancer_jeu(self, Partie.DEPART_HANGAR)
	var t0 := Time.get_ticks_msec()
	while not (current_scene != null and current_scene.has_method("_poser_devant_hangar")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var jeu = current_scene
	await _attendre(150)
	print("jeu : départ %s, au sol %s, écrasé %s" % [jeu.depart, jeu.vaisseau.au_sol, jeu.vaisseau.ecrase])
	jeu.aide.visible = false
	await _attendre(2)
	await _capture("01_cockpit_la_piste_devant")
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	jeu.hud.visible = false
	Input.action_press("regard_gauche", 0.01)
	var vues := [[0.35, 0.0, "02_dehors_derriere"], [0.55, 180.0, "03_dehors_devant"], [0.45, 90.0, "04_dehors_cote"],
		[1.2, 20.0, "05_dehors_de_haut"]]
	for cible in vues:
		for k in 30:
			jeu.tete = Vector2(cible[0], deg_to_rad(cible[1]))
			await process_frame
		await _capture(cible[2])
	Input.action_release("regard_gauche")
	quit()
