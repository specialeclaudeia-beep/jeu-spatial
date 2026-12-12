extends SceneTree
## Captures d'un vaisseau dans l'atelier sous plusieurs angles (12/12/2026, vérifier le dessin des moteurs).
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_vaisseau_vues.gd -- <dossier> [plan]

const Partie = preload("res://scripts/partie.gd")

var dossier := "user://captures_vues/"
var plan := "res://vaisseaux/chasseur_v27.plan.json"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0].trim_suffix("/") + "/"
	if args.size() > 1:
		plan = args[1]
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
	Partie.choisir_plan(plan)
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.case_poussees.button_pressed = false
	at.case_fils.button_pressed = false
	at.case_cg.button_pressed = false
	at.bulle.visible = false
	var vues := [["trois_quarts_avant", -140.0, -20.0], ["arriere", 0.0, -12.0], ["trois_quarts_arriere", 40.0, -25.0], ["dessous_arriere", 20.0, 25.0]]
	for suffixe in ["", "_ailes_ouvertes"]:
		if suffixe != "":
			if not at.commandes_utilisees().has("ailes"):
				break
			at.essayer_mouvement("ailes", 1.0)
			await _attendre(400)
		for v in vues:
			at.camera.cadrer(at.boite_visible())
			at.camera.lacet = deg_to_rad(float(v[1]))
			at.camera.tangage = deg_to_rad(float(v[2]))
			at.camera.appliquer()
			await _attendre(8)
			await _capture(String(v[0]) + suffixe)
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	quit(0)
