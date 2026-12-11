extends Node
## Droïde R-7 : petite IA locale (Qwen3-0.6B, extension NobodyWho) qui comprend les ordres du
## pilote en français et appelle les fonctions du vaisseau.
##
## Il sert aux ordres CALMES (environ 6 s de réflexion sur ce PC) : le pilotage fin et les
## urgences restent aux touches. Il ne fait rien de magique : il appuie sur les mêmes
## commandes que le pilote (pilote auto, train, ailes, vol vertical, stabilisateur).
##
## Il connaît aussi HEL-Lang, le langage des ordinateurs du vaisseau (droide_hel.gd, tiré de la table
## du moteur C++) : il explique une commande, écrit un petit programme (vérifié par le vrai moteur avant
## d'être montré) et l'installe sur l'ordinateur de bord quand le pilote le lui demande.
##
## Entrée : parler au droïde (Entrée pour envoyer, Échap pour annuler).
## Sans l'extension ou sans le fichier du modèle, le jeu marche normalement : le droïde le dit.

const PiloteAuto = preload("res://scripts/physique/pilote_auto.gd")
const DroideHel = preload("res://scripts/droide_hel.gd")
const MODELE := "res://ia/Qwen_Qwen3-0.6B-Q4_K_M.gguf"
## Modèle entraîné sur HEL-Lang (outils/droide : Qwen3-0.6B + 1 450 exemples vérifiés par le moteur).
## S'il est là, c'est lui qui écrit les programmes (consigne courte, plus juste et plus rapide) ;
## sinon le modèle de base s'en charge avec une longue consigne (commandes + exemples).
const MODELE_HEL := "res://ia/r7-hel.gguf"
const THREADS := 2              # cœurs de calcul laissés à l'IA (le PC en a 4 : on en garde pour le jeu)
const DUREE_BULLE := 10.0       # s d'affichage de la réponse
const CONSIGNE := "Tu es R-7, le droïde du vaisseau spatial. Le pilote te parle en français. " \
	+ "Quand il donne un ordre ou pose une question sur le vaisseau, appelle la fonction qui convient, " \
	+ "puis réponds en une phrase courte en français, avec les chiffres donnés par la fonction. " \
	+ "Si aucune fonction ne convient, dis-le simplement."
## Choix fixes de la fonction « question » (le modèle ne peut pas en inventer d'autres).
## Astres où il sait aller (noms de vaisseau.autres_astres).
const DESTINATIONS := ["lune", "planète"]
const FICHIER_R7 := "r7.program"   # programme écrit par R-7, installé sur l'ordinateur de bord
const SUJETS := ["vitesse", "altitude", "g", "orbite", "train", "ailes", "vol_vertical", "pilote_auto", "tout"]

var jeu                          # nœud du jeu : vaisseau, ordinateur, stabilisateur
var chat = null
var chat_hel = null              # le modèle entraîné sur HEL-Lang, chargé au premier programme demandé
var pret := false                # modèle chargé
var occupe := false              # en train de réfléchir
var ecrit := false               # la boîte de saisie est ouverte (le jeu ignore alors clavier et manette)
var en_attente := ""             # ordre reçu pendant qu'il réfléchissait
var appels: PackedStringArray = []   # fonctions appelées pour l'ordre en cours (pour les tests)
var derniere_reponse := ""
var ordre_en_cours := ""        # texte de l'ordre en cours (pour vérifier le sens : sortir ou rentrer…)
var tete: Node3D = null
var bras: Array = []             # [nœud, rotation de repos]
var _repos_tete := Vector3.ZERO
var _t := 0.0
var _bulle_reste := 0.0
var saisie: LineEdit
var resultats: PackedStringArray = []   # ce que les fonctions appelées ont répondu (la réponse donnée au pilote)
var programme_propose := ""      # dernier programme HEL-Lang écrit par R-7 (vérifié), en attente de « installe-le »
var fichier_propose := FICHIER_R7   # où l'installer (r7.program, ou le programme du joueur que R-7 a corrigé)
var bulle: Label
## Paramètres (11/12/2026) : « court » (6 lignes au plus, le reste coupé), « complet », « cache » (rien d'affiché).
## Avant, un long programme remplissait la moitié de l'écran et cachait tout.
var mode_texte := "court"
const LIGNES_COURT := 6


## couche : CanvasLayer du HUD (null dans les tests). modele_droide : nœud du modèle 3D (ou null).
func installer(le_jeu, couche: CanvasLayer, modele_droide: Node) -> void:
	jeu = le_jeu
	if modele_droide != null:
		tete = modele_droide.find_child("Droide_tete", true, false) as Node3D
		for n in modele_droide.find_children("Droide_bras_*", "Node3D", true, false):
			if not String(n.name).ends_with("_coude") and not String(n.name).ends_with("_epaule"):
				bras.append([n, n.rotation])
		if tete != null:
			_repos_tete = tete.rotation
	if couche == null:
		return
	bulle = Label.new()
	bulle.add_theme_font_size_override("font_size", 18)
	bulle.add_theme_color_override("font_color", Color(0.6, 0.85, 1.0))
	bulle.add_theme_color_override("font_outline_color", Color.BLACK)
	bulle.add_theme_constant_override("outline_size", 6)
	bulle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bulle.anchor_left = 0.5
	bulle.anchor_right = 0.5
	bulle.anchor_top = 1.0
	bulle.anchor_bottom = 1.0
	bulle.offset_left = -330
	bulle.offset_right = 330
	bulle.offset_top = -480
	bulle.offset_bottom = -70
	bulle.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	couche.add_child(bulle)
	regler_mode_texte(mode_texte)
	saisie = LineEdit.new()
	saisie.placeholder_text = "Ordre au droïde R-7 (Entrée pour envoyer, Échap pour annuler)"
	saisie.anchor_left = 0.5
	saisie.anchor_right = 0.5
	saisie.anchor_top = 1.0
	saisie.anchor_bottom = 1.0
	saisie.offset_left = -330
	saisie.offset_right = 330
	saisie.offset_top = -62
	saisie.offset_bottom = -28
	saisie.visible = false
	saisie.text_submitted.connect(_envoyer)
	couche.add_child(saisie)
	if not ClassDB.class_exists("NobodyWhoChat"):
		_dire("R-7 hors ligne : extension NobodyWho absente (addons/nobodywho).")
	elif not FileAccess.file_exists(MODELE):
		_dire("R-7 hors ligne : fichier %s absent." % MODELE)
	else:
		# Le modèle (≈ 400 Mo, 2 cœurs) n'est chargé qu'au premier ordre (touche Entrée) : tant que
		# personne ne parle à R-7, il ne prend ni mémoire ni temps au jeu.
		_dire("R-7 en veille. Appuie sur Entrée pour lui parler.")


# =====================================================================
# CHARGEMENT ET QUESTIONS AU MODÈLE
# =====================================================================
func charger() -> bool:
	while occupe and not pret:   # déjà en train de charger (ouverture de la saisie) : on attend
		await get_tree().process_frame
	if pret:
		return true
	if not ClassDB.class_exists("NobodyWhoChat") or not FileAccess.file_exists(MODELE):
		return false
	occupe = true
	_dire("R-7 s'allume…")
	var options := {
		"system_prompt": CONSIGNE,
		"tools": outils(),
		"n_ctx": 2048,
		"n_threads": THREADS,
		"use_gpu": false,
		"sampler": ClassDB.class_call_static("NobodyWhoSamplerPresets", "greedy"),
		"template_variables": {"enable_thinking": false},
	}
	chat = await ClassDB.class_call_static("NobodyWhoChat", "create", ProjectSettings.globalize_path(MODELE), options)
	occupe = false
	pret = chat != null
	_dire("R-7 prêt. Appuie sur Entrée pour lui parler." if pret else "R-7 : échec du chargement du modèle.")
	if pret and en_attente != "":
		var o := en_attente
		en_attente = ""
		ordonner(o)
	return pret


## Envoie un ordre au droïde. Renvoie la réponse (texte). Un seul ordre à la fois : un ordre reçu
## pendant la réflexion attend son tour (le plus récent remplace l'ancien).
func ordonner(ordre: String) -> String:
	ordre = ordre.strip_edges()
	if ordre == "":
		return ""
	if not pret:
		en_attente = ordre
		if not occupe:
			if not await charger():
				_dire("R-7 hors ligne.")
		return ""
	if occupe:
		en_attente = ordre
		_dire("R-7 : un instant, je termine l'ordre précédent.")
		return ""
	resultats.clear()
	var genre := genre_hel(ordre)
	if genre != "":
		# HEL-Lang : reconnu directement (le petit modèle n'a pas à choisir parmi encore plus de fonctions)
		appels.clear()
		ordre_en_cours = ordre
		derniere_reponse = await hel(genre, ordre)
		_dire("R-7 : " + derniere_reponse)
		return derniere_reponse
	if est_atterrissage(ordre):
		# ordre d'atterrissage : reconnu directement (le petit modèle le confond avec le train ou
		# l'arrêt quand on lui donne une fonction de plus), donc réponse immédiate
		appels.clear()
		derniere_reponse = atterrir()
		_dire("R-7 : " + derniere_reponse)
		return derniere_reponse
	occupe = true
	appels.clear()
	resultats.clear()
	ordre_en_cours = ordre
	_dire("R-7 réfléchit…")
	await chat.reset_history()      # chaque ordre est indépendant : réponse plus rapide
	var flux = await chat.ask(ordre)
	var reponse = null
	if flux != null:
		reponse = await flux.completed()
	occupe = false
	print("(R-7 brut) ", reponse)
	derniere_reponse = nettoyer(str(reponse) if reponse != null else "")
	if not resultats.is_empty():
		# une fonction a été appelée : on répond avec ce qu'elle a vraiment fait (le petit modèle
		# reformule parfois de travers : « garde le cap » alors qu'il part vers la lune)
		derniere_reponse = " ".join(resultats)
	if appels.is_empty():
		# le petit modèle écrit parfois l'appel en texte au lieu de le faire : on le rattrape
		var rattrape := rattraper(derniere_reponse)
		if rattrape != "":
			derniere_reponse = rattrape
		elif ordre.ends_with("?"):
			derniere_reponse = question("tout")   # une question sur le vaisseau : on donne tout l'état
		elif derniere_reponse.begins_with("<") or derniere_reponse.begins_with("{") or derniere_reponse == "":
			derniere_reponse = "Je n'ai pas compris. Pouvez-vous reformuler ?"
	_dire("R-7 : " + (derniere_reponse if derniere_reponse != "" else "…"))
	if en_attente != "":
		var o := en_attente
		en_attente = ""
		ordonner(o)
	return derniere_reponse


## Si le texte contient un appel de fonction écrit en toutes lettres
## ({"name": "...", "arguments": {...}}), l'exécute et renvoie son résultat ; sinon "".
func rattraper(t: String) -> String:
	var re := RegEx.create_from_string('"name"\\s*:\\s*"(\\w+)"')
	var m := re.search(t)
	if m == null:
		# autre forme vue : <question>sujet</question>
		var rt := RegEx.create_from_string('<(\\w+)>([^<]*)')
		for mt in rt.search_all(t):
			var n := mt.get_string(1)
			if n == "question":
				var sujet := mt.get_string(2).strip_edges()
				if sujet in SUJETS:
					return question(sujet)
			if n == "aller_vers":
				return aller_vers(mt.get_string(2).strip_edges())
			if n in ["garder_cap", "s_arreter", "atterrir", "couper_pilote_auto", "mettre_en_orbite"]:
				return call(n)
		return ""
	var nom := m.get_string(1)
	var args := {}
	var ra := RegEx.create_from_string('"arguments"\\s*:\\s*(\\{[^}]*\\}?)')
	var ma := ra.search(t)
	if ma != null:
		var j := ma.get_string(1)
		if not j.ends_with("}"):
			j += "}"
		var lu = JSON.parse_string(j)
		if lu is Dictionary:
			args = lu
	var action := str(args.get("action", args.get("sortir", args.get("ouvrir", args.get("actif", "oui")))))
	match nom:
		"garder_cap": return garder_cap()
		"s_arreter": return s_arreter()
		"couper_pilote_auto": return couper_pilote_auto()
		"atterrir": return atterrir()
		"mettre_en_orbite": return mettre_en_orbite()
		"aller_vers": return aller_vers(str(args.get("destination", "")))
		"question": return question(args.get("sujet", "tout"))
		"pilote_auto": return mode_pilote(str(args.get("mode", "")))
	return action_outil(nom, action)


## Enlève la réflexion cachée éventuelle (<think>…</think>) et les espaces en trop.
static func nettoyer(t: String) -> String:
	var debut := t.find("<think>")
	while debut != -1:
		var fin := t.find("</think>", debut)
		t = t.substr(0, debut) + (t.substr(fin + 8) if fin != -1 else "")
		debut = t.find("<think>")
	return t.strip_edges()


# =====================================================================
# FONCTIONS DU VAISSEAU (appelées par le modèle)
# =====================================================================
func outils() -> Array:
	return [
		_outil_action("stabilisateur", "Le stabilisateur freine la rotation du vaisseau.", ["activer", "couper"]),
		ClassDB.class_call_static("NobodyWhoTool", "create", garder_cap, "Pilote automatique : garde le nez du vaisseau dans la direction actuelle."),
		ClassDB.class_call_static("NobodyWhoTool", "create", s_arreter, "Pilote automatique : freine jusqu'à l'arrêt complet (vol stationnaire près d'une planète)."),
		ClassDB.class_call_static("NobodyWhoTool", "create", mettre_en_orbite, "Pilote automatique : met le vaisseau en orbite ronde autour de l'astre le plus proche."),
		ClassDB.class_call_static("NobodyWhoTool", "create_with_schema", "aller_vers",
			"Pilote automatique : emmène le vaisseau jusqu'à un astre (la lune ou la planète) et s'arrête au-dessus. Choisis la destination.",
			{"type": "object", "properties": {"destination": {"type": "string", "enum": DESTINATIONS}}, "required": ["destination"]},
			aller_vers),
		ClassDB.class_call_static("NobodyWhoTool", "create", couper_pilote_auto, "Coupe le pilote automatique : le pilote reprend les commandes."),
		_outil_action("train", "Sort ou rentre le train d'atterrissage.", ["sortir", "rentrer"]),
		_outil_action("ailes", "Ouvre ou replie les ailes.", ["ouvrir", "replier"]),
		_outil_action("vol_vertical", "Vol vertical, pour décoller ou se poser.", ["passer_en_vol_vertical", "revenir_au_vol_normal"]),
		ClassDB.class_call_static("NobodyWhoTool", "create_with_schema", "question",
			"Répond à toute question du pilote (quelle, combien, est-ce que…) sur l'état du vaisseau, y compris le train ou les ailes : ne change rien. Choisis le sujet.",
			{
				"type": "object",
				"properties": {
					"sujet": {
						"type": "string",
						"enum": SUJETS,
						"description": "vitesse, altitude, g (accélération ressentie, en g), orbite, train, ailes, vol_vertical, pilote_auto, ou tout (état complet).",
					},
				},
				"required": ["sujet"],
			},
			question),
	]


## Fonction à un seul choix « action » (ex. sortir / rentrer) : le petit modèle choisit mieux un
## mot proche de l'ordre du pilote qu'un vrai / faux.
func _outil_action(nom: String, description: String, choix: Array):
	return ClassDB.class_call_static("NobodyWhoTool", "create_with_schema", nom, description + " Choisis l'action.",
		{"type": "object", "properties": {"action": {"type": "string", "enum": choix}}, "required": ["action"]},
		func(action) -> String: return action_outil(nom, str(action)))


## Exécute une fonction à choix « action ». Le 2e choix de la liste (rentrer, replier, couper,
## arreter) veut dire « non » ; tout le reste veut dire « oui ».
func _action_outil(nom: String, action: String) -> String:
	var non := action.to_lower().strip_edges() in ["rentrer", "replier", "couper", "arreter", "arrêter", "revenir_au_vol_normal", "false", "non"]
	# le petit modèle se trompe parfois de sens : si le verbe de l'ordre est clair, il a le dernier mot
	var sens := sens_ordre(ordre_en_cours)
	if sens != 0:
		non = sens < 0
	match nom:
		"stabilisateur", "stabiliser": return stabiliser(not non)
		"train", "sortir_train": return sortir_train(not non)
		"ailes", "ouvrir_ailes": return ouvrir_ailes(not non)
		"vol_vertical": return vol_vertical(not non)
	return ""


## Vrai si l'ordre demande d'atterrir (atterris, pose-nous, on se pose…), sans être une question.
static func est_atterrissage(ordre: String) -> bool:
	var o := ordre.to_lower()
	if o.strip_edges().ends_with("?"):
		return false
	for m in ["atterri", "pose-nous", "pose nous", "pose le vaisseau", "on se pose", "pose-toi", "pose toi"]:
		if o.contains(m) and not o.contains("train d'atterri"):
			return true
	return false


## Sens du verbe de l'ordre : 1 (sors, ouvre, active…), -1 (rentre, replie, coupe…), 0 (pas clair).
static func sens_ordre(ordre: String) -> int:
	var mots := ordre.to_lower().replace("'", " ").replace(",", " ").replace(".", " ").replace("!", " ").replace("?", " ").split(" ", false)
	var oui := 0
	var non := 0
	for m in mots:
		for r in ["rentr", "repli", "coup", "arrêt", "arret", "désactiv", "desactiv", "quitt", "étein", "etein", "ferm", "enlèv", "enlev"]:
			if m.begins_with(r):
				non += 1
		for r in ["sor", "ouvr", "ouvre", "activ", "pass", "allum", "déploi", "deploi", "mets", "met"]:
			if m.begins_with(r):
				oui += 1
	return signi(oui - non) if (oui == 0) != (non == 0) else 0


func stabiliser(actif: bool) -> String:
	appels.append("stabiliser:%s" % actif)
	jeu.stabilisateur = actif
	return "Stabilisateur activé." if actif else "Stabilisateur coupé."


func mode_pilote(m: String) -> String:
	match m:
		"garder_cap", "cap": return garder_cap()
		"s_arreter", "arreter", "arrêter": return s_arreter()
		"atterrir": return atterrir()
		"couper", "aucun": return couper_pilote_auto()
	return "Mode de pilote automatique inconnu."


func _garder_cap() -> String:
	appels.append("garder_cap")
	jeu.ordinateur.activer(PiloteAuto.CAP, jeu.vaisseau)
	return "Pilote automatique : cap gardé."


func _s_arreter() -> String:
	appels.append("s_arreter")
	if jeu.vaisseau.au_sol:
		return "Le vaisseau est déjà posé au sol."
	jeu.ordinateur.activer(PiloteAuto.ARRET, jeu.vaisseau)
	return "Pilote automatique : freinage jusqu'à l'arrêt."


func _atterrir() -> String:
	appels.append("atterrir")
	if jeu.vaisseau.au_sol:
		return "Le vaisseau est déjà posé au sol."
	jeu.ordinateur.activer(PiloteAuto.ATTERRIR, jeu.vaisseau)
	return "Pilote automatique : atterrissage en cours."


func _mettre_en_orbite() -> String:
	appels.append("mettre_en_orbite")
	if jeu.vaisseau.au_sol:
		return "Le vaisseau est posé : il faut d'abord décoller."
	jeu.ordinateur.activer(PiloteAuto.ORBITE, jeu.vaisseau)
	return "Pilote automatique : mise en orbite ronde à %s." % distance(jeu.ordinateur._r_orbite - jeu.vaisseau.rayon_planete)


func _aller_vers(destination) -> String:
	var d := DroideHel.normaliser(str(destination)).strip_edges()
	d = "planète" if d.begins_with("planet") or d == "maison" else d
	appels.append("aller_vers:" + d)
	if not d in DESTINATIONS:
		return "Je ne sais pas aller là : je connais la lune et la planète."
	if d == jeu.ordinateur.corps_principal:
		return "Nous y sommes déjà." if d == "planète" else "Nous sommes déjà près de la lune."
	var refus: String = jeu.ordinateur.aller_vers(d, jeu.vaisseau)
	if refus != "":
		return refus
	return "Cap sur la %s : 3 g au plus, je m'arrêterai à 5 km au-dessus du sol." % d


func _couper_pilote_auto() -> String:
	appels.append("couper_pilote_auto")
	jeu.ordinateur.activer(PiloteAuto.AUCUN, jeu.vaisseau)
	return "Pilote automatique coupé : à vous les commandes."


func sortir_train(sortir: bool) -> String:
	appels.append("sortir_train:%s" % sortir)
	jeu.vaisseau.sortir_train(sortir)
	return "Train sorti." if sortir else "Train rentré."


func ouvrir_ailes(ouvrir: bool) -> String:
	appels.append("ouvrir_ailes:%s" % ouvrir)
	jeu.vaisseau.ouvrir_ailes(ouvrir)
	return "Ailes ouvertes." if ouvrir else "Ailes repliées."


func vol_vertical(actif: bool) -> String:
	appels.append("vol_vertical:%s" % actif)
	jeu.vaisseau.passer_vol_vertical(actif)
	return "Vol vertical activé." if actif else "Vol vertical arrêté."


func _question(sujet) -> String:
	appels.append("question:" + str(sujet))
	return etat(str(sujet))


## Texte de réponse pour un sujet (un sujet inconnu donne l'état complet).
func etat(sujet: String) -> String:
	var v = jeu.vaisseau
	var morceaux := {
		"vitesse": "Vitesse %.0f m/s (verticale %+.0f m/s, horizontale %.0f m/s)." % [v.vitesse(), v.vitesse_verticale(), v.vitesse_horizontale()],
		"altitude": "Altitude %s." % distance(v.altitude()),
		"g": "Accélération ressentie %.1f g." % (v.acceleration_ressentie.length() / 9.80665),
		"orbite": _orbite(v),
		"train": "Train %s." % ("sorti" if v.train_consigne >= 0.5 else "rentré"),
		"ailes": "Ailes %s." % ("ouvertes" if v.ailes_consigne >= 0.5 else "repliées"),
		"vol_vertical": "Vol vertical %s." % ("activé" if v.vertical_consigne >= 0.5 else "désactivé"),
		"pilote_auto": "Pilote automatique : %s. Stabilisateur %s." % [jeu.ordinateur.nom_mode(), "activé" if jeu.stabilisateur else "coupé"],
	}
	if morceaux.has(sujet):
		return morceaux[sujet]
	return " ".join([morceaux["vitesse"], morceaux["altitude"], morceaux["g"], morceaux["train"], morceaux["ailes"], morceaux["vol_vertical"], morceaux["pilote_auto"]])


func _orbite(v) -> String:
	if v.au_sol:
		return "Posé au sol."
	var o: Dictionary = v.orbite()
	if o["apo"] == INF:
		return "Trajectoire d'évasion."
	return "Orbite : périapside %s, apoapside %s." % [distance(o["peri"]), distance(o["apo"])]


static func distance(m: float) -> String:
	if absf(m) >= 10000.0:
		return "%.0f km" % (m / 1000.0)
	return "%.0f m" % m


## Fonctions appelées par le modèle : leur réponse est notée (c'est elle qu'on donne au pilote).
func garder_cap() -> String:
	return _noter(_garder_cap())


func s_arreter() -> String:
	return _noter(_s_arreter())


func mettre_en_orbite() -> String:
	return _noter(_mettre_en_orbite())


func couper_pilote_auto() -> String:
	return _noter(_couper_pilote_auto())


func atterrir() -> String:
	return _noter(_atterrir())


func aller_vers(destination) -> String:
	return _noter(_aller_vers(destination))


func question(sujet) -> String:
	return _noter(_question(sujet))


func action_outil(nom: String, action: String) -> String:
	return _noter(_action_outil(nom, action))


func _noter(t: String) -> String:
	if t != "":
		resultats.append(t)
	return t


# =====================================================================
# HEL-LANG : EXPLIQUER, ÉCRIRE, INSTALLER, LANCER
# =====================================================================
## Ce que le pilote demande à propos des programmes : "" (rien à voir), "expliquer" (une commande du langage),
## "expliquer_programme", "corriger", "ecrire", "installer", "lancer" ou "arreter".
static func genre_hel(ordre: String) -> String:
	var o := " " + DroideHel.normaliser(ordre) + " "
	var parle_code := false
	for m in [" hel", "helios", "programme", " code", " commande", " script", " boucle", " instruction"]:
		if o.contains(m):
			parle_code = true
	parle_code = parle_code or ordre.contains("```") or ordre.contains("\n")
	# « écris un pilote automatique qui… » : un programme HEL-Lang à écrire (mais « active le pilote auto » reste
	# le pilote automatique du jeu)
	if o.contains("pilote auto") or o.contains("autopilote"):
		for m in [" ecri", " cree", " fais un", " fais-moi", " fais moi", " code", " programme"]:
			parle_code = parle_code or o.contains(m)
	if not parle_code:
		# « explique-moi always repeat », « que fait wait ? » : un mot du langage avec une question
		var question_hel := false
		for m in [" explique", " c est quoi", " que fait", " a quoi sert", " comment marche", " comment utiliser", " ca sert"]:
			question_hel = question_hel or o.contains(m)
		if question_hel:
			for c in DroideHel.commandes():
				for w in c.get("words", []):
					var mot := String(w).to_lower()
					if mot.length() >= 3 and o.contains(" " + mot + " "):
						return "expliquer"
		return ""
	for m in [" corrige", " repare", " debug", " pourquoi", " ne marche pas", " marche pas", " refuse", " erreur"]:
		if o.contains(m):
			return "corriger"
	for m in [" installe", " envoie le", " envoie-le", " upload", " charge le", " mets le sur", " mets-le"]:
		if o.contains(m):
			return "installer"
	var sur_un_programme := o.contains(" programme") or o.contains(" code") or o.contains(" script") or ordre.contains("\n")
	for m in [" explique", " c est quoi", " que fait", " a quoi sert", " comment marche", " ca fait quoi", " comprends", " lis "]:
		if o.contains(m) and sur_un_programme and not o.contains(" commande"):
			return "expliquer_programme"
	for m in [" ecri", " cree", " fais un", " fais-moi", " fais moi", " code moi", " code-moi", " programme qui", " programme pour"]:
		if o.contains(m):
			return "ecrire"
	for m in [" lance", " demarre", " allume"]:
		if o.contains(m) and o.contains("programme"):
			return "lancer"
	for m in [" arrete", " coupe", " stoppe", " eteins"]:
		if o.contains(m) and o.contains("programme"):
			return "arreter"
	return "expliquer"


func hel(genre: String, ordre: String) -> String:
	match genre:
		"expliquer":
			appels.append("hel_expliquer")
			if not DroideHel.disponible():
				return "Je n'ai pas accès au moteur HEL-Lang (extension « lumiere » absente)."
			var e := DroideHel.expliquer(ordre)
			return e if e != "" else "Je ne vois pas de quelle commande HEL-Lang tu parles. Cite-moi un mot du langage (repeat, send, wait…)."
		"ecrire":
			return await ecrire_programme(ordre)
		"expliquer_programme":
			return await expliquer_programme(ordre)
		"corriger":
			return await corriger_programme(ordre)
		"installer":
			return installer_programme()
		"lancer":
			appels.append("hel_lancer")
			return jeu.helios.lancer() if jeu.get("helios") != null else "Pas d'ordinateur HELIOS-9 à bord."
		"arreter":
			appels.append("hel_arreter")
			return jeu.helios.arreter() if jeu.get("helios") != null else "Pas d'ordinateur HELIOS-9 à bord."
	return ""


## Noms des appareils que les programmes peuvent commander (ceux du vaisseau, sinon des noms d'exemple).
func appareils() -> PackedStringArray:
	if jeu.get("helios") != null:
		DroideHel.capteurs_connus = capteurs_du_vaisseau()
		DroideHel.fiche_vaisseau = fiche_du_vaisseau()
		return jeu.helios.noms_appareils()
	return PackedStringArray(["engine", "cooler"])


## Les capteurs posés dans l'atelier : nom HEL → « ce qu'il mesure, unité » (vide sans capteur).
func capteurs_du_vaisseau() -> Dictionary:
	var out := {}
	var c = jeu.helios.capteurs if jeu.get("helios") != null else null
	if c == null:
		return out
	for p in c.liste:
		for k in p["canaux"]:
			out[String(k["hel"])] = "%s, %s" % [k["nom"], k["unite"]]
	return out


## Si la demande est un pilote de vol (tenir une altitude, se poser, décoller…) et que la fiche du vaisseau dit qu'il
## ne peut pas monter tout droit : la phrase de R-7 qui explique pourquoi. Sinon "".
const MOTS_VOL := ["altitude", "stationnaire", "pose", "poser", "atterri", "décoll", "decoll", "hauteur", "au-dessus du sol",
	"monte", "descend", "redescend", "plane", "planer"]

func raison_vol_impossible(demande: String) -> String:
	if jeu.get("vaisseau") == null or jeu.get("helios") == null or not jeu.helios.has_method("fiche_vol"):
		return ""
	var d := demande.to_lower()
	var vol := false
	for m in MOTS_VOL:
		vol = vol or d.contains(m)
	if not vol:
		return ""
	var f: Dictionary = jeu.helios.fiche_vol(jeu.vaisseau)
	if String(f.get("raison", "")) == "":
		return ""
	return "Je ne peux pas écrire ce pilote : ce vaisseau ne peut pas monter tout droit (%s). Change-le dans l'atelier, ou passe en vol vertical s'il en a un." % f["raison"]


## La fiche de vol (poids, parts de poussée, propulseurs qui font tourner), avec le nom du gyroscope s'il y en a un.
func fiche_du_vaisseau() -> String:
	DroideHel.melange_connu = {}
	if jeu.get("vaisseau") == null or not jeu.helios.has_method("fiche_vol"):
		return ""
	var gyro := "rotation"
	for n in DroideHel.capteurs_connus:
		if String(n).begins_with("gyro") and String(n).ends_with("_x"):
			gyro = String(n).trim_suffix("_x")
			break
	var f: Dictionary = jeu.helios.fiche_vol(jeu.vaisseau)
	DroideHel.melange_connu = f.get("melange", {})
	return jeu.helios.texte_fiche(f, gyro)


## Le petit modèle écrit le programme, puis le VRAI moteur le vérifie. S'il est refusé, R-7 a droit à
## un deuxième essai avec le message d'erreur du moteur. Le programme n'est installé que sur demande.
func ecrire_programme(demande: String) -> String:
	appels.append("hel_ecrire")
	if not DroideHel.disponible():
		return "Je n'ai pas accès au moteur HEL-Lang (extension « lumiere » absente)."
	# 05/12 : un pilote de vol demandé pour un vaisseau qui ne peut pas monter tout droit : R-7 dit pourquoi
	var impossible := raison_vol_impossible(demande)
	if impossible != "":
		appels.append("hel_vol_impossible")
		return impossible
	if chat == null:
		return "R-7 hors ligne : impossible d'écrire un programme sans le modèle."
	var noms := appareils()
	if FileAccess.file_exists(MODELE_HEL):
		return await _ecrire_avec_modele_hel(demande, noms)
	occupe = true
	_dire("R-7 écrit le programme…")
	await chat.set_tools([])
	await chat.set_system_prompt(DroideHel.consigne_code(demande, noms))
	await chat.reset_history()
	var code := DroideHel.extraire_code(await _demander("Demande : " + demande))
	var v := DroideHel.verifier(code, noms)
	if not bool(v["ok"]):
		print("(R-7) 1er essai refusé : ", v["erreurs"], "\n", code)
		code = DroideHel.extraire_code(await _demander("Le moteur refuse ce programme : %s. Corrige-le. Réponds seulement avec le code." % v["erreurs"]))
		v = DroideHel.verifier(code, noms)
	# on remet le droïde comme avant (ses fonctions, sa consigne)
	await chat.set_system_prompt(CONSIGNE)
	await chat.set_tools(outils())
	await chat.reset_history()
	occupe = false
	if not bool(v["ok"]):
		appels.append("hel_refuse")
		return "Je n'ai pas réussi à écrire un programme correct (le moteur dit : %s)." % v["erreurs"]
	programme_propose = code
	return "Voici le programme, vérifié par le moteur :\n%s\nDis « installe le programme » pour l'envoyer à l'ordinateur de bord." % code


## Écriture par le modèle entraîné : il connaît le langage, il lui faut seulement les noms des appareils.
func _ecrire_avec_modele_hel(demande: String, noms: PackedStringArray) -> String:
	occupe = true
	if not await _preparer_module_hel(noms):
		occupe = false
		return "R-7 : échec du chargement du module HEL-Lang (%s)." % MODELE_HEL
	_dire("R-7 écrit le programme…")
	var code := DroideHel.extraire_code(await _demander(demande, chat_hel))
	var v := DroideHel.verifier(code, noms)
	occupe = false
	if not bool(v["ok"]):
		appels.append("hel_refuse")
		return "Je n'ai pas réussi à écrire un programme correct (le moteur dit : %s)." % v["erreurs"]
	programme_propose = code
	fichier_propose = FICHIER_R7
	return "Voici le programme, vérifié par le moteur :\n%s\nDis « installe le programme » pour l'envoyer à l'ordinateur de bord." % code


## Charge le module entraîné (une seule fois), lui donne les noms des appareils et vide son historique.
func _preparer_module_hel(noms: PackedStringArray) -> bool:
	if chat_hel == null:
		_dire("R-7 charge son module HEL-Lang…")
		chat_hel = await ClassDB.class_call_static("NobodyWhoChat", "create", ProjectSettings.globalize_path(MODELE_HEL), {
			"system_prompt": DroideHel.consigne_courte(noms),
			"n_ctx": 3072,   # (05/12 : la fiche d'un vaisseau à 6 moteurs et 12 propulseurs est longue)
			"n_threads": THREADS,
			"use_gpu": false,
			"sampler": ClassDB.class_call_static("NobodyWhoSamplerPresets", "greedy"),
			"template_variables": {"enable_thinking": false},
		})
	if chat_hel == null:
		return false
	await chat_hel.set_system_prompt(DroideHel.consigne_courte(noms))
	await chat_hel.reset_history()
	return true


## Le programme dont parle le pilote : {"nom", "fichier", "texte"}, ou {"erreur": phrase}.
## Dans l'ordre : du code écrit dans l'ordre (```…``` ou après un retour à la ligne), un programme nommé
## (« le programme moteur », « r7 »), sinon le dernier programme écrit par R-7.
func programme_cible(ordre: String) -> Dictionary:
	var code := ""
	if ordre.contains("```"):
		code = DroideHel.extraire_code(ordre.substr(ordre.find("```")), false)   # le code du pilote tel quel
	elif ordre.contains("\n"):
		code = ordre.substr(ordre.find("\n") + 1).strip_edges()
	if code != "":
		return {"nom": "ce programme", "fichier": FICHIER_R7, "texte": code}
	var o := " " + DroideHel.normaliser(ordre) + " "
	if jeu != null and jeu.get("helios") != null:
		var noms: PackedStringArray = jeu.helios.noms_programmes()
		if not FICHIER_R7.get_basename() in noms:
			noms.append(FICHIER_R7.get_basename())
		for n in noms:
			if o.contains(" " + DroideHel.normaliser(n).strip_edges() + " "):
				var t: Dictionary = jeu.helios.texte_programme(n)
				if not t.is_empty():
					return {"nom": "le programme " + String(t["fichier"]), "fichier": String(t["fichier"]), "texte": String(t["texte"])}
	if programme_propose != "":
		return {"nom": "le programme que j'ai écrit", "fichier": fichier_propose, "texte": programme_propose}
	var liste := ""
	if jeu != null and jeu.get("helios") != null and not jeu.helios.noms_programmes().is_empty():
		liste = " Programmes connus : " + ", ".join(jeu.helios.noms_programmes()) + "."
	return {"erreur": "Je ne sais pas de quel programme tu parles : donne-moi son nom." + liste}


## « Explique le programme moteur » : le module entraîné raconte ce que fait le programme, en français.
## Sans le module : chaque ligne avec l'aide de la commande (table du moteur).
func expliquer_programme(ordre: String) -> String:
	appels.append("hel_expliquer_programme")
	var c := programme_cible(ordre)
	if c.has("erreur"):
		return c["erreur"]
	var code := String(c["texte"])
	if not FileAccess.file_exists(MODELE_HEL) or not DroideHel.disponible():
		return "%s, ligne par ligne :\n%s" % [String(c["nom"]).capitalize(), DroideHel.expliquer_lignes(code)]
	occupe = true
	if not await _preparer_module_hel(appareils()):
		occupe = false
		return "%s, ligne par ligne :\n%s" % [String(c["nom"]).capitalize(), DroideHel.expliquer_lignes(code)]
	_dire("R-7 lit le programme…")
	var t := (await _demander(DroideHel.demande_explication(code), chat_hel)).strip_edges()
	occupe = false
	if t.contains("</think>"):
		t = t.substr(t.find("</think>") + 8).strip_edges()
	var v := DroideHel.verifier(code, appareils())
	if not bool(v["ok"]):
		t += "\nAttention : le moteur refuse ce programme (%s). Dis « corrige-le »." % v["erreurs"]
	return t


## « Corrige le programme moteur » : le moteur dit ce qui ne va pas, le module entraîné corrige, le moteur
## vérifie la correction (deux essais). Le programme corrigé n'est installé que sur demande.
func corriger_programme(ordre: String) -> String:
	appels.append("hel_corriger")
	if not DroideHel.disponible():
		return "Je n'ai pas accès au moteur HEL-Lang (extension « lumiere » absente)."
	var c := programme_cible(ordre)
	if c.has("erreur"):
		return c["erreur"]
	var noms := appareils()
	var code := String(c["texte"])
	var v := DroideHel.verifier(code, noms)
	if bool(v["ok"]):
		return "Le moteur accepte %s : il n'y a pas de faute de langage. Dis-moi ce qu'il devrait faire de plus, ou demande « explique-le »." % c["nom"]
	var erreur_avant := String(v["erreurs"])
	var essai := code
	if FileAccess.file_exists(MODELE_HEL):
		occupe = true
		if not await _preparer_module_hel(noms):
			occupe = false
			return "R-7 : échec du chargement du module HEL-Lang (%s)." % MODELE_HEL
		_dire("R-7 corrige le programme…")
		for i in 2:
			await chat_hel.reset_history()
			essai = DroideHel.extraire_code(await _demander(DroideHel.demande_correction(essai, v["erreurs"]), chat_hel))
			v = DroideHel.verifier(essai, noms)
			if bool(v["ok"]):
				break
		occupe = false
	elif chat != null:
		occupe = true
		_dire("R-7 corrige le programme…")
		await chat.set_tools([])
		await chat.set_system_prompt(DroideHel.consigne_code(code, noms))
		await chat.reset_history()
		essai = DroideHel.extraire_code(await _demander(DroideHel.demande_correction(code, v["erreurs"]) + "\nRéponds seulement avec le code corrigé."))
		v = DroideHel.verifier(essai, noms)
		await chat.set_system_prompt(CONSIGNE)
		await chat.set_tools(outils())
		await chat.reset_history()
		occupe = false
	else:
		return "Le moteur refuse %s : %s. (R-7 hors ligne : je ne peux pas le corriger.)" % [c["nom"], erreur_avant]
	if not bool(v["ok"]):
		appels.append("hel_refuse")
		return "Le moteur refuse %s (%s) et je n'ai pas réussi à le corriger (il dit encore : %s)." % [c["nom"], erreur_avant, v["erreurs"]]
	programme_propose = essai
	fichier_propose = String(c["fichier"])
	return "Le moteur disait : %s.\nVoici %s corrigé, vérifié par le moteur :\n%s\nDis « installe le programme » pour l'envoyer (%s)." % [
		erreur_avant, c["nom"], essai, fichier_propose]


func _demander(texte: String, c = null) -> String:
	if c == null:
		c = chat
	var flux = await c.ask(texte)
	var r = null
	if flux != null:
		r = await flux.completed()
	return str(r) if r != null else ""


func installer_programme() -> String:
	appels.append("hel_installer")
	if programme_propose == "":
		return "Je n'ai pas encore écrit de programme. Demande-moi d'abord d'en écrire un."
	if jeu.get("helios") == null:
		return "Pas d'ordinateur HELIOS-9 à bord."
	var pj = jeu.get("parametres")
	if pj is Dictionary and not pj.is_empty() and not bool(pj.get("helios", true)):
		return "HELIOS-9 est coupé dans les paramètres : je ne peux pas installer le programme."
	var r: Dictionary = jeu.helios.installer(fichier_propose, programme_propose, 0)
	if not bool(r.get("ok", false)):
		return "L'ordinateur de bord a refusé le programme."
	return "Programme %s installé sur l'ordinateur de bord (version %s) : il tourne." % [fichier_propose, r.get("etiquette", r.get("version", "?"))]


# =====================================================================
# SAISIE, BULLE ET ANIMATION
# =====================================================================
func _unhandled_input(e: InputEvent) -> void:
	if saisie == null or ecrit or not (e is InputEventKey and e.is_pressed() and not e.is_echo()):
		return
	var k := (e as InputEventKey).keycode
	var ecran: bool = jeu.ecran_touches != null or jeu.get("ecran_helios") != null or jeu.get("menu_jeu") != null
	if (k == KEY_ENTER or k == KEY_KP_ENTER) and not ecran:
		ouvrir_saisie(true)
		get_viewport().set_input_as_handled()


func ouvrir_saisie(oui: bool) -> void:
	ecrit = oui
	saisie.visible = oui
	saisie.clear()
	if oui:
		saisie.grab_focus()
		if not pret and not occupe:
			charger()   # on commence à charger pendant que le pilote tape son ordre
	else:
		saisie.release_focus()


func _input(e: InputEvent) -> void:
	if ecrit and e is InputEventKey and e.is_pressed() and (e as InputEventKey).keycode == KEY_ESCAPE:
		ouvrir_saisie(false)
		get_viewport().set_input_as_handled()


func _envoyer(t: String) -> void:
	ouvrir_saisie(false)
	ordonner(t)


## Court / complet / caché (paramètres) : la bulle change tout de suite.
func regler_mode_texte(m: String) -> void:
	mode_texte = m
	if bulle == null:
		return
	bulle.visible = m != "cache"
	var court := m != "complet"
	bulle.max_lines_visible = LIGNES_COURT if court else -1
	bulle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if court else TextServer.OVERRUN_NO_TRIMMING
	bulle.add_theme_font_size_override("font_size", 16 if court else 18)
	bulle.offset_top = -220 if court else -480


func _dire(t: String) -> void:
	print(t)
	if bulle != null:
		bulle.text = t
		_bulle_reste = maxf(DUREE_BULLE, t.length() / 12.0)   # un programme à lire reste plus longtemps


func _process(delta: float) -> void:
	_t += delta
	if bulle != null and not occupe and _bulle_reste > 0.0:
		_bulle_reste -= delta
		if _bulle_reste <= 0.0:
			bulle.text = ""
	if tete == null:
		return
	# il réfléchit : la tête balaie lentement de gauche à droite et les bras bougent un peu ;
	# sinon, tout revient doucement au repos
	var k := minf(1.0, 4.0 * delta)
	if occupe:
		tete.rotation = tete.rotation.lerp(_repos_tete + Vector3(0, 0.6 * sin(_t * 1.3), 0), k)
	else:
		tete.rotation = tete.rotation.lerp(_repos_tete, k)
	for i in bras.size():
		var b: Array = bras[i]
		var voulu: Vector3 = b[1] + (Vector3(0.25 * sin(_t * 2.0 + i * PI), 0, 0) if occupe else Vector3.ZERO)
		(b[0] as Node3D).rotation = (b[0] as Node3D).rotation.lerp(voulu, k)
