extends SceneTree
## Captures de l'étape 6 des planètes (09/12/2026) : les forêts (de vrais arbres posés sur le sol).
##   xvfb-run godot --rendering-driver opengl3 --path . --script res://outils/captures_arbres.gd -- <dossier>
## La même planète que les captures du climat : une forêt vue à 1 200 m, 300 m, au ras des cimes, puis posé
## dans une clairière.

const Planetes = preload("res://scripts/galaxie/planetes.gd")

var jeu
var dossier := "user://captures_arbres"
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
	# une forêt au soleil (ni trop haut ni trop bas), sur la terre ferme
	var lieu := Vector3.ZERO
	for i in 40000:
		var zf := 1.0 - (2.0 * i + 1.0) / 40000.0
		var rf := sqrt(maxf(0.0, 1.0 - zf * zf))
		var d := Vector3(rf * cos(i * 2.39996323), zf, rf * sin(i * 2.39996323))
		var el := d.dot(s)
		if el < 0.35 or el > 0.6:
			continue
		var dd := PackedFloat64Array([d.x, d.y, d.z])
		var lc: PackedFloat64Array = a.lieu_climat(dd)
		if lc.size() > 7 and lc[7] > 0.8 and float(a.niveau_eau(dd)) < float(a.hauteur_sol(dd)) - 1.0:
			lieu = d
			break
	if lieu == Vector3.ZERO:
		print("pas de forêt au soleil trouvée")
		quit()
		return
	var t := _tangente(lieu, s)
	var cote := lieu.cross(t).normalized()
	var r: float = v.rayon_planete
	jeu.en_pause = true
	_vue(true)
	# 1. à 1 200 m, vers l'horizon, dos au soleil
	_placer(lieu, 1200.0, (-t * 0.9 - lieu * 0.35).normalized())
	await _capture("foret_1200m_cockpit", 90)
	# 2. à 300 m
	_placer(lieu, 300.0, (-t * 0.8 + cote * 0.3 - lieu * 0.45).normalized())
	await _capture("foret_300m_cockpit", 90)
	# 3. au ras des cimes (60 m au-dessus du sol)
	_placer(lieu, 60.0, (-t * 0.9 + cote * 0.4 - lieu * 0.12).normalized())
	await _capture("foret_60m_cockpit", 90)
	# 4. vue de l'extérieur, 25 m au-dessus du sol, entre les arbres
	_vue(false)
	_placer(lieu, 25.0, (-t + cote * 0.5).normalized())
	await _capture("entre_les_arbres_dehors", 90)
	# 5. posé : la lisière la plus proche (un endroit sans arbre à moins de 12 m)
	var an := lieu * (r + _h(lieu))
	var pose := lieu
	for k in 400:
		var ang := k * 2.39996323
		var dist := 15.0 + 2.0 * k
		var off := (t * cos(ang) + cote * sin(ang)) * dist
		var dd := (an + off).normalized()
		var p2 := dd * (r + _h(dd))
		var la: PackedFloat64Array = a.arbres_autour(PackedFloat64Array([p2.x, p2.y, p2.z]), 12.0, 5)
		if la.is_empty() and float(a.niveau_eau(PackedFloat64Array([dd.x, dd.y, dd.z]))) < _h(dd) - 1.0:
			pose = dd
			break
	jeu.en_pause = false
	var vers_foret := (lieu - pose)
	vers_foret = (vers_foret - pose * vers_foret.dot(pose))
	if vers_foret.length() < 1e-9:
		vers_foret = t
	v.poser_au_sol(pose, vers_foret.normalized())
	jeu.gaz = 0.0
	_vue(true)
	await _capture("pose_en_lisiere_cockpit", 150)
	print("posé : écrasé %s, au sol %s, troncs touchés %d, arbres dessinés %d" % [str(v.ecrase), str(v.au_sol), v.arbres_touches,
		jeu.lumiere.arbres.nb_arbres if jeu.lumiere.arbres else -1])
	quit()
