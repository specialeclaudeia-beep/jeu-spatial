extends Node
## Tests de la SAUVEGARDE DU VOL (06/12/2026) : scripts/sauvegarde_vol.gd, Partie.reprendre_vol, accueil.
## Ligne de commande :
##   Godot_console.exe --headless --path . res://scenes/tests_sauvegarde.tscn
## Chaque essai fait un vol, l'enregistre dans un fichier à part (jamais celui du joueur), relance un deuxième
## jeu à partir de ce fichier, et vérifie que les deux vols sont au même endroit ET continuent pareil.

const Partie = preload("res://scripts/partie.gd")
const SauvegardeVol = preload("res://scripts/sauvegarde_vol.gd")
const Commandes = preload("res://scripts/commandes.gd")
const PiloteAuto = preload("res://scripts/physique/pilote_auto.gd")
const Parametres = preload("res://scripts/parametres.gd")
const Plan = preload("res://scripts/atelier/plan.gd")
const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const Atmosphere = preload("res://scripts/physique/atmosphere.gd")

const FICHIER_ESSAI := "user://tests_vol.json"

var reussis := 0
var rates := 0
var _galaxie_avant := []


func _ready() -> void:
	_galaxie_avant = Partie.galaxie_choisie()
	_tests_fichier()
	await _tests_orbite()
	await _tests_sol()
	await _tests_lune()
	await _tests_autre_etoile()
	await _tests_galaxie_inventee()
	await _tests_cabine_et_refus()
	await _tests_accueil()
	await _tests_affichage()
	await _tests_parametres()
	# remettre comme avant : choix de la galaxie du joueur, départ, fichier d'essai
	Partie.choisir_galaxie(String(_galaxie_avant[0]), int(_galaxie_avant[1]))
	Partie.choisir_depart("")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FICHIER_ESSAI))
	print("=== Sauvegarde du vol : %d / %d réussis ===" % [reussis, reussis + rates])
	get_tree().quit(0 if rates == 0 else 1)


func _resultat(ok: bool, nom: String, detail: String) -> void:
	if ok:
		reussis += 1
		print("[OK] %s : %s" % [nom, detail])
	else:
		rates += 1
		print("[ÉCHEC] %s : %s" % [nom, detail])


func _attendre(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Un jeu (départ : "" = en orbite, ou Partie.DEPART_HANGAR). Pas d'enregistrement tout seul pendant les tests.
func _jeu(depart := "") -> Node:
	Partie.choisir_depart(depart)
	var j = load("res://scenes/jeu.tscn").instantiate()
	add_child(j)
	j.en_pause = true   # le vol n'avance que par _voler (les deux jeux pareil)
	j.sauvegarde_auto = false
	j.fichier_vol = FICHIER_ESSAI
	await _attendre(2)
	return j


## Le même vol, repris depuis le fichier d'essai.
func _jeu_repris() -> Node:
	var ok := Partie.reprendre_vol(null, FICHIER_ESSAI)
	if not ok:
		return null
	var j = load("res://scenes/jeu.tscn").instantiate()
	add_child(j)
	j.en_pause = true   # le vol n'avance que par _voler (les deux jeux pareil)
	j.sauvegarde_auto = false
	j.fichier_vol = FICHIER_ESSAI
	await _attendre(2)
	return j


static func _g(x: float) -> String:
	if x == 0.0:
		return "0"
	var e := floori(log(absf(x)) / log(10.0))
	if e >= -2 and e <= 5:
		return "%.3f" % x
	return "%.2fe%d" % [x / pow(10.0, e), e]


static func _ecart(a, b) -> float:
	return sqrt((a.px - b.px) ** 2 + (a.py - b.py) ** 2 + (a.pz - b.pz) ** 2)


static func _ecart_vitesse(a, b) -> float:
	return sqrt((a.vx - b.vx) ** 2 + (a.vy - b.vy) ** 2 + (a.vz - b.vz) ** 2)


## Fait voler les deux vaisseaux (mêmes ordres), pas à pas, sans passer par les images du jeu.
static func _voler(jeux: Array, secondes: float, gaz := 0.0, pas := 1.0 / 120.0) -> void:
	for i in roundi(secondes / pas):
		for j in jeux:
			j.reperes.verifier(j.vaisseau)
			j.vaisseau.commander(gaz, 0.0, 0.0, 0.0)
			j.vaisseau.pas(pas)


func _fin(jeux: Array) -> void:
	for j in jeux:
		if j != null:
			j.queue_free()
	await _attendre(2)


# =====================================================================
func _tests_fichier() -> void:
	var c = Commandes.new()
	_resultat(c.liaisons.has("sauver_vol") and String(c.liaisons["sauver_vol"]["clavier"]) == "p:4194336",
		"Touche F5", "« Enregistrer le vol » est sur F5 par défaut (%s)" % c.resume("sauver_vol"))
	var d := {"nom_vaisseau": "Chasseur v27", "altitude": 251234.0, "date": "2026-12-06 14:32:05", "systeme": 0}
	var r := SauvegardeVol.resume(d)
	_resultat(r == "Chasseur v27 · à 251 km · 06/12 14:32", "Résumé (orbite)", r)
	d["au_sol"] = true
	d["altitude"] = 2.0
	d["sur_lune"] = true
	r = SauvegardeVol.resume(d)
	_resultat(r.contains("posé au sol de la Lune"), "Résumé (sol de la Lune)", r)
	d["systeme"] = 2
	d["systeme_nom"] = "Gaia BH1"
	r = SauvegardeVol.resume(d)
	_resultat(r.contains("près de Gaia BH1"), "Résumé (autre étoile)", r)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FICHIER_ESSAI))
	_resultat(SauvegardeVol.lire(FICHIER_ESSAI).is_empty() and not Partie.reprendre_vol(null, FICHIER_ESSAI),
		"Pas de fichier", "rien à reprendre, rien ne se lance")
	var f := FileAccess.open(FICHIER_ESSAI, FileAccess.WRITE)
	f.store_string("{ pas du json")
	f.close()
	_resultat(SauvegardeVol.lire(FICHIER_ESSAI).is_empty(), "Fichier abîmé", "ignoré (pas de plantage)")


# =====================================================================
func _tests_orbite() -> void:
	Partie.choisir_galaxie(Partie.GALAXIE_VOIE_LACTEE)
	var a = await _jeu("")
	var v = a.vaisseau
	# un vol qui a vécu : 40 s de poussée, ailes repliées, puissance x10, stabilisateur, vue extérieure
	v.ouvrir_ailes(false)
	v.regler_poussee(10.0)
	_voler([a], 40.0, 0.6)
	a.gaz = 0.6
	a.stabilisateur = true
	a.vue_interieure = false
	var t_avant: float = v.temps_univers
	var e: String = SauvegardeVol.ecrire(a, FICHIER_ESSAI)
	_resultat(e == "" and FileAccess.file_exists(FICHIER_ESSAI), "Orbite : enregistré", "fichier écrit%s" % ("" if e == "" else " — " + e))
	var b = await _jeu_repris()
	if b == null:
		_resultat(false, "Orbite : repris", "Partie.reprendre_vol a refusé")
		await _fin([a])
		return
	var w = b.vaisseau
	_resultat(b.vol_repris and _ecart(v, w) == 0.0 and _ecart_vitesse(v, w) < 1e-9 and w.temps_univers == t_avant,
		"Orbite : même endroit", "écart %s m, %s m/s, heure %.3f s = %.3f s" % [_g(_ecart(v, w)), _g(_ecart_vitesse(v, w)), w.temps_univers, t_avant])
	print("  écarts : orientation %s, rotation %s, heure du pilote %s s, angle %s rad" % [_g((w.orientation - v.orientation).length()),
		_g((w.omega - v.omega).length()), _g(absf(w.temps_pilote - v.temps_pilote)), _g(absf(w.angle_planete - v.angle_planete))])
	_resultat((w.orientation - v.orientation).length() < 1e-6 and (w.omega - v.omega).length() < 1e-9
		and absf(w.temps_pilote - v.temps_pilote) < 1e-9 and absf(w.angle_planete - v.angle_planete) < 1e-12,
		"Orbite : orientation, rotation, heures", "angle de la planète %.6f rad (%.6f), heure du pilote %.3f s (%.3f), orientation %s (%s), rotation %s (%s)" % [
			w.angle_planete, v.angle_planete, w.temps_pilote, v.temps_pilote, w.orientation, v.orientation, w.omega, v.omega])
	_resultat(absf(w.ailes - v.ailes) < 1e-6 and w.ailes_consigne == 0.0 and w.facteur_poussee == 10.0 and b.gaz == 0.6
		and b.stabilisateur and not b.vue_interieure and b.acc_temps == 1,
		"Orbite : état du vaisseau", "ailes %.2f, puissance x%.0f, gaz %.1f, stabilisateur, vue extérieure, temps x1" % [w.ailes, w.facteur_poussee, b.gaz])
	_resultat(b.depart == Partie.DEPART_ORBITE and Partie.reprise().is_empty(), "Orbite : recommencer",
		"« R » ramène en orbite (le départ de ce vol), la reprise ne sert qu'une fois")
	# la suite : 120 s de vol (dont 60 s de poussée) : les deux vols restent ensemble
	_voler([a, b], 60.0, 0.6)
	_voler([a, b], 60.0, 0.0)
	_resultat(_ecart(v, w) < 0.001, "Orbite : la suite est la même", "après 120 s de vol : %s m d'écart (à %.0f km d'altitude)" % [_g(_ecart(v, w)), w.altitude() / 1000.0])
	await _fin([a, b])


# =====================================================================
func _tests_sol() -> void:
	var a = await _jeu(Partie.DEPART_HANGAR)
	var v = a.vaisseau
	_voler([a], 3.0)
	_resultat(v.au_sol and not v.ecrase, "Sol : posé devant le hangar", "altitude %.2f m" % v.altitude())
	SauvegardeVol.ecrire(a, FICHIER_ESSAI)
	var b = await _jeu_repris()
	var w = b.vaisseau
	_resultat(_ecart(v, w) == 0.0 and b.depart == Partie.DEPART_HANGAR, "Sol : même endroit", "écart %s m, « R » ramène devant le hangar" % _g(_ecart(v, w)))
	_voler([a, b], 10.0)
	var bouge := _ecart(v, w)
	_resultat(w.au_sol and not w.ecrase and bouge < 0.02 and w.vitesse_par_rapport_au_sol().length() < 0.01,
		"Sol : reste posé", "après 10 s : %.1f mm d'écart avec le vol d'origine, %.4f m/s par rapport au sol" % [bouge * 1000.0, w.vitesse_par_rapport_au_sol().length()])
	await _fin([a, b])


# =====================================================================
func _tests_lune() -> void:
	var a = await _jeu("")
	var r = a.reperes
	var v = a.vaisseau
	if r.lune_orbite == null:
		_resultat(false, "Lune", "pas de lune dans ce jeu")
		await _fin([a])
		return
	# à 500 km au-dessus de la Lune, immobile par rapport à elle : le repère de la lune prend la main
	_voler([a], 5.0)
	var t: float = v.temps_univers
	var pl: PackedFloat64Array = r.lune_orbite.position(t)
	var d := sqrt(pl[0] * pl[0] + pl[1] * pl[1] + pl[2] * pl[2])
	var k: float = 1.0 - (r.lune_rayon + 500000.0) / d
	v.px = pl[0] * k
	v.py = pl[1] * k
	v.pz = pl[2] * k
	var vl: PackedFloat64Array = r.vitesse_lune(t)
	v.vx = vl[0]
	v.vy = vl[1]
	v.vz = vl[2]
	v._lire_vitesse()
	_voler([a], 1.0)
	_resultat(r.sur_lune, "Lune : dans son repère", "%.0f km du centre de la Lune" % (v.distance_centre() / 1000.0))
	_voler([a], 30.0, 0.3)
	SauvegardeVol.ecrire(a, FICHIER_ESSAI)
	var b = await _jeu_repris()
	var w = b.vaisseau
	var r2 = b.reperes
	var ma: Array = r.evenement_maison(v)
	var mb: Array = r2.evenement_maison(w)
	var pa: PackedFloat64Array = ma[1]
	var pb: PackedFloat64Array = mb[1]
	var ecart_maison := sqrt((pa[0] - pb[0]) ** 2 + (pa[1] - pb[1]) ** 2 + (pa[2] - pb[2]) ** 2)
	_resultat(r2.sur_lune and _ecart(v, w) == 0.0 and ecart_maison < 1e-3 and w.gm == v.gm,
		"Lune : même endroit", "repère de la lune, écart %s m (et %s m vu de la planète), gravité de la Lune" % [_g(_ecart(v, w)), _g(ecart_maison)])
	_voler([a, b], 60.0, 0.3)
	_resultat(_ecart(v, w) < 0.001 and r2.sur_lune == r.sur_lune, "Lune : la suite est la même", "après 60 s : %s m d'écart" % _g(_ecart(v, w)))
	# quitter la lune, puis revenir à la maison : la planète tourne au même angle dans les deux vols
	r.sortir_lune(v)
	r2.sortir_lune(w)
	_resultat(absf(w.angle_planete - v.angle_planete) < 1e-9 and _ecart(v, w) < 0.001, "Lune : retour vers la planète",
		"même rotation de la planète (%.6f rad), %s m d'écart" % [w.angle_planete, _g(_ecart(v, w))])
	await _fin([a, b])


# =====================================================================
func _tests_autre_etoile() -> void:
	var a = await _jeu("")
	var r = a.reperes
	var v = a.vaisseau
	r.aller_trou_noir(v, a.DISTANCE_TROU_NOIR)
	_voler([a], 20.0)
	var h_a: float = r.heure_maison(v)
	SauvegardeVol.ecrire(a, FICHIER_ESSAI)
	var b = await _jeu_repris()
	var w = b.vaisseau
	var r2 = b.reperes
	_resultat(r2.courant == r.courant and r2.nom_courant() == r.nom_courant() and _ecart(v, w) == 0.0,
		"Trou noir : même système", "%s, écart %s m" % [r2.nom_courant(), _g(_ecart(v, w))])
	_resultat(absf(r2.heure_maison(w) - h_a) < 1e-3, "Trou noir : heure de la maison", "%.3f s = %.3f s" % [r2.heure_maison(w), h_a])
	_voler([a, b], 10.0, 0.0, 1.0 / 240.0)
	_resultat(_ecart(v, w) < 0.001 and not w.ecrase, "Trou noir : la suite est la même", "après 10 s : %s m d'écart" % _g(_ecart(v, w)))
	# retour à la maison (touche O) : la gravité et la rotation de la planète reviennent pareil
	r.revenir_maison(v)
	r2.revenir_maison(w)
	_resultat(w.gm == v.gm and w.rayon_planete == v.rayon_planete and absf(w.angle_planete - v.angle_planete) < 1e-9,
		"Trou noir : retour à la maison", "gravité de la planète et même rotation")
	await _fin([a, b])


# =====================================================================
func _tests_galaxie_inventee() -> void:
	Partie.choisir_galaxie(Partie.GALAXIE_GRAINE, 4242)
	var a = await _jeu("")
	var g = a.galaxie
	var etoiles: Array = g.etoiles_autour(g.maison, 15.0, 0.7)
	var e: Dictionary = etoiles[0]
	a.sauter_vers_etoile(String(e["id"]))
	var v = a.vaisseau
	_voler([a], 5.0)
	SauvegardeVol.ecrire(a, FICHIER_ESSAI)
	# entre-temps, le joueur a choisi une autre galaxie : le vol repris garde la sienne
	Partie.choisir_galaxie(Partie.GALAXIE_VOIE_LACTEE)
	var b = await _jeu_repris()
	var w = b.vaisseau
	_resultat(int(b.galaxie.graine) == 4242, "Galaxie inventée : même graine", "graine %d (choix actuel : Voie lactée)" % int(b.galaxie.graine))
	_resultat(b.reperes.nom_courant() == a.reperes.nom_courant() and b.destination_galaxie == String(e["id"]) and _ecart(v, w) == 0.0,
		"Galaxie inventée : même étoile", "%s, retrouvée par son identifiant, écart %s m" % [b.reperes.nom_courant(), _g(_ecart(v, w))])
	_voler([a, b], 10.0)
	_resultat(_ecart(v, w) < 0.001, "Galaxie inventée : la suite est la même", "après 10 s : %s m d'écart" % _g(_ecart(v, w)))
	await _fin([a, b])
	Partie.choisir_depart("")
	var c = await _jeu("")
	_resultat(int(c.galaxie.graine) == 0, "Galaxie : vol suivant normal", "« Jouer » reprend le choix du joueur (Voie lactée)")
	await _fin([c])


# =====================================================================
func _tests_cabine_et_refus() -> void:
	Partie.choisir_galaxie(Partie.GALAXIE_VOIE_LACTEE)
	var a = await _jeu("")
	var v = a.vaisseau
	if v.vie == null:
		_resultat(false, "Cabine", "le chasseur n'a pas de cabine")
		await _fin([a])
		return
	# une paroi casse, la vanne est ouverte, une partie de l'air est partie, les réserves ont servi
	var c: Dictionary = v.vie.comps[0]
	var w0: Dictionary = c["parois"][0]
	w0["casse"] = true
	(c["trous"] as Array).append({"nom": w0["nom"], "surface": w0["surface"], "centre": w0["centre"], "normale": w0["normale"], "raison": "paroi cassée"})
	c["m_o2"] = float(c["m_o2"]) * 0.5
	v.vie.reserve_o2 *= 0.25
	v.vie.ouvrir_vanne(true)
	var trous: int = (c["trous"] as Array).size()
	SauvegardeVol.ecrire(a, FICHIER_ESSAI)
	var b = await _jeu_repris()
	var c2: Dictionary = b.vaisseau.vie.comps[0]
	_resultat(bool(c2["parois"][0]["casse"]) and (c2["trous"] as Array).size() == trous,
		"Cabine : paroi cassée", "« %s » reste cassée, %d trou(s)" % [String(w0["nom"]), trous])
	_resultat(absf(float(c2["m_o2"]) - float(c["m_o2"])) < 1e-9 and absf(b.vaisseau.vie.reserve_o2 - v.vie.reserve_o2) < 1e-9
		and b.vaisseau.vie.vanne_ouverte, "Cabine : air, réserves, vanne",
		"%.1f kPa dans la cabine, %.2f kg d'oxygène en réserve, vanne ouverte" % [b.vaisseau.vie.pression_cabine() / 1000.0, b.vaisseau.vie.reserve_o2])
	# écrasé : pas d'enregistrement, le dernier bon moment est gardé
	var avant := FileAccess.get_file_as_string(FICHIER_ESSAI)
	b.vaisseau.ecrase = true
	var ok: bool = b.sauver_vol(true)
	_resultat(not ok and FileAccess.get_file_as_string(FICHIER_ESSAI) == avant, "Écrasé : pas enregistré",
		"le vol d'avant est gardé (« %s »)" % SauvegardeVol.refus(b))
	await _fin([a, b])


# =====================================================================
func _tests_accueil() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FICHIER_ESSAI))
	var acc = load("res://scenes/accueil.tscn").instantiate()
	acc.fichier_vol = FICHIER_ESSAI
	add_child(acc)
	await _attendre(2)
	acc.maj_bouton_reprendre()
	_resultat(not acc.bouton_reprendre.visible, "Accueil : sans vol enregistré", "pas de bouton « Reprendre le vol »")
	await _fin([acc])
	var a = await _jeu("")
	a.sauver_vol(true)
	await _fin([a])
	acc = load("res://scenes/accueil.tscn").instantiate()
	acc.fichier_vol = FICHIER_ESSAI
	add_child(acc)
	await _attendre(2)
	acc.maj_bouton_reprendre()
	_resultat(acc.bouton_reprendre.visible and acc.bouton_reprendre.text.contains("km"), "Accueil : bouton « Reprendre le vol »",
		acc.bouton_reprendre.text.replace("\n", " — "))
	await _fin([acc])


# =====================================================================
## Moins de texte à l'écran (Gwenaël, 09/12) : 3 niveaux sur la touche de l'aide, « Posé » qui s'efface.
func _tests_affichage() -> void:
	var chemin := ProjectSettings.globalize_path("user://affichage.cfg")
	var avant := FileAccess.get_file_as_bytes(chemin) if FileAccess.file_exists(chemin) else PackedByteArray()
	DirAccess.remove_absolute(chemin)
	var j = await _jeu(Partie.DEPART_HANGAR)
	# au départ : épuré, ni l'aide ni le grand tableau ; dehors, 3 à 5 lignes seulement
	j.vue_interieure = false
	j._appliquer_vue()
	var court: String = j.texte_infos_courtes()
	var n_court := court.split("\n").size()
	_resultat(j.niveau_infos == 0 and not j.aide.visible and not j.hud.visible and j.hud_court.visible
		and n_court >= 3 and n_court <= 5 and court.contains("VITESSE") and court.contains("ALTITUDE") and court.contains("GAZ"),
		"Affichage épuré au départ", "%d lignes : %s" % [n_court, court.replace("\n", " | ")])
	j.vue_interieure = true
	j._appliquer_vue()
	_resultat(not j.hud_court.visible and not j.hud.visible and not j.aide.visible, "Cockpit épuré : aucun bloc de texte", "")
	j.vaisseau.degats_coque = 0.2
	j._appliquer_infos()
	var cockpit_degats: String = j.hud_court.text
	j.vaisseau.degats_coque = 0.0
	j._appliquer_infos()
	_resultat(j.hud_court.visible == false and cockpit_degats.begins_with("DÉGÂTS") and cockpit_degats.split("\n").size() == 1,
		"Cockpit : seuls les dégâts restent écrits", "« %s »" % cockpit_degats)
	# touche de l'aide : touches, puis tous les chiffres (aussi dans le cockpit), puis retour à l'épuré
	j.changer_niveau_infos()
	var lignes_aide: PackedStringArray = String(j.aide.text).split("\n")
	_resultat(j.aide.visible and not j.hud.visible and lignes_aide.size() <= 14, "Niveau 1 : les touches, rangées",
		"%d lignes" % lignes_aide.size())
	j.changer_niveau_infos()
	_resultat(j.hud.visible and not j.aide.visible and not j.hud_court.visible, "Niveau 2 : tous les chiffres, même dans le cockpit", "")
	var cfg := ConfigFile.new()
	cfg.load("user://affichage.cfg")
	var retenu := int(cfg.get_value("affichage", "niveau_infos", -1))
	j.changer_niveau_infos()
	_resultat(j.niveau_infos == 0 and not j.hud.visible and not j.aide.visible and retenu == 2, "Retour à l'épuré, choix retenu",
		"niveau retenu dans le fichier : %d" % retenu)
	# « Posé » : écrit en touchant le sol, effacé quelques secondes après
	j._helios_info = ""   # (un programme retrouvé d'un autre essai écrirait sa ligne ici aussi)
	j._etait_au_sol = false
	j._mettre_a_jour_message()
	var pose := String(j.message.text)
	j._pose_fin = 0
	j._mettre_a_jour_message()
	_resultat(pose.begins_with("Posé") and String(j.message.text) == "", "« Posé » s'efface", "« %s » puis « %s »" % [pose, j.message.text])
	await _fin([j])
	DirAccess.remove_absolute(chemin)
	if avant.size() > 0:
		var f := FileAccess.open(chemin, FileAccess.WRITE)
		f.store_buffer(avant)


## Paramètres du jeu (11/12/2026) : menu Échap, électricité coupée, vent coupé, texte de R-7, réglages par défaut
## dans les essais.
func _tests_parametres() -> void:
	var j = await _jeu(Partie.DEPART_HANGAR)
	_resultat(j.parametres == Parametres.defauts(), "Paramètres : les essais prennent les réglages de départ",
		"%d réglages" % j.parametres.size())
	# Échap : le menu du vol s'ouvre et fige le vol ; Échap le referme
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.pressed = true
	j._unhandled_input(e)
	var ouvert: bool = j.menu_jeu != null and j._vol_fige() and j._ecran_ouvert()
	j.menu_jeu.ouvrir_parametres()
	await _attendre(1)
	var avec_params: bool = j.menu_jeu.ecran_parametres != null
	j._unhandled_input(e)   # ferme les paramètres
	var params_fermes: bool = j.menu_jeu != null and j.menu_jeu.ecran_parametres == null
	j._unhandled_input(e)   # ferme le menu
	_resultat(ouvert and avec_params and params_fermes and j.menu_jeu == null and not j._vol_fige(),
		"Menu Échap : ouvre, paramètres, referme", "")
	# nuages, ombres, taille d'image changés en plein vol
	j.parametres["nuages"] = "non"
	j.parametres["ombres"] = false
	j.parametres["resolution"] = "60"
	j.nuages.pas = 0
	j.appliquer_parametres_image()
	var ombre_ok: bool = not j.avec_lumiere or not j.lumiere.lumiere_soleil.shadow_enabled
	_resultat(ombre_ok and is_equal_approx(j.get_viewport().scaling_3d_scale, 0.6) and j.nuages.pas == 0,
		"Paramètres d'image appliqués en vol", "image %.2f" % j.get_viewport().scaling_3d_scale)
	j.parametres = Parametres.defauts()
	j.nuages.pas = 16
	j.appliquer_parametres_image()
	j.get_viewport().scaling_3d_scale = 1.0
	# texte de R-7 : court, caché, complet
	if j.droide != null and j.droide.bulle != null:
		j.droide.regler_mode_texte("court")
		var court: bool = j.droide.bulle.max_lines_visible == 6 and j.droide.bulle.visible
		j.droide.regler_mode_texte("cache")
		var cache: bool = not j.droide.bulle.visible
		j.droide.regler_mode_texte("complet")
		_resultat(court and cache and j.droide.bulle.max_lines_visible == -1, "Texte de R-7 : court, caché, complet", "")
	await _fin([j])
	# électricité coupée : un propulseur relié par un fil revient au pilote
	var p = Plan.new()
	p.charger("res://vaisseaux/sterne.plan.json")
	var v = VaisseauPhysique.new(p)
	var cible := {}
	for t in v.moteurs + v.rcs:
		cible = t
		break
	cible["circuit"] = true   # comme un propulseur dont la commande est reliée par un fil
	v.couper_electricite()
	var libres: bool = (v.moteurs + v.rcs).all(func(t): return not bool(t.get("circuit", false)))
	_resultat(v.circuits == null and not v.electricite and libres, "Électricité coupée : propulseurs au pilote",
		"%d propulseurs" % (v.moteurs.size() + v.rcs.size()))
	var bord = load("res://scripts/helios9/ordinateurs_bord.gd").new(v)
	_resultat(not bord.cables, "Électricité coupée : HELIOS-9 sans câbles", "")
	# vent coupé : air calme
	Engine.set_meta("vent_actif", false)
	var calme = Atmosphere.new(6371000.0, 7.29e-5).activer_vent(1)
	Engine.set_meta("vent_actif", true)
	var venteux = Atmosphere.new(6371000.0, 7.29e-5).activer_vent(1)
	_resultat(calme.meteo == null and venteux.meteo != null, "Vent coupé : air calme", "")
