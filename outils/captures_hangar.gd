extends SceneTree
## Captures d'écran du hangar de l'atelier (fil « hangar et piste », 06/12/2026), sans les panneaux.
## Ligne de commande (Linux, sans écran) :
##   xvfb-run -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --path . -s outils/captures_hangar.gd -- <dossier> [--avec-ui]

const Partie = preload("res://scripts/partie.gd")

var dossier := "user://captures_hangar/"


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
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(30)
	var at = current_scene
	var avec_ui := "--avec-ui" in OS.get_cmdline_user_args()
	if not avec_ui:
		at.ui.visible = false
	# [lacet °, tangage °, distance m, hauteur de la cible m, nom]
	var vues := [[35.0, -14.0, 30.0, 2.0, "01_hangar_trois_quarts"], [180.0, -8.0, 34.0, 4.0, "02_hangar_vers_le_fond"],
		[0.0, -4.0, 18.0, 4.0, "03_vers_la_porte_et_la_piste"], [-60.0, 12.0, 26.0, 8.0, "04_tours_et_verriere"],
		[140.0, -38.0, 30.0, 2.0, "05_vue_d_ensemble"]]
	for v in vues:
		at.camera.lacet = deg_to_rad(v[0])
		at.camera.tangage = deg_to_rad(v[1])
		at.camera.distance = v[2]
		at.camera.cible = Vector3(0, v[3], 0)
		at.camera.appliquer()
		await _attendre(20)
		await _capture(v[4])
	if avec_ui:
		at.ui.visible = true
		at.camera.vue("trois_quarts")
		await _attendre(20)
		await _capture("06_atelier_avec_les_panneaux")
	print("poutres : ", at.hangar.nb_poutres())
	quit()
