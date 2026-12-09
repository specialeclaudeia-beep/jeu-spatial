extends SceneTree
## Captures de l'étape 7 des planètes (09/12/2026) : les crevasses des glaciers.
##   xvfb-run godot --rendering-driver opengl3 --path . --script res://outils/captures_crevasses.gd -- <dossier>
## La même planète que les captures du climat et des forêts : un champ de crevasses vu à 400 m, 60 m, de tout près,
## puis posé au bord.

const Planetes = preload("res://scripts/galaxie/planetes.gd")

var jeu
var dossier := "user://captures_crevasses"
var n := 1


func _initialize() -> void:
	_faire.call_deferred()


func _capture(nom: String, images := 40) -> void:
	for i in images:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := dossier.path_join("%02d_%s.png" % [n, nom])
	root.get_texture().get_image().save_png(chemin)
	print("capture : ", chemin, "  (arbres dessinés : %d)" % (jeu.lumiere.arbres.nb_arbres if jeu.lumiere.arbres else -1))
	n += 1


## Direction de l'étoile dans le repère tournant de la planète (celui du sol).
func _vers_etoile_sol(p: Dictionary) -> Vector3:
	var v = jeu.vaisseau
	var c := Planetes.position(p, v.temps_univers)
	var q: PackedFloat64Array = jeu.reperes.sys_axes_vers_planete(PackedFloat64Array([-c[0], -c[1], -c[2]]))
	return _sol(Vector3(q[0], q[1], q[2])).normalized()


## Repère de la physique → repère du sol (tourné de l'angle de la planète), et l'inverse.
func _sol(q: Vector3) -> Vector3:
	var a: float = jeu.vaisseau.angle_planete
	return Vector3(cos(a) * q.x - sin(a) * q.z, q.y, sin(a) * q.x + cos(a) * q.z)


func _physique(g: Vector3) -> Vector3:
	var a: float = jeu.vaisseau.angle_planete
	return Vector3(cos(a) * g.x + sin(a) * g.z, g.y, -sin(a) * g.x + cos(a) * g.z)


func _vue(interieure: bool) -> void:
	jeu.vue_interieure = interieure
	jeu._appliquer_vue()
	if jeu.hud:
		jeu.hud.visible = false
	jeu.aide_visible = false
	jeu.aide.visible = false


func _h(d: Vector3) -> float:
	var l = jeu.lumiere
	return l.hauteur_sol_planete(d.x * l.rayon, d.y * l.rayon, d.z * l.rayon)


## Profondeur d'eau (ou de glace) sous la direction d.
func _prof(d: Vector3) -> float:
	return float(jeu.lumiere.planete.arbre.lieu_plaques(PackedFloat64Array([d.x, d.y, d.z]))[4])


func _arbre():
	return jeu.lumiere.planete.arbre


func _placer(d_sol: Vector3, altitude: float, regard_sol: Vector3) -> void:
	var v = jeu.vaisseau
	var d := _physique(d_sol).normalized()
	var l = jeu.lumiere
	var eau: float = l.niveau_eau_planete(d_sol.x * l.rayon, d_sol.y * l.rayon, d_sol.z * l.rayon)
	var r: float = v.rayon_planete + maxf(_h(d_sol), eau) + altitude
	v.px = d.x * r
	v.py = d.y * r
	v.pz = d.z * r
	var vs: Vector3 = v.vitesse_sol(v.px, v.py, v.pz)
	v.vx = vs.x
	v.vy = vs.y
	v.vz = vs.z
	v._lire_vitesse()
	v.orientation = Quaternion(Basis.looking_at(_physique(regard_sol).normalized(), d))


## Le meilleur point (rivière ou lac) éclairé par une étoile ni trop haute ni trop basse.
func _eclaire(pts: PackedFloat64Array, pas: int, s: Vector3, el_min := 0.25, el_max := 0.75) -> int:
	for i in pts.size() / pas:
		var d := Vector3(pts[i * pas], pts[i * pas + 1], pts[i * pas + 2])
		var el := d.dot(s)
		if el > el_min and el < el_max:
			return i
	return -1


func _tangente(d: Vector3, s: Vector3) -> Vector3:
	return (s - d * s.dot(d)).normalized()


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
	jeu.aide_visible = false
	jeu.aide.visible = false
	var g = jeu.galaxie
	var trouve := []
	for e in g.etoiles_autour(g.maison, 25.0, 0.7):
		if e.has("compagnon") or not trouve.is_empty():
			continue
		var sy := Planetes.systeme(e, int(g.graine))
		for k in sy.size():
			var p0: Dictionary = sy[k]
			if String(p0["type"]) == Planetes.TERRE and float(p0["pression"]) > 0.3 and float(p0["pression"]) < 5.0 \
					and float(p0["temperature"]) > 278.0 and float(p0["temperature"]) < 300.0:
				trouve = [e, k]
				break
	if trouve.is_empty():
		print("pas de planète « mers et continents » tempérée trouvée")
		quit()
		return
	jeu.en_pause = false
	jeu.sauter_vers_planete(String(trouve[0]["id"]), trouve[1])
	for i in 3:
		await process_frame
	var p: Dictionary = jeu.reperes.planete_visitee()
	print("%s : %.2f Terre, %.2f bar, %.0f °C, climat %s" % [p["nom"], float(p["masse"]), float(p["pression"]),
		float(p["temperature"]) - 273.15, str(p.get("climat", {}))])
	var v = jeu.vaisseau
	var s := _vers_etoile_sol(p)
	var a = _arbre()
	var T = load("res://scripts/tests_galaxie.gd")
	var c: Array = T.crevasse_trouvee(a, 400, s)
	var dl: PackedFloat64Array = c[0]
	if dl.is_empty():
		print("pas de crevasse au soleil trouvée (%d lignes)" % c[3])
		quit()
		return
	print("crevasse : %.1f m de profondeur, %d lignes" % [c[1], c[3]])
	var lieu := Vector3(dl[0], dl[1], dl[2])
	var t := _tangente(lieu, s)
	var cote := lieu.cross(t).normalized()
	var r: float = v.rayon_planete
	jeu.en_pause = true
	_vue(true)
	_placer(lieu, 400.0, (-t * 0.5 - lieu * 0.85).normalized())
	await _capture("crevasses_400m_cockpit", 90)
	_placer(lieu, 60.0, (-t * 0.4 - lieu * 0.9).normalized())
	await _capture("crevasses_60m_cockpit", 90)
	_vue(false)
	# de tout près, 6 m au-dessus, à 15 m de la crevasse, dos au soleil
	var d2 := (lieu * r + t * 15.0).normalized()
	_placer(d2, 6.0, (-t - lieu * 0.35).normalized())
	await _capture("crevasse_de_pres", 90)
	# posé à 12 m du bord
	jeu.en_pause = false
	var d3 := (lieu * r + t * 14.0).normalized()
	v.poser_au_sol(d3, -t)
	jeu.gaz = 0.0
	_vue(true)
	await _capture("pose_au_bord_cockpit", 150)
	print("posé : écrasé %s, au sol %s" % [str(v.ecrase), str(v.au_sol)])
	quit()
