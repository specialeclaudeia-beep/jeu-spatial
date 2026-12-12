extends SceneTree
## (12/12/2026) Les moteurs du chasseur posés dans l'atelier (pièces du catalogue), tuyère droite puis tournée.
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_moteurs_chasseur.gd -- <dossier>

const Partie = preload("res://scripts/partie.gd")

var dossier := "user://captures_moteurs_chasseur/"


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
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	Input.warp_mouse(Vector2(1598, 898))
	Partie.choisir_plan("res://vaisseaux/sterne.plan.json")
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.case_poussees.button_pressed = false
	at.case_fils.button_pressed = false
	at.case_cg.button_pressed = false
	at.bulle.visible = false
	var ed = at.edition
	ed.ajouter("moteur_central_chasseur", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.2, 1.0)), "")
	ed.ajouter("moteur_aile_chasseur", {}, Transform3D(Basis.IDENTITY, Vector3(-3.2, 3.2, 1.0)), "")
	ed.ajouter("moteur_aile_chasseur", {"forme": "demi"}, Transform3D(Basis.IDENTITY, Vector3(3.2, 2.6, 1.0)), "")
	ed.ajouter("moteur_aile_chasseur", {"forme": "demi"}, Transform3D(Basis(Vector3.BACK, PI), Vector3(3.2, 2.6, 1.0)), "")
	ed.ajouter("moteur_aile_chasseur", {"forme": "sur_mat"}, Transform3D(Basis.IDENTITY, Vector3(0.0, 3.2, 5.5)), "")
	await _attendre(30)
	for suffixe in ["", "_tuyere_tournee"]:
		if suffixe != "":
			at.essayer_mouvement("vertical", 1.0)
			await _attendre(600)
		for v in [["arriere", 25.0, -15.0], ["cote", 80.0, -8.0]]:
			at.camera.cadrer(AABB(Vector3(-4.2, 1.8, -1.0), Vector3(8.4, 2.8, 8.5)))
			at.camera.lacet = deg_to_rad(float(v[1]))
			at.camera.tangage = deg_to_rad(float(v[2]))
			at.camera.appliquer()
			await _attendre(8)
			for mi in at.find_children("*", "MeshInstance3D", true, false):
				if (mi as MeshInstance3D).material_overlay == at._materiau_flotte:
					(mi as MeshInstance3D).material_overlay = null   # (pièces posées en l'air pour la photo)
			await _attendre(2)
			await _capture(String(v[0]) + suffixe)
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	quit(0)
