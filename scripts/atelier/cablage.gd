extends RefCounted
## Le CÂBLAGE D'OFFICE (09/12/2026, choix de Gwenaël : « les ordinateurs HELIOS-9 passent obligatoirement par des
## câbles, et les câbles sont posés d'office sur les vaisseaux qui existent déjà »).
##
## Un vaisseau d'avant la version 6 du plan (scripts/atelier/plan.gd) reçoit, à la lecture :
##   - une BATTERIE 28 V de 25 Ah (si le vaisseau n'en a pas) ;
##   - l'ORDINATEUR DE BORD posé pour de vrai (4 kg, compact), s'il a des propulseurs ou des capteurs ;
##   - les FILS : batterie → ordinateur (alim, 1 mm², fusible 5 A) ; ordinateur → chaque moteur, chaque propulseur
##     et chaque capteur (câbles de données) ; batterie → chaque capteur, chaque bouton et chaque levier qui n'a pas
##     encore de courant (0,5 mm², fusible 2 A) ; batterie → chaque autre ordinateur posé sans courant (1 mm², 5 A).
## Ils sont rangés dans la baie d'avionique du vaisseau s'il en a une (la masse « avionique » du chasseur, dans le
## nez), sinon à son centre de gravité. Les fils suivent le faisceau (l'axe du vaisseau).
## Les fils de la version 5 reçoivent leurs bornes (bouton → sortie, levier → curseur, capteur → alarme) ; le seuil
## d'un fil de capteur devient le réglage du capteur. Le même câblage se fait à la demande dans l'atelier (bouton
## « Câbler d'office » de la page Circuits).

const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const NOM_ORDINATEUR_BORD := "ordinateur de bord"
const FUSIBLE_CAPTEURS := 2.0
const FUSIBLE_ORDINATEURS := 5.0


## Met à jour un plan lu (d : son dictionnaire ; plan : le même, déjà mis à plat). Vrai s'il a changé.
static func mettre_a_jour(d: Dictionary, plan) -> bool:
	_bornes_des_vieux_fils(d, plan)
	cabler_d_office(d, plan)
	d["version"] = 6
	return true


static func _bornes_des_vieux_fils(d: Dictionary, plan) -> void:
	for f in plan.fils():
		if not f is Dictionary or f.has("borne_de"):
			continue
		var td := String(plan.type_electrique(String(f.get("de", ""))))
		var tv := String(plan.type_electrique(String(f.get("vers", ""))))
		var b: Array = plan.bornes_d_office(td, tv)
		if not b.is_empty():
			f["borne_de"] = b[0]
			f["borne_vers"] = b[1]
		if f.has("mesure") and td == "capteur":
			# le seuil passe sur le capteur (sa sortie alarme)
			var e := _ensemble(d, String(f["de"]))
			if not e.is_empty():
				var r: Dictionary = e.get("reglages", {})
				var nom_hel := String(f["mesure"])
				var i := nom_hel.rfind("_")
				if i > 0:
					r["mesure"] = nom_hel.substr(i + 1)
				r["seuil"] = float(f.get("seuil", 0.0))
				r["alarme"] = "au_dessus" if bool(f.get("au_dessus", true)) else "en_dessous"
				e["reglages"] = Pieces.reglages_complets(String(e["modele"]), r)
				Pieces.remplir(e, String(e["modele"]), e["reglages"])
		for k in ["gain", "inverse", "mesure", "seuil", "au_dessus"]:
			f.erase(k)


static func _ensemble(d: Dictionary, id: String) -> Dictionary:
	for e in d.get("pieces", []):
		if e is Dictionary and String(e.get("id", "")) == id and e.has("modele"):
			return e
	return {}


## Les éléments électriques du plan (ids, dans l'ordre), par type.
static func _elements(plan) -> Dictionary:
	var out := {}
	var vus := {}
	for p in plan.pieces:
		var t := String(p.get("type", ""))
		if not plan.TYPES_ELECTRIQUES.has(t):
			continue
		var id := String(p.get("ajout", p["id"]))
		if vus.has(id):
			continue
		vus[id] = true
		if not out.has(t):
			out[t] = []
		(out[t] as Array).append(id)
	return out


## Pose ce qui manque (batterie, ordinateur de bord) et tire les fils qui manquent. Renvoie le nombre de fils tirés.
static func cabler_d_office(d: Dictionary, plan) -> int:
	var el := _elements(plan)
	var poussees: Array = (el.get("moteur", []) as Array) + (el.get("propulseur", []) as Array)
	var capteurs: Array = el.get("capteur", [])
	var commandes: Array = (el.get("bouton", []) as Array) + (el.get("levier", []) as Array)
	if poussees.is_empty() and capteurs.is_empty() and commandes.is_empty():
		return 0
	var baie := _baie(plan)
	var lieu: Vector3 = baie[0]
	var pose := 0.0   # kg posés ici (sortis de la masse de la baie, qui les comptait déjà)
	# la batterie
	var batterie := ""
	if not (el.get("batterie", []) as Array).is_empty():
		batterie = String(el["batterie"][0])
	else:
		batterie = _poser(d, "batterie", "batterie_bord", "Batterie de bord", {"capacite_ah": 25.0}, lieu + Vector3(0.0, -0.22, 0.0), String(baie[1]))
		pose += Pieces.masse("batterie", {"capacite_ah": 25.0})
	# l'ordinateur de bord
	var ordi := ""
	if not poussees.is_empty() or not capteurs.is_empty():
		for o in Pieces.ordinateurs_du_plan(plan.pieces):
			if String(o["nom"]).strip_edges().to_lower() == NOM_ORDINATEUR_BORD:
				ordi = String(o["id"])
		if ordi == "":
			ordi = _poser(d, "ordinateur", "ordinateur_bord", NOM_ORDINATEUR_BORD, {"masse_kg": 4.0}, lieu + Vector3(0.0, 0.04, 0.0), String(baie[1]))
			pose += Pieces.masse("ordinateur", {"masse_kg": 4.0})
	# la baie d'avionique comptait déjà ces boîtiers dans sa masse (« ordinateurs, radar, batteries ») : ils en sortent
	if String(baie[1]) != "" and pose > 0.0:
		for e in d.get("pieces", []):
			if e is Dictionary and String(e.get("id", "")) == String(baie[1]) and e.has("masse_kg"):
				e["masse_kg"] = snappedf(maxf(float(e["masse_kg"]) - pose, 0.0), 0.001)
				e["note"] = String(e.get("note", "")) + " (batterie et ordinateur de bord posés à part)"
	# les fils
	if not d.get("circuits", null) is Dictionary:
		d["circuits"] = {}
	if not d["circuits"].get("fils", null) is Array:
		d["circuits"]["fils"] = []
	var fils: Array = d["circuits"]["fils"]
	var pris := {}
	var existe := {}
	var nourris := {}
	for f in fils:
		if f is Dictionary:
			pris[String(f.get("id", ""))] = true
			existe["%s>%s" % [f.get("de", ""), f.get("vers", "")]] = true
			existe["%s>%s" % [f.get("vers", ""), f.get("de", "")]] = true
			if String(f.get("borne_vers", "")) in ["alim", "entree"]:
				nourris[String(f.get("vers", ""))] = true
	var n := [0]   # (un tableau : une fonction locale ne peut pas changer un nombre d'ici)
	var tirer := func(de: String, bd: String, vers: String, bv: String, section: float, fusible: float) -> void:
		if existe.has("%s>%s" % [de, vers]):
			return
		var k := 1
		while pris.has("fil_%d" % k):
			k += 1
		pris["fil_%d" % k] = true
		existe["%s>%s" % [de, vers]] = true
		var f := {"id": "fil_%d" % k, "de": de, "borne_de": bd, "vers": vers, "borne_vers": bv, "section_mm2": section}
		if fusible > 0.0:
			f["fusible_a"] = fusible
		fils.append(f)
		n[0] += 1
	if ordi != "":
		if not nourris.has(ordi):
			tirer.call(batterie, "plus", ordi, "alim", 1.0, 5.0)
		for t in poussees:
			tirer.call(ordi, "bus", String(t), "bus", 0.35, 0.0)
		for c in capteurs:
			tirer.call(ordi, "bus", String(c), "bus", 0.35, 0.0)
	for o in el.get("ordinateur", []):
		if String(o) != ordi and not nourris.has(String(o)):
			tirer.call(batterie, "plus", String(o), "alim", 1.0, FUSIBLE_ORDINATEURS)
	for c in capteurs:
		if not nourris.has(String(c)):
			tirer.call(batterie, "plus", String(c), "alim", 0.5, FUSIBLE_CAPTEURS)
	for c in commandes:
		if not nourris.has(String(c)):
			tirer.call(batterie, "plus", String(c), "entree" if plan.type_electrique(String(c)) == "bouton" else "alim", 0.5, FUSIBLE_CAPTEURS)
	return n[0]


## Où ranger la batterie et l'ordinateur de bord : [lieu, id de la masse d'avionique] (la baie d'avionique : une masse
## qui compte des ordinateurs ; sinon le centre de gravité, et "").
const BAIE_COCKPIT := Vector3(0.0, -0.12, 0.72)


static func _baie(plan) -> Array:
	for p in plan.pieces:
		if String(p.get("type", "")) == "masse" and String(p.get("note", "")).to_lower().contains("ordinateur"):
			return [p.get("centre", Vector3.ZERO) as Vector3, String(p["id"])]
	# (10/12) vaisseau neuf : pas de baie d'avionique ; la batterie et l'ordinateur vont au fond du cockpit,
	# derrière le siège, fixés à son intérieur (au centre de gravité, ils flottaient : rien ne les tenait)
	for p in plan.pieces:
		if String(p.get("id", "")) == "Cockpit_interieur":
			return [BAIE_COCKPIT, "Cockpit_interieur"]
	return [plan.proprietes_masse()["centre"] as Vector3, ""]


## « baie » : la masse d'avionique où la pièce est rangée (elle y est fixée : elle tient au vaisseau par elle).
static func _poser(d: Dictionary, modele: String, id_voulu: String, nom: String, reglages: Dictionary, lieu: Vector3, baie := "") -> String:
	var ids := {}
	for e in d.get("pieces", []):
		if e is Dictionary:
			ids[String(e.get("id", ""))] = true
	var id := id_voulu
	var k := 2
	while ids.has(id):
		id = "%s_%d" % [id_voulu, k]
		k += 1
	var r := Pieces.reglages_complets(modele, reglages)
	var e := {"id": id, "type": "ensemble", "modele": modele, "nom": nom, "reglages": r.duplicate(),
		"position": [snappedf(lieu.x, 0.001), snappedf(lieu.y, 0.001), snappedf(lieu.z, 0.001)], "rotation_deg": [0.0, 0.0, 0.0],
		"note": "posé d'office (câblage du 09/12/2026)", "dedans": true}
	if baie != "":
		e["fixe_a"] = baie
	Pieces.remplir(e, modele, r)
	if not d.get("pieces", null) is Array:
		d["pieces"] = []
	(d["pieces"] as Array).append(e)
	return id
