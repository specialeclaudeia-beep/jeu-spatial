extends SceneTree
## Captures des étapes A et B du chantier des astéroïdes (06/12/2026) :
##   godot --path . --script res://outils/captures_asteroides.gd -- <dossier>
## La carte d'un système avec sa ceinture (trous de Kirkwood, troyens), puis des astéroïdes de chaque forme
## (patate, toupie, double, planète naine ronde) vus de près et posé dessus.

const Planetes = preload("res://scripts/galaxie/planetes.gd")
const Asteroides = preload("res://scripts/galaxie/asteroides.gd")

var jeu
var dossier := "user://captures_asteroides"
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


func _vue(interieure: bool) -> void:
	jeu.vue_interieure = interieure
	jeu._appliquer_vue()
	if jeu.hud:
		jeu.hud.visible = false
	jeu.aide_visible = false
	jeu.aide.visible = false


func _vers_etoile_repere(p: Dictionary) -> Vector3:
	var c := Planetes.position(p, jeu.vaisseau.temps_univers)
	var q: PackedFloat64Array = jeu.reperes.sys_axes_vers_planete(PackedFloat64Array([-c[0], -c[1], -c[2]]))
	return Vector3(q[0], q[1], q[2]).normalized()


func _vers_etoile_sol(p: Dictionary) -> Vector3:
	var v = jeu.vaisseau
	var c := Planetes.position(p, v.temps_univers)
	var q: PackedFloat64Array = jeu.reperes.sys_axes_vers_planete(PackedFloat64Array([-c[0], -c[1], -c[2]]))
	var a: float = v.angle_planete
	return Vector3(cos(a) * q[0] - sin(a) * q[2], q[1], sin(a) * q[0] + cos(a) * q[2]).normalized()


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
	var choix := {}
	var pl := []
	var ast := {}
	for e in g.etoiles_autour(g.maison, 40.0, 0.7):
		if e.has("compagnon"):
			continue
		var s := Planetes.systeme(e, int(g.graine))
		var a := Asteroides.du_systeme(e, s, int(g.graine))
		for c in a["ceintures"]:
			if c["genre"] == "principale" and not (c["trous"] as Array).is_empty():
				choix = e
				pl = s
				ast = a
		if not choix.is_empty():
			break
	print("étoile : ", choix.get("nom", "?"))
	# 1-2. la carte du système : la ceinture, ses trous, les troyens ; puis la fiche de la ceinture
	jeu.ouvrir_carte_galaxie()
	jeu.carte_galaxie.choisir(choix)
	jeu.carte_galaxie.bouton_systeme.pressed.emit()
	for i in 3:
		await process_frame
	var c = jeu.carte_systeme
	await _capture("carte_du_systeme_ceinture", 20)
	for k in c.corps.size():
		if c.corps[k]["genre"] == "ceinture":
			c.choisir(k, false)
			break
	await _capture("fiche_de_la_ceinture", 20)
	jeu.fermer_carte_systeme()
	# 3… un astéroïde de chaque forme
	var voulus := {"planète naine": -1, "patate": -1, "toupie": -1, "double": -1}
	var asts: Array = ast["asteroides"]
	for k in asts.size():
		var a: Dictionary = asts[k]
		var f := String(a["forme"])
		for cle in voulus:
			if voulus[cle] < 0 and (f.contains("ronde") if cle == "planète naine" else f.contains(cle)):
				voulus[cle] = k
	for cle in voulus:
		var ka: int = voulus[cle]
		if ka < 0:
			print("pas d'astéroïde ", cle)
			continue
		jeu.en_pause = false
		jeu.sauter_vers_planete(String(choix["id"]), pl.size() + ka)
		for i in 3:
			await process_frame
		var p: Dictionary = jeu.reperes.planete_visitee()
		print("%s : %s, %s, %s m" % [cle, p["nom"], p["forme"], Planetes._milliers(float(p["diametre"]))])
		var v = jeu.vaisseau
		var s := _vers_etoile_repere(p)
		var w := s.cross(Vector3.UP).normalized()
		var haut := (s * 0.6 + w * 0.8).normalized()
		var r: float = float(p["diametre"]) * 1.6
		v.px = haut.x * r
		v.py = haut.y * r
		v.pz = haut.z * r
		v.orientation = Quaternion(Basis.looking_at(-haut, s.cross(haut).normalized()))
		v.vx = 0.0
		v.vy = 0.0
		v.vz = 0.0
		v._lire_vitesse()
		_vue(false)
		jeu.en_pause = true
		var nom: String = String(cle).replace(" ", "_").replace("è", "e")
		await _capture("%s_vu_de_pres" % nom, 60)
		jeu.en_pause = false
		var ss := _vers_etoile_sol(p)
		var ww := ss.cross(Vector3.UP).normalized()
		var h := (ss * cos(deg_to_rad(60.0)) + ww * sin(deg_to_rad(60.0))).normalized()
		var azimut := (ss - h * ss.dot(h)).normalized()
		v.poser_au_sol(h, azimut.rotated(h, deg_to_rad(70.0)))
		jeu.gaz = 0.0
		for i in 20:
			await process_frame
		jeu.en_pause = true
		_vue(true)
		await _capture("%s_pose_dessus" % nom, 50)
	quit()
