extends RefCounted
## Ce que le droïde R-7 sait du langage HEL-Lang (les programmes des ordinateurs HELIOS-9).
##
## Tout vient du moteur C++ (Helios9.commands_json : la même table des commandes que l'éditeur et
## la vérification) : rien n'est recopié à la main, donc R-7 reste juste quand le langage change.
##  - expliquer(texte) : trouve la commande dont parle le pilote (mots du pilote, en français ou en
##    HEL-Lang) et donne son explication et son exemple, tels que le moteur les connaît.
##  - consigne_code(demande, appareils) : la consigne donnée au petit modèle pour ÉCRIRE un programme :
##    les commandes les plus proches de la demande, des exemples vérifiés, les vrais noms des appareils.
##  - verifier(code, appareils) : le programme écrit par le modèle passe par la VRAIE vérification du
##    moteur C++ avant d'être montré ; R-7 ne propose jamais un programme refusé.

const NOM_MACHINE := "ordinateur de bord"
const NB_COMMANDES_CONSIGNE := 6

## Mots français du pilote → mots de HEL-Lang (pour trouver la bonne commande).
const SYNONYMES := {
	"boucle": ["repeat", "always", "while"], "repeter": ["repeat"], "toujours": ["always", "repeat"],
	"tant": ["while"], "si": ["if", "then"], "sinon": ["else"], "condition": ["if"], "comparer": ["check"],
	"attendre": ["wait"], "attente": ["wait"], "patienter": ["wait"],
	"envoyer": ["send"], "envoie": ["send"], "message": ["send", "receive"], "messages": ["send", "receive"],
	"recevoir": ["receive"], "repondre": ["reply", "respond"], "reponse": ["reply"],
	"alerte": ["alert"], "demander": ["approb"], "autorisation": ["approb", "confirm"], "confirmer": ["confirm"],
	"lire": ["ask"], "capteur": ["ask"], "mesurer": ["ask"], "temperature": ["ask", "temp"],
	"allumer": ["start"], "demarrer": ["start"], "eteindre": ["stop"], "arreter": ["stop"],
	"puissance": ["power", "put"], "regler": ["put"], "joystick": ["power", "x%", "y%"], "manette": ["power", "x%", "y%"],
	"stick": ["power", "x%", "y%"], "touche": ["pressed", "while"], "variable": ["="], "effacer": ["sup"],
	"sortir": ["break"], "quitter": ["break"], "suivant": ["continue"], "pause": ["pause"], "reprendre": ["resume"],
	"fonction": ["create", "command"], "commande": ["command"], "personnalisee": ["create", "command"],
	"renvoyer": ["return"], "frequence": ["frequency"],
}
## Mots trop communs pour aider à choisir une commande.
const VIDES := ["le", "la", "les", "un", "une", "des", "de", "du", "et", "ou", "a", "au", "aux", "en", "que",
	"qui", "quoi", "est", "ce", "c", "comment", "marche", "fait", "faire", "sert", "explique", "moi", "dans",
	"hel", "lang", "helios", "commande", "programme", "code", "langage", "on", "il", "elle", "pour", "avec"]

## Exemples de programmes donnés au modèle (tous vérifiés par le moteur dans les tests du droïde).
## « {moteur} » est remplacé par le nom d'un vrai appareil du vaisseau.
## Le modèle reçoit les 3 plus proches de la demande, le plus proche en dernier.
const EXEMPLES := [
	["allume {moteur} pendant 2 secondes", "start {moteur}\nwait (120)\nstop {moteur}"],
	["allume {moteur} pendant 5 secondes puis éteins-le", "start {moteur}\nwait (300)\nstop {moteur}"],
	["envoie la température sur le réseau toutes les secondes", "always repeat frequency (60)\n    ask temp\n    send temp"],
	["coupe {moteur} si la température dépasse 650", "always repeat\n    ask temp\n    if temp > 650\n    then stop {moteur}"],
	["allume {moteur} 3 fois pendant 1 seconde", "repeat (3)\n    start {moteur}\n    wait (60)\n    stop {moteur}\n    wait (60)"],
	["allume {moteur} tant que la touche c est appuyée", "always repeat\n    while \"c\" pressed\n        start {moteur}\n    stop {moteur}"],
	["règle la puissance de {moteur} avec le joystick", "always repeat\n    ask y\n    if y > 0\n    then y% power {moteur} (y')"],
	["envoie une alerte si la coque est abîmée", "always repeat frequency (30)\n    ask hull\n    if hull < 50\n    then send \"COQUE\""],
]

static var _cache: Array = []


## Le moteur C++ de HEL-Lang est-il là ?
static func disponible() -> bool:
	return ClassDB.class_exists("Helios9")


## La table des commandes du moteur : [{syntax, help, example, words, family}…] (vide sans le moteur).
static func commandes() -> Array:
	if _cache.is_empty() and disponible():
		var j = JSON.parse_string(String(ClassDB.class_call_static("Helios9", "commands_json")))
		if j is Dictionary:
			for c in j.get("commands", []):
				if not bool(c.get("error", false)):
					_cache.append(c)
	return _cache


## Minuscules, sans accents ni ponctuation.
static func normaliser(t: String) -> String:
	t = t.to_lower()
	for p in [["é", "e"], ["è", "e"], ["ê", "e"], ["ë", "e"], ["à", "a"], ["â", "a"], ["î", "i"], ["ï", "i"],
			["ô", "o"], ["ù", "u"], ["û", "u"], ["ç", "c"], ["’", " "], ["'", " "], ["«", " "], ["»", " "],
			["\"", " "], ["?", " "], ["!", " "], [",", " "], [".", " "], [":", " "], [";", " "], ["(", " "], [")", " "]]:
		t = t.replace(p[0], p[1])
	return t


static func _mots(t: String) -> PackedStringArray:
	var res := PackedStringArray()
	for m in normaliser(t).split(" ", false):
		if not m in VIDES:
			res.append(m)
	return res


## Les commandes les plus proches de ce que dit le pilote, la meilleure d'abord (au plus n).
static func chercher(texte: String, n := 3) -> Array:
	var mots := _mots(texte)
	var voulus := {}
	for m in mots:
		voulus[m] = 3.0
		for k in SYNONYMES:
			if m.begins_with(k) or (k.length() > 4 and k.begins_with(m) and m.length() > 3):
				for s in SYNONYMES[k]:
					voulus[s] = maxf(float(voulus.get(s, 0.0)), 2.0)
	var notes := []
	for c in commandes():
		var note := 0.0
		var mots_cmd: Array = c.get("words", [])
		for w in mots_cmd:
			note += float(voulus.get(normaliser(String(w)).strip_edges(), 0.0))
		# une commande de plusieurs mots tous cités (« always repeat frequency ») passe devant la courte
		if mots_cmd.size() > 1:
			var tous := true
			for w in mots_cmd:
				tous = tous and voulus.has(normaliser(String(w)).strip_edges())
			if tous:
				note += 1.5
		for m in _mots(String(c.get("help", ""))):
			if m.length() > 3 and voulus.has(m):
				note += 0.5
		if note > 0.0:
			notes.append([note - 0.01 * String(c.get("syntax", "")).length() / 10.0, c])
	notes.sort_custom(func(a, b): return a[0] > b[0])
	var res := []
	for i in mini(n, notes.size()):
		res.append(notes[i][1])
	return res


## Explication de la commande dont parle le pilote (texte prêt à afficher), ou "" si rien ne correspond.
static func expliquer(texte: String) -> String:
	var t := chercher(texte, 1)
	if t.is_empty():
		return ""
	var c: Dictionary = t[0]
	return "« %s » : %s Exemple :\n%s" % [c["syntax"], c["help"], c["example"]]


## Explication sans IA : chaque ligne avec l'aide de sa commande (table du moteur).
static func expliquer_lignes(code: String) -> String:
	var out := PackedStringArray()
	var n := 0
	for l in code.split("\n"):
		n += 1
		var t := l.strip_edges()
		if t == "":
			continue
		var c := chercher(t, 1)
		out.append("%d. %s → %s" % [n, t, String(c[0]["help"]) if not c.is_empty() else "?"])
	return "\n".join(out)


## Consigne pour faire ÉCRIRE un programme au petit modèle (pas d'outils : il répond juste le code).
static func consigne_code(demande: String, appareils: PackedStringArray) -> String:
	var moteur := appareils[0] if appareils.size() > 0 else "engine"
	var lignes := PackedStringArray()
	lignes.append("Tu écris des programmes en HEL-Lang, le langage des ordinateurs du vaisseau. Réponds SEULEMENT avec le code, sans explication.")
	lignes.append("Règles : une instruction par ligne ; un bloc (après always repeat, repeat, while, if) est indenté de 4 espaces.")
	lignes.append("Le temps se compte en ticks : 60 ticks = 1 seconde (1 s = wait (60), 3 s = wait (180), 10 s = wait (600)).")
	lignes.append("Appareils du vaisseau (noms exacts, plusieurs mots possibles) : " + ", ".join(appareils.slice(0, 12)) + ".")
	lignes.append("Capteurs : temp, pressure, fuel, hull, o2, motion, voltage, x et y (le joystick, de -1000 à 1000).")
	lignes.append("Commandes utiles :")
	var vues := {}
	for c in chercher(demande, NB_COMMANDES_CONSIGNE) + chercher("start stop wait always repeat if", 4):
		if vues.has(c["syntax"]):
			continue
		vues[c["syntax"]] = true
		lignes.append("- %s : %s" % [c["syntax"], c["help"]])
	lignes.append("Exemples :")
	for e in exemples_proches(demande, 3):
		lignes.append("Demande : %s\n%s" % [String(e[0]).replace("{moteur}", moteur), String(e[1]).replace("{moteur}", moteur)])
	return "\n".join(lignes)


## Consigne courte du modèle ENTRAÎNÉ sur HEL-Lang (outils/droide) : il a appris le langage, il n'a besoin
## que des noms des appareils. Courte = rapide à lire pour le petit processeur (quelques secondes de moins).
static func consigne_courte(appareils: PackedStringArray) -> String:
	return consigne_complete(appareils, capteurs_connus, fiche_vaisseau)


## La consigne avec ce que le droïde sait du vaisseau : capteurs (nom HEL → ce qu'il mesure) et fiche de vol
## (poids, parts de poussée pour monter tout droit, propulseurs qui font tourner) : de quoi écrire un pilote.
static func consigne_complete(appareils: PackedStringArray, capteurs: Dictionary, fiche: String) -> String:
	var t := "Tu écris, expliques et corriges des programmes HEL-Lang pour les ordinateurs du vaisseau. " \
		+ "Pour écrire ou corriger, réponds seulement avec le code ; pour expliquer, réponds en français simple. " \
		+ "Appareils : " + ", ".join(appareils.slice(0, 30)) + "."
	if not capteurs.is_empty():
		var l := PackedStringArray()
		for n in capteurs:
			l.append("%s (%s)" % [n, capteurs[n]])
		t += " Capteurs : " + ", ".join(l) + "."
	if fiche != "":
		t += " Vaisseau : " + fiche + "."
	return t


## Demande faite au module entraîné pour expliquer un programme (même forme qu'à l'entraînement).
static func demande_explication(code: String) -> String:
	return "Explique ce programme :\n```\n" + code.strip_edges() + "\n```"


## Demande faite au module entraîné pour corriger un programme refusé, avec la vraie erreur du moteur.
static func demande_correction(code: String, erreurs: String, consigne := "") -> String:
	return (consigne if consigne != "" else "Corrige ce programme") + " (erreur du moteur : " + erreurs + ") :\n```\n" \
		+ code.strip_edges() + "\n```"


## Les n exemples les plus proches de la demande (mots en commun), le plus proche en DERNIER (le petit
## modèle suit surtout ce qu'il a lu juste avant la demande).
static func exemples_proches(demande: String, n: int) -> Array:
	var mots := {}
	for m in _mots(demande):
		mots[m.substr(0, 5)] = true
	var notes := []
	for i in EXEMPLES.size():
		var note := 0.0
		for m in _mots(String(EXEMPLES[i][0])):
			if mots.has(m.substr(0, 5)):
				note += 1.0
		notes.append([note - 0.001 * i, EXEMPLES[i]])
	notes.sort_custom(func(a, b): return a[0] < b[0])
	var res := []
	for k in range(maxi(0, notes.size() - n), notes.size()):
		res.append(notes[k][1])
	return res


## Le code dans la réponse du modèle (entre ``` si présents ; réflexion cachée et texte autour enlevés).
static func extraire_code(reponse: String, reparer := true) -> String:
	var t := reponse
	var debut := t.find("<think>")
	while debut != -1:
		var fin := t.find("</think>", debut)
		t = t.substr(0, debut) + (t.substr(fin + 8) if fin != -1 else "")
		debut = t.find("<think>")
	var a := t.find("```")
	if a != -1:
		var b := t.find("```", a + 3)
		t = t.substr(a + 3, (b - a - 3) if b != -1 else -1)
		var nl := t.find("\n")
		if nl != -1 and not t.substr(0, nl).strip_edges().contains(" "):
			t = t.substr(nl + 1)   # ```hel ou ```text
	var lignes := PackedStringArray()
	for l in t.split("\n"):
		if l.strip_edges().begins_with("Demande"):
			continue
		lignes.append(l.replace("\t", "    ").rstrip(" "))
	var code := ("\n".join(lignes)).strip_edges(false, true).lstrip("\n")
	return corriger(code) if reparer else code


## Petites fautes que le petit modèle fait souvent, corrigées sans rien inventer :
## « always repeat (5) » veut dire « repeat (5) » (répéter 5 fois).
## 05/12 : un capteur lu dans la boucle « always repeat » sans son « ask » dans la boucle garderait sa vieille
## valeur (0) : le pilote ne verrait jamais la rotation et le vaisseau se retournerait. On ajoute l'« ask » oublié
## en haut de la boucle (seulement pour les capteurs du vaisseau, rien d'autre n'est inventé).
## 06/12 : R-7 recopie parfois mal une ligne de la table de mélange de la fiche (« pz * 6.32 » ou
## « poussee * 6.32 » au lieu de « rz * 6.32 ») : il se relit contre la fiche et remet la ligne de la fiche,
## seulement si ses variables (poussee, rx, rz) existent bien dans son programme.
static func corriger(code: String) -> String:
	var re := RegEx.create_from_string("(?m)^(\\s*)always repeat\\s*\\((\\d+)\\)\\s*$")
	return aligner_melange(completer_ask(re.sub(code, "$1repeat ($2)", true)))


static func aligner_melange(code: String) -> String:
	if melange_connu.is_empty():
		return code
	var definies := {}
	for m in RegEx.create_from_string("(?m)^\\s*(?:then\\s+)?([A-Za-z_]\\w*)\\s*=").search_all(code):
		definies[m.get_string(1)] = true
	var re_put := RegEx.create_from_string("^(\\s*)put power\\((.+?)\\) to \\((.*)\\)\\s*$")
	var re_var := RegEx.create_from_string("[A-Za-z_]\\w*")
	var lignes := code.split("\n")
	for i in lignes.size():
		var m := re_put.search(lignes[i])
		if m == null or not melange_connu.has(m.get_string(2)):
			continue
		var voulu := String(melange_connu[m.get_string(2)])
		if voulu == "" or m.get_string(3).strip_edges() == voulu:
			continue
		var ok := true
		for v in re_var.search_all(voulu):
			if not definies.has(v.get_string()):
				ok = false
		if ok:
			lignes[i] = "%sput power(%s) to (%s)" % [m.get_string(1), m.get_string(2), voulu]
	return "\n".join(lignes)


static func completer_ask(code: String) -> String:
	if capteurs_connus.is_empty():
		return code
	var lignes := code.split("\n")
	var debut := -1
	for i in lignes.size():
		if lignes[i].strip_edges() == "always repeat" and not lignes[i].begins_with(" "):
			debut = i
			break
	if debut < 0:
		return code
	var demandes := {}
	var utilises := []
	for i in range(debut + 1, lignes.size()):
		var t := lignes[i].strip_edges()
		if t.begins_with("ask "):
			demandes[t.substr(4).strip_edges()] = true
			continue
		for n in capteurs_connus:
			if not utilises.has(n) and RegEx.create_from_string("(?<![\\w])" + String(n) + "(?![\\w])").search(t) != null:
				utilises.append(n)
	var ajout := PackedStringArray()
	for n in utilises:
		if not demandes.has(n):
			ajout.append("    ask " + String(n))
	if ajout.is_empty():
		return code
	var out := lignes.slice(0, debut + 1)
	out.append_array(ajout)
	out.append_array(lignes.slice(debut + 1))
	return "\n".join(out)


## Vérification par le moteur C++ : {ok, erreurs (texte)}.
## Les capteurs du vaisseau posés dans l'atelier : nom HEL → ce qu'il mesure (« altitude, m »). Donnés par le jeu
## (droide.gd) ; R-7 les cite dans sa consigne et le moteur les accepte dans `ask`.
static var capteurs_connus := {}
static var melange_connu := {}    # fiche_vol()["melange"] : appareil → expression de sa puissance
static var fiche_vaisseau := ""    # OrdinateursBord.texte_fiche : poids, parts de poussée, rotations


static func verifier(code: String, appareils: PackedStringArray) -> Dictionary:
	if not disponible():
		return {"ok": false, "erreurs": "le moteur HEL-Lang (extension « lumiere ») n'est pas chargé"}
	if code.strip_edges() == "":
		return {"ok": false, "erreurs": "programme vide"}
	var valeurs := {}
	for n in capteurs_connus:
		valeurs[n] = 0.0
	var r: Dictionary = ClassDB.class_call_static("Helios9", "check", code + "\n", appareils, true, NOM_MACHINE, valeurs)
	var e := PackedStringArray()
	for d in r.get("errors", []):
		e.append("ligne %s : %s" % [d.get("line", "?"), d.get("message", d)])
	return {"ok": bool(r.get("ok", false)), "erreurs": " ; ".join(e)}
