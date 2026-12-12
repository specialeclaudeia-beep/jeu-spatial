extends Control
## Tests automatiques de la physique (touche F1 dans le jeu, Échap pour revenir).
## Chaque test vérifie une loi physique sur le vrai code du vaisseau.

const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const Commandes = preload("res://scripts/commandes.gd")
const Jeu = preload("res://scripts/jeu.gd")
const LumiereJeu = preload("res://scripts/lumiere_jeu.gd")
const Etoiles = preload("res://scripts/lumiere/etoiles.gd")
const OrbiteLune = preload("res://scripts/lumiere/orbite.gd")
const Objets = preload("res://scripts/lumiere/objets.gd")
const Reflets = preload("res://scripts/lumiere/reflets.gd")
const PiloteAuto = preload("res://scripts/physique/pilote_auto.gd")
const Reperes = preload("res://scripts/physique/reperes.gd")
const Atmosphere = preload("res://scripts/physique/atmosphere.gd")
const Vent = preload("res://scripts/physique/vent.gd")
const AtmoLumiere = preload("res://scripts/lumiere/atmosphere_lumiere.gd")
const VieABord = preload("res://scripts/physique/vie_a_bord.gd")
const OrdinateursBord = preload("res://scripts/helios9/ordinateurs_bord.gd")
const FusionStatique = preload("res://scripts/fusion_statique.gd")
const Cockpit = preload("res://scripts/cockpit.gd")
const Stabilisateur = preload("res://scripts/physique/stabilisateur.gd")
const Piste = preload("res://scripts/piste.gd")
const R := 600000.0
const GM := 9.81 * 600000.0 * 600000.0

var texte: RichTextLabel
var reussis := 0
var total := 0


func _ready() -> void:
	var fond := ColorRect.new()
	fond.color = Color(0.03, 0.04, 0.07)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	texte = RichTextLabel.new()
	texte.bbcode_enabled = true
	texte.set_anchors_preset(Control.PRESET_FULL_RECT)
	texte.offset_left = 30
	texte.offset_top = 20
	texte.offset_right = -30
	texte.offset_bottom = -20
	texte.add_theme_font_size_override("normal_font_size", 17)
	texte.add_theme_font_size_override("bold_font_size", 18)
	add_child(texte)
	texte.text = "[b]Tests de physique[/b]\n\nCalcul en cours…"
	await get_tree().process_frame
	await get_tree().process_frame
	_lancer()


func _unhandled_input(e: InputEvent) -> void:
	var echap: bool = e is InputEventKey and e.is_pressed() and (e as InputEventKey).keycode == KEY_ESCAPE
	var manette: bool = e is InputEventJoypadButton and e.is_pressed() and (e as InputEventJoypadButton).button_index in [JOY_BUTTON_B, JOY_BUTTON_START]
	if echap or manette:   # Échap, ou Rond / Options sur la manette
		get_tree().change_scene_to_file("res://scenes/jeu.tscn")


func _nouveau(avec_planete: bool):
	var v = VaisseauPhysique.new()
	v.reactivite_moteurs = 1e-6   # poussée instantanée pour des tests nets
	if avec_planete:
		v.gm = GM
		v.rayon_planete = R
	return v


## Hauteur (m) du point de la coque le plus bas au-dessus du sol plat (rayon R), négatif s'il est dedans.
func _point_le_plus_bas(v) -> float:
	var bas := INF
	for c in v.coque_points:
		var q: Vector3 = Basis(v.orientation) * ((c as Vector3) - v.centre_gravite)
		bas = minf(bas, sqrt((v.px + q.x) ** 2 + (v.py + q.y) ** 2 + (v.pz + q.z) ** 2) - R)
	return bas


## Ailes repliées (comme pour se poser) : ouvertes, le bout des ailes du bas descend 95 cm sous les roues.
func _replier_ailes(v) -> void:
	v.regler_commande("ailes", 0.0)
	v.placer_pieces_mobiles()


func _resultat(ok: bool, titre: String, detail: String) -> void:
	total += 1
	if ok:
		reussis += 1
	var etiquette := "[color=#5fe08a][OK][/color]" if ok else "[color=#ff6b6b][ÉCHEC][/color]"
	texte.append_text("%s [b]%s[/b]\n      %s\n\n" % [etiquette, titre, detail])
	print("%s %s : %s" % ["[OK]" if ok else "[ÉCHEC]", titre, detail])   # aussi dans la console


func _lancer() -> void:
	texte.text = "[b]Tests de physique[/b]   (Échap, ou Rond sur la manette, pour revenir au jeu)\n\n"
	var debut := Time.get_ticks_msec()

	# 1. Inertie : dans le vide, sans moteur, la vitesse ne change pas
	var v = _nouveau(false)
	v.vx = 100.0
	for i in 12000:
		v.pas(1.0 / 120.0)
	_resultat(absf(v.vx - 100.0) < 1e-9 and absf(v.px - 10000.0) < 1e-6,
		"Inertie dans le vide",
		"Après 100 s sans moteur : vitesse %.9f m/s (attendu 100), distance %.6f m (attendu 10 000)." % [v.vx, v.px])

	# 2. Moteur central seul : il pousse dans l'axe, mais le centre de gravité réel est 2 cm plus haut
	#    que cet axe : il fait donc tourner très lentement (couple = bras de levier × force).
	v = _nouveau(false)
	v.moteurs[4]["consigne"] = 1.0
	v.moteurs[4]["actuel"] = 1.0
	for i in 120:
		v.pas(1.0 / 120.0)
	var vit: float = v.vitesse()
	var f2: float = v.moteurs[4]["poussee_max"]
	var att2: float = f2 / v.masse * 1.0
	var c2: Vector3 = ((v.moteurs[4]["position"] as Vector3) - v.centre_gravite).cross(Vector3(0, 0, -f2))
	# rotation attendue : inertie complète (le vaisseau réel n'est pas parfaitement symétrique : son centre de
	# gravité est à 0,04 mm à gauche de l'axe, à cause des détails du cockpit, d'où un très léger lacet)
	var att2w: Vector3 = v.tenseur_inertie_inverse * c2 * 1.0
	_resultat(absf(vit - att2) < 0.002 * att2 and absf(v.omega.x - att2w.x) < 0.02 * absf(att2w.x)
			and absf(v.omega.y - att2w.y) < 0.02 * absf(att2w.y) + 1e-9 and absf(v.omega.y) < 0.01 * absf(v.omega.x),
		"Poussée du moteur central",
		"%.0f kN sur %.2f t pendant 1 s : %.3f m/s (attendu %.3f). Tangage %.5f rad/s (attendu %.5f : centre de gravité 2 cm au-dessus du moteur), lacet %.7f (attendu %.7f : presque rien)." % [f2 / 1000.0, v.masse / 1000.0, vit, att2, v.omega.x, att2w.x, v.omega.y, att2w.y])

	# 3. Poussée décentrée : le moteur haut droit fait aussi tourner (couple = position × force)
	v = _nouveau(false)
	v.moteurs[1]["consigne"] = 1.0
	for i in 24:
		v.pas(1.0 / 120.0)
	# couple = position × force : bras de levier = hauteur et largeur du moteur, pendant 0,2 s
	var f3: float = v.moteurs[1]["poussee_max"]
	var pos3: Vector3 = (v.moteurs[1]["position"] as Vector3) - v.centre_gravite   # bras de levier vu du centre de gravité
	var attendu_x: float = -pos3.y * f3 * 0.2 / v.inertie.x
	var attendu_y: float = pos3.x * f3 * 0.2 / v.inertie.y
	var att3v: float = f3 / v.masse * 0.2
	var w: Vector3 = v.omega
	var ok3: bool = absf(w.x - attendu_x) < 0.05 * absf(attendu_x) and absf(w.y - attendu_y) < 0.05 * attendu_y and absf(v.vitesse() - att3v) < 0.05 * att3v
	_resultat(ok3, "Poussée décentrée = rotation",
		"Moteur haut droit seul pendant 0,2 s : tangage %.3f rad/s (≈ %.3f), lacet %.3f rad/s (≈ %.3f), vitesse %.2f m/s (≈ %.2f). Le nez descend et part à gauche, comme prévu." % [w.x, attendu_x, w.y, attendu_y, v.vitesse(), att3v])

	# 4. Orbite circulaire stable pendant 3 tours
	v = _nouveau(true)
	v.placer_en_orbite(100000.0)
	var r0: float = v.distance_centre()
	var e0: float = v.energie_specifique()
	var periode := TAU * sqrt(r0 * r0 * r0 / GM)
	var rmin := INF
	var rmax := 0.0
	var n4 := int(round(3.0 * periode / 0.1))
	for i in n4:
		v.pas(0.1)
		var r: float = v.distance_centre()
		rmin = minf(rmin, r)
		rmax = maxf(rmax, r)
	var ecart := (rmax - rmin) / r0
	var derive := absf((v.energie_specifique() - e0) / e0)
	_resultat(ecart < 1e-4 and derive < 1e-6, "Orbite stable sans moteur",
		"3 tours (%.0f s) : l'altitude varie de %.2f m, l'énergie dérive de %.8f %%." % [3.0 * periode, rmax - rmin, derive * 100.0])

	# 5. Précision : en divisant le pas de temps par 2, l'erreur est divisée par ~4
	var erreurs := []
	for dt in [1.0, 0.5, 0.25]:
		v = _nouveau(true)
		v.placer_en_orbite(100000.0)
		var n5 := int(round(periode / dt))
		for i in n5:
			v.pas(dt)
		var t: float = n5 * dt
		var wo := sqrt(GM / (r0 * r0 * r0))
		var ex := r0 * cos(wo * t)
		var ez := -r0 * sin(wo * t)
		erreurs.append(sqrt((v.px - ex) * (v.px - ex) + v.py * v.py + (v.pz - ez) * (v.pz - ez)))
	var ok5: bool = erreurs[1] < erreurs[0] / 3.0 and erreurs[2] < erreurs[1] / 3.0
	_resultat(ok5, "Précision du calcul",
		"Écart après 1 tour : %.2f m (pas 1 s), %.2f m (0,5 s), %.2f m (0,25 s). En jeu le pas est de 1/120 s." % [erreurs[0], erreurs[1], erreurs[2]])

	# 6. Rotation libre : le moment cinétique est conservé
	v = _nouveau(false)
	v.omega = Vector3(0.1, 0.2, 0.05)
	var l0: Vector3 = v.moment_cinetique_monde()
	for i in 7200:
		v.pas(1.0 / 120.0)
	var l1: Vector3 = v.moment_cinetique_monde()
	var d6 := (l1 - l0).length() / l0.length()
	_resultat(d6 < 0.01, "Rotation libre (moment cinétique conservé)",
		"Vaisseau qui tourne sur lui-même pendant 60 s sans aucune force : écart %.3f %%." % (d6 * 100.0))

	# 7. Propulseurs de roulis : rotation pure, sans déplacement
	v = _nouveau(false)
	v.commander(0.0, 0.0, 0.0, 1.0)
	for i in 240:
		v.pas(1.0 / 120.0)
	var att7: float = v.couple_max.z * 2.0 / v.inertie.z
	_resultat(absf(v.omega.z - att7) < 0.03 * att7 and v.vitesse() < 1e-3, "Propulseurs d'orientation (roulis)",
		"2 s de roulis : %.3f rad/s (attendu %.3f), vitesse %.6f m/s (attendu ≈ 0 : les forces s'annulent, à moins de 6 N près)." % [v.omega.z, att7, v.vitesse()])

	# 8. Chute libre près du sol
	v = _nouveau(true)
	v.px = R + 100.0
	for i in 240:
		v.pas(1.0 / 120.0)
	var chute: float = R + 100.0 - v.distance_centre()
	var g_loc := GM / ((R + 100.0) * (R + 100.0))
	var att8 := 0.5 * g_loc * 4.0
	_resultat(absf(chute - att8) < 0.01 * att8, "Chute libre",
		"Lâché à 100 m sans vitesse : chute de %.2f m en 2 s (attendu %.2f m)." % [chute, att8])

	# 9. Instruments d'orbite
	v = _nouveau(true)
	v.placer_en_orbite(100000.0)
	var o: Dictionary = v.orbite()
	_resultat(absf(o["peri"] - 100000.0) < 1.0 and absf(o["apo"] - 100000.0) < 1.0, "Calcul de l'orbite",
		"Orbite circulaire à 100 km : périapside %.1f m, apoapside %.1f m." % [o["peri"], o["apo"]])

	# 10. Plusieurs astres : la gravité est la somme exacte des attractions
	v = _nouveau(true)
	var gm_lune := GM * 0.0123
	var xl := 3.0e6
	v.ajouter_astre("lune", gm_lune, xl, 0.0, 0.0)
	var xs := R + 500000.0
	var g10: Array = v.gravite(xs, 0.0, 0.0)
	var att10 := -GM / (xs * xs) + gm_lune / ((xl - xs) * (xl - xs))
	var ok10a: bool = absf(float(g10[0]) - att10) < 1e-12 * absf(att10) and absf(float(g10[1])) < 1e-15 and absf(float(g10[2])) < 1e-15
	# entre deux astres identiques, au milieu, les attractions s'annulent : le vaisseau ne bouge pas
	var v10 = _nouveau(false)
	v10.gradient_gravite = false
	v10.ajouter_astre("A", GM, -2.0e6, 0.0, 0.0)
	v10.ajouter_astre("B", GM, 2.0e6, 0.0, 0.0)
	for i in 12000:
		v10.pas(1.0 / 120.0)
	var ok10b: bool = v10.vitesse() < 1e-9 and v10.distance_centre() < 1e-6
	_resultat(ok10a and ok10b, "Gravité de plusieurs astres",
		"Planète + lune : %.6f m/s² (attendu %.6f). Au milieu de deux astres identiques pendant 100 s : vitesse %.9f m/s (attendu 0)." % [float(g10[0]), att10, v10.vitesse()])

	# 11. Gradient de gravité : couple nul nez vers la planète, valeur exacte à 45°
	v = _nouveau(true)
	var r11 := R + 100000.0
	v.px = r11
	# nez (-Z) vers la planète (-X monde), axe de tangage (X du vaisseau) = Y monde
	var base_nadir := Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0))
	v.orientation = Quaternion(base_nadir)
	var c_aligne: Vector3 = v.couple_gravite()
	v.orientation = Quaternion(base_nadir) * Quaternion(Vector3.RIGHT, PI / 4.0)
	var c45: Vector3 = v.couple_gravite()
	var att11: float = 3.0 * GM / (r11 * r11 * r11) * (v.inertie.y - v.inertie.z) * 0.5
	# valeur exacte avec l'inertie complète : les axes principaux du vaisseau réel sont tournés d'environ
	# 0,01° par rapport à ses axes (il n'est pas parfaitement symétrique haut/bas), d'où un couple minuscule
	# même nez vers la planète
	var n_al: Vector3 = Basis(Quaternion(base_nadir)).inverse() * Vector3(-1, 0, 0)
	var n_45: Vector3 = Basis(Quaternion(base_nadir) * Quaternion(Vector3.RIGHT, PI / 4.0)).inverse() * Vector3(-1, 0, 0)
	var k11: float = 3.0 * GM / (r11 * r11 * r11)
	var e_al: Vector3 = n_al.cross(v.tenseur_inertie * n_al) * k11
	var e_45: Vector3 = n_45.cross(v.tenseur_inertie * n_45) * k11
	var ok11: bool = c_aligne.length() < 1e-3 * att11 and (c_aligne - e_al).length() < 1e-6 * att11 \
		and absf(absf(c45.x) - att11) < 1e-3 * att11 and (c45 - e_45).length() < 1e-4 * att11
	_resultat(ok11, "Gradient de gravité (valeur du couple)",
		"Nez vers la planète : %.6f N·m (attendu presque 0 : %.6f). Penché de 45° : %.4f N·m (attendu %.4f), soit environ 8 000 fois moins que les propulseurs de tangage." % [c_aligne.length(), e_al.length(), absf(c45.x), att11])

	# 12. Balancement en orbite : penché de 5°, le vaisseau oscille autour de la direction de la planète
	v = _nouveau(true)
	v.placer_en_orbite(100000.0)
	var n12 := sqrt(GM / (r11 * r11 * r11))              # vitesse de rotation de l'orbite (rad/s)
	var theta0 := deg_to_rad(5.0)
	v.orientation = Quaternion(base_nadir) * Quaternion(Vector3.RIGHT, theta0)
	v.omega = Vector3(n12, 0, 0)                           # il tourne avec l'orbite, comme un satellite
	var w_lib: float = n12 * sqrt(3.0 * (v.inertie.y - v.inertie.z) / v.inertie.x)
	var t_lib: float = TAU / w_lib                               # durée d'un aller-retour prévue
	var angle_min := INF
	var n12_pas: int = int(round(t_lib / 0.1))
	for i in n12_pas:
		v.pas(0.1)
		var nez: Vector3 = Basis(v.orientation) * Vector3(0, 0, -1)
		var vers_planete := Vector3(-v.px, -v.py, -v.pz).normalized()
		angle_min = minf(angle_min, acos(clampf(nez.dot(vers_planete), -1.0, 1.0)))
	var nez_f: Vector3 = Basis(v.orientation) * Vector3(0, 0, -1)
	var angle_f: float = acos(clampf(nez_f.dot(Vector3(-v.px, -v.py, -v.pz).normalized()), -1.0, 1.0))
	var ok12: bool = angle_min < 0.1 * theta0 and absf(angle_f - theta0) < 0.15 * theta0
	_resultat(ok12, "Balancement dû à la gravité",
		"Penché de 5° en orbite, sans moteur : passe à %.2f° de la planète puis revient à %.2f° après %.0f s (aller-retour prévu : %.0f s, soit %.0f min)." % [rad_to_deg(angle_min), rad_to_deg(angle_f), n12_pas * 0.1, t_lib, t_lib / 60.0])

	# 13. Calcul automatique : tangage pur, moteurs coupés
	v = _nouveau(false)
	v.commander(0.0, 1.0, 0.0, 0.0)
	for m in v.moteurs:
		m["actuel"] = m["consigne"]   # on regarde la consigne, sans attendre le temps de réponse
	var e13: Array = v.effet_propulseurs()
	var f13: Vector3 = e13[0]
	var c13: Vector3 = e13[1]
	var ok13: bool = absf(c13.x - v.couple_max.x) < 0.01 * v.couple_max.x and absf(c13.y) < 0.01 * v.couple_max.x and absf(c13.z) < 0.01 * v.couple_max.x and f13.length() < 0.001 * float(v.rcs[0]["poussee_n"])
	_resultat(ok13, "Calcul automatique : tangage seul",
		"Couple %.0f N·m (demandé %.0f), couples parasites %.1f et %.1f N·m, force restante %.3f N (attendu 0 : rotation sans déplacement)." % [c13.x, v.couple_max.x, c13.y, c13.z, f13.length()])

	# 14. Calcul automatique : virage moteurs allumés, les moteurs d'un côté poussent plus fort
	v = _nouveau(false)
	v.commander(0.5, 0.0, 1.0, 0.0)
	for m in v.moteurs:
		m["actuel"] = m["consigne"]
	var e14: Array = v.effet_propulseurs()
	var f14: Vector3 = e14[0]
	var c14: Vector3 = e14[1]
	var droite: float = (float(v.moteurs[1]["actuel"]) + float(v.moteurs[3]["actuel"])) * 0.5
	var gauche: float = (float(v.moteurs[0]["actuel"]) + float(v.moteurs[2]["actuel"])) * 0.5
	var att14: float = 0.5 * v.poussee_avant_max
	var ok14: bool = absf(c14.y - v.couple_max.y) < 0.02 * v.couple_max.y and absf(-f14.z - att14) < 0.02 * att14 and droite > gauche + 0.02 and absf(c14.x) < 0.02 * v.couple_max.y and absf(c14.z) < 0.02 * v.couple_max.y
	_resultat(ok14, "Calcul automatique : virage à mi-gaz",
		"Lacet %.0f N·m (demandé %.0f), poussée %.0f kN (demandée %.0f kN). Moteurs de droite à %.0f %%, de gauche à %.0f %% : c'est la différence de poussée qui fait tourner." % [c14.y, v.couple_max.y, -f14.z / 1000.0, att14 / 1000.0, droite * 100.0, gauche * 100.0])

	# 15. Calcul automatique : plein gaz + virage, et légèreté du calcul
	v = _nouveau(false)
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		v.commander(1.0, 0.0, 1.0, 0.0)
	var us := float(Time.get_ticks_usec() - t0) / 1000.0
	for m in v.moteurs:
		m["actuel"] = m["consigne"]
	var e15: Array = v.effet_propulseurs()
	var f15: Vector3 = e15[0]
	var c15: Vector3 = e15[1]
	var ok15: bool = absf(c15.y - v.couple_max.y) < 0.02 * v.couple_max.y and -f15.z > 0.97 * v.poussee_avant_max
	_resultat(ok15, "Calcul automatique : plein gaz + virage",
		"Lacet %.0f N·m (demandé %.0f), poussée %.0f kN sur %.0f kN possibles. Calcul : %.0f microsecondes par image (léger)." % [c15.y, v.couple_max.y, -f15.z / 1000.0, v.poussee_avant_max / 1000.0, us])

	_tests_position_valide()
	_tests_commandes()
	_tests_modele_v12()
	_tests_lumiere()
	_test_cockpit()
	_test_vol_vertical()
	_tests_pilote_auto()
	_tests_v25()
	_tests_relativite()
	_tests_reperes()
	_tests_einstein()
	_tests_trou_de_ver()
	_tests_grandes_distances()
	_tests_lune()
	_tests_voyage()
	_tests_atmosphere()
	_tests_vent()
	_tests_masses_mobiles()
	_tests_vie_a_bord()
	_tests_helios9()
	_tests_vitesse_images()
	_tests_sol_vu_de_pres()
	_tests_decollage()

	var duree := (Time.get_ticks_msec() - debut) / 1000.0
	var couleur := "#5fe08a" if reussis == total else "#ffcc55"
	texte.append_text("[b][color=%s]%d / %d tests réussis[/color][/b]  (%.1f s de calcul)\n" % [couleur, reussis, total, duree])
	print("Tests de physique : %d / %d réussis" % [reussis, total])


# =====================================================================
# TESTS : LA POSITION RESTE VALIDE (bug « is_finite »)
# =====================================================================
## Avant la correction, la rotation s'emballait en tournant vite ou en temps accéléré : les nombres
## devenaient infinis, puis la position du vaisseau devenait invalide (erreurs « is_finite »).
func _valide(v) -> bool:
	return is_finite(v.px) and is_finite(v.py) and is_finite(v.pz) and is_finite(v.vx) \
		and is_finite(v.omega.length()) and is_finite(v.orientation.length())


## Une image du jeu, comme dans jeu.gd : un ordre, puis plusieurs pas en temps accéléré.
func _image(v, acc: int, ordre: Vector3, stabilisateur: bool) -> void:
	var o := ordre
	if stabilisateur:
		var s: Vector3 = v.ordres_stabilisateur(acc / 120.0)
		if o.x == 0.0: o.x = s.x
		if o.y == 0.0: o.y = s.y
		if o.z == 0.0: o.z = s.z
	v.commander(0.0, o.x, o.y, o.z)
	var n: int = mini(acc, 25)
	for i in n:
		v.pas(acc / 120.0 / n)


func _tests_position_valide() -> void:
	# 16. Rotation libre en temps ×1000 : le moment cinétique et l'énergie de rotation se conservent
	var v = _nouveau(false)
	v.omega = Vector3(0.02, 1.0, 0.02)   # rotation autour de l'axe « instable » (celui du milieu)
	var l0: float = v.moment_cinetique_monde().length()
	var e0: float = _energie_rotation(v)
	var valide := true
	for i in 6000:   # 2 000 s par pas de 1/3 s
		v.pas(1.0 / 3.0)
		if not _valide(v):
			valide = false
			break
	var l1: float = v.moment_cinetique_monde().length()
	var e1: float = _energie_rotation(v)
	_resultat(valide and absf(l1 - l0) < 1e-3 * l0 and absf(e1 - e0) < 0.02 * e0,
		"Rotation libre en temps ×1000",
		"Après 2 000 s sans moteur : moment cinétique %.0f (au départ %.0f), énergie de rotation %.0f J (au départ %.0f J). Avant la correction : nombres infinis." % [l1, l0, e1, e0])

	# 17. Roulis + tangage tenus en temps ×10 : on tourne très vite, mais tout reste valide
	v = _nouveau(true)
	v.placer_en_orbite(100000.0)
	var en0: float = v.energie_specifique()
	valide = true
	for i in 1200:   # 10 s réelles = 100 s de jeu
		_image(v, 10, Vector3(1, 0, 1), false)
		if not _valide(v):
			valide = false
			break
	var en1: float = v.energie_specifique()
	_resultat(valide and absf(en1 - en0) < 1e-4 * absf(en0),
		"Tourner sans s'arrêter, temps ×10",
		"Roulis et tangage tenus 100 s : rotation %.0f rad/s (rien ne la freine, c'est normal), position valide, orbite presque inchangée (énergie %.1f J/kg, au départ %.1f). Avant la correction : position invalide après 1 s." % [v.omega.length(), en1, en0])

	# 18. Stabilisateur en temps ×1000 : il arrête la rotation au lieu de l'emballer
	v = _nouveau(true)
	v.placer_en_orbite(100000.0)
	v.omega = Vector3(0.1, -0.2, 0.3)
	valide = true
	for i in 600:
		_image(v, 1000, Vector3.ZERO, true)
		if not _valide(v):
			valide = false
			break
	_resultat(valide and v.omega.length() < 1e-3,
		"Stabilisateur en temps ×1000",
		"Rotation de départ 0,37 rad/s ; après 5 s réelles : %.6f rad/s (attendu ≈ 0), position valide." % v.omega.length())


# =====================================================================
# TESTS DU MODÈLE 3D : PROPULSEURS, AILES, TRAIN
# =====================================================================
func _tests_modele_v12() -> void:
	# 23. Les propulseurs de la physique sont exactement là où le modèle 3D les dessine
	#     (fichier positions_tuyeres_godot.json exporté de Blender, ailes ouvertes)
	var v = _nouveau(false)
	var f := FileAccess.open("res://modeles/vaisseau/positions_tuyeres_godot.json", FileAccess.READ)
	var modele = JSON.parse_string(f.get_as_text()) if f != null else null
	var ecart_max := INF
	var manquants := PackedStringArray()
	if modele is Dictionary:
		ecart_max = 0.0
		for t in v.moteurs + v.rcs:
			var cle: String = ("moteur " if v.moteurs.has(t) else "rcs ") + String(t["nom"])
			if String(t["nom"]).begins_with("levage") or (not v.moteurs.has(t) and int(t["axe"]) < 0):
				continue   # buses encastrées : comparées au modèle dans le test « Buses encastrées »
			if String(t["nom"]).begins_with("levage"):
				continue   # moteurs de levage : rentrés au départ, comparés sortis dans le test du vol vertical
			if not modele.has(cle):
				manquants.append(cle)
				continue
			var p: Array = modele[cle]
			ecart_max = maxf(ecart_max, ((t["position"] as Vector3) - Vector3(p[0], p[1], p[2])).length())
	_resultat(ecart_max < 0.005 and manquants.is_empty(), "Propulseurs alignés sur le modèle 3D",
		"17 propulseurs comparés au modèle : plus grand écart %.4f m (attendu < 5 mm). Absents du modèle : %s." % [ecart_max, ", ".join(manquants) if manquants.size() else "aucun"])

	# 24. Les ailes se replient à vitesse constante, et les propulseurs des ailes suivent
	v = _nouveau(false)
	v.ouvrir_ailes(false)
	for i in 120:
		v.pas(1.0 / 120.0)
	var a1: float = v.ailes
	for i in 240:
		v.pas(1.0 / 120.0)
	var hauteur_moteurs := 0.0
	for k in 4:
		hauteur_moteurs = maxf(hauteur_moteurs, absf((v.moteurs[k]["position"] as Vector3).y))
	var bout: Vector3 = v.rcs[8]["position"]
	var att24: float = 1.0 - 1.0 / v.duree_ailes
	var ok24: bool = absf(a1 - att24) < 0.01 and v.ailes == 0.0 and hauteur_moteurs < 1e-6 and absf(bout.x - 5.95) < 0.005 and absf(bout.y - 0.24) < 0.005
	_resultat(ok24, "Ailes qui se replient",
		"Ouverture après 1 s : %.2f (attendu %.2f), après 3 s : %.2f (attendu 0). Ailes repliées : moteurs d'aile à %.6f m de hauteur (attendu 0), bout d'aile en (%.2f ; %.2f)." % [a1, att24, v.ailes, hauteur_moteurs, bout.x, bout.y])

	# 25. Ailes repliées : plein gaz tout droit sans tourner, et le roulis marche encore (sans déplacement)
	v.commander(1.0, 0.0, 0.0, 0.0)
	for m in v.moteurs:
		m["actuel"] = m["consigne"]
	var e25: Array = v.effet_propulseurs()
	var c_gaz: Vector3 = e25[1]
	var f_gaz: Vector3 = e25[0]
	v.commander(0.0, 0.0, 0.0, 1.0)
	for m in v.moteurs:
		m["actuel"] = m["consigne"]
	var e25b: Array = v.effet_propulseurs()
	var c_roulis: Vector3 = e25b[1]
	var f_roulis: Vector3 = e25b[0]
	var ok25: bool = c_gaz.length() < 1e-3 * v.couple_max.x and -f_gaz.z > 0.99 * v.poussee_avant_max \
		and absf(c_roulis.z - v.couple_max.z) < 0.01 * v.couple_max.z and f_roulis.length() < 1.0 and v.couple_max.z > 60000.0
	_resultat(ok25, "Ailes repliées : poussée et roulis",
		"Plein gaz : %.0f kN, couple parasite %.3f N·m (attendu 0). Roulis : %.0f N·m (ailes ouvertes : environ 70 800), force restante %.3f N (attendu 0)." % [-f_gaz.z / 1000.0, c_gaz.length(), c_roulis.z, f_roulis.length()])

	# 26. Train d'atterrissage à ressorts : posé sur les roues (jambes un peu écrasées), sinon sur le ventre
	v = _nouveau(true)
	v.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)   # le haut du vaisseau vers l'extérieur de la planète (+X)
	v.sortir_train(true)
	_replier_ailes(v)   # 10/12/2026 : ailes repliées pour se poser (ouvertes, leurs bouts touchent le sol)
	v.train = 1.0       # train déjà sorti avant de toucher le sol
	v.px = R + 1.7
	for i in 120 * 10:
		v.pas(1.0 / 120.0)
	var h_train: float = v.distance_centre() - R
	var g_posé: float = v.acceleration_ressentie.length() / VaisseauPhysique.G0
	var v2 = _nouveau(true)
	v2.orientation = v.orientation
	_replier_ailes(v2)
	v2.px = R + 1.05
	for i in 120 * 10:
		v2.pas(1.0 / 120.0)
	var h_ventre: float = v2.distance_centre() - R
	# posé sur le ventre, on demande le train : le sol l'empêche de sortir
	v2.sortir_train(true)
	for i in 480:
		v2.pas(1.0 / 120.0)
	var ok26: bool = v.train == 1.0 and v.au_sol and not v.ecrase and h_train > 1.5 and h_train < 1.58 and absf(g_posé - 1.0) < 0.02 \
		and v2.au_sol and not v2.ecrase and absf(h_ventre - 1.0) < 0.02 and v2.train == 0.0 and v.vitesse() < 0.01
	_resultat(ok26, "Train d'atterrissage (ressorts)",
		"Lâché de 10 cm : train sorti, le centre se pose à %.3f m du sol (roues à 1,6 m, amortisseurs écrasés par le poids), %.2f g ressentis ; train rentré, %.3f m (ventre, attendu 1,0). Écrasé : %s. Posé sur le ventre, le train reste bloqué : %s." % [h_train, g_posé, h_ventre, "oui" if v.ecrase or v2.ecrase else "non", "oui" if v2.train == 0.0 else "NON"])


# =====================================================================
# TEST DU COCKPIT FONCTIONNEL
# =====================================================================
func _test_cockpit() -> void:
	# 27. Chaque commande du cockpit est branchée, et les pièces suivent les commandes
	const Cockpit = preload("res://scripts/cockpit.gd")
	var modele: Node3D = (load("res://modeles/vaisseau/cockpit.glb") as PackedScene).instantiate()
	add_child(modele)   # dans l'arbre, pour pouvoir viser les pièces
	var c = Cockpit.new(modele)
	var connues := {}
	for a in Commandes.ACTIONS:
		connues[a[0]] = true
	var inconnues := PackedStringArray()
	for action in c.boutons.keys() + c.interrupteurs.keys():
		if not connues.has(action):
			inconnues.append(action)
	# gaz à fond, manche tiré et poussé à gauche, train demandé, stabilisateur actif
	c.mettre_a_jour({"gaz": 1.0, "tangage": 1.0, "lacet": 1.0, "roulis": 0.0, "train": 1.0, "ailes": 1.0, "stabilisateur": true}, 1.0)
	var levier_deg: float = rad_to_deg(c.levier_gaz.rotation.x)
	var levier_ok: bool = absf(levier_deg - 30.0) < 0.01
	var manche_ok: bool = absf(rad_to_deg(c.manche.rotation.x) - 15.0) < 0.01 and absf(rad_to_deg(c.manche.rotation.y) - 10.0) < 0.01
	var voyants_gaz := 0
	for k in 8:
		if c.voyant_allume("gaz", (k + 1) / 8.0):
			voyants_gaz += 1
	var interr_ok: bool = absf(c.interrupteurs["train"]["angle"] - c.interrupteurs["train"]["on"]) < 0.01 and c.voyant_allume("train") and c.voyant_allume("stabilisateur")
	# gaz à moitié : 4 voyants sur 8 ; bouton « vue » enfoncé de 4 mm puis relâché
	c.mettre_a_jour({"gaz": 0.5}, 0.01)
	var voyants_moitie := 0
	for k in 8:
		if c.voyant_allume("gaz", (k + 1) / 8.0):
			voyants_moitie += 1
	c.appuyer("vue")
	c.mettre_a_jour({"gaz": 0.5}, 0.01)
	var b: Dictionary = c.boutons["vue"]
	var enfonce: float = ((b["noeud"] as Node3D).position - (b["repos"] as Vector3)).length()
	c.mettre_a_jour({"gaz": 0.5}, 0.5)
	var relache: float = ((b["noeud"] as Node3D).position - (b["repos"] as Vector3)).length()
	# clic de souris : un rayon qui descend sur le bouton « vue » le trouve
	var cible: Vector3 = (b["noeud"] as Node3D).global_position
	var vise: String = c.action_sous_rayon(cible + Vector3(0, 0.3, 0), Vector3.DOWN)
	modele.queue_free()
	var ok27: bool = inconnues.is_empty() and c.boutons.size() >= 12 and c.interrupteurs.size() == 4 and c.pedales.size() == 2 		and levier_ok and manche_ok and voyants_gaz == 8 and voyants_moitie == 4 and interr_ok 		and absf(enfonce - 0.004) < 1e-4 and relache < 1e-6 and vise == "vue"
	_resultat(ok27, "Cockpit fonctionnel",
		"%d boutons, %d interrupteurs, %d pédales ; actions inconnues : %s. Gaz à fond : levier à %.0f°, %d voyants sur 8 ; à moitié : %d. Bouton « vue » enfoncé de %.1f mm puis relâché, trouvé au clic : %s." % [
			c.boutons.size(), c.interrupteurs.size(), c.pedales.size(), ", ".join(inconnues) if inconnues.size() else "aucune",
			levier_deg, voyants_gaz, voyants_moitie, enfonce * 1000.0, vise if vise != "" else "RIEN"])


# =====================================================================
# TEST DU VOL VERTICAL (modèle v17)
# =====================================================================
func _test_vol_vertical() -> void:
	# 28. Passage en vol vertical : les moteurs de levage sortent, la tuyère tourne vers le bas,
	#     et les gaz donnent une poussée vers le haut, équilibrée entre l'avant et l'arrière
	var f := FileAccess.open("res://modeles/vaisseau/positions_tuyeres_godot.json", FileAccess.READ)
	var modele: Dictionary = JSON.parse_string(f.get_as_text())
	var v = _nouveau(false)
	var f_avant: float = v.poussee_avant_max
	v.passer_vol_vertical(true)
	for i in 4.2 * 120:
		v.commander(0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 120.0)
	var ecart := 0.0
	for paire in [[4, "moteur central oriente vers le bas"], [5, "moteur levage gauche (sorti)"], [6, "moteur levage droit (sorti)"]]:
		var p: Array = modele[paire[1]]
		ecart = maxf(ecart, ((v.moteurs[paire[0]]["position"] as Vector3) - Vector3(p[0], p[1], p[2])).length())
	var f_max: float = v.poussee_avant_max
	var poids: float = v.masse * 9.81
	v.commander(poids / f_max, 0.0, 0.0, 0.0)
	for m in v.moteurs:
		m["actuel"] = m["consigne"]
	var e: Array = v.effet_propulseurs()
	var force: Vector3 = e[0]
	var couple: Vector3 = e[1]
	var ok_a: bool = v.vertical == 1.0 and absf(v.angle_tuyere() - 90.0) < 1e-6 and ecart < 0.005 		and f_max > 1.1 * poids and f_max < 3.0 * poids and absf(force.y - poids) < 0.01 * poids 		and absf(force.z) < 0.01 * poids and couple.length() < 0.01 * v.couple_max.x
	# 29. Vol stationnaire à 50 m du sol pendant 10 s : on ne monte pas, on ne tombe pas, on ne bascule pas
	var w = _nouveau(true)
	w.px = R + 100000.0
	w.passer_vol_vertical(true)
	for i in 4.2 * 120:
		w.pas(1.0 / 120.0)       # loin du sol, le temps que la séquence se termine
	w.px = R + 50.0
	w.py = 0.0
	w.pz = 0.0
	w.vx = 0.0
	w.vy = 0.0
	w.vz = 0.0
	# le haut du vaisseau (+Y) vers le ciel (+X monde)
	w.orientation = Quaternion(Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)))
	w.omega = Vector3.ZERO
	var g_loc := GM / ((R + 50.0) * (R + 50.0))
	for i in 1200:
		w.commander(w.masse * g_loc / w.poussee_avant_max, 0.0, 0.0, 0.0)
		w.pas(1.0 / 120.0)
	var haut: Vector3 = Basis(w.orientation) * Vector3.UP
	var bascule := rad_to_deg(acos(clampf(haut.x, -1.0, 1.0)))
	var derive: float = w.distance_centre() - (R + 50.0)
	var ok_b: bool = absf(derive) < 1.0 and bascule < 1.0 and not w.au_sol
	_resultat(ok_a and ok_b, "Vol vertical",
		"Tuyère à %.0f°, sorties à %.4f m du modèle. Poussée vers le haut sans basculer : %.0f kN au plus (vers l'avant : %.0f kN), pour un poids de %.0f kN. Au poids exact : %.1f kN vers le haut, couple %.0f N·m. Vol stationnaire 10 s à 50 m : %+.2f m d'altitude, penché de %.2f°." % [
			v.angle_tuyere(), ecart, f_max / 1000.0, f_avant / 1000.0, poids / 1000.0, force.y / 1000.0, couple.length(), derive, bascule])


func _energie_rotation(v) -> float:
	var w: Vector3 = v.omega
	return 0.5 * w.dot(v.tenseur_inertie * w)


# =====================================================================
# TESTS DES COMMANDES (clavier et manette)
# =====================================================================
func _mouvement(axe: int, valeur: float) -> InputEventJoypadMotion:
	var m := InputEventJoypadMotion.new()
	m.axis = axe as JoyAxis
	m.axis_value = valeur
	return m


func _tests_commandes() -> void:
	# 16. Disposition par défaut : chaque action a une commande, aucun bouton ne sert deux fois,
	#     et chaque liaison se relit à l'identique
	var c = Commandes.new()
	var vus := {}
	var doublons := PackedStringArray()
	var illisibles := PackedStringArray()
	var sans_rien := PackedStringArray()
	var n_manette := 0
	for nom in c.liaisons:
		var l: Dictionary = c.liaisons[nom]
		if l["clavier"] == "" and l["manette"] == "":
			sans_rien.append(nom)
		if l["manette"] != "":
			n_manette += 1
		for genre in ["clavier", "manette"]:
			var code: String = l[genre]
			if code == "":
				continue
			if vus.has(genre + code):
				doublons.append(Commandes.nom_lisible(code))
			vus[genre + code] = true
			var e := Commandes.evenement_depuis_code(code)
			if e == null or Commandes.code_depuis_evenement(e) != code:
				illisibles.append(code)
	_resultat(doublons.is_empty() and illisibles.is_empty() and sans_rien.is_empty(),
		"Commandes : disposition par défaut",
		"%d actions, %d avec la manette. Doublons : %s. Liaisons illisibles : %s. Actions sans commande : %s." % [
			c.liaisons.size(), n_manette, ", ".join(doublons) if doublons.size() else "aucun",
			", ".join(illisibles) if illisibles.size() else "aucune", ", ".join(sans_rien) if sans_rien.size() else "aucune"])

	# 17. Sticks analogiques : stick à mi-course utile = la moitié de la rotation maximale,
	#     au repos = rien, à fond = le maximum. Et la gâchette R2 à moitié = poussée qui monte 2 fois moins vite.
	c.appliquer()
	var z: float = Commandes.ZONE_MORTE
	var mi := -(z + (1.0 - z) * 0.5)          # stick gauche poussé vers le haut, à mi-course utile
	var s_mi: float = _mouvement(JOY_AXIS_LEFT_Y, mi).get_action_strength("tangage_haut")
	var s_fond: float = _mouvement(JOY_AXIS_LEFT_Y, -1.0).get_action_strength("tangage_haut")
	var s_repos: float = _mouvement(JOY_AXIS_LEFT_Y, -0.05).get_action_strength("tangage_haut")
	var s_autre: float = _mouvement(JOY_AXIS_LEFT_Y, mi).get_action_strength("tangage_bas")
	var s_r2: float = _mouvement(JOY_AXIS_TRIGGER_RIGHT, z + (1.0 - z) * 0.5).get_action_strength("gaz_plus")
	var v = _nouveau(false)
	v.commander(0.0, s_mi, 0.0, 0.0)
	var c_mi: float = v.effet_propulseurs()[1].x
	v.commander(0.0, s_fond, 0.0, 0.0)
	var c_fond: float = v.effet_propulseurs()[1].x
	var ok17: bool = absf(s_mi - 0.5) < 0.001 and absf(s_fond - 1.0) < 0.001 and s_repos == 0.0 and s_autre == 0.0 \
		and absf(s_r2 - 0.5) < 0.001 and absf(c_mi - 0.5 * c_fond) < 0.02 * c_fond
	_resultat(ok17, "Commandes : sticks analogiques",
		"Stick à mi-course : ordre %.2f, couple de tangage %.0f N·m (à fond : %.0f N·m, soit %.0f %%). Au repos (5 %%) : %.2f. Côté opposé : %.2f. R2 à moitié : %.2f." % [
			s_mi, c_mi, c_fond, 100.0 * c_mi / c_fond, s_repos, s_autre, s_r2])

	# 18. Changer une commande, sauvegarder, recharger
	var chemin := "user://essai_commandes.cfg"
	c = Commandes.new()
	var perdu: String = c.assigner("tangage_haut", "clavier", "l:%d" % KEY_Z)   # Z servait à « Plus de poussée »
	c.assigner("lacet_gauche", "manette", "b:%d" % JOY_BUTTON_DPAD_LEFT)   # servait à « Temps moins rapide »
	var ok_sauve: bool = c.sauvegarder(chemin)
	var c2 = Commandes.new()
	var ok_charge: bool = c2.charger(chemin)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(chemin))
	var identiques: bool = JSON.stringify(c.liaisons) == JSON.stringify(c2.liaisons)
	var ok18: bool = ok_sauve and ok_charge and identiques and perdu == "Plus de poussée" \
		and c2.liaisons["gaz_plus"]["clavier"] == "" and c2.liaisons["temps_moins"]["manette"] == "" \
		and c2.liaisons["lacet_gauche"]["manette"] == "b:%d" % JOY_BUTTON_DPAD_LEFT
	_resultat(ok18, "Commandes : changement et sauvegarde",
		"Z donné au tangage (retiré de « %s »), croix directionnelle gauche donnée au lacet. Sauvegarde %s, relecture %s, réglages identiques : %s." % [
			perdu, "réussie" if ok_sauve else "RATÉE", "réussie" if ok_charge else "RATÉE", "oui" if identiques else "NON"])

	# 19. Une sauvegarde de l'ancienne disposition (sans numéro de version) est ignorée,
	#     pour ne pas garder le lacet sur le stick droit qui sert maintenant à tourner la tête
	var ancien := ConfigFile.new()
	ancien.set_value("lacet_gauche", "manette", "a:2:-1")
	ancien.save(chemin)
	var c3 = Commandes.new()
	var charge_ancien: bool = c3.charger(chemin)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(chemin))
	var ok19: bool = not charge_ancien and c3.liaisons["lacet_gauche"]["manette"] == "b:%d" % JOY_BUTTON_LEFT_SHOULDER \
		and c3.liaisons["regard_gauche"]["manette"] == "a:%d:-1" % JOY_AXIS_RIGHT_X \
		and c3.liaisons["roulis_gauche"]["manette"] == "a:%d:-1" % JOY_AXIS_LEFT_X
	_resultat(ok19, "Commandes : nouvelle disposition manette",
		"Stick gauche : tangage + roulis. L1 / R1 : lacet (%s). Stick droit : la tête (%s). Ancienne sauvegarde ignorée : %s." % [
			Commandes.nom_lisible(c3.liaisons["lacet_gauche"]["manette"]), Commandes.nom_lisible(c3.liaisons["regard_gauche"]["manette"]),
			"oui" if not charge_ancien else "NON"])

	# on remet les commandes du joueur (celles de sa sauvegarde) pour le retour au jeu
	c = Commandes.new()
	c.charger()
	c.appliquer()


# =====================================================================
# TESTS : LE SYSTÈME DE LUMIÈRE DANS LE JEU (étape 8)
# =====================================================================
func _tests_lumiere() -> void:
	# 27. Le système de lumière du jeu est une copie exacte de celui du labo
	var labo := "res://labo-lumiere/scripts/lumiere/"
	var differents := PackedStringArray()
	var nb := 0
	var d := DirAccess.open(labo)
	if d != null:
		for f in _fichiers(labo, ""):
			nb += 1
			if FileAccess.get_md5(labo + f) != FileAccess.get_md5("res://scripts/lumiere/" + f):
				differents.append(f)
		for f in _fichiers("res://scripts/lumiere/", ""):
			if not FileAccess.file_exists(labo + f):
				differents.append(f + " (en trop)")
	_resultat(differents.is_empty(), "Lumière : copie exacte du labo",
		("%d fichiers de labo-lumiere/scripts/lumiere identiques dans scripts/lumiere." % nb) if d != null and differents.is_empty()
		else ("Labo absent : rien à comparer." if d == null else "Différents : %s" % ", ".join(differents)))

	# 28. Le sol de la physique suit le relief : posé sur une montagne de 1 234 m.
	# Même posé (même orientation, mêmes ressorts) sur un sol lisse puis sur la montagne : même hauteur.
	var hauteurs := []
	var v
	for montagne in [0.0, 1234.0]:
		v = _nouveau(true)
		var m: float = montagne
		v.relief = func(_x: float, _y: float, _z: float) -> float: return m
		v.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)   # ventre vers le sol (+X ici)
		v.sortir_train(true)
		_replier_ailes(v)   # 10/12/2026 : ailes repliées pour se poser (ouvertes, leurs bouts touchent le sol)
		v.train = 1.0
		v.px = R + m + 1.61   # juste au-dessus du contact des roues
		for i in 600:
			v.pas(1.0 / 120.0)
		hauteurs.append(v.distance_centre() - R - m)
	var hauteur: float = hauteurs[1]
	var ok28: bool = v.au_sol and not v.ecrase and absf(hauteur - float(hauteurs[0])) < 0.01 and absf(v.altitude() - hauteur) < 0.01 \
		and hauteur > 1.5
	_resultat(ok28, "Lumière : le vaisseau se pose sur le relief dessiné",
		"Sol à 1 234 m : posé %s, centre à %.3f m au-dessus du sol (sol lisse : %.3f m), altitude affichée %.3f m." % [
			"oui" if v.au_sol else "NON", hauteur, float(hauteurs[0]), v.altitude()])

	# 29. La tête bouge avec les G : 3 g de poussée vers l'avant → la tête recule de 4,5 cm, sans trop osciller
	var cible: Vector3 = Jeu.cible_tete_g(Vector3(0.0, 0.0, -3.0 * VaisseauPhysique.G0))
	var pos := Vector3.ZERO
	var vit := Vector3.ZERO
	var depasse := 0.0
	for i in 360:
		var r: Array = Jeu.pas_tete_g(pos, vit, cible, 1.0 / 120.0)
		pos = r[0]
		vit = r[1]
		depasse = maxf(depasse, pos.z - cible.z)
	var max10: Vector3 = Jeu.cible_tete_g(Vector3(0.0, 0.0, -10.0 * VaisseauPhysique.G0))
	var ok29: bool = absf(cible.z - 0.045) < 1e-6 and pos.distance_to(cible) < 0.002 and depasse < 0.2 * cible.z and absf(max10.length() - 0.08) < 1e-6
	_resultat(ok29, "Lumière : la tête suit les forces G",
		"3 g vers l'avant : la tête recule de %.1f cm (au bout de 3 s : %.1f cm, dépassement %.1f mm). À 10 g : %.0f cm au plus." % [
			cible.z * 100.0, pos.z * 100.0, depasse * 1000.0, max10.length() * 100.0])

	# 30-32 : le système complet (partie C++ nécessaire)
	if not ClassDB.class_exists("ArbreLumiere"):
		_resultat(false, "Lumière : partie C++", "La partie C++ (ArbreLumiere) n'est pas chargée.")
		return
	var scene := Node3D.new()
	add_child(scene)
	var cam := Camera3D.new()
	scene.add_child(cam)
	var l = LumiereJeu.new()
	scene.add_child(l)
	var pret: bool = l.preparer(cam, R, GM)
	var s: Vector3 = Vector3(1.0, 0.25, 0.2).normalized()
	var jour := PackedFloat64Array([s.x * (R + 100000.0), s.y * (R + 100000.0), s.z * (R + 100000.0)])
	l.mettre_a_jour(1.0 / 60.0, jour, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
	var e_jour: float = l.eclairement_vaisseau
	var nuit := PackedFloat64Array([-jour[0], -jour[1], -jour[2]])
	l.mettre_a_jour(1.0 / 60.0, nuit, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
	var e_nuit: float = l.eclairement_vaisseau
	var lampe_nuit: bool = l.lampe_cockpit
	var ok30: bool = pret and absf(e_jour - 126573.0) < 0.01 * 126573.0 and e_nuit == 0.0 and lampe_nuit
	_resultat(ok30, "Lumière : le vrai Soleil sur le vaisseau",
		"Côté jour, à 100 km : %d lux (attendu ≈ 126 600). Côté nuit : %d lux, la lampe du cockpit s'allume seule : %s." % [
			roundi(e_jour), roundi(e_nuit), "oui" if lampe_nuit else "NON"])

	# 31. L'œil à 2 m du vrai sol (relief compris), calculé en 64 bits
	var g := Vector3(0.3, 0.8, -0.52).normalized()
	var h: float = l.hauteur_sol(g.x, g.y, g.z)
	var gx := float(g.x)
	var gy := float(g.y)
	var gz := float(g.z)
	var k: float = (R + h + 2.0) / sqrt(gx * gx + gy * gy + gz * gz)   # en 64 bits (g est en 32 bits)
	var sol := PackedFloat64Array([gx * k, gy * k, gz * k])
	l.mettre_a_jour(1.0 / 60.0, sol, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
	var ok31: bool = absf(l.altitude_oeil - 2.0) < 0.001
	_resultat(ok31, "Lumière : altitude de l'œil au-dessus du relief",
		"Relief ici : %.1f m. Œil placé à 2 m du sol : altitude calculée %.4f m." % [h, l.altitude_oeil])

	# 31 bis. La planète tourne : le sol de la lumière (repère de la physique) suit la rotation, et la
	#         lune existe (avec sa vraie période de Kepler autour de cette planète).
	l.angle_planete = 1.0
	var gr := Vector3(g.x * cos(1.0) + g.z * sin(1.0), g.y, -g.x * sin(1.0) + g.z * cos(1.0))
	var h_tourne: float = l.hauteur_sol(gr.x, gr.y, gr.z)
	var periode_lune: float = l.orbite.periode() / 3600.0
	l.angle_planete = 0.0
	# (Kepler : T = 2π √(a³ / GM) ; la planète d'essai de ce test, 600 km, est bien plus légère que la Terre)
	var periode_kepler: float = TAU * sqrt(pow(LumiereJeu.ORBITE_LUNE, 3.0) / GM) / 3600.0
	_resultat(absf(h_tourne - h) < 0.01 and l.lune != null and absf(periode_lune / periode_kepler - 1.0) < 1e-6,
		"Lumière : la planète tourne, la lune est là",
		"Sol sous un point tourné avec la planète : %.2f m (attendu %.2f). Lune : un tour en %.2f h." % [h_tourne, h, periode_lune])

	# S-3. Étape 6 (sol) : sur la lune aussi, l'ombre du vaisseau tombe sur le sol. Œil à 2 m du sol de la
	#      lune, sous le Soleil : la lune entre dans la lumière de Godot (ombres), et ses montagnes ne
	#      cachent pas un Soleil au zénith. Loin d'elle, elle en ressort (pas de travail en trop).
	var pl := PackedFloat64Array([0.0, 0.0, 0.0])
	var cote_soleil := Vector3.ZERO
	for essai in 3:
		pl = l.orbite.position(l.temps_astres)
		cote_soleil = l.soleil.direction(pl)
		var hl: float = l.lune.hauteur_sol(LumiereJeu._dans_repere(l.rot_lune, cote_soleil.x, cote_soleil.y, cote_soleil.z))
		var kl: float = LumiereJeu.RAYON_LUNE + hl + 2.0
		var oeil_l := PackedFloat64Array([pl[0] + cote_soleil.x * kl, pl[1] + cote_soleil.y * kl, pl[2] + cote_soleil.z * kl])
		l.mettre_a_jour(1.0 / 60.0, oeil_l, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
	var alt_l: float = l.altitude_lune
	var ombre_l: bool = l._ombre_lune and (l.lumiere_soleil.light_cull_mask & LumiereJeu.COUCHE_LUNE) != 0 \
		and not bool(l.lune.materiau.get_shader_parameter("sans_lumiere_godot"))
	var rel_l: float = l.ombre_relief_lune
	var t_rel := Time.get_ticks_usec()
	for i in 20:
		l._ombre_relief_lune(l.pos_oeil, cote_soleil, 0.0047)
	var us_rel := (Time.get_ticks_usec() - t_rel) / 20.0
	var cote_zones: float = l.lumiere_soleil.directional_shadow_max_distance
	l.mettre_a_jour(1.0 / 60.0, jour, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
	var loin_l: bool = not l._ombre_lune and (l.lumiere_soleil.light_cull_mask & LumiereJeu.COUCHE_LUNE) == 0 \
		and bool(l.lune.materiau.get_shader_parameter("sans_lumiere_godot"))
	_resultat(absf(alt_l - 2.0) < 0.05 and ombre_l and rel_l > 0.99 and loin_l and cote_zones == LumiereJeu.OMBRE_SOL_COCKPIT and us_rel < 2000.0,
		"Sol : l'ombre du vaisseau sur la lune",
		"Œil à %.3f m du sol de la lune (attendu 2) : la lune reçoit l'ombre du vaisseau : %s (ombres jusqu'à %.0f m). Soleil au zénith : montagnes de la lune %.0f %% visibles (calcul %.0f µs). À 100 km de la planète : la lune n'est plus dans les ombres : %s." % [
			alt_l, "oui" if ombre_l else "NON", cote_zones, rel_l * 100.0, us_rel, "oui" if loin_l else "NON"])

	# 32. Les matières du vaisseau passent au système, et le posemètre voit le cockpit
	var pilote := Node3D.new()
	scene.add_child(pilote)
	var ext: Node3D = (load("res://modeles/vaisseau/vaisseau_exterieur.glb") as PackedScene).instantiate()
	var cpt: Node3D = (load("res://modeles/vaisseau/cockpit.glb") as PackedScene).instantiate()
	pilote.add_child(ext)
	pilote.add_child(cpt)
	var o = Objets.new()
	o.convertir(ext, pilote)
	o.convertir(cpt, pilote)
	var mauvais := 0
	var vitres := 0
	for mi in pilote.find_children("*", "MeshInstance3D", true, false):
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			var m := (mi as MeshInstance3D).get_surface_override_material(i) as ShaderMaterial
			if m == null or not m.shader.resource_path.begins_with("res://scripts/lumiere/"):
				mauvais += 1
			elif m.shader.resource_path.ends_with("vitre.gdshader"):
				vitres += 1
	var oeil_p := Vector3(0.0, 0.58, 0.38)
	var marqueur := cpt.find_child("Oeil_pilote", true, false) as Node3D
	if marqueur:
		oeil_p = marqueur.position
	var tableau: Dictionary = o.toucher(oeil_p, Vector3(0.0, -0.5, -1.0).normalized())
	var ciel: Dictionary = o.toucher(oeil_p, Vector3(0.0, 1.0, -0.3).normalized())
	var dessous: Dictionary = o.toucher(oeil_p, Vector3.DOWN)
	var ok32: bool = mauvais == 0 and vitres >= 1 and o.nb_faces > 1000 and not tableau.is_empty() and ciel.is_empty() and not dessous.is_empty()
	_resultat(ok32, "Lumière : vaisseau et cockpit dans le système",
		"%d matières à remplacer oubliées, %d vitre(s), %d faces pour le posemètre. Regard vers le tableau de bord : %s ; vers le ciel (à travers la verrière) : %s ; Soleil sous le vaisseau caché par la coque : %s." % [
			mauvais, vitres, o.nb_faces, "touché" if not tableau.is_empty() else "RIEN",
			"libre" if ciel.is_empty() else "BLOQUÉ", "oui" if not dessous.is_empty() else "NON"])

	# 33. Étape 9 : la sonde du cockpit (reflets), remplie par rayons en quelques images, et la visière
	var rf = Reflets.new()
	rf.preparer()
	var t_sonde := Time.get_ticks_usec()
	var n_cases: int = Reflets.LARGEUR_COCKPIT * Reflets.HAUTEUR_COCKPIT
	var n_images := ceili(float(n_cases) / Reflets.RAYONS_PAR_IMAGE)
	for i in n_images:
		rf.mettre_a_jour_cockpit(o, oeil_p, Vector3(0.3, 0.9, -0.3).normalized(), 126600.0, 50.0)
	var ms_sonde := (Time.get_ticks_usec() - t_sonde) / 1000.0 / n_images
	var touches := 0
	for kc in n_cases:
		if rf.image_cockpit.get_pixel(kc % Reflets.LARGEUR_COCKPIT, kc / Reflets.LARGEUR_COCKPIT).a > 0.5:
			touches += 1
	var part_touche := float(touches) / n_cases
	var l_ck: float = rf.luminance_cockpit()
	l.visiere = 1
	l.mettre_a_jour(1.0 / 60.0, jour, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
	var voile_claire: float = l.reflet_visiere.y
	l.visiere = 2
	l.mettre_a_jour(1.0 / 60.0, jour, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
	var voile_or: Vector3 = l.reflet_visiere
	l.visiere = 0
	l.mettre_a_jour(1.0 / 60.0, jour, Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO)
	var voile_sans: float = l.reflet_visiere.length()
	var ok33: bool = rf.cases_faites == n_cases and part_touche > 0.2 and part_touche < 0.95 and l_ck > 1.0 \
		and voile_claire > 0.0 and voile_sans == 0.0 and voile_or.x > voile_or.z and ms_sonde < 4.0
	_resultat(ok33, "Lumière : reflets (sonde du cockpit et visière)",
		"Sonde remplie en %d images (%.2f ms par image) : %d %% des directions touchent le cockpit, le reste passe par la verrière ; luminance moyenne %.0f cd/m². Voile de la visière au Soleil : claire %.0f cd/m², solaire (or) %.0f rouge / %.0f bleu, sans casque %.0f." % [
			n_images, ms_sonde, roundi(part_touche * 100.0), l_ck, voile_claire, voile_or.x, voile_or.z, voile_sans])

	# 33 bis. Allègement selon la caméra (idée de Gwenaël, 04/12/2026). Le pilote regarde le Soleil.
	#   Vue pilote : effets de l'œil (halo) et reflets des yeux (visière), pas de reflets d'entourage sur
	#   la coque (reflets_mode 1). Vue extérieure : ni halo, ni vision de nuit, ni visière, pas de sonde
	#   du cockpit (reflets_mode 2), et le calcul des reflets coûte moins. alleger = false : comme avant.
	cam.basis = Basis.looking_at(s)
	var objets_avant = l.objets
	l.objets = o     # le vrai vaisseau et son cockpit (sonde, posemètre)
	l.visiere = 1
	var mesures := {}
	for cas in [[true, true], [false, true], [false, false]]:
		l.vue_interieure = cas[0]
		l.alleger = cas[1]
		var ms := 0.0
		for i in 20:
			l.mettre_a_jour(1.0 / 60.0, jour, Vector3.ZERO, Basis.IDENTITY, oeil_p)
			ms += l.ms_reflets
		l.oeil.equilibrer(1.0e-4)   # œil déjà habitué au noir (sinon il lui faut des minutes)
		l.mettre_a_jour(1.0 / 60.0, nuit, Vector3.ZERO, Basis.IDENTITY, oeil_p)
		var nuit_oeil: float = l._globaux.get(&"oeil_nuit", -1.0)
		l.mettre_a_jour(1.0 / 60.0, jour, Vector3.ZERO, Basis.IDENTITY, oeil_p)
		mesures["%s/%s" % cas] = {"mode": l._globaux.get(&"reflets_mode", -1), "halo": l._globaux.get(&"soleil_eclairement_oeil", -1.0),
			"visiere": l.reflet_visiere.length(), "nuit": nuit_oeil, "ms": ms / 20.0}
	l.visiere = 0
	l.vue_interieure = true
	l.alleger = true
	l.objets = objets_avant
	var pil: Dictionary = mesures["true/true"]
	var vext: Dictionary = mesures["false/true"]
	var anc: Dictionary = mesures["false/false"]
	var ok33b: bool = pil.mode == 1 and pil.halo > 0.0 and pil.visiere > 0.0 and pil.nuit > 0.0 \
		and vext.mode == 2 and vext.halo == 0.0 and vext.visiere == 0.0 and vext.nuit == 0.0 \
		and anc.mode == 0 and anc.halo > 0.0 and anc.nuit > 0.0 and vext.ms < anc.ms
	_resultat(ok33b, "Lumière : allégée selon la caméra",
		"Vue pilote : reflets %d, halo %.0f lux, visière %.0f cd/m², vision de nuit %d %%. Vue extérieure : reflets %d, halo %.0f, visière %.0f, nuit %d %%, reflets %.2f ms par image (ancien calcul %.2f ms)." % [
			pil.mode, pil.halo, pil.visiere, roundi(pil.nuit * 100.0), vext.mode, vext.halo, vext.visiere, roundi(vext.nuit * 100.0), vext.ms, anc.ms])
	o.liberer()
	scene.queue_free()


## Liste des fichiers d'un dossier et de ses sous-dossiers (chemins relatifs).
func _fichiers(base: String, sous: String) -> PackedStringArray:
	var res := PackedStringArray()
	var d := DirAccess.open(base + sous)
	if d == null:
		return res
	for f in d.get_files():
		res.append(sous + f)
	for sd in d.get_directories():
		res.append_array(_fichiers(base, sous + sd + "/"))
	return res
# TESTS : ORDINATEUR DE BORD (pilote automatique, étape 1)
# =====================================================================
## Une image du jeu avec le pilote auto : il calcule ses ordres, le vaisseau les exécute.
func _image_pilote(v, p, acc: int) -> void:
	# comme dans le jeu : le pilote limite l'accélération du temps quand c'est dangereux, et calcule
	# ses ordres par petits morceaux de temps (au plus periode_controle), même en temps accéléré
	var a: int = mini(acc, p.limite_temps(v))
	var duree: float = a / 120.0
	var n: int = maxi(1, ceili(duree / p.periode_controle(v)))
	for i in n:
		p.calculer(v, duree / n)
		v.commander(p.gaz, p.ordres.x, p.ordres.y, p.ordres.z, p.force_cote)
		v.pas(duree / n)


func _ecart_angle(a: Quaternion, b: Quaternion) -> float:
	return rad_to_deg(a.angle_to(b))


func _tests_pilote_auto() -> void:
	# 27. Commande « pousser de côté » : les petits propulseurs donnent la force sans tourner
	var v = _nouveau(false)
	v.commander(0.0, 0.0, 0.0, 0.0, Vector3(8000.0, 20000.0, 0.0))
	var e: Array = v.effet_propulseurs()
	var f: Vector3 = e[0]
	var c: Vector3 = e[1]
	var ok: bool = absf(f.x - 8000.0) < 400.0 and absf(f.y - 20000.0) < 1000.0 and c.length() < 0.05 * v.couple_max.x
	_resultat(ok, "Commande de côté (pour le pilote auto)",
		"Demandé 8 kN à droite et 20 kN vers le haut : obtenu %.1f kN et %.1f kN, rotation parasite %.0f N·m (%.1f %% du maximum, le pilote auto la corrige)." % [f.x / 1000.0, f.y / 1000.0, c.length(), 100.0 * c.length() / v.couple_max.x])

	# 28. Garder le cap : le vaisseau tourne vite dans tous les sens, le pilote revient à la
	#     direction gardée et s'y arrête, rien qu'avec les propulseurs
	v = _nouveau(false)
	var p = PiloteAuto.new()
	p.activer(PiloteAuto.CAP, v)
	var garde: Quaternion = v.orientation
	v.omega = Vector3(0.3, -0.25, 0.6)
	for i in 120 * 60:
		_image_pilote(v, p, 1)
	var ecart: float = _ecart_angle(v.orientation, garde)
	_resultat(ecart < 0.2 and v.omega.length() < 1e-3,
		"Pilote auto : garder le cap",
		"Lancé en rotation à %.0f°/s : après 60 s, écart %.3f° avec le cap gardé, rotation %.4f°/s." % [rad_to_deg(Vector3(0.3, -0.25, 0.6).length()), ecart, rad_to_deg(v.omega.length())])

	# 29. Garder le cap en orbite pendant 20 minutes (le gradient de gravité tire dessus),
	#     en temps accéléré x10
	v = _nouveau(true)
	v.placer_en_orbite(100000.0)
	p = PiloteAuto.new()
	p.activer(PiloteAuto.CAP, v)
	garde = v.orientation
	var pire := 0.0
	for i in 12 * 60 * 20:
		_image_pilote(v, p, 10)
		pire = maxf(pire, _ecart_angle(v.orientation, garde))
	_resultat(pire < 0.5 and _valide(v), "Pilote auto : garder le cap en orbite (x10)",
		"20 min en orbite à 100 km : plus grand écart %.3f° (attendu < 0,5°)." % pire)

	# 30. S'arrêter dans le vide : vitesse et orientation au hasard au départ
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	var pire_v := 0.0
	var pire_t := 0.0
	var pire_g := 0.0
	for essai in 5:
		v = _nouveau(false)
		v.vx = hasard.randf_range(-300.0, 300.0)
		v.vy = hasard.randf_range(-300.0, 300.0)
		v.vz = hasard.randf_range(-300.0, 300.0)
		v.orientation = Quaternion(Vector3(hasard.randf(), hasard.randf(), hasard.randf()).normalized(), hasard.randf_range(0.0, TAU))
		p = PiloteAuto.new()
		p.activer(PiloteAuto.ARRET, v)
		var t := 0.0
		while t < 300.0 and not p.arrete:
			_image_pilote(v, p, 1)
			t += 1.0 / 120.0
			pire_g = maxf(pire_g, v.acceleration_ressentie.length() / VaisseauPhysique.G0)
		pire_v = maxf(pire_v, v.vitesse())
		pire_t = maxf(pire_t, t)
	_resultat(pire_v < 0.11 and pire_g < 3.05, "Pilote auto : s'arrêter dans le vide",
		"5 départs au hasard (jusqu'à 520 m/s) : arrêté en %.0f s au plus, vitesse restante %.3f m/s, au plus %.2f g ressentis (limite 3 g)." % [pire_t, pire_v, pire_g])

	# 31. S'arrêter près de la planète : le vaisseau finit en vol stationnaire, sans tomber
	v = _nouveau(true)
	v.px = 0.0
	v.py = R + 5000.0
	v.pz = 0.0
	v.vx = 150.0
	v.vy = -60.0
	p = PiloteAuto.new()
	p.activer(PiloteAuto.ARRET, v)
	var alt_min := INF
	for i in 120 * 180:
		_image_pilote(v, p, 1)
		alt_min = minf(alt_min, v.altitude())
	var alt_fin: float = v.altitude()
	for i in 120 * 20:
		_image_pilote(v, p, 1)
	var derive: float = absf(v.altitude() - alt_fin)
	_resultat(v.vitesse() < 0.1 and alt_min > 3000.0 and derive < 1.0 and not v.au_sol,
		"Pilote auto : s'arrêter près de la planète",
		"Parti à 5 km d'altitude à 160 m/s : plus bas %.0f m, puis immobile (%.3f m/s, %.2f m de dérive en 20 s) sur ses moteurs." % [alt_min, v.vitesse(), derive])

	# 32. S'arrêter en vol vertical : le vaisseau finit immobile, à plat (ventre vers le sol)
	v = _nouveau(false)
	v.passer_vol_vertical(true)
	for i in 120 * 5:          # loin de tout, le temps que la séquence de vol vertical se termine
		v.pas(1.0 / 120.0)
	v.gm = GM
	v.rayon_planete = R
	v.px = 0.0
	v.py = R + 2000.0
	v.pz = 0.0
	v.vx = 40.0
	v.vy = -20.0
	v.vz = 0.0
	p = PiloteAuto.new()
	p.activer(PiloteAuto.ARRET, v)
	alt_min = INF
	for i in 120 * 120:
		_image_pilote(v, p, 1)
		alt_min = minf(alt_min, v.altitude())
	var haut_vaisseau: Vector3 = Basis(v.orientation).y
	var vertical_local := Vector3(v.px, v.py, v.pz).normalized()
	var inclinaison := rad_to_deg(haut_vaisseau.angle_to(vertical_local))
	_resultat(v.vitesse() < 0.1 and inclinaison < 3.0 and alt_min > 1000.0 and not v.au_sol,
		"Pilote auto : s'arrêter en vol vertical",
		"Parti à 2 km à 45 m/s, moteurs de levage sortis : plus bas %.0f m, puis immobile (%.3f m/s), à plat (inclinaison %.1f°)." % [alt_min, v.vitesse(), inclinaison])

	# 33. S'arrêter près du sol : il freine la descente à temps et ne touche jamais le sol
	v = _nouveau(false)
	v.passer_vol_vertical(true)
	for i in 120 * 5:
		v.pas(1.0 / 120.0)
	v.gm = GM
	v.rayon_planete = R
	v.px = 0.0
	v.py = R + 250.0
	v.pz = 0.0
	v.vx = 10.0
	v.vy = -15.0
	v.vz = 0.0
	p = PiloteAuto.new()
	p.activer(PiloteAuto.ARRET, v)
	alt_min = INF
	for i in 120 * 60:
		_image_pilote(v, p, 1)
		alt_min = minf(alt_min, v.altitude())
	_resultat(alt_min > 30.0 and not v.au_sol and v.vitesse() < 0.1,
		"Pilote auto : s'arrêter près du sol",
		"Parti à 250 m en descendant à 15 m/s (vol vertical) : plus bas %.0f m (le sol n'est jamais touché), puis immobile (%.3f m/s)." % [alt_min, v.vitesse()])

	# 33 bis. S'arrêter en vol normal, à plat (problème vu en jeu le 16/11 : le vaisseau se cabrait
	# nez en haut et touchait le sol). L'ordinateur passe lui-même en vol vertical et reste à plat.
	var cas_plat := [[500.0, 30.0, -5.0], [200.0, 10.0, 0.0], [800.0, 0.0, -40.0]]
	var bilan_plat := PackedStringArray()
	var tout_bon := true
	for cp in cas_plat:
		v = _nouveau(true)
		v.orientation = Quaternion.IDENTITY      # à plat, nez à l'horizontale
		v.omega = Vector3.ZERO
		v.px = 0.0
		v.py = R + float(cp[0])
		v.pz = 0.0
		v.vx = 0.0
		v.vy = float(cp[2])
		v.vz = -float(cp[1])
		p = PiloteAuto.new()
		p.activer(PiloteAuto.ARRET, v)
		alt_min = INF
		for i in 120 * 60:
			_image_pilote(v, p, 1)
			alt_min = minf(alt_min, v.altitude())
		var penche := rad_to_deg(Basis(v.orientation).y.angle_to(Vector3(v.px, v.py, v.pz).normalized()))
		var bon: bool = v.vitesse() < 0.1 and penche < 3.0 and v.vertical >= 1.0 and not v.au_sol and not v.ecrase
		tout_bon = tout_bon and bon
		bilan_plat.append("%.0f m à %.0f m/s : plus bas %.0f m, %.2f m/s, penché %.1f°" % [cp[0], Vector2(cp[1], cp[2]).length(), alt_min, v.vitesse(), penche])
	_resultat(tout_bon, "Pilote auto : s'arrêter à plat depuis le vol normal",
		"En vol vertical tout seul, à plat, sans toucher le sol. " + " ; ".join(bilan_plat) + ".")

	# 33 ter. Atterrissage automatique (touche L) : il s'arrête à plat, sort le train, descend et se
	# pose doucement, sans jamais piquer du nez (problème vu en jeu le 16/11 avec la touche N)
	var cas_att := [[1000.0, 40.0, -5.0], [150.0, 0.0, 0.0]]
	var bilan_att := PackedStringArray()
	var att_bon := true
	for ca in cas_att:
		v = _nouveau(true)
		v.reactivite_moteurs = 0.3
		v.orientation = Quaternion.IDENTITY
		v.px = 0.0
		v.py = R + float(ca[0])
		v.pz = 0.0
		v.vz = -float(ca[1])
		v.vy = float(ca[2])
		p = PiloteAuto.new()
		p.activer(PiloteAuto.ATTERRIR, v)
		var v_touche := 0.0
		var pique := 0.0
		for i in 120 * 200:
			var vit_avant: float = v.vitesse()
			_image_pilote(v, p, 1)
			if v.vertical > 0.0:
				pique = minf(pique, rad_to_deg(asin(clampf((-Basis(v.orientation).z).dot(Vector3(v.px, v.py, v.pz).normalized()), -1.0, 1.0))))
			if v.au_sol and v_touche == 0.0:
				v_touche = vit_avant
			if v.au_sol and v.vitesse() < 0.05:
				break
		var penche_a := rad_to_deg(Basis(v.orientation).y.angle_to(Vector3(v.px, v.py, v.pz).normalized()))
		var bon_a: bool = v.au_sol and not v.ecrase and v_touche < 2.0 and penche_a < 3.0 and pique > -3.0
		att_bon = att_bon and bon_a
		bilan_att.append("%.0f m à %.0f m/s : touché à %.2f m/s, penché %.1f°, nez au plus bas %.1f°" % [ca[0], Vector2(ca[1], ca[2]).length(), v_touche, penche_a, pique])
	_resultat(att_bon, "Pilote auto : atterrir",
		"Arrêt à plat, train sorti, posé sous 2 m/s. " + " ; ".join(bilan_att) + ".")

	# 33 ter bis. Atterrir sur la planète qui tourne (jour de 2 h), à l'équateur : le sol file à 524 m/s.
	#     Le pilote auto suit le sol (vitesse par rapport au sol) et se pose sans glisser.
	v = _nouveau(true)
	v.reactivite_moteurs = 0.3
	v.omega_planete = TAU / 7200.0
	v.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)
	v.px = R + 1000.0
	v.vz = -v.omega_planete * v.px - 30.0   # tourne avec le sol, et 30 m/s de plus vers l'avant
	v.vx = -5.0
	p = PiloteAuto.new()
	p.activer(PiloteAuto.ATTERRIR, v)
	var touche_r := 0.0
	for i in 120 * 240:
		var rel_avant: float = v.vitesse_par_rapport_au_sol().length()
		_image_pilote(v, p, 1)
		if v.au_sol and touche_r == 0.0:
			touche_r = rel_avant
		if (v.au_sol and v.vitesse_par_rapport_au_sol().length() < 0.05) or v.ecrase:
			break
	var penche_r := rad_to_deg(Basis(v.orientation).y.angle_to(Vector3(v.px, v.py, v.pz).normalized()))
	_resultat(v.au_sol and not v.ecrase and touche_r < 2.0 and penche_r < 3.0,
		"Pilote auto : atterrir sur la planète qui tourne",
		"À l'équateur (sol à %.0f m/s dans l'espace), depuis 1 000 m et 30 m/s par rapport au sol : touché à %.2f m/s par rapport au sol, penché %.1f°, %s." % [
			v.omega_planete * R, touche_r, penche_r, "écrasé" if v.ecrase else "posé"])

	# 33 ter quater. Sol trop en pente : sous le vaisseau, une pente de 28° (le train n'en tient que 24°),
	#     et 50 m plus au sud, un sol plat. Le pilote auto regarde le sol avant de descendre, va au-dessus
	#     de l'endroit plat (la planète tourne : l'endroit est suivi sur le sol) et s'y pose. Sans ce choix,
	#     il se poserait sur la pente.
	var bilan_p := []
	var ok_p := true
	for chercher in [true, false]:
		v = _nouveau(true)
		v.reactivite_moteurs = 0.3
		v.omega_planete = TAU / 7200.0
		v.relief = func(_x: float, y: float, _z: float) -> float: return 0.53 * clampf(y + 40.0, 0.0, 400.0)
		v.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)
		v.px = R + 21.2 + 300.0
		v.vz = -v.omega_planete * v.px
		p = PiloteAuto.new()
		p.activer(PiloteAuto.ATTERRIR, v)
		p.pas_de_sol_plat = not chercher   # (vrai : il ne cherche pas)
		var t_p := 0.0
		for i in 120 * 300:
			_image_pilote(v, p, 1)
			t_p += 1.0 / 120.0
			if (v.au_sol and v.vitesse_par_rapport_au_sol().length() < 0.05) or v.ecrase:
				break
		var ici_p := Vector3(cos(v.angle_planete) * v.px - sin(v.angle_planete) * v.pz, v.py, sin(v.angle_planete) * v.px + cos(v.angle_planete) * v.pz)
		var pente_p: float = PiloteAuto.pente_empreinte(v, Vector3(v.px, v.py, v.pz))
		var penche_p := rad_to_deg(Basis(v.orientation).y.angle_to(Vector3(v.px, v.py, v.pz).normalized()))
		var bien: bool = v.au_sol and not v.ecrase and pente_p < PiloteAuto.PENTE_MAX_POSE and penche_p < 10.0
		if chercher:
			ok_p = bien and ici_p.y < -40.0
		bilan_p.append("%s : %s en %.0f s, sol à %.0f° sous lui, penché %.0f°, à %.0f m au sud" % [
			"en cherchant" if chercher else "sans chercher", "écrasé" if v.ecrase else ("posé" if v.au_sol else "pas posé"), t_p, pente_p, penche_p, -ici_p.y])
	_resultat(ok_p, "Pilote auto : choisir un sol assez plat",
		"Pente de 28° sous lui (le train en tient 24°), sol plat à 40 m : " + " ; ".join(bilan_p) + ".")

	# 33 ter ter. La lune : sa gravité tire le vaisseau, mais la planète est tirée aussi ; à la surface,
	#     il ne reste que la marée de la lune (≈ 2 G m R / d³), pas son attraction entière.
	var w = _nouveau(true)
	var gm_l := 6.674e-11 * 3000.0 * 4.0 / 3.0 * PI * pow(150000.0, 3.0)
	var d_l := 6.0e6
	w.ajouter_astre_mobile("lune", gm_l, func(_t: float) -> PackedFloat64Array: return PackedFloat64Array([d_l, 0.0, 0.0]))
	var g_face: Array = w.gravite(R, 0.0, 0.0)
	var maree := float(g_face[0]) + GM / (R * R)
	var attendu: float = gm_l / pow(d_l - R, 2.0) - gm_l / (d_l * d_l)
	_resultat(absf(maree - attendu) < 1e-9 and absf(maree) < 1e-4,
		"La lune : seule sa marée change le mouvement",
		"Face à la lune : %.3f µm/s² vers elle (attendu %.3f ; son attraction entière : %.1f µm/s²)." % [maree * 1e6, attendu * 1e6, gm_l / pow(d_l - R, 2.0) * 1e6])

	# 33 quater. S'arrêter sans se retourner : à 250 m/s, à plat, le vaisseau passe en vol vertical et se
	# penche nez en haut ; il ne fait jamais demi-tour (le dessus du vaisseau ne dépasse pas 100° de la verticale)
	v = _nouveau(true)
	v.reactivite_moteurs = 0.3
	v.px = 0.0
	v.py = R + 2000.0
	v.pz = 0.0
	v.vz = -250.0
	p = PiloteAuto.new()
	p.activer(PiloteAuto.ARRET, v)
	var pire_incl := 0.0
	var t_arret := -1.0
	alt_min = INF
	for i in 120 * 80:
		_image_pilote(v, p, 1)
		var haut_q := Vector3(v.px, v.py, v.pz).normalized()
		pire_incl = maxf(pire_incl, rad_to_deg((Basis(v.orientation) * Vector3.UP).angle_to(haut_q)))
		alt_min = minf(alt_min, v.altitude())
		if t_arret < 0.0 and p.arrete and v.vitesse() < 0.1:
			t_arret = float(i) / 120.0
			break
	_resultat(t_arret > 0.0 and t_arret < 40.0 and pire_incl < 100.0 and alt_min > 1500.0 and not v.ecrase,
		"Pilote auto : s'arrêter sans se retourner",
		"2 km, 250 m/s : arrêté en %.0f s (moins de 40 s), le dessus du vaisseau penché au plus de %.0f° (jamais retourné), plus bas %.0f m." % [t_arret, pire_incl, alt_min])

	# 33 quinquies. La gravité freine la montée : le vaisseau monte à 100 m/s, le pilote ne pousse pas
	# contre la montée (la gravité s'en charge) : il monte autant que s'il tombait en chute libre (≈ 510 m)
	v = _nouveau(true)
	v.reactivite_moteurs = 0.3
	v.px = 0.0
	v.py = R + 10000.0
	v.pz = 0.0
	v.vy = 100.0
	p = PiloteAuto.new()
	p.activer(PiloteAuto.ARRET, v)
	var haut_max := v.altitude()
	var t_montee := -1.0
	for i in 120 * 25:
		_image_pilote(v, p, 1)
		haut_max = maxf(haut_max, v.altitude())
		if p.arrete and v.vitesse() < 0.1:
			t_montee = float(i) / 120.0
			break
	var monte := haut_max - 10000.0
	_resultat(monte > 440.0 and monte < 560.0 and t_montee > 0.0 and not v.ecrase,
		"Pilote auto : la gravité freine la montée",
		"Montée à 100 m/s : il est monté de %.0f m (en chute libre : 510 m, donc la poussée n'a presque pas freiné la montée), puis arrêté en %.0f s." % [monte, t_montee])

	# 33 sexies. Temps accéléré : à x100 et x1000 demandés, le pilote garde le contrôle (il limite lui-même
	# l'accélération du temps près du sol) : ni écrasé, ni perdu
	var bilan_acc := PackedStringArray()
	var acc_bon := true
	for cas_acc in [["s'arrêter", PiloteAuto.ARRET, 3000.0, 100.0, -20.0, 1000], ["atterrir", PiloteAuto.ATTERRIR, 3000.0, 60.0, -10.0, 1000], ["atterrir", PiloteAuto.ATTERRIR, 20000.0, 300.0, -20.0, 100]]:
		v = _nouveau(true)
		v.reactivite_moteurs = 0.3
		v.px = 0.0
		v.py = R + float(cas_acc[2])
		v.pz = 0.0
		v.vz = -float(cas_acc[3])
		v.vy = float(cas_acc[4])
		p = PiloteAuto.new()
		p.activer(int(cas_acc[1]), v)
		var t_acc := 0.0
		var fini := false
		var impact_acc := 0.0
		alt_min = INF
		for i in 6000:
			var a_eff: int = mini(int(cas_acc[5]), p.limite_temps(v))
			_image_pilote(v, p, int(cas_acc[5]))
			t_acc += a_eff / 120.0
			alt_min = minf(alt_min, v.altitude())
			if v.ecrase:
				break
			if int(cas_acc[1]) == PiloteAuto.ARRET and p.arrete and v.vitesse() < 0.1:
				fini = true
				break
			if int(cas_acc[1]) == PiloteAuto.ATTERRIR and v.au_sol and v.vitesse() < 0.1:
				fini = true
				impact_acc = v.vitesse_impact
				break
		var bon_acc: bool = fini and not v.ecrase and impact_acc < 2.0
		acc_bon = acc_bon and bon_acc
		bilan_acc.append("%s depuis %.0f m à x%d : %s en %.0f s de jeu (impact %.1f m/s)" % [cas_acc[0], cas_acc[2], cas_acc[5], "réussi" if bon_acc else "RATÉ", t_acc, impact_acc])
	_resultat(acc_bon, "Pilote auto : temps accéléré (x100, x1000)", " ; ".join(bilan_acc) + ".")

	# 33 septies. Urgence : le vaisseau tombe vite, trop près du sol pour le vol vertical : il utilise les
	# gros moteurs, nez en haut, puis revient à plat. Il ne s'écrase pas.
	var bilan_urg := PackedStringArray()
	var urg_bon := true
	for cas_urg in [[1000.0, 0.0, -100.0], [300.0, 20.0, -30.0], [150.0, 0.0, -10.0]]:
		v = _nouveau(true)
		v.reactivite_moteurs = 0.3
		v.px = 0.0
		v.py = R + float(cas_urg[0])
		v.pz = 0.0
		v.vz = -float(cas_urg[1])
		v.vy = float(cas_urg[2])
		p = PiloteAuto.new()
		p.activer(PiloteAuto.ARRET, v)
		alt_min = INF
		var arret_urg := false
		for i in 120 * 90:
			_image_pilote(v, p, 1)
			alt_min = minf(alt_min, v.altitude())
			if v.ecrase or v.au_sol:
				break
			if p.arrete and v.vitesse() < 0.1 and not p.urgence:
				arret_urg = true
				break
		var bon_urg: bool = arret_urg and not v.ecrase and alt_min > 30.0
		urg_bon = urg_bon and bon_urg
		bilan_urg.append("%.0f m, descend à %.0f m/s : %s, plus bas %.0f m" % [cas_urg[0], -float(cas_urg[2]), "arrêté" if bon_urg else "RATÉ", alt_min])
	_resultat(urg_bon, "Pilote auto : urgence près du sol", " ; ".join(bilan_urg) + ".")

	_tests_train_ressorts()


func _tests_train_ressorts() -> void:
	# 34. Posés à différentes vitesses : les ressorts absorbent les posés normaux. 10/12/2026 : un choc trop fort
	#     ne fige plus tout. Une jambe qui arrive en bout de course trop vite casse (le vaisseau retombe sur sa
	#     coque) ; la coque qui tape trop fort est abîmée selon l'énergie du choc ; détruit seulement à 3 × la
	#     limite de la coque (9 m/s) ou quand les dégâts s'additionnent jusqu'à 100 %.
	var lignes := PackedStringArray()
	var attendu_ok := true
	for cas in [[1.0, true, "posé"], [2.0, true, "posé"], [3.0, true, "posé"], [4.0, true, "posé"], [5.0, true, "train cassé"],
			[8.0, true, "train cassé"], [2.0, false, "posé"], [5.0, false, "abîmé"], [10.0, false, "détruit"]]:
		var v = _nouveau(true)
		v.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)
		_replier_ailes(v)   # 10/12/2026 : ailes repliées pour se poser (ouvertes, leurs bouts touchent le sol)
		if cas[1]:
			v.sortir_train(true)
			v.train = 1.0
		v.px = R + (1.61 if cas[1] else 1.01)   # juste avant le contact
		v.vx = -float(cas[0])
		var acc_max := 0.0
		for i in 120 * 8:
			v.pas(1.0 / 120.0)
			acc_max = maxf(acc_max, v.acceleration_ressentie.length() / VaisseauPhysique.G0)
			if v.ecrase:
				break
		var casse := 0
		for k in v.train_casse:
			casse += int(k)
		var etat := "détruit" if v.ecrase else ("train cassé" if casse > 0 else ("abîmé" if v.degats_coque > 0.0 else "posé"))
		if etat != String(cas[2]) or not _valide(v):
			attendu_ok = false
		lignes.append("%s à %.0f m/s : %s%s (pic %.1f g)" % ["roues" if cas[1] else "ventre", cas[0], etat,
			(", coque %d %%" % roundi(100.0 * v.degats_coque)) if v.degats_coque > 0.0 and not v.ecrase else "", acc_max])
	_resultat(attendu_ok, "Posés plus ou moins durs",
		"; ".join(lignes) + ". Attendu : posés sur les roues jusqu'à 4 m/s (amortisseurs de 12 à 15 cm), au-delà les jambes cassent ; sur le ventre jusqu'à 3 m/s sans dégât, abîmé au-delà, détruit à 9 m/s.")

	# 34 bis. Après un petit crash, on repart (avant : « écrasé », plus rien ne bougeait, même pour un choc à 4 m/s).
	#     Tombé sur le ventre à 4 m/s, train rentré : coque abîmée, pas détruite ; moteurs à 10 % : il glisse sur
	#     le sol et avance. Puis d'autres chocs à 6 m/s : les dégâts s'additionnent jusqu'à le détruire.
	var b = _nouveau(true)
	b.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)
	_replier_ailes(b)
	b.px = R + 1.01
	b.vx = -4.0
	for i in 120 * 3:
		b.pas(1.0 / 120.0)
	var deg_1: float = b.degats_coque
	var p_b := Vector3(b.px, b.py, b.pz)
	for i in 120 * 4:
		b.commander(0.1, 0.0, 0.0, 0.0)
		b.pas(1.0 / 120.0)
	var avance_b := (Vector3(b.px, b.py, b.pz) - p_b).length()
	var chocs := []   # dégâts après chaque nouveau choc à 6 m/s sur le ventre
	var deg: float = b.degats_coque
	for k in 6:
		var c = _nouveau(true)
		c.orientation = b.orientation
		_replier_ailes(c)
		c.degats_coque = deg
		c.px = R + 1.01
		c.vx = -6.0
		for i in 120 * 2:
			c.pas(1.0 / 120.0)
		deg = 1.0 if c.ecrase else c.degats_coque
		chocs.append(deg)
		if c.ecrase:
			break
	var ok34b: bool = _valide(b) and not b.ecrase and deg_1 > 0.03 and deg_1 < 0.2 and avance_b > 2.0 \
		and float(chocs[0]) < 1.0 and float(chocs[0]) > deg_1 + 0.2 and chocs.size() >= 2 and chocs.size() <= 4 and deg >= 1.0
	_resultat(ok34b, "Après un petit crash, on repart",
		"Tombé sur le ventre à 4 m/s : coque abîmée à %d %% (pas détruit), puis moteurs à 10 %% : %.1f m parcourus en 4 s. Puis des chocs à 6 m/s : %s." % [
			roundi(100.0 * deg_1), avance_b, ", ".join(chocs.map(func(x): return "détruit" if float(x) >= 1.0 else "%d %%" % roundi(100.0 * float(x))))])

	# 34 ter. Rien ne passe à travers le sol. Ailes ouvertes, le bout des ailes du bas est 95 cm plus bas que les
	#     roues : posé ainsi, il repose sur le bout de ses ailes (avant, elles s'enfonçaient dans le sol sans rien
	#     toucher). Posé sur ses roues, ailes repliées, on les ouvre : elles s'arrêtent sur le sol. On rentre le
	#     train posé : il reste sorti (il porte le vaisseau) ; avant, le vaisseau tombait de 60 cm sur le ventre.
	var o = _nouveau(true)
	o.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)
	o.sortir_train(true)
	o.train = 1.0
	o.px = R + 2.6
	for i in 120 * 6:
		o.pas(1.0 / 120.0)
	var bas_o := _point_le_plus_bas(o)
	var a = _nouveau(true)
	a.orientation = o.orientation
	a.sortir_train(true)
	a.train = 1.0
	_replier_ailes(a)
	a.px = R + 1.6
	for i in 120 * 3:
		a.pas(1.0 / 120.0)
	a.ouvrir_ailes(true)
	a.sortir_train(false)
	for i in 120 * 6:
		a.pas(1.0 / 120.0)
	var bas_a := _point_le_plus_bas(a)
	var ok34t: bool = _valide(o) and _valide(a) and o.au_sol and not o.ecrase and bas_o > -0.06 and o.distance_centre() - R > 2.3 \
		and a.ailes > 0.2 and a.ailes < 0.8 and bas_a > -0.05 and a.train == 1.0 and not a.ecrase and a.degats_coque == 0.0
	_resultat(ok34t, "Rien ne passe à travers le sol",
		"Posé ailes ouvertes : il repose sur le bout de ses ailes (centre à %.2f m du sol, point le plus bas à %+.3f m). Ailes ouvertes une fois posé : arrêtées à %d %% par le sol (point le plus bas %+.3f m). Train rentré posé : %s." % [
			o.distance_centre() - R, bas_o, roundi(100.0 * a.ailes), bas_a, "il reste sorti" if a.train == 1.0 else "il rentre (%.2f)" % a.train])

	# 35. Temps accéléré x1000 posé au sol : le calcul est découpé, le vaisseau reste posé et calme
	var w = _nouveau(true)
	w.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)
	w.sortir_train(true)
	_replier_ailes(w)   # 10/12/2026 : ailes repliées pour se poser (ouvertes, leurs bouts touchent le sol)
	w.train = 1.0
	w.px = R + 1.6
	for i in 240:
		w.pas(1.0 / 120.0)
	for i in 30:
		w.pas(1000.0 / 120.0)
	var h_w: float = w.distance_centre() - R
	_resultat(_valide(w) and w.au_sol and not w.ecrase and w.vitesse() < 0.05 and h_w > 1.5 and h_w < 1.58,
		"Posé en temps accéléré x1000",
		"Après 250 s en x1000 : %.3f m du sol, vitesse %.4f m/s, écrasé : %s." % [h_w, w.vitesse(), "oui" if w.ecrase else "non"])
	_tests_pente()


## Un vaisseau posé (train sorti) sur un sol en pente : angle en degrés, sens « avant » (nez vers le
## haut de la pente) ou « cote » (pente de côté). Renvoie le vaisseau après duree s.
## rampe > 0 : la pente monte doucement de 0 à angle_deg en rampe s (vaisseau déjà posé).
## v_descente > 0 : le vaisseau arrive à plat, juste au-dessus du patin le plus haut, à cette vitesse.
func _pose_sur_pente(angle_deg: float, sens: String, duree: float, omega_p := 0.0, rampe := 0.0, v_descente := 0.0):
	var v = _nouveau(true)
	var t := [tan(deg_to_rad(angle_deg)) if rampe <= 0.0 else 0.0]
	if sens == "avant":
		v.relief = func(x: float, _y: float, z: float) -> float: return t[0] * R * z / x
	else:
		v.relief = func(x: float, y: float, _z: float) -> float: return t[0] * R * y / x
	v.omega_planete = omega_p
	v.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)
	v.sortir_train(true)
	_replier_ailes(v)   # 10/12/2026 : ailes repliées pour se poser (ouvertes, leurs bouts touchent le sol)
	v.train = 1.0
	v.px = R + 1.75
	if v_descente > 0.0:
		var demi_voie: float = absf((v.roues[2] as Vector3).x)
		v.px = R + 1.6 + demi_voie * tan(deg_to_rad(angle_deg)) + 0.05
		v.vx = -v_descente
	if omega_p != 0.0:
		v.vz = -omega_p * v.px   # posé : il tourne avec le sol
	v.set_meta("depart", Vector3(v.px, v.py, v.pz))
	for i in int(duree * 120.0):
		if rampe > 0.0:
			t[0] = tan(deg_to_rad(angle_deg * minf(1.0, i / 120.0 / rampe)))
		v.pas(1.0 / 120.0)
	return v


## Angle (degrés) entre le haut du vaisseau et la verticale du lieu de départ.
func _penche(v) -> float:
	return rad_to_deg(acos(clampf(Basis(v.orientation).y.dot(Vector3(1, 0, 0)), -1.0, 1.0)))


func _tests_pente() -> void:
	# 36. Pente de 12° nez vers le haut, 10° de côté : le frottement tient le vaisseau immobile ;
	#     le sol pousse perpendiculairement à la pente, et le total des forces du sol compense le poids.
	#     Depuis le modèle v26, les jambes arrière partent en biais : patins à 2,09 m l'un de l'autre
	#     (84 cm avant : le vaisseau se couchait dès 3,5° de pente de côté).
	var lignes := PackedStringArray()
	var ok := true
	for sens in ["avant", "cote"]:
		var v = _pose_sur_pente(12.0 if sens == "avant" else 10.0, sens, 25.0)
		var p1 := Vector3(v.px, v.py, v.pz)
		for i in 120 * 5:
			v.pas(1.0 / 120.0)
		var glisse := (Vector3(v.px, v.py, v.pz) - p1).length()
		var ressenti: float = v.acceleration_ressentie.length()
		var bon: bool = _valide(v) and v.au_sol and not v.ecrase and glisse < 0.005 and v.vitesse() < 0.002 			and absf(ressenti - 9.81) < 0.05
		ok = ok and bon
		lignes.append("%s : glisse %.4f m en 5 s, vitesse %.4f m/s, sol %.2f m/s² (poids 9,81)" % [
			"12° nez vers le haut" if sens == "avant" else "10° de côté", glisse, v.vitesse(), ressenti])
	_resultat(ok, "Posé sur une pente", "; ".join(lignes) + ". Attendu : immobile (frein de parc serré, adhérence des pneus 0,8 > tan 12° = 0,21).")

	# 37. Train arrière large (v26) : posé, le sol qui penche doucement de côté jusqu'à 22° ne le
	#     couche pas (il penche avec le sol, sans glisser : tan 22° = 0,40 < frottement 0,5) ;
	#     il se pose à plat à 1 m/s sur 8° de côté sans se coucher (le patin le plus haut touche
	#     d'abord et le fait rouler un peu).
	var d = _pose_sur_pente(22.0, "cote", 35.0, 0.0, 15.0)
	var depart_d: Vector3 = d.get_meta("depart")
	var bouge_d := (Vector3(d.px, d.py, d.pz) - depart_d).length()
	var a = _pose_sur_pente(8.0, "cote", 15.0, 0.0, 0.0, 1.0)
	var ok_37: bool = _valide(d) and _valide(a) and not d.ecrase and not a.ecrase and d.au_sol and a.au_sol 		and _penche(d) < 25.0 and bouge_d < 1.0 and _penche(a) < 10.0
	_resultat(ok_37, "Train arrière large : il tient sur une pente de côté",
		"Sol qui penche doucement jusqu'à 22° de côté : vaisseau penché de %.1f°, déplacé de %.2f m. Posé à plat à 1 m/s sur 8° de côté : penché de %.1f° (attendu ≈ 8,8°, ressorts compris)." % [
			_penche(d), bouge_d, _penche(a)])

	# 37 bis. Trop de pente : 35° nez vers le haut, posé sans freiner, il part en arrière (v26 : les
	#     patins glissaient, tan 35° = 0,70 > frottement 0,5 ; v27 : les roues roulent avant que le
	#     frein de parc ait pu se serrer) ;
	#     sol qui penche doucement jusqu'à 30° de côté : il bascule. 10/12/2026 : les bouts des ailes sont solides,
	#     il repose alors sur le bout de son aile repliée (avant, sans eux, il se couchait sur le flanc, l'aile
	#     passant à travers le sol), sans dégâts, et le calcul reste propre.
	var w = _pose_sur_pente(35.0, "avant", 6.0)
	var depart: Vector3 = w.get_meta("depart")
	var parcouru := (Vector3(w.px, w.py, w.pz) - depart).length()
	var c = _pose_sur_pente(30.0, "cote", 30.0, 0.0, 20.0)
	var sur_aile := false
	for k in c._touchait:
		var ic := int(k) - 1000
		sur_aile = sur_aile or (ic >= 0 and ic < c.coque_points.size() and String(c._coque_art[ic]).begins_with("aile"))
	var couche: bool = _penche(c) > 38.0 and sur_aile and not c.ecrase
	var sur_coque := false
	for k in w._touchait:
		sur_coque = sur_coque or int(k) >= 10
	_resultat(_valide(w) and _valide(c) and parcouru > 3.0 and couche, "Une pente trop forte : il glisse ou se couche",
		"35° nez vers le haut : %.1f m parcourus en 6 s (il ne tient pas ; sur la coque : %s). Sol qui penche jusqu'à 30° de côté : penché de %.0f°, il repose sur le bout de son aile : %s." % [
			parcouru, "oui" if sur_coque else "non", _penche(c), "oui" if sur_aile else "NON"])

	# 38. Le sol tourne avec la planète (jour de 2 h) : posé, le vaisseau tourne avec lui, sans glisser
	#     par rapport au sol. Sa vitesse dans l'espace = celle du sol (ω × r).
	var om := TAU / 7200.0
	var u = _pose_sur_pente(0.0, "avant", 20.0, om)
	var v_sol := Vector3(om * u.pz, 0.0, -om * u.px)
	var relative := (Vector3(u.vx, u.vy, u.vz) - v_sol).length()
	_resultat(_valide(u) and u.au_sol and not u.ecrase and relative < 0.01,
		"Posé sur une planète qui tourne",
		"Sol à %.1f m/s (jour de 2 h, à l'équateur) ; vaisseau à %.1f m/s dans l'espace, %.4f m/s par rapport au sol (attendu ≈ 0)." % [
			v_sol.length(), u.vitesse(), relative])
	_tests_roulage()


## Étape 6 (sol) : un vaisseau posé à plat sur un grand sol lisse, train sorti, calme.
func _pose_a_plat(angle := 0.0):
	var v = _nouveau(true)
	# haut du vaisseau vers +X, avant vers -Z (angle ≠ 0 : le tout tourné d'autant autour de l'axe Y)
	var rot := Quaternion(Vector3.UP, angle)
	v.orientation = rot * Quaternion(Vector3(0, 0, 1), -PI / 2)
	v.sortir_train(true)
	_replier_ailes(v)   # 10/12/2026 : ailes repliées pour se poser (ouvertes, leurs bouts touchent le sol)
	v.train = 1.0
	var p := Basis(rot) * Vector3(R + 1.56, 0.0, 0.0)
	v.px = p.x
	v.py = p.y
	v.pz = p.z
	for i in 240 * 2:
		v.commander(0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 240.0)
	return v


## Cap du vaisseau sur le sol (degrés, positif = tourné vers la gauche), vu d'en haut (+X).
func _cap(v) -> float:
	var av: Vector3 = Basis(v.orientation) * Vector3(0, 0, -1)
	return rad_to_deg(atan2(av.y, -av.z))   # la gauche du vaisseau est vers +Y ici


func _tests_roulage() -> void:
	# S-1. Rouler et tourner : moteurs à 2 %, la roue avant braquée à fond à gauche (lacet au sol).
	#      Les roues arrière (v27) roulent dans l'axe du vaisseau, la roue avant dans sa direction : le
	#      vaisseau tourne vers la gauche. Roue droite : il va tout droit. Rien n'est tourné « à la main » : seul
	#      le sol pousse sur la roue (et le lacet reste à 0 : aucun propulseur ne fait tourner).
	var caps := []
	var distances := []
	var restes_au_sol := true
	for b in [0.0, 1.0, -1.0]:
		var v = _pose_a_plat()
		var p0 := Vector3(v.px, v.py, v.pz)
		v.braquage_consigne = b
		for i in 240 * 6:
			v.commander(0.02, 0.0, 0.0, 0.0)
			v.pas(1.0 / 240.0)
			if i == 240 * 2:
				caps.append(_cap(v))   # cap après 2 s (ensuite, braqué à fond, il fait plus d'un demi-tour)
			if b == 0.0 and i == 240 * 4:
				caps[0] = _cap(v)   # tout droit : cap après 4 s
		restes_au_sol = restes_au_sol and v.au_sol and not v.ecrase and _valide(v)
		distances.append((Vector3(v.px, v.py, v.pz) - p0).length())
	var ok1: bool = restes_au_sol and absf(float(caps[0])) < 1.0 and float(caps[1]) > 10.0 and float(caps[2]) < -10.0 \
		and absf(float(caps[1]) + float(caps[2])) < 2.0 and float(distances[0]) > 5.0
	_resultat(ok1, "Sol : rouler et tourner avec la roue avant",
		"Moteurs à 2 %% : roue droite, cap %+.1f° après 4 s (%.0f m parcourus en 6 s) ; braquée à gauche, %+.1f° après 2 s ; à droite, %+.1f°. Toujours sur ses roues : %s." % [
			caps[0], distances[0], caps[1], caps[2], "oui" if restes_au_sol else "NON"])

	# S-2. Les freins (v27 : les trois roues, Maj) : lancé à 8 m/s puis moteurs coupés. Sans frein, il
	#      roule presque librement (seule la résistance au roulement, 0,02, le ralentit) ; freins serrés,
	#      il s'arrête en quelques mètres. Le frein ne fait que serrer la roue : la force reste sous
	#      l'adhérence du pneu (0,8) × la force qui appuie. Arrêté, gaz à zéro, le frein de parc se serre.
	var arrets := []
	var decel_max := 0.0
	var parc := false
	for f in [0.0, 1.0]:
		var v = _pose_a_plat()
		var p0 := Vector3(v.px, v.py, v.pz)
		var lance := Basis(v.orientation) * Vector3(0, 0, -8.0)
		v.vx += lance.x
		v.vy += lance.y
		v.vz += lance.z
		v._lire_vitesse()
		v.frein_parc = false   # il vient d'être lancé : le frein de parc (serré posé à l'arrêt) est desserré
		v.frein = f
		for i in 240 * 6:
			var v_avant: float = v.vitesse()
			v.commander(0.0, 0.0, 0.0, 0.0)
			v.pas(1.0 / 240.0)
			decel_max = maxf(decel_max, (v_avant - v.vitesse()) * 240.0)
		arrets.append([(Vector3(v.px, v.py, v.pz) - p0).length(), v.vitesse()])
		if f > 0.0:
			parc = v.frein_parc
	var d_libre: float = arrets[0][0]
	var d_frein: float = arrets[1][0]
	var mu_max := (VaisseauPhysique.ADHERENCE_PNEU + VaisseauPhysique.RESISTANCE_ROULEMENT) * 9.81
	var ok2: bool = float(arrets[0][1]) > 6.0 and d_libre > 40.0 and float(arrets[1][1]) < 0.05 and d_frein < 8.0 \
		and decel_max < mu_max * 1.05 and parc
	_resultat(ok2, "Sol : les freins des roues",
		"Lancé à 8 m/s : sans frein, il roule encore à %.1f m/s après 6 s (%.0f m). Freins serrés : arrêté en %.1f m. Freinage le plus fort : %.2f m/s² (le pneu en permet au plus %.2f). Frein de parc serré à l'arrêt : %s." % [
			arrets[0][1], d_libre, d_frein, decel_max, mu_max, "oui" if parc else "NON"])


	# S-4. Tête-à-queue : avec les patins (v26), lancé à 30 m/s avec une toute petite rotation, le
	#      vaisseau partait en tête-à-queue. Avec les roues arrière (v27), qui accrochent le sol de côté
	#      derrière le centre de gravité (train tricycle, comme un avion), il revient tout seul dans
	#      l'axe, même sans stabilisateur. Avec le stabilisateur (T), il reste encore plus droit.
	#      Rien n'est tourné « à la main ».
	var caps4 := []
	for avec_t in [false, true]:
		var v = _pose_a_plat()
		var lance := Basis(v.orientation) * Vector3(0, 0, -30.0)
		v.vx += lance.x
		v.vy += lance.y
		v.vz += lance.z
		v._lire_vitesse()
		v.frein_parc = false
		v.omega = Vector3(0.0, 0.02, 0.0)
		var cap_max := 0.0
		for i in 240 * 8:
			var l := 0.0
			if avec_t:
				l = v.ordres_stabilisateur(1.0 / 120.0).y
				v.braquage_consigne = l
			v.commander(0.0, 0.0, l, 0.0)
			v.pas(1.0 / 240.0)
			cap_max = maxf(cap_max, absf(_cap(v)))
		caps4.append([cap_max, v.au_sol and not v.ecrase and _valide(v), absf(_cap(v)), v.vitesse()])
	var ok4: bool = float(caps4[0][0]) < 3.0 and float(caps4[0][2]) < 1.0 and caps4[0][1] and float(caps4[1][0]) < 3.0 and caps4[1][1] \
		and float(caps4[0][3]) > 25.0
	_resultat(ok4, "Sol : il roule droit, sans tête-à-queue (roues arrière)",
		"Lancé à 30 m/s, petite rotation de 1°/s : sans stabilisateur, le nez tourne au plus de %.1f° et revient à %.1f° (avec les patins v26 : tête-à-queue) ; avec le stabilisateur, au plus %.1f°. Encore %.0f m/s après 8 s. Toujours sur ses roues : %s." % [
			caps4[0][0], caps4[0][2], caps4[1][0], caps4[0][3], "oui" if caps4[0][1] and caps4[1][1] else "NON"])

	# S-5. Accroche au sol précise : posé, une petite poussée de côté (sous le frottement) fait plier les
	#      accroches des roues de quelques centimètres, puis tout s'arrête. Les positions sur le sol sont
	#      gardées en 64 bits : en 32 bits, à 600 km du centre, elles ne voyaient que des pas de 6 cm. Le
	#      même essai est fait à deux endroits de la planète (sur l'axe X, où les petits mouvements de côté
	#      se voient bien même en 32 bits, et à 45° de là) : le vaisseau doit faire exactement pareil.
	var d5 := []
	for angle in [0.0, PI / 4.0]:
		var v5 = _pose_a_plat(angle)
		var p5 := Vector3(v5.px, v5.py, v5.pz)
		for i in 240 * 2:
			v5.commander(0.0, 0.0, 0.0, 0.0, Vector3(12000.0, 0.0, 0.0))
			v5.pas(1.0 / 240.0)
		d5.append([(Vector3(v5.px, v5.py, v5.pz) - p5).length(), v5.vitesse_par_rapport_au_sol().length(), v5.au_sol])
	var ok5: bool = float(d5[0][0]) > 0.02 and absf(float(d5[1][0]) - float(d5[0][0])) < 1e-4 \
		and float(d5[1][1]) < 0.01 and d5[1][2]
	_resultat(ok5, "Sol : accroche des roues précise partout (64 bits)",
		"Posé, poussé de côté par 12 kN (moins que le frottement) : il se décale de %.3f cm sur l'axe X, %.3f cm à 45° de là (attendu : pareil), puis s'arrête (%.3f m/s)." % [
			float(d5[0][0]) * 100.0, float(d5[1][0]) * 100.0, d5[1][1]])

	# S-6. Temps accéléré près du sol : chaque pas y est découpé en morceaux de 1/240 s (ressorts du
	#      train). À x1000 et plus, cela faisait des milliers de calculs par image : le jeu se figeait
	#      (jusqu'à plusieurs secondes par image). Près du sol, le temps est donc limité à x100 ; en orbite,
	#      la limite du sol ne joue pas (x10 millions demandé : x100 000 permis, comme avant).
	var j6 = Jeu.new()
	j6.vaisseau = _pose_a_plat()
	var permis_sol: int = j6.temps_permis(100000)
	var t6 := Time.get_ticks_usec()
	for i in 10:
		j6.vaisseau.commander(0.0, 0.0, 0.0, 0.0)
		for k in (mini(permis_sol, 25) if permis_sol <= 1000 else 100):   # comme une image du jeu
			j6.vaisseau.pas(Jeu.pas_physique(permis_sol))
	var ms6 := (Time.get_ticks_usec() - t6) / 10000.0
	var calme6: bool = j6.vaisseau.au_sol and j6.vaisseau.vitesse_par_rapport_au_sol().length() < 0.01
	j6.vaisseau = _nouveau(true)
	j6.vaisseau.placer_en_orbite(250000.0)
	var permis_orbite: int = j6.temps_permis(10000000)
	j6.free()
	_resultat(permis_sol == Jeu.TEMPS_MAX_SOL and permis_orbite == Jeu.TEMPS_TOUJOURS and calme6,
		"Sol : temps accéléré limité près du sol (le jeu ne se fige plus)",
		"Posé, x100 000 demandé : x%d permis (%.0f ms de calcul par image ici ; avant, x100 000 était permis : plusieurs secondes par image). Posé et calme : %s. En orbite à 250 km, x10 millions demandé : x%d permis." % [
			permis_sol, ms6, "oui" if calme6 else "NON", permis_orbite])


# =====================================================================
# TESTS DU MODÈLE v25 : VRAIES MASSES, BUSES ENCASTRÉES, DROÏDE
# =====================================================================
func _tests_v25() -> void:
	var v = _nouveau(false)
	# a. masse, centre de gravité et inertie : calculés à partir des pièces du plan (atelier, étape 1), proches
	#    de l'ancien calcul de Blender (masses_godot.json). L'ancien calcul de l'inertie avait été fait « par
	#    différence » (v26, v27 : pièces nouvelles en masses ponctuelles) : le plan, qui compte la forme de
	#    chaque pièce, donne un peu plus (roulis +10 %). Masse et centre de gravité : presque identiques.
	var f := FileAccess.open("res://modeles/vaisseau/masses_godot.json", FileAccess.READ)
	var j = JSON.parse_string(f.get_as_text()) if f != null else null
	var ok_a := false
	var det_a := "fichier masses_godot.json illisible"
	if j is Dictionary:
		var cg: Array = j["centre_gravite_godot_m"]
		var ip: Dictionary = j["inertie_principale_godot_kg_m2"]
		var e_cg: float = (v.centre_gravite - Vector3(cg[0], cg[1], cg[2])).length()
		var ancien := Vector3(ip["x_tangage"], ip["y_lacet"], ip["z_roulis"])
		var e_i := Vector3(v.inertie.x / ancien.x - 1.0, v.inertie.y / ancien.y - 1.0, v.inertie.z / ancien.z - 1.0)
		var mp: Dictionary = v.plan.proprietes_masse()
		# (09/12 : + les fils de cuivre posés d'office, environ 1,5 kg, que Blender ne comptait pas)
		ok_a = absf(v.masse - float(j["masse_totale_kg"])) < 3.0 and e_cg < 0.01 and absf(e_i.x) < 0.15 and absf(e_i.y) < 0.15 \
			and absf(e_i.z) < 0.15 and v.masse == float(mp["masse"]) and v.centre_gravite == mp["centre"]
		det_a = "Masse %.1f kg (Blender %.1f), centre de gravité à %.4f m derrière l'origine (écart %.4f m), inertie %.0f / %.0f / %.0f kg·m² (écarts %+.1f %%, %+.1f %%, %+.1f %%)." % [
			v.masse, float(j["masse_totale_kg"]), v.centre_gravite.z, e_cg, v.inertie.x, v.inertie.y, v.inertie.z,
			100.0 * e_i.x, 100.0 * e_i.y, 100.0 * e_i.z]
	_resultat(ok_a, "Vraies masses du modèle (calculées par le plan)", det_a)

	# b. plein gaz vers l'avant : les moteurs sont alignés avec le centre de gravité, aucune rotation
	v = _nouveau(false)
	v.commander(1.0, 0.0, 0.0, 0.0)
	for i in 240:
		v.commander(1.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 120.0)
	_resultat(v.omega.length() < 1e-3, "Plein gaz autour du vrai centre de gravité",
		"2 s plein gaz : %.0f m/s, rotation %.6f rad/s (attendu ≈ 0). Accélération %.1f g (8,46 t)." % [v.vitesse(), v.omega.length(), v.poussee_avant_max / v.masse / 9.80665])

	# c. les 10 buses sont exactement là où le modèle les dessine, et poussent dans le même sens
	var scene := load("res://modeles/vaisseau/vaisseau_exterieur.glb") as PackedScene
	var ecart := INF
	var ecart_dir := INF
	var trouvees := 0
	if scene != null:
		var m := scene.instantiate()
		ecart = 0.0
		ecart_dir = 0.0
		for t in v.rcs:
			if int(t["axe"]) >= 0:
				continue
			var n := m.find_child("Point_rcs_" + String(t["nom"]).replace(" ", "_"), true, false) as Node3D
			if n == null:
				continue
			trouvees += 1
			var e = n.get_meta("extras", {})
			var d: Array = e.get("poussee_godot", [0, 0, 0]) if e is Dictionary else [0, 0, 0]
			ecart = maxf(ecart, ((t["position"] as Vector3) - n.position).length())
			ecart_dir = maxf(ecart_dir, ((t["direction"] as Vector3) - Vector3(d[0], d[1], d[2]).normalized()).length())
		var droide_ok: bool = m.find_child("Point_droide", true, false) != null and load("res://modeles/vaisseau/droide.glb") != null
		m.free()
		_resultat(trouvees == 10 and ecart < 0.005 and ecart_dir < 0.01 and droide_ok, "Buses encastrées et droïde",
			"%d buses sur 10 trouvées dans le modèle, écart de position %.4f m, de direction %.4f. Logement et modèle du droïde : %s." % [trouvees, ecart, ecart_dir, "trouvés" if droide_ok else "ABSENTS"])
	else:
		_resultat(false, "Buses encastrées et droïde", "modèle extérieur introuvable")

	# d. freiner sans se retourner : les buses du nez poussent vers l'arrière, sans faire tourner
	v = _nouveau(false)
	v.vz = -10.0   # 10 m/s vers l'avant
	var frein := Vector3(0, 0, 12000.0)
	for i in 600:
		v.commander(0.0, 0.0, 0.0, 0.0, frein)
		v.pas(1.0 / 120.0)
	var att_d: float = 10.0 - 12000.0 / v.masse * 5.0
	var ok_d: bool = absf(-v.vz - att_d) < 0.05 and v.omega.length() < 2e-3 and absf(v.vx) < 0.05 and absf(v.vy) < 0.05
	_resultat(ok_d, "Freinage par les buses du nez",
		"Freiné 5 s à 12 kN : %.3f m/s restants (attendu %.3f), rotation %.5f rad/s, dérive de côté %.3f m/s (attendu ≈ 0)." % [-v.vz, att_d, v.omega.length(), Vector2(v.vx, v.vy).length()])


# =====================================================================
# TESTS : RELATIVITÉ RESTREINTE (étape A du programme « Einstein »)
# =====================================================================
func _tests_relativite() -> void:
	var c: float = VaisseauPhysique.C

	# R1. Poussée constante (ce que sent le pilote ne change pas) : mouvement « hyperbolique » d'Einstein.
	#     Vu de la planète : v = αt / √(1 + (αt/C)²), distance = C²/α·(√(1 + (αt/C)²) − 1),
	#     horloge du pilote τ = C/α·asinh(αt/C). On pousse 10 000 fois plus fort que les vrais moteurs
	#     pour approcher C en quelques minutes.
	var v = _nouveau(false)
	v.regler_poussee(10000.0)
	var dt := 0.2
	var n := 5000
	var alpha := 0.0
	for i in n:
		_plein_gaz_stabilise(v, dt)
		v.pas(dt)
		alpha += v.acceleration_ressentie.length() / n
	var t: float = v.temps_univers
	var at: float = alpha * t / c
	var b_att: float = at / sqrt(1.0 + at * at)
	var x_att: float = c * c / alpha * (sqrt(1.0 + at * at) - 1.0)
	var tau_att: float = c / alpha * log(at + sqrt(1.0 + at * at))
	var dist: float = sqrt(v.px * v.px + v.py * v.py + v.pz * v.pz)
	var ok1: bool = absf(v.beta() - b_att) < 1e-4 and absf(dist - x_att) < 1e-4 * x_att and absf(v.temps_pilote - tau_att) < 1e-4 * tau_att \
		and v.omega.length() < 1e-3
	_resultat(ok1, "Relativité : poussée constante près de la lumière",
		"%.0f g pendant %.0f s (horloge de l'univers) : vitesse %.6f c (Einstein : %.6f c ; Newton aurait dit %.1f c), distance %s m (attendu %s), horloge du pilote %.2f s (attendu %.2f)." % [alpha / VaisseauPhysique.G0, t, v.beta(), b_att, at, String.num_scientific(dist), String.num_scientific(x_att), v.temps_pilote, tau_att])

	# R2. On continue 100 fois plus fort, très longtemps : la vitesse s'approche de C sans jamais l'atteindre,
	#     et la rapidité, elle, continue de grandir régulièrement (elle s'additionne à chaque poussée).
	var r_avant: float = v.rapidite()
	var tau_avant: float = v.temps_pilote
	v.regler_poussee(100000.0)
	var dr_att := 0.0
	for i in 2000:
		_plein_gaz_stabilise(v, 1.0)
		var tau0: float = v.temps_pilote
		v.pas(1.0)
		# rapidité gagnée = poussée ressentie dans l'axe du mouvement × temps du pilote / C
		var n2 := Vector3(v.ux, v.uy, v.uz).normalized()
		dr_att += (v.temps_pilote - tau0) * v.acceleration_ressentie.dot(n2) / c
	var ok2: bool = v.vitesse() < c and is_finite(v.vitesse()) and v.gamma() > 50.0 \
		and absf((v.rapidite() - r_avant) - dr_att) < 1e-3 * dr_att
	_resultat(ok2, "Relativité : jamais plus vite que la lumière",
		"Après 2 000 s de plus à %.0f g : vitesse = C − %.3f m/s (%.10f c), γ = %.0f. La rapidité a gagné %.3f (attendu %.3f = accélération dans l'axe × temps du pilote / C)." % [v.acceleration_ressentie.length() / VaisseauPhysique.G0, c - v.vitesse(), v.beta(), v.gamma(), v.rapidite() - r_avant, dr_att])

	# R3. En roue libre à 0,6 c : γ = 1,25, l'horloge du pilote avance de 80 s quand celle de l'univers avance de 100 s.
	v = _nouveau(false)
	v.vx = 0.6 * c
	for i in 100:
		v.pas(1.0)
	var ok3: bool = absf(v.temps_pilote - 80.0) < 1e-9 and absf(v.temps_univers - 100.0) < 1e-9 \
		and absf(v.vx - 0.6 * c) < 1e-6 and absf(v.px - 60.0 * c) < 1e-3 and absf(v.gamma() - 1.25) < 1e-12
	_resultat(ok3, "Relativité : l'horloge du pilote retarde",
		"Roue libre à 0,6 c pendant 100 s de l'univers : pilote %.9f s (attendu 80), γ = %.12f (attendu 1,25), vitesse inchangée (%.6f c)." % [v.temps_pilote, v.gamma(), v.vx / c])

	# R4. À petite vitesse, c'est exactement Newton (vitesse = poussée / masse × temps).
	v = _nouveau(false)
	var v_newton := 0.0
	for i in 1200:
		_plein_gaz_stabilise(v, 1.0 / 120.0)
		v.pas(1.0 / 120.0)
		v_newton += v.acceleration_ressentie.length() / 120.0   # ce que sent le pilote × temps
	var ok4: bool = absf(v.vitesse() - v_newton) < 1e-6 * v_newton and absf(v.temps_univers - v.temps_pilote) < 1e-9
	_resultat(ok4, "Relativité : à petite vitesse, c'est Newton",
		"10 s plein gaz (vrais moteurs) : %.6f m/s (Newton, accélération ressentie × temps : %.6f m/s). Le pilote a vieilli de %s s de moins que l'univers (invisible)." % [v.vitesse(), v_newton, String.num_scientific(v.temps_univers - v.temps_pilote)])

	# R5. La puissance des moteurs se règle en jeu, et le vaisseau pousse toujours droit, sans tourner.
	v = _nouveau(false)
	var p1: float = v.poussee_avant_max
	v.regler_poussee(1000.0)
	var p1000: float = v.poussee_avant_max
	for i in 240:
		v.commander(1.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 120.0)
	var w5: float = v.omega.length()
	var a5: float = v.acceleration_ressentie.length() / VaisseauPhysique.G0
	v.regler_poussee(1.0)
	var ok5: bool = absf(p1000 / p1 - 1000.0) < 5.0 and w5 < 1e-3 and absf(v.poussee_avant_max - p1) < 1e-6 * p1 \
		and absf(v.poussee_moteur() - v.poussee_moteur_nominale) < 1e-6
	_resultat(ok5, "Puissance des moteurs modifiable",
		"x1 : %.0f kN ; x1000 : %.0f MN (%.0f g ressentis), rotation après 2 s plein gaz %.6f rad/s (attendu ≈ 0) ; retour à x1 : %.0f kN." % [p1 / 1000.0, p1000 / 1e6, a5, w5, v.poussee_avant_max / 1000.0])

	# R6. Horloge au fond d'un puits de gravité (relativité générale) : au repos à une distance r d'un astre
	#     très dense, le temps passe √(1 − 2GM/(r·C²)) fois moins vite. Ici 2GM/(rC²) = 0,2 → 0,894.
	#     Einstein B : la physique compte en coordonnées « isotropes » (r) ; le rayon de Schwarzschild
	#     (celui de la formule) y vaut R = r·(1 + G·M/(2·r·C²))².
	v = _nouveau(false)
	var r6 := 1.0e9
	v.gm = 0.1 * r6 * c * c
	var m6: float = v.gm / (c * c)
	v.px = r6 * (1.0 - m6 / r6 + sqrt(1.0 - 2.0 * m6 / r6)) / 2.0   # là, R = 1e9 m : 2GM/(R·C²) = 0,2
	v.pas(1e-4)
	var f6: float = v.temps_pilote / v.temps_univers
	var ok6: bool = absf(f6 - sqrt(0.8)) < 1e-6
	# et sur la planète du jeu : un écart d'environ 1 seconde tous les 160 ans
	var w6 = _nouveau(true)
	w6.px = R + 1.0
	var f_sol: float = sqrt(1.0 - 2.0 * GM / (R * c * c))
	_resultat(ok6, "Relativité : le temps ralentit près d'un astre",
		"Près d'un astre très dense : %.7f s du pilote par seconde de l'univers (attendu %.7f). Au sol de la planète du jeu : 1 − %s (une seconde de retard tous les %.0f ans)." % [f6, sqrt(0.8), String.num_scientific(1.0 - f_sol), 1.0 / (1.0 - f_sol) / (365.25 * 86400.0)])

	# R7. Une vitesse trop grande écrite à la main (ou par erreur) est ramenée juste sous C.
	v = _nouveau(false)
	v.vx = 2.0 * c
	v.pas(0.01)
	_resultat(v.vitesse() < c and is_finite(v.px) and is_finite(v.gamma()), "Relativité : vitesse impossible corrigée",
		"Vitesse écrite à 2 C : ramenée à %.15f c (γ = %s), position valide." % [v.beta(), String.num_scientific(v.gamma())])

	# R8. Affichage des horloges et des nombres dans le jeu.
	var d8: String = Jeu._duree(2.0 * 365.25 * 86400.0 + 3.0 * 86400.0 + 3725.5)
	var f8: String = Jeu._fraction_c(0.9999995)
	var n8: String = Jeu._nombre(1234567.0)
	var ok8: bool = d8 == "2 ans 3 j 01:02:05.5" and f8.begins_with("0,999999") and n8 == "1 234 567"
	var cmd = Commandes.new()
	for nom in ["poussee_plus", "poussee_moins", "temps_x10000", "temps_x100000"]:
		ok8 = ok8 and cmd.liaisons.has(nom) and cmd.liaisons[nom]["clavier"] != ""
	_resultat(ok8, "Relativité : horloges et touches dans le jeu",
		"« %s », « %s c », « %s » ; touches 5 et 6 (temps x10 000 et x100 000), 7 et 8 (puissance des moteurs)." % [d8, f8, n8])


## Plein gaz vers l'avant, le stabilisateur tient le cap (comme le pilote avec la touche T).
func _plein_gaz_stabilise(v, dt: float) -> void:
	var s: Vector3 = v.ordres_stabilisateur(dt)
	v.commander(1.0, s.x, s.y, s.z)


# =====================================================================
# TESTS : EINSTEIN A3, UN REPÈRE PAR SYSTÈME D'ÉTOILE
# =====================================================================
func _norme3(p: PackedFloat64Array) -> float:
	return sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2])


func _ecart3(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return sqrt((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2)


## Écart entre deux nombres voisins de l'ordinateur (64 bits) autour de x : la précision des positions.
func _precision(x: float) -> float:
	return pow(2.0, floor(log(absf(x)) / log(2.0)) - 52.0)


## Un vaisseau dans la vraie situation du jeu : planète, gravité de la maison, repères.
func _vaisseau_maison() -> Array:
	var v = _nouveau(true)
	v.omega_planete = TAU / 7200.0
	v.placer_en_orbite(100000.0)
	var r = Reperes.new()
	r.preparer(v)
	return [v, r]


## Place le vaisseau (repère de la maison) à la fraction f du chemin vers le système i, filant vers lui à b·c.
func _placer_vers(v, r, i: int, f: float, b: float) -> void:
	var c: float = Reperes.C
	var cible: PackedFloat64Array = r.centre_maison(i, 0.0)
	var d := _norme3(cible)
	v.px = cible[0] * f
	v.py = cible[1] * f
	v.pz = cible[2] * f
	v.vx = cible[0] / d * b * c
	v.vy = cible[1] / d * b * c
	v.vz = cible[2] / d * b * c
	v.gamma()


func _tests_reperes() -> void:
	var c: float = Reperes.C
	var al: float = Reperes.ANNEE_LUMIERE

	# A3-1. Les vraies étoiles voisines, à leur vraie place.
	var r = Reperes.new()
	var soleil: PackedFloat64Array = r.systemes[0]["etoiles"][0]["p"]
	var d_alpha := _ecart3(r.centre_maison(1, 0.0), soleil) / al
	var d_prox := _ecart3(r.centre_maison(2, 0.0), soleil) / al
	var d_ap := _ecart3(r.centre_maison(1, 0.0), r.centre_maison(2, 0.0)) / Reperes.UA
	# vitesses du catalogue : comptées depuis le Soleil (qui tourne autour de sa compagne, repère B)
	var vs0: PackedFloat64Array = r.solaire.vitesse_soleil(0.0)
	var va := PackedFloat64Array()
	for k in 3:
		va.append(float(r.systemes[1]["v"][k]) - vs0[k])
	var v_alpha: float = _norme3(va)
	var vr: float = 0.0
	var n_a: PackedFloat64Array = r.centre_maison(1, 0.0)
	for k in 3:
		vr += va[k] * (n_a[k] - soleil[k]) / (d_alpha * al)
	var ok1: bool = absf(d_alpha - 4.366) < 0.01 and absf(d_prox - 4.246) < 0.01 and absf(d_ap - 13000.0) < 600.0 \
		and absf(v_alpha - 32400.0) < 600.0 and absf(vr + 22400.0) < 1.0
	_resultat(ok1, "Repères : les vraies étoiles voisines",
		"Alpha du Centaure à %.3f années-lumière (attendu 4,37), Proxima à %.3f (attendu 4,25), %.0f UA entre les deux (attendu ≈ 13 000). Alpha du Centaure file à %.1f km/s par rapport au Soleil, dont %.1f km/s vers nous." % [d_alpha, d_prox, d_ap, v_alpha / 1000.0, -vr / 1000.0])

	# A3-2. La transformation de Lorentz : aller-retour exact, et « l'intervalle d'espace-temps »
	#       c²t² − distance² est le même vu des deux repères (c'est ce que dit Einstein).
	var t0 := 3.0e7
	var x0 := PackedFloat64Array([1.0e12, -3.0e11, 2.0e12])
	var ev: Array = r.vers_b(1, t0, x0)
	var retour: Array = r.depuis_b(1, ev[0], ev[1])
	var o: PackedFloat64Array = r.systemes[1]["o"]
	var dx := PackedFloat64Array([ev[1][0] - o[0], ev[1][1] - o[1], ev[1][2] - o[2]])
	var s_maison: float = (c * float(ev[0])) ** 2 - (dx[0] ** 2 + dx[1] ** 2 + dx[2] ** 2)
	var s_alpha: float = (c * t0) ** 2 - _norme3(x0) ** 2
	var u0 := PackedFloat64Array([0.3 * c, 2.0 * c, -0.1 * c])
	var u_retour: PackedFloat64Array = r.vitesse_depuis_maison(1, r.vitesse_vers_maison(1, u0))
	var tol2 := 2.0 * _precision(_norme3(o))
	var ok2: bool = absf(float(retour[0]) - t0) < 1e-6 and _ecart3(retour[1], x0) <= tol2 \
		and absf(s_maison - s_alpha) < 1e-9 * absf(s_alpha) and _ecart3(u_retour, u0) < 1e-6
	_resultat(ok2, "Repères : transformation de Lorentz",
		"Aller-retour Alpha du Centaure → repère du Soleil et de sa compagne → Alpha du Centaure : écart %s s et %s m (les nombres comptés depuis chez nous, à 4 années-lumière, n'ont que %.0f m de précision : c'est pour ça qu'il faut un repère par étoile). Intervalle c²t² − d² : %s (repère d'Alpha) contre %s (chez nous)." % [String.num_scientific(absf(float(retour[0]) - t0)), String.num_scientific(_ecart3(retour[1], x0)), tol2 / 2.0, String.num_scientific(s_alpha), String.num_scientific(s_maison)])

	# A3-3. Le voyage : à mi-chemin, le vaisseau passe dans le repère d'Alpha du Centaure. Il est au
	#       même endroit, au même moment (vu de la maison), à la même vitesse : seuls ses nombres changent.
	var vr3 := _vaisseau_maison()
	var v = vr3[0]
	r = vr3[1]
	_placer_vers(v, r, 1, 0.5, 0.9)
	v.temps_univers = 4.6e7
	v.temps_pilote = 2.0e7
	var avant: Array = r.evenement_maison(v)
	var v_avant: PackedFloat64Array = r.vitesse_maison(v)
	var reste = r.verifier(v)   # encore à mi-chemin (marge) : pas de changement
	var u_avant := PackedFloat64Array([v.ux, v.uy, v.uz])
	var visites := PackedStringArray()
	for i in 860:   # 860 × 1 jour à 0,9 c : presque jusqu'à Alpha du Centaure
		v.pas(86400.0)
		if r.verifier(v):
			visites.append(r.nom_courant())
	var apres: Array = r.evenement_maison(v)
	var dist_a: float = sqrt(v.px * v.px + v.py * v.py + v.pz * v.pz) / al
	var ok3: bool = not reste and r.courant == 1 and r.changements == 2 and visites[0] == "Proxima du Centaure" and v.gm == r.systemes[1]["etoiles"][0]["gm"] \
		and v.rayon_planete == 0.0 and v.autres_astres.size() == 1 and absf(v.beta() - 0.9) < 1e-3 \
		and v.temps_pilote > 2.0e7 and dist_a < 0.1
	# le changement lui-même ne déplace rien : on le refait sur une copie à l'endroit du passage
	var w = _nouveau(true)
	var rw = Reperes.new()
	rw.preparer(w)
	_placer_vers(w, rw, 1, 0.55, 0.9)
	w.temps_univers = 1.0e8
	var e_avant: Array = rw.evenement_maison(w)
	var vm_avant: PackedFloat64Array = rw.vitesse_maison(w)
	var tp: float = w.temps_pilote
	rw.passer(w, 1)
	var e_apres: Array = rw.evenement_maison(w)
	var vm_apres: PackedFloat64Array = rw.vitesse_maison(w)
	var saut_m := _ecart3(e_avant[1], e_apres[1])
	var saut_v := _ecart3(vm_avant, vm_apres)
	var tol_m := 4.0 * _precision(_norme3(e_avant[1]))
	ok3 = ok3 and saut_m <= tol_m and saut_v < 1e-6 and absf(float(e_apres[0]) - float(e_avant[0])) < 1e-6 and w.temps_pilote == tp
	_resultat(ok3, "Repères : passage dans le repère d'Alpha du Centaure",
		"Parti à 0,9 c depuis mi-chemin vers Alpha du Centaure : repères traversés %s (Proxima, plus proche du chemin, d'abord) ; après 860 jours, repère « %s », à %.3f années-lumière d'Alpha du Centaure A, vitesse %.6f c ; gravité d'Alpha A + B. Au passage : déplacement %.1f m (précision des nombres à cette distance : %.1f m), vitesse %s m/s, heure de la maison %s s : rien ne bouge vraiment." % [" → ".join(visites), r.nom_courant(), dist_a, v.beta(), saut_m, tol_m / 4.0, String.num_scientific(saut_v), String.num_scientific(absf(float(e_apres[0]) - float(e_avant[0])))])

	# A3-4. Pourquoi un repère par étoile : dans le repère d'Alpha du Centaure, à 1 UA de A, les nombres
	#       gardent 0,03 mm de précision ; comptés depuis la maison, ce serait 8 m. Et l'orbite reste ronde.
	v = w
	r = rw
	var gm_a: float = v.gm
	var r_orb := Reperes.UA
	v.px = r_orb
	v.py = 0.0
	v.pz = 0.0
	v.vx = 0.0
	v.vy = 0.0
	v.vz = -sqrt(gm_a / r_orb)
	v.autres_astres = []   # A seule, pour comparer à Kepler
	var r_min := INF
	var r_max := 0.0
	for i in 2000:
		v.pas(600.0)
		var rr: float = v.distance_centre()
		r_min = minf(r_min, rr)
		r_max = maxf(r_max, rr)
	var prec_local := _precision(r_orb)
	var prec_maison := _precision(_norme3(r.centre_maison(1, 0.0)))
	var g_a: float = gm_a / (r_orb * r_orb)
	var ok4: bool = prec_local < 1e-4 and prec_maison > 4.0 and (r_max - r_min) < 1.0e-6 * r_orb and absf(g_a - 0.006397) < 1e-4
	_resultat(ok4, "Repères : précision autour d'une autre étoile",
		"Orbite à 1 UA d'Alpha du Centaure A (gravité %.5f m/s²) : rayon entre %s et %s m pendant 14 jours. Précision des positions : %s m dans ce repère, %.0f m si on comptait depuis la maison." % [g_a, String.num_scientific(r_min), String.num_scientific(r_max), String.num_scientific(prec_local), prec_maison])

	# A3-5. Retour à la maison : la planète, sa gravité, son relief et sa rotation reviennent, et la planète
	#       a tourné pendant tout le voyage (heure de la maison).
	vr3 = _vaisseau_maison()
	v = vr3[0]
	r = vr3[1]
	var gm_p: float = v.gm
	var n_astres: int = v.autres_astres.size()
	var angle0: float = v.angle_planete
	_placer_vers(v, r, 1, 0.55, 0.0)
	r.passer(v, 1)
	var t_dep: float = r.heure_maison(v)
	# repartir vers la maison : à 0,4 du chemin depuis la maison, il repasse dans son repère
	var m5: PackedFloat64Array = r.centre_maison(1, t_dep + 3.0e7)
	var x5 := PackedFloat64Array([m5[0] * 0.4, m5[1] * 0.4, m5[2] * 0.4])
	var loc5: Array = r.depuis_maison(1, t_dep + 3.0e7, x5)
	v.px = loc5[1][0]
	v.py = loc5[1][1]
	v.pz = loc5[1][2]
	v.temps_univers = loc5[0]
	var change5: bool = r.verifier(v)
	var t_ret: float = r.heure_maison(v)
	var angle_att := fposmod(angle0 + TAU / 7200.0 * (t_ret - t_dep), TAU)
	var ok5: bool = change5 and r.a_la_maison() and v.gm == gm_p and v.rayon_planete == R and v.autres_astres.size() == n_astres \
		and absf(v.omega_planete - TAU / 7200.0) < 1e-12 and absf(angle_difference(v.angle_planete, angle_att)) < 1e-6 \
		and absf(v.temps_univers - t_ret) < 1e-6
	_resultat(ok5, "Repères : retour à la maison",
		"Revenu dans le repère « %s » : gravité de la planète, sol et %d autres astres (Soleil, compagne ; dans le jeu, la lune en plus) retrouvés. Heure de la maison %.0f s : la planète a tourné pendant le voyage (angle %.4f rad, attendu %.4f)." % [r.nom_courant(), v.autres_astres.size(), t_ret, v.angle_planete, angle_att])

	# A3-6. La gravité du Soleil (et de la compagne) dans le repère de la maison : près de la planète,
	#       seule leur marée reste (minuscule) ; loin d'elle, le vaisseau tombe vers le Soleil.
	vr3 = _vaisseau_maison()
	v = vr3[0]
	var p_s: PackedFloat64Array = r.systemes[0]["etoiles"][0]["p"]
	var ga: Array = v.gravite(v.px, v.py, v.pz)
	var g_planete: float = GM / (v.px * v.px)
	var g_tot := Vector3(ga[0], ga[1], ga[2]).length()
	var loin := PackedFloat64Array([p_s[0] * 0.5, p_s[1] * 0.5, p_s[2] * 0.5])
	var gl: Array = v.gravite(loin[0], loin[1], loin[2])
	var vers_soleil := Vector3(p_s[0], p_s[1], p_s[2]).normalized()
	var g_loin := Vector3(gl[0], gl[1], gl[2])
	var ok6: bool = absf(g_tot - g_planete) < 1e-6 and g_loin.dot(vers_soleil) > 0.0 and g_loin.length() > 0.01
	_resultat(ok6, "Repères : gravité du Soleil dans le système de la maison",
		"En orbite basse : %.6f m/s² (la planète seule : %.6f ; la marée du Soleil change moins d'un millionième). À mi-chemin du Soleil : %.4f m/s² vers lui." % [g_tot, g_planete, g_loin.dot(vers_soleil)])

	# A3-7. Dans une étoile, on brûle.
	vr3 = _vaisseau_maison()
	v = vr3[0]
	r = vr3[1]
	_placer_vers(v, r, 1, 0.6, 0.0)
	r.passer(v, 1)
	v.px = 0.5 * float(r.systemes[1]["etoiles"][0]["rayon"])
	v.py = 0.0
	v.pz = 0.0
	r.verifier(v)
	_resultat(v.ecrase, "Repères : dans une étoile, le vaisseau brûle",
		"Vaisseau placé au milieu d'Alpha du Centaure A : %s." % ("détruit" if v.ecrase else "intact (erreur)"))

	# A3-8. La lumière : près d'Alpha du Centaure, A éclaire comme 1,48 Soleil à 1 UA (elle est 1,22 fois
	#       plus grande), B est dans l'emplacement de la compagne ; dans le ciel, A et B vues de Proxima
	#       brillent à la magnitude −6,6 environ (au lieu de 0 vues de la Terre).
	var lum = LumiereJeu.new()
	var ok8 := false
	var detail8 := "catalogue d'étoiles absent"
	if lum.etoiles.charger():
		lum.noeud_etoiles = lum.etoiles.creer_noeud(load("res://scripts/lumiere/etoiles.gdshader"), null)
		var r8 = Reperes.new()
		r8.courant = 1
		var t8 := 1.4e8
		var pa: PackedFloat64Array = r8.position_etoile_maison(1, 0, t8)
		var oeil := PackedFloat64Array([pa[0] + Reperes.UA, pa[1], pa[2]])
		r8.regler_lumiere(lum, oeil, t8)
		var e_a: float = lum.soleil.eclairement(oeil)
		var e_ref: float = 1361.0 * 93.0
		var dir_ok: bool = (lum.soleil.direction(oeil) as Vector3).dot(Vector3(-1.0, 0.0, 0.0)) > 0.999999
		var nom_b: String = lum.compagne.nom
		var cache := true
		for y in r8._yale:
			cache = cache and float(y["lg"]) == Reperes.LUX_EFFACE
		# depuis Proxima
		r8.courant = 2
		var pp: PackedFloat64Array = r8.position_etoile_maison(2, 0, t8)
		r8.regler_lumiere(lum, pp, t8)
		var lux_a: float = pow(10.0, float(r8._yale[0]["lg"]))
		var mag_a: float = -2.5 * log(lux_a / 2.54e-6) / log(10.0)
		var nom_p: String = lum.compagne.nom
		ok8 = r8._yale.size() == 2 and absf(e_a / e_ref - 1.482) < 0.01 and dir_ok and nom_b == "Alpha du Centaure B" and cache \
			and absf(mag_a + 6.6) < 0.4 and nom_p == "Proxima du Centaure"
		detail8 = "À 1 UA de A : %.0f lux (%.3f fois le Soleil à 1 UA), dans la bonne direction : %s ; compagne = %s ; A et B du catalogue effacées (dessinées en vrai) : %s. Vue de Proxima, A brille à la magnitude %.2f ; compagne = %s." % [e_a, e_a / e_ref, "oui" if dir_ok else "non", nom_b, "oui" if cache else "non", mag_a, nom_p]
		lum.noeud_etoiles.free()
	lum.free()
	_resultat(ok8, "Repères : lumière des étoiles d'un autre système", detail8)

	# A3-9. Une ligne « REPÈRE » dans les instruments.
	var jeu = Jeu.new()
	jeu.vaisseau = vr3[0]
	jeu.reperes = vr3[1]
	var ligne: String = jeu._ligne_repere()
	jeu.free()
	_resultat(ligne.begins_with("REPÈRE") and ligne.contains("Alpha du Centaure") and ligne.contains("heure de la maison"),
		"Repères : affichage", ligne)


# =====================================================================
# EINSTEIN B : LA GRAVITÉ D'EINSTEIN
# =====================================================================
## Un vaisseau seul près d'un trou noir de la masse de Gaia BH1 (9,27 Soleils).
func _pres_trou_noir():
	var v = _nouveau(false)
	v.gm = 9.27 * Reperes.GM_SOLEIL
	return v


## Angle du point le plus proche (périastre), affiné par une parabole sur 3 points (r, angle).
func _sommet(a0: float, a1: float, a2: float, r0: float, r1: float, r2: float) -> float:
	var d := r0 - 2.0 * r1 + r2
	if d == 0.0:
		return a1
	var h := 0.5 * (r0 - r2) / d   # en pas, par rapport au point du milieu
	return a1 + h * 0.5 * (a2 - a0)


func _tests_einstein() -> void:
	var c: float = VaisseauPhysique.C
	var Lentille = load("res://scripts/physique/lentille.gd")

	# B1. Avance du périhélie (comme Mercure, mais 100 000 fois plus vite) : une orbite allongée autour
	#     d'un trou noir ne se referme pas, elle tourne de 6π·G·M / (C²·a·(1 − e²)) à chaque tour.
	var v = _pres_trou_noir()
	var m: float = v.gm / (c * c)
	var rs := 2.0 * m
	var a_n := 100.0 * rs
	var e_n := 0.3
	v.px = a_n * (1.0 - e_n)
	v.vz = -sqrt(v.gm * (1.0 + e_n) / (a_n * (1.0 - e_n)))
	v.gamma()
	var angles := []
	var r_min := INF
	var r_max := 0.0
	var hist := []   # [angle déroulé, r] des 3 derniers points
	var ang := 0.0
	var ang_prec := atan2(-v.pz, v.px)
	var dt := 2.0e-4
	var t_max := 4.0 * TAU * sqrt(a_n * a_n * a_n / v.gm)
	var t := 0.0
	while t < t_max and angles.size() < 4:
		v.pas(dt)
		t += dt
		var a_cour := atan2(-v.pz, v.px)
		ang += wrapf(a_cour - ang_prec, -PI, PI)
		ang_prec = a_cour
		var r: float = v.distance_centre()
		r_min = minf(r_min, r)
		r_max = maxf(r_max, r)
		hist.append([ang, r])
		if hist.size() > 3:
			hist.pop_front()
		if hist.size() == 3 and hist[1][1] < hist[0][1] and hist[1][1] < hist[2][1]:
			angles.append(_sommet(hist[0][0], hist[1][0], hist[2][0], hist[0][1], hist[1][1], hist[2][1]))
	var avance := 0.0
	var ok1 := false
	var attendu1 := 0.0
	if angles.size() >= 3:
		# rayons de Schwarzschild des points extrêmes, pour la formule
		var rp: float = r_min * (1.0 + 0.5 * m / r_min) ** 2
		var ra: float = r_max * (1.0 + 0.5 * m / r_max) ** 2
		var a1 := 0.5 * (rp + ra)
		var e1 := (ra - rp) / (ra + rp)
		attendu1 = 6.0 * PI * m / (a1 * (1.0 - e1 * e1))
		avance = ((angles[angles.size() - 1] - angles[0]) / (angles.size() - 1)) - TAU
		ok1 = absf(avance / attendu1 - 1.0) < 0.05
	_resultat(ok1, "Einstein : l'orbite tourne (avance du périhélie)",
		"Orbite allongée (e = 0,3) à 100 fois l'horizon de Gaia BH1 : le point le plus proche avance de %.4f rad par tour (formule d'Einstein %.4f rad, %d passages). Pour Mercure, la même formule donne 43″ par siècle." % [avance, attendu1, angles.size()])

	# B2. La lumière courbée : un vaisseau presque aussi rapide que la lumière (γ = 100 000) qui frôle le
	#     trou noir est dévié comme un rayon de lumière : 2·r_s / b (Einstein 1915 ; Newton aurait la moitié).
	v = _pres_trou_noir()
	var b2 := 300.0 * rs
	var l2 := 60.0 * b2
	v.px = -l2
	v.pz = b2
	v.ux = 1.0e5 * c
	v._ecrire_vitesse()
	var t2 := 0.0
	while v.px < l2 and t2 < 10.0:
		v.pas(2.0e-3)
		t2 += 2.0e-3
	var dev := atan2(-v.vz, v.vx)
	var lent = Lentille.new()
	var dev_lumiere: float = lent.deviation_infini(b2, rs)
	# il manque la fin du trajet (au-delà de ±60 b) : (b/L)/1 de 2r_s/b environ, retiré de l'attendu
	var manque := 2.0 * rs / b2 * (1.0 - l2 / sqrt(l2 * l2 + b2 * b2))
	var att2 := dev_lumiere - manque
	var ok2: bool = absf(dev / att2 - 1.0) < 0.005 and absf(dev_lumiere / (2.0 * rs / b2) - 1.0) < 0.01
	_resultat(ok2, "Einstein : la lumière est déviée deux fois plus que selon Newton",
		"Passage à %s km (300 fois l'horizon) : déviation %.6f rad ; rayon de lumière (calcul du ciel) %.6f rad ; Einstein 2·r_s/b = %.6f ; Newton r_s/b = %.6f." % [Jeu._nombre(b2 / 1000.0), dev, att2, 2.0 * rs / b2, rs / b2])

	# B3. Le temps près du trou noir : une horloge immobile à R (rayon de Schwarzschild) bat
	#     √(1 − r_s/R) fois moins vite. Au sol de la planète du jeu : 5 µs de moins par jour environ.
	v = _pres_trou_noir()
	var ok3: bool = true
	var det3 := ""
	for k in [1.5, 3.0, 10.0, 1000.0]:
		var r_aire: float = k * rs
		# isotrope correspondant
		v.px = 0.5 * (r_aire - m + sqrt(r_aire * r_aire - 2.0 * m * r_aire))
		v.py = 0.0
		v.pz = 0.0
		var n3: float = v.rythme_gravite()
		var att3 := sqrt(1.0 - 1.0 / k)
		ok3 = ok3 and absf(n3 - att3) < 1e-9
		det3 += "%s fois l'horizon : %.6f (attendu %.6f)   " % [str(k), n3, att3]
	var w3 = _nouveau(true)
	w3.px = R
	var jour := (1.0 - w3.rythme_gravite()) * 86400.0
	ok3 = ok3 and absf(jour / (GM / (R * c * c) * 86400.0) - 1.0) < 1e-3
	_resultat(ok3, "Einstein : le temps ralentit près du trou noir",
		det3 + "Au sol de la planète du jeu : %.2f µs de moins par jour." % (jour * 1e6))

	# B4. Tomber dans le trou noir : lâché sans vitesse à 20 fois l'horizon, le vaisseau franchit
	#     l'horizon (pour le pilote, en 1/80 de seconde) et ne peut plus revenir.
	v = _pres_trou_noir()
	v.px = 20.0 * rs
	var t4 := 0.0
	while not v.ecrase and t4 < 0.1:
		v.pas(1.0e-4)
		t4 += 1.0e-4
	# chute libre d'Einstein (cycloïde) : r = R0/2·(1 + cos η), τ = √(R0³/(8·G·M))·(η + sin η) ;
	# R0 = rayon de Schwarzschild du départ, jusqu'à l'horizon (r = r_s)
	var r0_4: float = 20.0 * rs * (1.0 + 0.5 * m / (20.0 * rs)) ** 2
	var eta := acos(2.0 * rs / r0_4 - 1.0)
	var att4 := sqrt(pow(r0_4, 3.0) / (8.0 * v.gm)) * (eta + sin(eta))
	_resultat(v.avale and v.ecrase and is_finite(v.px) and absf(v.temps_pilote / att4 - 1.0) < 0.01,
		"Einstein : on tombe dans le trou noir",
		"Lâché à 20 fois l'horizon : %s après %.2f ms pour le pilote (Einstein : %.2f ms), %.2f ms vus de loin. Position valide : %s." % ["avalé" if v.avale else "pas tombé (erreur)", v.temps_pilote * 1000.0, att4 * 1000.0, v.temps_univers * 1000.0, "oui" if is_finite(v.px) else "non"])

	# B5. Orbite circulaire d'Einstein (vitesse corrigée) autour du trou noir : elle reste ronde.
	v = _pres_trou_noir()
	v.placer_en_orbite(30.0 * rs)
	var r5: float = v.distance_centre()
	var p5 := TAU * sqrt(pow(r5, 3.0) / v.gm)
	var mn := INF
	var mx := 0.0
	var t5 := 0.0
	while t5 < p5:
		v.pas(2.0e-4)
		t5 += 2.0e-4
		mn = minf(mn, v.distance_centre())
		mx = maxf(mx, v.distance_centre())
	_resultat((mx - mn) / r5 < 2e-3 and not v.ecrase, "Einstein : orbite circulaire autour du trou noir",
		"À 30 fois l'horizon (%.0f km), vitesse %.3f c : le rayon varie de %.3f %% en un tour (la vitesse de Newton donnerait une orbite allongée)." % [r5 / 1000.0, v.beta(), (mx - mn) / r5 * 100.0])

	# B6. L'image du trou noir : ombre (3√3/2 r_s), anneau d'Einstein, deux images de chaque étoile.
	var lt = Lentille.new()
	var d6 := 1800.0 * rs
	lt.calculer(d6, rs)
	var ombre_att := 1.5 * sqrt(3.0) * rs / d6 * sqrt(1.0 - rs / d6)
	var th_e := sqrt(2.0 * rs / d6)   # rayon de l'anneau d'Einstein (étoiles très lointaines)
	var psi6 := th_e
	var img1: Array = lt._image(lt.thetas, psi6)
	var img2: Array = lt._image(lt.thetas, -psi6)
	var att_1 := 0.5 * (psi6 + sqrt(psi6 * psi6 + 4.0 * th_e * th_e))
	var att_2 := 0.5 * (sqrt(psi6 * psi6 + 4.0 * th_e * th_e) - psi6)
	var loin: Array = lt._image(lt.thetas, PI * 0.99)
	# les formules de la « lentille mince » (att_1, att_2) sont approchées (déviation faible) : ~1 à 3 %
	# près ici ; le calcul exact est vérifié en suivant le rayon de chaque image jusqu'à l'étoile.
	var retour1: float = lt.angle_origine(img1[0], d6, rs)
	var retour2: float = lt.angle_origine(img2[0], d6, rs)
	var ok6: bool = absf(lt.ombre / ombre_att - 1.0) < 1e-6 and absf(img1[0] / att_1 - 1.0) < 0.05 \
		and absf(img2[0] / att_2 - 1.0) < 0.05 and absf(retour1 / psi6 - 1.0) < 2e-3 and absf(retour2 / psi6 + 1.0) < 2e-3 and absf(loin[0] - PI * 0.99) < 1e-3 and absf(loin[1] - 1.0) < 0.01
	_resultat(ok6, "Einstein : l'image du trou noir (ombre, anneau, deux images)",
		"Vu de 50 000 km : ombre %.4f° (attendu %.4f°) ; anneau d'Einstein %.3f° ; une étoile derrière, à %.3f° du centre, vue deux fois : à %.3f° (attendu %.3f°, %.2f fois plus brillante) et de l'autre côté à %.3f° (attendu %.3f°) ; rayons suivis à l'envers : ils arrivent bien à l'étoile (%.4f° et %.4f°) ; une étoile à l'opposé ne bouge pas." % [rad_to_deg(lt.ombre), rad_to_deg(ombre_att), rad_to_deg(th_e), rad_to_deg(psi6), rad_to_deg(img1[0]), rad_to_deg(att_1), img1[1], rad_to_deg(img2[0]), rad_to_deg(att_2), rad_to_deg(retour1), rad_to_deg(-retour2)])

	# B7. Gaia BH1 dans le jeu : à sa vraie place, et le saut d'essai (touche M) pose le vaisseau en orbite.
	var vr = _vaisseau_maison()
	v = vr[0]
	var rp7 = vr[1]
	var j7: int = rp7.systeme_trou_noir()
	var soleil: PackedFloat64Array = rp7.systemes[0]["etoiles"][0]["p"]
	var d7 := _ecart3(rp7.centre_maison(j7, 0.0), soleil) / Reperes.ANNEE_LUMIERE
	rp7.aller_trou_noir(v, 5.0e7)
	var tn: Array = rp7.trou_noir_courant()
	var ok7: bool = j7 > 0 and absf(d7 - 1560.0) < 15.0 and rp7.courant == j7 and not tn.is_empty() \
		and absf(v.distance_centre() - 5.0e7) < 1.0 and v.rayon_planete == 0.0
	for i in 600:
		v.pas(1.0 / 60.0)
		rp7.verifier(v)
	ok7 = ok7 and not v.ecrase and absf(v.distance_centre() / 5.0e7 - 1.0) < 1e-3
	var jeu = Jeu.new()
	jeu.vaisseau = v
	jeu.reperes = rp7
	var ligne: String = jeu._ligne_einstein()
	jeu.free()
	ok7 = ok7 and ligne.begins_with("EINSTEIN")
	_resultat(ok7, "Einstein : le trou noir Gaia BH1",
		"À %.0f années-lumière (vraie distance 1 560) ; saut d'essai : en orbite à 50 000 km, %s après 10 s. « %s »" % [d7, "toujours en orbite" if not v.ecrase else "tombé (erreur)", ligne])

	# B8. La toile de l'espace : l'entonnoir de Flamm, exagéré près d'une planète, colorié par le temps.
	var Toile = load("res://scripts/einstein/toile.gd")
	var z_h: float = Toile.profondeur(rs, rs, 0.0)
	var z_b: float = Toile.profondeur(R, 2.0 * GM / (c * c), R)
	var z_b2: float = Toile.profondeur(R * (1.0 - 1e-9), 2.0 * GM / (c * c), R)
	var toile = Toile.new()
	toile.visible = true
	toile.mettre_a_jour(Vector3.ZERO, PackedFloat64Array([R + 100000.0, 0.0, 0.0]), GM, R, Vector3.UP)
	var ex_planete: float = toile.exageration
	toile.mettre_a_jour(Vector3.ZERO, PackedFloat64Array([5.0e7, 0.0, 0.0]), 9.27 * Reperes.GM_SOLEIL, 0.0, Vector3.UP)
	var ex_trou: float = toile.exageration
	var rouge: Color = Toile.couleur(1.0 - Toile.rythme(0.51 * m, 9.27 * Reperes.GM_SOLEIL, 0.0))
	var bleu: Color = Toile.couleur(1.0 - Toile.rythme(1.0e12, GM, R))
	var ok8: bool = z_h == 0.0 and absf(z_b - z_b2) < 1e-3 and ex_planete >= 1000.0 and ex_trou >= 1.0 and ex_trou <= 100.0 \
		and toile.mesh != null and rouge.r > 0.9 and rouge.b < 0.3 and bleu.b > 0.9
	toile.free()
	var cmd = Commandes.new()
	ok8 = ok8 and cmd.liaisons.has("toile") and cmd.liaisons["toile"]["clavier"] != "" and cmd.liaisons.has("trou_noir")
	_resultat(ok8, "Einstein : la toile de l'espace",
		"Autour de la planète, la vraie courbure est minuscule : elle est exagérée x%s (affiché). Autour du trou noir : x%s. Lignes rouges près de l'horizon (temps arrêté), bleues loin. Touches Y (toile) et M (saut d'essai)." % [Jeu._nombre(ex_planete), Jeu._nombre(ex_trou)])



# =====================================================================
# EINSTEIN C : LE TROU DE VER
# =====================================================================
## K(k) par la moyenne arithmético-géométrique (Gauss) : indépendant de la partie C++ (Carlson).
static func _k_agm(k: float) -> float:
	var a := 1.0
	var b := sqrt(1.0 - k * k)
	for i in 40:
		var a2 := 0.5 * (a + b)
		b = sqrt(a * b)
		a = a2
	return PI / (2.0 * a)


## Vaisseau sans planète dans le repère de la maison, avec le trou de ver ; sans gravité au départ.
func _pres_trou_de_ver(decalage: Vector3, vitesse: float) -> Array:
	var Trou = load("res://scripts/physique/trou_de_ver.gd")
	var v = _nouveau(false)
	var rp = Reperes.new()
	rp.preparer(v)
	v.autres_astres = []   # sans le Soleil ni la compagne : on mesure la géométrie seule
	var t = Trou.new(rp)
	v.trou_de_ver = t
	var c: PackedFloat64Array = t.bouches[0]["p"]
	var k := Vector3(t.axe[0], t.axe[1], t.axe[2])
	v.px = c[0] - 60000.0 * k.x + decalage.x
	v.py = c[1] - 60000.0 * k.y + decalage.y
	v.pz = c[2] - 60000.0 * k.z + decalage.z
	v.vx = vitesse * k.x
	v.vy = vitesse * k.y
	v.vz = vitesse * k.z
	v.gamma()
	return [v, t, rp, k]


func _tests_trou_de_ver() -> void:
	var Trou = load("res://scripts/physique/trou_de_ver.gd")
	var a: float = Trou.A
	var cpp: Object = ClassDB.instantiate("TrouDeVer") if ClassDB.class_exists("TrouDeVer") else null
	if cpp == null:
		_resultat(false, "Trou de ver : partie C++", "La classe TrouDeVer n'est pas chargée (bibliothèque liblumiere).")
		return

	# C1. Lumière : angles exacts de la partie C++ comparés à des calculs indépendants
	var d15: float = cpp.deviation(1.5 * a, a)
	var d15_ref := 2.0 * _k_agm(1.0 / 1.5) - PI
	var d100: float = cpp.deviation(100.0 * a, a)
	var d100_ref := PI * a * a / (4.0 * 10000.0 * a * a)   # loin : π·a²/(4·b²) (Ellis, faible déviation)
	# rayon qui traverse : Φ = ∫ b ds / √(a² − b² cos² s), s de −π/2 à atan(l_o/a) (Simpson)
	var l_o := 10.0 * a
	var r_o := sqrt(a * a + l_o * l_o)
	var b := 0.6 * a
	var th := asin(b / r_o)
	var s0 := -0.5 * PI
	var s1 := atan(l_o / a)
	var nn := 4000
	var hh := (s1 - s0) / nn
	var somme := 0.0
	for i in nn + 1:
		var ss := s0 + i * hh
		var f := b / sqrt(a * a - b * b * cos(ss) * cos(ss))
		somme += f * (1.0 if i == 0 or i == nn else (4.0 if i % 2 == 1 else 2.0))
	var phi_ref := somme * hh / 3.0
	var o: Vector2 = cpp.angle_origine(th, l_o, a)
	var dehors: Vector2 = cpp.angle_origine(asin(1.01 * a / r_o), l_o, a)
	var ok1 := absf(d15 - d15_ref) < 1e-9 and absf(d100 / d100_ref - 1.0) < 1e-3 \
		and absf((PI - o.x) - phi_ref) < 1e-5 and o.y < 0.0 and dehors.y > 0.0
	_resultat(ok1, "Trou de ver : la lumière (calcul exact en C++)",
		"Déviation à 1,5 rayon de la gorge : %.9f rad (calcul indépendant %.9f) ; à 100 rayons : %s (formule %s). Rayon à 0,6 rayon : il traverse (%s), angle parcouru %.6f rad (pas à pas : %.6f) ; juste à côté de la gorge, il reste de notre côté (%s)." % [
			d15, d15_ref, str(d100), str(d100_ref), "oui" if o.y < 0.0 else "non", PI - o.x, phi_ref, "oui" if dehors.y > 0.0 else "non"])

	# C2. La table de l'image : droit devant on voit droit à travers, derrière soi on voit derrière soi
	var t0 := Time.get_ticks_usec()
	var tab: PackedFloat32Array = cpp.table(l_o, a)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var nb := 512
	var psi_centre := tab[0]                       # ligne 0, θ = 0 : la gorge en son centre
	var psi_dos := tab[(1 * nb + nb - 1) * 4]       # ligne 1, θ = π : dos au trou
	var mu_dos := tab[(2 * nb + nb - 1) * 4 + 1]    # étoile derrière soi : grossissement 1
	var th_c: float = cpp.angle_gorge(l_o, a)
	var ok2 := tab.size() == nb * 16 and absf(psi_centre - PI) < 1e-5 and absf(psi_dos - PI) < 1e-5 \
		and absf(mu_dos - 1.0) < 0.01 and absf(th_c - asin(a / r_o)) < 1e-12 and ms < 20.0
	_resultat(ok2, "Trou de ver : la table de la lumière",
		"512 × 4 cases en %.2f ms. Centre de la gorge : on voit tout droit de l'autre côté (ψ = %.6f, π attendu) ; dos au trou : ψ = %.6f ; une étoile derrière soi garde son éclat (x%.4f). Gorge vue sous %.3f° à 10 km." % [
			ms, psi_centre, psi_dos, mu_dos, rad_to_deg(th_c)])

	# C3. Traversée dans l'axe à 100 km/s : on ressort à Alpha du Centaure, même sens, même vitesse,
	#     sans avoir tourné ; la vraie distance parcourue est exactement vitesse × temps.
	var r := _pres_trou_de_ver(Vector3.ZERO, 1.0e5)
	var v = r[0]
	var t = r[1]
	var rp = r[2]
	var k: Vector3 = r[3]
	var q0: Quaternion = v.orientation
	for i in 78:
		v.pas(1.0 / 60.0)
	var duree := 78.0 / 60.0
	var cb: PackedFloat64Array = t.bouches[1]["p"]
	var x := Vector3(v.px - cb[0], v.py - cb[1], v.pz - cb[2])
	var r_zone := sqrt(a * a + Trou.L_ZONE * Trou.L_ZONE)
	var attendu: float = r_zone + (1.0e5 * duree - (60000.0 - r_zone) - 2.0 * Trou.L_ZONE)
	var vit := Vector3(v.vx, v.vy, v.vz)
	var ok3: bool = rp.courant == 1 and t.traversees == 1 and absf(x.dot(k) - attendu) < 0.1 and x.cross(k).length() < 0.01 \
		and absf(vit.length() / 1.0e5 - 1.0) < 1e-6 and vit.normalized().dot(k) > 1.0 - 1e-12 and v.orientation.angle_to(q0) < 1e-5
	_resultat(ok3, "Trou de ver : traversée dans l'axe",
		"Système d'arrivée : %s ; à %.3f m de la bouche (attendu %.3f), écart de côté %.4f m ; vitesse %.6f km/s (100 attendus), orientation changée de %s rad." % [
			rp.nom_courant(), x.dot(k), attendu, x.cross(k).length(), vit.length() / 1000.0, str(v.orientation.angle_to(q0))])

	# C4. Passage à côté de la gorge (2 rayons) : le vaisseau est dévié EXACTEMENT comme la lumière
	#     (2·K(a/b) − π), quelle que soit sa vitesse : l'espace courbé guide tout ce qui bouge.
	var perp := Vector3(1.0, 0.0, 0.0) if absf(k.x) < 0.9 else Vector3(0.0, 1.0, 0.0)
	perp = (perp - perp.dot(k) * k).normalized()
	r = _pres_trou_de_ver(perp * 2.0 * a, 1.0e5)
	v = r[0]
	t = r[1]
	for i in 120:
		v.pas(1.0 / 60.0)
	var u_fin := Vector3(v.vx, v.vy, v.vz)
	var dev := k.angle_to(u_fin)
	var dev_ref := 2.0 * _k_agm(0.5) - PI
	var ok4: bool = r[2].courant == 0 and t.traversees == 0 and not t.dans and absf(dev - dev_ref) < 1e-3 \
		and absf(u_fin.length() / 1.0e5 - 1.0) < 1e-6 and u_fin.dot(perp) < 0.0
	_resultat(ok4, "Trou de ver : un vaisseau dévié comme la lumière",
		"Passé à 2 km du centre (gorge de 1 km) : dévié de %.5f rad vers le trou (lumière : %.5f rad), vitesse gardée (%.6f km/s), resté chez nous (%s)." % [
			dev, dev_ref, u_fin.length() / 1000.0, "oui" if r[2].courant == 0 else "non"])

	# C5. Traversée de biais (0,5 rayon de l'axe) et retour : la vitesse ne change pas, on change bien
	#     de système à chaque passage, et la vraie distance (l) est continue.
	r = _pres_trou_de_ver(perp * 0.5 * a, 2.0e4)
	v = r[0]
	t = r[1]
	rp = r[2]
	var l_max_saut := 0.0
	var l_prec := INF
	for i in 400:
		v.pas(1.0 / 60.0)
		if t.dans and l_prec != INF:
			# |l| varie au plus de vitesse × pas (continu à la gorge, où l change de signe et de bouche)
			l_max_saut = maxf(l_max_saut, absf(absf(t.l) - absf(l_prec)))
		l_prec = t.l if t.dans else INF
	var sys_aller: int = rp.courant
	var vit5 := Vector3(v.vx, v.vy, v.vz).length()
	# demi-tour : on repasse dans l'autre sens
	v.vx = -v.vx
	v.vy = -v.vy
	v.vz = -v.vz
	v.gamma()
	for i in 400:
		v.pas(1.0 / 60.0)
	var ok5: bool = sys_aller == 1 and rp.courant == 0 and t.traversees == 2 and absf(vit5 / 2.0e4 - 1.0) < 1e-5 \
		and l_max_saut <= 2.0e4 / 60.0 * 1.001 and Vector3(v.vx, v.vy, v.vz).length() > 0.0
	_resultat(ok5, "Trou de ver : aller et retour de biais",
		"Aller : arrivé dans %s, vitesse %.6f km/s (20 attendus) ; retour : revenu dans %s ; %d passages ; la distance à la gorge avance au plus de %.1f m par image (%.1f attendus)." % [
			rp.systemes[sys_aller]["nom"], vit5 / 1000.0, rp.nom_courant(), t.traversees, l_max_saut, 2.0e4 / 60.0])


# =====================================================================
# TESTS : GRANDES DISTANCES (le système solaire bouge, temps accéléré loin des astres)
# =====================================================================
## Angle (rad) entre deux vecteurs 64 bits.
func _angle3(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var d := (a[0] * b[0] + a[1] * b[1] + a[2] * b[2]) / (_norme3(a) * _norme3(b))
	return acos(clampf(d, -1.0, 1.0))


func _tests_grandes_distances() -> void:
	var ua: float = Reperes.UA
	var jour := 86400.0
	var r = Reperes.new()
	var sol = r.solaire

	# GD-1. Au départ, rien ne change : le Soleil et la compagne sont là où le jeu les mettait avant.
	#       Puis la planète tourne autour du Soleil : en un an, le Soleil fait le tour du ciel.
	var s0: PackedFloat64Array = sol.soleil_vu(0.0)
	var c0: PackedFloat64Array = sol.compagne_vue(0.0)
	var ecart0 := _ecart3(s0, r.systemes[0]["etoiles"][0]["p"]) + _ecart3(c0, r.systemes[0]["etoiles"][1]["p"])
	var d_min := INF
	var d_max := 0.0
	var angle_total := 0.0
	var prec := s0
	var annee := 0.0
	for k in range(1, 800):
		var t := k * jour
		var sv: PackedFloat64Array = sol.soleil_vu(t)
		var d := _norme3(sv)
		d_min = minf(d_min, d)
		d_max = maxf(d_max, d)
		angle_total += _angle3(prec, sv)
		prec = sv
		if annee == 0.0 and angle_total >= TAU:
			annee = t / jour
	var ok1: bool = ecart0 < 1.0 and d_min > 0.9 * ua and d_max < 1.1 * ua and absf(annee - 365.0) < 30.0
	_resultat(ok1, "Grandes distances : la planète tourne autour du Soleil",
		"Au départ, le Soleil et la compagne sont à %.3f m de leur ancienne place. Le Soleil fait le tour du ciel en %.0f jours ; sa distance varie de %.4f à %.4f UA (la compagne, à 5 UA, déforme un peu l'orbite). Le Soleil et la compagne tournent l'un autour de l'autre en %.1f ans." % [ecart0, annee, d_min / ua, d_max / ua, sol.periode_binaire() / (365.25 * jour)])

	# GD-2. Le calcul pas à pas de l'orbite est juste et sans à-coup : même résultat en recalculant de loin,
	#       aux bords des morceaux de 16 jours, vers le passé, et l'énergie de la planète autour du Soleil
	#       reste celle d'une orbite (pas de dérive).
	var duree_morceau: float = sol.PAS * sol.PAS_PAR_MORCEAU
	var t_bord := 7.0 * duree_morceau
	var avant: PackedFloat64Array = sol.planete(t_bord - 1e-3)
	var apres: PackedFloat64Array = sol.planete(t_bord + 1e-3)
	var saut := sqrt((apres[0] - avant[0]) ** 2 + (apres[1] - avant[1]) ** 2 + (apres[2] - avant[2]) ** 2)
	var v_orb := sqrt(apres[3] ** 2 + apres[4] ** 2 + apres[5] ** 2)
	var saut_attendu := v_orb * 2e-3
	var r2 = Reperes.new()
	var p_loin: PackedFloat64Array = r2.solaire.planete(3.0e8)    # 9,5 ans plus tard, calculé d'un coup
	var p_proche: PackedFloat64Array = sol.planete(3.0e8)         # après d'autres calculs (cache)
	var p_passe: PackedFloat64Array = sol.planete(-3.0e7)
	var retour := PackedFloat64Array([p_passe[0], p_passe[1], p_passe[2]])
	var ok_passe := is_finite(retour[0]) and absf(_norme3(sol.soleil_vu(-3.0e7)) / ua - 1.0) < 0.1
	# vérification indépendante : 1 jour pas à pas (1 min) depuis l'état à 100 jours
	var e: PackedFloat64Array = sol.planete(100.0 * jour)
	var x := PackedFloat64Array([e[0], e[1], e[2]])
	var vv := PackedFloat64Array([e[3], e[4], e[5]])
	var t1 := 100.0 * jour
	var h := 60.0
	for i in 1440:
		var a: Array = sol._acceleration(t1, x[0], x[1], x[2])
		for k in 3:
			vv[k] += float(a[k]) * h * 0.5
		for k in 3:
			x[k] += vv[k] * h
		t1 += h
		var a2: Array = sol._acceleration(t1, x[0], x[1], x[2])
		for k in 3:
			vv[k] += float(a2[k]) * h * 0.5
	var e2: PackedFloat64Array = sol.planete(101.0 * jour)
	var ecart_jour := sqrt((x[0] - e2[0]) ** 2 + (x[1] - e2[1]) ** 2 + (x[2] - e2[2]) ** 2)
	var ok2: bool = absf(saut - saut_attendu) < 1e-3 and _ecart3(p_loin, p_proche) < 1e-3 and ok_passe and ecart_jour < 50.0
	_resultat(ok2, "Grandes distances : le calcul de l'orbite de la planète",
		"Au bord d'un morceau de 16 jours : %.4f m parcourus en 2 ms (attendu %.4f m à %.2f km/s : aucun à-coup). Recalculée 9,5 ans plus tard, de deux façons : écart %s m. Vers le passé : planète toujours à 1 UA. Comparée à un calcul indépendant (pas d'une minute) sur un jour : %.1f m d'écart sur %.0f millions de km parcourus." % [saut, saut_attendu, v_orb / 1000.0, String.num_scientific(_ecart3(p_loin, p_proche)), ecart_jour, v_orb * jour / 1e9])

	# GD-3. Le Soleil attire vraiment, même loin de la planète. Un vaisseau lâché à mi-chemin du Soleil,
	#       immobile par rapport à la planète : on le suit 20 jours dans le jeu, et dans le repère B
	#       (calcul indépendant de Newton). Avant, il ne serait presque pas tombé.
	var vr3 := _vaisseau_maison()
	var v = vr3[0]
	r = vr3[1]
	var sv0: PackedFloat64Array = r.solaire.soleil_vu(0.0)
	v.px = sv0[0] * 0.5
	v.py = sv0[1] * 0.5
	v.pz = sv0[2] * 0.5
	v.vx = 0.0
	v.vy = 0.0
	v.vz = 0.0
	v._lire_vitesse()
	v.temps_univers = 0.0
	var xb: PackedFloat64Array = r.solaire.vers_b(0.0, PackedFloat64Array([v.px, v.py, v.pz]))
	var vb: PackedFloat64Array = r.solaire.vitesse_planete(0.0)
	var d_soleil0 := _norme3(sv0) * 0.5
	var n3 := 20 * 96
	var dt3 := 20.0 * jour / n3
	for i in n3:
		v.pas(dt3)
	var tb := 0.0
	var h3 := 60.0
	for i in int(20.0 * jour / h3):
		var a: Array = r.solaire._acceleration(tb, xb[0], xb[1], xb[2])
		for k in 3:
			vb[k] += float(a[k]) * h3 * 0.5
		for k in 3:
			xb[k] += vb[k] * h3
		tb += h3
		var a2: Array = r.solaire._acceleration(tb, xb[0], xb[1], xb[2])
		for k in 3:
			vb[k] += float(a2[k]) * h3 * 0.5
	var attendu: PackedFloat64Array = r.solaire.depuis_b(tb, xb)
	var ecart3 := _ecart3(attendu, PackedFloat64Array([v.px, v.py, v.pz]))
	var s20: PackedFloat64Array = r.solaire.soleil_vu(v.temps_univers)
	var d_soleil := _ecart3(s20, PackedFloat64Array([v.px, v.py, v.pz]))
	var chute := d_soleil0 - d_soleil
	var ok3: bool = absf(v.temps_univers - 20.0 * jour) < 1.0 and chute > 5.0e9 and ecart3 < 1e-5 * chute
	_resultat(ok3, "Grandes distances : le Soleil attire vraiment, loin de la planète",
		"Lâché à mi-chemin du Soleil (%.1f millions de km), immobile par rapport à la planète : après 20 jours, il est %.2f millions de km plus près du Soleil. Le calcul de Newton fait à part, dans le repère du Soleil et de sa compagne, donne la même position à %.1f km près (relativité comprise dans le jeu)." % [d_soleil0 / 1e9, chute / 1e9, ecart3 / 1000.0])

	# GD-4. Changer de repère avec une planète qui file à 30 km/s : aller-retour exact (position, heure, vitesse).
	var t4 := 1.234e7
	var x4 := PackedFloat64Array([3.0e14, -2.0e15, 1.0e15])
	var ev: Array = r.depuis_maison(1, t4, x4)
	var ret: Array = r.vers_maison(1, ev[0], ev[1])
	var u4 := PackedFloat64Array([1.0e5, -2.0e8, 3.0e7])
	var u_ret: PackedFloat64Array = r.vitesse_vers_maison(1, r.vitesse_depuis_maison(1, u4, t4), t4)
	var vp: PackedFloat64Array = r.solaire.vitesse_autour_du_soleil(t4)
	var ok4: bool = absf(float(ret[0]) - t4) < 1e-6 and _ecart3(ret[1], x4) < 4.0 * _precision(_norme3(r.systemes[1]["o"])) and _ecart3(u_ret, u4) < 1e-6 * _norme3(u4)
	_resultat(ok4, "Grandes distances : repères avec une planète qui bouge",
		"La planète file à %.2f km/s autour du Soleil. Maison → Alpha du Centaure → maison : écart %s s, %.2f m, vitesse %s m/s." % [_norme3(vp) / 1000.0, String.num_scientific(absf(float(ret[0]) - t4)), _ecart3(ret[1], x4), String.num_scientific(_ecart3(u_ret, u4))])

	# GD-5. Le temps accéléré au-delà de x100 000 : seulement loin des astres.
	var pas_jeu := 1.0 / 120.0
	var vr5 := _vaisseau_maison()
	var w = vr5[0]
	var lim_orbite: float = w.limite_temps(0.05) / pas_jeu
	var nom_orbite: String = w.astre_limitant
	var sv5: PackedFloat64Array = vr5[1].solaire.soleil_vu(0.0)
	w.px = -sv5[0] * 0.003   # 450 000 km de la planète, côté opposé au Soleil
	w.py = -sv5[1] * 0.003
	w.pz = -sv5[2] * 0.003
	w.vx = 0.0
	w.vy = 0.0
	w.vz = 0.0
	w._lire_vitesse()
	var lim_loin: float = w.limite_temps(0.05) / pas_jeu
	var vr6 := _vaisseau_maison()
	var z = vr6[0]
	_placer_vers(z, vr6[1], 1, 0.5, 0.9)
	var lim_etoiles: float = z.limite_temps(0.05) / pas_jeu
	var ok5: bool = lim_orbite < 1.0e5 and lim_loin > 1.0e6 and lim_etoiles > 1.0e7
	_resultat(ok5, "Grandes distances : le temps accéléré loin des astres",
		"Accélération permise (une image = 5 %% du chemin jusqu'à l'astre) : en orbite basse x%.0f (limitée par « %s » ; x100 000 reste toujours possible, comme avant) ; à 450 000 km de la planète x%s ; entre les étoiles à 0,9 c x%s (x10 millions possible : Alpha du Centaure en quelques minutes)." % [lim_orbite, nom_orbite, "%.0f" % lim_loin, "%.0f" % lim_etoiles])

	# GD-6. De loin, la planète devient un point brillant (comme Vénus vue de la Terre) : lumière du Soleil
	#       renvoyée par une boule mate, selon la phase.
	var l = LumiereJeu.new()
	l.soleil.position = PackedFloat64Array([Reperes.UA, 0.0, 0.0])
	var rp := 600000.0
	var d6 := 3.0e9
	var plein: float = l.lux_astre(PackedFloat64Array([d6, 0.0, 0.0]), PackedFloat64Array([0.0, 0.0, 0.0]), rp, 0.12)
	var quartier: float = l.lux_astre(PackedFloat64Array([0.0, 0.0, d6]), PackedFloat64Array([0.0, 0.0, 0.0]), rp, 0.12)
	var nouvelle: float = l.lux_astre(PackedFloat64Array([-d6, 0.0, 0.0]), PackedFloat64Array([0.0, 0.0, 0.0]), rp, 0.12)
	var attendu6: float = l.soleil.eclairement(PackedFloat64Array([0.0, 0.0, 0.0])) * (2.0 / 3.0) * 0.12 * (rp / d6) ** 2
	var mag := -2.5 * log(plein / Etoiles.LUX_MAGNITUDE_0) / log(10.0)
	var pixels := asin(rp / d6) / (deg_to_rad(75.0) / 720.0)
	var ok6: bool = absf(plein / attendu6 - 1.0) < 1e-6 and absf(quartier / plein - 1.0 / PI) < 1e-6 and nouvelle < 1e-12 * plein
	_resultat(ok6, "Grandes distances : la planète vue de loin",
		"À 3 millions de km, son disque ne fait que %.2f pixel de rayon : on la voit comme un point de magnitude %.1f (pleine), %.0f %% de cet éclat en quartier, rien quand elle tourne sa face de nuit vers nous. Le point s'allume doucement quand le disque passe sous 3 pixels." % [pixels, mag, quartier / plein * 100.0])
	l.free()


# =====================================================================
# TESTS : SE POSER SUR LA LUNE (repère de la lune)
# =====================================================================
## La maison avec sa lune (comme dans le jeu : la Terre et la Lune à leur vraie taille) : [vaisseau,
## repères, orbite de la lune].
func _maison_avec_lune(relief := Callable()) -> Array:
	var v = _nouveau(true)
	v.gm = Jeu.GM_PLANETE
	v.rayon_planete = Jeu.RAYON_PLANETE
	v.omega_planete = TAU / Jeu.DUREE_JOUR
	v.placer_en_orbite(200000.0)
	var o = OrbiteLune.new()
	var s0: Vector3 = LumiereJeu.VERS_SOLEIL.normalized()
	o.configurer(Jeu.GM_PLANETE, LumiereJeu.ORBITE_LUNE, s0, Vector3.UP.cross(s0))
	o.phase = LumiereJeu.PHASE_LUNE
	var gm_l: float = OrbiteLune.gm_boule(LumiereJeu.RAYON_LUNE, LumiereJeu.MASSE_VOLUMIQUE_LUNE)
	v.ajouter_astre_mobile("lune", gm_l, o.position, LumiereJeu.RAYON_LUNE)
	var r = Reperes.new()
	r.preparer(v)
	r.configurer_lune(o, LumiereJeu.RAYON_LUNE, gm_l, Jeu.GM_PLANETE, relief)
	return [v, r, o]


## Place le vaisseau (repère de la planète) à l'altitude h au-dessus de la lune, dans la direction d (axes de
## la planète), immobile par rapport au centre de la lune.
func _au_dessus_de_la_lune(v, r, o, h: float, d: Vector3) -> void:
	var t: float = v.temps_univers
	var pl: PackedFloat64Array = o.position(t)
	var vl: PackedFloat64Array = r.vitesse_lune(t)
	var n := d.normalized()
	var k := LumiereJeu.RAYON_LUNE + h
	v.px = pl[0] + n.x * k
	v.py = pl[1] + n.y * k
	v.pz = pl[2] + n.z * k
	v.vx = vl[0]
	v.vy = vl[1]
	v.vz = vl[2]
	v._lire_vitesse()


# =====================================================================
# TESTS : SE METTRE EN ORBITE, ALLER JUSQU'À LA LUNE (pilote auto, ordres du droïde R-7)
# =====================================================================
func _tests_voyage() -> void:
	# V-1. Orbite : depuis une orbite très allongée (on monte à 80 m/s et on va 300 m/s trop lentement),
	#      le pilote remet le vaisseau sur une orbite ronde, puis coupe les moteurs.
	var a := _maison_avec_lune()
	var v = a[0]
	v.reactivite_moteurs = 0.3
	var vit := Vector3(v.vx, v.vy, v.vz)
	var haut := Vector3(v.px, v.py, v.pz).normalized()
	vit = vit.normalized() * (vit.length() - 300.0) + haut * 80.0
	v.vx = vit.x
	v.vy = vit.y
	v.vz = vit.z
	v._lire_vitesse()
	var o0: Dictionary = v.orbite()
	var p = PiloteAuto.new()
	p.activer(PiloteAuto.ORBITE, v)
	var t := 0.0
	while t < 8000.0 and not (p.arrete and t > 5.0):   # vraie Terre : un tour d'orbite dure 1 h 29
		_image_pilote(v, p, 10)
		t += 10.0 / 120.0
	var o1: Dictionary = v.orbite()
	var ok1: bool = p.arrete and not v.ecrase and absf(float(o1["apo"]) - float(o1["peri"])) < 3000.0 and float(o1["peri"]) > 90000.0
	_resultat(ok1, "Pilote auto : se mettre en orbite ronde",
		"Avant : périapside %.0f km, apoapside %.0f km. Après %.0f s : %.1f km et %.1f km, moteurs coupés (%s)." % [float(o0["peri"]) / 1000.0, float(o0["apo"]) / 1000.0, t, float(o1["peri"]) / 1000.0, float(o1["apo"]) / 1000.0, p.nom_mode()])

	# V-2. Aller jusqu'à la lune depuis l'orbite basse (100 km) : il contourne la planète si elle est sur le
	#      chemin, voyage à 3 g au plus, passe dans le repère de la lune, s'arrête à 5 km au-dessus de son sol
	#      et y reste en vol stationnaire. Comme dans le jeu, en temps accéléré (il le ralentit lui-même
	#      quand il le faut). Vraie Lune (06/12/2026) : 384 400 km, au plus x10 000 (avant : x100 pour 6 000 km).
	a = _maison_avec_lune()
	v = a[0]
	var r = a[1]
	v.reactivite_moteurs = 0.3
	p = PiloteAuto.new()
	var refus: String = p.aller_vers("lune", v)
	t = 0.0
	var alt_min := INF
	var g_max := 0.0
	var arrive_t := -1.0
	while t < 30000.0 and not v.ecrase:
		r.verifier(v)
		p.corps_principal = "lune" if r.sur_lune else "planète"
		if not r.sur_lune:
			alt_min = minf(alt_min, v.altitude())
		var acc: int = mini(10000, p.limite_temps(v))
		_image_pilote(v, p, acc)
		t += acc / 120.0
		g_max = maxf(g_max, v.acceleration_ressentie.length() / 9.80665)
		if arrive_t < 0.0 and p.mode == PiloteAuto.ARRET:
			arrive_t = t
		if arrive_t > 0.0 and t > arrive_t + 120.0:
			break
	var h_lune: float = v.altitude()
	var v_sol: float = v.vitesse_par_rapport_au_sol().length()
	var ok2: bool = refus == "" and arrive_t > 0.0 and r.sur_lune and not v.ecrase and h_lune > 2000.0 and h_lune < 8000.0 \
		and v_sol < 2.0 and alt_min > 30000.0 and g_max < 3.3
	_resultat(ok2, "Pilote auto : aller jusqu'à la lune",
		"Arrivé en %.0f s (%.0f min) ; au-dessus de la planète jamais plus bas que %.0f km ; au plus %.1f g. Deux minutes après : %.1f km au-dessus de la lune, %.2f m/s par rapport à son sol (%s)." % [arrive_t, arrive_t / 60.0, alt_min / 1000.0, g_max, h_lune / 1000.0, v_sol, p.nom_mode()])

	# V-3. Refus : posé au sol, ou astre inconnu.
	v = _nouveau(true)
	v.au_sol = true
	p = PiloteAuto.new()
	var r1: String = p.aller_vers("lune", v)
	v.au_sol = false
	var r2: String = p.aller_vers("Jupiter", v)
	_resultat(r1 != "" and r2 != "" and p.mode == PiloteAuto.AUCUN, "Pilote auto : voyage refusé s'il ne peut pas",
		"Posé : « %s » ; astre inconnu : « %s »." % [r1, r2])


func _tests_lune() -> void:
	var bosses := func(p: PackedFloat64Array) -> float:
		var l := sqrt(p[0] * p[0] + p[1] * p[1] + p[2] * p[2])
		return 800.0 * p[0] / l + 300.0 * p[2] / l

	# L-1. Entrer dans le repère de la lune et en ressortir ne déplace rien : même endroit, même vitesse,
	#      même orientation (vus de la planète). Et le repère est choisi tout seul (sphère d'influence).
	var a := _maison_avec_lune(bosses)
	var v = a[0]
	var r = a[1]
	var o = a[2]
	v.temps_univers = 12345.0
	_au_dessus_de_la_lune(v, r, o, 100000000.0, Vector3(0.3, 0.8, -0.5))
	var dehors = r.verifier(v)
	var dedans_avant: bool = r.sur_lune
	_au_dessus_de_la_lune(v, r, o, 50000.0, Vector3(0.3, 0.8, -0.5))
	v.vx += 12.0
	v.vy -= 3.0
	v._lire_vitesse()
	v.orientation = Quaternion(Vector3(0.2, 1.0, 0.4).normalized(), 1.1)
	var x0 := PackedFloat64Array([v.px, v.py, v.pz])
	var u0 := PackedFloat64Array([v.vx, v.vy, v.vz])
	var q0: Quaternion = v.orientation
	r.verifier(v)
	var entre: bool = r.sur_lune
	var alt_lune: float = v.altitude()
	var x_vu: PackedFloat64Array = r.vers_maison(0, v.temps_univers, PackedFloat64Array([v.px, v.py, v.pz]))[1]
	var u_vu: PackedFloat64Array = r.vitesse_maison(v)
	var q_vu: Quaternion = Quaternion(r.base_affichage()) * v.orientation
	r.sortir_lune(v)
	var ecart_x := _ecart3(x0, PackedFloat64Array([v.px, v.py, v.pz]))
	var ecart_vu := _ecart3(x0, x_vu)
	var ecart_v := _ecart3(u0, PackedFloat64Array([v.vx, v.vy, v.vz])) + _ecart3(u0, u_vu)
	var ecart_q := _ecart_angle(q0, v.orientation) + _ecart_angle(q0, q_vu)
	var ok1: bool = not dehors and not dedans_avant and entre and absf(alt_lune - 50000.0 - float(bosses.call(PackedFloat64Array([0.3, 0.8, -0.5])))) > -1.0 \
		and ecart_x < 1e-6 and ecart_vu < 1e-6 and ecart_v < 1e-9 and ecart_q < 1e-3 and v.gm == Jeu.GM_PLANETE
	_resultat(ok1, "Lune : entrer dans son repère et en sortir",
		"Sphère d'influence de la lune : %.0f km autour d'elle (à 100 000 km du sol : repère de la planète ; à 50 km : repère de la lune). Altitude lue dans le repère de la lune : %.0f m (le relief compte). Aller-retour : écart %s m, vitesse %s m/s, orientation %.5f°." % [r.rayon_soi / 1000.0, alt_lune, String.num_scientific(ecart_x), String.num_scientific(ecart_v), ecart_q])

	# L-2. Le mouvement est le même dans les deux repères : chute de 3 min depuis 60 km au-dessus de la
	#      lune (avec 40 m/s de côté), calculée dans le repère de la planète (lune = astre qui bouge) puis
	#      dans celui de la lune (qui suit son orbite : son accélération exacte est retirée).
	var ecarts := []
	var chute2 := 0.0
	for pas_l in [0.5, 0.125]:
		var resultats := []
		for avec_repere in [false, true]:
			var b := _maison_avec_lune()
			var w = b[0]
			var rw = b[1]
			w.temps_univers = 5000.0
			_au_dessus_de_la_lune(w, rw, b[2], 60000.0, Vector3(-0.4, 0.2, 0.9))
			var cote := Vector3(0.9, 0.0, 0.4).normalized() * 40.0
			w.vx += cote.x
			w.vz += cote.z
			w._lire_vitesse()
			if avec_repere:
				rw.entrer_lune(w)
			for i in int(180.0 / pas_l):   # vraie Lune (1,62 m/s²) : 26 km de chute, sans toucher le sol
				w.pas(pas_l)
			if avec_repere:
				rw.sortir_lune(w)
			var xf := PackedFloat64Array([w.px, w.py, w.pz])
			var alt: float = _ecart3(xf, b[2].position(w.temps_univers)) - LumiereJeu.RAYON_LUNE
			resultats.append(xf)
			chute2 = 60000.0 - alt
		ecarts.append(_ecart3(resultats[0], resultats[1]))
	var ok2: bool = chute2 > 5000.0 and float(ecarts[0]) < 0.5 and float(ecarts[1]) < 0.5
	_resultat(ok2, "Lune : même chute dans les deux repères",
		"Lâché à 60 km de la lune : après 3 min, il est descendu de %.1f km. Calculé dans le repère de la planète ou dans celui de la lune : %.3f m d'écart avec des pas de 0,5 s, %.3f m avec des pas de 0,125 s." % [chute2 / 1000.0, ecarts[0], ecarts[1]])

	# L-3. Se poser : à l'équateur de la lune (qui tourne une fois par tour autour de la planète), train sorti,
	#      lâché à 1,5 m au-dessus du sol : il se pose sur ses roues et reste posé (sans glisser).
	var c := _maison_avec_lune()
	v = c[0]
	r = c[1]
	o = c[2]
	r.entrer_lune(v)
	v.reactivite_moteurs = 0.3
	v.train = 1.0
	_replier_ailes(v)
	v.train_consigne = 1.0
	v.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)   # le haut du vaisseau vers +X
	v.px = LumiereJeu.RAYON_LUNE + v.hauteur_train + 1.5
	v.py = 0.0
	v.pz = 0.0
	var vs: Vector3 = v.vitesse_sol(v.px, v.py, v.pz)
	v.vx = vs.x
	v.vy = vs.y
	v.vz = vs.z
	v._lire_vitesse()
	v.omega = Vector3.ZERO
	var touche := -1.0
	for i in 240 * 40:
		v.commander(0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 240.0)
		if v.au_sol and touche < 0.0:
			touche = i / 240.0
	var glisse: float = v.vitesse_par_rapport_au_sol().length()
	var ok3: bool = v.au_sol and not v.ecrase and glisse < 0.05 and touche > 0.0
	_resultat(ok3, "Lune : se poser sur ses roues",
		"Lâché à 1,5 m (gravité de la lune %.3f m/s², 6 fois moins que sur Terre) : touché après %.1f s, puis posé : %s, glisse à %.3f m/s, sol de la lune à %.1f m/s dans l'espace." % [v.gm / (LumiereJeu.RAYON_LUNE ** 2), touche, "oui" if v.au_sol else "non", glisse, vs.length()])

	# L-4. Le pilote auto sait se poser sur la lune (touche L), depuis 1 000 m.
	var e := _maison_avec_lune()
	v = e[0]
	r = e[1]
	r.entrer_lune(v)
	v.reactivite_moteurs = 0.3
	v.orientation = Quaternion(Vector3(0, 0, 1), -PI / 2)
	v.px = LumiereJeu.RAYON_LUNE + 1000.0
	v.py = 0.0
	v.pz = 0.0
	var vs4: Vector3 = v.vitesse_sol(v.px, v.py, v.pz)
	v.vx = vs4.x - 4.0
	v.vy = vs4.y
	v.vz = vs4.z - 15.0
	v._lire_vitesse()
	var p = PiloteAuto.new()
	p.activer(PiloteAuto.ATTERRIR, v)
	var touche4 := 0.0
	var duree4 := 0.0
	for i in 120 * 400:
		var rel_avant: float = v.vitesse_par_rapport_au_sol().length()
		_image_pilote(v, p, 1)
		duree4 += 1.0 / 120.0
		if v.au_sol and touche4 == 0.0:
			touche4 = rel_avant
		if (v.au_sol and v.vitesse_par_rapport_au_sol().length() < 0.05) or v.ecrase:
			break
	_resultat(v.au_sol and not v.ecrase and touche4 < 2.0, "Lune : le pilote auto s'y pose",
		"Depuis 1 000 m, 15 m/s de côté : %s après %.0f s, touché à %.2f m/s." % ["écrasé" if v.ecrase else ("posé" if v.au_sol else "pas posé"), duree4, touche4])


# =====================================================================
# TESTS : L'ATMOSPHÈRE (air, traînée, portance, échauffement, ciel)
# =====================================================================
## Vaisseau dans l'air de la planète de test (qui ne tourne pas, sauf demande), à l'altitude z, le
## ventre vers le sol (le haut du vaisseau = +X, vers l'extérieur), le nez vers −Z.
func _dans_air(z: float, omega_p := 0.0):
	var v = _nouveau(true)
	v.atmosphere = Atmosphere.new(R, omega_p)
	v.omega_planete = omega_p
	v.px = R + z
	v.orientation = Quaternion(Vector3.BACK, deg_to_rad(-90.0))
	return v


func _incliner(v, alpha_deg: float) -> void:
	v.orientation = Quaternion(Vector3.BACK, deg_to_rad(-90.0)) * Quaternion(Vector3.RIGHT, deg_to_rad(alpha_deg))


func _tests_atmosphere() -> void:
	# A1. L'air type : niveau de la mer, tropopause, et la planète plus petite étire son air
	var at = Atmosphere.new(R)
	var e0: Array = at.etat(0.0)
	var h11: float = 11000.0 * R / (R - 11000.0)   # altitude où la géopotentielle vaut 11 km
	var e11: Array = at.etat(h11)
	var ok_a1: bool = absf(float(e0[0]) - 1.225) < 0.001 and absf(float(e0[2]) - 101325.0) < 1.0 \
		and absf(float(e11[1]) - 216.65) < 0.01 and absf(float(e0[3]) - 340.3) < 0.2
	var decroit := true
	var avant := INF
	for z in range(0, 600001, 5000):
		var r_z: float = at.densite(z)
		if r_z > avant:
			decroit = false
		avant = r_z
	_resultat(ok_a1 and decroit and at.densite(600001.0) == 0.0, "Air : atmosphère type",
		"Au sol %.4f kg/m³, %.0f Pa, son à %.1f m/s (attendu 1,225, 101 325, 340,3). Tropopause %.2f K à %.0f m (11 km géopotentiels). Densité toujours décroissante : %s, nulle au-delà de 600 km." % [
			e0[0], e0[2], e0[3], e11[1], h11, "oui" if decroit else "NON"])

	# A2. Chute à plat : la traînée finit par porter tout le poids (vitesse limite, rien de magique)
	var v = _dans_air(4000.0)
	for i in 120 * 40:
		v.pas(1.0 / 120.0)
		v.omega = Vector3.ZERO   # on tient le vaisseau à plat (seule la translation compte ici)
	var g_sent: float = v.acceleration_ressentie.length() / VaisseauPhysique.G0
	var g_ici: float = GM / pow(v.distance_centre(), 2.0) / VaisseauPhysique.G0
	_resultat(absf(g_sent - g_ici) < 0.05 * g_ici and v.vitesse() < 120.0 and v.vitesse() > 40.0, "Air : vitesse limite à plat",
		"Après 40 s de chute ventre en bas depuis 4 km : %.1f m/s, l'air pousse %.3f g (attendu ≈ %.3f : tout le poids ; un peu plus, car l'air devient plus épais en descendant)." % [v.vitesse(), g_sent, g_ici])

	# A3. Portance des ailes : à 200 m/s, elle double quand l'incidence double, et dépasse le poids
	var l_par := []
	for a in [2.0, 4.0]:
		v = _dans_air(2000.0)
		v.vz = -200.0
		_incliner(v, a)
		v._forces_air(Basis(v.orientation), 0.0)
		l_par.append(v.aero.portance)
	var rapport: float = float(l_par[1]) / maxf(float(l_par[0]), 1.0)
	var poids: float = v.masse * 9.81
	_resultat(absf(rapport - 2.0) < 0.15 and float(l_par[1]) > poids and v.aero.trainee > 0.0, "Air : portance des ailes",
		"200 m/s à 2 km : portance %.0f kN à 2°, %.0f kN à 4° (rapport %.2f, attendu ≈ 2), poids %.0f kN. Traînée %.1f kN." % [
			float(l_par[0]) / 1000.0, float(l_par[1]) / 1000.0, rapport, poids / 1000.0, v.aero.trainee / 1000.0])

	# A4. Stabilité : nez qui monte → l'air le rabaisse ; roulis lancé → les ailes le freinent
	v = _dans_air(2000.0)
	v.vz = -200.0
	_incliner(v, 5.0)
	var c_tangage: Vector3 = v._forces_air(Basis(v.orientation), 0.0)[1]
	v = _dans_air(2000.0)
	v.vz = -200.0
	v.omega = Vector3(0.0, 0.0, 1.0)
	for i in 120:
		v.pas(1.0 / 120.0)
	_resultat(c_tangage.x < 0.0 and absf(v.omega.z) < 0.3, "Air : stabilité et amortissement",
		"Incidence 5° : couple de tangage %.1f kN·m (négatif = le nez redescend). Roulis lancé à 1 rad/s : %.3f rad/s après 1 s, sans aucun propulseur." % [c_tangage.x / 1000.0, v.omega.z])

	# A5. L'air tourne avec la planète : immobile par rapport au sol, aucun vent
	v = _dans_air(1000.0, TAU / 7200.0)
	var vs: Vector3 = v.vitesse_sol(v.px, v.py, v.pz)
	v.vx = vs.x
	v.vy = vs.y
	v.vz = vs.z
	v._lire_vitesse()
	var f_repos: Vector3 = v._forces_air(Basis(v.orientation), 0.0)[0]
	v.vx = 0.0
	v.vy = 0.0
	v.vz = 0.0
	v._lire_vitesse()
	var f_vent: Vector3 = v._forces_air(Basis(v.orientation), 0.0)[0]
	_resultat(f_repos.length() < 1.0 and f_vent.length() > 1.0e5, "Air : il tourne avec la planète",
		"Immobile par rapport au sol (%.0f m/s dans l'espace) : %.3f N d'air. Immobile dans l'espace : vent de %.0f m/s, %.0f kN." % [
			vs.length(), f_repos.length(), vs.length(), f_vent.length() / 1000.0])

	# A6. Échauffement de rentrée : à 7 km/s dans l'air de 60 km, le nez chauffe (Sutton-Graves), puis
	#     refroidit dans le vide en rayonnant
	v = _dans_air(60000.0)
	var rho60: float = v.atmosphere.densite(60000.0)
	var q_att: float = VaisseauPhysique.SUTTON_GRAVES * sqrt(rho60 / v.rayon_nez) * pow(7000.0, 3.0)
	var q0 := 0.0
	for i in 60 * 10:
		v.px = R + 60000.0
		v.py = 0.0
		v.pz = 0.0
		v.vx = 0.0
		v.vy = 0.0
		v.vz = -7000.0
		v._lire_vitesse()
		v.omega = Vector3.ZERO
		v._forces_air(Basis(v.orientation), 0.1)
		if i == 0:
			q0 = v.flux_nez
	var t_chaud: float = v.temperature_nez
	var v2 = _nouveau(false)
	v2.temperature_nez = t_chaud
	for i in 600:
		v2.pas(1.0)
	_resultat(absf(q0 - q_att) < 0.02 * q_att and t_chaud > 1300.0 and v2.temperature_nez < 0.3 * t_chaud, "Air : échauffement de rentrée",
		"7 km/s à 60 km : %.0f kW/m² sur le nez (Sutton-Graves : %.0f), %.0f °C après 60 s. Dans le vide, il rayonne sa chaleur : %.0f °C 10 min plus tard." % [
			q0 / 1000.0, q_att / 1000.0, t_chaud - 273.15, v2.temperature_nez - 273.15])

	# A7. L'orbite de départ du jeu (250 km) tient : l'air y est si rare qu'elle perd moins de 50 m par tour
	v = _nouveau(true)
	v.atmosphere = Atmosphere.new(R)
	v.placer_en_orbite(Jeu.ALTITUDE_DEPART)
	var periode: float = TAU * sqrt(pow(R + Jeu.ALTITUDE_DEPART, 3.0) / GM)
	var n_pas := int(periode / 0.5)
	for i in n_pas:
		v.pas(0.5)
	var o: Dictionary = v.orbite()
	var perte: float = Jeu.ALTITUDE_DEPART - minf(float(o["peri"]), float(o["apo"]))
	_resultat(perte < 50.0 and perte > 0.0, "Air : l'orbite de départ tient",
		"Un tour à %.0f km (%.0f min) : périapside %.1f m plus bas (l'air freine un peu, mais très peu)." % [Jeu.ALTITUDE_DEPART / 1000.0, periode / 60.0, perte])

	# A8. Temps accéléré : dans l'air épais, les pas de calcul restent courts ; au-dessus de l'air, aucune limite
	v = _dans_air(1000.0)
	v.vz = -200.0
	var court: float = v.pas_max_air()
	v.px = R + 700000.0
	var libre: float = v.pas_max_air()
	# au pas permis, un roulis lancé est bien freiné (pas de calcul qui « rebondit »)
	v = _dans_air(1000.0)
	v.vz = -200.0
	v.omega = Vector3(0.0, 0.0, 1.0)
	var dt := maxf(court, 1.0 / 120.0)
	var ok_stable := true
	for i in int(2.0 / dt) + 1:
		v.pas(dt)
		if v.omega.length() > 1.5:
			ok_stable = false
	_resultat(court < 0.1 and libre == INF and ok_stable, "Air : temps accéléré limité dans l'air épais",
		"À 1 km et 200 m/s : pas de calcul de %.3f s au plus (x%d au plus). Au-dessus de l'air : sans limite. Au pas permis, le calcul reste stable : %s." % [
			court, _acc_max(court), "oui" if ok_stable else "NON"])

	# A9. Lumière : la fonction de Chapman (épaisseur d'air vers le Soleil) colle au calcul pas à pas
	var al = AtmoLumiere.new(R)
	var pire := 0.0
	for z in [0.0, 5000.0, 30000.0]:
		for deg in [0.0, 60.0, 85.0, 90.0, 93.0]:
			var mu := cos(deg_to_rad(deg))
			var q := Vector3(0.0, R + z, 0.0)
			var d := Vector3(sqrt(maxf(1.0 - mu * mu, 0.0)), mu, 0.0)
			if (q + d * 1.0).length() < R:
				continue
			# pas à pas : intégrale de la densité de l'air (Rayleigh) jusqu'à 100 km d'altitude
			var somme := 0.0
			var t := 0.0
			var pas_l := 50.0
			var sous_sol := false
			while t < 3.0e6:
				var p := q + d * (t + 0.5 * pas_l)
				var hz := p.length() - R
				if hz < 0.0:
					sous_sol = true
					break
				if hz > 100000.0 and p.dot(d) > 0.0:
					break
				somme += exp(-hz / AtmoLumiere.H_RAYLEIGH) * pas_l
				t += pas_l
				pas_l = minf(pas_l * 1.01, 2000.0)
			if sous_sol:
				continue
			var ch := AtmoLumiere.chapman(R / AtmoLumiere.H_RAYLEIGH, z / AtmoLumiere.H_RAYLEIGH, mu) * AtmoLumiere.H_RAYLEIGH
			pire = maxf(pire, absf(ch / somme - 1.0))
	_resultat(pire < 0.02, "Ciel : épaisseur d'air vers le Soleil",
		"Formule de Chapman contre le calcul pas à pas, de 0 à 30 km, Soleil au zénith jusqu'à 3° sous l'horizon : écart maximal %.1f %%." % (pire * 100.0))

	# A10. Lumière : ciel bleu à midi, Soleil rouge au couchant, liseré bleu vu de l'espace
	var haut := Vector3(0.0, 1.0, 0.0)
	var sol := Vector3(0.0, R + 2.0, 0.0)
	var midi: Array = al.chemin(sol, Vector3(0.6, 0.8, 0.0), 1.0e12, haut, 10)
	var bleu: Vector3 = midi[0]
	var s_couchant := Vector3(cos(deg_to_rad(2.0)), sin(deg_to_rad(2.0)), 0.0)
	var t_couchant: Vector3 = al.transmission_soleil(sol, s_couchant)
	var t_midi: Vector3 = al.transmission_soleil(sol, haut)
	# vu de 250 km, un regard qui frôle le bord de la planète traverse beaucoup d'air éclairé
	var orbite := Vector3(0.0, R + 250000.0, 0.0)
	var vers_bord := (Vector3(R + 20000.0, 0.0, 0.0) - orbite).normalized()
	var lise: Array = al.chemin(orbite, vers_bord, 1.0e12, Vector3(0.0, 0.0, 1.0), 10)
	var l_ciel: float = AtmoLumiere.lum(bleu) * 126573.0
	var ok10: bool = bleu.z > 2.0 * bleu.x and t_couchant.x > 2.0 * t_couchant.z and t_midi.y > 0.85 \
		and (lise[0] as Vector3).z > (lise[0] as Vector3).x and l_ciel > 800.0 and l_ciel < 15000.0
	_resultat(ok10, "Ciel : bleu à midi, Soleil rouge au couchant",
		"Ciel à 37° du Soleil de midi : %.0f cd/m², bleu %.1f fois plus que rouge. Soleil à 2° de l'horizon : passe %.0f %% du rouge, %.0f %% du bleu (midi : %.0f %% du vert). Bord de la planète vu de 250 km : bleu %.1f fois plus que rouge." % [
			l_ciel, bleu.z / maxf(bleu.x, 1e-12), t_couchant.x * 100.0, t_couchant.z * 100.0, t_midi.y * 100.0,
			(lise[0] as Vector3).z / maxf((lise[0] as Vector3).x, 1e-12)])

	# A11. Sur la lune ou dans un autre système d'étoile : pas d'air (et il revient en rentrant)
	v = _nouveau(true)
	v.atmosphere = Atmosphere.new(R)
	var rp = Reperes.new()
	rp.preparer(v)
	var a_maison: bool = v.atmosphere != null
	# en partant de la maison, le jeu garde ce qu'il faut pour y revenir (comme changer_systeme)
	rp._maison = {"gm": v.gm, "rayon_planete": v.rayon_planete, "relief": v.relief, "omega_planete": v.omega_planete,
		"atmosphere": v.atmosphere, "autres_astres": v.autres_astres}
	rp.courant = 1
	rp._regler_gravite(v, 0.0)
	var ailleurs: bool = v.atmosphere == null
	rp.courant = 0
	rp._regler_gravite(v, 0.0)
	_resultat(a_maison and ailleurs and v.atmosphere != null, "Air : seulement autour de la planète",
		"À la maison : air %s. Dans un autre système d'étoile : air %s. Retour : air %s." % [
			"oui" if a_maison else "NON", "non" if ailleurs else "OUI (erreur)", "oui" if v.atmosphere != null else "NON"])


static func _acc_max(pas_max: float) -> int:
	var best := 1
	for a in Jeu.ACCELERATIONS_TEMPS:
		if Jeu.pas_physique(a) <= maxf(pas_max, Jeu.PAS):
			best = a
	return best


# =====================================================================
# TESTS : LES PIÈCES MOBILES EMMÈNENT LEUR MASSE (atelier, étape 7)
# =====================================================================
## Chasseur : la tuyère (496 kg) qui tourne pour le vol vertical, et les ailes (réacteurs compris) qui se
## replient emmènent leur masse : le centre de gravité et l'inertie changent. Dans le vide, sans moteur, le
## moment cinétique total se garde : pendant le mouvement le vaisseau tourne un peu dans l'autre sens, puis
## il s'arrête avec la pièce (rien de magique : c'est la pièce qui pousse sur le vaisseau).
# =====================================================================
# TESTS : LE VENT (07/12/2026)
# =====================================================================
func _vent_terre():
	return Vent.new().regler(6.371e6, 7.292e-5, 9.80665, 11000.0, 101325.0, 340.3, 1)


func _tests_vent() -> void:
	# W1. Nombre de cellules selon la rotation et la taille (loi de Held et Hou)
	var terre = _vent_terre()
	var venus = Vent.new().regler(6.052e6, 2.99e-7, 8.87, 60000.0, 9.2e6, 410.0, 1)
	var jupiter = Vent.new().regler(6.99e7, 1.76e-4, 24.8, 50000.0, 1.0e5, 1100.0, 1)
	var mars = Vent.new().regler(3.39e6, 7.088e-5, 3.72, 40000.0, 610.0, 240.0, 1)
	_resultat(terre.n_cellules == 3 and venus.n_cellules == 1 and jupiter.n_cellules >= 10 and mars.n_cellules >= 1,
		"Vent : cellules du climat selon la planète",
		"Terre %d cellules par moitié (attendu 3 : alizés, vents d'ouest, polaires), Vénus %d (attendu 1 : rotation lente), Jupiter %d (attendu beaucoup : bandes), Mars %d. Jets : Terre %.0f m/s, Vénus %.0f m/s (super-rotation, plafond 40 %% du son), Jupiter %.0f m/s." % [
			terre.n_cellules, venus.n_cellules, jupiter.n_cellules, mars.n_cellules, terre.u_jet, venus.u_jet, jupiter.u_jet])

	# W2. Sens des vents sur Terre : alizés du nord-est au nord, du sud-est au sud, vents d'ouest à 45°, jet en haut
	var a15n: Vector2 = terre.vent_climat(deg_to_rad(15.0), 1000.0)
	var a15s: Vector2 = terre.vent_climat(deg_to_rad(-15.0), 1000.0)
	var o45: Vector2 = terre.vent_climat(deg_to_rad(45.0), 1000.0)
	var jet: Vector2 = terre.vent_climat(deg_to_rad(30.0), 11000.0)
	var p70: Vector2 = terre.vent_climat(deg_to_rad(75.0), 1000.0)
	var espace: Vector2 = terre.vent_climat(deg_to_rad(15.0), 150000.0)
	_resultat(espace.length() < 1e-3 and a15n.x < -3.0 and a15n.y < 0.0 and a15s.x < -3.0 and a15s.y > 0.0 and o45.x > 3.0 and p70.x < 0.0
		and jet.x > 25.0 and jet.x < 60.0,
		"Vent : alizés, vents d'ouest, vents polaires, courant-jet",
		"15° N : %+.1f m/s vers l'est, %+.1f vers le nord (alizé du nord-est) ; 15° S : %+.1f, %+.1f (alizé du sud-est) ; 45° N : %+.1f (vent d'ouest) ; 75° N : %+.1f (vent polaire d'est) ; courant-jet 30° N à 11 km : %.0f m/s (sur Terre 30 à 60 en moyenne) ; à 150 km : %.5f m/s (calme)." % [
			a15n.x, a15n.y, a15s.x, a15s.y, o45.x, p70.x, jet.x, espace.length()])

	# W3. Le sol freine l'air : nul au sol, ~moitié à 6 m sur la terre, plus fort sur la mer
	var d45 := Vent.direction(deg_to_rad(45.0), 0.0)
	var haut_bl: float = terre.vitesse(d45, 1000.0, 1000.0, 0.0, false, []).length()
	var a6t: float = terre.vitesse(d45, 6.0, 6.0, 0.0, false, []).length()
	var a6m: float = terre.vitesse(d45, 6.0, 6.0, 0.0, true, []).length()
	var a0: float = terre.vitesse(d45, 0.0, 0.0, 0.0, false, []).length()
	_resultat(a0 < 1e-6 and a6t > 0.35 * haut_bl and a6t < 0.6 * haut_bl and a6m > a6t,
		"Vent : freiné par le sol",
		"45° N : %.2f m/s à 1 km, %.2f à 6 m sur la terre (%.0f %%), %.2f sur la mer (%.0f %% : la mer est plus lisse), %.3f au sol." % [
			haut_bl, a6t, 100.0 * a6t / haut_bl, a6m, 100.0 * a6m / haut_bl, a0])

	# W4. Les dépressions tournent dans le bon sens (inverse des aiguilles d'une montre au nord, l'inverse au sud)
	var sens_ok := true
	var det := ""
	for lat_deg in [45.0, -45.0]:
		var lat := deg_to_rad(lat_deg)
		var c := Vent.direction(lat, 0.0)
		var dep := [[c, 1.0, lat]]
		# point au sud du centre (vers l'équateur pour le nord, vers le pôle pour le sud)
		var p := Vent.direction(lat - terre.rayon_tourbillon / terre.rayon, 0.0)
		var vt: Vector3 = terre.vitesse(p, 3000.0, 3000.0, 0.0, false, dep) - terre.vitesse(p, 3000.0, 3000.0, 0.0, false, [])
		var est := Vector3.UP.cross(p).normalized()
		var vers_est: float = vt.dot(est)
		det += "%+.0f° : au sud du centre, %+.1f m/s vers l'est ; " % [lat_deg, vers_est]
		# au nord, une dépression vue d'en haut tourne à gauche : au sud de son centre, l'air va vers l'est
		if (lat_deg > 0.0 and vers_est < 3.0) or (lat_deg < 0.0 and vers_est > -3.0):
			sens_ok = false
	var nb: int = terre.systemes(0.0).size()
	var s1: Array = terre.systemes(1000.0)
	var s2: Array = terre.systemes(1000.0)
	var meme := s1.size() == s2.size() and (s1.is_empty() or (s1[0][0] as Vector3).is_equal_approx(s2[0][0]))
	_resultat(sens_ok and nb >= 4 and meme, "Vent : dépressions et anticyclones",
		det + "%d tourbillons sur la Terre (rayon %.0f km), toujours les mêmes à la même heure : %s." % [nb, terre.rayon_tourbillon / 1000.0, "oui" if meme else "NON"])

	# W5. Les rafales (Dryden) : le bon écart type près du sol, quel que soit le pas de temps ; rien au-dessus de l'air
	var ecarts := []
	for dt in [0.02, 0.2]:
		var r = Vent.Rafales.new(11)
		var somme := Vector3.ZERO
		var n := 0
		for i in 60000:
			var g: Vector3 = r.pas(dt, 100.0, 50.0, 10.0, 11000.0)
			if i > 100:
				somme += g * g
				n += 1
		ecarts.append(Vector3(sqrt(somme.x / n), sqrt(somme.y / n), sqrt(somme.z / n)))
	var attendu: Array = Vent.Rafales.reglages(50.0, 10.0, 11000.0)
	var s_att: Vector3 = attendu[0]
	var e1: Vector3 = ecarts[0]
	var e2: Vector3 = ecarts[1]
	var r_haut = Vent.Rafales.new(3)
	var g_haut: Vector3 = r_haut.pas(0.1, 200.0, 40000.0, 10.0, 11000.0)
	_resultat(absf(e1.z - 1.0) < 0.15 and absf(e2.z - 1.0) < 0.15 and absf(e1.x - s_att.x) < 0.2 * s_att.x
		and absf(e2.x - s_att.x) < 0.2 * s_att.x and g_haut.length() < 1e-9,
		"Vent : rafales (modèle de Dryden)",
		"Vent de 10 m/s au sol, à 50 m, à 100 m/s : vertical %.2f m/s (attendu 1,00), long %.2f (attendu %.2f), pas de 0,02 s ; avec des pas de 0,2 s : %.2f et %.2f. À 40 km : %.3f (rien)." % [
			e1.z, e1.x, s_att.x, e2.z, e2.x, g_haut.length()])

	# W6. Le vent pousse comme si le vaisseau avançait dans l'air calme (même air relatif = même force)
	var v = _nouveau(true)
	v.atmosphere = Atmosphere.new(R, 0.0)
	v.atmosphere.meteo = _vent_terre()
	v.atmosphere.meteo.vent_impose = Vector3(0.0, 0.0, -20.0)   # vers l'est à l'équateur (repère de la planète)
	v.rafales = Vent.Rafales.new(5)
	v.rafales.force = 0.0
	v.px = R + 6000.0
	_incliner(v, 5.0)
	var f_vent: Vector3 = Basis(v.orientation) * (v._forces_air(Basis(v.orientation), 0.0)[0] as Vector3)
	var vent_la: float = v.vent_ici.length()
	var v2 = _dans_air(6000.0)
	_incliner(v2, 5.0)
	v2.vz = v.vent_ici.z * -1.0
	v2.vx = -v.vent_ici.x
	v2.vy = -v.vent_ici.y
	var f_calme: Vector3 = Basis(v2.orientation) * (v2._forces_air(Basis(v2.orientation), 0.0)[0] as Vector3)
	_resultat(vent_la > 15.0 and f_vent.distance_to(f_calme) < 1e-3 * f_calme.length() and -f_vent.z > 0.0,
		"Vent : il pousse le vaisseau (comme s'il avançait dans l'air calme)",
		"Immobile dans un vent de %.1f m/s vers l'est : force de l'air %.0f N vers l'est ; avançant à %.1f m/s vers l'ouest dans l'air calme : %.0f N. Écart %.4f N (attendu 0 : seul l'air relatif compte)." % [
			vent_la, -f_vent.z, vent_la, -f_calme.z, f_vent.distance_to(f_calme)])

	# W7. La montagne fait monter l'air : w = vent × pente, qui s'efface en montant
	v = _nouveau(true)
	v.atmosphere = Atmosphere.new(R, 0.0)
	v.atmosphere.meteo = _vent_terre()
	v.atmosphere.meteo.vent_impose = Vector3(0.0, 0.0, -20.0)
	v.rafales = Vent.Rafales.new(5)
	v.rafales.force = 0.0
	v.relief = func(_x: float, _y: float, z: float) -> float: return -0.2 * z   # pente de 20 % qui monte vers l'est
	v.px = R + 500.0
	v.orientation = Quaternion(Vector3.BACK, deg_to_rad(-90.0))
	v._forces_air(Basis(v.orientation), 0.0)
	var w_haut: float = v.vent_ici.x
	var w_hor: float = Vector2(v.vent_ici.y, v.vent_ici.z).length()
	var w_att: float = w_hor * 0.2 * exp(-500.0 / 1500.0)
	_resultat(absf(w_haut - w_att) < 0.1 * w_att + 0.05, "Vent : l'air monte contre la montagne",
		"Pente de 20 %% face à un vent de %.1f m/s, à 500 m du sol : l'air monte à %.2f m/s (attendu %.2f)." % [w_hor, w_haut, w_att])

	# W8. Posé sur le train, freins serrés, par vent de 25 km/h avec rafales : il ne bouge pas
	v = _pose_a_plat()
	v.atmosphere = Atmosphere.new(R, 0.0)
	v.atmosphere.meteo = _vent_terre()
	v.atmosphere.meteo.vent_impose = Vector3(0.0, 0.0, -15.0)
	var p0 := Vector3(v.px, v.py, v.pz)
	var max_r := 0.0
	for i in 240 * 20:
		v.commander(0.0, 0.0, 0.0, 0.0)
		v.pas(1.0 / 240.0)
		max_r = maxf(max_r, v.rafale_ici.length())
	var bouge: float = (Vector3(v.px, v.py, v.pz) - p0).length()
	var vv: Array = v.vent_vu_du_sol()
	_resultat(bouge < 0.5 and _valide(v) and max_r > 0.3, "Vent : posé, il tient au vent",
		"20 s au sol, vent de %.0f km/h venant de %.0f° (ouest à 270°, tourné d'une vingtaine de degrés par le frottement du sol), rafales jusqu'à %.1f m/s : il a bougé de %.2f m." % [
			float(vv[0]) * 3.6, float(vv[1]), max_r, bouge])


func _tests_masses_mobiles() -> void:
	var v = _nouveau(false)
	var cg0: Vector3 = v.centre_gravite
	var exact: bool = cg0 == v.plan.proprietes_masse()["centre"]
	# vol vertical complet : la tuyère tourne de 90° (chaque anneau de sa part), le centre de gravité suit
	v.regler_commande("vertical", 1.0)
	v.placer_pieces_mobiles()
	var cg_v: Vector3 = v.centre_gravite
	var m_tuyere := 0.0
	var mz := Vector3.ZERO
	for p in v.plan.pieces:
		if String(p.get("articulation", "")) == "tuyere":
			var mc: Dictionary = p["masse_calculee"]
			m_tuyere += float(mc["masse"])
	# (déplacement attendu : la tuyère, 496 kg, monte et avance de quelques dizaines de cm ; le vaisseau en
	#  pèse 8,5 t : le centre de gravité bouge de l'ordre du centimètre)
	var d_v: float = (cg_v - cg0).length()
	v.regler_commande("vertical", 0.0)
	v.placer_pieces_mobiles()
	var revenu: bool = v.centre_gravite == cg0
	# mouvement réel des ailes, dans le vide : moment cinétique total gardé, puis arrêt
	v = _nouveau(false)
	v.omega = Vector3.ZERO
	var q0: Quaternion = v.orientation
	v.ouvrir_ailes(false)
	var l_max := 0.0
	var l_int_max := 0.0
	for i in int(v.duree_ailes * 120.0) + 10:
		v.pas(1.0 / 120.0)
		var l_tot: Vector3 = Basis(v.orientation) * (v.tenseur_inertie * v.omega + v._l_interne)
		l_max = maxf(l_max, l_tot.length())
		l_int_max = maxf(l_int_max, v._l_interne.length())
	var tourne := rad_to_deg(v.orientation.angle_to(q0))
	# mouvement de la tuyère (vol vertical) dans le vide : le même, la tuyère n'est pas symétrique
	var w = _nouveau(false)
	w.omega = Vector3.ZERO
	var q1: Quaternion = w.orientation
	w.passer_vol_vertical(true)
	var lw_max := 0.0
	var lw_int := 0.0
	for i in int(w.duree_vertical * 120.0) + 10:
		w.pas(1.0 / 120.0)
		var l2: Vector3 = Basis(w.orientation) * (w.tenseur_inertie * w.omega + w._l_interne)
		lw_max = maxf(lw_max, l2.length())
		lw_int = maxf(lw_int, w._l_interne.length())
	var tourne_v := rad_to_deg(w.orientation.angle_to(q1))
	var ok: bool = exact and revenu and m_tuyere > 400.0 and d_v > 0.002 and d_v < 0.1 and l_max < 1e-3 * maxf(l_int_max, 1.0) \
		and v.omega.length() < 1e-6 and lw_int > 1.0 and lw_max < 1e-3 * lw_int and w.omega.length() < 1e-6 and tourne_v > 0.01 and tourne_v < 3.0
	_resultat(ok, "Pièces mobiles : la tuyère et les ailes emmènent leur masse",
		"Centre de gravité exact au départ : %s. Vol vertical : tuyère de %.0f kg, centre de gravité déplacé de %.1f mm, revenu : %s. Ailes repliées dans le vide : moment cinétique des ailes %.1f N·m·s au plus, total gardé à %s près, rotation finale %s rad/s (tourné de %.3f°, symétrique). Tuyère : %.1f N·m·s, total à %s près, le vaisseau a tourné de %.3f° puis s'est arrêté (%s rad/s)." % [
		exact, m_tuyere, d_v * 1000.0, revenu, l_int_max, String.num_scientific(l_max), String.num_scientific(v.omega.length()), tourne, lw_int,
		String.num_scientific(lw_max), tourne_v, String.num_scientific(w.omega.length())])



# =====================================================================
# TESTS : LA VIE À BORD (atelier, étape 8 : pression de la cabine, oxygène, fuites)
# =====================================================================
func _tests_vie_a_bord() -> void:
	# 1. débit d'un trou : formule des manuels pour l'air (jet à la vitesse du son) : ṁ = 0,0404·A·p/√T
	var e: Vector2 = VieABord.ecoulement(1.0, 101325.0, 293.15, VieABord.M_AIR, 0.0)
	var manuel := 0.040418 * 101325.0 / sqrt(293.15)
	# poussée dans le vide : F = (γ + 1)·p* ·A avec p* = 0,528·p (le jet sort à la vitesse du son)
	var f_manuel := 2.4 * 0.528282 * 101325.0
	# sous la vitesse du son (p2 = 0,9·p1) : Saint-Venant, calculé à la main
	var e2: Vector2 = VieABord.ecoulement(1.0, 100000.0, 293.15, VieABord.M_AIR, 90000.0)
	var rs := VieABord.R / VieABord.M_AIR
	var main := 100000.0 * sqrt(7.0 / (rs * 293.15) * (pow(0.9, 2.0 / 1.4) - pow(0.9, 2.4 / 1.4)))
	_resultat(absf(e.x / manuel - 1.0) < 0.003 and absf(e.y / f_manuel - 1.0) < 0.003 and absf(e2.x / main - 1.0) < 1e-6,
		"Vie à bord : débit et poussée d'un trou",
		"1 m² (utile) à 101,3 kPa vers le vide : %.1f kg/s (manuels : %.1f), poussée %.0f kN (%.0f) ; vers 90 kPa : %.2f kg/s (%.2f)." % [
		e.x, manuel, e.y / 1000.0, f_manuel / 1000.0, e2.x, main])

	# 2. cabine fermée dans le vide : 10 minutes sans rien changer (ni pression ni mouvement)
	var v = _nouveau(false)
	v.vx = 10.0
	for i in 600:
		v.pas(1.0)
	var vie = v.vie
	_resultat(vie != null and absf(vie.pression_cabine() - 101325.0) < 0.01 and absf(vie.ppo2_cabine() - 21200.0) < 2.0 and absf(v.vx - 10.0) < 1e-9
		and absf(v.vy) < 1e-12 and v.omega.length() < 1e-12 and vie.force == Vector3.ZERO,
		"Vie à bord : cabine fermée dans le vide",
		"10 min : cabine %.3f kPa, oxygène %.2f kPa (le régulateur remplace ce que le pilote respire), vitesse inchangée %s m/s, rotation %s." % [
		vie.pression_cabine() / 1000.0, vie.ppo2_cabine() / 1000.0, v.vx, v.omega])

	# 3. un trou de 5 cm² sur le côté droit de la verrière : le régulateur garde la pression (0,073 kg/s < 0,1),
	#    l'air qui sort pousse le vaisseau vers la gauche avec F = 1,268·p·A·0,61 ; quantité de mouvement exacte
	v = _nouveau(false)
	vie = v.vie
	var trou := {"nom": "essai", "surface": 0.0005, "centre": Vector3(0.6, 0.7, -0.3), "normale": Vector3.RIGHT}
	vie.comps[0]["trous"].append(trou)
	var impulsion := Vector3.ZERO
	for i in 1200:
		v.pas(1.0 / 120.0)
		impulsion += Basis(v.orientation) * vie.force / 120.0
	var f_th := 2.4 * 0.528282 * 101325.0 * 0.61 * 0.0005
	var dv := Vector3(v.vx, v.vy, v.vz).length()
	var tourne: bool = v.omega.length() > 1e-5
	_resultat(absf(vie.force.length() / f_th - 1.0) < 0.003 and absf(dv * v.masse / impulsion.length() - 1.0) < 0.001 and v.vx < 0.0
		and absf(vie.pression_cabine() - 101325.0) < 1.0 and tourne and absf(dv - f_th * 10.0 / v.masse) < 0.002 * dv,
		"Vie à bord : une fuite pousse le vaisseau",
		"Trou de 5 cm² : %.3f kg/s d'air perdus (le régulateur compense : cabine %.1f kPa), jet de %.2f N (calcul à la main %.2f N). Après 10 s : %.4f m/s vers la gauche (attendu %.4f), le vaisseau s'est mis à tourner (%.4f°/s) : le trou n'est pas en face du centre de gravité." % [
		vie.debit_fuite, vie.pression_cabine() / 1000.0, vie.force.length(), f_th, dv, f_th * 10.0 / v.masse, rad_to_deg(v.omega.length())])

	# 4. la verrière cède (rendue fragile pour l'essai) : la cabine se vide en quelques centièmes de seconde ;
	#    poussée totale = air perdu × 537 m/s (vitesse du son dans le jet + pression au trou : (γ+1)/γ × √(γ·R·T*))
	v = _nouveau(false)
	vie = v.vie
	for w in vie.comps[0]["parois"]:
		if String(w["nom"]) == "verrière":
			w["p_rupture"] = 50000.0
	var m_air: float = float(vie.comps[0]["m_o2"]) + float(vie.comps[0]["m_n2"])
	var t_vide := -1.0
	impulsion = Vector3.ZERO
	var message := ""
	for i in 60:
		v.pas(1.0 / 120.0)
		impulsion += Basis(v.orientation) * vie.force / 120.0
		if not vie.evenements.is_empty():
			message = String(vie.evenements[0])
		if t_vide < 0.0 and vie.pression_cabine() < 1000.0:
			t_vide = (i + 1) / 120.0
	var t_etoile := 293.15 * 2.0 / 2.4
	var u_eff := sqrt(1.4 * VieABord.R / VieABord.M_AIR * t_etoile) * 2.4 / 1.4
	var regul := VieABord.DEBIT_REGULATEUR * 0.5
	var attendu := m_air * u_eff
	_resultat(t_vide > 0.0 and t_vide < 0.05 and message.begins_with("VERRIÈRE A CÉDÉ") and v.vy < 0.0 and impulsion.y < 0.0
		and absf(impulsion.length() - attendu) < 0.02 * attendu + regul * u_eff,
		"Vie à bord : la verrière cède dans le vide",
		"« %s ». Cabine vide (sous 1 kPa) en %.3f s. L'air (%.2f kg) part vers le haut et pousse le vaisseau vers le bas : %.0f N·s (attendu %.0f, air × %.0f m/s), soit %.3f m/s." % [
		message, t_vide, m_air, impulsion.length(), attendu, u_eff, -v.vy])

	# 5. la vanne de la cabine (F4) : régulateur coupé, l'air sort sans pousser ; demi-pression en τ·ln 2
	#    (τ = air / débit) ; sous 10,6 kPa d'oxygène le temps de conscience s'écoule ; refermée, le régulateur
	#    remplit la cabine à 0,1 kg/s
	v = _nouveau(false)
	vie = v.vie
	vie.ouvrir_vanne(true)
	m_air = float(vie.comps[0]["m_o2"]) + float(vie.comps[0]["m_n2"])
	var debit0: float = VieABord.ecoulement(VieABord.CD * VieABord.SURFACE_VANNE, 101325.0, VieABord.T_CABINE, VieABord.M_AIR, 0.0).x
	var tau := m_air / debit0
	var p_demi := 0.0
	var t_hypoxie := -1.0
	var conscience_min := INF
	var pousse := false
	for i in int(120.0 * 120.0):
		v.pas(1.0 / 120.0)
		var t := (i + 1) / 120.0
		if absf(t - tau * log(2.0)) < 0.5 / 120.0:
			p_demi = vie.pression_cabine()
		if t_hypoxie < 0.0 and vie.temps_conscience < INF:
			t_hypoxie = t
		conscience_min = minf(conscience_min, vie.temps_conscience)
		pousse = pousse or vie.force != Vector3.ZERO
	var p_fin: float = vie.pression_cabine()
	var reserve_avant: float = vie.reserve_o2 + vie.reserve_n2
	vie.ouvrir_vanne(false)
	var t_rempli := -1.0
	for i in int(120.0 * 120.0):
		v.pas(1.0 / 120.0)
		if vie.pression_cabine() > 0.99 * 101325.0:
			t_rempli = (i + 1) / 120.0
			break
	_resultat(absf(p_demi / 50662.5 - 1.0) < 0.02 and t_hypoxie > 0.0 and p_fin < 2000.0 and not pousse and conscience_min < 30.0
		and t_rempli > 0.0 and absf(t_rempli - m_air / VieABord.DEBIT_REGULATEUR) < 3.0 and absf(reserve_avant - (vie.reserve_o2 + vie.reserve_n2) - m_air) < 0.05,
		"Vie à bord : vanne de la cabine et hypoxie",
		"Vanne ouverte (20 cm²) : demi-pression %.1f kPa à %.1f s (attendu 50,7 kPa à τ·ln 2), sans pousser le vaisseau ; hypoxie à %.0f s, plus que %.0f s de conscience ; 2 min : %.2f kPa. Refermée : cabine remplie en %.0f s (%.1f kg à 0,1 kg/s)." % [
		p_demi / 1000.0, tau * log(2.0), t_hypoxie, conscience_min, p_fin / 1000.0, t_rempli, m_air])

	# 6. un jour (temps accéléré, pas de 60 s) : le pilote respire 0,84 kg d'oxygène, le recycleur en rend 90 %
	v = _nouveau(false)
	vie = v.vie
	var o2_avant: float = vie.reserve_o2
	for i in 1440:
		v.pas(60.0)
	var avec: float = o2_avant - vie.reserve_o2
	vie.remettre()
	vie.recycleur = false
	for i in 1440:
		v.pas(60.0)
	var sans: float = o2_avant - vie.reserve_o2
	_resultat(absf(avec - 0.084) < 0.002 and absf(sans - 0.84) < 0.005 and absf(vie.ppo2_cabine() - 21200.0) < 50.0,
		"Vie à bord : oxygène respiré en un jour",
		"Réserve d'oxygène : %.3f kg pris avec le recycleur (attendu 0,084), %.3f kg sans (0,84) ; oxygène de la cabine %.2f kPa." % [avec, sans, vie.ppo2_cabine() / 1000.0])

	# 7. en montant dans l'air : une paroi trop faible (40 kPa) tient au sol et casse quand le dehors descend
	#    sous 61 kPa (vers 4 km sur Terre) ; le reste du vaisseau et la cabine fermée ne bougent pas au sol
	v = _nouveau(true)
	v.atmosphere = Atmosphere.new(R, 0.0)
	vie = v.vie
	vie.comps[0]["parois"][0]["p_rupture"] = 40000.0
	vie.pas(0.01, 101325.0, 288.0)
	var tient_sol: bool = vie.evenements.is_empty()
	vie.pas(0.01, 70000.0, 280.0)
	var tient_70: bool = vie.evenements.is_empty()
	vie.pas(0.01, 60000.0, 275.0)
	var casse_60: bool = vie.evenements.size() == 1
	_resultat(tient_sol and tient_70 and casse_60 and vie.surface_trous_cabine() > 7.0,
		"Vie à bord : une paroi faible cède en montant",
		"Verrière rendue faible (40 kPa) : tient au sol (%s) et à 70 kPa dehors (%s), cède à 60 kPa (%s) : trou de %.2f m²." % [
		tient_sol, tient_70, casse_60, vie.surface_trous_cabine()])



# =====================================================================
# TESTS : HELIOS-9 DANS LE JEU (étape E, 29/11/2026)
# =====================================================================
## Les programmes HEL-Lang des ordinateurs du vaisseau : moteur C++ (classe Helios9 de l'extension « lumiere »),
## table des appareils = propulseurs du vaisseau (nom de l'atelier, poussée max), stick gauche = joystick,
## propulseurs commandés par un programme hors du calcul automatique des poussées.
const DOSSIER_TEST_HELIOS := "user://tests_helios9"


func _helios_dossier(programmes: Dictionary) -> void:
	if DirAccess.dir_exists_absolute(DOSSIER_TEST_HELIOS):
		for f in DirAccess.get_files_at(DOSSIER_TEST_HELIOS):
			DirAccess.remove_absolute(DOSSIER_TEST_HELIOS.path_join(f))
	else:
		DirAccess.make_dir_recursive_absolute(DOSSIER_TEST_HELIOS)
	for nom in programmes:
		var w := FileAccess.open(DOSSIER_TEST_HELIOS.path_join(nom), FileAccess.WRITE)
		w.store_string(String(programmes[nom]))
		w.close()


func _helios_nouveau(v, programmes: Dictionary):
	_helios_dossier(programmes)
	var h = OrdinateursBord.new(v)
	h.dossier = DOSSIER_TEST_HELIOS
	return h


## Trouve un propulseur de la physique par son nom de l'atelier.
static func _propulseur(v, nom: String) -> Dictionary:
	for t in v.moteurs + v.rcs:
		if String(t["nom"]) == nom:
			return t
	return {}


func _tests_helios9() -> void:
	# 1. la partie C++ est chargée (même extension « lumiere ») et c'est bien le moteur de l'étape E
	var dispo := OrdinateursBord.disponible()
	var version: String = ClassDB.class_call_static("Helios9", "version") if dispo else "absent"
	_resultat(dispo and version == "hel-engine 0.17.0-cpp" and ClassDB.class_exists("ArbreLumiere"),
		"HELIOS-9 : moteur C++ dans l'extension « lumiere »",
		"Classe Helios9 : %s, version %s (la lumière est toujours là : %s)." % [dispo, version, ClassDB.class_exists("ArbreLumiere")])
	if not dispo:
		return

	# 2. la table des appareils = les propulseurs du vaisseau, nom de l'atelier, poussée max en N
	var v = _nouveau(false)
	var h = _helios_nouveau(v, {})
	var n_prop: int = v.moteurs.size() + v.rcs.size()
	_resultat(h.appareils.size() == n_prop and h.noms_refuses.is_empty() and float(h.nominales.get("central", 0.0)) == 200000.0
		and float(h.nominales.get("nez bas", 0.0)) == 6000.0 and String(h.appareils.get("haut gauche", "")) == "moteur_haut_gauche",
		"HELIOS-9 : les appareils de l'ordinateur de bord",
		"%d appareils sur %d propulseurs (central %.0f N, nez bas %.0f N), aucun nom refusé (%d)." % [h.appareils.size(), n_prop,
		float(h.nominales.get("central", 0.0)), float(h.nominales.get("nez bas", 0.0)), h.noms_refuses.size()])

	# 3. un appareil qui n'existe pas dans le vaisseau est une erreur (le moteur ne l'invente jamais)
	var c: Dictionary = h.moteur.check("start moteur imaginaire\n", PackedStringArray(h.appareils.keys()), true, OrdinateursBord.NOM_MACHINE)
	var msg := String(c["errors"][0]["message"]) if (c["errors"] as Array).size() > 0 else ""
	_resultat(not bool(c["ok"]) and msg.contains("moteur imaginaire") and msg.contains("nez bas"),
		"HELIOS-9 : appareil inconnu = erreur",
		"« start moteur imaginaire » : %s" % msg.left(160))

	# 4. le programme d'exemple (copié au premier lancement) : installé, lancé, il prend les 4 propulseurs du tangage
	_helios_dossier({})
	var exemple := FileAccess.get_file_as_string(OrdinateursBord.EXEMPLES.path_join("tangage.program"))
	var txt: String = h.lancer()
	h.appliquer(v)   # comme le jeu après F6
	var copie := FileAccess.file_exists(DOSSIER_TEST_HELIOS.path_join("tangage.program")) and FileAccess.file_exists(DOSSIER_TEST_HELIOS.path_join("appareils.txt"))
	var pris := PackedStringArray()
	for t in v.rcs:
		if t.get("programme", false):
			pris.append(String(t["nom"]))
	pris.sort()
	_resultat(exemple != "" and copie and h.programmes.size() == 1 and h.en_marche() and pris == PackedStringArray(["nez bas", "nez haut", "queue bas", "queue haut"]),
		"HELIOS-9 : le programme d'exemple est installé et lancé",
		"%s ; propulseurs commandés : %s." % [txt, ", ".join(pris)])

	# 5. stick à moitié vers le haut : nez bas et queue haut à la moitié de leur poussée, les deux autres éteints
	h.entrees(Vector2(0.0, 0.5), PackedStringArray())
	h.avancer(1.0 / 60.0, v)
	var nb: float = v.helios_niveaux.get("rcs_nez_bas", -1.0)
	var qh: float = v.helios_niveaux.get("rcs_queue_haut", -1.0)
	var nh: float = v.helios_niveaux.get("rcs_nez_haut", -1.0)
	var qb: float = v.helios_niveaux.get("rcs_queue_bas", -1.0)
	_resultat(absf(nb - 0.5) < 1e-9 and absf(qh - 0.5) < 1e-9 and nh == 0.0 and qb == 0.0 and h.ticks == 1,
		"HELIOS-9 : le stick gauche règle la puissance",
		"y = +500 : nez bas %.2f, queue haut %.2f, nez haut %.2f, queue bas %.2f (part de la poussée max), %d tick." % [nb, qh, nh, qb, h.ticks])

	# 6. les ticks suivent le temps du jeu : 60 par seconde, même en petits pas de physique
	for i in 119:
		h.avancer(1.0 / 120.0, v)
	_resultat(h.ticks == 60,
		"HELIOS-9 : 60 ticks par seconde de jeu",
		"1/60 s puis 119 pas de 1/120 s (1,008 s de jeu) : %d ticks." % h.ticks)

	# 7. la physique : stick à fond vers le haut, le nez se lève, par les seuls propulseurs du programme ; le
	#    calcul automatique ne les touche pas et ne compense rien (le pilote ne demande rien)
	v = _nouveau(false)
	h = _helios_nouveau(v, {"tangage.program": exemple})
	h.lancer()
	h.entrees(Vector2(0.0, 1.0), PackedStringArray())
	var t_nb := _propulseur(v, "nez bas")
	var t_qh := _propulseur(v, "queue haut")
	var couple_x: float = (t_nb["position"] - v.centre_gravite).cross(t_nb["direction"] * 6000.0).x + (t_qh["position"] - v.centre_gravite).cross(t_qh["direction"] * 6000.0).x
	for i in 120:
		v.commander(0.0, 0.0, 0.0, 0.0)
		h.avancer(1.0 / 120.0, v)
		v.pas(1.0 / 120.0)
	var w_attendu: float = couple_x / v.inertie.x * (119.0 / 120.0)   # (le 1er tick arrive au 1er pas)
	var autres_coupes := true
	for t in v.rcs:
		if not t.get("programme", false) and float(t["actuel"]) > 1e-9:
			autres_coupes = false
	_resultat(v.omega.x > 0.0 and absf(v.omega.x / w_attendu - 1.0) < 0.03 and absf(v.omega.y) < 0.01 * v.omega.x and autres_coupes,
		"HELIOS-9 : stick en haut, le nez se lève (aucune compensation)",
		"1 s : tangage %.4f rad/s (attendu %.4f : 2 × 6 kN au bout du nez et de la queue), lacet %.5f ; autres propulseurs coupés : %s." % [v.omega.x, w_attendu, v.omega.y, autres_coupes])

	# 8. stick à fond vers le bas : l'autre paire, le nez baisse
	v = _nouveau(false)
	h = _helios_nouveau(v, {"tangage.program": exemple})
	h.lancer()
	h.entrees(Vector2(0.0, -1.0), PackedStringArray())
	for i in 120:
		v.commander(0.0, 0.0, 0.0, 0.0)
		h.avancer(1.0 / 120.0, v)
		v.pas(1.0 / 120.0)
	_resultat(v.omega.x < 0.0 and absf(v.omega.x / -w_attendu - 1.0) < 0.03,
		"HELIOS-9 : stick en bas, le nez baisse",
		"1 s : tangage %.4f rad/s (attendu %.4f)." % [v.omega.x, -w_attendu])

	# 9. le pilote demande du tangage : le calcul automatique ne peut plus se servir des 4 propulseurs pris
	v = _nouveau(false)
	h = _helios_nouveau(v, {"tangage.program": exemple})
	h.lancer()
	h.entrees(Vector2.ZERO, PackedStringArray())
	h.avancer(1.0 / 60.0, v)
	v.commander(0.0, 1.0, 0.0, 0.0)
	v.pas(1.0 / 120.0)
	var pris_a_zero: bool = float(_propulseur(v, "nez bas")["actuel"]) == 0.0 and float(_propulseur(v, "queue haut")["actuel"]) == 0.0
	# STOP : ils reviennent au calcul automatique, qui s'en sert de nouveau pour lever le nez
	var arret: String = h.arreter()
	h.appliquer(v)
	v.commander(0.0, 1.0, 0.0, 0.0)
	v.pas(1.0 / 120.0)
	var rendu: bool = not _propulseur(v, "nez bas").get("programme", false) and float(_propulseur(v, "nez bas")["actuel"]) > 0.5
	_resultat(pris_a_zero and rendu and not h.actif() and v.helios_niveaux.is_empty(),
		"HELIOS-9 : pris par le programme, rendus au STOP",
		"Programme en marche, stick au centre, pilote « nez en haut » : nez bas et queue haut restent à 0 (%s). %s : nez bas à %.2f (%s)." % [
		pris_a_zero, arret, float(_propulseur(v, "nez bas")["actuel"]), rendu])

	# 10. un moteur principal : « start central » sans puissance réglée = sa poussée max ; le programme finit, le moteur
	#     reste commandé (rien ne le remet tout seul) jusqu'au STOP
	v = _nouveau(false)
	h = _helios_nouveau(v, {"moteur.program": "start central\n"})
	h.lancer()
	for i in 4:
		v.commander(0.0, 0.0, 0.0, 0.0)
		h.avancer(1.0 / 120.0, v)
		v.pas(1.0 / 120.0)
	var central := _propulseur(v, "central")
	var statut: String = h.moteur.status_name(int(h.programmes[0]["ordinateur"]))
	_resultat(statut == "fini" and float(central["consigne"]) == 1.0 and float(central["actuel"]) > 0.99 and h.actif() and not h.en_marche(),
		"HELIOS-9 : « start central » allume le moteur central",
		"Programme %s ; consigne %.2f, poussée %.0f kN ; toujours commandé : %s." % [statut, float(central["consigne"]), float(central["actuel"]) * 200.0, h.actif()])

	# 11. un programme faux n'est pas installé ; rien n'est pris au vaisseau
	v = _nouveau(false)
	h = _helios_nouveau(v, {"faux.program": "start moteur imaginaire\n"})
	txt = h.lancer()
	var aucun := true
	for t in v.moteurs + v.rcs:
		if t.get("programme", false):
			aucun = false
	_resultat(txt.contains("refusé") and aucun and not h.actif() and h.ecran.size() > 0,
		"HELIOS-9 : un programme faux est refusé",
		"%s ; écran : « %s »." % [txt, h.ecran[h.ecran.size() - 1].left(120) if h.ecran.size() > 0 else ""])

	# 12. les touches tenues : « while "c" pressed »
	v = _nouveau(false)
	h = _helios_nouveau(v, {"touche.program": "always repeat\n    while \"c\" pressed\n        start levage gauche\n    stop levage gauche\n"})
	h.lancer()
	h.entrees(Vector2.ZERO, PackedStringArray(["c"]))
	h.avancer(1.0 / 60.0, v)
	var avec_c: float = v.helios_niveaux.get("moteur_levage_gauche", -1.0)
	h.entrees(Vector2.ZERO, PackedStringArray())
	h.avancer(1.0 / 60.0, v)
	h.avancer(1.0 / 60.0, v)
	var sans_c: float = v.helios_niveaux.get("moteur_levage_gauche", -1.0)
	_resultat(avec_c == 1.0 and sans_c == 0.0,
		"HELIOS-9 : « while \"c\" pressed » suit la touche du clavier",
		"Touche C tenue : moteur de levage gauche %.0f ; lâchée : %.0f." % [avec_c, sans_c])

	# 13. la touche F6 est dans les commandes
	var cm = Commandes.new()
	_resultat(String(cm.liaisons.get("helios9", {}).get("clavier", "")) == "p:%d" % KEY_F6,
		"HELIOS-9 : touche F6",
		"Action « %s » : %s." % [Commandes.titre("helios9"), cm.resume("helios9")])

	# 14. coût : 1 s de jeu à x100 en petits pas de 1/30 s (2 ticks chacun), comme le jeu
	v = _nouveau(false)
	h = _helios_nouveau(v, {"tangage.program": exemple})
	h.lancer()
	h.entrees(Vector2(0.0, 0.7), PackedStringArray())
	# une seule fois, à F6 : la répartition automatique est recalculée sans les propulseurs pris
	var t0 := Time.get_ticks_usec()
	h.appliquer(v)
	var ms_f6 := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	for i in 25:
		h.avancer(1.0 / 30.0, v)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_resultat(h.ticks == 50 and ms < 5.0 and ms_f6 < 50.0,
		"HELIOS-9 : léger (temps x100)",
		"Une image à x100 (25 petits pas, 50 ticks) : %.2f ms dans le cloud ; une fois à F6 : %.1f ms." % [ms, ms_f6])
	_helios_dossier({})
	_test_helios_rotation_qui_s_arrete()


## Bug signalé par Gwenaël le 29/11/2026 : programme du tangage lancé (F6), il décolle, tourne, et le vaisseau
## tourne sans plus jamais s'arrêter. Les 4 propulseurs du tangage étant pris par le programme, le calcul des
## poussées équilibrait les gros moteurs en baissant UN seul moteur, ce qui faisait tourner le vaisseau en lacet.
## Ici, sans le moteur C++ (le programme ne fait que prendre les propulseurs, stick au centre) : gaz à fond 20 s,
## lacet 1 s, puis le stabilisateur seul pendant 4 s. Sans programme, même essai pour comparer.
func _test_helios_rotation_qui_s_arrete() -> void:
	var resultats := []
	for avec_programme in [false, true]:
		var v = VaisseauPhysique.new()   # (moteurs avec leur vrai temps de réponse, comme en jeu)
		if avec_programme:
			var ids := []
			for nom in ["nez bas", "nez haut", "queue bas", "queue haut"]:
				ids.append(String(_propulseur(v, nom)["id"]))
			v.piloter_par_programme(ids)
		var pas := 1.0 / 60.0
		var w_max := 0.0
		var symetrique := true
		for i in 60 * 25:
			var t := i * pas
			var o := Vector3.ZERO
			if t >= 20.0 and t < 21.0:
				o.y = 1.0
			elif t >= 21.0:
				o = v.ordres_stabilisateur(pas)
			v.commander(1.0, o.x, o.y, o.z)
			v.pas(pas)
			w_max = maxf(w_max, v.omega.length())
			if t < 20.0:
				# gaz seuls : les moteurs de gauche et de droite poussent pareil (pas de lacet)
				symetrique = symetrique and absf(float(_propulseur(v, "haut gauche")["consigne"]) - float(_propulseur(v, "haut droit")["consigne"])) < 0.01 \
					and absf(float(_propulseur(v, "bas gauche")["consigne"]) - float(_propulseur(v, "bas droit")["consigne"])) < 0.01
		resultats.append({"w": v.omega.length(), "w_max": w_max, "poussee": v.poussee_avant_max, "sym": symetrique})
	var sans: Dictionary = resultats[0]
	var avec: Dictionary = resultats[1]
	_resultat(float(avec["w"]) < 0.005 and float(sans["w"]) < 0.005 and float(avec["w_max"]) < 1.5 * float(sans["w_max"]) and avec["sym"] and sans["sym"]
		and float(avec["poussee"]) > 0.85 * float(sans["poussee"]),
		"HELIOS-9 : programme du tangage lancé, la rotation s'arrête",
		"Gaz à fond 20 s, lacet 1 s, stabilisateur 4 s. Avec le programme : rotation finale %.4f rad/s (au plus %.3f), poussée max %.0f kN, gauche = droite : %s. Sans : %.4f rad/s (au plus %.3f), %.0f kN." % [
		float(avec["w"]), float(avec["w_max"]), float(avec["poussee"]) / 1000.0, avec["sym"], float(sans["w"]), float(sans["w_max"]), float(sans["poussee"]) / 1000.0])


# =====================================================================
# TESTS : FIL « 20 i/s » (04/12/2026) — plus vite, mais le même jeu
# =====================================================================
func _tests_vitesse_images() -> void:
	# 1. Calcul des poussées repris quand les ordres ne changent pas : exactement le même résultat que le calcul refait.
	var v = _nouveau(false)
	var ecart_max := 0.0
	var repris := 0
	for ordre in [[0.6, 0.3, -0.2, 0.1], [0.6, 0.3, -0.2, 0.1], [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], [1.0, 0.0, 0.5, 0.0]]:
		var cle_avant: Array = v._cle_repartition
		v.commander(ordre[0], ordre[1], ordre[2], ordre[3])
		if v._cle_repartition == cle_avant:
			repris += 1
		var repris_niveaux: PackedFloat64Array = v._niveaux.duplicate()
		v._version_repartition += 1   # oblige à refaire le calcul
		v.commander(ordre[0], ordre[1], ordre[2], ordre[3])
		for i in repris_niveaux.size():
			ecart_max = maxf(ecart_max, absf(repris_niveaux[i] - v._niveaux[i]))
	_resultat(ecart_max == 0.0 and repris == 2, "Vitesse : calcul des poussées repris",
		"Mêmes ordres que le tick d'avant : résultat repris %d fois sur 2 attendues ; écart avec le calcul refait : %s (attendu 0)." % [repris, str(ecart_max)])

	# 2. Fusion des pièces immobiles : moins de surfaces, mêmes triangles, les pièces qui bougent ou s'allument gardées.
	var scene := Node3D.new()
	add_child(scene)
	var pilote := Node3D.new()
	scene.add_child(pilote)
	var ext: Node3D = (load("res://modeles/vaisseau/vaisseau_exterieur.glb") as PackedScene).instantiate()
	var cpt: Node3D = (load("res://modeles/vaisseau/cockpit.glb") as PackedScene).instantiate()
	pilote.add_child(ext)
	pilote.add_child(cpt)
	var o = Objets.new()
	o.convertir(ext, pilote)
	o.convertir(cpt, pilote)
	var avant := _bilan_dessin(pilote)
	var caches := []
	for n in ext.find_children("*", "Node3D", true, false):
		var e = n.get_meta("extras", {})
		if e is Dictionary and bool(e.get("cacher_en_vue_cockpit", false)):
			caches.append(n)
	var r1: Dictionary = FusionStatique.fusionner(ext, [ext.find_child("Point_droide", true, false)], caches)
	var r2: Dictionary = FusionStatique.fusionner(cpt, [], [])
	var apres := _bilan_dessin(pilote)
	# ce que le jeu fait bouger ou allumer est toujours là
	var gardes := ["Charniere_haut_droit", "Train_avant", "Roue_avant", "Pivot_tuyere_centrale", "Moteur_levage_droit",
		"Lueur_moteur_central", "Panache_moteur_central", "Fuselage", "Verriere", "Cockpit_verriere", "Ecran_centre",
		"Levier_gaz", "Manche", "Voyant_train", "Bouton_pause"]
	var manquent := PackedStringArray()
	for nom in gardes:
		if pilote.find_child(nom, true, false) == null:
			manquent.append(nom)
	var c = Cockpit.new(cpt)
	var commandes_ok: bool = c.levier_gaz != null and c.manche != null and c.voyants.size() >= 12 and c.cliquables.size() >= 15
	var boite_ok: bool = avant["boite"].position.distance_to(apres["boite"].position) < 0.001 and avant["boite"].size.distance_to(apres["boite"].size) < 0.001
	var ok: bool = apres["surfaces"] <= avant["surfaces"] * 0.75 and apres["triangles"] == avant["triangles"] and boite_ok \
		and manquent.is_empty() and commandes_ok and int(r1["avant"]) + int(r2["avant"]) == avant["surfaces"]
	_resultat(ok, "Vitesse : fusion des pièces immobiles",
		"Surfaces dessinées : %d → %d ; triangles : %d → %d (identiques) ; boîte du vaisseau inchangée : %s ; pièces qui bougent ou s'allument gardées : %s ; leviers, voyants et boutons du cockpit retrouvés : %s." % [
			avant["surfaces"], apres["surfaces"], avant["triangles"], apres["triangles"], "oui" if boite_ok else "NON",
			"oui" if manquent.is_empty() else "NON (" + ", ".join(manquent) + ")", "oui" if commandes_ok else "NON"])
	scene.queue_free()

	# 3. Profondeur calculée aux coins des triangles : plus aucun pixel du vaisseau, du cockpit ou de la
	#    verrière n'écrit lui-même sa profondeur (la carte graphique peut sauter les pixels cachés).
	var sans_depth := true
	var avec_coins := true
	for f in ["res://scripts/lumiere/objet_commun.gdshaderinc", "res://scripts/lumiere/vitre.gdshader"]:
		var code := FileAccess.get_file_as_string(f)
		if code.contains("DEPTH ="):
			sans_depth = false
		if not code.contains("profondeur_log_clip("):
			avec_coins = false
	_resultat(sans_depth and avec_coins, "Vitesse : profondeur aux coins des triangles",
		"Vaisseau, cockpit et verrière : profondeur écrite par pixel : %s (attendu non) ; donnée aux coins : %s." % [
			"non" if sans_depth else "OUI", "oui" if avec_coins else "NON"])

	# 4. Rotation lissée à l'écran : entre les deux derniers pas de physique, sans toucher à la physique.
	var j = Jeu.new()
	j.vaisseau = _nouveau(false)
	var q0 := Quaternion(Vector3.UP, 0.0)
	var q1 := Quaternion(Vector3.UP, deg_to_rad(2.0))
	j._orientation_avant = q0
	j.vaisseau.orientation = q1
	var a_debut: float = rad_to_deg(j.orientation_affichee(0.0).get_angle())
	var a_milieu: float = rad_to_deg(j.orientation_affichee(0.5).get_angle())
	var a_fin: float = rad_to_deg(j.orientation_affichee(1.0).get_angle())
	j._orientation_avant = Quaternion(Vector3.RIGHT, PI)   # grand saut (recommencer) : pas de lissage
	var saut_ok: bool = j.orientation_affichee(0.5).is_equal_approx(q1)
	j.lissage = false
	j._orientation_avant = q0
	var sans_ok: bool = j.orientation_affichee(0.5).is_equal_approx(q1)
	var ok4: bool = absf(a_debut) < 1e-4 and absf(a_milieu - 1.0) < 1e-3 and absf(a_fin - 2.0) < 1e-3 and saut_ok and sans_ok \
		and j.vaisseau.orientation == q1
	_resultat(ok4, "Vitesse : rotation lissée à l'écran",
		"Le vaisseau a tourné de 2° pendant le dernier pas : à l'écran %.2f° au début du pas, %.2f° au milieu, %.2f° à la fin ; grand saut affiché tel quel : %s ; --sans-lissage : %s ; physique inchangée." % [
			a_debut, a_milieu, a_fin, "oui" if saut_ok else "NON", "oui" if sans_ok else "NON"])
	j.free()

	# 5. Près du sol : une seule zone d'ombre (50 m en cockpit, 80 m dehors) ; `--ombre-2-zones` : l'ancien réglage.
	var sc := Node3D.new()
	add_child(sc)
	var cam5 := Camera3D.new()
	sc.add_child(cam5)
	var l = LumiereJeu.new()
	sc.add_child(l)
	l.preparer(cam5, R, GM)
	l._ombre_sol = true
	var res := []
	for reglage in [[true, false], [false, false], [true, true]]:
		l.vue_interieure = reglage[0]
		l.ombre_2_zones = reglage[1]
		l._zones_ombre = -1.0
		l._regler_zones_ombre()
		res.append([l.lumiere_soleil.directional_shadow_mode, l.lumiere_soleil.directional_shadow_max_distance])
	var O := DirectionalLight3D.SHADOW_ORTHOGONAL
	var ok5: bool = res[0] == [O, 50.0] and res[1] == [O, 80.0] and res[2] == [DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, 200.0]
	_resultat(ok5, "Vitesse : une seule zone d'ombre près du sol",
		"Près du sol : cockpit %s sur %.0f m, dehors %s sur %.0f m ; avec --ombre-2-zones : %s sur %.0f m (avant)." % [
			"1 zone" if res[0][0] == O else "2 zones", res[0][1], "1 zone" if res[1][0] == O else "2 zones", res[1][1],
			"1 zone" if res[2][0] == O else "2 zones", res[2][1]])
	sc.queue_free()


func _bilan_dessin(racine: Node3D) -> Dictionary:
	var surfaces := 0
	var triangles := 0
	var boite := AABB()
	var premier := true
	for n in racine.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.is_queued_for_deletion():
			continue
		surfaces += mi.mesh.get_surface_count()
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var ix = a[Mesh.ARRAY_INDEX]
			triangles += ((ix as PackedInt32Array).size() if ix != null and (ix as PackedInt32Array).size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		var b: AABB = racine.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		boite = b if premier else boite.merge(b)
		premier = false
	return {"surfaces": surfaces, "triangles": triangles, "boite": boite}


# =====================================================================
# TESTS : LE SOL VU DE PRÈS (11/12/2026 : on voyait sous le sol, les roues s'enfonçaient)
# =====================================================================
func _tests_sol_vu_de_pres() -> void:
	# a. vue de dehors : la caméra tournée vers le bas ne passe plus sous le sol
	var v = _nouveau(true)
	v.py = R + 1.6
	var pire := INF
	var regarde := true
	for i in 12:
		var b := Basis.from_euler(Vector3(deg_to_rad(-90.0 + 11.0 * i), deg_to_rad(30.0 * i), 0.0))
		var pos := Jeu.remonter_camera(v, b * Vector3(0, 0, Jeu.VUE_EXT_DISTANCE), Jeu.CAMERA_HAUTEUR_MIN)
		var monde: Vector3 = Basis(v.orientation) * pos
		pire = minf(pire, Vector3(v.px + monde.x, v.py + monde.y, v.pz + monde.z).length() - R)
		regarde = regarde and pos.length() > 1.0
	_resultat(pire >= Jeu.CAMERA_HAUTEUR_MIN - 0.01 and regarde, "Caméra de dehors au-dessus du sol",
		"12 directions autour du vaisseau posé (de dessus à dessous) : la caméra la plus basse est à %.3f m du sol (au moins %.1f m attendu ; avant : jusqu'à 25 m dessous)." % [pire, Jeu.CAMERA_HAUTEUR_MIN])

	# b. le sol dessiné sous le vaisseau a presque tous les détails du sol de la physique (zone fine)
	if not ClassDB.class_exists("ArbreLumiere") or not ClassDB.class_has_method("ArbreLumiere", "regler_zone_fine"):
		_resultat(false, "Sol dessiné fin sous le vaisseau", "partie C++ absente ou ancienne (pas de regler_zone_fine)")
		return
	var ecarts := []
	var niveaux := []
	var rt := 6371000.0
	for avec_zone in [false, true]:
		var a = ClassDB.instantiate("ArbreLumiere")
		a.configurer(rt, 1, 1024)
		var dir := Vector3(0.3, 0.9, 0.2).normalized()
		var h: float = a.hauteur_sol(PackedFloat64Array([dir.x, dir.y, dir.z]))
		# (64 bits : un Vector3 à 6 371 km ne voit pas 50 cm, on garde les nombres à part)
		var sol := PackedFloat64Array([dir.x * (rt + h), dir.y * (rt + h), dir.z * (rt + h)])
		var vers := (Vector3(1, 0, 0) - dir * dir.x).normalized()
		# caméra de la vue de dehors : 24 m derrière, 5 m au-dessus, elle regarde le vaisseau
		var dc := dir * 5.0 - vers * 24.0
		var cam := PackedFloat64Array([sol[0] + dc.x, sol[1] + dc.y, sol[2] + dc.z])
		var devant := (-dc).normalized()
		var droite := devant.cross(dir).normalized()
		var haut := droite.cross(devant)
		var axes := PackedFloat32Array([devant.x, devant.y, devant.z, droite.x, droite.y, droite.z, haut.x, haut.y, haut.z])
		if avec_zone:
			a.regler_zone_fine(sol, 6.0, 1.7)
		for k in 30:
			a.choisir(cam, axes, 0.7, 0.4, 720.0, float(k))
			a.eclairer(96, 50.0)
		var d := _sol_dessine(a, sol, dir)
		ecarts.append(absf(d[0] - h))
		niveaux.append(d[1])
	_resultat(ecarts[1] < 0.03 and niveaux[1] >= 22, "Sol dessiné fin sous le vaisseau",
		"Terre, vue de dehors à 24 m : sol dessiné sous les roues à %.3f m du vrai sol (morceaux de niveau %d) avec la zone fine, %.3f m sans (niveau %d). Attendu : moins de 3 cm." % [ecarts[1], niveaux[1], ecarts[0], niveaux[0]])


## Hauteur du sol DESSINÉ sous le point « sol » (64 bits, direction dir) : [hauteur au-dessus du rayon, niveau du morceau].
func _sol_dessine(a, sol: PackedFloat64Array, dir: Vector3) -> Array:
	var rayon: float = a.get_rayon()
	for adr in a.morceaux_affiches():
		var cs: PackedFloat64Array = a.coins_morceau(adr)
		var coin := func(i: int) -> Vector3: return Vector3(cs[i * 3] - sol[0], cs[i * 3 + 1] - sol[1], cs[i * 3 + 2] - sol[2])
		if is_nan(_rayon_triangle(dir, coin.call(0), coin.call(8), coin.call(44))):
			continue
		for b in 8:
			for c in 8 - b:
				var tris := [[_coin45(c, b), _coin45(c + 1, b), _coin45(c, b + 1)]]
				if c + b < 7:
					tris.append([_coin45(c + 1, b), _coin45(c + 1, b + 1), _coin45(c, b + 1)])
				for tr in tris:
					var t := _rayon_triangle(dir, coin.call(tr[0]), coin.call(tr[1]), coin.call(tr[2]))
					if not is_nan(t):
						return [sqrt(sol[0] * sol[0] + sol[1] * sol[1] + sol[2] * sol[2]) + t - rayon, a.niveau_de(adr)]
	return [INF, -1]


static func _coin45(c: int, b: int) -> int:
	return b * 9 - b * (b - 1) / 2 + c


## Où la droite (origine, direction d) coupe le triangle abc (distance le long de d), NAN si elle le manque.
static func _rayon_triangle(d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b - a
	var e2 := c - a
	var p := d.cross(e2)
	var det := e1.dot(p)
	if absf(det) < 1e-12:
		return NAN
	var t0 := -a
	var u := t0.dot(p) / det
	if u < -1e-6 or u > 1.0 + 1e-6:
		return NAN
	var q := t0.cross(e1)
	var w := d.dot(q) / det
	if w < -1e-6 or u + w > 1.0 + 1e-6:
		return NAN
	return e2.dot(q) / det


# =====================================================================
# TESTS : DÉCOLLER (12/12/2026)
# =====================================================================
## Gwenaël (12/12) : à plat, le chasseur finissait la piste sans lever le nez, puis tournait sans qu'on puisse le
## redresser ; à la verticale, il piquait du nez, se retournait et s'écrasait ; et 1 image par seconde au sol.

## Effet des propulseurs pour ces ordres, sans attendre leur temps de réponse : [force, couple, niveaux].
func _effet_ordres(v, gaz: float, ordre: Vector3) -> Array:
	v._cle_repartition = []
	v.commander(gaz, ordre.x, ordre.y, ordre.z)
	for m in v.moteurs:
		m["actuel"] = m["consigne"]
	var e: Array = v.effet_propulseurs()
	return [e[0], e[1], v._niveaux.duplicate()]


## Assiette (degrés, nez au-dessus de l'horizon) et inclinaison sur le côté du vaisseau, au-dessus du sol.
func _assiette(v) -> Vector2:
	var b := Basis(v.orientation)
	var haut := Vector3(v.px, v.py, v.pz).normalized()
	return Vector2(rad_to_deg(asin(clampf((b * Vector3(0, 0, -1)).dot(haut), -1.0, 1.0))),
		rad_to_deg(asin(clampf((b * Vector3(1, 0, 0)).dot(haut), -1.0, 1.0))))


## Une image de pilotage avec le stabilisateur, comme dans jeu.gd : manche « pilote », gaz, puis un pas.
func _image_stab(v, stab, gaz: float, pilote: Vector3) -> void:
	var o: Vector3 = stab.ordres(v, pilote, 1.0 / 120.0)
	if pilote.y == 0.0 and v.au_sol:
		v.braquage_consigne = clampf(o.y, -1.0, 1.0)
	v.commander(gaz, o.x, o.y, o.z)
	v.pas(1.0 / 120.0)


func _tests_decollage() -> void:
	# D-1. Les gros moteurs aident à tourner quand les petits propulseurs ne suffisent pas (ordre > 1) :
	#      ailes ouvertes à mi-gaz, ils poussent plus ou moins fort les uns que les autres, sans perdre la poussée.
	#      Plein gaz ailes repliées (ils sont tous à la même hauteur : ils ne peuvent pas lever le nez), la poussée
	#      reste (avant : une toute petite rotation demandée coupait tous les moteurs). Chaque moteur n'est que dans
	#      une seule paire (avant : deux paires partageaient un moteur et le calcul se trompait).
	var v = _nouveau(false)
	v.regler_commande("ailes", 1.0)
	v.placer_pieces_mobiles()
	v._preparer_repartition()
	v._calculer_poussee_max()
	var dir_p: Vector3 = v.direction_poussee()
	var e1: Array = _effet_ordres(v, 0.5, Vector3(3.0, 0.0, 0.0))
	var f1: Vector3 = e1[0]
	var c1: Vector3 = e1[1]
	var pousse1: float = f1.dot(dir_p)
	var cote1: float = (f1 - dir_p * pousse1).length()
	var e1b: Array = _effet_ordres(v, 0.5, Vector3(0.0, -3.0, 0.0))
	var c1b: Vector3 = e1b[1]
	var w = _nouveau(false)
	_replier_ailes(w)
	w._preparer_repartition()
	w._calculer_poussee_max()
	var e2: Array = _effet_ordres(w, 1.0, Vector3(-3.1, 0.0, 0.0))
	var pousse2: float = (e2[0] as Vector3).dot(w.direction_poussee())
	var vus := {}
	var uniques := true
	for g in w._groupes:
		for i in g:
			uniques = uniques and not vus.has(i)
			vus[i] = true
	var ok1: bool = c1.x > 2.5 * v.couple_max.x and pousse1 > 0.9 * 0.5 * v.poussee_avant_max and cote1 < 0.02 * pousse1 \
		and c1b.y < -2.5 * v.couple_max.y and pousse2 > 0.99 * w.poussee_avant_max and uniques
	_resultat(ok1, "Décollage : les gros moteurs aident à tourner",
		"Ailes ouvertes, mi-gaz : tangage ×3 → %.0f kN·m (petits propulseurs seuls : %.0f), poussée %.0f kN sur %.0f demandés, %.1f kN de côté ; lacet ×3 → %.0f kN·m. Plein gaz ailes repliées, ordre −3,1 : poussée %.1f %% (avant : presque 0). Chaque moteur dans une seule paire : %s." % [
			c1.x / 1000.0, v.couple_max.x / 1000.0, pousse1 / 1000.0, 0.5 * v.poussee_avant_max / 1000.0, cote1 / 1000.0,
			c1b.y / 1000.0, 100.0 * pousse2 / w.poussee_avant_max, "oui" if uniques else "NON"])

	# D-2. Les moteurs de levage seuls (sans tourner la tuyère) lèvent le nez : ailes repliées, il faut ~81 kN·m pour
	#      soulever la roue avant ; les petits propulseurs n'en donnent que 55. Les deux moteurs poussent autant
	#      (le vaisseau ne penche pas) et les gaz poussent toujours vers l'avant.
	var u = _nouveau(false)
	_replier_ailes(u)
	u.sortir_levage(true)
	for i in 3 * 120:
		u.commander(0.0, 0.0, 0.0, 0.0)
		u.pas(1.0 / 120.0)
	u._preparer_repartition()
	u._calculer_poussee_max()
	var e3: Array = _effet_ordres(u, 1.0, Vector3(3.1, 0.0, 0.0))
	var c3: Vector3 = e3[1]
	var n3: PackedFloat64Array = e3[2]
	var pousse3: float = (e3[0] as Vector3).dot(u.direction_poussee())
	var ok2: bool = u.levage_seul() and absf(u.vertical - u.phase_levage()) < 1e-6 and c3.x > 81000.0 \
		and n3[5] > 0.1 and absf(n3[5] - n3[6]) < 0.02 and absf(c3.z) < 0.05 * c3.x and pousse3 > 0.95 * u.poussee_avant_max \
		and u.direction_poussee().z < -0.99
	_resultat(ok2, "Décollage : les moteurs de levage lèvent le nez",
		"Sortis seuls (commande vol vertical à %.2f, tuyère droite) : tangage ×3,1 → %.0f kN·m (il en faut ~81 pour lever la roue avant), moteurs de levage à %.0f %% et %.0f %%, roulis %.1f kN·m, poussée vers l'avant %.0f %%." % [
			u.vertical, c3.x / 1000.0, n3[5] * 100.0, n3[6] * 100.0, c3.z / 1000.0, 100.0 * pousse3 / u.poussee_avant_max])

	# D-3. Décoller à plat (ailes repliées, train sorti, 30 % de gaz), stabilisateur allumé : à 60 m/s on tire le
	#      manche. Le nez ne se lève pas tout seul : il sort les moteurs de levage, le nez monte, le vaisseau décolle.
	#      Manche lâché à 20° : il garde l'assiette (l'air ne la fait plus tourner).
	var p = _pose_a_plat()
	p.atmosphere = Atmosphere.new(R, 0.0)
	p.reactivite_moteurs = 0.3
	var stab = Stabilisateur.new()
	var phase := 0
	var levage_vu := false
	var decolle_v := 0.0
	var lache := 0.0
	var ecart_max := 0.0
	var roulis_max := 0.0
	var gaz := 0.0
	for i in 40 * 120:
		gaz = minf(0.3, gaz + 0.5 / 120.0)
		var vs: float = p.vitesse_par_rapport_au_sol().length()
		var a := _assiette(p)
		var manche := 0.0
		if phase == 0 and vs >= 60.0:
			phase = 1
		if phase == 1:
			manche = 1.0
			if a.x >= 10.0:
				phase = 2
		elif phase == 2 and not p.au_sol and p.altitude() > 30.0:
			phase = 3
		if phase == 3:
			manche = 1.0
			if a.x >= 20.0:
				phase = 4
				lache = 0.0
		_image_stab(p, stab, gaz, Vector3(manche, 0.0, 0.0))
		levage_vu = levage_vu or stab.levage
		if decolle_v == 0.0 and not p.au_sol and p.altitude() > 5.0:
			decolle_v = vs
		if phase == 4:
			lache += 1.0 / 120.0
			if lache > 1.5:   # (le temps de freiner la rotation)
				ecart_max = maxf(ecart_max, absf(_assiette(p).x - 20.0))
			roulis_max = maxf(roulis_max, absf(_assiette(p).y))
			if lache > 8.0:
				break
		if p.ecrase:
			break
	var ok3: bool = levage_vu and phase == 4 and lache > 8.0 and not p.ecrase and decolle_v > 0.0 and ecart_max < 5.0 \
		and roulis_max < 2.0 and p.altitude() > 100.0 and _valide(p)
	_resultat(ok3, "Décollage à plat avec le stabilisateur",
		"Ailes repliées, 30 %% de gaz, manche tiré à 60 m/s : moteurs de levage sortis par le stabilisateur : %s ; décollé à %.0f m/s. Manche lâché à 20° : assiette tenue à %.1f° près pendant 6,5 s, penché d'au plus %.1f°, à %.0f m d'altitude. Écrasé : %s." % [
			"oui" if levage_vu else "NON", decolle_v, ecart_max, roulis_max, p.altitude(), "OUI" if p.ecrase else "non"])

	# D-4. Vol vertical (F) puis plein gaz, stabilisateur allumé, sans toucher au manche : il monte à plat (avant :
	#      l'air qui arrive par le dessus faisait piquer le nez, puis le vaisseau se retournait et s'écrasait).
	var q = _pose_a_plat()
	q.atmosphere = Atmosphere.new(R, 0.0)
	q.reactivite_moteurs = 0.3
	var stab2 = Stabilisateur.new()
	q.passer_vol_vertical(true)
	for i in int(4.5 * 120):
		_image_stab(q, stab2, 0.0, Vector3.ZERO)
	gaz = 0.0
	var pire := Vector2.ZERO
	for i in 20 * 120:
		gaz = minf(1.0, gaz + 0.5 / 120.0)
		_image_stab(q, stab2, gaz, Vector3.ZERO)
		var a := _assiette(q)
		pire = Vector2(maxf(pire.x, absf(a.x)), maxf(pire.y, absf(a.y)))
		if q.ecrase:
			break
	var ok4: bool = not q.ecrase and q.altitude() > 300.0 and pire.x < 5.0 and pire.y < 3.0 and _valide(q)
	_resultat(ok4, "Vol vertical avec le stabilisateur",
		"Plein gaz en vol vertical, 20 s sans toucher au manche : %.0f m d'altitude, à %.0f m/s vers le haut ; nez au plus à %.1f° de l'horizon (5° au plus ; avant : il piquait du nez et se retournait), penché d'au plus %.1f°. Écrasé : %s." % [
			q.altitude(), q.vitesse_verticale(), pire.x, pire.y, "OUI" if q.ecrase else "non"])

	# D-5. La piste : le sol dessiné est exactement le sol de la physique (sans zone fine : elle ne se calcule plus sur
	#      la piste, c'était ce qui faisait tomber à 1 image par seconde au sol). Ailleurs, rien ne change.
	if not ClassDB.class_exists("ArbreLumiere") or not ClassDB.class_has_method("ArbreLumiere", "lieu_piste"):
		_resultat(false, "Piste : sol dessiné = sol de la physique", "partie C++ absente ou ancienne (pas de lieu_piste)")
		return
	var rt := 6371000.0
	var pire_piste := 0.0
	var details := PackedStringArray()
	for s in [60.0, 1000.0]:
		var arbre = ClassDB.instantiate("ArbreLumiere")
		arbre.configurer(rt, 7, 1024)
		Piste.tracer(arbre)
		var dir: Vector3 = Piste.direction(s, 0.0, rt)
		var h: float = arbre.hauteur_sol(PackedFloat64Array([dir.x, dir.y, dir.z]))
		var sol := PackedFloat64Array([dir.x * (rt + h), dir.y * (rt + h), dir.z * (rt + h)])
		var c := Piste.CENTRE.normalized()
		var ax := (Piste.AXE - c * Piste.AXE.dot(c)).normalized()
		var vers := (ax - dir * ax.dot(dir)).normalized()
		var dc := dir * 5.0 - vers * 24.0   # vue de dehors
		var cam := PackedFloat64Array([sol[0] + dc.x, sol[1] + dc.y, sol[2] + dc.z])
		var devant := (-dc).normalized()
		var droite := devant.cross(dir).normalized()
		var haut := droite.cross(devant)
		var axes := PackedFloat32Array([devant.x, devant.y, devant.z, droite.x, droite.y, droite.z, haut.x, haut.y, haut.z])
		for k in 30:
			arbre.choisir(cam, axes, 0.7 * 16.0 / 9.0, 0.7, 720.0, float(k))
			arbre.eclairer(96, 50.0)
		var d := _sol_dessine(arbre, sol, dir)
		pire_piste = maxf(pire_piste, absf(float(d[0]) - h))
		details.append("à %.0f m : %.1f mm" % [s, absf(float(d[0]) - h) * 1000.0])
	var arbre2 = ClassDB.instantiate("ArbreLumiere")
	arbre2.configurer(rt, 7, 1024)
	Piste.tracer(arbre2)
	var d_piste: Vector3 = Piste.direction(500.0, 0.0, rt) * rt
	var d_loin: Vector3 = Piste.direction(5000.0, 0.0, rt) * rt
	var sur: bool = Jeu.sur_la_piste(arbre2, d_piste, 10.0)
	var pas_loin: bool = not Jeu.sur_la_piste(arbre2, d_loin, 10.0)
	_resultat(pire_piste < 0.005 and sur and pas_loin, "Piste : sol dessiné = sol de la physique",
		"Écart entre le sol dessiné et celui des roues sur la piste, vue de dehors, sans zone fine : %s (attendu moins de 5 mm). Sur la piste : %s ; à 5 km : %s." % [
			", ".join(details), "reconnue" if sur else "NON reconnue", "hors piste" if pas_loin else "PRISE POUR LA PISTE"])
