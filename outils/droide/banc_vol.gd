extends SceneTree
## BANC DE VOL des pilotes automatiques écrits en HEL-Lang (par R-7 ou à la main) : le programme est installé sur
## l'ordinateur de bord d'un vrai vaisseau de la physique du jeu (chasseur, planète de 600 km, g = 9,81), avec des
## capteurs posés comme dans l'atelier (centrale de navigation nav1, altimètre radar radar1 sous le ventre,
## gyroscope gyro1, accéléromètre accel1). On vole, puis on regarde si le programme a VRAIMENT fait le travail.
## Le stabilisateur du jeu (touche T) est en marche, comme pour un pilote : il ne touche pas aux propulseurs du
## programme. Aucune aide : les propulseurs pris par le programme poussent seulement ce que le programme demande.
##
## Usage : godot --headless --path . -s outils/droide/banc_vol.gd -- essais.jsonl resultats.jsonl
##         (une ligne sans « programme » mais avec « sortie » = la réponse d'un modèle : on en tire le code)
##   -- preparer banc_pilote.json demandes.jsonl : les grosses tâches du banc, avec la consigne que R-7 a dans le
##         jeu pour CE vaisseau (appareils, capteurs, fiche de vol calculée par la physique), pour evaluer_banc.py
## Une ligne d'essais.jsonl : {"programme": "...", "epreuve": "stationnaire" | "poser" | "monter" | "stabiliser",
##   "cible": nombre (altitude visée en m, ou vitesse de descente), "depart": altitude de départ (m), "duree": s}
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const OrdinateursBord = preload("res://scripts/helios9/ordinateurs_bord.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const Edition = preload("res://scripts/atelier/edition.gd")
const GM := 9.81 * 600000.0 * 600000.0
const R := 600000.0
const PAS := 1.0 / 120.0
const DOSSIER := "user://banc_vol_programmes"
const DroideHel = preload("res://scripts/droide_hel.gd")


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a[0] == "preparer":
		preparer(a[1], a[2])
		quit()
		return
	var entree := FileAccess.open(a[0], FileAccess.READ)
	var sortie := FileAccess.open(a[1], FileAccess.WRITE)
	var reussis := 0
	var total := 0
	while not entree.eof_reached():
		var l := entree.get_line()
		if l.strip_edges() == "":
			continue
		var e: Dictionary = JSON.parse_string(l)
		var r := voler(e)
		e["vol"] = r
		total += 1
		reussis += 1 if bool(r["reussi"]) else 0
		print("%s %s : %s" % ["[OK]   " if r["reussi"] else "[RATÉ] ", e.get("epreuve", "?"), r["bilan"]])
		sortie.store_line(JSON.stringify(e))
	print("BANC DE VOL : %d / %d réussis" % [reussis, total])
	quit()


func preparer(chemin: String, sortie_chemin: String) -> void:
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	var w = vaisseau("stationnaire", 200.0)    # fiche du vaisseau en vol vertical, comme quand on le pilote
	var h = OrdinateursBord.new(w)
	var capteurs := {}
	for p in h.capteurs.liste:
		for k in p["canaux"]:
			capteurs[String(k["hel"])] = "%s, %s" % [k["nom"], k["unite"]]
	var fiche: String = OrdinateursBord.texte_fiche(h.fiche_vol(w), "gyro1")
	var systeme := DroideHel.consigne_complete(h.noms_appareils(), capteurs, fiche)
	var f := FileAccess.open(sortie_chemin, FileAccess.WRITE)
	for t in b["taches"]:
		var e: Dictionary = t.duplicate()
		e["sorte"] = "pilote"
		e["systeme"] = systeme
		e["appareils"] = h.noms_appareils()
		e["max_tokens"] = 900
		f.store_line(JSON.stringify(e))
	print("%d tâches préparées" % b["taches"].size())


## Les capteurs posés pour le banc, comme dans l'atelier (noms HEL : nav1_alt, nav1_vv, nav1_v, radar1, gyro1_x…,
## accel1_x…) : le plan du chasseur + 4 pièces.
static func plan_du_banc():
	var base = Plan.par_defaut()
	var ed = Edition.new(base.donnees, base.chemin)
	ed.ajouter("centrale_navigation", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.0)), "Fuselage")
	ed.ajouter("altimetre_radar", {}, Transform3D(Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD), Vector3(0.0, -0.75, 0.5)), "Fuselage")
	ed.ajouter("gyroscope", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.4)), "Fuselage")
	ed.ajouter("accelerometre", {}, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.5)), "Fuselage")
	return ed.plan()


## Un vaisseau prêt pour l'épreuve : vol vertical (moteurs de levage sortis, tuyère vers le bas), à plat,
## immobile à l'altitude de départ ; ou dans l'espace, en rotation (stabiliser).
static func vaisseau(epreuve: String, depart: float):
	var w = VaisseauPhysique.new(plan_du_banc())
	if epreuve == "stabiliser":
		w.px = R + 2.0e6
		w.omega = Vector3(0.25, -0.15, 0.2)   # rad/s : il tourne sur ses trois axes
		return w
	w.gm = GM
	w.rayon_planete = R
	w.px = R + 100000.0
	w.passer_vol_vertical(true)
	for i in int(4.2 / PAS):
		w.pas(PAS)          # loin de tout, le temps que la séquence de vol vertical se termine
	w.px = R + depart
	w.py = 0.0
	w.pz = 0.0
	w.vx = 0.0
	w.vy = 0.0
	w.vz = 0.0
	w.orientation = Quaternion(Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)))   # ventre vers le sol
	w.omega = Vector3.ZERO
	return w


static func altitude(w) -> float:
	return w.distance_centre() - R


static func vitesse_verticale(w) -> float:
	var haut := Vector3(w.px, w.py, w.pz).normalized()
	return Vector3(w.vx, w.vy, w.vz).dot(haut)


static func penche(w) -> float:
	var haut_v: Vector3 = Basis(w.orientation) * Vector3.UP
	return rad_to_deg(acos(clampf(haut_v.dot(Vector3(w.px, w.py, w.pz).normalized()), -1.0, 1.0)))


static func voler(e: Dictionary) -> Dictionary:
	var epreuve := String(e.get("epreuve", "stationnaire"))
	var cible := float(e.get("cible", 300.0))
	var depart := float(e.get("depart", 200.0))
	var duree := float(e.get("duree", 90.0))
	var w = vaisseau(epreuve, depart)
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var h = OrdinateursBord.new(w)
	h.dossier = DOSSIER
	var code := String(e["programme"]) if e.has("programme") else DroideHel.extraire_code(String(e.get("sortie", "")))
	e["programme"] = code
	var v: Dictionary = h.moteur.check(code + "\n", h.noms_appareils(), true, OrdinateursBord.NOM_MACHINE, h.valeurs_capteurs)
	if not bool(v["ok"]):
		return {"reussi": false, "bilan": "refusé par le moteur : " + str(v["errors"])}
	var r: Dictionary = h.installer("pilote.program", code, 0)
	if not bool(r.get("ok", false)):
		return {"reussi": false, "bilan": "installation refusée"}
	var alt_min := INF
	var alt_max := -INF
	var vv_max := 0.0
	var penche_max := 0.0
	var vitesse_contact := 0.0
	var plus_haut := -INF
	var pose := false
	var n := int(duree / PAS)
	var fin := maxi(1, int(15.0 / PAS))    # les 15 dernières secondes comptent pour « tenir »
	var stable := true
	for i in n:
		if epreuve != "stabiliser":    # stabiliser : c'est au programme de le faire, le stabilisateur du jeu est coupé
			var o: Vector3 = w.ordres_stabilisateur(PAS)
			w.commander(0.0, o.x, o.y, o.z)
		h.avancer(PAS, w)
		var vv_avant := vitesse_verticale(w)
		w.pas(PAS)
		if bool(e.get("trace", false)) and i % 60 == 0:
			print("t=%.1f alt=%.1f vv=%.2f penché=%.1f ω=%s capteurs=%s niveaux=%s" % [i * PAS, altitude(w), vitesse_verticale(w), penche(w), w.omega, h.valeurs_capteurs, h.niveaux])
		if epreuve == "stabiliser":
			continue
		if w.au_sol and not pose:
			pose = true
			vitesse_contact = -vv_avant
		var alt := altitude(w)
		plus_haut = maxf(plus_haut, alt)
		penche_max = maxf(penche_max, penche(w))
		if i >= n - fin:
			alt_min = minf(alt_min, alt)
			alt_max = maxf(alt_max, alt)
			vv_max = maxf(vv_max, absf(vitesse_verticale(w)))
	match epreuve:
		"stabiliser":
			var wf: float = w.omega.length()
			return {"reussi": wf < 0.01, "omega_fin": wf, "bilan": "rotation finale %.4f rad/s (départ 0,354)" % wf}
		"poser":
			var casse: bool = w.get("train_casse") == true or vitesse_contact > 3.0
			var ok := pose and vitesse_contact < 2.0 and not casse and penche_max < 15.0
			if e.has("cible") and plus_haut < cible - 10.0:    # vol aller-retour : il devait d'abord monter
				ok = false
			return {"reussi": ok, "pose": pose, "vitesse_contact": vitesse_contact, "penche_max": penche_max,
				"bilan": ("posé à %.2f m/s, penché au plus de %.1f°, monté à %.0f m" % [vitesse_contact, penche_max, plus_haut]) if pose else "pas posé (altitude %.0f m)" % altitude(w)}
		_:
			var ecart := maxf(absf(alt_max - cible), absf(alt_min - cible))
			var ok := not pose and ecart < 10.0 and vv_max < 2.0 and penche_max < 15.0
			return {"reussi": ok, "ecart": ecart, "vv_max": vv_max, "penche_max": penche_max, "touche_sol": pose,
				"bilan": "15 dernières s entre %.1f et %.1f m (visé %.0f), vitesse verticale ≤ %.2f m/s, penché ≤ %.1f°%s" % [
					alt_min, alt_max, cible, vv_max, penche_max, ", A TOUCHÉ LE SOL" if pose else ""]}
