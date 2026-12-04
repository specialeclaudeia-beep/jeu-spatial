extends Node
## Tests de la GALAXIE (fil « Créer la galaxie du jeu », 04/12/2026) : scripts/galaxie/.
## Ligne de commande :
##   Godot_console.exe --headless --path . res://scenes/tests_galaxie.tscn

const Galaxie = preload("res://scripts/galaxie/galaxie.gd")
const CarteGalaxie = preload("res://scripts/galaxie/carte_galaxie.gd")
const Partie = preload("res://scripts/partie.gd")
const Reperes = preload("res://scripts/physique/reperes.gd")
const CielGalaxie = preload("res://scripts/galaxie/ciel_galaxie.gd")

var reussis := 0
var rates := 0


func _ready() -> void:
	_tests_modele()
	_tests_etoiles()
	_tests_mouvement()
	_tests_inventees()
	await _tests_choix_et_carte()
	_tests_systemes()
	await _tests_saut_en_jeu()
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
		if not x.has("compagnon") and String(x["type"]).begins_with("naine"):
			e = x
			break
	jeu.ouvrir_carte_galaxie()
	await _attendre(2)
	jeu.carte_galaxie.choisir(e)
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
