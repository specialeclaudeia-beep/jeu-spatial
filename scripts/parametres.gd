extends RefCounted
## PARAMÈTRES DU JEU (11/12/2026, demande de Gwenaël) : graphismes, calculs, et les systèmes du vaisseau qu'on peut
## couper pour ses essais (électricité, HELIOS-9, droïde R-7). Ils sont gardés dans user://parametres.cfg et se
## règlent à l'accueil (bouton « Paramètres ») ou en vol (Échap → Paramètres).
##
## Les essais automatiques (tests_*.gd) et les mesures (--mesure, outils/profil) ne lisent PAS ce fichier : ils
## prennent toujours les réglages par défaut (pour donner les mêmes résultats sur tous les PC). C'est jeu.gd qui
## décide : il ne lit ces paramètres que quand il est l'écran en cours (voir pour_jeu).

const FICHIER := "user://parametres.cfg"
const CLE := "parametres"

## Nuages : nombre de points de calcul le long d'un regard (scripts/nuages.gd).
const NUAGES_PAS := {"non": 0, "legers": 6, "normaux": 16}

## Valeur par défaut, titre, explication, choix possibles ([valeur, nom affiché]) ; null = oui / non.
const LISTE := [
	["graphismes", "Graphismes", ""],
	["nuages", "normaux", "Nuages", "Les nuages et leur ombre sur le sol sont calculés pour chaque point de l'image : sur ton PC, ils prennent 15 à 25 ms par image. Légers : moins de points le long du regard, et l'ombre au sol en un seul point.",
		[["non", "Sans nuages"], ["legers", "Légers (plus rapide)"], ["normaux", "Normaux"]]],
	["ombres", true, "Ombres du vaisseau", "L'ombre du vaisseau sur lui-même et sur le sol (une passe de dessin de plus).", null],
	["resolution", "auto", "Taille de l'image 3D", "Le nombre de points de l'image compte beaucoup : en plein écran, ton PC passe de 18 à 11 images par seconde. Automatique : l'image 3D est calculée un peu plus petite (jusqu'à 70 %) quand la carte graphique n'arrive pas à suivre. Le texte reste toujours net.",
		[["auto", "Automatique (70 à 100 %)"], ["100", "Toujours 100 %"], ["85", "85 %"], ["70", "70 %"], ["60", "60 % (plus flou)"], ["50", "50 % (flou, le plus rapide)"]]],
	["arbres", true, "Forêts des autres planètes", "Sans forêts : pas d'arbres dessinés, et pas de troncs à toucher.", null],
	["fils", true, "Fils électriques dessinés", "Les fils tirés dans l'atelier, dessinés en tubes dans le vaisseau.", null],
	["calculs", "Calculs", ""],
	["son", true, "Son", "Le son est fabriqué en direct (moteurs, air, chocs) : sans son, un peu moins de calcul.", null],
	["vent", true, "Vent et rafales", "Sans vent : l'air est calme partout (moins de calcul pour la physique).", null],
	["systemes", "Systèmes du vaisseau (pour tes essais)", ""],
	["electricite", true, "Électricité réelle", "Non : comme avant l'étape 9 de l'atelier. Les propulseurs obéissent directement au pilote, même ceux reliés par des fils ; HELIOS-9 voit tout sans câbles ; boutons, leviers et voyants posés ne font rien.", null],
	["helios", true, "Ordinateurs HELIOS-9", "Non : aucun programme ne tourne (F6, F7 et F8 ne font rien) ; le pilote garde tous les propulseurs.", null],
	["r7", true, "Droïde R-7", "Non : R-7 ne s'allume pas (Entrée ne fait rien, aucun texte de lui).", null],
	["r7_texte", "court", "Texte de R-7", "Court : ses réponses tiennent en quelques lignes (le reste est coupé). Caché : il ne montre rien.",
		[["court", "Court (6 lignes au plus)"], ["complet", "Complet"], ["cache", "Caché"]]],
]

## Niveaux tout faits (boutons en haut de l'écran) : les réglages de graphismes et de calcul qu'ils changent.
const NIVEAUX := {
	"bas": {"nuages": "non", "ombres": false, "resolution": "70", "arbres": false, "fils": false, "son": true, "vent": true},
	"moyen": {"nuages": "legers", "ombres": true, "resolution": "auto", "arbres": true, "fils": true, "son": true, "vent": true},
	"haut": {"nuages": "normaux", "ombres": true, "resolution": "100", "arbres": true, "fils": true, "son": true, "vent": true},
}

## Ce qui ne change qu'au prochain vol (le vaisseau est construit au départ).
const AU_PROCHAIN_VOL := ["arbres", "fils", "son", "vent", "electricite", "helios", "r7"]


static func defauts() -> Dictionary:
	var d := {}
	for l in LISTE:
		if l.size() > 3:
			d[l[0]] = l[1]
	return d


static func _etat() -> Dictionary:
	if not Engine.has_meta(CLE):
		var d := defauts()
		var f := ConfigFile.new()
		if f.load(FICHIER) == OK:
			for k in d:
				var v = f.get_value("parametres", k, d[k])
				if typeof(v) == typeof(d[k]):
					d[k] = v
		Engine.set_meta(CLE, d)
	return Engine.get_meta(CLE)


static func valeur(cle: String) -> Variant:
	return _etat().get(cle, defauts().get(cle))


static func regler(cle: String, v: Variant) -> void:
	_etat()[cle] = v
	sauver()


static func sauver() -> void:
	var f := ConfigFile.new()
	var d := _etat()
	for k in d:
		f.set_value("parametres", k, d[k])
	f.save(FICHIER)


static func choisir_niveau(nom: String) -> void:
	var n: Dictionary = NIVEAUX.get(nom, {})
	for k in n:
		_etat()[k] = n[k]
	sauver()


## Le niveau tout fait qui correspond aux réglages actuels, ou "" (réglages à la main).
static func niveau_actuel() -> String:
	for nom in NIVEAUX:
		var ok := true
		for k in NIVEAUX[nom]:
			if valeur(k) != NIVEAUX[nom][k]:
				ok = false
		if ok:
			return nom
	return ""


static func remettre_defauts() -> void:
	Engine.set_meta(CLE, defauts())
	sauver()


## Les paramètres que le jeu doit suivre : ceux du joueur quand le jeu est l'écran en cours ; les réglages par
## défaut sinon (essais automatiques, profils de vitesse) ou en mode --mesure.
static func pour_jeu(jeu: Node) -> Dictionary:
	if "--mesure" in OS.get_cmdline_user_args() or not jeu.is_inside_tree() or jeu.get_tree().current_scene != jeu:
		return defauts()
	return _etat().duplicate()


static func titre(cle: String) -> String:
	for l in LISTE:
		if l[0] == cle:
			return String(l[2] if l.size() > 3 else l[1])
	return cle
