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
			c.zoomer_sur_vaisseau(25.0 * Galaxie.ANNEE_LUMIERE_PC)
			if c.etoiles_vues.size() > 0:
				c.choisir(c.etoiles_vues[c.etoiles_vues.size() / 3]["e"])
			await _capture(dossier.path_join("%02d_voie_lactee_50_al_etoile_choisie.png" % n))
			n += 1
		c.queue_free()
		await process_frame
	quit()
