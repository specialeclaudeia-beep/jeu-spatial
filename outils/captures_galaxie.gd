extends SceneTree
## Captures de la carte de la galaxie (fil « Créer la galaxie du jeu ») :
##   godot --path . --script res://outils/captures_galaxie.gd -- <dossier>

const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const CarteGalaxie = preload("res://scripts/galaxie/carte_galaxie.gd")


func _initialize() -> void:
	_faire.call_deferred()


func _capture(chemin: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(chemin)
	print("capture : ", chemin)


func _faire() -> void:
	var args := OS.get_cmdline_user_args()
	var dossier: String = args[0] if args.size() > 0 else "user://captures_galaxie"
	DirAccess.make_dir_recursive_absolute(dossier)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	var n := 1
	for graine in [Galaxie.VOIE_LACTEE, 777, 31337]:
		var g = Galaxie.creer(graine)
		var c = CarteGalaxie.new()
		c.galaxie = g
		c.placer(g.maison, g.maison, 0.0)
		root.add_child(c)
		await _capture(dossier.path_join("%02d_galaxie_%d.png" % [n, graine]))
		n += 1
		if graine == Galaxie.VOIE_LACTEE:
			c.zoomer_sur_vaisseau(500.0 * Galaxie.ANNEE_LUMIERE_PC)
			await _capture(dossier.path_join("%02d_voie_lactee_1000_al.png" % n))
			n += 1
			c.zoomer_sur_vaisseau(12.0 * Galaxie.ANNEE_LUMIERE_PC)
			for s in c.etoiles_vues:
				if s["e"]["nom"] == "Sirius":
					c.choisir(s["e"])
			await _capture(dossier.path_join("%02d_voie_lactee_24_al_sirius.png" % n))
			n += 1
		c.queue_free()
		await process_frame
	# le ciel dans le jeu : à la maison, puis à 190 années-lumière (saut d'essai vers une étoile inventée)
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	root.add_child(jeu)
	for i in 30:
		await process_frame
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	jeu.tete = Vector2(0.6, 2.5)
	jeu.hud.visible = false
	for i in 10:
		await process_frame
	await _capture(dossier.path_join("%02d_ciel_maison.png" % n))
	n += 1
	var g = jeu.galaxie
	var loin: Array = g.etoiles_autour(PackedFloat64Array([g.maison[0] + 60.0, g.maison[1], g.maison[2]]), 6.0, 0.5)
	jeu.sauter_vers_etoile(loin[0]["id"])
	for i in 900:
		await process_frame
		if jeu.ciel_galaxie.actif:
			break
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	jeu.hud.visible = false
	jeu.tete = Vector2(0.3, -0.6)   # dos à l'étoile : on regarde le ciel
	for i in 120:
		await process_frame
	await _capture(dossier.path_join("%02d_ciel_a_190_al.png" % n))
	n += 1
	jeu.queue_free()
	await process_frame
	quit()
