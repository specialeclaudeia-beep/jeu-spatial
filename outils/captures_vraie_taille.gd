extends SceneTree
## Captures du fil « Donner aux planètes leur vraie taille » (06/12/2026) :
##   godot --path . --script res://outils/captures_vraie_taille.gd -- <dossier>

var jeu
var dossier := "user://captures_vraie_taille"
var n := 1


func _initialize() -> void:
	_faire.call_deferred()


func _capture(nom: String) -> void:
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := dossier.path_join("%02d_%s.png" % [n, nom])
	root.get_texture().get_image().save_png(chemin)
	print("capture : ", chemin, "   altitude ", jeu.vaisseau.altitude())
	n += 1


## Place le vaisseau en p (m, repère de la physique), immobile ou à la vitesse donnée, nez vers « devant ».
func _placer(p: Vector3, devant: Vector3, haut: Vector3, vitesse := Vector3.ZERO) -> void:
	var v = jeu.vaisseau
	v.px = p.x
	v.py = p.y
	v.pz = p.z
	v.vx = vitesse.x
	v.vy = vitesse.y
	v.vz = vitesse.z
	v._lire_vitesse()
	v.orientation = Quaternion(Basis.looking_at(devant.normalized(), haut.normalized()))
	v.omega = Vector3.ZERO


func _vue(interieure: bool, tete := Vector2.ZERO) -> void:
	jeu.vue_interieure = interieure
	jeu._appliquer_vue()
	jeu.tete = tete
	if jeu.hud:
		jeu.hud.visible = false
	jeu.aide_visible = false
	jeu.aide.visible = false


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
	var R: float = jeu.vaisseau.rayon_planete
	var v = jeu.vaisseau
	var s: Vector3 = jeu.LumiereJeu.VERS_SOLEIL.normalized()
	# 1-2. (d'abord : plus tard, le vaisseau passe près de la Lune et compte depuis elle) Au sol, devant le hangar.
	jeu._poser_devant_hangar()
	_vue(false, Vector2(0.05, 2.2))
	await _capture("au_sol_devant_le_hangar_dehors")
	_vue(true)
	await _capture("au_sol_devant_le_hangar_cockpit")
	# 3-4. Orbite de 250 km, côté jour : l'horizon courbe et le fin liseré bleu de l'air.
	var haut := Vector3(0.75, 0.15, 0.64).normalized()   # entre le Soleil et nous : sol éclairé de biais
	var r := R + 250000.0
	var devant := haut.cross(Vector3.UP).normalized()
	var vit := devant * sqrt(jeu.vaisseau.gm / r)
	var bas := devant.rotated(haut.cross(devant).normalized(), deg_to_rad(-14.0))
	_placer(haut * r, bas, haut, vit)
	_vue(false, Vector2(-0.12, 0.0))
	await _capture("orbite_250km_dehors")
	_placer(haut * r, bas, haut, vit)
	_vue(true)
	await _capture("orbite_250km_cockpit")
	# 5. La Terre entière, de 36 000 km (orbite géostationnaire).
	var loin := Vector3(0.55, 0.25, 0.8).normalized()
	_placer(loin * (R + 3.6e7), -loin, Vector3.UP)
	_vue(false, Vector2(0.0, 0.0))
	await _capture("terre_entiere_36000km")
	# 6. La Lune vue depuis l'orbite basse.
	var pl: PackedFloat64Array = jeu.lumiere.pos_lune
	var vers_lune := Vector3(pl[0], pl[1], pl[2]).normalized()
	var h2 := vers_lune.cross(Vector3.UP).normalized()
	_placer(h2 * r, vers_lune, h2, vers_lune.cross(h2).normalized() * sqrt(jeu.vaisseau.gm / r))
	_vue(true)
	await _capture("lune_vue_de_l_orbite_cockpit")
	# 7. La Lune de près (10 000 km de son centre, du côté du Soleil).
	pl = jeu.lumiere.pos_lune
	var cote := (s * 0.8 + Vector3(0.0, 0.0, 0.6)).normalized()
	var pres := Vector3(pl[0], pl[1], pl[2]) + cote * 1.0e7
	_placer(pres, -cote, Vector3.UP)
	_vue(false, Vector2(0.0, 0.0))
	await _capture("lune_a_10000km")
	quit()
