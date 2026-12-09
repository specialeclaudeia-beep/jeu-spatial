extends RefCounted
## VAISSEAUX VARIÉS construits comme dans l'atelier (05/12/2026), pour vérifier que R-7 s'adapte à CHAQUE vaisseau
## que Gwenaël crée, pas seulement au chasseur : on part d'un « Nouveau vaisseau » vide (le cockpit), puis on pose
## avec l'Édition de l'atelier, au hasard d'une graine : une charge (boîte de 0,3 à 6 t, pas forcément au milieu),
## de 1 à 6 moteurs de levage (parfois posés en symétrie : « … gauche » / « … droite »), parfois un moteur ionique
## vers l'arrière, des propulseurs d'orientation (tangage, lacet, roulis : tous, une partie, ou aucun), un ordinateur
## et des capteurs (centrale de navigation toujours ; radar, gyroscope, accéléromètre, baromètre selon la graine).
## La poussée des moteurs de levage est choisie pour porter 1,6 à 2,6 fois le poids.
##
## construire(graine) → {"plan": Plan, "description": texte court} ; le plan n'est pas enregistré.

const Plan = preload("res://scripts/atelier/plan.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const DOSSIER := "user://banc_vaisseaux_varies/"
const MASSE_COCKPIT := 1000.0     # environ (le vrai chiffre vient du plan, la marge de poussée couvre l'écart)


static func construire(graine: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = graine
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var c: Dictionary = Edition.creer_nouveau("Varie %d" % graine, "", DOSSIER)
	var ed = Edition.new(JSON.parse_string(FileAccess.get_file_as_string(String(c["chemin"]))), String(c["chemin"]))
	DirAccess.remove_absolute(String(c["chemin"]))
	var desc := PackedStringArray()
	# la charge : une boîte lourde, un peu décalée
	var charge := r.randf_range(300.0, 6000.0)
	var pc := Vector3(r.randf_range(-0.6, 0.6), r.randf_range(-0.2, 0.4), r.randf_range(-1.5, 2.5))
	ed.ajouter("boite", {"masse_kg": snappedf(charge, 1.0), "largeur_m": 1.2, "hauteur_m": 0.8, "longueur_m": 1.6}, Transform3D(Basis.IDENTITY, pc), "")
	desc.append("charge %d kg" % int(charge))
	# les moteurs de levage
	var n: int = [1, 2, 2, 3, 3, 4, 4, 4, 5, 6][r.randi_range(0, 9)]
	var marge := r.randf_range(1.6, 2.6)
	var masse_est := MASSE_COCKPIT + charge
	var kn := clampf(masse_est * 9.81 * marge / n / 1000.0 * 1.25, 10.0, 120.0)
	kn = snappedf(kn, 2.5)
	# autour du centre de gravité (sans les moteurs), comme le ferait quelqu'un qui équilibre son vaisseau
	var cg: Vector3 = VaisseauPhysique.new(ed.plan()).centre_gravite
	var places := []
	if n == 1:
		places.append([Vector3(cg.x, -0.6, cg.z), false])
	elif n == 2 and r.randf() < 0.5:
		places.append([Vector3(r.randf_range(1.0, 2.5), -0.6, cg.z + r.randf_range(-0.2, 0.2)), true])    # une paire gauche / droite
	elif n == 2:
		var d1 := r.randf_range(1.5, 3.0)
		var d2 := r.randf_range(1.5, 3.0)
		places.append([Vector3(cg.x, -0.6, cg.z - d1), false])                  # un devant, un derrière
		places.append([Vector3(cg.x, -0.6, cg.z + d2), false])
	else:
		var a0 := r.randf_range(0.0, TAU)
		var sym := r.randf() < 0.5 and n % 2 == 0
		for i in (n / 2 if sym else n):
			var ang := a0 + TAU * i / (n / 2 if sym else n) + r.randf_range(-0.3, 0.3)
			var rayon := r.randf_range(1.2, 3.0)
			var p := Vector3(cg.x + rayon * cos(ang), -0.6, cg.z + rayon * sin(ang))
			if sym:
				p.x = maxf(absf(p.x - cg.x), 0.8)
			places.append([p, sym])
	for p in places:
		ed.ajouter("moteur_levage", {"poussee_kn": kn}, Transform3D(Basis.IDENTITY, p[0]), "", "", bool(p[1]))
	desc.append("%d moteurs de levage de %s kN" % [n, str(kn)])
	if r.randf() < 0.4:
		ed.ajouter("moteur_ionique", {"poussee_kn": 100.0}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 4.2)), "")
		desc.append("un moteur ionique")
	# les propulseurs d'orientation (ils soufflent le long de leur −Y local)
	var rcs := r.randi_range(0, 3)     # 0 aucun, 1 tangage seulement, 2 tangage + roulis, 3 les trois axes
	var kn_rcs := snappedf(clampf(masse_est / 1500.0 * 3.0, 1.0, 20.0), 0.5)
	if rcs >= 1:
		for z in [-3.2, 3.6]:
			ed.ajouter("propulseur", {"poussee_kn": kn_rcs}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.7, z)), "")
			ed.ajouter("propulseur", {"poussee_kn": kn_rcs}, Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, -0.7, z)), "")
	if rcs >= 2:
		ed.ajouter("propulseur", {"poussee_kn": kn_rcs}, Transform3D(Basis.IDENTITY, Vector3(2.5, 0.3, 0.5)), "", "", true)
		ed.ajouter("propulseur", {"poussee_kn": kn_rcs}, Transform3D(Basis(Vector3.RIGHT, PI), Vector3(2.5, -0.3, 0.5)), "", "", true)
	if rcs >= 3:
		for z in [-3.2, 3.6]:
			ed.ajouter("propulseur", {"poussee_kn": kn_rcs}, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(-0.6, 0.0, z)), "")
			ed.ajouter("propulseur", {"poussee_kn": kn_rcs}, Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3(0.6, 0.0, z)), "")
	desc.append(["sans propulseur d'orientation", "propulseurs de tangage", "propulseurs de tangage et de roulis", "propulseurs sur les 3 axes"][rcs])
	# l'ordinateur et les capteurs
	ed.ajouter("ordinateur", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 1.8)), "")
	ed.ajouter("centrale_navigation", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.0)), "")
	var noms := PackedStringArray(["nav"])
	if r.randf() < 0.7:
		ed.ajouter("altimetre_radar", {}, Transform3D(Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD), Vector3(0.0, -0.75, 0.5)), "")
		noms.append("radar")
	if r.randf() < 0.75:
		ed.ajouter("gyroscope", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.4)), "")
		noms.append("gyro")
	if r.randf() < 0.4:
		ed.ajouter("accelerometre", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)), "")
		noms.append("accel")
	if r.randf() < 0.3:
		ed.ajouter("barometre", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 1.6)), "")
		noms.append("baro")
	desc.append("capteurs " + ", ".join(noms))
	ed.cabler_d_office()   # (09/12 : HELIOS-9 passe par des câbles : batterie, ordinateur de bord et fils d'office)
	return {"plan": ed.plan(), "description": ", ".join(desc), "rcs": rcs, "capteurs": noms}
