extends SceneTree
## Captures de l'étape C du chantier des astéroïdes (06/12/2026) : les anneaux des géantes.
##   godot --path . --script res://outils/captures_anneaux.gd -- <dossier>
## Une géante aux anneaux de glace (comme Saturne) : vue de haut, rasante, de dessous, puis dans l'anneau
## (les blocs de glace un par un). Puis une géante aux anneaux étroits, et une aux anneaux de poussière.

const Planetes = preload("res://scripts/galaxie/planetes.gd")
const Anneaux = preload("res://scripts/galaxie/anneaux.gd")
const Asteroides = preload("res://scripts/galaxie/asteroides.gd")

var jeu
var dossier := "user://captures_anneaux"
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


## Place le vaisseau en pos (repère de la planète, m), regardant vers cible, immobile.
func _placer(pos: Vector3, cible: Vector3, haut := Vector3.UP) -> void:
	var v = jeu.vaisseau
	v.px = pos.x
	v.py = pos.y
	v.pz = pos.z
	var regard := (cible - pos).normalized()
	if absf(regard.dot(haut)) > 0.98:
		haut = Vector3.RIGHT
	v.orientation = Quaternion(Basis.looking_at(regard, haut))
	v.vx = 0.0
	v.vy = 0.0
	v.vz = 0.0
	v._lire_vitesse()


## Comme _placer, mais avec la vitesse des blocs (orbite ronde) : le vaisseau vole avec eux.
func _placer_en_orbite(pos: Vector3, cible: Vector3, gm: float) -> void:
	_placer(pos, cible)
	var v = jeu.vaisseau
	var rho := Vector2(pos.x, pos.z).length()
	var vit := sqrt(gm / rho)
	var phi := atan2(-pos.z, pos.x)
	v.vx = -sin(phi) * vit
	v.vy = 0.0
	v.vz = -cos(phi) * vit
	v._lire_vitesse()


func _chercher(g, genre: String) -> Array:
	for e in g.etoiles_autour(g.maison, 40.0, 0.7):
		if e.has("compagnon"):
			continue
		var s := Planetes.systeme(e, int(g.graine))
		Asteroides.du_systeme(e, s, int(g.graine))
		for k in s.size():
			var an: Dictionary = s[k].get("anneaux", {})
			if not an.is_empty() and String(an["genre"]) == genre:
				return [e, k]
	return []


func _aller(g, genre: String) -> Dictionary:
	var t := _chercher(g, genre)
	if t.is_empty():
		print("pas de géante aux anneaux ", genre)
		return {}
	jeu.en_pause = false
	jeu.sauter_vers_planete(String(t[0]["id"]), int(t[1]))
	for i in 3:
		await process_frame
	var p: Dictionary = jeu.reperes.planete_visitee()
	print("%s : %s, anneaux %s" % [genre, p["nom"], Anneaux.fiche(p["anneaux"]).replace("\n", " | ")])
	return p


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
	_vue(false)
	var g = jeu.galaxie
	# --- anneaux de glace
	var p: Dictionary = await _aller(g, Anneaux.GLACE)
	if not p.is_empty():
		var an: Dictionary = p["anneaux"]
		var rp := Planetes.rayon_m(p)
		var s := _vers_etoile_repere(p)
		var s_plan := Vector3(s.x, 0.0, s.z).normalized()
		var cote := Vector3.UP.cross(s_plan).normalized()
		var hs := 1.0 if s.y >= 0.0 else -1.0
		# 1. de haut, côté éclairé, l'étoile derrière l'épaule : l'ombre de la planète sur l'anneau
		var pos := (s_plan * 0.6 + cote * 0.6 + Vector3.UP * hs * 0.9).normalized() * rp * 7.0
		_placer(pos, Vector3.ZERO)
		jeu.en_pause = true
		await _capture("glace_de_haut", 60)
		# 2. presque dans le plan (8°)
		jeu.en_pause = false
		pos = (cote + Vector3.UP * hs * 0.14).normalized() * rp * 5.0
		_placer(pos, Vector3.ZERO)
		jeu.en_pause = true
		await _capture("glace_rasant", 40)
		# 3. de dessous (côté nuit de l'anneau) : la lumière passe par les zones claires
		jeu.en_pause = false
		pos = (cote * 0.8 - s_plan * 0.3 - Vector3.UP * hs * 0.5).normalized() * rp * 6.0
		_placer(pos, Vector3.ZERO)
		jeu.en_pause = true
		await _capture("glace_de_dessous", 40)
		# 4. à 2 km au-dessus de l'anneau, dans la zone la plus épaisse, regard vers l'horizon de l'anneau
		var prof: PackedFloat32Array = an["profil"]
		var kmax := 0
		for k in prof.size():
			if prof[k] > prof[kmax]:
				kmax = k
		var r_b := float(an["r_int"]) + (kmax + 0.5) / prof.size() * (float(an["r_ext"]) - float(an["r_int"]))
		var d := cote * r_b
		jeu.en_pause = false
		_placer_en_orbite(d + Vector3.UP * hs * 2000.0, d + Vector3.UP * hs * 1500.0 + s_plan.cross(Vector3.UP) * 20000.0, Planetes.gm(p))
		jeu.en_pause = true
		await _capture("glace_2km_au_dessus", 40)
		# 5. à 30 m au-dessus : les gros blocs
		jeu.en_pause = false
		_placer_en_orbite(d + Vector3.UP * hs * 30.0, d + s_plan * 80.0 + cote * 40.0, Planetes.gm(p))
		jeu.en_pause = true
		await _capture("glace_30m_au_dessus", 40)
		print("blocs dessinés : ", jeu.lumiere.anneaux.nb_blocs)
		# 6. dans l'anneau (au milieu de la couche de 10 m)
		jeu.en_pause = false
		_placer_en_orbite(d, d + s_plan * 50.0 + cote * 10.0 + Vector3.UP * 2.0, Planetes.gm(p))
		jeu.en_pause = true
		await _capture("glace_dans_anneau", 40)
		print("blocs dessinés : ", jeu.lumiere.anneaux.nb_blocs)
		_vue(true)
		await _capture("glace_dans_anneau_cockpit", 40)
		_vue(false)
	# --- anneaux étroits, puis poussière à contre-jour
	for genre in [Anneaux.ETROITS, Anneaux.POUSSIERE]:
		p = await _aller(g, genre)
		if p.is_empty():
			continue
		var rp := Planetes.rayon_m(p)
		var s := _vers_etoile_repere(p)
		var s_plan := Vector3(s.x, 0.0, s.z).normalized()
		var cote := Vector3.UP.cross(s_plan).normalized()
		var hs := 1.0 if s.y >= 0.0 else -1.0
		var pos := (s_plan * 0.5 + cote * 0.6 + Vector3.UP * hs * 0.6).normalized() * rp * 6.0
		jeu.en_pause = false
		_placer(pos, Vector3.ZERO)
		jeu.en_pause = true
		await _capture("%s_de_haut" % genre.replace("é", "e").replace("è", "e"), 60)
		# contre-jour : la planète devant l'étoile
		pos = (-s_plan * 0.95 + Vector3.UP * hs * 0.1).normalized() * rp * 8.0
		jeu.en_pause = false
		_placer(pos, Vector3.ZERO)
		jeu.en_pause = true
		await _capture("%s_contre_jour" % genre.replace("é", "e").replace("è", "e"), 40)
	quit()
