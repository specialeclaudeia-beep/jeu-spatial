extends SceneTree
## Essais en vol du « Sterne » (10/12/2026), dans le vrai jeu, sans toucher au vaisseau : seulement les
## commandes d'un pilote (gaz, vol vertical, stabilisateur, manche, pilote automatique).
##  1. posé devant le hangar : il tient sur ses roues ;
##  2. vol vertical : il décolle sur place, monte, s'arrête en l'air (pilote auto « s'arrêter ») ;
##  3. il se pose tout seul (pilote auto « atterrir ») ;
##  4. décollage comme un avion : moteurs-fusées à fond sur la piste, il tire sur le manche et monte ;
##  5. il tourne (roulis, tangage) puis se repose (pilote auto « atterrir »).
## Écrit le bilan (et des captures) dans <dossier>.
## Ligne de commande (Linux, sans écran : xvfb-run) :
##   xvfb-run -s "-screen 0 1600x900x24" Godot --rendering-driver opengl3 --path . -s outils/essais_vol_sterne.gd -- <dossier> [cockpit]
## [cockpit] (11/12/2026) : un cockpit tout fait (scripts/atelier/cockpits.gd, ex. « cabine_navette ») mis à la
## place de celui du Sterne avant les essais (copie dans user://, le Sterne du jeu ne change pas), avec deux
## captures en plus : vue du pilote et vue de dehors.

const Partie = preload("res://scripts/partie.gd")
const PiloteAuto = preload("res://scripts/physique/pilote_auto.gd")
const PLAN := "res://vaisseaux/sterne.plan.json"
const Cockpits = preload("res://scripts/atelier/cockpits.gd")
const PLAN_ESSAI := "user://essais_vol_sterne_cockpit.plan.json"

var dossier := "user://essais_vol_sterne/"
var bilan := []
var reussis := 0
var rates := 0
var jeu
var cockpit := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		dossier = args[0].trim_suffix("/") + "/"
	if args.size() > 1:
		cockpit = args[1]
	DirAccess.make_dir_recursive_absolute(dossier)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	# sans carte graphique (cloud), une image prend près d'une seconde : on laisse la physique faire tous ses
	# pas entre deux images (le vol est le même, seulement plus vite à regarder)
	Engine.max_physics_steps_per_frame = 240
	_parcours.call_deferred()


func _capture(nom: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dossier + nom + ".png")
	print("capture : ", dossier + nom + ".png")


## Attend des secondes de temps de JEU (pas physiques du jeu : 120 par seconde).
func _secondes(s: float) -> void:
	var t0 := _t()
	while _t() - t0 < s and not jeu.vaisseau.ecrase:
		await physics_frame


func _t() -> float:
	return float(jeu.vaisseau.temps_pilote)


func _resultat(ok: bool, titre: String, detail: String) -> void:
	if ok:
		reussis += 1
	else:
		rates += 1
	var l := "[%s] %s : %s" % ["OK" if ok else "ÉCHEC", titre, detail]
	print(l)
	bilan.append(l)


## Vitesse par rapport au sol (celle qui compte pour se poser ; vitesse() est celle de l'espace : la Terre tourne).
func _vs() -> float:
	return jeu.vaisseau.vitesse_par_rapport_au_sol().length()


func _v() :
	return jeu.vaisseau


## Angle (degrés) entre le haut du vaisseau et la verticale du lieu.
func _penche() -> float:
	var v = _v()
	var haut: Vector3 = v.orientation * Vector3.UP
	var vert: Vector3 = Vector3(v.px, v.py, v.pz).normalized()
	return rad_to_deg(haut.angle_to(vert))


func _parcours() -> void:
	var cfg_avant := FileAccess.get_file_as_string(Partie.FICHIER) if FileAccess.file_exists(Partie.FICHIER) else ""
	Input.warp_mouse(Vector2(1598, 898))
	var plan_vol := PLAN
	if cockpit != "":
		var d = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
		Cockpits.appliquer(d, Cockpits.modele(cockpit)["reglages"])
		d["nom"] = "Sterne (cockpit %s)" % cockpit
		var f := FileAccess.open(PLAN_ESSAI, FileAccess.WRITE)
		f.store_string(JSON.stringify(d, "\t"))
		f.close()
		plan_vol = PLAN_ESSAI
	Partie.choisir_plan(plan_vol)
	Partie.lancer_jeu(self, Partie.DEPART_HANGAR)
	var t0 := Time.get_ticks_msec()
	while not (current_scene != null and current_scene.has_method("ouvrir_ecran_helios") and current_scene.vaisseau != null) \
			and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	jeu = current_scene
	for i in 30:
		await process_frame
	jeu.aide.visible = false
	jeu.vue_interieure = false
	jeu._appliquer_vue()
	print("plan : ", jeu.vaisseau.plan.donnees.get("nom", "?"), " ; masse ", jeu.vaisseau.masse)
	if cockpit != "":
		await _secondes(2.0)
		jeu.vue_interieure = true
		jeu._appliquer_vue()
		for i in 6:
			await process_frame
		await _capture("08_vue_du_pilote_" + cockpit)
		jeu.vue_interieure = false
		jeu._appliquer_vue()
		for i in 6:
			await process_frame
		await _capture("09_vue_de_dehors_" + cockpit)
	# 1. posé
	await _secondes(3.0)
	var v = _v()
	_resultat(v.au_sol and not v.ecrase and _vs() < 0.3, "Posé devant le hangar",
		"au sol %s, écrasé %s, vitesse %.2f m/s, altitude %.2f m, penché %.1f°" % [v.au_sol, v.ecrase, _vs(), v.altitude(), _penche()])
	await _capture("10_jeu_pose_devant_le_hangar")
	var alt_sol: float = v.altitude()
	# 2. vol vertical : les moteurs de levage sortent, il monte
	jeu.stabilisateur = true
	v.passer_vol_vertical(true)
	await _secondes(3.0)
	jeu.gaz = 0.0
	var alt_max := alt_sol
	var penche_max := 0.0
	for k in 60:
		jeu.gaz = minf(0.2 + 0.02 * k, 0.45)
		await _secondes(0.1)
		alt_max = maxf(alt_max, v.altitude())
		penche_max = maxf(penche_max, _penche())
	for k in 40:
		await _secondes(0.1)
		alt_max = maxf(alt_max, v.altitude())
		penche_max = maxf(penche_max, _penche())
	_resultat(alt_max > alt_sol + 15.0 and not v.ecrase and penche_max < 20.0, "Décollage vertical",
		"monté à %.0f m au-dessus du sol en 10 s (gaz %.0f %%), penché au plus %.1f°" % [alt_max - alt_sol, jeu.gaz * 100.0, penche_max])
	await _capture("11_jeu_vol_vertical")
	# s'arrêter en l'air
	jeu.ordinateur.activer(PiloteAuto.ARRET, v)
	await _secondes(12.0)
	_resultat(not v.ecrase and v.altitude() > alt_sol + 5.0 and _vs() < 1.5, "Vol stationnaire (pilote auto)",
		"à %.0f m, vitesse %.2f m/s, penché %.1f°" % [v.altitude() - alt_sol, _vs(), _penche()])
	# 3. se poser
	jeu.ordinateur.activer(PiloteAuto.ATTERRIR, v)
	var t_att := 0.0
	while t_att < 90.0 and not v.au_sol and not v.ecrase:
		await _secondes(0.5)
		t_att += 0.5
	await _secondes(4.0)
	_resultat(v.au_sol and not v.ecrase, "Atterrissage vertical (pilote auto)",
		"posé en %.0f s, écrasé %s, vitesse %.2f m/s, dégâts %s" % [t_att, v.ecrase, _vs(), str(v.get("degats_coque")) if v.get("degats_coque") != null else "-"])
	await _capture("12_jeu_repose")
	# 4. décollage comme un avion : vol normal, fusées à fond, tirer sur le manche vers 70 m/s
	jeu.ordinateur.activer(PiloteAuto.AUCUN, v)
	v.passer_vol_vertical(false)
	await _secondes(3.0)
	jeu.gaz = 1.0
	var v_rot := 0.0
	var t_roule := 0.0
	while t_roule < 30.0 and v.au_sol and not v.ecrase:
		await _secondes(0.1)
		t_roule += 0.1
		if _vs() > 75.0 and v_rot == 0.0:
			v_rot = _vs()
			Input.action_press("tangage_haut", 0.6)
	var t_air := t_roule
	await _secondes(1.5)
	Input.action_release("tangage_haut")
	jeu.gaz = 0.5
	await _secondes(6.0)
	_resultat(not v.au_sol and not v.ecrase and v.altitude() > alt_sol + 50.0, "Décollage comme un avion",
		"roule %.0f s, tire sur le manche à %.0f m/s, %.0f m plus haut 7 s après, %.0f m/s" % [t_air, v_rot, v.altitude() - alt_sol, _vs()])
	await _capture("13_jeu_decollage_avion")
	# 5. tourner : un coup de roulis, puis de tangage (le stabilisateur reprend après)
	var q0: Quaternion = v.orientation
	Input.action_press("roulis_gauche", 1.0)
	await _secondes(0.8)
	Input.action_release("roulis_gauche")
	var angle_roulis := rad_to_deg((q0.inverse() * v.orientation).get_angle())
	await _secondes(4.0)
	_resultat(angle_roulis > 20.0 and not v.ecrase, "Il tourne (roulis)", "%.0f° de rotation en 0,8 s de manche" % angle_roulis)
	await _capture("14_jeu_virage")
	jeu.ordinateur.activer(PiloteAuto.ATTERRIR, v)
	t_att = 0.0
	while t_att < 180.0 and not v.au_sol and not v.ecrase:
		await _secondes(0.5)
		t_att += 0.5
	await _secondes(4.0)
	_resultat(v.au_sol and not v.ecrase, "Se repose après le vol (pilote auto)", "posé en %.0f s, écrasé %s" % [t_att, v.ecrase])
	await _capture("15_jeu_repose_apres_vol")
	bilan.append("=== Sterne en vol : %d / %d réussis ===" % [reussis, reussis + rates])
	print(bilan[-1])
	var f := FileAccess.open(dossier + "bilan.txt", FileAccess.WRITE)
	f.store_string("\n".join(bilan) + "\n")
	f.close()
	if cfg_avant != "":
		var fc := FileAccess.open(Partie.FICHIER, FileAccess.WRITE)
		fc.store_string(cfg_avant)
		fc.close()
	quit(0 if rates == 0 else 1)
