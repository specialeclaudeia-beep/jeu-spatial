extends Node
## Tests de la GALAXIE (fil « Créer la galaxie du jeu », 04/12/2026) : scripts/galaxie/.
## Ligne de commande :
##   Godot_console.exe --headless --path . res://scenes/tests_galaxie.tscn

const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const CarteGalaxie = preload("res://scripts/galaxie/carte_galaxie.gd")
const Partie = preload("res://scripts/partie.gd")
const Reperes = preload("res://scripts/physique/reperes.gd")
const CielGalaxie = preload("res://scripts/galaxie/ciel_galaxie.gd")
const Planetes = preload("res://scripts/galaxie/planetes.gd")
const CarteSysteme = preload("res://scripts/galaxie/carte_systeme.gd")
const Asteroides = preload("res://scripts/galaxie/asteroides.gd")
const Anneaux = preload("res://scripts/galaxie/anneaux.gd")
const AnneauxDessin = preload("res://scripts/anneaux/anneaux_dessin.gd")
const Etoiles = preload("res://scripts/lumiere/etoiles.gd")
const AirPlanete = preload("res://scripts/physique/air_planete.gd")
const Atmosphere = preload("res://scripts/physique/atmosphere.gd")

var reussis := 0
var rates := 0


func _ready() -> void:
	_tests_modele()
	_tests_etoiles()
	_tests_mouvement()
	_tests_inventees()
	await _tests_choix_et_carte()
	_tests_systemes()
	_tests_planetes()
	_tests_lunes()
	await _tests_saut_en_jeu()
	await _tests_carte_systeme()
	_tests_air_planetes()
	_tests_banquise()
	_tests_climat()
	await _tests_aller_planete()
	_tests_asteroides()
	await _tests_aller_asteroide()
	_tests_anneaux()
	await _tests_aller_anneaux()
	_tests_ciel()
	await _tests_ciel_en_jeu()
	print("=== Galaxie : %d / %d réussis ===" % [reussis, reussis + rates])
	get_tree().quit(0 if rates == 0 else 1)


func _resultat(ok: bool, nom: String, detail: String) -> void:
	if ok:
		reussis += 1
		print("[OK] %s : %s" % [nom, detail])
	else:
		rates += 1
		print("[ÉCHEC] %s : %s" % [nom, detail])


static func _dist(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return sqrt((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2)


func _tests_modele() -> void:
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var res: Dictionary = g.resume()
	print(res)
	var vc: float = g.vitesse_circulaire(8178.0)
	_resultat(absf(vc - 233.0) < 3.0, "Rotation au Soleil", "%.1f km/s (mesuré : 233 ± 3)" % vc)
	var tour: float = res["tour_millions_ans"]
	_resultat(tour > 200.0 and tour < 240.0, "Année galactique", "%.0f millions d'années (≈ 220)" % tour)
	var v20: float = g.vitesse_circulaire(20000.0)
	_resultat(v20 > 180.0 and v20 < 240.0, "Courbe de rotation plate", "%.0f km/s à 20 kpc (matière noire)" % v20)
	var m200: float = res["masse_200kpc"]
	_resultat(m200 > 5e11 and m200 < 2.5e12, "Masse totale", "%s masses solaires dans 200 kpc (≈ 1e12)" % String.num_scientific(m200))
	var n: float = res["etoiles"]
	_resultat(n > 5e10 and n < 4e11, "Nombre d'étoiles", "%.1f milliards (100 à 400)" % (n / 1e9))
	var d: float = g.densite(g.maison)
	_resultat(absf(d - 0.1) < 0.005, "Densité au Soleil", "%.4f étoile/pc³ (≈ 0,1)" % d)
	var dc: float = g.densite(PackedFloat64Array([0.0, 0.0, 50.0]))
	_resultat(dc > 50.0 * d, "Plus dense au centre", "%.1f étoiles/pc³ à 50 pc du centre" % dc)
	var a: PackedFloat64Array = g.acceleration(g.maison)
	var al := sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
	_resultat(al > 1.5e-10 and al < 3e-10 and a[0] > 0.0, "Attraction vers le centre", "%s m/s² vers +X" % String.num_scientific(al))
	# le ciel : la direction du centre de la galaxie (catalogue) pointe vers l'origine de G
	var c := Galaxie.Etoiles.centre_galaxie()
	var vg: PackedFloat64Array = g.ciel_vers_g(PackedFloat64Array([c.x, c.y, c.z]))
	_resultat(vg[0] > 0.9999, "Repère du ciel", "le centre de la galaxie vu du ciel → (%.5f, %.5f, %.5f)" % [vg[0], vg[1], vg[2]])
	var aller: PackedFloat64Array = g.vers_maison_m(PackedFloat64Array([-8000.0, 100.0, 0.0]))
	var retour: PackedFloat64Array = g.depuis_maison_m(aller)
	_resultat(_dist(retour, PackedFloat64Array([-8000.0, 100.0, 0.0])) < 1e-6, "Aller-retour ciel ↔ galaxie", "écart %s pc" % str(_dist(retour, PackedFloat64Array([-8000.0, 100.0, 0.0]))))
	var h := Galaxie._melange([1, 2, 3, -7])
	_resultat(h == Galaxie._melange([1, 2, 3, -7]) and h > 0, "Hasard reproductible", "mélange(1,2,3,−7) = %d" % h)


func _tests_etoiles() -> void:
	var g1 = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var g2 = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var a: Array = g1.etoiles_cube(-810, 3, 0)
	var b: Array = g2.etoiles_cube(-810, 3, 0)
	var pareil := a.size() == b.size() and a.size() > 20
	for i in mini(a.size(), b.size()):
		if a[i]["id"] != b[i]["id"] or a[i]["masse"] != b[i]["masse"] or _dist(a[i]["p"], b[i]["p"]) > 0.0 or a[i]["nom"] != b[i]["nom"]:
			pareil = false
	_resultat(pareil, "Même graine = mêmes étoiles", "%d étoiles identiques dans un cube de 10 pc" % a.size())
	var lourdes: Array = g2.etoiles_cube(-810, 3, 0, 1.0)
	var g3 = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var lourdes_seules: Array = g3.etoiles_cube(-810, 3, 0, 1.0)
	var ids := {}
	for e in a:
		ids[e["id"]] = e["masse"]
	var inclus := lourdes_seules.size() == lourdes.size()
	for e in lourdes_seules:
		if not ids.has(e["id"]) or ids[e["id"]] != e["masse"]:
			inclus = false
	_resultat(inclus, "Les grosses étoiles seules = les mêmes", "%d étoiles ≥ 1 masse solaire, fabriquées seules ou avec tout le cube" % lourdes_seules.size())
	# nombre d'étoiles dans une boule de 20 pc à 100 pc du Soleil (loin du catalogue de Yale)
	var c := PackedFloat64Array([g1.maison[0], g1.maison[1] + 100.0, g1.maison[2]])
	var t0 := Time.get_ticks_msec()
	var liste: Array = g1.etoiles_autour(c, 20.0)
	var ms := Time.get_ticks_msec() - t0
	var attendu: float = g1.densite(c) * 4.0 / 3.0 * PI * 8000.0
	_resultat(absf(liste.size() - attendu) < 0.12 * attendu, "Nombre d'étoiles fabriquées",
		"%d dans 20 pc (attendu ≈ %.0f, moins les visibles à l'œil nu), %d ms" % [liste.size(), attendu, ms])
	var types := {}
	var naines_rouges := 0
	for e in liste:
		types[e["type"]] = types.get(e["type"], 0) + 1
		if e["type"] == "naine rouge":
			naines_rouges += 1
	print(types)
	_resultat(naines_rouges > 0.6 * liste.size(), "Surtout des naines rouges", "%d sur %d (≈ 75 %% dans la réalité)" % [naines_rouges, liste.size()])
	var doubles := 0
	for e in liste:
		if e.has("compagnon"):
			doubles += 1
	_resultat(doubles > 0.2 * liste.size() and doubles < 0.5 * liste.size(), "Étoiles doubles", "%d sur %d" % [doubles, liste.size()])
	# autour du Soleil : pas d'étoile inventée à moins de 4,3 al, ni visible à l'œil nu (Yale s'en charge)
	var pres: Array = g1.etoiles_autour(g1.maison, 15.0)
	var trop_pres := 0
	var trop_brillante := 0
	for e in pres:
		if e.get("reelle", false):
			continue
		var d := _dist(e["p"], g1.maison)
		if d < Galaxie.VIDE_AUTOUR_DU_SOLEIL:
			trop_pres += 1
		if float(e["magnitude_absolue"]) + 5.0 * log(d / 10.0) / log(10.0) <= 7.0 or (d < 25.0 and float(e["magnitude_absolue"]) <= 13.0):
			trop_brillante += 1
	_resultat(trop_pres == 0 and trop_brillante == 0 and pres.size() > 500, "Le vrai ciel près du Soleil",
		"%d étoiles dans 15 pc, aucune inventée à moins de 4,3 al, ni visible à l'œil nu, ni là où le catalogue est complet" % pres.size())
	_tests_reelles(g1)
	# l'identifiant permet de la retrouver
	var e0: Dictionary = liste[liste.size() / 2]
	var g4 = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var e1: Dictionary = g4.etoile_par_id(e0["id"])
	_resultat(not e1.is_empty() and e1["nom"] == e0["nom"], "Retrouver une étoile", "%s (%s) retrouvée par « %s »" % [e0["nom"], e0["type"], e0["id"]])
	# le centre : des cubes coupés en petits morceaux
	var t1 := Time.get_ticks_msec()
	var centre: Array = g1.etoiles_autour(PackedFloat64Array([0.0, 0.0, 0.0]), 1.0)
	_resultat(centre.size() > 1000, "Au centre de la galaxie", "%d étoiles à moins de 1 pc du centre (%d ms)" % [centre.size(), Time.get_ticks_msec() - t1])
	# la vie des étoiles
	var r := RandomNumberGenerator.new()
	var soleil := Galaxie.evoluer(1.0, 4.6, r)
	_resultat(absf(soleil["temperature"] - 5772.0) < 300.0 and soleil["luminosite"] > 0.9 and soleil["luminosite"] < 1.4,
		"Un Soleil", "%.0f K, %.2f fois l'éclat du Soleil" % [soleil["temperature"], soleil["luminosite"]])
	var proxima := Galaxie.evoluer(0.122, 5.0, r)
	_resultat(proxima["type"] == "naine rouge" and proxima["temperature"] > 2500.0 and proxima["temperature"] < 3400.0,
		"Une naine rouge comme Proxima", "%.0f K (vraie : 3 042 K)" % proxima["temperature"])
	var morte := Galaxie.evoluer(3.0, 5.0, r)
	_resultat(morte["type"] == "naine blanche", "Une étoile de 3 Soleils après 5 milliards d'années", morte["type"])
	var grosse := Galaxie.evoluer(40.0, 1.0, r)
	_resultat(grosse["type"] == "trou noir", "Une étoile de 40 Soleils après 1 milliard d'années", grosse["type"])
	var mabs := Galaxie.magnitude_absolue(1.0, 5772.0)
	_resultat(absf(mabs - 4.83) < 1e-6, "Magnitude du Soleil", "%.2f" % mabs)


func _tests_mouvement() -> void:
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var rr := 8000.0
	var vc: float = g.vitesse_circulaire(rr)
	var p := PackedFloat64Array([-rr, 0.0, 0.0])
	var v := PackedFloat64Array([0.0, vc, 0.0])    # en X < 0, la rotation (horaire vu du nord) va vers +Y
	var periode: float = TAU / (g.omega(rr) * Galaxie.KMS_PC_PAR_AN)
	var q: PackedFloat64Array = g.position_au_temps(p, v, periode / 4.0)
	var rq := sqrt(q[0] * q[0] + q[1] * q[1])
	_resultat(absf(rq - rr) < 1.0 and q[1] > 7990.0, "Orbite ronde", "après un quart de tour : R = %.2f pc, position (%.0f, %.0f)" % [rq, q[0], q[1]])
	var tour: PackedFloat64Array = g.position_au_temps(p, v, periode)
	_resultat(_dist(tour, p) < 1.0, "Un tour complet", "revient à %.3f pc de son départ après %.0f millions d'années" % [_dist(tour, p), periode / 1e6])
	# sur 1 000 ans, l'étoile va tout droit à sa vitesse (comme dans la réalité à courte échelle)
	var v2 := PackedFloat64Array([30.0, vc - 20.0, 12.0])
	var t := 1000.0
	var court: PackedFloat64Array = g.position_au_temps(p, v2, t)
	var droit := PackedFloat64Array([p[0] + v2[0] * t * Galaxie.KMS_PC_PAR_AN, p[1] + v2[1] * t * Galaxie.KMS_PC_PAR_AN, p[2] + v2[2] * t * Galaxie.KMS_PC_PAR_AN])
	var deplacement := _dist(court, p)
	_resultat(_dist(court, droit) < 1e-3 * deplacement, "Ligne droite à courte échelle", "écart %s pc sur %.3f pc parcourus" % [String.num_scientific(_dist(court, droit)), deplacement])
	var vt: PackedFloat64Array = g.vitesse_au_temps(p, v2, 0.0)
	_resultat(_dist(vt, v2) < 0.5, "Vitesse retrouvée", "(%.2f, %.2f, %.2f) km/s pour (30, %.2f, 12)" % [vt[0], vt[1], vt[2], vc - 20.0])
	# oscillation verticale : ν donne une période de ~ 60-90 millions d'années près du Soleil
	var pz: float = TAU / (g.nu(8178.0) * Galaxie.KMS_PC_PAR_AN) / 1e6
	_resultat(pz > 40.0 and pz < 120.0, "Oscillation au-dessus du disque", "%.0f millions d'années (≈ 60-90)" % pz)


func _tests_inventees() -> void:
	var g1 = Galaxie.creer(12345)
	var g2 = Galaxie.creer(12345)
	var g3 = Galaxie.creer(777)
	_resultat(g1.nom == g2.nom and g1.bras == g2.bras and g1.r_max == g2.r_max, "Même graine = même galaxie", g1.nom)
	_resultat(g1.nom != g3.nom or g1.r_max != g3.r_max, "Autre graine = autre galaxie", "%s / %s" % [g1.nom, g3.nom])
	var ok := true
	var detail := ""
	for graine in [1, 42, 999, 2024, 31337, 2147483646]:
		var g = Galaxie.creer(graine)
		var res: Dictionary = g.resume()
		var rm := sqrt(g.maison[0] ** 2 + g.maison[1] ** 2)
		var vc: float = g.vitesse_circulaire(rm)
		var autour: Array = g.etoiles_autour(g.maison, 8.0)
		if vc < 80.0 or vc > 400.0 or autour.size() < 5 or res["etoiles"] < 5e9:
			ok = false
		detail += "\n    %s : %d bras, %.0f milliards d'étoiles, %.0f km/s, %d étoiles à moins de 8 pc de la maison" % [g.nom, g.bras, res["etoiles"] / 1e9, vc, autour.size()]
	_resultat(ok, "Galaxies inventées", detail)
	var h := Galaxie.graine_au_hasard()
	_resultat(h != Galaxie.VOIE_LACTEE, "Graine au hasard", str(h))


func _attendre(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _tests_choix_et_carte() -> void:
	get_tree().root.size = Vector2i(1280, 720)
	# le choix de la galaxie (gardé dans partie.cfg) ; on remet celui du joueur à la fin
	var avant := Partie.galaxie_choisie()
	Partie.choisir_galaxie(Partie.GALAXIE_GRAINE, 4242)
	var g1 := Partie.graine_du_vol()
	Partie.choisir_galaxie(Partie.GALAXIE_HASARD)
	var h1 := Partie.graine_du_vol()
	var h2 := Partie.graine_du_vol()
	Partie.nouveau_vol()
	var h3 := Partie.graine_du_vol()
	Partie.choisir_galaxie(Partie.GALAXIE_VOIE_LACTEE)
	var v := Partie.graine_du_vol()
	_resultat(g1 == 4242 and h1 == h2 and h1 != h3 and h1 > 0 and v == Galaxie.VOIE_LACTEE, "Choix de la galaxie",
		"graine 4242 → %d ; au hasard : %d (le même pendant le vol), puis %d au vol suivant ; Voie lactée → %d" % [g1, h1, h3, v])
	# l'accueil : bouton et fenêtre
	var accueil: Control = load("res://scenes/accueil.tscn").instantiate()
	add_child(accueil)
	await _attendre(2)
	accueil.montrer_galaxies()
	accueil.champ_graine.value = 777
	accueil.choisir_mode_galaxie(Partie.GALAXIE_GRAINE)
	var resume: String = accueil.texte_galaxie.text
	accueil.valider_galaxie()
	_resultat(Partie.graine_du_vol() == 777 and accueil.bouton_galaxie.text == "GALAXIE · graine 777" and resume.contains("milliards d'étoiles"),
		"Accueil : choisir sa galaxie", "%s — %s" % [accueil.bouton_galaxie.text, resume.replace("\n", " ")])
	accueil.queue_free()
	Partie.choisir_galaxie(String(avant[0]), int(avant[1]))
	await _attendre(2)
	# la carte
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var c = CarteGalaxie.new()
	c.galaxie = g
	var t0 := Time.get_ticks_msec()
	c.placer(g.maison, g.maison, 0.0)
	add_child(c)
	await _attendre(2)
	var ms_image := Time.get_ticks_msec() - t0
	var vue_galaxie: int = c.etoiles_vues.size()
	var t1 := Time.get_ticks_msec()
	c.zoomer_sur_vaisseau(25.0 * Galaxie.ANNEE_LUMIERE_PC)
	var ms_etoiles := Time.get_ticks_msec() - t1
	_resultat(vue_galaxie == 0 and c.etoiles_vues.size() > 20 and ms_image < 8000,
		"Carte : de la galaxie aux étoiles", "image de la galaxie en %d ms ; à 50 al de large : %d étoiles (masse ≥ %.2f) en %d ms" % [ms_image, c.etoiles_vues.size(), c.masse_min_vue, ms_etoiles])
	var e: Dictionary = c.etoiles_vues[0]["e"]
	var p: PackedFloat64Array = c.etoiles_vues[0]["p"]
	var recu := []
	c.destination_choisie.connect(func(id): recu.append(id))
	c.cliquer(c.g_vers_ecran(p[0], p[1]))
	c.choisir_destination()
	_resultat(not c.choisie.is_empty() and recu == [c.choisie["id"]] and c.fiche.text.contains("destination"),
		"Carte : choisir une destination", c.fiche.text.replace("\n", " · "))
	c.zoomer(1.0e5)
	_resultat(c.demi > 1000.0 and c.etoiles_vues.is_empty(), "Carte : dézoomer", "%.0f pc de demi-largeur" % c.demi)
	c.queue_free()
	await _attendre(2)
	# dans le jeu : F9
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	var pg: PackedFloat64Array = jeu.position_galaxie()
	var d := _dist(pg, jeu.galaxie.maison)
	jeu.clics["carte_galaxie"] = true
	await _attendre(3)
	var ouverte: bool = jeu.carte_galaxie != null and get_viewport().disable_3d
	if ouverte:
		jeu.carte_galaxie.zoomer_sur_vaisseau(25.0 * Galaxie.ANNEE_LUMIERE_PC)
		var e2: Dictionary = jeu.carte_galaxie.etoiles_vues[0]["e"]
		jeu.carte_galaxie.choisir(e2)
		jeu.carte_galaxie.choisir_destination()
		var k := InputEventKey.new()
		k.keycode = KEY_ESCAPE
		k.pressed = true
		Input.parse_input_event(k)
		await _attendre(3)
	_resultat(ouverte and jeu.carte_galaxie == null and not get_viewport().disable_3d and jeu.destination_galaxie != "" and d < 1e-3,
		"Jeu : F9 ouvre la carte", "vaisseau à %s pc de la maison dans la galaxie ; carte ouverte : %s, fermée par Échap ; destination « %s »" % [String.num_scientific(d), ouverte, jeu.destination_galaxie])
	jeu.queue_free()
	await _attendre(3)


func _tests_systemes() -> void:
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var rep = Reperes.new()
	var n0: int = rep.systemes.size()
	var etoiles: Array = g.etoiles_autour(g.maison, 12.0, 0.5)
	var e: Dictionary = etoiles[0]
	for x in etoiles:
		if x.has("compagnon"):
			e = x
			break
	var i: int = rep.ajouter_etoile_galaxie(g, e)
	var i2: int = rep.ajouter_etoile_galaxie(g, e)
	var s: Dictionary = rep.systemes[i]
	var o: PackedFloat64Array = s["o"]
	var s0: PackedFloat64Array = rep.solaire.soleil(0.0)
	var d_m := _dist(o, s0)
	var d_pc := _dist(e["p"], g.maison)
	_resultat(i == n0 and i2 == i and absf(d_m / Galaxie.PARSEC - d_pc) < 1e-9 * d_pc and s["etoiles"].size() == 2,
		"L'étoile devient un système", "%s : système n° %d, à %.3f al du Soleil (%.3f al dans la galaxie), %d étoiles, vitesse vue du Soleil %.1f km/s" % [
		s["nom"], i, d_m / Galaxie.PARSEC / Galaxie.ANNEE_LUMIERE_PC, d_pc / Galaxie.ANNEE_LUMIERE_PC, s["etoiles"].size(), float(s["vitesse"]) / 1000.0])
	var a: Dictionary = s["etoiles"][0]
	_resultat(absf(float(a["gm"]) / Reperes.GM_SOLEIL - float(e["masse"])) < 1e-9 and absf(float(a["temperature"]) - float(e["temperature"])) < 1e-6,
		"Masse et lumière de l'étoile", "%s : %.3f Soleil, %.0f K, saut d'essai à %s UA" % [a["nom"], float(e["masse"]), float(e["temperature"]), str(snappedf(rep.distance_saut(i) / Reperes.UA, 0.001))])


func _tests_saut_en_jeu() -> void:
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	var g = jeu.galaxie
	var etoiles: Array = g.etoiles_autour(g.maison, 15.0, 0.7)
	var e: Dictionary = etoiles[0]
	for x in etoiles:
		if not x.has("compagnon") and String(x["type"]).begins_with("naine") and Planetes.systeme(x, int(g.graine)).size() >= 2:
			e = x
			break
	jeu.ouvrir_carte_galaxie()
	await _attendre(2)
	jeu.carte_galaxie.choisir(e)
	var texte_pl: String = jeu.carte_galaxie.fiche_planetes.text
	var n_pl: int = Planetes.systeme(e, int(g.graine)).size()
	_resultat(texte_pl.contains("%d planètes" % n_pl) and texte_pl.split("\n").size() == n_pl + 1, "Planètes dans la fiche (F9)",
		texte_pl.replace("\n", " | "))
	jeu.carte_galaxie.bouton_saut.pressed.emit()
	await _attendre(30)
	var i: int = jeu.systeme_destination
	var v = jeu.vaisseau
	var r := sqrt(v.px * v.px + v.py * v.py + v.pz * v.pz)
	var attendu: float = jeu.reperes.distance_saut(i)
	var ligne: String = jeu._ligne_repere()
	_resultat(jeu.carte_galaxie == null and jeu.reperes.courant == i and absf(r - attendu) < 0.01 * attendu and not v.ecrase and ligne.contains(String(e["nom"])),
		"Saut d'essai vers une étoile inventée", "%s (%s) : en orbite à %s UA ; %s" % [e["nom"], e["type"], str(snappedf(r / Reperes.UA, 0.001)), ligne.split("\n")[0]])
	# la lumière : une naine (pas comme le Soleil) prend l'emplacement « compagne », avec sa vraie température
	var c = jeu.lumiere.compagne
	_resultat(absf(float(c.temperature) - float(e["temperature"])) < 1.0 and String(c.nom) == String(e["nom"]),
		"Lumière de l'étoile", "emplacement « compagne » : %s, %.0f K (étoile : %.0f K), rayon %.3f Soleil" % [c.nom, float(c.temperature), float(e["temperature"]), float(c.rayon) / 6.957e8])
	# ses planètes : des points brillants dans le ciel, à leur place sur leur orbite
	var lux: PackedFloat64Array = jeu.reperes.lux_planetes
	var allumes := 0
	var plus_brillant := -40.0
	var bonne_direction := true
	var pl: Array = jeu.reperes.systemes[i]["planetes"]
	for k in pl.size():
		var lg: float = log(lux[k]) / log(10.0) if lux[k] > 0.0 else -40.0   # (sans écran, le nœud du ciel ne se relit pas)
		if lg > -40.0:
			allumes += 1
			plus_brillant = maxf(plus_brillant, lg)
			var c_p := Planetes.position(pl[k], v.temps_univers)
			var attendu_dir := Vector3(c_p[0] - v.px, c_p[1] - v.py, c_p[2] - v.pz).normalized()
			var ecart: float = jeu.reperes.directions_planetes[k].angle_to(attendu_dir)
			if ecart > 0.01:
				bonne_direction = false
				print("   planète %d : écart de direction %.4f rad" % [k, ecart])
	_resultat(pl.size() == n_pl and lux.size() == n_pl and allumes >= 1 and bonne_direction, "Planètes vues dans le ciel",
		"%d planètes, %d points allumés, la plus brillante : magnitude %.1f" % [pl.size(), allumes, -2.5 * plus_brillant - 13.99])
	jeu.queue_free()
	await _attendre(3)


## Étape 2 des planètes (fil « Donner aux planètes leur vraie taille ») : systèmes par graine, déduits par les lois.
func _tests_planetes() -> void:
	# 1. Le rivage cosmique sépare bien les corps du Système solaire (vitesse de libération km/s, rayons durs reçus)
	var avec := {"Terre": [11.19, 1.0], "Vénus": [10.36, 1.9], "Mars": [5.03, 0.43], "Titan": [2.64, 0.011]}
	var sans := {"Lune": [2.38, 1.0], "Mercure": [4.25, 6.7], "Callisto": [2.44, 0.037]}
	var ok := true
	var detail := ""
	for n in avec:
		var m: float = Planetes.marge_rivage(avec[n][0], avec[n][1])
		ok = ok and m >= 0.0
		detail += "%s %+.2f, " % [n, m]
	for n in sans:
		var m: float = Planetes.marge_rivage(sans[n][0], sans[n][1])
		ok = ok and m < 0.0
		detail += "%s %+.2f, " % [n, m]
	_resultat(ok, "Air gardé ou perdu (rivage cosmique)", detail + "(> 0 : l'air reste)")
	# 2. Effet de serre réglé sur la Terre et Vénus
	var t_terre := Planetes.temperature_sol(Planetes.temperature_equilibre(5772.0, 1.0, 1.0, 0.3), 1.0) - 273.15
	var t_venus := Planetes.temperature_sol(Planetes.temperature_equilibre(5772.0, 1.0, 0.723, 0.75), 92.0) - 273.15
	_resultat(absf(t_terre - 15.0) < 5.0 and absf(t_venus - 464.0) < 60.0, "Température au sol",
		"Terre %.0f °C (15), Vénus %.0f °C (464)" % [t_terre, t_venus])
	# 3. Taille à partir de la masse (Chen et Kipping)
	var r_t := Planetes.rayon_chen_kipping(1.0)
	var r_n := Planetes.rayon_chen_kipping(17.15)
	var r_j := Planetes.rayon_chen_kipping(317.8)
	_resultat(absf(r_t - 1.0) < 0.05 and absf(r_n / 3.88 - 1.0) < 0.15 and absf(r_j / 11.2 - 1.0) < 0.15, "Taille selon la masse",
		"Terre %.2f, Neptune %.2f (3,88), Jupiter %.1f (11,2) rayons terrestres" % [r_t, r_n, r_j])
	_resultat(absf(Planetes.ebullition(1.01325) - 373.15) < 0.1 and Planetes.ebullition(92.0) > 550.0, "Eau qui bout selon la pression",
		"1 atm : %.1f K, 92 bars : %.0f K" % [Planetes.ebullition(1.01325), Planetes.ebullition(92.0)])
	# 4. Beaucoup de systèmes : toujours les mêmes, et cohérents avec les lois
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var ets: Array = g.etoiles_autour(PackedFloat64Array([g.maison[0] + 300.0, g.maison[1], g.maison[2]]), 12.0)
	var n_sys := 0
	var n_pl := 0
	var types := {}
	var pareil := true
	var autre_graine_diff := false
	var stables := true
	var air_ok := true
	var eau_ok := true
	var geantes_loin := 0
	var geantes := 0
	var orbites_ok := true
	var t0 := Time.get_ticks_msec()
	for e in ets:
		var s := Planetes.systeme(e, 0)
		n_pl += s.size()
		if s.is_empty():
			continue
		n_sys += 1
		if n_sys <= 50:
			var s2 := Planetes.systeme(e, 0)
			pareil = pareil and s2.size() == s.size() and Planetes.resume(s2[-1]) == Planetes.resume(s[-1])
			var s3 := Planetes.systeme(e, 12345)
			if s3.size() != s.size() or (not s3.is_empty() and Planetes.resume(s3[0]) != Planetes.resume(s[0])):
				autre_graine_diff = true
		for k in s.size():
			var p: Dictionary = s[k]
			types[p["type"]] = int(types.get(p["type"], 0)) + 1
			if k > 0:
				var q: Dictionary = s[k - 1]
				var rh := pow((float(p["masse"]) + float(q["masse"])) / (3.0 * float(e.get("masse_initiale", e["masse"])) * Planetes.M_SOLEIL_EN_TERRES), 1.0 / 3.0)
				if (float(p["a"]) - float(q["a"])) / (0.5 * (float(p["a"]) + float(q["a"])) * rh) < 8.5:
					stables = false
			if bool(p["sol"]):
				if (float(p["pression"]) > 0.0) != (float(p["marge_air"]) > 0.0):
					air_ok = false
				if p["type"] == Planetes.TERRE or p["type"] == Planetes.OCEAN:
					var t: float = p["temperature"]
					if t < 273.15 or t > Planetes.ebullition(float(p["pression"])):
						eau_ok = false
			if p["type"] == Planetes.GEANTE_GAZ or p["type"] == Planetes.JUPITER_CHAUD:
				geantes += 1
				if float(p["temperature_equilibre"]) < 300.0:
					geantes_loin += 1
			if k == 0 and n_sys <= 50:
				var a_m: float = float(p["a"]) * Planetes.UA
				var ex: float = p["excentricite"]
				for t in [0.0, 1.0e6, 3.0e7]:
					var d := Vector3(Planetes.position(p, t)[0], Planetes.position(p, t)[1], Planetes.position(p, t)[2]).length()
					if d < a_m * (1.0 - ex) * 0.999 or d > a_m * (1.0 + ex) * 1.001:
						orbites_ok = false
				var tour := Planetes.position(p, float(p["periode"]))
				var depart := Planetes.position(p, 0.0)
				if Vector3(tour[0] - depart[0], tour[1] - depart[1], tour[2] - depart[2]).length() > 1e-6 * a_m:
					orbites_ok = false
	var ms := Time.get_ticks_msec() - t0
	_resultat(n_sys > 0.5 * ets.size() and float(n_pl) / ets.size() > 1.5 and float(n_pl) / ets.size() < 6.0, "Systèmes de planètes",
		"%d étoiles, %d avec planètes, %d planètes (%d ms)" % [ets.size(), n_sys, n_pl, ms])
	_resultat(pareil and autre_graine_diff, "Toujours les mêmes planètes", "même graine → mêmes planètes ; autre graine → autres planètes")
	_resultat(stables, "Orbites qui ne se croisent pas", "au moins 8,5 rayons de Hill entre voisines")
	_resultat(orbites_ok, "Orbites de Kepler", "distance entre périhélie et aphélie, retour au même point après une période")
	_resultat(air_ok and eau_ok, "Air et eau déduits", "air seulement au-dessus du rivage, mers seulement entre gel et ébullition")
	_resultat(geantes > 0 and geantes_loin > 0.8 * geantes, "Géantes surtout loin de l'étoile", "%d géantes de gaz, %d froides (< 300 K)" % [geantes, geantes_loin])
	var variete := 0
	for t in [Planetes.SANS_AIR, Planetes.VENUS, Planetes.TERRE, Planetes.GELEE, Planetes.MINI_NEPTUNE, Planetes.GEANTE_GAZ, Planetes.GEANTE_GLACE]:
		if int(types.get(t, 0)) > 0:
			variete += 1
	_resultat(variete == 7, "Toutes sortes de planètes", str(types))
	# 5. La vie de l'étoile : pas de planète autour d'un trou noir ; une naine blanche n'a plus de planète proche
	var nb := {"id": "essai/nb", "nom": "Essai", "type": "naine blanche", "masse": 0.6, "masse_initiale": 2.0, "age": 5.0,
		"population": 0, "temperature": 9000.0, "rayon": 0.012, "luminosite": 0.003}
	var proche := 99.0
	for graine in 40:
		for p in Planetes.systeme(nb, graine):
			proche = minf(proche, float(p["a"]))
	var tn := Planetes.systeme({"id": "essai/tn", "type": "trou noir", "masse": 10.0, "trou_noir": true}, 0)
	_resultat(tn.is_empty() and proche > 4.0 * sqrt(2.0), "Planètes et mort de l'étoile",
		"trou noir : aucune ; naine blanche : la plus proche à %.1f UA (les proches ont été avalées)" % proche)
	# 6. Assez de places dans le ciel
	_resultat(Etoiles.PLACES_EN_PLUS - 2 >= Planetes.MAX_PLANETES, "Places dans le ciel", "%d places pour %d planètes au plus" % [Etoiles.PLACES_EN_PLUS - 2, Planetes.MAX_PLANETES])


## Les lunes (idée de Gwenaël du 06/12) : par graine, et seulement là où la physique les permet.
func _tests_lunes() -> void:
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var ets: Array = g.etoiles_autour(PackedFloat64Array([g.maison[0] + 300.0, g.maison[1], g.maison[2]]), 12.0)
	var dans_hill := true
	var hors_roche := true
	var face := true
	var masse_ok := true
	var position_ok := true
	var geantes := 0
	var geantes_avec := 0
	var rocheuses := 0
	var rocheuses_avec := 0
	var n_lunes := 0
	var titans := 0
	var exemple := ""
	for e in ets:
		for p in Planetes.systeme(e, 0):
			var lunes: Array = p["lunes"]
			n_lunes += lunes.size()
			if float(p["masse"]) >= 50.0:
				geantes += 1
				if lunes.size() > 0:
					geantes_avec += 1
					var somme := 0.0
					for l in lunes:
						somme += float(l["masse"])
					if somme / float(p["masse"]) > 1e-3 or somme / float(p["masse"]) < 1e-5:
						masse_ok = false
					if exemple == "" and lunes.size() >= 3:
						exemple = Planetes.resume(p) + " : " + " | ".join(lunes.map(func(l): return Planetes.resume_lune(l)))
			elif bool(p["sol"]):
				rocheuses += 1
				if lunes.size() > 0:
					rocheuses_avec += 1
			if bool(p.get("meme_face", false)) and lunes.size() > 0:
				face = false
			for l in lunes:
				if l["type"] == Planetes.TITAN:
					titans += 1
				if float(l["distance"]) > 0.4 * float(p["rayon_hill"]) * 1.0001:
					dans_hill = false
				if float(l["distance"]) < 2.5 * float(p["rayon"]) * Planetes.R_TERRE:
					hors_roche = false
				var pl := Planetes.position(p, 1.0e7)
				var pu := Planetes.position_lune(p, l, 1.0e7)
				var d := Vector3(pu[0] - pl[0], pu[1] - pl[1], pu[2] - pl[2]).length()
				if absf(d / float(l["distance"]) - 1.0) > 1e-5:   # axes en 32 bits
					position_ok = false
	_resultat(dans_hill and hors_roche and position_ok, "Lunes sur des orbites possibles",
		"%d grosses lunes, toutes entre la limite de Roche et 0,4 rayon de Hill, à la bonne distance de leur planète" % n_lunes)
	_resultat(face, "Pas de lune autour d'une planète qui montre la même face à son étoile", "")
	var part_g := float(geantes_avec) / maxf(geantes, 1)
	var part_r := float(rocheuses_avec) / maxf(rocheuses, 1)
	_resultat(geantes > 0 and part_g > 0.8 and part_r < 0.3 and part_r > 0.0, "Les géantes ont des lunes, les rocheuses rarement",
		"géantes avec lunes : %.0f %% ; rocheuses avec une grosse lune : %.0f %%" % [100.0 * part_g, 100.0 * part_r])
	_resultat(masse_ok and titans > 0, "Lunes des géantes comme Jupiter et Saturne",
		"masse totale ≈ 1/10 000 de la planète ; %d lunes à l'air épais (comme Titan) ; %s" % [titans, exemple])
	# notre Lune passerait la règle : à 384 400 km de la Terre, bien dans 0,4 rayon de Hill (≈ 600 000 km)
	var hill_terre := Planetes.UA * pow(1.0 / (3.0 * Planetes.M_SOLEIL_EN_TERRES), 1.0 / 3.0)
	_resultat(3.844e8 < 0.4 * hill_terre, "Notre Lune tient la règle", "rayon de Hill de la Terre : %.0f km" % (hill_terre / 1000.0))


## La carte du système (F10, idée de Gwenaël du 06/12).
func _tests_carte_systeme() -> void:
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	# à la maison : Soleil, Terre, Lune ; le vaisseau (au sol) est sur la Terre
	jeu.ouvrir_carte_systeme()
	await _attendre(3)
	var c = jeu.carte_systeme
	var noms := []
	for k in c.corps:
		noms.append(k["nom"])
	var t: float = c._t()
	var pv: PackedFloat64Array = c.vaisseau.call()
	var i_terre: int = noms.find("Terre")
	var pt: PackedFloat64Array = c.position_corps(i_terre, t)
	var d_terre := Vector3(pv[0] - pt[0], pv[1] - pt[1], pv[2] - pt[2]).length()
	var i_lune: int = noms.find("Lune")
	var pl: PackedFloat64Array = c.position_corps(i_lune, t)
	var d_lune := Vector3(pl[0] - pt[0], pl[1] - pt[1], pl[2] - pt[2]).length()
	var d_soleil := Vector3(pt[0], pt[1], pt[2]).length() / Planetes.UA
	_resultat(noms.has("Soleil") and i_terre >= 0 and i_lune >= 0 and d_terre < 7.4e6 and absf(d_lune / 3.844e8 - 1.0) < 0.07 and absf(d_soleil - 1.0) < 0.03,
		"Carte du système de la maison (F10)", "%s ; vaisseau à %.0f km du centre de la Terre ; Lune à %.0f km ; Terre à %.3f UA du Soleil" % [", ".join(noms), d_terre / 1000.0, d_lune / 1000.0, d_soleil])
	c.choisir(i_lune, true)
	await _attendre(2)
	_resultat(c.fiche.text.contains("Lune") and c.demi < 1.0e9, "Zoom sur la Lune", "vue de %s de large" % CarteSysteme.distance_texte(2.0 * c.demi))
	jeu.fermer_carte_systeme()
	await _attendre(2)
	# une étoile de la galaxie : depuis la carte F9, « Voir son système »
	var g = jeu.galaxie
	var e := {}
	for x in g.etoiles_autour(g.maison, 15.0, 0.5):
		var s := Planetes.systeme(x, int(g.graine))
		var avec_lunes := false
		for p in s:
			avec_lunes = avec_lunes or not (p["lunes"] as Array).is_empty()
		if avec_lunes and s.size() >= 3:
			e = x
			break
	jeu.ouvrir_carte_galaxie()
	await _attendre(2)
	jeu.carte_galaxie.choisir(e)
	jeu.carte_galaxie.bouton_systeme.pressed.emit()
	await _attendre(3)
	c = jeu.carte_systeme
	var liste := Planetes.systeme(e, int(g.graine))
	var attendu := 1
	var i_planete := -1
	for p in liste:
		attendu += 1 + (p["lunes"] as Array).size()
	var ast := Asteroides.du_systeme(e, liste, int(g.graine))
	attendu += (ast["ceintures"] as Array).size() + (ast["asteroides"] as Array).size()
	for k in c.corps.size():
		if c.corps[k]["genre"] == "planete" and i_planete < 0:
			i_planete = k
	c.choisir(i_planete, true)
	await _attendre(2)
	_resultat(jeu.carte_galaxie == null and c != null and c.corps.size() == attendu and c.fiche.text.contains("masse") and c.fiche.text.contains("UA"),
		"Carte du système d'une autre étoile", "%s : %d astres (étoile, planètes, lunes, ceintures, astéroïdes) ; fiche : %s" % [e["nom"], c.corps.size(), c.fiche.text.replace("\n", " | ").left(220)])
	jeu.fermer_carte_systeme()
	# l'écran du milieu du cockpit en mode carte (F11) : le modèle du système où l'on est
	jeu.ecran_carte = true
	await _attendre(3)
	var m = jeu._carte_pour_cockpit()
	var infos: Dictionary = jeu._infos_cockpit() if jeu.has_method("_infos_cockpit") else {}
	_resultat(m != null and m.nom_systeme == "la maison" and infos.get("carte") == m, "Carte sur l'écran du cockpit (F11)",
		"%s : %d astres ; touche %s" % [m.nom_systeme if m != null else "?", m.corps.size() if m != null else 0, jeu.commandes.resume("ecran_carte")])
	jeu.ecran_carte = false
	jeu.queue_free()
	await _attendre(3)


func _tests_reelles(g) -> void:
	var t0 := Time.get_ticks_msec()
	var pres: Array = g.etoiles_autour(g.maison, 3.0)
	var ms := Time.get_ticks_msec() - t0
	var trouve := {}
	for e in pres:
		trouve[String(e["nom"])] = e
	var ok := trouve.has("Sirius") and trouve.has("Proxima Centauri") and trouve.has("Barnard's Star")
	var detail := "%d vraies étoiles lues (%d ms) ; " % [g.nombre_reelles, ms]
	if ok:
		var si: Dictionary = trouve["Sirius"]
		var dsi := _dist(si["p"], g.maison) / Galaxie.ANNEE_LUMIERE_PC
		var dpr := _dist(trouve["Proxima Centauri"]["p"], g.maison) / Galaxie.ANNEE_LUMIERE_PC
		ok = absf(dsi - 8.6) < 0.1 and absf(dpr - 4.24) < 0.05 and absf(float(si["temperature"]) - 9940.0) < 300.0
		detail += "Sirius à %.2f al (%s, %.0f K), Proxima à %.2f al" % [dsi, si["type"], float(si["temperature"]), dpr]
	_resultat(ok, "Les vraies étoiles proches", detail)
	var rep = Reperes.new()
	var n0: int = rep.systemes.size()
	var i: int = rep.ajouter_etoile_galaxie(g, trouve.get("Rigil Kentaurus", {"id": "x"})) if trouve.has("Rigil Kentaurus") else -1
	_resultat(i >= 0 and i < n0 and String(rep.systemes[i]["nom"]) == "Alpha du Centaure", "Une vraie étoile déjà dans le jeu",
		"Rigil Kentaurus → système « %s »" % (rep.systemes[i]["nom"] if i >= 0 else "?"))


func _tests_ciel() -> void:
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var t0 := Time.get_ticks_msec()
	var c := CielGalaxie.calculer(g, g.maison, 0.0, 9096)
	var ms := Time.get_ticks_msec() - t0
	var noms: PackedStringArray = c["noms"]
	var fond: Vector4 = c["fond"]
	_resultat(noms.size() > 7000 and noms[0] == "Sirius" and absf(fond.y / CielGalaxie.FOND_SOLEIL.y - 1.0) < 0.01,
		"Le ciel calculé depuis la maison", "%d étoiles à l'œil nu (%d ms), la plus brillante : %s ; lueur de la bande ×%.3f" % [noms.size(), ms, noms[0], fond.y / CielGalaxie.FOND_SOLEIL.y])
	var o := PackedFloat64Array([-3000.0, 0.0, 10.0])
	t0 = Time.get_ticks_msec()
	var c2 := CielGalaxie.calculer(g, o, 0.0, 9096)
	var f2: Vector4 = c2["fond"]
	var centre: Vector3 = c2["centre"]
	var vers: PackedFloat64Array = g.g_vers_ciel(PackedFloat64Array([1.0, 0.0, 0.0]))
	_resultat(int(c2["nombre"]) > 500 and f2.y > fond.y and f2.z > fond.z and centre.dot(Vector3(vers[0], vers[1], vers[2])) > 0.999,
		"Le ciel à 10 000 al du centre", "%d étoiles (%d ms) ; bande ×%.2f, bulbe ×%.2f plus lumineux qu'à la maison" % [int(c2["nombre"]), Time.get_ticks_msec() - t0, f2.y / fond.y, f2.z / fond.z])
	var haut := PackedFloat64Array([-8178.0, 0.0, 3000.0])
	var f3: Vector4 = CielGalaxie.lueur_galaxie(g, haut)[2]
	_resultat(f3.y < 0.3 * fond.y and f3.w > fond.w, "Le ciel vu de très au-dessus du disque", "bande ×%.3f, largeur %.2f rad" % [f3.y / fond.y, f3.w])
	# l'idée de Gwenaël : la zone préparée se resserre quand on va vite
	var lente := CielGalaxie.zone_a_preparer(g.maison, PackedFloat64Array([0.0, 50.0, 0.0]), 1000.0)
	var rapide := CielGalaxie.zone_a_preparer(g.maison, PackedFloat64Array([0.0, 290000.0, 0.0]), 10.0)
	var copie = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var n: int = CielGalaxie.preparer(copie, rapide)
	var g2 = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var repris: int = g2.fusionner_cache(copie)
	var t1 := Time.get_ticks_usec()
	var la: Array = g2.etoiles_autour(rapide[0], float(rapide[1]))
	var us := Time.get_ticks_usec() - t1
	_resultat(float(lente[1]) > 14.0 and float(rapide[1]) < 3.0 and la.size() == n and repris > 0,
		"Préparer la route (idée de Gwenaël)", "zone de %.1f pc à 50 km/s, %.1f pc à 0,97 c, à %.2f pc devant ; %d étoiles préparées à part, reprises (%d cubes) et relues en %d µs" % [
		float(lente[1]), float(rapide[1]), _dist(rapide[0], g.maison), n, repris, us])


func _tests_ciel_en_jeu() -> void:
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	var ok_maison: bool = jeu.ciel_galaxie != null and not jeu.ciel_galaxie.actif
	var g = jeu.galaxie
	var loin: Array = g.etoiles_autour(PackedFloat64Array([g.maison[0] + 60.0, g.maison[1], g.maison[2]]), 6.0, 0.5)
	var e: Dictionary = loin[0]
	jeu.sauter_vers_etoile(e["id"])
	for i in 600:
		await get_tree().process_frame
		if jeu.ciel_galaxie.actif:
			break
	var c = jeu.ciel_galaxie
	var actif: bool = c.actif and jeu.reperes.ciel_galaxie
	var detail := "à la maison : ciel de Yale (%s) ; après le saut vers %s (%.0f al) : ciel de la galaxie %s, %d calcul(s)" % [
		ok_maison, e["nom"], _dist(e["p"], g.maison) / Galaxie.ANNEE_LUMIERE_PC, actif, c.calculs]
	# retour à la maison : le vrai ciel revient
	jeu.clics["remettre_orbite"] = true
	await _attendre(10)
	_resultat(ok_maison and actif and not c.actif and not jeu.reperes.ciel_galaxie, "Jeu : le ciel loin de la maison",
		detail + " ; revenu : Yale (%s)" % (not c.actif))
	jeu.queue_free()
	await _attendre(3)


## Étape 3 des planètes : l'air, le ciel et le mouvement d'une planète inventée, comparés au vrai.
func _tests_air_planetes() -> void:
	# une « Terre » : même pression, température, air et gravité que la vraie → même air que l'atmosphère type
	var terre := {"pression": 1.01325, "temperature": 288.15, "masse_molaire": 28.96, "gravite": 9.80665,
		"temperature_equilibre": 255.0, "type": Planetes.TERRE, "air": "azote, gaz carbonique, vapeur d'eau", "rayon": 1.0}
	var a = AirPlanete.depuis_planete(terre, 6.371e6)
	var ref = Atmosphere.new(6.371e6)
	var ok := true
	var txt := []
	for z in [0.0, 5000.0, 10000.0, 20000.0]:
		var r1: float = a.densite(z)
		var r2: float = ref.densite(z)
		txt.append("%d km : %.3f / %.3f" % [int(z / 1000.0), r1, r2])
		ok = ok and absf(r1 / r2 - 1.0) < (0.03 if z < 11000.0 else 0.25)
	_resultat(ok, "Air d'une planète comme la Terre", "densité (kg/m³), calcul / atmosphère type 1976 : " + " ; ".join(txt))
	# Mars : 6 hPa de gaz carbonique, 210 K, 3,71 m/s² → 0,015-0,020 kg/m³ au sol, 11 km de hauteur d'échelle
	var mars := {"pression": 0.0061, "temperature": 210.0, "masse_molaire": 43.3, "gravite": 3.71, "temperature_equilibre": 210.0,
		"type": Planetes.DESERT, "air": "azote, gaz carbonique, vapeur d'eau", "rayon": 0.532}
	var am = AirPlanete.depuis_planete(mars, 3.3895e6)
	var rho_m: float = am.densite(0.0)
	var h_m: float = am.hauteur_echelle()
	_resultat(rho_m > 0.012 and rho_m < 0.022 and absf(h_m / 11100.0 - 1.0) < 0.1, "Air d'une planète comme Mars",
		"%.4f kg/m³ au sol (mesuré : ~0,015-0,020), hauteur d'échelle %.1f km (mesurée : 11,1)" % [rho_m, h_m / 1000.0])
	# le ciel : l'air de la « Terre » redonne la diffusion de Rayleigh de la Terre ; le gaz carbonique en
	# diffuse plus, l'hydrogène moins ; une planète sans air n'a pas de ciel
	var o_t := Planetes.optique(terre)
	var venus := terre.duplicate()
	venus["air"] = "gaz carbonique (épais)"
	venus["type"] = Planetes.VENUS
	var o_v := Planetes.optique(venus)
	var nue := {"pression": 0.0, "type": Planetes.SANS_AIR}
	var ray_t: Vector3 = o_t["rayleigh"]
	_resultat(absf(ray_t.z / 33.1e-6 - 1.0) < 0.03 and float((o_v["rayleigh"] as Vector3).z) > 2.0 * ray_t.z and Planetes.optique(nue).is_empty()
		and absf(float(o_t["h_rayleigh"]) / 8434.0 - 1.0) < 0.03,
		"Couleur du ciel selon l'air", "Terre : bleu %s /m (vrai 3.31e-05), hauteur %.0f m ; même pression en gaz carbonique : bleu %s /m ; sans air : pas de ciel" % [
			String.num_scientific(ray_t.z), float(o_t["h_rayleigh"]), String.num_scientific(float((o_v["rayleigh"] as Vector3).z))])
	# la vitesse d'une planète sur son ellipse = la dérivée de sa position
	var g = Galaxie.new()
	var p := {}
	for x in g.etoiles_autour(g.maison, 15.0, 0.4):
		for q in Planetes.systeme(x, 0):
			if float(q["excentricite"]) > 0.05:
				p = q
				break
		if not p.is_empty():
			break
	var t := 1.234e7
	var dt := 10.0
	var p1 := Planetes.position(p, t - dt)
	var p2 := Planetes.position(p, t + dt)
	var vd := Vector3((p2[0] - p1[0]) / (2.0 * dt), (p2[1] - p1[1]) / (2.0 * dt), (p2[2] - p1[2]) / (2.0 * dt))
	var va := Planetes.vitesse(p, t)
	var vv := Vector3(va[0], va[1], va[2])
	_resultat((vd - vv).length() < 1e-4 * vv.length(), "Vitesse d'une planète sur son orbite",
		"%s (excentricité %.2f) : %.3f km/s, écart avec la dérivée %s" % [p["nom"], float(p["excentricite"]), vv.length() / 1000.0, String.num_scientific((vd - vv).length() / vv.length())])
	# l'aspect : montagnes plus hautes si la gravité est faible, boule lisse pour une géante
	var f_mars: float = Planetes.aspect(mars)[0]
	var geante := {"gravite": 24.8, "type": Planetes.GEANTE_GAZ}
	_resultat(absf(f_mars - 9.81 / 3.71) < 0.01 and float(Planetes.aspect(geante)[0]) == 0.0 and (Planetes.aspect(mars)[1] as PackedFloat64Array).size() == 8,
		"Relief et couleurs selon la planète", "Mars : montagnes ×%.2f ; géante : lisse" % f_mars)


## Étape 3 des planètes : y aller (saut d'essai), compter depuis elle, se poser sur son sol, respirer son air
## (dehors), en repartir, rentrer à la maison.
## Étape 4 : une mer gelée (banquise) porte le vaisseau comme un sol ; une mer liquide non. Sans mer ni plaques,
## le relief d'avant ne change pas (la Terre de la maison).
func _tests_banquise() -> void:
	var a := ArbreLumiere.new()
	a.configurer(5.0e6, 4242, 256)
	var d0 := PackedFloat64Array([0.3, 0.8, -0.52])
	var h_avant: float = a.hauteur_sol(d0)
	var vol := 1500.0 * 4.0 * PI * 5.0e6 * 5.0e6
	var r_l: PackedFloat64Array = a.regler_mers(20, 0.3, vol, 1)
	var sous := 0
	for i in 400:
		var d := Vector3(sin(i * 1.7), cos(i * 0.37), sin(i * 0.91)).normalized()
		if a.hauteur_sol(PackedFloat64Array([d.x, d.y, d.z])) < r_l[0] - 1.0:
			sous += 1
	var r_g: PackedFloat64Array = a.regler_mers(20, 0.3, vol, 2)
	var sous_g := 0
	for i in 400:
		var d := Vector3(sin(i * 1.7), cos(i * 0.37), sin(i * 0.91)).normalized()
		if a.hauteur_sol(PackedFloat64Array([d.x, d.y, d.z])) < r_g[0] - 1e-6:
			sous_g += 1
	a.configurer(5.0e6, 4242, 256)
	var h_apres: float = a.hauteur_sol(d0)
	_resultat(sous > 100 and sous_g == 0 and absf(r_l[0] - r_g[0]) < 1e-6 and h_avant == h_apres and a.get_genre_mer() == 0,
		"Banquise et mer liquide", "mer liquide : %d lieux sur 400 sous l'eau (le sol est le fond) ; gelée : %d sous la glace (0 attendu) ; sans mer : relief d'avant inchangé" % [sous, sous_g])


## ÉTAPE 5 DES PLANÈTES : climat, rivières creusées dans le sol, ruisseaux, lacs, couleurs du sol (08/12/2026).
func _tests_climat() -> void:
	var a := ArbreLumiere.new()
	a.configurer(6.371e6, 4242, 256)
	var vol := 2600.0 * 4.0 * PI * 6.371e6 * 6.371e6
	a.regler_mers(20, 0.33, vol, 1)
	var rc: PackedFloat64Array = a.regler_climat(PackedFloat64Array([288.0, 0.15, 3.0, 1.0, 1.0]))
	_resultat(rc.size() == 7 and a.a_un_climat() and rc[0] > 50 and rc[2] > 0.02 and rc[3] > 0.02 and rc[6] < 5000.0,
		"Climat d'une planète comme la Terre", "%d cases de grande rivière, %d de lac, forêts %d %%, déserts %d %%, glaces %d %% des terres, plus gros débit %.0f m³/s, calcul %.0f ms" % [
			int(rc[0]), int(rc[1]), roundi(100.0 * rc[2]), roundi(100.0 * rc[3]), roundi(100.0 * rc[4]), rc[5], rc[6]])
	# chaud à l'équateur, froid aux pôles ; plus froid en montagne
	var t_eq := 0.0
	var t_pole := 0.0
	var n_eq := 0
	var n_pole := 0
	var froid_haut := 0
	var paires := 0
	for i in 600:
		var d := Vector3(sin(i * 1.7), cos(i * 0.37), sin(i * 0.91)).normalized()
		var lc: PackedFloat64Array = a.lieu_climat(PackedFloat64Array([d.x, d.y, d.z]))
		if absf(d.y) < 0.2:
			t_eq += lc[0]
			n_eq += 1
		elif absf(d.y) > 0.9:
			t_pole += lc[0]
			n_pole += 1
		# même lieu, 3 km plus haut (la même case de climat) : 19,5 °C de moins
	var lc0: PackedFloat64Array = a.lieu_climat(PackedFloat64Array([0.6, 0.2, 0.77]))
	t_eq /= maxf(n_eq, 1)
	t_pole /= maxf(n_pole, 1)
	_resultat(t_eq > t_pole + 25.0 and t_eq > 290.0 and t_pole < 275.0, "Climat : équateur chaud, pôles froids",
		"équateur %.0f °C, pôles %.0f °C" % [t_eq - 273.15, t_pole - 273.15])
	# les rivières descendent toujours et se raccordent
	var vr: PackedFloat64Array = a.verifier_rivieres()
	_resultat(vr[0] > 1000 and vr[1] == 0 and vr[2] == 0, "Rivières : l'eau descend toujours vers la mer",
		"%d tronçons, %d qui remontent, %d raccords cassés (plus grande montée %.3f m)" % [int(vr[0]), int(vr[1]), int(vr[2]), vr[3]])
	# une grande rivière : de l'eau dans un lit creusé dans le sol (la physique voit le même sol)
	var pr: PackedFloat64Array = a.points_rivieres(300.0, 5)
	var bons := 0
	var det := ""
	for i in pr.size() / 6:
		var d := PackedFloat64Array([pr[i * 6], pr[i * 6 + 1], pr[i * 6 + 2]])
		var lc: PackedFloat64Array = a.lieu_climat(d)
		var q := float(pr[i * 6 + 3])
		var prof := float(lc[3]) - float(lc[2])
		var attendu := 0.27 * pow(q, 0.39)
		var sol: float = a.hauteur_sol(d)
		var niv: float = a.niveau_eau(d)
		if prof > 0.3 * attendu and prof < 3.0 * attendu + 1.0 and absf(sol - lc[2]) < 0.01 and absf(niv - lc[3]) < 0.01:
			bons += 1
		if i == 0:
			det = "débit %.0f m³/s : %.1f m d'eau (lit attendu %.1f m), sol naturel %.0f m → lit %.0f m" % [q, prof, attendu, lc[9], lc[2]]
	_resultat(pr.size() >= 18 and bons == pr.size() / 6, "Rivières creusées dans le sol", "%d / %d grandes rivières justes ; %s" % [bons, pr.size() / 6, det])
	# un lac : la surface est plate, au-dessus du fond
	var pl: PackedFloat64Array = a.points_lacs(5)
	var lacs_ok := 0
	for i in pl.size() / 4:
		var d := PackedFloat64Array([pl[i * 4], pl[i * 4 + 1], pl[i * 4 + 2]])
		var niv: float = a.niveau_eau(d)
		if absf(niv - pl[i * 4 + 3]) < 1.0 and a.hauteur_sol(d) < niv:
			lacs_ok += 1
	_resultat(pl.size() >= 4 and lacs_ok == pl.size() / 4, "Lacs", "%d / %d lacs : eau au niveau du lac, fond en dessous" % [lacs_ok, pl.size() / 4])
	# ruisseaux : près d'une grande rivière, des petits cours d'eau dans la même case
	var rs := PackedFloat64Array()
	for i in pr.size() / 6:
		rs = a.points_ruisseaux(PackedFloat64Array([pr[i * 6], pr[i * 6 + 1], pr[i * 6 + 2]]), 3)
		if not rs.is_empty():
			break
	var r_ok := not rs.is_empty() and float(rs[4]) > float(rs[5]) and float(rs[3]) < 30.0
	_resultat(r_ok, "Ruisseaux", ("débit %.2f m³/s, %.2f m d'eau" % [rs[3], rs[4] - rs[5]]) if r_ok else "aucun trouvé")
	# couleurs : de la forêt (verte) et de la neige (blanche) quelque part ; le désert n'est pas vert
	var foret := 0
	for i in 400:
		var d := Vector3(sin(i * 1.3), cos(i * 0.71), sin(i * 0.53)).normalized()
		var lc: PackedFloat64Array = a.lieu_climat(PackedFloat64Array([d.x, d.y, d.z]))
		if lc.size() > 7 and lc[7] > 0.5:
			foret += 1
	_resultat(foret > 5, "Forêts selon le climat", "%d lieux sur 400 en forêt" % foret)
	_tests_arbres_cpp(a)
	_tests_crevasses(a)
	# sans climat : rien ne change (la Terre de la maison, les planètes sans plaques)
	var b := ArbreLumiere.new()
	b.configurer(6.371e6, 4242, 256)
	var h0: float = b.hauteur_sol(PackedFloat64Array([0.3, 0.8, -0.52]))
	var vide: PackedFloat64Array = b.regler_climat(PackedFloat64Array([288.0, 0.15, 3.0, 1.0, 1.0]))
	_resultat(vide.is_empty() and not b.a_un_climat() and b.hauteur_sol(PackedFloat64Array([0.3, 0.8, -0.52])) == h0,
		"Sans plaques : pas de climat", "relief inchangé")


## Étape 7 : une crevasse de glacier trouvée en parcourant des lignes sur les glaces (ou rien) :
## [direction (PackedFloat64Array), profondeur (m), largeur vue le long de la ligne (m), nombre de lignes parcourues].
static func crevasse_trouvee(a, max_lignes := 60, soleil := Vector3.ZERO) -> Array:
	var lignes := 0
	var meilleure := [PackedFloat64Array(), 0.0, 0.0, 0]
	var vues := 0
	for i in 3000:
		var d := Vector3(sin(i * 1.7 + 0.3), cos(i * 0.37), sin(i * 0.91 - 0.2)).normalized()
		var dd := PackedFloat64Array([d.x, d.y, d.z])
		if soleil != Vector3.ZERO and (d.dot(soleil) < 0.3 or d.dot(soleil) > 0.75):
			continue
		var lc: PackedFloat64Array = a.lieu_climat(dd)
		if lc.size() < 11 or lc[0] > 266.0 or float(lc[5]) > 0.0 or float(a.niveau_eau(dd)) > float(lc[2]) - 5.0:
			continue
		lignes += 1
		if lignes > max_lignes:
			break
		var t := d.cross(Vector3(0.3, 0.9, 0.1)).normalized()
		var dedans := 0
		var avant := 0.0
		var fond := 1.0e30
		var lieu := PackedFloat64Array()
		for k in 500:
			var q := (d * 6.0e6 + t * float(k)).normalized()
			var l2: PackedFloat64Array = a.lieu_climat(PackedFloat64Array([q.x, q.y, q.z]))
			if l2.size() > 10 and l2[10] > 0.3:
				dedans += 1
				if l2[2] < fond:
					fond = l2[2]
					lieu = PackedFloat64Array([q.x, q.y, q.z])
			elif dedans > 0:
				# une crevasse traversée : profondeur = le bord moins le fond
				vues += 1
				var pr := minf(avant, float(l2[2])) - fond
				if pr > float(meilleure[1]):
					meilleure = [lieu, pr, float(dedans), lignes]
				dedans = 0
				fond = 1.0e30
				if vues >= 12:
					return meilleure
			else:
				avant = l2[2]
	meilleure[3] = lignes
	return meilleure


func _tests_crevasses(a) -> void:
	var t0 := Time.get_ticks_usec()
	var c := crevasse_trouvee(a)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var lieu: PackedFloat64Array = c[0]
	if lieu.is_empty():
		_resultat(false, "Crevasses des glaciers", "aucune trouvée sur %d lignes de 500 m" % c[3])
		return
	var sol: float = a.hauteur_sol(lieu)
	var lc: PackedFloat64Array = a.lieu_climat(lieu)
	_resultat(c[1] > 5.0 and c[1] <= 30.0 and c[2] < 15.0 and absf(sol - lc[2]) < 0.01,
		"Crevasses creusées dans les glaciers", "%.1f m de profondeur, %.0f m de large le long de la ligne, à %.0f °C ; le sol de la physique la suit : %s (%d lignes, %.0f ms)" % [
			c[1], c[2], lc[0] - 273.15, str(absf(sol - lc[2]) < 0.01), c[3], ms])
	# pas de crevasse là où il fait doux
	var chaud := 0
	for i in 300:
		var d := Vector3(sin(i * 1.3), cos(i * 0.71) * 0.3, sin(i * 0.53)).normalized()
		var l3: PackedFloat64Array = a.lieu_climat(PackedFloat64Array([d.x, d.y, d.z]))
		if l3.size() > 10 and l3[0] > 278.0 and l3[10] > 0.0:
			chaud += 1
	_resultat(chaud == 0, "Pas de crevasses hors des glaciers", "%d lieux tempérés avec une crevasse (0 attendu)" % chaud)


## ÉTAPE 6 DES PLANÈTES : les arbres, posés sur le vrai sol, toujours les mêmes.
func _tests_arbres_cpp(a) -> void:
	var lieu := PackedFloat64Array()
	for i in 4000:
		var d := Vector3(sin(i * 1.3), cos(i * 0.71), sin(i * 0.53)).normalized()
		var dd := PackedFloat64Array([d.x, d.y, d.z])
		var lc: PackedFloat64Array = a.lieu_climat(dd)
		if lc.size() > 7 and lc[7] > 0.7 and float(a.niveau_eau(dd)) < float(a.hauteur_sol(dd)) - 1.0:
			lieu = dd
			break
	if lieu.is_empty():
		_resultat(false, "Arbres", "aucune forêt trouvée")
		return
	var rr := 6.371e6 + float(a.hauteur_sol(lieu))
	var an := PackedFloat64Array([lieu[0] * rr, lieu[1] * rr, lieu[2] * rr])
	var t0 := Time.get_ticks_usec()
	var l: PackedFloat64Array = a.arbres_autour(an, 100.0, 5000)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var n := l.size() / 8
	var pieds_ok := 0
	var secs := 0
	var h_moy := 0.0
	for i in n:
		var pp := Vector3(an[0] + l[i * 8], an[1] + l[i * 8 + 1], an[2] + l[i * 8 + 2])
		var dir := pp.normalized()
		var dd := PackedFloat64Array([dir.x, dir.y, dir.z])
		var sol: float = a.hauteur_sol(dd)
		var pied := sqrt(float(an[0] + l[i * 8]) ** 2 + float(an[1] + l[i * 8 + 1]) ** 2 + float(an[2] + l[i * 8 + 2]) ** 2) - 6.371e6
		if absf(pied - sol) < 0.5:
			pieds_ok += 1
		if float(a.niveau_eau(dd)) < sol:
			secs += 1
		h_moy += l[i * 8 + 3]
	h_moy /= maxf(n, 1)
	var par_ha := n / (PI * 100.0 * 100.0 / 10000.0)
	var l2: PackedFloat64Array = a.arbres_autour(an, 100.0, 5000)
	_resultat(n > 50 and pieds_ok == n and secs == n and l2 == l and h_moy > 10.0 and h_moy < 45.0 and par_ha < 250.0,
		"Arbres posés sur le vrai sol", "%d arbres à moins de 100 m (%.0f par hectare), hauteur moyenne %.0f m ; pieds sur le sol : %d / %d ; hors de l'eau : %d / %d ; les mêmes au 2e calcul : %s ; %.0f ms" % [
			n, par_ha, h_moy, pieds_ok, n, secs, n, str(l2 == l), ms])
	# les mêmes arbres vus d'un autre point (le dessin et la physique ne demandent pas au même endroit)
	var an2 := PackedFloat64Array([an[0] + 30.0, an[1], an[2] - 20.0])
	var l3: PackedFloat64Array = a.arbres_autour(an2, 100.0, 5000)
	var communs := 0
	var vus := {}
	for i in l3.size() / 8:
		vus[Vector3i(roundi(an2[0] + l3[i * 8]), roundi(an2[1] + l3[i * 8 + 1]), roundi(an2[2] + l3[i * 8 + 2]))] = true
	var proches := 0
	for i in n:
		var pp := Vector3(l[i * 8], l[i * 8 + 1], l[i * 8 + 2])
		if (pp - Vector3(30.0, 0.0, -20.0)).length() < 60.0:
			proches += 1
			if vus.has(Vector3i(roundi(an[0] + l[i * 8]), roundi(an[1] + l[i * 8 + 1]), roundi(an[2] + l[i * 8 + 2]))):
				communs += 1
	_resultat(proches > 10 and communs == proches, "Arbres : les mêmes vus de partout", "%d / %d arbres retrouvés depuis un point 36 m plus loin" % [communs, proches])
	# une planète sans vie : pas d'arbres
	var b := ArbreLumiere.new()
	b.configurer(6.371e6, 4242, 256)
	b.regler_mers(20, 0.33, 2600.0 * 4.0 * PI * 6.371e6 * 6.371e6, 1)
	b.regler_climat(PackedFloat64Array([288.0, 0.15, 3.0, 0.0, 1.0]))
	_resultat((b.arbres_autour(an, 100.0, 5000) as PackedFloat64Array).is_empty(), "Sans vie : pas d'arbres", "aucun arbre")
	# le dessin : trois sortes d'arbres, ~70 triangles chacun
	var ArbresDessin = load("res://scripts/forets/arbres_dessin.gd")
	var tri := 0
	for g in 3:
		var m: ArrayMesh = ArbresDessin.maillage(g)
		tri += m.surface_get_array_len(0) / 3
	var fab: Array = ArbresDessin._fabriquer(a, an)
	var nb: int = fab[3][0] + fab[3][1] + fab[3][2]
	_resultat(tri < 400 and nb > 50 and (fab[0] as PackedFloat32Array).size() == fab[3][0] * 16 and (fab[1] as PackedFloat32Array).size() == fab[3][1] * 16 and (fab[2] as PackedFloat32Array).size() == fab[3][2] * 16,
		"Arbres : dessin léger", "%d triangles pour les 3 sortes ; %d arbres prêts à dessiner (conifères %d, feuillus %d, tropicaux %d)" % [tri, nb, fab[3][0], fab[3][1], fab[3][2]])


## Étape 6 : un tronc d'arbre est dur (le vaisseau rebondit doucement, ou s'écrase s'il le tape trop vite).
func _tests_arbres_vol(jeu, p: Dictionary, pres: Vector3) -> void:
	var l = jeu.lumiere
	var v = jeu.vaisseau
	var arbre = l.planete.arbre
	if not arbre.has_method("arbres_autour") or not arbre.a_un_climat():
		_resultat(true, "Arbres : chocs (pas de climat sur cette planète)", "%s : sauté" % p["nom"])
		return
	# une forêt, le plus près possible de pres
	var r: float = l.rayon
	var lieu := PackedFloat64Array()
	var meilleur := -2.0
	for i in 20000:
		var zf := 1.0 - (2.0 * i + 1.0) / 20000.0
		var rf := sqrt(maxf(0.0, 1.0 - zf * zf))
		var d := Vector3(rf * cos(i * 2.39996323), zf, rf * sin(i * 2.39996323))
		if d.dot(pres) <= meilleur:
			continue
		var dd := PackedFloat64Array([d.x, d.y, d.z])
		var lc: PackedFloat64Array = arbre.lieu_climat(dd)
		if lc.size() > 7 and lc[7] > 0.6 and float(arbre.niveau_eau(dd)) < float(arbre.hauteur_sol(dd)) - 1.0:
			lieu = dd
			meilleur = d.dot(pres)
	if lieu.is_empty():
		_resultat(true, "Arbres : chocs (pas de forêt sur cette planète)", "%s : forêts %d %%" % [p["nom"], roundi(100.0 * float(p.get("climat", {}).get("foret", 0.0)))])
		return
	var rr := r + float(arbre.hauteur_sol(lieu))
	var an := PackedFloat64Array([lieu[0] * rr, lieu[1] * rr, lieu[2] * rr])
	var la: PackedFloat64Array = arbre.arbres_autour(an, 80.0, 400)
	# un grand arbre, et la direction d'approche où rien d'autre ne gêne (le plus seul possible)
	var k := -1
	for i in la.size() / 8:
		if la[i * 8 + 3] > 15.0:
			k = i
			break
	if k < 0:
		_resultat(false, "Arbres : chocs", "pas de grand arbre trouvé (%d arbres)" % [la.size() / 8])
		return
	var tp := PackedFloat64Array([an[0] + la[k * 8], an[1] + la[k * 8 + 1], an[2] + la[k * 8 + 2]])
	var up := Vector3(tp[0], tp[1], tp[2]).normalized()
	var e := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	# la physique ne lit que les troncs, et seulement celui-là pour cet essai
	var tous: Callable = v.arbres_locaux
	var seul := PackedFloat64Array()
	seul.resize(8)
	for j in 8:
		seul[j] = la[k * 8 + j]
	seul[0] = tp[0]
	seul[1] = tp[1]
	seul[2] = tp[2]
	v.arbres_locaux = func(autour: PackedFloat64Array, _r: float, _n: int) -> PackedFloat64Array:
		var o := seul.duplicate()
		o[0] -= autour[0]
		o[1] -= autour[1]
		o[2] -= autour[2]
		return o
	# 1. Doucement (1,5 m/s) contre le tronc, à 7 m du sol : il rebondit, sans dégâts
	var res := []
	for vitesse in [1.5, 20.0]:
		v.poser_au_sol(Vector3(lieu[0], lieu[1], lieu[2]), e)
		await _attendre(2)
		# on cherche la distance du premier contact (le vaisseau tourné vers le tronc, nez devant)
		var dist := 25.0
		var contact := -1.0
		while dist > 0.5:
			_placer_pres_arbre(v, tp, up, e, dist, 7.0, 0.0)
			v._arbres_ancre = PackedFloat64Array()
			v._forces_arbres(Basis(v.orientation))
			if v.arbres_touches > 0:
				contact = dist
				break
			dist -= 0.1
		if contact < 0.0:
			res.append("pas de contact trouvé")
			continue
		v._arbres_touches.clear()
		v.ecrase = false
		v.vitesse_impact = 0.0
		var depart: float = contact + (0.3 if vitesse < 5.0 else 6.0)
		_placer_pres_arbre(v, tp, up, e, depart, 7.0, vitesse)
		var touche := false
		for f in 40:
			await _attendre(1)
			touche = touche or v.arbres_touches > 0
		var vr: float = _vitesse_vers_arbre(v, tp, e)
		res.append([touche, bool(v.ecrase), v.vitesse_impact, vr])
	v.arbres_locaux = tous
	v.ecrase = false
	var doux = res[0]
	var fort = res[1]
	var ok_doux: bool = doux is Array and doux[0] and not doux[1] and doux[3] < 0.5
	var ok_fort: bool = fort is Array and fort[0] and fort[1]
	_resultat(ok_doux and ok_fort, "Arbres : un tronc est dur",
		"à 1,5 m/s : %s ; à 20 m/s : %s (limite de la coque %.0f m/s) ; arbre de %.0f m, tronc de %.0f cm" % [
			("touché, écrasé %s, choc %.1f m/s, vitesse vers le tronc après %.1f m/s" % [str(doux[1]), doux[2], doux[3]]) if doux is Array else str(doux),
			("touché, écrasé %s, choc %.1f m/s" % [str(fort[1]), fort[2]]) if fort is Array else str(fort),
			v.choc_max_coque, la[k * 8 + 3], 100.0 * la[k * 8 + 4]])


## Place le vaisseau (nez vers le tronc) à dist m du tronc, à haut m du pied, avec la vitesse vit vers le tronc
## (plus celle du sol, qui tourne avec la planète). tp = pied de l'arbre (repère de la planète).
func _placer_pres_arbre(v, tp: PackedFloat64Array, up: Vector3, e: Vector3, dist: float, haut: float, vit: float) -> void:
	var c := cos(v.angle_planete)
	var s := sin(v.angle_planete)
	var x: float = tp[0] + (up.x * haut + e.x * dist)
	var y: float = tp[1] + (up.y * haut + e.y * dist)
	var z: float = tp[2] + (up.z * haut + e.z * dist)
	# repère de la planète → repère de la physique
	v.px = c * x + s * z
	v.py = y
	v.pz = -s * x + c * z
	var ep := Vector3(c * e.x + s * e.z, e.y, -s * e.x + c * e.z)
	var upp := Vector3(c * up.x + s * up.z, up.y, -s * up.x + c * up.z)
	var w: float = v.omega_planete
	var vs := Vector3(w * v.pz, 0.0, -w * v.px)
	var vv: Vector3 = vs - ep * vit
	v.vx = vv.x
	v.vy = vv.y
	v.vz = vv.z
	v._lire_vitesse()
	# nez (−Z) vers le tronc, haut (+Y) vers le ciel
	v.orientation = Quaternion(Basis(upp.cross(ep).normalized(), upp, ep).orthonormalized())
	v.omega = Vector3.ZERO


func _vitesse_vers_arbre(v, tp: PackedFloat64Array, e: Vector3) -> float:
	var c := cos(v.angle_planete)
	var s := sin(v.angle_planete)
	var ep := Vector3(c * e.x + s * e.z, e.y, -s * e.x + c * e.z)
	var w: float = v.omega_planete
	var rel := Vector3(v.vx, v.vy, v.vz) - Vector3(w * v.pz, 0.0, -w * v.px)
	return -rel.dot(ep)


## ÉTAPE 4 DES PLANÈTES : continents et mers (plaques, niveau de la mer selon l'eau, surface d'eau, physique).
func _tests_mers(jeu, p: Dictionary, lieu_mer: Vector3) -> void:
	var l = jeu.lumiere
	var v = jeu.vaisseau
	var arbre = l.planete.arbre
	if l.niveau_mer < -1.0e29 or lieu_mer == Vector3.ZERO:
		_resultat(false, "Mers de la planète", "%s (%s) : pas de mer trouvée" % [p["nom"], p["type"]])
		return
	# 1. Le niveau de la mer vient de l'eau : le volume sous la mer (mesuré ici, autrement) = l'eau de la planète
	var r: float = l.rayon
	var n := 3000
	var vol := 0.0
	var couvert := 0
	var h_cont := 0.0
	var n_cont := 0
	var h_oc := 0.0
	var n_oc := 0
	for i in n:
		var z := 1.0 - (2.0 * i + 1.0) / n
		var rr := sqrt(maxf(0.0, 1.0 - z * z))
		var d := Vector3(rr * cos(i * 2.39996323), z, rr * sin(i * 2.39996323))
		var h: float = arbre.hauteur_sol(PackedFloat64Array([d.x, d.y, d.z]))
		if h < l.niveau_mer:
			vol += l.niveau_mer - h
			couvert += 1
		var lp: PackedFloat64Array = arbre.lieu_plaques(PackedFloat64Array([d.x, d.y, d.z]))
		if lp[3] > 0.5:
			h_cont += lp[0]
			n_cont += 1
		else:
			h_oc += lp[0]
			n_oc += 1
	vol *= 4.0 * PI * r * r / n
	var voulu: float = Planetes.mers(p)["volume"]
	_resultat(absf(vol / voulu - 1.0) < 0.15 and absf(float(couvert) / n - float(p["part_mer"])) < 0.08,
		"Le niveau de la mer vient de l'eau de la planète", "%s : eau en surface %s m étalée → niveau %.0f m, mer sur %d %% ; volume sous la mer %s m³ (eau : %s m³)" % [
			p["nom"], Planetes._milliers(Planetes.profondeur_eau(p)), l.niveau_mer, roundi(100.0 * float(p["part_mer"])),
			String.num_scientific(snappedf(vol, vol * 1e-3)), String.num_scientific(snappedf(voulu, voulu * 1e-3))])
	# 2. Les plaques : continents hauts, fonds de mer bas (les deux étages de la Terre)
	var hc := h_cont / maxf(n_cont, 1)
	var ho := h_oc / maxf(n_oc, 1)
	_resultat(n_cont > 0 and n_oc > 0 and hc - ho > 3000.0 * float(Planetes.aspect(p)[0]),
		"Plaques : continents et fonds", "%d plaques ; continents %.0f m en moyenne, fonds %.0f m (part continentale %d %%)" % [
			Planetes.mers(p)["plaques"], hc, ho, roundi(100.0 * n_cont / n)])
	# 3. Le dessin : aucun coin sous la surface de l'eau ; des coins posés exactement sur la mer (plate), marqués « eau »
	var sous := 0
	var sur := 0
	var vus := 0
	for f in 20:
		var a0: int = (1 << 5) | f
		for c in 4:
			for c2 in 4:
				var adr: int = ArbreLumiere.adresse_enfant(ArbreLumiere.adresse_enfant(a0, c), c2)
				var co: PackedFloat64Array = arbre.coins_morceau(adr)
				for t in co.size() / 3:
					var rad := Vector3(co[3 * t], co[3 * t + 1], co[3 * t + 2]).length() - r
					vus += 1
					if rad < l.niveau_mer - 1.0:
						sous += 1
					elif absf(rad - l.niveau_mer) < 1.0:
						sur += 1
	_resultat(sous == 0 and sur > vus / 10, "La mer est dessinée (surface plate)",
		"%d coins vus : %d sur la surface de l'eau, %d sous l'eau (0 attendu)" % [vus, sur, sous])
	# 4. Physique : posé sur l'eau, le vaisseau flotte (poussée d'Archimède), sans couler ni s'envoler
	v.poser_au_sol(lieu_mer, Vector3(1.0, 0.0, 0.0))
	jeu.gaz = 0.0
	await _attendre(150)
	var alt: float = v.altitude()
	var vv: float = v.vitesse_verticale()
	_resultat(not v.ecrase and v.dans_eau > 0.05 and v.dans_eau < 0.95 and absf(vv) < 0.5 and alt < 3.0 and alt > -5.0,
		"Le vaisseau flotte sur la mer", "%.0f m d'eau sous lui ; coque mouillée %d %% ; hauteur au-dessus de l'eau %.2f m ; vitesse verticale %.2f m/s (volume de coque %.0f m³, masse %.1f t)" % [
			float(l.niveau_mer) - float(l.hauteur_sol_planete(lieu_mer.x * r, lieu_mer.y * r, lieu_mer.z * r)), roundi(100.0 * v.dans_eau), alt, vv, v.volume_coque(), v.masse / 1000.0])
	# 5. Tomber dans l'eau trop vite : écrasé ; doucement : non
	var haut_v := Vector3(v.px, v.py, v.pz).normalized()
	v.px += haut_v.x * 60.0
	v.py += haut_v.y * 60.0
	v.pz += haut_v.z * 60.0
	v.vx -= haut_v.x * 40.0
	v.vy -= haut_v.y * 40.0
	v.vz -= haut_v.z * 40.0
	v._lire_vitesse()
	v._points_mouilles.clear()
	await _attendre(240)
	var ecrase_vite: bool = v.ecrase
	_resultat(ecrase_vite, "Tomber dans la mer à 40 m/s : écrasé", "écrasé : %s (choc à %.0f m/s, limite %.0f m/s)" % [
		str(ecrase_vite), v.vitesse_impact, v.CHOC_EAU * v.choc_max_coque])
	v.ecrase = false


func _tests_aller_planete() -> void:
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	var g = jeu.galaxie
	var e := {}
	var k := -1
	# étape 4 : de préférence une planète avec des mers et des continents (sinon : rocheuse avec de l'air)
	for avec_mers in [true, false]:
		for x in g.etoiles_autour(g.maison, 15.0, 0.7):
			if x.has("compagnon"):
				continue
			var liste := Planetes.systeme(x, int(g.graine))
			for i in liste.size():
				var q: Dictionary = liste[i]
				if bool(q["sol"]) and float(q["pression"]) > 0.05 and float(q["pression"]) < 20.0 \
						and (not avec_mers or q["type"] == Planetes.TERRE):
					e = x
					k = i
					break
			if k >= 0:
				break
		if k >= 0:
			break
	if k < 0:
		_resultat(false, "Planète rocheuse avec de l'air", "aucune trouvée")
		jeu.queue_free()
		return
	jeu.sauter_vers_planete(String(e["id"]), k)
	await _attendre(5)
	var v = jeu.vaisseau
	var r = jeu.reperes
	var p: Dictionary = r.planete_visitee()
	var alt: float = v.altitude()
	var ok_g: bool = absf(v.gm / Planetes.gm(p) - 1.0) < 1e-9 and absf(v.rayon_planete - Planetes.rayon_m(p)) < 1.0
	_resultat(r.planete_ici == k and ok_g and v.atmosphere != null and alt > float(v.atmosphere.HAUT) * 0.5 and not v.ecrase,
		"Saut d'essai vers une planète", "%s (%s, %.2f Terre, %.2f bar, %.0f °C) : en orbite à %.0f km ; repère : %s" % [p["nom"], p["type"],
			float(p["masse"]), float(p["pression"]), float(p["temperature"]) - 273.15, alt / 1000.0, r.nom_courant()])
	# aller-retour entre le repère de la planète et celui de l'étoile : rien ne bouge
	var x0 := PackedFloat64Array([v.px, v.py, v.pz])
	var xs: PackedFloat64Array = r.planete_vers_sys(v.temps_univers, x0)
	var x1: PackedFloat64Array = r.sys_vers_planete(v.temps_univers, xs)
	var c := Planetes.position(p, v.temps_univers)
	_resultat(_dist(x0, x1) < 1e-3 and absf(_dist(xs, c) - sqrt(v.px * v.px + v.py * v.py + v.pz * v.pz)) < 1e-2,
		"Repère de la planète", "écart aller-retour %s m ; la planète est à %.4f UA de son étoile" % [String.num_scientific(_dist(x0, x1)), Vector3(c[0], c[1], c[2]).length() / Planetes.UA])
	# le dessin : la planète remplace la Terre, avec son air à elle
	var l = jeu.lumiere
	var o := Planetes.optique(p)
	_resultat(l.visite.get("nom", "") == p["nom"] and l.lune == null and absf(l.rayon - Planetes.rayon_m(p)) < 1.0 and l.atmo.rayleigh == o["rayleigh"]
		and not l._planete_maison.visible,
		"La planète est dessinée à la place de la Terre", "rayon %.0f km, air : Rayleigh bleu %s /m (Terre 3.31e-05)" % [l.rayon / 1000.0, String.num_scientific((o["rayleigh"] as Vector3).z)])
	# l'orbite tient (gravité de la planète, marée de l'étoile)
	var a0: float = v.altitude()
	jeu.acc_temps = 1
	await _attendre(60)
	var a1: float = v.altitude()
	_resultat(absf(a1 - a0) < 0.01 * a0 + 2000.0 and r.planete_ici == k, "Orbite autour de la planète", "altitude %.1f km → %.1f km en 60 images" % [a0 / 1000.0, a1 / 1000.0])
	# se poser : sur son sol, sous sa gravité, dans son air
	# en plein jour : sous l'étoile (direction de l'étoile dans le repère tournant de la planète)
	var cs := Planetes.position(p, v.temps_univers)
	var q: PackedFloat64Array = r.sys_axes_vers_planete(PackedFloat64Array([-cs[0], -cs[1], -cs[2]]))
	var ang: float = v.angle_planete
	var midi := Vector3(cos(ang) * q[0] - sin(ang) * q[2], q[1], sin(ang) * q[0] + cos(ang) * q[2]).normalized()
	# étape 4 : sur la terre ferme (pas dans la mer), le plus près possible du midi
	var lieu := (midi + Vector3(0.0, 0.3, 0.0)).normalized()
	var lieu_mer := Vector3.ZERO
	if l.niveau_mer > -1.0e29:
		var terre := Vector3.ZERO
		var meilleur := -2.0
		var meilleur_mer := -2.0
		for i in 6000:
			var zf := 1.0 - (2.0 * i + 1.0) / 6000.0
			var rf := sqrt(maxf(0.0, 1.0 - zf * zf))
			var cand := Vector3(rf * cos(i * 2.39996323), zf, rf * sin(i * 2.39996323))
			var proche := cand.dot(lieu)
			if proche < meilleur and proche < meilleur_mer:
				continue
			var hs: float = l.hauteur_sol_planete(cand.x * l.rayon, cand.y * l.rayon, cand.z * l.rayon)
			if hs > l.niveau_mer + 50.0 and proche > meilleur:
				terre = cand
				meilleur = proche
			if hs < l.niveau_mer - 200.0 and proche > meilleur_mer:
				lieu_mer = cand
				meilleur_mer = proche
		if terre != Vector3.ZERO:
			lieu = terre
	v.poser_au_sol(lieu, Vector3(1.0, 0.0, 0.0))
	jeu.gaz = 0.0
	await _attendre(90)
	var g_sol: float = v.acceleration_ressentie.length()
	var p_air: float = v.pression_air
	var sol_vu: float = l.altitude_oeil
	_resultat(v.au_sol and not v.ecrase and absf(g_sol / float(p["gravite"]) - 1.0) < 0.05 and absf(p_air / (float(p["pression"]) * 1.0e5) - 1.0) < 0.3
		and sol_vu > 0.5 and sol_vu < 10.0,
		"Posé sur la planète", "au sol : %s ; pesanteur %.2f m/s² (planète : %.2f) ; air %.3f bar (sol : %.3f) ; œil à %.1f m du sol dessiné" % [
			str(v.au_sol), g_sol, float(p["gravite"]), p_air / 1.0e5, float(p["pression"]), sol_vu])
	await _tests_mers(jeu, p, lieu_mer)
	await _tests_arbres_vol(jeu, p, lieu)
	# la sauvegarde du vol garde la planète : on s'en va, on recharge, on y est de nouveau, posé
	var d_vol: Dictionary = load("res://scripts/sauvegarde_vol.gd").etat(jeu)
	var alt_avant: float = v.altitude()
	r.sortir_planete(v)
	var raison: String = load("res://scripts/sauvegarde_vol.gd").appliquer(jeu, d_vol)
	_resultat(raison == "" and r.planete_ici == k and absf(v.altitude() - alt_avant) < 0.5 and v.atmosphere != null,
		"Sauvegarde du vol sur la planète", "rechargé : %s ; repère %s ; altitude %.2f m (avant : %.2f m)" % [
			"oui" if raison == "" else raison, r.nom_courant(), v.altitude(), alt_avant])
	await _attendre(10)
	var ciel: Vector3 = l.lux_ciel
	_resultat(ciel.length() > 100.0 and l.atmo.rayon > 0.0 and l.eclairement_vaisseau > 100.0, "Le ciel de la planète", "en plein jour : étoile %.0f lux sur le vaisseau, ciel %.0f / %.0f / %.0f lux (rouge, vert, bleu) ; type %s" % [l.eclairement_vaisseau, ciel.x, ciel.y, ciel.z, p["type"]])
	# repartir loin : on revient au repère de l'étoile, le dessin aussi
	var rin: float = r.rayon_entree_planete
	v.placer_en_orbite(rin * 1.5)
	await _attendre(5)
	_resultat(r.planete_ici == -1 and l.visite.is_empty() and v.atmosphere == null and v.rayon_planete == 0.0,
		"Quitter la planète", "à %.0f km : repère %s" % [rin * 1.5 / 1000.0, r.nom_courant()])
	# et rentrer à la maison : la Terre et la Lune reviennent
	r.revenir_maison(v)
	v.placer_en_orbite(400000.0)
	await _attendre(5)
	_resultat(r.a_la_maison() and l.lune != null and l.planete == l._planete_maison and l._planete_maison.visible and absf(l.rayon - 6.371e6) < 1.0,
		"Retour à la maison", "Terre et Lune dessinées de nouveau")
	jeu.queue_free()
	await _attendre(3)


# =====================================================================
# ASTÉROÏDES ET CEINTURES (06/12/2026, étapes A et B)
# =====================================================================
## Une étoile proche avec une ceinture principale (et ses trous de Kirkwood).
func _systeme_avec_ceinture(g) -> Array:
	for x in g.etoiles_autour(g.maison, 40.0, 0.7):
		if x.has("compagnon"):
			continue
		var pl := Planetes.systeme(x, int(g.graine))
		var s := Asteroides.du_systeme(x, pl, int(g.graine))
		for c in s["ceintures"]:
			if c["genre"] == "principale" and not (c["trous"] as Array).is_empty():
				return [x, pl, s]
	return []


func _tests_asteroides() -> void:
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	var trouve := _systeme_avec_ceinture(g)
	if trouve.is_empty():
		_resultat(false, "Système avec une ceinture", "aucun dans 40 pc")
		return
	var e: Dictionary = trouve[0]
	var pl: Array = trouve[1]
	var s: Dictionary = trouve[2]
	var c: Dictionary = s["ceintures"][0]
	var gk: Dictionary = pl[int(c["geante"])]
	var ag := float(gk["a"])
	var t0: Dictionary = c["trous"][0]
	var res: String = t0["resonance"]
	var p_ := float(res.get_slice(":", 0))
	var q_ := float(res.get_slice(":", 1))
	_resultat(absf(float(t0["a"]) / ag - pow(q_ / p_, 2.0 / 3.0)) < 1e-9 and float(c["a_min"]) >= ag * pow(0.25, 2.0 / 3.0) - 1e-9
		and float(c["a_max"]) <= ag * pow(0.5, 2.0 / 3.0) + 1e-9,
		"Ceinture et trous de Kirkwood", "%s : ceinture de %.2f à %.2f UA, géante à %.2f UA ; trou %s à %.3f UA (= a × (%d/%d)^(2/3))" % [
			e["nom"], c["a_min"], c["a_max"], ag, res, t0["a"], int(q_), int(p_)])
	# le trou est presque vide, la ceinture à côté non
	var plan: Vector3 = c["plan"]
	var ex := (Vector3.RIGHT - plan * plan.x).normalized()
	var at := float(t0["a"]) * Planetes.UA
	var a_cote := at + 6.0 * float(t0["largeur"]) * Planetes.UA
	var d_trou := Asteroides.densite(c, PackedFloat64Array([ex.x * at, ex.y * at, ex.z * at]), 1000.0)
	var d_cote := Asteroides.densite(c, PackedFloat64Array([ex.x * a_cote, ex.y * a_cote, ex.z * a_cote]), 1000.0)
	_resultat(d_trou < 0.1 * d_cote and d_cote > 0.0, "Le trou de Kirkwood est vide", "densité dans le trou : %s du reste" % Planetes._court(d_trou / d_cote))
	# une vraie ceinture est presque vide
	var esp := Asteroides.espacement(c, 1000.0)
	var esp10 := Asteroides.espacement(c, 10.0)
	_resultat(esp > 1.0e8 and esp10 > 5.0e6, "Une ceinture est presque vide",
		"entre deux cailloux de plus de 1 km : %s ; de plus de 10 m : %s" % [Asteroides._distance(esp), Asteroides._distance(esp10)])
	# les gros astéroïdes : du plus gros au plus petit, tas de gravats sous 10 km, lents, troyens à 60°
	var asts: Array = s["asteroides"]
	var ordre := true
	var gravats_ok := true
	var n_gravats := 0
	for k in asts.size():
		var a: Dictionary = asts[k]
		if bool(a["gravats"]):
			n_gravats += 1
			gravats_ok = gravats_ok and float(a["jour"]) >= Asteroides.ROTATION_MIN and float(a["densite"]) < 2700.0 \
				and float(a["v_liberation"]) < 0.01
	for k in range(1, 4):
		ordre = ordre and float(asts[k]["diametre"]) < float(asts[k - 1]["diametre"])
	_resultat(ordre and gravats_ok and n_gravats >= 1, "Gros astéroïdes et tas de gravats",
		"%s (%s km), %s (%s km)… ; %d tas de gravats, tous plus lents que 2,2 h, vitesse de libération < 10 m/s" % [
			asts[0]["nom"], Planetes._milliers(float(asts[0]["diametre"]) / 1000.0), asts[1]["nom"],
			Planetes._milliers(float(asts[1]["diametre"]) / 1000.0), n_gravats])
	var troyen := {}
	for a in asts:
		if a["type"] == Asteroides.TROYEN and String(a["ceinture"]).begins_with("troyens L4 de " + String(gk["nom"])):
			troyen = a
	if not troyen.is_empty():
		var tt := 1.0e8
		var pg := Planetes.position(gk, tt)
		var pt := Planetes.position(troyen, tt)
		var vg := Vector3(pg[0], pg[1], pg[2]).normalized()
		var vt := Vector3(pt[0], pt[1], pt[2]).normalized()
		var ang := rad_to_deg(vg.signed_angle_to(vt, gk["normale"]))
		_resultat(ang > 40.0 and ang < 80.0, "Troyen 60° devant sa géante", "%s : %.1f° devant %s (après 3 ans)" % [troyen["nom"], ang, gk["nom"]])
	# les cailloux autour du vaisseau : toujours les mêmes, chacun à la vitesse de son orbite
	var mid := 0.5 * (float(c["a_min"]) + float(c["a_max"])) * Planetes.UA
	var x := PackedFloat64Array([ex.x * mid, ex.y * mid, ex.z * mid])
	var gm := float(pl[0]["gm_etoile"])
	var t1 := Time.get_ticks_usec()
	var v1 := Asteroides.voisins(s["ceintures"], x, 5000.0, 0.0, gm, 7)
	var ms := (Time.get_ticks_usec() - t1) / 1000.0
	var v2 := Asteroides.voisins(s["ceintures"], x, 5000.0, 0.0, gm, 7)
	var meme := v1.size() == v2.size() and (v1.is_empty() or _dist(v1[0]["p"], v2[0]["p"]) == 0.0)
	var vit_ok := true
	for q in v1:
		var pq: PackedFloat64Array = q["p"]
		var rq := Vector3(pq[0], pq[1], pq[2])
		var rp := (rq - plan * rq.dot(plan)).length()
		vit_ok = vit_ok and absf((q["v"] as Vector3).length() / sqrt(gm / rp) - 1.0) < 0.01
	_resultat(meme and vit_ok and not v1.is_empty() and float(v1[0]["distance"]) > 1.0e6, "Cailloux autour du vaisseau",
		"%d cailloux de plus de 10 m trouvés en %.1f ms ; le plus proche : %s à %s ; vitesse de leur orbite" % [v1.size(), ms,
			Asteroides._distance(float(v1[0]["diametre"])) if not v1.is_empty() else "-", Asteroides._distance(float(v1[0]["distance"])) if not v1.is_empty() else "-"])
	# la carte du système : les ceintures et les gros astéroïdes, avec leurs fiches
	var corps := CarteSysteme.corps_galaxie(e, pl, s)
	var n_c := 0
	var n_a := 0
	var fiche_c := ""
	for k in corps.size():
		if corps[k]["genre"] == "ceinture":
			n_c += 1
			if fiche_c == "":
				fiche_c = corps[k]["fiche"]
		elif corps[k]["genre"] == "asteroide":
			n_a += 1
	_resultat(n_c == (s["ceintures"] as Array).size() and n_a == asts.size() and fiche_c.contains("Kirkwood"), "Ceintures sur la carte",
		"%d ceintures, %d astéroïdes ; %s" % [n_c, n_a, fiche_c.replace("\n", " | ").left(200)])


func _tests_aller_asteroide() -> void:
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	var g = jeu.galaxie
	var trouve := _systeme_avec_ceinture(g)
	if trouve.is_empty():
		jeu.queue_free()
		return
	var e: Dictionary = trouve[0]
	var pl: Array = trouve[1]
	var s: Dictionary = trouve[2]
	# le plus petit astéroïde de la ceinture principale (quelques centaines de m)
	var ka := -1
	for k in (s["asteroides"] as Array).size():
		var a: Dictionary = s["asteroides"][k]
		if a["ceinture"] == "ceinture principale" and (ka < 0 or float(a["diametre"]) < float(s["asteroides"][ka]["diametre"])):
			ka = k
	var k := pl.size() + ka
	jeu.sauter_vers_planete(String(e["id"]), k)
	await _attendre(5)
	var v = jeu.vaisseau
	var r = jeu.reperes
	var l = jeu.lumiere
	var p: Dictionary = r.planete_visitee()
	_resultat(r.planete_ici == k and Asteroides.est_asteroide(p) and absf(v.gm / Planetes.gm(p) - 1.0) < 1e-9 and l.visite.get("nom", "") == p["nom"]
		and not v.ecrase and v.altitude() > 0.0,
		"Saut vers un astéroïde", "%s (%s, %s m) : à %.0f m de son sol ; dessiné : %s" % [p["nom"], p["forme"], Planetes._milliers(float(p["diametre"])),
			v.altitude(), str(l.visite.get("nom", "") == p["nom"])])
	# ses bosses : bien plus marquées qu'une planète (patate), mais le sol dessiné est celui de la physique
	var hmin := INF
	var hmax := -INF
	for i in 400:
		var zf := 1.0 - (2.0 * i + 1.0) / 400.0
		var rf := sqrt(maxf(0.0, 1.0 - zf * zf))
		var d := Vector3(rf * cos(i * 2.39996323), zf, rf * sin(i * 2.39996323))
		var h: float = l.hauteur_sol_planete(d.x * l.rayon, d.y * l.rayon, d.z * l.rayon)
		hmin = minf(hmin, h)
		hmax = maxf(hmax, h)
	var bosses: float = (hmax - hmin) / l.rayon
	_resultat(bosses > 0.15 and bosses < 1.2, "Forme de patate", "bosses de %.0f %% de son rayon (%.0f m à %.0f m)" % [100.0 * bosses, hmin, hmax])
	# se poser : la pesanteur est minuscule
	# (à cette pesanteur, le vaisseau met une dizaine de secondes à descendre le dernier centimètre : on vérifie
	# qu'il reste là, sans rebondir vers l'espace)
	v.poser_au_sol(Vector3(0.3, 0.9, 0.2).normalized(), Vector3(1.0, 0.0, 0.0))
	jeu.gaz = 0.0
	var alt0: float = v.altitude()
	await _attendre(120)
	var dalt: float = v.altitude() - alt0
	var vv: float = v.vitesse_verticale()
	_resultat(not v.ecrase and absf(dalt) < 0.3 and absf(vv) < 0.05, "Posé sur l'astéroïde",
		"reste posé : bouge de %.3f m en 2 s (vitesse verticale %.4f m/s) ; pesanteur : %s" % [dalt, vv, Asteroides.pesanteur_texte(float(p["gravite"]))])
	# repartir d'un petit saut : 2 fois sa vitesse de libération suffit à le quitter pour toujours
	var vlib := float(p["v_liberation"]) * 1000.0
	var hd := Vector3(v.px, v.py, v.pz).normalized()
	v.au_sol = false
	v.placer_en_orbite(v.rayon_planete * 0.6)
	v.px = hd.x * v.rayon_planete * 1.6
	v.py = hd.y * v.rayon_planete * 1.6
	v.pz = hd.z * v.rayon_planete * 1.6
	var w := Vector3(v.px, v.py, v.pz).normalized() * vlib * 2.0
	v.vx = w.x
	v.vy = w.y
	v.vz = w.z
	v._lire_vitesse()
	var o: Dictionary = v.orbite()
	_resultat(o["apo"] == INF, "Un saut suffit pour partir", "vitesse de libération %s : à %s, on s'en va pour toujours" % [
		Asteroides.vitesse_texte(vlib), Asteroides.vitesse_texte(2.0 * vlib)])
	# la ceinture : quitter l'astéroïde, se placer au milieu de la ceinture, le caillou le plus proche
	var c: Dictionary = s["ceintures"][0]
	r.sortir_planete(v)
	var plan: Vector3 = c["plan"]
	var ex := (Vector3.RIGHT - plan * plan.x).normalized()
	var mid := 0.5 * (float(c["a_min"]) + float(c["a_max"])) * Planetes.UA
	v.px = ex.x * mid
	v.py = ex.y * mid
	v.pz = ex.z * mid
	var ch: Dictionary = r.champ_asteroides(v)
	var vois: Array = ch.get("voisins", [])
	_resultat(not ch.is_empty() and ch["ceinture"]["nom"] == c["nom"] and not vois.is_empty() and float(vois[0]["distance"]) > 1.0e5,
		"Dans la ceinture", "%s ; %s" % [String(ch.get("ceinture", {}).get("nom", "?")), jeu._ligne_ceinture() if ch.size() > 0 else ""])
	jeu.queue_free()
	await _attendre(3)


# =====================================================================
# Étape C du chantier des astéroïdes : les anneaux des géantes
# =====================================================================

## [étoile, planètes, indice] d'une géante dont les anneaux sont du genre voulu, à moins de 40 pc.
func _geante_anneaux(g, genre: String) -> Array:
	for x in g.etoiles_autour(g.maison, 40.0, 0.7):
		if x.has("compagnon"):
			continue
		var pl := Planetes.systeme(x, int(g.graine))
		Asteroides.du_systeme(x, pl, int(g.graine))
		for k in pl.size():
			var an: Dictionary = pl[k].get("anneaux", {})
			if not an.is_empty() and String(an["genre"]) == genre:
				return [x, pl, k]
	return []


func _tests_anneaux() -> void:
	var g = Galaxie.creer(Galaxie.VOIE_LACTEE)
	# qui en a : toutes les géantes, jamais les planètes à sol
	var n_geantes := 0
	var n_avec := 0
	var sol_sans := true
	var genres := {}
	var roche_ok := true
	for x in g.etoiles_autour(g.maison, 15.0, 0.7):
		var pl := Planetes.systeme(x, int(g.graine))
		Asteroides.du_systeme(x, pl, int(g.graine))
		for p in pl:
			var an: Dictionary = p.get("anneaux", {})
			if bool(p["sol"]):
				sol_sans = sol_sans and an.is_empty()
			elif float(p["masse"]) >= 10.0:
				n_geantes += 1
				if not an.is_empty():
					n_avec += 1
					genres[an["genre"]] = int(genres.get(an["genre"], 0)) + 1
					roche_ok = roche_ok and float(an["r_int"]) > Planetes.rayon_m(p) and float(an["r_ext"]) < 1.25 * float(an["roche"]) \
						and float(an["r_ext"]) > float(an["r_int"])
	_resultat(n_geantes > 0 and n_avec == n_geantes and sol_sans and roche_ok, "Anneaux : toutes les géantes, sous la limite de Roche",
		"%d géantes à moins de 15 pc, %d avec anneaux %s ; aucune planète à sol n'en a ; tous entre la planète et ~la limite de Roche" % [n_geantes, n_avec, str(genres)])
	var t := _geante_anneaux(g, Anneaux.GLACE)
	if t.is_empty():
		_resultat(false, "Géante aux anneaux de glace", "aucune à moins de 40 pc")
		return
	var p: Dictionary = t[1][t[2]]
	var an: Dictionary = p["anneaux"]
	var rp := Planetes.rayon_m(p)
	# même graine, mêmes anneaux
	var pl2 := Planetes.systeme(t[0], int(g.graine))
	var an2 := Anneaux.de_planete(pl2[t[2]], int(g.graine))
	_resultat(an2["profil"] == an["profil"] and float(an2["r_ext"]) == float(an["r_ext"]), "Anneaux : même graine, mêmes anneaux",
		"%s : %s" % [p["nom"], Anneaux.fiche(an).get_slice("\n", 1)])
	# le vide principal (division de Cassini) : presque rien dedans, de la matière de chaque côté
	var v0: Dictionary = an["vides"][0]
	var t_dans := Anneaux.tau(an, float(v0["a"]))
	var t_cote := maxf(Anneaux.tau(an, float(v0["a"]) - 2.0 * float(v0["largeur"])), Anneaux.tau(an, float(v0["a"]) + 2.0 * float(v0["largeur"])))
	var res_ok := true
	var lune_res := ""
	for l in p.get("lunes", []):
		if String(v0["nom"]).contains(String(l["nom"])):
			res_ok = absf(float(v0["a"]) / (float(l["distance"]) * pow(0.5, 2.0 / 3.0)) - 1.0) < 1e-9
			lune_res = " = a(%s) × (1/2)^(2/3)" % l["nom"]
	_resultat(t_dans < 0.15 * t_cote and res_ok, "Anneaux : la division est vide",
		"%s à %s km%s : τ = %s dedans, %s à côté" % [v0["nom"], Planetes._milliers(float(v0["a"]) / 1000.0), lune_res,
			Planetes._court(t_dans), Planetes._court(t_cote)])
	# masse : comme Saturne (1,5·10¹⁹ kg), à un facteur 10 près
	_resultat(float(an["masse"]) > 1.0e18 and float(an["masse"]) < 3.0e20, "Anneaux de glace : masse comme Saturne",
		"%s kg (Saturne : 1,5·10^19 kg)" % str(float(an["masse"])))
	# lumière : vu de dessous, un anneau épais (τ = 4) est noir, un anneau clair (τ = 0,1) laisse passer
	var lit := Anneaux.i_sur_f(an, 2.0, 0.4, 0.5, true, 0.9)
	var dessous_epais := Anneaux.i_sur_f(an, 4.0, 0.4, 0.5, false, 0.9)
	var dessous_clair := Anneaux.i_sur_f(an, 0.1, 0.4, 0.5, false, 0.9)
	_resultat(lit > 0.1 and dessous_clair > 3.0 * dessous_epais, "Anneaux : lumière d'en dessus et d'en dessous",
		"I/F éclairé (τ 2) %s ; de dessous : τ 4 → %s, τ 0,1 → %s (comme les anneaux B et C de Saturne)" % [
			Planetes._court(lit), Planetes._court(dessous_epais), Planetes._court(dessous_clair)])
	# ce que voit l'œil : verticalement, la part cachée vaut 1 − e^(−τ)
	var n := Vector3.UP
	var r_mi := 0.5 * (float(an["r_int"]) + float(an["r_ext"]))
	var tm := Anneaux.tau(an, Vector3(r_mi, 0.0, 0.0).length())   # (les Vector3 sont en 32 bits)
	var vu: Array = Anneaux.vu(an, Vector3(r_mi, 1.0e6, 0.0), Vector3.DOWN, n, Vector3(0.6, 0.8, 0.0), 1.0e4)
	var vu_ombre: Array = Anneaux.vu(an, Vector3(-r_mi, 1.0e6, 0.0), Vector3.DOWN, n, Vector3(1.0, 0.05, 0.0).normalized(), 1.0e4)
	_resultat(absf(float(vu[1]) - (1.0 - exp(-tm))) < 1e-3 and float(vu[0]) > 0.0 and absf(float(vu[2]) - 1.0e6) < 1.0
		and float(vu_ombre[0]) == 0.0 and float(vu_ombre[1]) > 0.0, "Anneaux : part cachée et ombre de la planète",
		"vu de haut à %s km : cache %s (τ %s), %s cd/m² ; derrière la planète (dans son ombre) : noir" % [
			Planetes._milliers(r_mi / 1000.0), Planetes._court(float(vu[1])), Planetes._court(tm), Planetes._court(float(vu[0]))])
	# de près : les blocs autour de l'œil, fixes dans le repère qui tourne avec eux
	var d = AnneauxDessin.new()
	add_child(d)
	d.regler(an, 5, Planetes.gm(p), rp)
	var k_max := 0
	var prof: PackedFloat32Array = an["profil"]
	for k in prof.size():
		if prof[k] > prof[k_max]:
			k_max = k
	var r_b := float(an["r_int"]) + (k_max + 0.5) / prof.size() * (float(an["r_ext"]) - float(an["r_int"]))
	var oeil := PackedFloat64Array([r_b, 0.0, 0.0])
	d.mettre_a_jour(Vector3(-r_b, 0.0, 0.0), Basis.IDENTITY, oeil, 0.0, 1.0e4, Vector3(0.6, 0.8, 0.0))
	var nb1: int = d.nb_blocs
	var c0: Dictionary = d.classes[0]
	var xf1: Transform3D = (c0["mmi"] as MultiMeshInstance3D).transform
	# 10 s plus tard, l'œil a suivi l'orbite des blocs : il les voit à la même place
	var om := sqrt(Planetes.gm(p) / (r_b * r_b * r_b))
	var ang := om * 10.0
	var oeil2 := PackedFloat64Array([r_b * cos(ang), 0.0, -r_b * sin(ang)])
	d.mettre_a_jour(Vector3(-oeil2[0], 0.0, -oeil2[2]), Basis.IDENTITY, oeil2, 10.0, 1.0e4, Vector3(0.6, 0.8, 0.0))
	var xf2: Transform3D = (c0["mmi"] as MultiMeshInstance3D).transform
	var dans_couche := float(an["epaisseur"]) / 2.0
	_resultat(nb1 > 200 and nb1 < 6000 and d.nb_blocs == nb1 and xf1.origin.distance_to(xf2.origin) < 0.5,
		"Anneaux : blocs de glace autour de l'œil",
		"dans l'anneau (τ %s, couche de ±%s m) : %d blocs dessinés, de 2 cm à 5 m ; 10 s plus tard sur l'orbite des blocs : décalés de %s m" % [
			Planetes._court(d.tau_ici), Planetes._court(dans_couche), nb1, Planetes._court(xf1.origin.distance_to(xf2.origin))])
	d.queue_free()


func _tests_aller_anneaux() -> void:
	var jeu = load("res://scenes/jeu.tscn").instantiate()
	add_child(jeu)
	await _attendre(10)
	var g = jeu.galaxie
	var t := _geante_anneaux(g, Anneaux.GLACE)
	if t.is_empty():
		jeu.queue_free()
		return
	jeu.sauter_vers_planete(String(t[0]["id"]), int(t[2]))
	await _attendre(5)
	var l = jeu.lumiere
	var p: Dictionary = jeu.reperes.planete_visitee()
	var an: Dictionary = p.get("anneaux", {})
	var ok: bool = l.anneaux != null and not an.is_empty() and l.anneaux.an == an
	# le vaisseau au milieu de l'anneau le plus épais : les blocs apparaissent
	var v = jeu.vaisseau
	var r_b := 0.0
	var tmax := 0.0
	var prof: PackedFloat32Array = an["profil"]
	for k in prof.size():
		if prof[k] > tmax:
			tmax = prof[k]
			r_b = float(an["r_int"]) + (k + 0.5) / prof.size() * (float(an["r_ext"]) - float(an["r_int"]))
	v.px = r_b
	v.py = 0.0
	v.pz = 0.0
	var vit := sqrt(Planetes.gm(p) / r_b)
	v.vx = 0.0
	v.vy = 0.0
	v.vz = -vit
	v._lire_vitesse()
	await _attendre(5)
	var nb: int = l.anneaux.nb_blocs if l.anneaux else 0
	_resultat(ok and nb > 100, "Jeu : les anneaux de la géante visitée",
		"%s : anneaux dessinés ; dans l'anneau B (τ %s), %d blocs de glace autour du vaisseau" % [p["nom"], Planetes._court(tmax), nb])
	jeu.queue_free()
	await _attendre(2)
