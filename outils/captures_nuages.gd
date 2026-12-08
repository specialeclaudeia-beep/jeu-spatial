extends SceneTree
## Captures du vent et des nuages (07/12/2026), sur la Terre de la maison.
##   xvfb-run -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --script res://outils/captures_nuages.gd -- <dossier>
## De loin (orbite), au-dessus des nuages, dedans, dessous (cockpit), et le couchant.

var jeu
var dossier := "user://captures_nuages"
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


func _placer(d_sol: Vector3, altitude: float, regard_sol: Vector3) -> void:
	var v = jeu.vaisseau
	var d := _physique(d_sol).normalized()
	var r: float = v.rayon_planete + maxf(_h(d_sol), 0.0) + altitude
	v.px = d.x * r
	v.py = d.y * r
	v.pz = d.z * r
	var vs: Vector3 = v.vitesse_sol(v.px, v.py, v.pz)
	v.vx = vs.x
	v.vy = vs.y
	v.vz = vs.z
	v._lire_vitesse()
	v.orientation = Quaternion(Basis.looking_at(_physique(regard_sol).normalized(), d))


## Couverture des nuages (même calcul que le dessin, en gros) pour chercher un endroit nuageux.
func _couvert(d: Vector3) -> float:
	var m = jeu.vaisseau.atmosphere.meteo
	var lat := asin(d.y)
	var monte := cos(PI * absf(lat) / m.phi_cellule)
	for s in m.systemes(jeu.vaisseau.temps_univers):
		var ang: float = d.angle_to(s[0]) * m.rayon / m.rayon_tourbillon
		monte += 1.4 * float(s[1]) * exp(-ang * ang)
	return monte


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
	var s := _sol((jeu.lumiere._atmo_s as Vector3).normalized())
	# 1. de loin : la planète de jour, vue de 12 000 km
	var w := s.cross(Vector3.UP).normalized()
	var haut := (s * 0.8 + w * 0.6).normalized()
	_placer(haut, 12.0e6, -haut)
	_vue(false)
	jeu.en_pause = true
	await _capture("orbite_12000km", 60)
	# 2. orbite basse (400 km) au-dessus d'une dépression, Soleil haut
	jeu.en_pause = false
	var meilleur := s
	var m_val := -INF
	for i in 4000:
		var zf := 1.0 - (2.0 * i + 1.0) / 4000.0
		var rf := sqrt(maxf(0.0, 1.0 - zf * zf))
		var d := Vector3(rf * cos(i * 2.39996323), zf, rf * sin(i * 2.39996323))
		if d.dot(s) < 0.6:
			continue
		var c := _couvert(d)
		if c > m_val:
			m_val = c
			meilleur = d
	var t := (s - meilleur * s.dot(meilleur)).normalized()
	_placer(meilleur, 400000.0, (-meilleur * 0.9 + t.cross(meilleur) * 0.45).normalized())
	_vue(false)
	jeu.en_pause = true
	await _capture("orbite_400km_depression", 60)
	# 3. à 11 km, au-dessus des nuages, Soleil derrière
	jeu.en_pause = false
	var cote := t.cross(meilleur).normalized()
	_placer(meilleur, 11000.0, (cote - meilleur * 0.12).normalized())
	_vue(false)
	jeu.en_pause = true
	await _capture("au_dessus_11km", 60)
	# 4. dans les nuages (4 km), cockpit
	jeu.en_pause = false
	_placer(meilleur, 4000.0, cote)
	_vue(true)
	jeu.en_pause = true
	await _capture("dedans_4km_cockpit", 60)
	# 5. sous les nuages (300 m au-dessus du sol), on regarde le ciel
	jeu.en_pause = false
	_placer(meilleur, 300.0, (cote + meilleur * 0.35).normalized())
	_vue(true)
	jeu.en_pause = true
	await _capture("dessous_300m_cockpit", 60)
	# 6. couchant : endroit où le Soleil est à 4° au-dessus de l'horizon, à 2 km, face au Soleil
	jeu.en_pause = false
	var ax := s.cross(meilleur).normalized()
	var couchant := s.rotated(ax, deg_to_rad(86.0)).normalized()
	var vers_s := (s - couchant * s.dot(couchant)).normalized()
	_placer(couchant, 2000.0, (vers_s + couchant * 0.05).normalized())
	_vue(false)
	jeu.en_pause = true
	await _capture("couchant_2km", 60)
	# 7. devant le hangar, ciel du départ
	jeu.en_pause = false
	var piste: Vector3 = load("res://scripts/piste.gd").CENTRE
	_placer(piste, 3.0, (load("res://scripts/piste.gd").AXE + piste * 0.4).normalized())
	_vue(true)
	jeu.en_pause = true
	await _capture("piste_cockpit", 60)
	print("vent ici : ", jeu.vaisseau.vent_vu_du_sol())
	quit()
