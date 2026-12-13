extends SceneTree
## Captures des MATIÈRES (11/12/2026, « je ne vois pas la différence entre les matériaux ») : le Sterne sans
## peinture (chaque matière a son aspect), la vue « Matières » (une couleur franche par matière), la fiche d'un
## morceau de fuselage (ce que fait la matière), et le fuselage refait dans chaque matière. Rien n'est enregistré.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_matieres.gd -- <dossier>

const Partie = preload("res://scripts/partie.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const PLANS := "user://captures_matieres_plans/"

var dossier := "user://captures_matieres/"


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


func _vue(at, lacet: float, tangage: float) -> void:
	at.camera.cadrer(at.boite_visible())
	at.camera.lacet = deg_to_rad(lacet)
	at.camera.tangage = deg_to_rad(tangage)
	at.camera.appliquer()


func _redessiner() -> void:
	for i in 3:
		await physics_frame
	await _attendre(8)


func _parcours() -> void:
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	DirAccess.make_dir_recursive_absolute(PLANS)
	Input.warp_mouse(Vector2(1598, 898))
	Partie.choisir_plan("res://vaisseaux/sterne.plan.json")
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.dossier_vaisseaux = PLANS
	at.case_neutre.button_pressed = false
	at.case_poussees.button_pressed = false
	at.case_fils.button_pressed = false
	at.case_cg.button_pressed = false
	at.bulle.visible = false
	_vue(at, -140.0, -20.0)
	await _attendre(10)
	await _capture("01_sterne_peint")
	at.peindre(null)
	await _redessiner()
	await _capture("02_sterne_sans_peinture_chaque_matiere")
	at.case_matieres.button_pressed = true
	await _redessiner()
	await _capture("03_vue_matieres")
	at.case_matieres.button_pressed = false
	# la fiche d'un morceau de fuselage
	var lisses: Array = []
	for e in at.edition.armature(Armature.PANNEAU):
		var id := String(e["id"])
		if String(Armature.reglages_complets(Armature.PANNEAU, e.get("reglages", {}))["forme"]) == "lisse" \
				and String(e.get("reglages", {}).get("matiere", "aluminium_lithium")) == "aluminium_lithium":
			lisses.append(id)
	if not lisses.is_empty():
		at.choisir("ajout", String(lisses[0]))
		await _redessiner()
		await _capture("04_fiche_morceau_de_fuselage")
		at.deselectionner()
	# tout le fuselage dans chaque matière (pas enregistré)
	var n := 0
	for m in ["aluminium", "titane", "acier", "composite_carbone"]:
		for id in lisses:
			at.edition.regler(String(id), "matiere", m)
			n += 1
		await _redessiner()
		_vue(at, -140.0, -20.0)
		await _attendre(6)
		await _capture("05_fuselage_" + m)
	for i in n + 1:
		at.edition.annuler()
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	quit(0)
