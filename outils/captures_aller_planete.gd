extends SceneTree
## Captures de l'étape 3 des planètes (06/12/2026) : aller sur des planètes d'autres étoiles.
##   godot --path . --script res://outils/captures_aller_planete.gd -- <dossier>
## Pour chaque sorte de planète trouvée près de la maison : vue depuis l'orbite, puis posé au sol.

const Planetes = preload("res://scripts/galaxie/planetes.gd")

var jeu
var dossier := "user://captures_aller_planete"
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


## Direction de l'étoile vue du centre de la planète, dans son repère tournant (celui du sol).
func _vers_etoile_sol(p: Dictionary) -> Vector3:
	var v = jeu.vaisseau
	var c := Planetes.position(p, v.temps_univers)
	var q: PackedFloat64Array = jeu.reperes.sys_axes_vers_planete(PackedFloat64Array([-c[0], -c[1], -c[2]]))
	var a: float = v.angle_planete
	return Vector3(cos(a) * q[0] - sin(a) * q[2], q[1], sin(a) * q[0] + cos(a) * q[2]).normalized()


func _vers_etoile_repere(p: Dictionary) -> Vector3:
	var c := Planetes.position(p, jeu.vaisseau.temps_univers)
	var q: PackedFloat64Array = jeu.reperes.sys_axes_vers_planete(PackedFloat64Array([-c[0], -c[1], -c[2]]))
	return Vector3(q[0], q[1], q[2]).normalized()


func _vue(interieure: bool) -> void:
	jeu.vue_interieure = interieure
	jeu._appliquer_vue()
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
	if jeu.get("hud") != null:
		jeu.hud.visible = false
	jeu.aide_visible = false
	jeu.aide.visible = false
	var g = jeu.galaxie
	var voulus := [Planetes.DESERT, Planetes.TERRE, Planetes.OCEAN, Planetes.TITAN, Planetes.GELEE, Planetes.SANS_AIR, Planetes.GEANTE_GAZ]
	var trouves := {}
	for e in g.etoiles_autour(g.maison, 20.0, 0.7):
		if e.has("compagnon"):
			continue
		var s := Planetes.systeme(e, int(g.graine))
		for k in s.size():
			var t := String(s[k]["type"])
			if voulus.has(t) and not trouves.has(t):
				trouves[t] = [e, k]
	for t in voulus:
		if not trouves.has(t):
			continue
		var e: Dictionary = trouves[t][0]
		var k: int = trouves[t][1]
		jeu.en_pause = false
		jeu.sauter_vers_planete(String(e["id"]), k)
		for i in 3:
			await process_frame
		var p: Dictionary = jeu.reperes.planete_visitee()
		var nom := String(p["nom"]).replace(" ", "_")
		print("%s : %s (%s), %.2f Terre, %.3f bar, %.0f °C, étoile %.0f K" % [t, p["nom"], e["type"], float(p["masse"]),
			float(p["pression"]), float(p["temperature"]) - 273.15, float(e["temperature"])])
		# 1. depuis l'orbite : le vaisseau au-dessus du côté éclairé, l'étoile de côté
		var v = jeu.vaisseau
		var s := _vers_etoile_repere(p)
		var w := s.cross(Vector3.UP).normalized()
		if w.length() < 0.1:
			w = s.cross(Vector3.RIGHT).normalized()
		var haut := (s * 0.5 + w * 0.866).normalized()
		var r: float = sqrt(v.px * v.px + v.py * v.py + v.pz * v.pz)
		r = v.rayon_planete + maxf((r - v.rayon_planete) * 3.0, v.rayon_planete * 0.25)
		v.px = haut.x * r
		v.py = haut.y * r
		v.pz = haut.z * r
		var vers_centre := -haut
		var regard := (vers_centre * 0.8 + s.cross(haut).normalized() * 0.6).normalized()
		v.orientation = Quaternion(Basis.looking_at(regard, haut))
		v.vx = 0.0
		v.vy = 0.0
		v.vz = 0.0
		v._lire_vitesse()
		_vue(false)
		jeu.en_pause = true
		await _capture("%s_orbite" % nom, 60)
		if not bool(p["sol"]):
			continue
		# 2. posé au sol, l'étoile à 25° au-dessus de l'horizon, nez à 60° de sa direction
		jeu.en_pause = false
		var ss := _vers_etoile_sol(p)
		var ww := ss.cross(Vector3.UP).normalized()
		if ww.length() < 0.1:
			ww = ss.cross(Vector3.RIGHT).normalized()
		var h := (ss * cos(deg_to_rad(65.0)) + ww * sin(deg_to_rad(65.0))).normalized()
		var azimut := (ss - h * ss.dot(h)).normalized()
		var avant := azimut.rotated(h, deg_to_rad(60.0))
		v.poser_au_sol(h, avant)
		jeu.gaz = 0.0
		for i in 20:
			await process_frame
		jeu.en_pause = true
		_vue(false)
		await _capture("%s_au_sol" % nom, 60)
		_vue(true)
		await _capture("%s_cockpit" % nom, 40)
	quit()
