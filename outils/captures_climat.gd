extends SceneTree
## Captures de l'étape 5 des planètes (08/12/2026) : climat, rivières, ruisseaux, lacs, couleurs du sol.
##   xvfb-run godot --rendering-driver opengl3 --path . --script res://outils/captures_climat.gd -- <dossier>
## Une planète « mers et continents » trouvée près de la maison : vue de loin (forêts, déserts, neige), une
## grande rivière vue d'en haut puis de près, un lac, posé sur le lac (il flotte), un ruisseau de près.

const Planetes = preload("res://scripts/galaxie/planetes.gd")

var jeu
var dossier := "user://captures_climat"
var n := 1


func _initialize() -> void:
	_faire.call_deferred()


func _capture(nom: String, images := 40) -> void:
	for i in images:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := dossier.path_join("%02d_%s.png" % [n, nom])
	root.get_texture().get_image().save_png(chemin)
	print("capture : ", chemin)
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
	# 1. de loin
	var w := s.cross(Vector3.UP).normalized()
	var haut := (s * 0.75 + w * 0.66).normalized()
	_placer(haut, v.rayon_planete * 1.4, (-haut * 0.95 + s.cross(haut).normalized() * 0.3).normalized())
	_vue(false)
	jeu.en_pause = true
	await _capture("de_loin", 120)
	# 2. une grande rivière
	var riv: PackedFloat64Array = a.points_rivieres(200.0, 40)
	var i := _eclaire(riv, 6, s)
	if i >= 0:
		var d := Vector3(riv[i * 6], riv[i * 6 + 1], riv[i * 6 + 2])
		print("rivière : débit %.0f m³/s, surface %.0f m, sol %.0f m" % [riv[i * 6 + 3], riv[i * 6 + 4], riv[i * 6 + 5]])
		var t := _tangente(d, s)
		jeu.en_pause = false
		_placer((d - t * (6000.0 / float(jeu.lumiere.rayon))).normalized(), 2500.0, (t - d * 0.35).normalized())
		_vue(true)
		jeu.en_pause = true
		await _capture("riviere_2500m_cockpit", 150)
		jeu.en_pause = false
		_placer((d - t * (800.0 / float(jeu.lumiere.rayon))).normalized(), 150.0, (t - d * 0.2).normalized())
		_vue(false)
		jeu.en_pause = true
		await _capture("riviere_150m", 150)
	# 3. un lac
	var lacs: PackedFloat64Array = a.points_lacs(60)
	var j := _eclaire(lacs, 4, s)
	if j >= 0:
		var d := Vector3(lacs[j * 4], lacs[j * 4 + 1], lacs[j * 4 + 2])
		var t := _tangente(d, s)
		jeu.en_pause = false
		_placer((d - t * (15000.0 / float(jeu.lumiere.rayon))).normalized(), 3000.0, (t - d * 0.2).normalized())
		_vue(true)
		jeu.en_pause = true
		await _capture("lac_3km_cockpit", 150)
		jeu.en_pause = false
		v.poser_au_sol(d, t.cross(d).normalized())
		jeu.gaz = 0.0
		for k in 60:
			await process_frame
		print("posé sur le lac : coque mouillée %.0f %%, écrasé %s, niveau %.0f m" % [100.0 * v.dans_eau, str(v.ecrase), v.niveau_mer])
		jeu.en_pause = true
		_vue(false)
		await _capture("flotte_sur_le_lac", 80)
	# 4. un ruisseau de près (dans la case d'une rivière éclairée)
	var rs := PackedFloat64Array()
	for k in riv.size() / 6:
		var dk := Vector3(riv[k * 6], riv[k * 6 + 1], riv[k * 6 + 2])
		if dk.dot(s) > 0.3 and dk.dot(s) < 0.8:
			rs = a.points_ruisseaux(PackedFloat64Array([dk.x, dk.y, dk.z]), 1)
			if not rs.is_empty():
				break
	if not rs.is_empty():
		var d := Vector3(rs[0], rs[1], rs[2])
		print("ruisseau : débit %.2f m³/s, %.2f m d'eau" % [rs[3], rs[4] - rs[5]])
		var t := _tangente(d, s)
		jeu.en_pause = false
		_placer((d - t * (40.0 / float(jeu.lumiere.rayon))).normalized(), 12.0, (t - d * 0.3).normalized())
		_vue(false)
		jeu.en_pause = true
		await _capture("ruisseau_12m", 200)
		jeu.en_pause = false
		v.poser_au_sol((d - t * (25.0 / float(jeu.lumiere.rayon))).normalized(), t)
		jeu.gaz = 0.0
		for k in 40:
			await process_frame
		jeu.en_pause = true
		_vue(true)
		await _capture("pose_au_bord_du_ruisseau_cockpit", 120)
	quit()
