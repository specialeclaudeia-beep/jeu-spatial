extends SceneTree
## Captures d'écran de « Construire son vaisseau de A à Z » (06/12/2026) : le guide A → Z sur un vaisseau
## neuf → 1. le châssis en poutres d'acier → 2. le fuselage lisse posé dessus (« Habiller le châssis ») → la
## fiche d'un morceau de fuselage → 3. les pièces (moteurs, train, petits propulseurs) → le jeu : posé au sol,
## puis en vol vertical.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/captures_a_z.gd -- <dossier>
## Les vaisseaux du parcours vont dans user://captures_a_z_plans/ (pas avec ceux du joueur).

const Partie = preload("res://scripts/partie.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const Armature = preload("res://scripts/atelier/armature.gd")
const AtelierScript = preload("res://scripts/atelier/atelier.gd")
const PLANS := "user://captures_a_z_plans/"

var dossier := "user://captures_a_z/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0].trim_suffix("/") + "/"
	DirAccess.make_dir_recursive_absolute(dossier)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	_parcours.call_deferred()


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _capture(nom: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dossier + nom + ".png")
	print("capture : ", dossier + nom + ".png")


func _poser(at, modele: String, reglages: Dictionary, depart: Vector3, dir: Vector3) -> void:
	at.commencer_pose(modele, reglages)
	at.calculer_pose_rayon(depart, dir)
	print("pose ", modele, " sur « ", at.pose.get("fixe_a", ""), " » touche ", at.pose.get("touche", false))
	at.valider_pose()
	at.finir_pose()
	await _attendre(2)


func _cadrer(at) -> void:
	at.camera.cadrer(at.corps.global_transform * AABB(Vector3(-3, -2, -3), Vector3(6, 4, 10)))
	at.camera.vue("trois_quarts")


func _parcours() -> void:
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	if DirAccess.dir_exists_absolute(PLANS):
		for f in DirAccess.get_files_at(PLANS):
			DirAccess.remove_absolute(PLANS + f)
	Input.warp_mouse(Vector2(1598, 898))
	change_scene_to_file(Partie.SCENE_ACCUEIL)
	await _attendre(10)
	var ac = current_scene
	ac.dossier_vaisseaux = PLANS
	ac.ouvrir_apres_creation = false
	ac.montrer_nouveau()
	ac.champ_nom_nouveau.text = "Cargo A-Z"
	var chemin: String = ac.creer_nouveau()
	print("créé : ", chemin)
	# 1. l'atelier s'ouvre sur le vaisseau neuf, avec le guide A → Z
	change_scene_to_file(Partie.SCENE_ATELIER)
	await _attendre(20)
	var at = current_scene
	at.dossier_vaisseaux = PLANS
	at.rouvrir_apres_nouveau = false
	at.case_neutre.button_pressed = false
	at.case_poussees.button_pressed = false
	_cadrer(at)
	await _attendre(10)
	await _capture("01_vaisseau_neuf_guide_A_a_Z")
	# 2. le châssis : 3 cadres d'acier derrière le cockpit, reliés par 4 longerons
	var ed = at.edition
	var acier := {"matiere": "acier", "section_m": 0.06, "paroi_m": 0.003}
	var cadres := []
	var zs := [0.9, 3.0, 5.5]
	for i in zs.size():
		var z: float = zs[i]
		var hy := 0.6 if i < 2 else 0.35
		var l := 1.6 if i < 2 else 1.1
		var c := [Vector3(-l * 0.5, -0.45, z), Vector3(l * 0.5, -0.45, z), Vector3(l * 0.5, hy, z), Vector3(-l * 0.5, hy, z)]
		var fixe := "Cockpit" if i == 0 else ""
		for k in 4:
			ed.tracer_poutre({"point": c[k], "fixe_a": fixe}, {"point": c[(k + 1) % 4], "fixe_a": fixe}, acier)
		cadres.append(c)
	for i in 2:
		for k in 4:
			ed.tracer_poutre({"point": cadres[i][k]}, {"point": cadres[i + 1][k]}, acier)
	await _attendre(10)
	at.commencer_trace("poutre", acier)
	_cadrer(at)
	await _attendre(10)
	await _capture("02_chassis_en_poutres_d_acier")
	at.finir_trace()
	# 3. le fuselage : habiller le châssis (coque lisse dehors seulement)
	print("habillés : ", ed.habiller({}, false))
	await _attendre(10)
	at.ouvrir_guide()
	_cadrer(at)
	await _attendre(10)
	await _capture("03_fuselage_lisse_pose_sur_le_chassis")
	# la fiche d'un morceau de fuselage
	var pans: Array = ed.armature(Armature.PANNEAU)
	at.choisir("ajout", String(pans[1]["id"]))
	await _attendre(10)
	await _capture("04_fiche_morceau_de_fuselage")
	at.deselectionner()
	# 4. les pièces : un moteur à l'arrière, 4 moteurs de levage vers le bas, petits propulseurs, 3 jambes de train
	ed.ajouter("moteur_ionique", {"poussee_kn": 50.0}, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.05, 6.1)), "")
	var haut := Basis(Vector3.RIGHT, PI * 0.5)
	for pm in [Vector3(-0.85, 0.0, 0.3), Vector3(0.85, 0.0, 0.3), Vector3(-0.85, 0.0, 4.5), Vector3(0.85, 0.0, 4.5)]:
		ed.ajouter("moteur_ionique", {"poussee_kn": 50.0}, Transform3D(haut, pm), "")
	# petits propulseurs et jambes de train : posés comme à la souris (un rayon qui vient du dehors, la pièce
	# se pose là où il touche le vaisseau)
	at.symetrie = false
	await _attendre(10)
	for i in 6:
		await physics_frame
	var xf_monde: Transform3D = at.corps.global_transform
	for z in [1.4, 5.0]:
		for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
			await _poser(at, "propulseur", {}, xf_monde * (Vector3(0.0, 0.07, z) + d * 4.0), xf_monde.basis * -d)
	await _poser(at, "jambe_train", {"orientable": "oui", "charge_t": 1.5, "hauteur_m": 0.9}, xf_monde * Vector3(0.0, -4.0, -0.9), xf_monde.basis * Vector3.UP)
	await _poser(at, "jambe_train", {}, xf_monde * Vector3(-0.55, -4.0, 4.0), xf_monde.basis * Vector3.UP)
	await _poser(at, "jambe_train", {}, xf_monde * Vector3(0.55, -4.0, 4.0), xf_monde.basis * Vector3.UP)
	await _attendre(10)
	for i in 6:
		await physics_frame
	at.ouvrir_guide()
	at.case_poussees.button_pressed = true
	_cadrer(at)
	await _attendre(10)
	await _capture("05_pieces_posees_guide_complet")
	print("pièces qui flottent : ", at.flottantes.keys(), " ; contrôle bloque : ", at.controle_vol().bloque())
	at.enregistrer()
	# 5. le jeu : posé au sol devant le hangar, puis en vol vertical
	at.lancer_jeu(true)
	await _attendre(4)
	var t0 := Time.get_ticks_msec()
	while not (current_scene != null and current_scene.has_method("ouvrir_ecran_helios")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	var jeu = current_scene
	await _attendre(30)
	jeu.aide.visible = false
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	await _attendre(60)
	await _capture("06_jeu_pose_au_sol")
	print("altitude au sol : ", jeu.vaisseau.altitude())
	jeu.stabilisateur = true
	jeu.vaisseau.passer_vol_vertical(true)
	await _attendre(200)
	jeu.gaz = 0.45
	await _attendre(150)
	await _capture("07_jeu_vol_vertical")
	print("altitude en vol : ", jeu.vaisseau.altitude(), " écrasé ", jeu.vaisseau.ecrase)
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	elif FileAccess.file_exists(Partie.FICHIER):
		DirAccess.remove_absolute(Partie.FICHIER)
	quit(0)
