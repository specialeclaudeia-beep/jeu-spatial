extends SceneTree
## Captures de l'étape 2 des planètes (planètes des autres étoiles, 06/12/2026) :
##   godot --path . --script res://outils/captures_planetes.gd -- <dossier>

const Planetes = preload("res://scripts/galaxie/planetes.gd")

var jeu
var dossier := "user://captures_planetes"
var n := 1


func _initialize() -> void:
	_faire.call_deferred()


func _capture(nom: String) -> void:
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := dossier.path_join("%02d_%s.png" % [n, nom])
	root.get_texture().get_image().save_png(chemin)
	print("capture : ", chemin)
	n += 1


func _vue(interieure: bool, tete := Vector2.ZERO) -> void:
	jeu.vue_interieure = interieure
	jeu._appliquer_vue()
	jeu.tete = tete
	if jeu.hud:
		jeu.hud.visible = false
	jeu.aide_visible = false
	jeu.aide.visible = false


func _placer(p: Vector3, devant: Vector3) -> void:
	var v = jeu.vaisseau
	v.px = p.x
	v.py = p.y
	v.pz = p.z
	v.vx = 0.0
	v.vy = 0.0
	v.vz = 0.0
	v._lire_vitesse()
	v.orientation = Quaternion(Basis.looking_at(devant.normalized(), Vector3.UP))
	v.omega = Vector3.ZERO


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
	var g = jeu.galaxie
	# une naine jaune ou orange proche, seule, avec une géante de gaz et au moins 4 planètes
	var choix := {}
	for e in g.etoiles_autour(g.maison, 20.0, 0.6):
		if e.has("compagnon"):
			continue
		var s := Planetes.systeme(e, int(g.graine))
		var geante := false
		for p in s:
			geante = geante or p["type"] == Planetes.GEANTE_GAZ
		if geante and s.size() >= 4 and float(e["temperature"]) > 4000.0:
			choix = e
			break
	if choix.is_empty():
		print("aucune étoile trouvée")
		quit()
		return
	print("étoile : ", choix["nom"])
	# 1. La carte F9 et la fiche de l'étoile avec ses planètes
	jeu.ouvrir_carte_galaxie()
	var c = jeu.carte_galaxie
	var p: PackedFloat64Array = g.position_etoile(choix, 0.0)
	c.centre = Vector2(p[0], p[1])
	c.demi = 3.0
	c._charger_etoiles()
	c.choisir(choix)
	await _capture("carte_f9_fiche_des_planetes")
	# 2. Saut d'essai : le ciel du système, les planètes en points brillants
	c.saut_demande.emit(String(choix["id"]))
	for i in 20:
		await process_frame
	var pl: Array = jeu.reperes.systemes[jeu.systeme_destination]["planetes"]
	var t: float = jeu.vaisseau.temps_univers
	# depuis l'orbite d'une planète intérieure (vers 1 UA), la géante de gaz : un point brillant, comme Jupiter vu de la Terre
	var k_g := 0
	var k_i := 0
	for k in pl.size():
		if pl[k]["type"] == Planetes.GEANTE_GAZ:
			k_g = k
	for k in pl.size():
		if float(pl[k]["a"]) < 0.6 * float(pl[k_g]["a"]):
			k_i = k
	var pg := Planetes.position(pl[k_g], t)
	# à 1 UA de l'étoile, sur la ligne étoile-géante : la géante est « pleine » (le Soleil dans notre dos)
	var oeil := Vector3(pg[0], pg[1], pg[2]).normalized() * 1.0 * Planetes.UA
	_placer(oeil, Vector3(pg[0], pg[1], pg[2]) - oeil)
	_vue(false, Vector2(0.0, 0.12))
	await _capture("geante_de_gaz_vue_d_1_UA_de_l_etoile")
	print(Planetes.resume(pl[k_g]), "  lux ", jeu.reperes.lux_planetes)
	# depuis l'orbite de la géante, vers l'étoile : les planètes intérieures autour d'elle
	var o2 := Vector3(pg[0], pg[1], pg[2]) * 1.01
	_placer(o2, (-o2).normalized())
	_vue(false, Vector2(0.0, 0.12))
	await _capture("l_etoile_et_ses_planetes_vues_de_la_geante")
	print("lux ", jeu.reperes.lux_planetes)
	quit()
