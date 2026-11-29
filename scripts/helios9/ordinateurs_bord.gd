extends RefCounted
## HELIOS-9 dans le jeu (étape E, 29/11/2026) : les ordinateurs du vaisseau font tourner les programmes HEL-Lang
## de Gwenaël, en continu, à 60 ticks par seconde de jeu.
##
## Le langage lui-même est entièrement dans le moteur C++ (classe Helios9 de l'extension « lumiere », sources dans
## helios9/engine-cpp/) : ce script ne fait que le brancher sur le vaisseau.
##   - la table des appareils = les propulseurs du vaisseau, avec le nom donné dans l'atelier et leur poussée
##     max en newtons (la « puissance nominale ») ;
##   - le joystick = le stick gauche (les actions de tangage et de roulis : n'importe quelle manette, ou le
##     clavier), de −1000 à +1000 ; haut et droite = positif ;
##   - à chaque tick, l'état des appareils (allumé / éteint, puissance) devient le niveau du propulseur ;
##   - un propulseur nommé dans un programme sort du calcul automatique des poussées (aucune compensation
##     automatique) ; il y revient quand le programme est arrêté (STOP).
## Pas encore d'ordinateur posé dans l'atelier (électronique en pause) : le vaisseau a UN ordinateur, l'« ordinateur
## de bord », qui voit tous ses propulseurs. Les programmes sont des fichiers .program dans DOSSIER ; l'écran
## HELIOS-9 (étape F) les éditera.

const TICKS_PAR_SECONDE := 60
const NOM_MACHINE := "ordinateur de bord"
const IP_MACHINE := "166.016.900"
const DOSSIER := "user://helios9/programmes"
const EXEMPLES := "res://scripts/helios9/programmes"
## Accélération du temps permise quand un programme tourne : au-delà, un pas de physique durerait trop de ticks
## (le programme ne pourrait plus suivre le vaisseau). x100 = 2 ticks par petit pas de physique.
const TEMPS_MAX := 100
const LIGNES_ECRAN := 8              # lignes gardées pour l'affichage
var types_caches := PackedStringArray(["machine", "dim"])   # trop nombreuses pour l'affichage du jeu (l'écran HELIOS-9 les montrera)

var moteur: Object = null           # Helios9 (C++), null si la partie C++ manque
var machine := 0
var dossier := DOSSIER
var appareils := {}                 # nom HEL → id du propulseur dans la physique
var nominales := {}                 # nom HEL → poussée max (N)
var noms_refuses: Array[String] = []   # propulseurs dont le nom de l'atelier ne peut pas s'écrire en HEL-Lang
var programmes: Array[Dictionary] = []  # {"fichier", "ordinateur", "version"}
var ecran: Array[String] = []        # dernières lignes écrites par les programmes
var joystick := Vector2.ZERO         # dernière valeur donnée (−1000…1000)
var touches: PackedStringArray = PackedStringArray()
var pilotes := {}                    # id du propulseur → nom HEL (commandés par un programme en ce moment)
var niveaux := {}                    # id du propulseur → niveau (0..1)
var conflits: Array[String] = []     # propulseurs commandés par deux programmes à la fois
var temps := 0.0                     # s de jeu depuis la création
var ticks := 0                       # ticks déjà joués
var _ids_pilotes: Array = []
var _noms_programme := {}            # ordinateur → [version, PackedStringArray des appareils de son programme]


static func disponible() -> bool:
	return ClassDB.class_exists("Helios9")


func _init(vaisseau) -> void:
	if not disponible():
		return
	moteur = ClassDB.instantiate("Helios9")
	_lire_appareils(vaisseau)
	var noms := PackedStringArray()
	for n in appareils:
		noms.append(String(n))
	machine = moteur.add_machine({"name": NOM_MACHINE, "ip": IP_MACHINE, "devices": noms, "nominal": nominales})


## La table des appareils : chaque propulseur (moteurs et petits propulseurs) sous le nom donné dans l'atelier.
## Une pièce posée dans l'atelier garde son nom (« Moteur ionique 1 droite ») ; si elle a plusieurs propulseurs,
## le nom du morceau suit. Un nom que HEL-Lang ne sait pas écrire (apostrophe, tiret…) est laissé de côté.
func _lire_appareils(vaisseau) -> void:
	appareils.clear()
	nominales.clear()
	noms_refuses.clear()
	var tous: Array = vaisseau.moteurs + vaisseau.rcs
	var par_ajout := {}
	for t in tous:
		if t.has("nom_ajout"):
			par_ajout[t["nom_ajout"]] = int(par_ajout.get(t["nom_ajout"], 0)) + 1
	for t in tous:
		var nom := String(t["nom"])
		if t.has("nom_ajout"):
			nom = String(t["nom_ajout"]) if int(par_ajout[t["nom_ajout"]]) == 1 else "%s %s" % [t["nom_ajout"], String(t["nom"]).replace("_", " ")]
		nom = nom.strip_edges()
		if not nom_valide(nom) or appareils.has(nom):
			noms_refuses.append(nom)
			continue
		appareils[nom] = String(t["id"])
		nominales[nom] = float(t["poussee_n"])


## Le moteur dit lui-même si un nom d'appareil s'écrit en HEL-Lang (la règle est dans le C++ : isDeviceName).
func nom_valide(nom: String) -> bool:
	if nom == "" or moteur == null:
		return false
	var r: Dictionary = moteur.check("start %s\n" % nom, PackedStringArray([nom]), true, NOM_MACHINE)
	return bool(r["ok"])


## Installe (UPLOAD) et lance tous les programmes du dossier. Le premier lancement y met le programme d'exemple.
## Renvoie un petit texte pour le joueur.
func lancer() -> String:
	if moteur == null:
		return "HELIOS-9 indisponible : la partie C++ (extension « lumiere ») n'est pas chargée"
	_preparer_dossier()
	var fichiers := _fichiers()
	if fichiers.is_empty():
		return "HELIOS-9 : aucun programme dans %s" % ProjectSettings.globalize_path(dossier)
	var lances := PackedStringArray()
	var refuses := PackedStringArray()
	for f in fichiers:
		var texte := FileAccess.get_file_as_string(dossier.path_join(f))
		var r: Dictionary = moteur.upload(f, texte, false, machine)
		for l in r["lines"]:
			_ecrire(String(l["type"]), String(l["text"]))
		if bool(r["ok"]) and (r["computers"] as PackedInt32Array).size() > 0:
			var id: int = (r["computers"] as PackedInt32Array)[0]
			_noter_programme(f, id, int(r["version"]))
			lances.append("%s v%d" % [f, int(r["version"])])
		else:
			refuses.append(f)
	_mettre_a_jour_pilotes()
	var txt := "HELIOS-9 : " + (", ".join(lances) + " lancé" + ("s" if lances.size() > 1 else "") if lances.size() > 0 else "rien de lancé")
	if refuses.size() > 0:
		txt += "  —  refusé (erreur dans le programme) : " + ", ".join(refuses)
	return txt


## STOP : tous les programmes s'arrêtent, leurs propulseurs reviennent au calcul automatique des poussées.
func arreter() -> String:
	if moteur == null:
		return ""
	for p in programmes:
		moteur.stop(int(p["ordinateur"]))
		_lire_sortie(int(p["ordinateur"]))
	_mettre_a_jour_pilotes()
	return "HELIOS-9 : programmes arrêtés, les propulseurs reviennent au calcul automatique"


## F6 : lance si rien ne tourne, arrête sinon.
func basculer() -> String:
	return arreter() if actif() else lancer()


## Au moins un programme qui commande encore ses propulseurs (en marche, en pause, fini ou en erreur : seul STOP les rend).
func actif() -> bool:
	if moteur == null:
		return false
	for p in programmes:
		var s: String = moteur.status_name(int(p["ordinateur"]))
		if s != "arrêté" and s != "" and s != "refusé":
			return true
	return false


## Au moins un programme qui tourne (il faut alors faire avancer les ticks : le temps accéléré est limité).
func en_marche() -> bool:
	if moteur == null:
		return false
	for p in programmes:
		if moteur.status_name(int(p["ordinateur"])) == "en marche":
			return true
	return false


## Avance de dt secondes de jeu : les ticks dus (60 par seconde) sont joués avec le joystick et les touches du
## moment, puis l'état des appareils est rendu à la physique (vaisseau.helios_niveaux).
func avancer(dt: float, vaisseau) -> void:
	if moteur == null or programmes.is_empty():
		return
	temps += dt
	var dus := int(floor(temps * TICKS_PAR_SECONDE + 1e-9)) - ticks
	if dus <= 0:
		return
	moteur.update_inputs(0, {"joystick": joystick, "keys": touches})
	moteur.tick(dus)
	ticks += dus
	for p in programmes:
		_lire_sortie(int(p["ordinateur"]))
	_mettre_a_jour_pilotes()
	appliquer(vaisseau)


## Le stick gauche (−1 … 1, haut et droite positifs) et les touches tenues, donnés au moteur au prochain tick.
func entrees(stick: Vector2, touches_tenues: PackedStringArray) -> void:
	joystick = Vector2(clampf(stick.x, -1.0, 1.0), clampf(stick.y, -1.0, 1.0)) * 1000.0
	touches = touches_tenues


## Niveau (0..1) de chaque propulseur commandé : allumé (on) → sa puissance ÷ sa poussée max (sa poussée max si
## le programme n'a pas réglé de puissance) ; éteint → 0.
func appliquer(vaisseau) -> void:
	vaisseau.piloter_par_programme(_ids_pilotes)
	for id in niveaux:
		vaisseau.helios_niveaux[id] = niveaux[id]


func _mettre_a_jour_pilotes() -> void:
	pilotes.clear()
	niveaux.clear()
	conflits.clear()
	for p in programmes:
		var ordi: int = int(p["ordinateur"])
		var s: String = moteur.status_name(ordi)
		if s == "arrêté" or s == "" or s == "refusé":
			continue
		# les appareils du programme ne changent pas tant que sa version ne change pas
		var cache: Array = _noms_programme.get(ordi, [])
		if cache.is_empty() or int(cache[0]) != int(p["version"]):
			var garde := PackedStringArray()
			for nom in moteur.program_devices(ordi):
				if appareils.has(nom):
					garde.append(nom)
			cache = [int(p["version"]), garde]
			_noms_programme[ordi] = cache
		var noms: PackedStringArray = cache[1]
		var etats: PackedFloat64Array = moteur.device_states(ordi, noms)   # [allumé, puissance (−1 : pas réglée)] par nom
		for k in noms.size():
			var nom := noms[k]
			var id := String(appareils[nom])
			if pilotes.has(id) and not conflits.has(nom):
				conflits.append(nom)   # deux programmes : le dernier lancé l'emporte (règle provisoire, à trancher)
			pilotes[id] = nom
			var niveau := 0.0
			if etats[2 * k] > 0.5:
				var nominale := float(nominales[nom])
				var w: float = nominale if etats[2 * k + 1] < 0.0 else etats[2 * k + 1]
				niveau = clampf(w / nominale, 0.0, 1.0) if nominale > 0.0 else 0.0
			niveaux[id] = niveau
	_ids_pilotes = pilotes.keys()


func _lire_sortie(ordi: int) -> void:
	var o: Dictionary = moteur.take_output(ordi, false, types_caches)
	for l in o["lines"]:
		_ecrire(String(l["type"]), String(l["text"]))


func _ecrire(type: String, texte: String) -> void:
	if types_caches.has(type):
		return
	ecran.append(texte)
	if ecran.size() > LIGNES_ECRAN:
		ecran = ecran.slice(ecran.size() - LIGNES_ECRAN)


func _noter_programme(fichier: String, ordi: int, version: int) -> void:
	for p in programmes:
		if int(p["ordinateur"]) == ordi:
			p["fichier"] = fichier
			p["version"] = version
			return
	programmes.append({"fichier": fichier, "ordinateur": ordi, "version": version})


func _preparer_dossier() -> void:
	if not DirAccess.dir_exists_absolute(dossier):
		DirAccess.make_dir_recursive_absolute(dossier)
	if _fichiers().is_empty():
		# premier lancement : on y copie les programmes d'exemple (ensuite, ceux du joueur ne sont jamais écrasés)
		for f in DirAccess.get_files_at(EXEMPLES):
			if f.get_extension() == "program":
				var texte := FileAccess.get_file_as_string(EXEMPLES.path_join(f))
				var w := FileAccess.open(dossier.path_join(f), FileAccess.WRITE)
				if w != null:
					w.store_string(texte)
					w.close()
	# la liste des noms d'appareils, pour écrire ses programmes (refaite à chaque F6 : le vaisseau a pu changer)
	var a := FileAccess.open(dossier.path_join("appareils.txt"), FileAccess.WRITE)
	if a != null:
		a.store_string(liste_appareils())
		a.close()


func _fichiers() -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dossier):
		return out
	for f in DirAccess.get_files_at(dossier):
		if f.get_extension() == "program":
			out.append(f)
	out.sort()
	return out


## Les appareils de l'ordinateur de bord, un par ligne (nom, poussée max).
func liste_appareils() -> String:
	var l := PackedStringArray(["Appareils de l'%s (nom exact à écrire dans un programme, poussée max) :" % NOM_MACHINE])
	for nom in appareils:
		l.append("  %s   (%s N)" % [nom, String.num(float(nominales[nom]), 0)])
	if noms_refuses.size() > 0:
		l.append("Laissés de côté (nom impossible à écrire en HEL-Lang, ou déjà pris) : " + ", ".join(noms_refuses))
	return "\n".join(l) + "\n"


## Ce que le jeu affiche (quelques lignes courtes : un petit cadre à droite de l'écran).
const PROPULSEURS_HUD := 6           # au-delà : « … et N autres »
const LIGNES_HUD := 3                # dernières lignes écrites par les programmes

func texte_hud() -> String:
	if moteur == null or programmes.is_empty():   # (sans la partie C++, F6 le dit pendant 8 s)
		return ""
	var l := PackedStringArray(["HELIOS-9 · %s" % NOM_MACHINE])
	for p in programmes:
		l.append("%s v%d : %s" % [p["fichier"], int(p["version"]), moteur.status_name(int(p["ordinateur"]))])
	l.append("stick gauche  x %+5d  y %+5d" % [roundi(joystick.x), roundi(joystick.y)])
	if pilotes.is_empty():
		l.append("aucun propulseur commandé")
	else:
		var p2 := PackedStringArray()
		for id in pilotes:
			var nom := String(pilotes[id])
			var n := float(niveaux.get(id, 0.0))
			p2.append("%s %s" % [nom, ("%s N" % String.num(n * float(nominales[nom]), 0)) if n > 0.0 else "0"])
		var montres := mini(p2.size(), PROPULSEURS_HUD)
		for k in range(0, montres, 2):
			l.append("   ".join(p2.slice(k, mini(k + 2, montres))))
		if p2.size() > montres:
			l.append("… et %d autres" % (p2.size() - montres))
	if conflits.size() > 0:
		l.append("ATTENTION, commandé par deux programmes (le dernier lancé l'emporte) : " + ", ".join(conflits))
	for e in ecran.slice(maxi(0, ecran.size() - LIGNES_HUD)):
		l.append("> " + e)
	return "\n".join(l)
