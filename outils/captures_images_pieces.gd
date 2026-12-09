extends SceneTree
## Captures du catalogue en IMAGES (09/12/2026) : les pièces à poser montrées par leur image ; un clic
## montre leur nom et leurs stats. Fait aussi une planche de toutes les images.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_images_pieces.gd -- <dossier>

const Partie = preload("res://scripts/partie.gd")
const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const Vignettes = preload("res://scripts/atelier/vignettes.gd")

var dossier := "user://captures_images_pieces/"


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


func _bouton(at, genre: String, k: int) -> Button:
	return at._boutons_pieces[Vignettes.cle(genre, k)][0]


func _parcours() -> void:
	Input.warp_mouse(Vector2(1598, 898))
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.camera.cadrer(at.boite_vaisseau())
	at.camera.vue("trois_quarts")
	# attendre que toutes les images soient faites (une par image du jeu)
	var t0 := Time.get_ticks_msec()
	while at.vignettes._en_cours or not at.vignettes._a_faire.is_empty():
		await process_frame
	print("images faites en %d ms" % (Time.get_ticks_msec() - t0))
	await _attendre(6)
	await _capture("01_catalogue_en_images")
	# un clic sur le moteur ionique moyen : sa carte
	for k in Pieces.PROPOSITIONS.size():
		if Pieces.PROPOSITIONS[k][2] == "moteur_ionique" and float(Pieces.PROPOSITIONS[k][3].get("poussee_kn", 0.0)) == 200.0:
			var b := _bouton(at, "modele", k)
			b.button_pressed = true
			b.pressed.emit()
	await _attendre(6)
	await _capture("02_clic_moteur_nom_et_stats")
	# défiler jusqu'aux capteurs, clic sur l'altimètre radar
	for k in Pieces.PROPOSITIONS.size():
		if Pieces.PROPOSITIONS[k][2] == "altimetre_radar":
			var b := _bouton(at, "modele", k)
			b.button_pressed = true
			b.pressed.emit()
			await _attendre(2)
			(at.grille_pieces.get_parent() as ScrollContainer).ensure_control_visible(b)
	await _attendre(6)
	await _capture("03_clic_capteur")
	# une coque lisse (armature)
	(at.grille_pieces.get_parent() as ScrollContainer).scroll_vertical = 0
	var b2 := _bouton(at, "modele_armature", 9)
	b2.button_pressed = true
	b2.pressed.emit()
	await _attendre(6)
	await _capture("04_clic_coque_lisse")
	# « Poser » : la pièce suit la souris
	at.carte_poser.pressed.emit()
	await _attendre(4)
	# la recherche filtre les images
	at.fermer_carte_catalogue()
	at.recherche.text = "propulseur"
	at.remplir_catalogue()
	await _attendre(6)
	await _capture("05_recherche_propulseur")
	# planche de toutes les images, avec leur nom
	var cles := []
	for k in Armature.PROPOSITIONS.size():
		cles.append(["modele_armature", k])
	for k in Pieces.PROPOSITIONS.size():
		cles.append(["modele", k])
	var col := 9
	var planche := Image.create(128 * col, 128 * int(ceil(cles.size() / float(col))), false, Image.FORMAT_RGB8)
	planche.fill(Color(0.08, 0.09, 0.11))
	for i in cles.size():
		var tex: Texture2D = at.vignettes.texture(cles[i][0], cles[i][1])
		if tex != null:
			var img := tex.get_image()
			img.convert(Image.FORMAT_RGB8)
			planche.blit_rect(img, Rect2i(0, 0, 128, 128), Vector2i((i % col) * 128, (i / col) * 128))
	planche.save_png(dossier + "06_planche_toutes_les_images.png")
	print("capture : ", dossier + "06_planche_toutes_les_images.png")
	quit()
