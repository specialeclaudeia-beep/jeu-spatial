extends SceneTree
## Captures d'écran de l'étape G de HELIOS-9 (les mesures du moteur HEL-Lang) : la scène de mesure pendant qu'elle
## tourne, puis son tableau final. Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1280x720x24" Godot --rendering-driver opengl3 --path . -s outils/captures_helios9_etapeG.gd -- <dossier>
## Les images sont écrites dans <dossier> (par défaut user://captures_helios9_etapeG/). Le compte rendu des mesures
## est aussi copié là (mesures.md).

const Partie = preload("res://scripts/partie.gd")

var dossier := "user://captures_helios9_etapeG/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(dossier)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	_parcours.call_deferred()


func _capture(nom: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(dossier + nom + ".png")
	print("capture : ", dossier + nom + ".png")


func _parcours() -> void:
	var m: Control = load(Partie.SCENE_MESURE_HELIOS9).instantiate()
	root.add_child(m)
	# pendant : on attend que la série B ait commencé
	var t0 := Time.get_ticks_msec()
	while m.resultats.size() < 8 and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	await _capture("1-mesures-en-cours")
	while not m.fini and Time.get_ticks_msec() - t0 < 600000:
		await process_frame
	m._texte.scroll_following = false
	m._texte.scroll_to_line(0)
	for i in 3:
		await process_frame
	await _capture("2-mesures-finies")
	# le bas du tableau (série B saturée, série C) : défiler jusqu'en bas
	m._texte.scroll_to_line(m._texte.get_line_count() - 1)
	for i in 3:
		await process_frame
	await _capture("3-mesures-fin-du-tableau")
	var w := FileAccess.open(dossier + "mesures.md", FileAccess.WRITE)
	if w != null:
		w.store_string(m.texte_markdown())
		w.close()
	quit(0)
