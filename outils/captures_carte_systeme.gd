extends SceneTree
## Captures de la carte du système (F10) et des lunes (06/12/2026) :
##   godot --path . --script res://outils/captures_carte_systeme.gd -- <dossier>

const Planetes = preload("res://scripts/galaxie/planetes.gd")

var jeu
var dossier := "user://captures_carte_systeme"
var n := 1


func _initialize() -> void:
	_faire.call_deferred()


func _capture(nom: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := dossier.path_join("%02d_%s.png" % [n, nom])
	root.get_texture().get_image().save_png(chemin)
	print("capture : ", chemin)
	n += 1


func _faire() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0]
	DirAccess.make_dir_recursive_absolute(dossier)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	jeu = load("res://scenes/jeu.tscn").instantiate()
	root.add_child(jeu)
	for i in 30:
		await process_frame
	# 1-2. La maison : le Soleil, sa compagne, la Terre ; puis la Terre et la Lune
	jeu.ouvrir_carte_systeme()
	var c = jeu.carte_systeme
	await _capture("maison_tout_le_systeme")
	for k in c.corps.size():
		if c.corps[k]["nom"] == "Terre":
			c.choisir(k, true)
	await _capture("maison_la_terre_et_la_lune")
	jeu.fermer_carte_systeme()
	# L'écran du milieu du cockpit en mode carte (F11), à la maison
	jeu.ecran_carte = true
	jeu.vue_interieure = true
	jeu._appliquer_vue()
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	var ec: Dictionary = jeu.ecrans.ecrans.get("Ecran_centre", {})
	if not ec.is_empty():
		var img: Image = (ec["viewport"] as SubViewport).get_texture().get_image()
		img.save_png(dossier.path_join("%02d_ecran_cockpit_carte.png" % n))
		print("capture : écran du cockpit")
		n += 1
	jeu.ecran_carte = false
	# 3-5. Une étoile avec une géante et ses lunes
	var g = jeu.galaxie
	var choix := {}
	var i_g := -1
	for e in g.etoiles_autour(g.maison, 20.0, 0.6):
		if e.has("compagnon"):
			continue
		var s := Planetes.systeme(e, int(g.graine))
		for k in s.size():
			if s[k]["type"] == Planetes.GEANTE_GAZ and (s[k]["lunes"] as Array).size() >= 4 and s.size() >= 5:
				choix = e
				i_g = k
				break
		if not choix.is_empty():
			break
	print("étoile : ", choix.get("nom", "?"))
	jeu.ouvrir_carte_galaxie()
	jeu.carte_galaxie.choisir(choix)
	jeu.carte_galaxie.bouton_systeme.pressed.emit()
	for i in 3:
		await process_frame
	c = jeu.carte_systeme
	await _capture("autre_etoile_tout_le_systeme")
	var nom_g := String(Planetes.systeme(choix, int(g.graine))[i_g]["nom"])
	for k in c.corps.size():
		if c.corps[k]["nom"] == nom_g:
			c.choisir(k, true)
	await _capture("geante_et_ses_lunes")
	for k in c.corps.size():
		if c.corps[k]["genre"] == "lune" and String(c.corps[k]["nom"]).begins_with(nom_g):
			c.choisir(k, false)
			break
	await _capture("fiche_d_une_lune")
	quit()
