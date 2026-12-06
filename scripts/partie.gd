extends RefCounted
## Ce qui passe d'un écran à l'autre : l'écran d'accueil, l'ATELIER et le JEU sont trois scènes séparées.
## Une seule est en mémoire à la fois : le jeu (planète, lumière, son) n'est chargé qu'au clic sur
## « Lancer », et il est entièrement libéré quand on revient à l'atelier (F3). Le PC garde ainsi sa mémoire
## pour ce qu'on fait.
##
## Ce qu'il faut transmettre (quel plan de vaisseau, où commence le vol) est gardé dans les métadonnées du
## moteur (Engine), qui restent quand on change de scène. Le dernier vaisseau ouvert est aussi écrit dans
## un petit fichier, pour que « Jouer » le reprenne à la partie suivante.

const SCENE_ACCUEIL := "res://scenes/accueil.tscn"
const SCENE_ATELIER := "res://scenes/atelier.tscn"
const SCENE_JEU := "res://scenes/jeu.tscn"
const SCENE_HELIOS9 := "res://scenes/helios9.tscn"   # l'écran de programmation HELIOS-9 (étape F)
const SCENE_MESURE_HELIOS9 := "res://scenes/mesure_helios9.tscn"   # mesures du moteur HEL-Lang sur ce PC (étape G)
const FICHIER := "user://partie.cfg"
const PLAN_PAR_DEFAUT := "res://vaisseaux/chasseur_v27.plan.json"
const DOSSIERS_PLANS := ["res://vaisseaux/", "user://vaisseaux/"]

## Lieux de départ du vol.
const DEPART_HANGAR := "hangar"   # posé au sol devant le hangar (choix de Gwenaël, Q19)
const DEPART_ORBITE := "orbite"   # en orbite à 250 km (ancien départ, et mode --mesure)
const DEPART_REPRISE := "reprise" # le vol enregistré (sauvegarde_vol.gd) : là où on l'a quitté
const SauvegardeVol = preload("res://scripts/sauvegarde_vol.gd")

const CLE := "partie"

## La galaxie (fil « Créer la galaxie du jeu ») : la Voie lactée, une graine choisie, ou une graine au hasard à
## chaque partie (« non déterministe »). Le choix est gardé dans partie.cfg.
const GALAXIE_VOIE_LACTEE := "voie_lactee"
const GALAXIE_GRAINE := "graine"
const GALAXIE_HASARD := "hasard"
const Galaxie = preload("res://scripts/galaxie/galaxie.gd")


static func _etat() -> Dictionary:
	if not Engine.has_meta(CLE):
		var d := {"plan": PLAN_PAR_DEFAUT, "depart": "", "plan_lu": false}
		Engine.set_meta(CLE, d)
	return Engine.get_meta(CLE)


## Plan du vaisseau choisi (chemin du fichier). Au premier appel : le dernier vaisseau ouvert.
static func plan_choisi() -> String:
	var e := _etat()
	if not bool(e["plan_lu"]):
		e["plan_lu"] = true
		var f := ConfigFile.new()
		if f.load(FICHIER) == OK:
			var c := String(f.get_value("partie", "dernier_plan", PLAN_PAR_DEFAUT))
			if FileAccess.file_exists(c):
				e["plan"] = c
	return String(e["plan"])


static func choisir_plan(chemin: String) -> void:
	var e := _etat()
	e["plan"] = chemin
	e["plan_lu"] = true
	var f := ConfigFile.new()
	f.load(FICHIER)
	f.set_value("partie", "dernier_plan", chemin)
	f.save(FICHIER)


## Lieu de départ du prochain vol : "" si le jeu a été lancé directement (sans l'accueil ni l'atelier).
static func depart() -> String:
	return String(_etat()["depart"])


static func choisir_depart(lieu: String) -> void:
	_etat()["depart"] = lieu


static func lancer_jeu(arbre: SceneTree, lieu := DEPART_HANGAR) -> void:
	choisir_depart(lieu)
	nouveau_vol()
	arbre.change_scene_to_file(SCENE_JEU)


## « Reprendre le vol » (06/12/2026) : le vol enregistré, avec son vaisseau et sa galaxie. Faux s'il n'y en a pas.
static func reprendre_vol(arbre: SceneTree, chemin := SauvegardeVol.FICHIER) -> bool:
	var d := SauvegardeVol.lire(chemin)
	if d.is_empty():
		return false
	var e := _etat()
	e["reprise"] = d
	var plan := String(d.get("plan", ""))
	if plan != "" and FileAccess.file_exists(plan):
		e["plan"] = plan
		e["plan_lu"] = true
	choisir_depart(DEPART_REPRISE)
	if arbre != null:
		arbre.change_scene_to_file(SCENE_JEU)
	return true


## Le vol à reprendre ({} si ce n'est pas une reprise). Le jeu le prend une fois (prendre_reprise).
static func reprise() -> Dictionary:
	return _etat().get("reprise", {}) if depart() == DEPART_REPRISE else {}


static func prendre_reprise() -> Dictionary:
	var d := reprise()
	_etat().erase("reprise")
	return d


static func aller_atelier(arbre: SceneTree) -> void:
	arbre.change_scene_to_file(SCENE_ATELIER)


static func aller_accueil(arbre: SceneTree) -> void:
	arbre.change_scene_to_file(SCENE_ACCUEIL)


## L'écran HELIOS-9 depuis l'accueil : le vaisseau choisi est au hangar (son ordinateur de bord hors ligne).
static func aller_helios9(arbre: SceneTree) -> void:
	arbre.change_scene_to_file(SCENE_HELIOS9)


## Les plans de vaisseau qu'on peut ouvrir : [{chemin, nom, pieces}] (ceux du jeu, puis les tiens).
static func plans_disponibles() -> Array:
	var liste := []
	for dossier in DOSSIERS_PLANS:
		var d := DirAccess.open(dossier)
		if d == null:
			continue
		var fichiers := Array(d.get_files())
		fichiers.sort()
		for nom in fichiers:
			if not String(nom).ends_with(".plan.json"):
				continue
			var chemin: String = dossier + nom
			var j = JSON.parse_string(FileAccess.get_file_as_string(chemin))
			if j is Dictionary and String(j.get("format", "")) == "plan-vaisseau":
				liste.append({"chemin": chemin, "nom": String(j.get("nom", nom)), "description": String(j.get("description", ""))})
	return liste


# =====================================================================
# LA GALAXIE
# =====================================================================
static func _galaxie_lue() -> Dictionary:
	var e := _etat()
	if not e.has("galaxie_mode"):
		var f := ConfigFile.new()
		f.load(FICHIER)
		e["galaxie_mode"] = String(f.get_value("galaxie", "mode", GALAXIE_VOIE_LACTEE))
		e["galaxie_graine"] = int(f.get_value("galaxie", "graine", 1))
		e["graine_vol"] = -1
	return e


## [mode, graine choisie] (la graine ne sert qu'au mode GALAXIE_GRAINE).
static func galaxie_choisie() -> Array:
	var e := _galaxie_lue()
	return [String(e["galaxie_mode"]), int(e["galaxie_graine"])]


static func choisir_galaxie(mode: String, graine := 1) -> void:
	var e := _galaxie_lue()
	e["galaxie_mode"] = mode
	e["galaxie_graine"] = maxi(graine, 1)
	e["graine_vol"] = -1
	var f := ConfigFile.new()
	f.load(FICHIER)
	f.set_value("galaxie", "mode", mode)
	f.set_value("galaxie", "graine", maxi(graine, 1))
	f.save(FICHIER)


## La graine du vol en cours (0 = Voie lactée). Au hasard : tirée une fois au lancement du vol (nouveau_vol).
static func graine_du_vol() -> int:
	var e := _galaxie_lue()
	var r := reprise()
	if not r.is_empty():
		return int(r.get("graine", Galaxie.VOIE_LACTEE))   # la galaxie du vol enregistré
	match String(e["galaxie_mode"]):
		GALAXIE_GRAINE:
			return int(e["galaxie_graine"])
		GALAXIE_HASARD:
			if int(e["graine_vol"]) < 0:
				e["graine_vol"] = Galaxie.graine_au_hasard()
			return int(e["graine_vol"])
	return Galaxie.VOIE_LACTEE


## Un nouveau vol commence : en mode « au hasard », une nouvelle galaxie.
static func nouveau_vol() -> void:
	_galaxie_lue()["graine_vol"] = -1
