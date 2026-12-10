extends RefCounted
## SAUVEGARDE DU VOL (06/12/2026) : on quitte le jeu en plein vol, on le reprend plus tard au même endroit.
##
## Avant, seuls les vaisseaux de l'atelier étaient enregistrés : chaque vol repartait devant le hangar.
## Maintenant le vol en cours est écrit dans un petit fichier (user://vol.json) :
##   - F5 dans le jeu : « Vol enregistré » ;
##   - tout seul : chaque minute, et quand on quitte le vol (F3 vers l'atelier, fermeture de la fenêtre) ;
##   - pas quand le vaisseau est écrasé (on garde le dernier bon moment), ni dans la gorge du trou de ver.
## À l'accueil, le bouton « REPRENDRE LE VOL » relance le jeu exactement là.
##
## Ce qui est gardé :
##   - le vaisseau (son plan), la galaxie (sa graine), l'endroit de départ (pour « Recommencer ») ;
##   - le REPÈRE : la maison (planète), la lune, ou un autre système d'étoile (Alpha du Centaure, Gaia BH1, ou
##     une étoile de la galaxie choisie sur la carte F9, retrouvée par son identifiant) ;
##   - position, vitesse (vitesse propre, relativité comprise), orientation, rotation, heure de l'univers, heure
##     du pilote, rotation de la planète : en 64 bits, sans rien arrondir (17 chiffres) ;
##   - l'état du vaisseau : ailes, train, vol vertical, puissance des moteurs, gaz, stabilisateur, freins,
##     chaleur du nez, cabine (air, oxygène, réserves, vanne, PAROIS CASSÉES et leurs trous) ;
##   - la vue (cockpit ou extérieure), l'écran du milieu du cockpit et l'étoile choisie sur la carte.
## Pas de carburant à garder : les propulseurs n'en ont pas (règle du jeu, 22/11).
## Au retour : temps à x1 et pilote automatique arrêté (on reprend la main calmement) ; les programmes HELIOS-9
## reviennent comme d'habitude (installés, arrêtés).
##
## Le principe pour le repère : le jeu démarre comme toujours (maison, heure 0), puis on remet l'heure et la
## rotation de la planète, on passe dans le bon repère avec les fonctions habituelles (reperes.sauter,
## reperes.entrer_lune), et seulement ensuite on écrit les nombres gardés : ils sont donc relus dans le même
## repère que celui où ils ont été écrits.

const FICHIER := "user://vol.json"
const FORMAT := "vol-jeu-spatial"
const VERSION := 1


## Le vol peut-il être gardé maintenant ? "" si oui, sinon la raison.
static func refus(jeu) -> String:
	var v = jeu.vaisseau
	if v == null:
		return "pas de vaisseau"
	if v.ecrase or v.avale:
		return "le vaisseau est détruit"
	if jeu.trou_de_ver != null and jeu.trou_de_ver.dans:
		return "dans la gorge du trou de ver"
	return ""


## Tout ce qu'il faut pour reprendre le vol (un Dictionary prêt pour le fichier).
static func etat(jeu) -> Dictionary:
	var v = jeu.vaisseau
	var r = jeu.reperes
	var t_m: float = r.heure_maison(v)
	var sys: Dictionary = r.systemes[r.courant]
	var d := {
		"format": FORMAT, "version": VERSION,
		"date": Time.get_datetime_string_from_system(false, true),
		"plan": jeu.chemin_plan, "nom_vaisseau": jeu.nom_vaisseau,
		"graine": int(jeu.galaxie.graine), "depart": jeu.depart,
		# le repère : 0 = la maison ; une étoile de la galaxie par son identifiant ; sinon son numéro (et son nom)
		"systeme": r.courant, "systeme_nom": String(sys["nom"]), "systeme_galaxie": String(sys.get("galaxie", "")),
		"sur_lune": r.sur_lune,
		"planete": r.planete_ici,   # étape 3 des planètes : rang de la planète d'une autre étoile où l'on compte (−1 : aucune)
		"heure_maison": t_m, "angle_maison": r.angle_planete_maison(v, t_m),
		"temps_univers": v.temps_univers, "temps_pilote": v.temps_pilote, "angle_planete": v.angle_planete,
		"p": [v.px, v.py, v.pz], "u": [v.ux, v.uy, v.uz],
		# (09/12 : les mêmes, au bit près ; la lecture d'un nombre écrit en 17 chiffres peut se tromper du dernier bit)
		"p_exact": _exacts([v.px, v.py, v.pz]), "u_exact": _exacts([v.ux, v.uy, v.uz]),
		"orientation": [v.orientation.x, v.orientation.y, v.orientation.z, v.orientation.w],
		"omega": [v.omega.x, v.omega.y, v.omega.z],
		"au_sol": v.au_sol, "altitude": v.altitude(), "vitesse": v.vitesse(),
		"ailes": v.ailes, "ailes_consigne": v.ailes_consigne, "train": v.train, "train_consigne": v.train_consigne,
		"vertical": v.vertical, "vertical_consigne": v.vertical_consigne,
		"facteur_poussee": v.facteur_poussee, "temperature_nez": v.temperature_nez,
		# 09/12 : l'électricité (interrupteurs, leviers, charge de la batterie, fusibles grillés)
		"circuits": v.circuits.etat() if v.circuits != null else {},
		"braquage": v.braquage, "frein_parc": v.frein_parc,
		# 10/12 : les dégâts (coque abîmée, jambes du train cassées)
		"degats_coque": v.degats_coque, "train_casse": Array(v.train_casse),
		"gaz": jeu.gaz, "stabilisateur": jeu.stabilisateur, "vue_interieure": jeu.vue_interieure,
		"destination_galaxie": jeu.destination_galaxie,
		"ecran_carte": bool(jeu.ecran_carte),   # l'écran du milieu du cockpit : radar ou carte du système (F11)
		"stabilisateur_reste": [v._reste_rotation.x, v._reste_rotation.y, v._reste_rotation.z],
		# le vent (07/12/2026) : les rafales du moment et leur tirage (le vol repris continue pareil)
		"rafales": [v.rafales.u, v.rafales.v, v.rafales.w, str(v.rafales.rng.state)] if v.rafales != null else [],
	}
	# l'élan des moteurs et des propulseurs : ils mettent ~0,3 s à suivre la consigne (sinon, au retour, un
	# moteur qui poussait à fond repartirait de zéro)
	var niveaux := []
	for t in v.moteurs + v.rcs:
		niveaux.append([String(t.get("id", "")), float(t.get("consigne", -1.0)), float(t.get("actuel", 0.0))])
	d["propulseurs"] = niveaux
	# loin de la maison : l'heure et l'angle de la planète au moment du départ (pour le retour, touche O)
	if r.courant != 0:
		d["depart_maison"] = [r._t_depart, r._angle_depart]
	if v.vie != null:
		d["cabine"] = etat_cabine(v.vie)
	return d


## La cabine (atelier, étape 8) : air de chaque volume, réserves, vanne, parois cassées.
static func etat_cabine(vie) -> Dictionary:
	var comps := []
	for c in vie.comps:
		var cassees := []
		var parois: Array = c["parois"]
		for k in parois.size():
			if bool(parois[k]["casse"]):
				cassees.append(k)
		comps.append({"nom": c["nom"], "m_o2": c["m_o2"], "m_n2": c["m_n2"], "parois_cassees": cassees})
	return {"comps": comps, "reserve_o2": vie.reserve_o2, "reserve_n2": vie.reserve_n2,
		"vanne_ouverte": vie.vanne_ouverte, "hypoxie": vie.hypoxie}


static func remettre_cabine(vie, d: Dictionary) -> void:
	vie.remettre()   # parois entières, trous d'origine (fuites prévues dans le plan)
	var comps: Array = d.get("comps", [])
	for i in mini(comps.size(), vie.comps.size()):
		var c: Dictionary = vie.comps[i]
		var g: Dictionary = comps[i]
		if String(g.get("nom", "")) != String(c["nom"]):
			continue   # le plan a changé depuis : ce volume repart plein
		c["m_o2"] = float(g["m_o2"])
		c["m_n2"] = float(g["m_n2"])
		var parois: Array = c["parois"]
		for k in g.get("parois_cassees", []):
			var w: Dictionary = parois[int(k)] if int(k) < parois.size() else {}
			if w.is_empty() or bool(w["casse"]):
				continue
			w["casse"] = true   # comme vie_a_bord._ruptures : la paroi cassée devient un trou
			(c["trous"] as Array).append({"nom": w["nom"], "surface": w["surface"], "centre": w["centre"],
				"normale": w["normale"], "raison": "paroi cassée"})
	vie.reserve_o2 = float(d.get("reserve_o2", vie.reserve_o2))
	vie.reserve_n2 = float(d.get("reserve_n2", vie.reserve_n2))
	vie.ouvrir_vanne(bool(d.get("vanne_ouverte", false)))
	vie.hypoxie = float(d.get("hypoxie", 0.0))


## Écrit le vol dans le fichier. Renvoie "" si c'est fait, sinon la raison.
static func ecrire(jeu, chemin := FICHIER) -> String:
	var pourquoi := refus(jeu)
	if pourquoi != "":
		return pourquoi
	var texte := JSON.stringify(etat(jeu), "\t", false, true)   # full_precision : les 17 chiffres des positions
	var tmp := chemin + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "impossible d'écrire le fichier"
	f.store_string(texte)
	f.close()
	# écrit à côté puis renommé : une coupure pendant l'écriture ne casse pas l'ancienne sauvegarde
	if DirAccess.rename_absolute(tmp, chemin) != OK:
		return "impossible d'écrire le fichier"
	return ""


## Le vol gardé ({} s'il n'y en a pas, ou s'il est illisible).
static func lire(chemin := FICHIER) -> Dictionary:
	if not FileAccess.file_exists(chemin):
		return {}
	var j = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if not (j is Dictionary) or String(j.get("format", "")) != FORMAT or int(j.get("version", 0)) > VERSION:
		return {}
	return j


static func existe(chemin := FICHIER) -> bool:
	return not lire(chemin).is_empty()


## Une ligne pour l'accueil : « Chasseur v27 · en orbite à 251 km · 06/12 14:32 ».
static func resume(d: Dictionary) -> String:
	if d.is_empty():
		return ""
	var ou := ""
	var alt := float(d.get("altitude", 0.0))
	var lieu := "de la Lune" if bool(d.get("sur_lune", false)) else ""
	if int(d.get("systeme", 0)) != 0:
		ou = "près de " + String(d.get("systeme_nom", "une autre étoile"))
	elif bool(d.get("au_sol", false)):
		ou = "posé au sol" + (" " + lieu if lieu != "" else "")
	elif alt < 100000.0:
		ou = "en vol à %s m" % _milliers(alt) + (" au-dessus " + lieu if lieu != "" else "")
	else:
		ou = "à %s km" % _milliers(alt / 1000.0) + (" " + lieu if lieu != "" else "")
	var date := String(d.get("date", ""))   # « 2026-12-06 14:32:05 »
	var quand := ""
	if date.length() >= 16:
		quand = "%s/%s %s" % [date.substr(8, 2), date.substr(5, 2), date.substr(11, 5)]
	var morceaux := PackedStringArray()
	for m in [String(d.get("nom_vaisseau", "")), ou, quand]:
		if m != "":
			morceaux.append(m)
	return " · ".join(morceaux)


static func _milliers(x: float) -> String:
	var s := str(roundi(x))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


## Des nombres écrits au bit près (texte hexadécimal de leurs 8 octets).
static func _exacts(xs: Array) -> Array:
	return xs.map(func(x): return PackedFloat64Array([float(x)]).to_byte_array().hex_encode())


static func _relire_exacts(e, sinon: Array) -> Array:
	if not e is Array or (e as Array).size() != sinon.size():
		return sinon
	var out := []
	for h in e:
		var b := String(h).hex_decode()
		if b.size() != 8:
			return sinon
		out.append(b.decode_double(0))
	return out


## Remet le vol gardé dans le jeu (appelé à la fin de jeu._ready, quand tout est construit à la maison).
## Renvoie "" si c'est fait, sinon la raison (le vol reste alors au départ normal).
static func appliquer(jeu, d: Dictionary) -> String:
	var v = jeu.vaisseau
	var r = jeu.reperes
	for cle in ["heure_maison", "angle_maison", "temps_univers", "temps_pilote", "angle_planete", "p", "u", "orientation", "omega"]:
		if not d.has(cle):
			return "fichier incomplet"
	# 1) le bon repère (rien n'est encore changé si on ne le trouve pas)
	var j := int(d.get("systeme", 0))
	var id := String(d.get("systeme_galaxie", ""))
	if id != "":
		var e: Dictionary = jeu.galaxie.etoile_par_id(id)
		if e.is_empty():
			return "l'étoile « %s » n'existe pas dans cette galaxie" % String(d.get("systeme_nom", id))
		j = r.ajouter_etoile_galaxie(jeu.galaxie, e)
	elif j < 0 or j >= r.systemes.size() or String(r.systemes[j]["nom"]) != String(d.get("systeme_nom", "")):
		return "système d'étoile inconnu"
	var p: Array = _relire_exacts(d.get("p_exact", null), d["p"])
	var u: Array = _relire_exacts(d.get("u_exact", null), d["u"])
	var p64 := PackedFloat64Array([float(p[0]), float(p[1]), float(p[2])])
	var u64 := PackedFloat64Array([float(u[0]), float(u[1]), float(u[2])])
	# 2) l'heure et la rotation de la planète, à la maison, puis le passage dans ce repère
	r.revenir_maison(v)
	v.temps_univers = float(d["heure_maison"])
	v.angle_planete = float(d["angle_maison"])
	if j != 0:
		r.sauter(v, j, p64, u64)   # garde la gravité de la maison
		if d.has("depart_maison"):   # … et l'heure et l'angle de la planète au vrai départ
			var dm: Array = d["depart_maison"]
			r._t_depart = float(dm[0])
			r._angle_depart = float(dm[1])
		var k := int(d.get("planete", -1))
		if k >= 0:
			if k >= (r.corps(j) as Array).size():
				return "planète inconnue"
			v.temps_univers = float(d["temps_univers"])
			r.entrer_planete(v, k)   # sa gravité, son air, son sol, astres vus d'elle
	elif bool(d.get("sur_lune", false)):
		r.entrer_lune(v)           # gravité de la lune, astres vus d'elle
	# 3) les nombres gardés, écrits dans ce repère
	v.px = p64[0]
	v.py = p64[1]
	v.pz = p64[2]
	v.ux = u64[0]
	v.uy = u64[1]
	v.uz = u64[2]
	v._ecrire_vitesse()
	v.temps_univers = float(d["temps_univers"])
	v.temps_pilote = float(d["temps_pilote"])
	v.angle_planete = float(d["angle_planete"])
	var q: Array = d["orientation"]
	v.orientation = Quaternion(float(q[0]), float(q[1]), float(q[2]), float(q[3])).normalized()
	var w: Array = d["omega"]
	v.omega = Vector3(float(w[0]), float(w[1]), float(w[2]))
	v._touchait.clear()
	v._accroches.clear()
	v.ecrase = false
	v.avale = false
	v.vitesse_impact = 0.0
	# 4) l'état du vaisseau
	for nom in ["ailes", "train", "vertical"]:
		v.regler_commande(nom, clampf(float(d.get(nom, v.valeur_commande(nom))), 0.0, 1.0))
	v.ailes_consigne = float(d.get("ailes_consigne", v.ailes))
	v.train_consigne = float(d.get("train_consigne", v.train))
	v.vertical_consigne = float(d.get("vertical_consigne", v.vertical))
	v.regler_poussee(float(d.get("facteur_poussee", 1.0)))
	if v.circuits != null and d.get("circuits", null) is Dictionary:
		v.circuits.reprendre(d["circuits"])
	v.temperature_nez = float(d.get("temperature_nez", 290.0))
	v.braquage = float(d.get("braquage", 0.0))
	v.frein_parc = bool(d.get("frein_parc", false))
	v.degats_coque = clampf(float(d.get("degats_coque", 0.0)), 0.0, 0.999)
	v.train_casse.fill(0)
	var tc: Array = d.get("train_casse", [])
	for k in mini(tc.size(), v.train_casse.size()):
		v.train_casse[k] = 1 if int(tc[k]) != 0 else 0
	var raf: Array = d.get("rafales", [])
	if raf.size() == 4:
		v.rafales = preload("res://scripts/physique/vent.gd").Rafales.new()
		v.rafales.u = float(raf[0])
		v.rafales.v = float(raf[1])
		v.rafales.w = float(raf[2])
		v.rafales.rng.state = String(raf[3]).to_int()
	v.au_sol = bool(d.get("au_sol", false))
	v.placer_pieces_mobiles()
	v._placer_propulseurs()
	v._preparer_repartition()
	v._calculer_poussee_max()
	var tous: Array = v.moteurs + v.rcs
	var niveaux: Array = d.get("propulseurs", [])
	if niveaux.size() == tous.size():   # (même vaisseau : mêmes propulseurs dans le même ordre)
		for i in tous.size():
			var t: Dictionary = tous[i]
			var n: Array = niveaux[i]
			if String(t.get("id", "")) != String(n[0]):
				continue
			if t.has("consigne") and float(n[1]) >= 0.0:
				t["consigne"] = float(n[1])
			if t.has("actuel"):
				t["actuel"] = float(n[2])
	var sr: Array = d.get("stabilisateur_reste", [0.0, 0.0, 0.0])
	v._reste_rotation = Vector3(float(sr[0]), float(sr[1]), float(sr[2]))
	if v.vie != null and d.has("cabine"):
		remettre_cabine(v.vie, d["cabine"])
	# 5) le jeu
	jeu.gaz = clampf(float(d.get("gaz", 0.0)), 0.0, 1.0)
	jeu.stabilisateur = bool(d.get("stabilisateur", false))
	jeu.vue_interieure = bool(d.get("vue_interieure", true))
	jeu.acc_temps = 1
	jeu.ecran_carte = bool(d.get("ecran_carte", false))
	var dest := String(d.get("destination_galaxie", ""))
	if dest != "":
		jeu.choisir_destination(dest)
	return ""
