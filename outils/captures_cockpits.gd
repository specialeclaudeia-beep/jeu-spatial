extends SceneTree
## Captures des COCKPITS (11/12/2026) : chaque cockpit tout fait sur un vaisseau neuf (seulement le cockpit),
## puis le menu « Cockpit ▾ » de l'atelier (modèles en images, « Créer un cockpit »), et un cockpit sur
## mesure sur le chasseur. Rien n'est enregistré.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_cockpits.gd -- <dossier>

const Partie = preload("res://scripts/partie.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const Cockpits = preload("res://scripts/atelier/cockpits.gd")
const PLANS := "user://captures_cockpits_plans/"

var dossier := "user://captures_cockpits/"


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


func _ouvrir(chemin: String):
	Partie.choisir_plan(chemin)
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.dossier_vaisseaux = PLANS
	at.case_neutre.button_pressed = false
	at.case_poussees.button_pressed = false
	at.case_fils.button_pressed = false
	at.case_cg.button_pressed = false
	return at


func _vue(at, lacet: float, tangage: float, boite: AABB) -> void:
	at.camera.cadrer(at.corps.global_transform * boite)
	at.camera.lacet = deg_to_rad(lacet)
	at.camera.tangage = deg_to_rad(tangage)
	at.camera.appliquer()


func _parcours() -> void:
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	DirAccess.make_dir_recursive_absolute(PLANS)
	Input.warp_mouse(Vector2(1598, 898))
	var r: Dictionary = Edition.creer_nouveau("Essai cockpits", "", PLANS)
	var at = await _ouvrir(String(r["chemin"]))
	var boite := AABB(Vector3(-1.8, -0.7, -4.5), Vector3(3.6, 2.4, 8.0))
	_vue(at, -145.0, -16.0, boite)
	await _attendre(8)
	await _capture("00_cockpit_d_origine")
	for i in Cockpits.MODELES.size():
		var m: Dictionary = Cockpits.MODELES[i]
		at.changer_cockpit(m["reglages"])
		at.bulle.visible = false
		for k in 3:
			await physics_frame
		_vue(at, -145.0, -16.0, boite)
		await _attendre(8)
		await _capture("%02d_%s" % [i + 1, String(m["id"])])
	# le menu, avec ses images (elles se font une par image du jeu)
	at.changer_cockpit(Cockpits.MODELES[1]["reglages"])
	var bouton: Button = null
	for b in at.ui.find_children("*", "Button", true, false):
		if (b as Button).text == "Cockpit ▾":
			bouton = b
	at._ouvrir_menu_cockpit(bouton)
	await _attendre(40)
	await _capture("10_menu_cockpit")
	at.menu_cockpit.hide()
	await _attendre(4)
	# sur le chasseur : une goutte longue en titane
	at = await _ouvrir(Partie.PLAN_PAR_DEFAUT if "PLAN_PAR_DEFAUT" in Partie else "res://vaisseaux/chasseur_v27.plan.json")
	at.changer_cockpit({"forme": "goutte", "longueur": 7.0, "largeur": 2.1, "hauteur": 1.0, "arceaux": 2, "matiere": "titane"})
	at.bulle.visible = false
	for k in 3:
		await physics_frame
	_vue(at, -140.0, -15.0, AABB(Vector3(-6, -1.6, -7), Vector3(12, 3.6, 14)))
	await _attendre(8)
	await _capture("11_chasseur_goutte")
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	quit(0)
