extends Node
## Tests du droïde R-7 (à part des tests de physique).
## 1) Sans IA : chaque fonction du droïde agit bien sur le vrai vaisseau et le vrai pilote auto.
## 2) Avec le vrai modèle Qwen3 (si l'extension et le fichier sont là) : il choisit la bonne
##    fonction pour une liste d'ordres en français. Lent (environ 6 s par ordre).
## Ligne de commande :
##   Godot_console.exe --headless --path . res://scenes/tests_droide.tscn
##   (ajouter -- --sans-ia pour ne faire que la partie 1)

const VaisseauPhysique = preload("res://scripts/physique/vaisseau_physique.gd")
const PiloteAuto = preload("res://scripts/physique/pilote_auto.gd")
const Droide = preload("res://scripts/droide.gd")
const DroideHel = preload("res://scripts/droide_hel.gd")

## ordre, fonction attendue ("" = aucune), argument attendu (null = ne pas vérifier)
const ORDRES := [
	["Stabilise le vaisseau, on tourne dans tous les sens !", "stabiliser:true", null],
	["Garde le cap.", "garder_cap", null],
	["Arrête-nous ici.", "s_arreter", null],
	["Pose-nous sur la planète.", "atterrir", null],
	["Atterris.", "atterrir", null],
	["Sors le train d'atterrissage.", "sortir_train:true", null],
	["Rentre le train.", "sortir_train:false", null],
	["Replie les ailes.", "ouvrir_ailes:false", null],
	["Passe en vol vertical, on va se poser.", "vol_vertical:true", null],
	["On va à quelle vitesse ?", "question:vitesse", null],
	["Quelle est notre altitude ?", "question:altitude", null],
	["Combien de g on prend ?", "question:g", null],
	["Le train est sorti ?", "question:train|question:tout", null],
	["Coupe le pilote automatique, je reprends la main.", "couper_pilote_auto", null],
	["Raconte-moi une blague.", "", null],
	["Mets-nous en orbite.", "mettre_en_orbite", null],
	["Emmène-nous sur la lune.", "aller_vers:lune", null],
	["Va jusqu'à la lune.", "aller_vers:lune", null],
	["Explique-moi la commande wait.", "hel_expliquer", null],
	["Écris un programme qui allume engine pendant 3 secondes.", "hel_ecrire", null],
]


class FauxJeu extends Node:
	var vaisseau
	var ordinateur
	var stabilisateur := false
	var ecran_touches = null


var reussis := 0
var rates := 0


func _ready() -> void:
	var jeu := FauxJeu.new()
	jeu.vaisseau = VaisseauPhysique.new()
	jeu.vaisseau.gm = 9.81 * 600000.0 * 600000.0
	jeu.vaisseau.rayon_planete = 600000.0
	jeu.vaisseau.placer_en_orbite(100000.0)
	jeu.vaisseau.autres_astres.append({"nom": "lune", "gm": 2.8e9, "x": 6.0e6, "y": 0.0, "z": 0.0, "rayon": 150000.0})
	jeu.ordinateur = PiloteAuto.new()
	add_child(jeu)
	var d = Droide.new()
	add_child(d)
	d.installer(jeu, null, null)
	await _partie_sans_ia(d, jeu)
	if "--sans-ia" in OS.get_cmdline_user_args():
		await _partie_dans_le_jeu()
		_fin()
		return
	await _partie_avec_ia(d, jeu)
	await _partie_dans_le_jeu()
	_fin()


## 3) Dans le vrai jeu : le droïde est bien branché, et le clavier est ignoré pendant qu'on lui écrit.
func _partie_dans_le_jeu() -> void:
	print("--- Droïde dans le vrai jeu ---")
	var j = (load("res://scenes/jeu.tscn") as PackedScene).instantiate()
	add_child(j)
	_verifier("le jeu crée le droïde", j.droide != null)
	_verifier("le droïde trouve sa tête dans le modèle 3D", j.droide.tete != null)
	j.droide.ouvrir_saisie(true)
	var gaz_avant: float = j.gaz
	Input.action_press("gaz_plus")
	for i in 30:
		await get_tree().physics_frame
	Input.action_release("gaz_plus")
	_verifier("saisie ouverte : Z (poussée) ignoré", j.gaz == gaz_avant, "gaz %.2f" % j.gaz)
	j.droide.ouvrir_saisie(false)
	Input.action_press("gaz_plus")
	for i in 30:
		await get_tree().physics_frame
	Input.action_release("gaz_plus")
	_verifier("saisie fermée : Z remarche", j.gaz > gaz_avant)
	if j.helios != null and DroideHel.disponible():
		var noms: PackedStringArray = j.helios.noms_appareils()
		_verifier("R-7 voit les vrais appareils du vaisseau (%d)" % noms.size(), noms.size() > 0 and j.droide.appareils() == noms)
		j.droide.programme_propose = "start %s\nwait (60)\nstop %s" % [noms[0], noms[0]]
		var r: String = j.droide.installer_programme()
		_verifier("« installe le programme » l'envoie à l'ordinateur de bord", r.contains("installé"), r)
		var c2: Dictionary = j.droide.programme_cible("Explique le programme r7")
		_verifier("« explique le programme r7 » lit le programme installé", c2.get("texte", "") == j.droide.programme_propose, str(c2))
		j.helios.arreter()
	if ClassDB.class_exists("NobodyWhoChat") and FileAccess.file_exists(Droide.MODELE) and not "--sans-ia" in OS.get_cmdline_user_args():
		var ok: bool = await j.droide.charger()
		if ok:
			await j.droide.ordonner("Sors le train d'atterrissage.")
			_verifier("dans le jeu, « Sors le train » sort le vrai train", j.vaisseau.train_consigne == 1.0)
			await j.droide.ordonner("Garde le cap.")
			_verifier("dans le jeu, « Garde le cap » active le vrai pilote auto", j.ordinateur.mode == PiloteAuto.CAP)
			await j.droide.ordonner("Emmène-nous sur la lune.")
			_verifier("dans le jeu, « Emmène-nous sur la lune » part vers la vraie lune", j.ordinateur.mode == PiloteAuto.ALLER and j.ordinateur.destination == "lune", j.ordinateur.nom_mode())
			j.ordinateur.activer(PiloteAuto.AUCUN, j.vaisseau)
	j.queue_free()


func _verifier(nom: String, ok: bool, detail := "") -> void:
	if ok:
		reussis += 1
		print("[OK]    ", nom)
	else:
		rates += 1
		print("[RATÉ]  ", nom, "  ", detail)


func _partie_sans_ia(d, jeu) -> void:
	print("--- Droïde, sans IA ---")
	d.garder_cap()
	_verifier("garder_cap active le mode CAP", jeu.ordinateur.mode == PiloteAuto.CAP)
	d.s_arreter()
	_verifier("s_arreter active le mode ARRET", jeu.ordinateur.mode == PiloteAuto.ARRET)
	d.atterrir()
	_verifier("atterrir active le mode ATTERRIR", jeu.ordinateur.mode == PiloteAuto.ATTERRIR)
	d.couper_pilote_auto()
	_verifier("couper_pilote_auto rend la main", jeu.ordinateur.mode == PiloteAuto.AUCUN)
	d.sortir_train(true)
	_verifier("sortir_train(true)", jeu.vaisseau.train_consigne == 1.0)
	d.sortir_train(false)
	_verifier("sortir_train(false)", jeu.vaisseau.train_consigne == 0.0)
	d.ouvrir_ailes(false)
	_verifier("ouvrir_ailes(false)", jeu.vaisseau.ailes_consigne == 0.0)
	d.ouvrir_ailes(true)
	d.vol_vertical(true)
	_verifier("vol_vertical(true)", jeu.vaisseau.vertical_consigne == 1.0)
	d.vol_vertical(false)
	d.stabiliser(true)
	_verifier("stabiliser(true)", jeu.stabilisateur == true)
	d.stabiliser(false)
	var alt: String = d.question("altitude")
	_verifier("question(altitude) donne 100 km", alt.contains("100 km"), alt)
	var vit: String = d.question("vitesse")
	_verifier("question(vitesse) donne la vitesse orbitale", vit.contains("%.0f m/s" % jeu.vaisseau.vitesse()), vit)
	var tout: String = d.question("n'importe quoi")
	_verifier("sujet inconnu : état complet", tout.contains("Altitude") and tout.contains("Train"), tout)
	_verifier("nettoyer enlève <think>", Droide.nettoyer("<think>\nhmm\n</think>\n\nTrain sorti.") == "Train sorti.")
	_verifier("rattrape un appel écrit en texte", d.rattraper('{"name": "question", "arguments": {"sujet": "altitude"}}').contains("100 km"))
	d.rattraper('<tool_call>{"name": "sortir_train", "arguments": {"sortir": false}')
	_verifier("rattrape un appel coupé (train rentré)", jeu.vaisseau.train_consigne == 0.0 and "sortir_train:false" in d.appels)
	_verifier("rattrape <question>g</question>", d.rattraper("<question>g</question>").contains(" g."))
	d.action_outil("ailes", "replier")
	_verifier("ailes : replier", jeu.vaisseau.ailes_consigne == 0.0)
	d.action_outil("ailes", "ouvrir")
	_verifier("ailes : ouvrir", jeu.vaisseau.ailes_consigne == 1.0)
	d.action_outil("train", "sortir")
	d.action_outil("train", "rentrer")
	_verifier("train : rentrer", jeu.vaisseau.train_consigne == 0.0)
	_verifier("sens : « Rentre le train. »", Droide.sens_ordre("Rentre le train.") == -1)
	_verifier("sens : « Sors le train d'atterrissage. »", Droide.sens_ordre("Sors le train d'atterrissage.") == 1)
	_verifier("sens : « Passe en vol vertical, on va se poser. »", Droide.sens_ordre("Passe en vol vertical, on va se poser.") == 1)
	_verifier("sens : « Replie les ailes »", Droide.sens_ordre("Replie les ailes") == -1)
	_verifier("sens : « Coupe le stabilisateur »", Droide.sens_ordre("Coupe le stabilisateur") == -1)
	_verifier("sens : « Le train ? » pas clair", Droide.sens_ordre("Le train ?") == 0)
	d.ordre_en_cours = "Rentre le train."
	d.action_outil("train", "sortir")
	_verifier("le verbe de l'ordre corrige le sens choisi par l'IA", jeu.vaisseau.train_consigne == 0.0)
	d.ordre_en_cours = ""
	_verifier("atterrissage : « Atterris. »", Droide.est_atterrissage("Atterris."))
	_verifier("atterrissage : « Pose-nous sur la planète. »", Droide.est_atterrissage("Pose-nous sur la planète."))
	_verifier("pas atterrissage : « Sors le train d'atterrissage. »", not Droide.est_atterrissage("Sors le train d'atterrissage."))
	_verifier("pas atterrissage : « On atterrit quand ? »", not Droide.est_atterrissage("On atterrit quand ?"))
	_verifier("texte normal : rien à rattraper", d.rattraper("Bonjour pilote.") == "")
	_verifier("tous les sujets ont une réponse", Droide.SUJETS.all(func(s): return d.etat(s) != ""))
	# pilote auto : orbite et voyage
	d.mettre_en_orbite()
	_verifier("mettre_en_orbite active le mode ORBITE", jeu.ordinateur.mode == PiloteAuto.ORBITE)
	d.aller_vers("lune")
	_verifier("aller_vers(lune) active le mode ALLER vers la lune", jeu.ordinateur.mode == PiloteAuto.ALLER and jeu.ordinateur.destination == "lune")
	var deja: String = d.aller_vers("planète")
	_verifier("aller_vers(planète) depuis la planète : déjà là", deja.contains("déjà"), deja)
	_verifier("rattrape <aller_vers>lune</aller_vers>", d.rattraper("<aller_vers>lune</aller_vers>").contains("lune") and jeu.ordinateur.destination == "lune")
	d.couper_pilote_auto()
	# HEL-Lang
	for c in [["Explique-moi la commande wait.", "expliquer"], ["C'est quoi always repeat ?", "expliquer"],
			["Écris un programme qui allume engine 3 secondes", "ecrire"], ["Installe le programme.", "installer"],
			["Lance les programmes.", "lancer"], ["Arrête les programmes", "arreter"], ["Sors le train.", ""],
			["Arrête-nous ici.", ""], ["Que fait send ?", "expliquer"], ["Explique le programme r7.", "expliquer_programme"],
			["Que fait mon programme ?", "expliquer_programme"], ["Corrige le programme moteur", "corriger"],
			["Pourquoi mon programme est refusé ?", "corriger"], ["Explique ce code :\n```\nstart engine\n```", "expliquer_programme"],
			["Répare ce code :\nstart engin", "corriger"], ["Pourquoi on tourne ?", ""]]:
		_verifier("HEL-Lang : « %s » → %s" % [c[0], c[1] if c[1] != "" else "pas HEL-Lang"], Droide.genre_hel(c[0]) == c[1], Droide.genre_hel(c[0]))
	_verifier("extraire le code entre ```", DroideHel.extraire_code("<think></think>Voilà :\n```hel\nstart engine\nwait (60)\n```\nFini.") == "start engine\nwait (60)")
	_verifier("corrige « always repeat (5) » en « repeat (5) »", DroideHel.corriger("always repeat (5)\n    start engine") == "repeat (5)\n    start engine")
	_verifier("installer sans programme écrit : refusé poliment", d.installer_programme().contains("pas encore"))
	_verifier("expliquer sans programme : R-7 demande lequel", d.programme_cible("explique le programme").has("erreur"))
	var cible: Dictionary = d.programme_cible("Explique ce code :\n```\nstart engine\nwait (60)\n```")
	_verifier("le code écrit dans l'ordre est lu", cible.get("texte", "") == "start engine\nwait (60)", str(cible))
	_verifier("le code après un retour à la ligne est lu", d.programme_cible("Corrige :\nstart engin").get("texte", "") == "start engin")
	_verifier("la demande de correction donne l'erreur du moteur et le code",
		DroideHel.demande_correction("start engin", "ligne 1 : Appareil inconnu") == "Corrige ce programme (erreur du moteur : ligne 1 : Appareil inconnu) :\n```\nstart engin\n```")
	_verifier("la demande d'explication a la forme de l'entraînement", DroideHel.demande_explication("stop engine\n") == "Explique ce programme :\n```\nstop engine\n```")
	if DroideHel.disponible():
		_verifier("R-7 connaît les commandes du moteur C++ (%d)" % DroideHel.commandes().size(), DroideHel.commandes().size() > 30)
		for c in [["Explique-moi la commande wait.", "wait ("], ["C'est quoi always repeat ?", "always repeat"], ["Comment on envoie un message ?", "send"],
				["Comment répéter 10 fois ?", "repeat ("], ["Comment lire la température ?", "ask"], ["Comment allumer un appareil ?", "start"]]:
			var e: String = DroideHel.expliquer(c[0])
			_verifier("expliquer « %s » parle de %s" % [c[0], c[1]], e.begins_with("« " + c[1]), e.substr(0, 80))
		for ex in DroideHel.EXEMPLES:
			var code := String(ex[1]).replace("{moteur}", "engine")
			_verifier("exemple vérifié par le moteur : %s" % ex[0], bool(DroideHel.verifier(code, PackedStringArray(["engine"]))["ok"]), DroideHel.verifier(code, PackedStringArray(["engine"]))["erreurs"])
		_verifier("un programme faux est refusé par le moteur", not bool(DroideHel.verifier("start moteur imaginaire", PackedStringArray(["engine"]))["ok"]))
		for g in [["Écris un pilote automatique qui tient 300 m", "ecrire"], ["Fais un autopilote pour se poser", "ecrire"],
				["Active le pilote automatique", ""]]:
			_verifier("« %s » → %s" % [g[0], g[1] if g[1] != "" else "pas un programme"], Droide.genre_hel(g[0]) == g[1], Droide.genre_hel(g[0]))
		# 05/12 : R-7 connaît les capteurs et la fiche de vol du vaisseau (pour écrire un pilote automatique)
		var cap_avant: Dictionary = DroideHel.capteurs_connus
		var fiche_avant: String = DroideHel.fiche_vaisseau
		DroideHel.capteurs_connus = {}
		_verifier("sans capteur, ask nav1_alt est refusé", not bool(DroideHel.verifier("ask nav1_alt", PackedStringArray(["engine"]))["ok"]))
		DroideHel.capteurs_connus = {"nav1_alt": "altitude, m"}
		DroideHel.fiche_vaisseau = "poids 1000 N ; pour monter tout droit, part de la poussée : engine 1"
		var cons := DroideHel.consigne_courte(PackedStringArray(["engine"]))
		_verifier("avec le capteur, ask nav1_alt est accepté", bool(DroideHel.verifier("ask nav1_alt\nput power(engine) to (nav1_alt)", PackedStringArray(["engine"]))["ok"]))
		_verifier("la consigne donne les capteurs et la fiche de vol", cons.contains("Capteurs : nav1_alt (altitude, m).") and cons.ends_with("Vaisseau : poids 1000 N ; pour monter tout droit, part de la poussée : engine 1."), cons)
		DroideHel.capteurs_connus = cap_avant
		DroideHel.fiche_vaisseau = fiche_avant
		# 06/12 : R-7 se relit contre la table de mélange de la fiche (ligne mal recopiée → ligne de la fiche)
		var mel_avant: Dictionary = DroideHel.melange_connu
		DroideHel.melange_connu = {"rcs a": "rz * 6.32", "moteur": "poussee * 0.6 + rx * 29.5"}
		var relu := DroideHel.aligner_melange("poussee = 10\nrx = 0\nrz = 0\nalways repeat\n    put power(rcs a) to (pz * 6.32)\n    put power(moteur) to (poussee * 0.6 + rx * 29.5)")
		_verifier("relecture : une ligne mal recopiée de la fiche est remise", relu.contains("    put power(rcs a) to (rz * 6.32)") and relu.contains("put power(moteur) to (poussee * 0.6 + rx * 29.5)"), relu)
		var sans_rz := "poussee = 10\nput power(rcs a) to (pz * 6.32)"
		_verifier("relecture : rien n'est changé si la variable de la fiche manque", DroideHel.aligner_melange(sans_rz) == sans_rz)
		DroideHel.melange_connu = mel_avant
		var lignes := DroideHel.expliquer_lignes("start engine\nwait (60)")
		_verifier("explication sans IA : une ligne par instruction", lignes.split("\n").size() == 2 and lignes.begins_with("1. start engine → "), lignes)
		var deja_bon: String = await d.corriger_programme("Corrige :\nstart engine")
		_verifier("corriger un programme déjà accepté : R-7 le dit", deja_bon.contains("accepte"), deja_bon)
		var consigne := DroideHel.consigne_code("envoie la température toutes les secondes", PackedStringArray(["engine", "cooler"]))
		_verifier("la consigne d'écriture cite send et les appareils", consigne.contains("send") and consigne.contains("engine, cooler"))
	else:
		print("(moteur HEL-Lang absent : vérifications HEL-Lang sautées)")


func _partie_avec_ia(d, jeu) -> void:
	print("--- Droïde, avec le vrai modèle ---")
	if not ClassDB.class_exists("NobodyWhoChat") or not FileAccess.file_exists(Droide.MODELE):
		print("(extension ou modèle absent : partie sautée)")
		return
	var debut := Time.get_ticks_msec()
	var ok_charge: bool = await d.charger()
	_verifier("chargement du modèle (%.1f s)" % ((Time.get_ticks_msec() - debut) / 1000.0), ok_charge)
	if not ok_charge:
		return
	var bons := 0
	var total := 0.0
	for o in ORDRES:
		jeu.ordinateur.activer(PiloteAuto.AUCUN, jeu.vaisseau)
		var t0 := Time.get_ticks_msec()
		var rep: String = await d.ordonner(o[0])
		var s := (Time.get_ticks_msec() - t0) / 1000.0
		total += s
		var attendu: String = o[1]
		var ok: bool = (attendu == "" and d.appels.is_empty()) or (attendu != "" and Array(attendu.split("|")).any(func(a): return a in d.appels))
		ok = ok and not "hel_refuse" in d.appels
		if ok:
			bons += 1
		print("%s « %s » → %s en %.1f s : %s" % ["[OK]  " if ok else "[RATÉ]", o[0],
			", ".join(d.appels) if d.appels.size() else "aucune", s, rep])
	print("BILAN IA : %d / %d ordres compris, %.1f s en moyenne" % [bons, ORDRES.size(), total / ORDRES.size()])
	# module HEL-Lang entraîné (ia/r7-hel.gguf, outils/droide) : il doit écrire exactement le bon programme
	if FileAccess.file_exists(Droide.MODELE_HEL):
		var attendus := [["Écris un programme qui allume engine pendant 10 secondes.", "start engine\nwait (600)\nstop engine"],
			["Crée un programme qui coupe engine si la température dépasse 700.", "always repeat\n    ask temp\n    if temp > 700\n    then stop engine"],
			["Écris un programme qui envoie la pression sur le réseau toutes les 2 secondes.", "always repeat frequency (120)\n    ask pressure\n    send pressure"]]
		for a in attendus:
			var t1 := Time.get_ticks_msec()
			await d.ordonner(a[0])
			_verifier("module HEL-Lang entraîné : « %s » (%.1f s)" % [a[0], (Time.get_ticks_msec() - t1) / 1000.0], d.programme_propose == a[1], d.programme_propose)
		var t2 := Time.get_ticks_msec()
		var ex: String = await d.ordonner("Explique ce programme :\n```\nrepeat (3)\n    start engine\n    wait (240)\n    stop engine\n```")
		_verifier("module HEL-Lang : explique un programme (%.1f s)" % ((Time.get_ticks_msec() - t2) / 1000.0),
			"hel_expliquer_programme" in d.appels and ex.contains("3 fois") and ex.contains("4 secondes") and ex.contains("engine"), ex)
		t2 = Time.get_ticks_msec()
		var co: String = await d.ordonner("Corrige ce programme :\n```\nalways repeat (4)\n    start engine\n    wait (60)\n    stop engine\n```")
		_verifier("module HEL-Lang : corrige un programme refusé (%.1f s)" % ((Time.get_ticks_msec() - t2) / 1000.0),
			d.programme_propose == "repeat (4)\n    start engine\n    wait (60)\n    stop engine", co)
	else:
		print("(module HEL-Lang entraîné absent : %s)" % Droide.MODELE_HEL)
	# le petit modèle n'est pas parfait : on accepte 2 ratés
	_verifier("au moins %d ordres sur %d compris (%d)" % [ORDRES.size() - 2, ORDRES.size(), bons], bons >= ORDRES.size() - 2)


func _fin() -> void:
	print("=== Droïde : %d réussis, %d ratés ===" % [reussis, rates])
	get_tree().quit(0 if rates == 0 else 1)
