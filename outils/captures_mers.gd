extends SceneTree
## Captures de l'étape 4 des planètes (06/12/2026) : continents et mers.
##   xvfb-run godot --rendering-driver opengl3 --path . --script res://outils/captures_mers.gd -- <dossier>
## Pour une planète « mers et continents », un monde-océan et une planète gelée trouvés près de la maison :
## vue de loin (continents), vue de 4 km au-dessus d'un rivage face à l'étoile (reflet sur la mer), posé
## sur la plage, et vaisseau qui flotte sur la mer.

const Planetes = preload("res://scripts/galaxie/planetes.gd")

var jeu
var dossier := "user://captures_mers"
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


## Un point du rivage éclairé par l'étoile basse (hauteur de l'étoile entre 12° et 35°) : [terre, mer].
func _rivage(s: Vector3) -> Array:
	var l = jeu.lumiere
	var mer: float = l.niveau_mer
	var pas := 150000.0 / float(l.rayon)
	for i in 20000:
		var zf := 1.0 - (2.0 * i + 1.0) / 20000.0
		var rf := sqrt(maxf(0.0, 1.0 - zf * zf))
		var d := Vector3(rf * cos(i * 2.39996323), zf, rf * sin(i * 2.39996323))
		var el := d.dot(s)
		if el < 0.2 or el > 0.57:
			continue
		if _prof(d) > 0.0 or _h(d) < mer + 20.0:
			continue
		# vers l'étoile (la mer sera entre nous et le reflet)
		var t := (s - d * s.dot(d)).normalized()
		var dm := (d + t * pas).normalized()
		if _prof(dm) < 30.0:
			continue
		# on resserre sur le rivage
		var a := d
		var b := dm
		for k in 30:
			var m := (a + b).normalized()
			if _prof(m) <= 0.0:
				a = m
			else:
				b = m
		return [a, t]
	return []


func _placer(d_sol: Vector3, altitude: float, regard_sol: Vector3) -> void:
	var v = jeu.vaisseau
	var d := _physique(d_sol).normalized()
	var r: float = v.rayon_planete + maxf(_h(d_sol), jeu.lumiere.niveau_mer) + altitude
	v.px = d.x * r
	v.py = d.y * r
	v.pz = d.z * r
	var vs: Vector3 = v.vitesse_sol(v.px, v.py, v.pz)
	v.vx = vs.x
	v.vy = vs.y
	v.vz = vs.z
	v._lire_vitesse()
	v.orientation = Quaternion(Basis.looking_at(_physique(regard_sol).normalized(), d))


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
	var voulus := [Planetes.TERRE, Planetes.OCEAN, Planetes.GELEE]
	var trouves := {}
	for e in g.etoiles_autour(g.maison, 20.0, 0.7):
		if e.has("compagnon"):
			continue
		var s := Planetes.systeme(e, int(g.graine))
		for k in s.size():
			var t := String(s[k]["type"])
			if voulus.has(t) and not trouves.has(t) and float(s[k]["pression"]) > 0.05 and float(s[k]["pression"]) < 20.0 \
					and (t == Planetes.OCEAN or Planetes.profondeur_eau(s[k]) < 6000.0 * Planetes.facteur_relief(s[k])):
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
		print("%s : %s, %.2f Terre, %.2f bar, %.0f °C, eau étalée %.0f m, niveau %.0f m, mer %.0f %%" % [t, p["nom"], float(p["masse"]),
			float(p["pression"]), float(p["temperature"]) - 273.15, Planetes.profondeur_eau(p), float(p.get("niveau_mer", 0.0)),
			100.0 * float(p.get("part_mer", 0.0))])
		var v = jeu.vaisseau
		var s := _vers_etoile_sol(p)
		# 1. de loin : toute la planète éclairée de côté
		var w := s.cross(Vector3.UP).normalized()
		var haut := (s * 0.7 + w * 0.714).normalized()
		_placer(haut, v.rayon_planete * 1.6, (-haut * 0.95 + s.cross(haut).normalized() * 0.3).normalized())
		_vue(false)
		jeu.en_pause = true
		await _capture("%s_de_loin" % nom, 90)
		if not bool(p.get("mer_liquide", false)) and t != Planetes.GELEE:
			continue
		var rv := _rivage(s)
		if rv.is_empty():
			print("pas de rivage éclairé trouvé")
			continue
		var cote: Vector3 = rv[0]
		var vers: Vector3 = rv[1]
		# 2. à 4 km au-dessus du rivage, face à l'étoile, un peu vers le bas
		jeu.en_pause = false
		_placer(cote, 4000.0, (vers - cote * 0.18).normalized())
		_vue(true)
		jeu.en_pause = true
		await _capture("%s_rivage_4km_cockpit" % nom, 90)
		# 3. à 300 m, vue extérieure
		jeu.en_pause = false
		_placer((cote - vers * (2000.0 / float(jeu.lumiere.rayon))).normalized(), 300.0, (vers - cote * 0.12).normalized())
		_vue(false)
		jeu.en_pause = true
		await _capture("%s_rivage_300m" % nom, 90)
		if t == Planetes.GELEE:
			continue
		# 4. posé sur l'eau, à 1 km du rivage : il flotte
		jeu.en_pause = false
		var large := (cote + vers * (1500.0 / float(jeu.lumiere.rayon))).normalized()
		v.poser_au_sol(large, (vers.cross(large)).normalized())
		jeu.gaz = 0.0
		for i in 60:
			await process_frame
		print("flotte : coque mouillée %.0f %%, écrasé %s" % [100.0 * v.dans_eau, str(v.ecrase)])
		jeu.en_pause = true
		_vue(false)
		await _capture("%s_flotte" % nom, 60)
	quit()
