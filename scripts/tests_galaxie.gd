extends Node
## Tests de la GALAXIE (fil « Créer la galaxie du jeu », 04/12/2026) : scripts/galaxie/.
## Ligne de commande :
##   Godot_console.exe --headless --path . res://scenes/tests_galaxie.tscn

const Galaxie = preload("res://scripts/galaxie/galaxie.gd")

var reussis := 0
var rates := 0


func _ready() -> void:
	_tests_modele()
	_tests_etoiles()
	_tests_mouvement()
	_tests_inventees()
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
		var d := _dist(e["p"], g1.maison)
		if d < Galaxie.VIDE_AUTOUR_DU_SOLEIL:
			trop_pres += 1
		if float(e["magnitude_absolue"]) + 5.0 * log(d / 10.0) / log(10.0) <= 6.5:
			trop_brillante += 1
	_resultat(trop_pres == 0 and trop_brillante == 0 and pres.size() > 500, "Le vrai ciel près du Soleil",
		"%d étoiles inventées dans 15 pc, aucune à moins de 4,3 al ni visible à l'œil nu" % pres.size())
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
