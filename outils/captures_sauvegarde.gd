extends SceneTree
## Captures d'écran de la sauvegarde du vol (06/12/2026) : un vol en orbite enregistré avec F5 → l'accueil et
## son bouton « Reprendre le vol » → le vol repris au même endroit.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_sauvegarde.gd -- <dossier>
## Le vol de ces captures va dans user://captures_vol.json (pas dans celui du joueur).

const Partie = preload("res://scripts/partie.gd")
const FICHIER := "user://captures_vol.json"

var dossier := "user://captures_sauvegarde/"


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
	# 1) un vol en orbite, vu de l'extérieur, ailes repliées : F5
	Partie.choisir_depart(Partie.DEPART_ORBITE)
	change_scene_to_file(Partie.SCENE_JEU)
	await _attendre(5)
	var jeu = current_scene
	jeu.sauvegarde_auto = false
	jeu.fichier_vol = FICHIER
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	jeu.vaisseau.ouvrir_ailes(false)
	await _attendre(150)
	jeu.sauver_vol(true)
	await _attendre(5)
	await _capture("01_jeu_F5_vol_enregistre")
	# 2) l'accueil : le bouton « Reprendre le vol » dit où et quand
	change_scene_to_file(Partie.SCENE_ACCUEIL)
	await _attendre(3)
	var acc = current_scene
	acc.fichier_vol = FICHIER
	acc.maj_bouton_reprendre()
	await _attendre(3)
	await _capture("02_accueil_reprendre_le_vol")
	# 3) le vol repris
	Partie.reprendre_vol(self, FICHIER)
	await _attendre(5)
	current_scene.sauvegarde_auto = false
	await _attendre(60)
	await _capture("03_vol_repris_au_meme_endroit")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FICHIER))
	quit()
