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
## HELIOS-9 (étape F, scripts/helios9/ecran_helios9.gd) les écrit, les essaie (TEST) et les installe un par un
## (UPLOAD, RUN, STOP) ; F6 installe et lance encore tout le dossier d'un coup.
## Étape F : tout ce que les programmes écrivent est aussi gardé dans « journal » (lignes « machine » et grises
## comprises) pour le terminal de l'écran HELIOS-9 ; le petit cadre du jeu, lui, cache toujours ces lignes.

const TICKS_PAR_SECONDE := 60
const Catalogue = preload("res://scripts/helios9/catalogue.gd")
const Pieces = preload("res://scripts/atelier/pieces_toutes_faites.gd")
const Capteurs = preload("res://scripts/physique/capteurs.gd")
const NOM_MACHINE := "ordinateur de bord"
const IP_MACHINE := "166.016.900"
const DOSSIER := "user://helios9/programmes"
const EXEMPLES := "res://scripts/helios9/programmes"
## Accélération du temps permise quand un programme tourne : au-delà, un pas de physique durerait trop de ticks
## (le programme ne pourrait plus suivre le vaisseau). x100 = 2 ticks par petit pas de physique.
const TEMPS_MAX := 100
const LIGNES_ECRAN := 8              # lignes gardées pour l'affichage
const JOURNAL_MAX := 400             # lignes gardées pour le terminal de l'écran HELIOS-9
var types_caches := PackedStringArray(["machine", "dim"])   # trop nombreuses pour le petit cadre du jeu (l'écran HELIOS-9 les montre)

var moteur: Object = null           # Helios9 (C++), null si la partie C++ manque
var machine := 0                     # la machine de l'ordinateur de bord (dans le moteur)
## Étape 4 (Gwenaël, 02/12 : « plusieurs ordinateurs, les bases d'abord ») : les ordinateurs du vaisseau, le premier
## est l'ordinateur de bord ; chacun voit tous les propulseurs et a son adresse sur le réseau (send … to <ip>).
## 04/12 : on les POSE aussi dans l'atelier (pièce « Ordinateur HELIOS-9 », catégorie Calculateurs) : chacun pèse
## sa masse, a son adresse (166.016.801…) et rejoint le réseau dès le début du vol. Ceux ajoutés dans l'écran
## HELIOS-9 (166.016.901…) restent possibles. Pas encore reliés à l'électricité (en pause).
var ordis: Array[Dictionary] = []    # {"nom", "ip", "machine"} (+ "piece" : id de la pièce posée dans l'atelier)
var choisi := 0                      # l'ordinateur choisi dans l'écran HELIOS-9 (UPLOAD, RUN, STOP vont sur lui)
var dossier := DOSSIER
var appareils := {}                 # nom HEL → id du propulseur dans la physique
var nominales := {}                 # nom HEL → poussée max (N)
var noms_refuses: Array[String] = []   # propulseurs dont le nom de l'atelier ne peut pas s'écrire en HEL-Lang
var programmes: Array[Dictionary] = []  # {"fichier", "ordinateur", "version", "rendu"} (rendu : STOP fait, ses propulseurs sont libres)
var ecran: Array[String] = []        # dernières lignes écrites par les programmes (petit cadre du jeu)
var journal: Array[Dictionary] = []  # tout ce qu'ils ont écrit : {"type", "text", "tick", "fichier"} (écran HELIOS-9)
var journal_total := 0               # lignes jamais écrites dans le journal (pour lire seulement les nouvelles)
var en_vol := true                   # false : écran HELIOS-9 ouvert depuis l'accueil, le vaisseau est au hangar
var joystick := Vector2.ZERO         # dernière valeur donnée (−1000…1000)
var touches: PackedStringArray = PackedStringArray()
var pilotes := {}                    # id du propulseur → nom HEL (commandés par un programme en ce moment)
var niveaux := {}                    # id du propulseur → niveau (0..1)
var conflits: Array[String] = []     # propulseurs commandés par deux programmes à la fois
var temps := 0.0                     # s de jeu depuis la création
var ticks := 0                       # ticks déjà joués
var _ids_pilotes: Array = []
## Gwenaël, 02/12 : quand le pilote automatique (touches K, N, L) est en marche, il est PRIORITAIRE sur les
## propulseurs ; les programmes continuent de tourner, mais leurs ordres attendent qu'il ait fini.
## Réglage prévu pour plus tard : mettre faux pour donner la priorité aux programmes.
var priorite_pilote_auto := true
var cede := false                    # vrai : le pilote automatique a pris tous les propulseurs
static var dossier_catalogues := Catalogue.DOSSIER   # (les tests en mettent un à eux)
var catalogue = null                 # Catalogue des programmes de ce vaisseau (versions, sauvegarde) ; null = aucun
var _noms_programme := {}            # ordinateur → [version, PackedStringArray des appareils de son programme]
## Étape 10 de l'atelier (04/12/2026) : les CAPTEURS posés dans l'atelier (scripts/physique/capteurs.gd). Chaque
## ordinateur peut les lire (ask radar1, ask accel1_y…) : le jeu donne leurs mesures au moteur avant chaque tick.
var capteurs = null                  # Capteurs du plan (null : vaisseau sans plan)
var valeurs_capteurs := {}           # nom HEL → dernière mesure (au départ : celle du moment, sans bruit)
var _t_capteurs := -1.0              # temps de la dernière mesure (−1 : aucune)


static func disponible() -> bool:
	return ClassDB.class_exists("Helios9")


## vol = false : le vaisseau est au hangar (écran HELIOS-9 ouvert depuis l'accueil). L'ordinateur de bord n'est alors
## pas en ligne : le moteur refuse UPLOAD lui-même (« … est hors ligne »), TEST reste possible.
func _init(vaisseau, vol := true) -> void:
	if not disponible():
		return
	en_vol = vol
	moteur = ClassDB.instantiate("Helios9")
	# étape G : le jeu ne lit que les lignes écrites et l'état des appareils ; les événements (attentes, tours de
	# boucle…) ne sont donc pas fabriqués du tout (c'était la moitié du temps du moteur avec 100 ordinateurs).
	moteur.set_events_kept(false)
	_lire_appareils(vaisseau)
	_lire_capteurs(vaisseau)
	machine = _creer_machine(NOM_MACHINE, IP_MACHINE)
	_poser_ordinateurs(vaisseau)


## Les ordinateurs posés dans l'atelier (pièces du plan du vaisseau) rejoignent le réseau.
func _poser_ordinateurs(vaisseau) -> void:
	if vaisseau == null or not ("plan" in vaisseau) or vaisseau.plan == null:
		return
	for o in Pieces.ordinateurs_du_plan(vaisseau.plan.pieces):
		var nom := String(o["nom"]).strip_edges()
		if nom == "" or index_ordi(nom) >= 0:
			continue
		_creer_machine(nom, String(o["ip"]))
		ordis[ordis.size() - 1]["piece"] = String(o["id"])


## Vrai si cet ordinateur est une pièce posée dans l'atelier (k = −1 : celui choisi).
func pose_dans_atelier(k := -1) -> bool:
	return ordi(k).has("piece")


func _creer_machine(nom: String, ip: String) -> int:
	var m: int = moteur.add_machine({"name": nom, "ip": ip, "devices": noms_appareils(), "nominal": nominales, "sensors": valeurs_capteurs})
	if not en_vol:
		moteur.set_machine_online(m, false)
	ordis.append({"nom": nom, "ip": ip, "machine": m})
	return m


## Ajoute un ordinateur au vaisseau (nom « ordinateur 2 », « ordinateur 3 »… si on n'en donne pas ; adresse suivante
## après celle de l'ordinateur de bord). Il est gardé dans le catalogue du vaisseau. Renvoie {"nom", "ip", "machine"},
## ou {} si c'est impossible.
func ajouter_ordinateur(nom := "") -> Dictionary:
	if moteur == null:
		return {}
	nom = nom.strip_edges()
	if nom == "":
		var k := ordis.size() + 1
		while index_ordi("ordinateur %d" % k) >= 0:
			k += 1
		nom = "ordinateur %d" % k
	if index_ordi(nom) >= 0:
		return {}
	var n := 901
	var prises := {}
	for o in ordis:
		prises[String(o["ip"])] = true
	while prises.has("166.016.%03d" % n):
		n += 1
	var ip := "166.016.%03d" % n
	_creer_machine(nom, ip)
	if catalogue != null:
		catalogue.ajouter_ordinateur(nom, ip)
	return ordis[ordis.size() - 1]


func index_ordi(nom: String) -> int:
	for k in ordis.size():
		if String(ordis[k]["nom"]) == nom:
			return k
	return -1


## L'ordinateur visé : k = −1 → celui choisi dans l'écran.
func ordi(k := -1) -> Dictionary:
	if ordis.is_empty():
		return {"nom": NOM_MACHINE, "ip": IP_MACHINE, "machine": machine}
	return ordis[clampi(choisi if k < 0 else k, 0, ordis.size() - 1)]


## Les noms des appareils de l'ordinateur de bord (ordre de la table).
func noms_appareils() -> PackedStringArray:
	var noms := PackedStringArray()
	for n in appareils:
		noms.append(String(n))
	return noms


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


## Les capteurs posés dans l'atelier : leurs noms HEL et leur mesure de départ (exacte, au moment où le vaisseau
## est créé : au hangar, ou au début du vol).
func _lire_capteurs(vaisseau) -> void:
	valeurs_capteurs.clear()
	if vaisseau == null or not ("plan" in vaisseau) or vaisseau.plan == null:
		return
	capteurs = Capteurs.new(vaisseau.plan.pieces)
	if capteurs.liste.is_empty():
		capteurs = null
		return
	valeurs_capteurs = capteurs.lire(vaisseau, 0.0, false)


## Les noms des capteurs (pour les programmes : ask <nom>).
func noms_capteurs() -> PackedStringArray:
	return capteurs.noms() if capteurs != null else PackedStringArray()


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
		var r := installer(f, texte, 0)
		if bool(r["ok"]) and (r["computers"] as PackedInt32Array).size() > 0:
			lances.append("%s %s" % [f, etiquette(f, 0)])
		else:
			refuses.append(f)
	_mettre_a_jour_pilotes()
	var txt := "HELIOS-9 : " + (", ".join(lances) + " lancé" + ("s" if lances.size() > 1 else "") if lances.size() > 0 else "rien de lancé")
	if refuses.size() > 0:
		txt += "  —  refusé (erreur dans le programme) : " + ", ".join(refuses)
	return txt


## STOP : tous les programmes s'arrêtent, leurs propulseurs reviennent au calcul automatique des poussées.
## (Correctif de l'étape F : un programme déjà FINI, comme « start central », ne peut plus être arrêté par le moteur,
## qui n'arrête que ce qui tourne ; ses propulseurs étaient donc gardés pour toujours. Le STOP les rend maintenant
## dans tous les cas.)
func arreter() -> String:
	if moteur == null:
		return ""
	for p in programmes:
		moteur.stop(int(p["ordinateur"]))
		p["rendu"] = true
		_lire_sortie(int(p["ordinateur"]))
	_mettre_a_jour_pilotes()
	return "HELIOS-9 : programmes arrêtés, les propulseurs reviennent au calcul automatique"


# ═══ Un fichier à la fois (écran HELIOS-9, étape F) ═══

## UPLOAD d'UN fichier sur l'ordinateur de bord (le moteur vérifie, donne la version +1 et le lance).
## Renvoie le compte rendu du moteur : {"ok", "version", "lines", "computers", …}.
## Chaque UPLOAD réussi est rangé tout de suite dans le catalogue du vaisseau (Gwenaël, 02/12 : en vol aussi) ;
## r["etiquette"] = son numéro de version « de style » (1, 1.25, 2…).
## k = l'ordinateur visé (−1 : celui choisi dans l'écran).
## La fiche de vol du vaisseau, pour le droïde qui écrit un pilote automatique : son poids, comment partager la
## poussée des moteurs qui poussent vers le haut pour monter tout droit sans basculer (équilibre des forces et
## des couples autour du centre de gravité, calculé ici), et quels petits propulseurs font tourner dans quel sens.
## Tout vient de la physique du vaisseau tel qu'il est maintenant (mode vertical compris).
const G_HANGAR := 9.81

func fiche_vol(vaisseau) -> Dictionary:
	var par_id := {}
	for t in vaisseau.moteurs + vaisseau.rcs:
		par_id[String(t["id"])] = t
	var cg: Vector3 = vaisseau.centre_gravite
	var poids: float = float(vaisseau.masse) * G_HANGAR
	# moteurs qui poussent vers le haut (repère du vaisseau : +Y en haut)
	var levage := []
	for n in appareils:
		var t = par_id.get(String(appareils[n]))
		if t == null or vaisseau.rcs.has(t):
			continue
		if (t["direction"] as Vector3).dot(Vector3.UP) > 0.7:
			levage.append([String(n), t])
	var parts := {}
	if not levage.is_empty():
		# poussées f_i (N) : somme = poids, couples de tangage et de roulis nuls ; la plus petite solution
		# (f = Aᵀ (A Aᵀ)⁻¹ b), exacte quand il y a au moins trois moteurs bien placés
		var lignes := [[], [], []]
		for l in levage:
			var t = l[1]
			var d: Vector3 = t["direction"]
			var c: Vector3 = (t["position"] as Vector3 - cg).cross(d)
			lignes[0].append(d.y)
			lignes[1].append(c.x)
			lignes[2].append(c.z)
		var m := Basis()
		for i in 3:
			for j in 3:
				var s := 0.0
				for k in levage.size():
					s += float(lignes[i][k]) * float(lignes[j][k])
				m[i][j] = s
		if absf(m.determinant()) > 1e-9:
			var y := m.inverse() * Vector3(poids, 0, 0)
			var reste := Vector3(-poids, 0, 0)
			var ok := true
			for k in levage.size():
				var f := float(lignes[0][k]) * y.x + float(lignes[1][k]) * y.y + float(lignes[2][k]) * y.z
				ok = ok and f >= 0.0 and f <= float(levage[k][1]["poussee_max"])
				reste += Vector3(float(lignes[0][k]), float(lignes[1][k]), float(lignes[2][k])) * f
				parts[levage[k][0]] = snappedf(f / poids, 0.0001)
			# pas d'équilibre possible (moteurs mal placés, trop faibles…) : pas de parts plutôt que des fausses
			if not ok or absf(reste.x) > 0.02 * poids or Vector2(reste.y, reste.z).length() > 0.02 * poids:
				parts.clear()
	# petits propulseurs : l'axe qu'ils font le plus tourner (x tangage, y lacet, z roulis) et le sens
	var rotations := {}
	for n in appareils:
		var t = par_id.get(String(appareils[n]))
		if t == null or not vaisseau.rcs.has(t):
			continue
		var c: Vector3 = (t["position"] as Vector3 - cg).cross(t["direction"])
		var k := 0
		for i in 3:
			if absf(c[i]) > absf(c[k]):
				k = i
		if absf(c[k]) < 0.5:
			continue
		var cle := "xyz"[k] + ("+" if c[k] > 0 else "-")
		if not rotations.has(cle):
			rotations[cle] = []
		rotations[cle].append([String(n), absf(c[k])])
	# seulement les propulseurs faits pour tourner (les buses de déplacement tournent un peu aussi : on les laisse)
	for cle in rotations:
		var fort := 0.0
		for e in rotations[cle]:
			fort = maxf(fort, float(e[1]))
		var noms := []
		for e in rotations[cle]:
			if float(e[1]) >= 0.3 * fort:
				noms.append(e[0])
		rotations[cle] = noms
	return {"poids": roundf(poids), "parts": parts, "rotations": rotations}


## La même fiche en une phrase courte, pour la consigne du droïde (gyro = le gyroscope s'il y en a un).
static func texte_fiche(f: Dictionary, gyro := "gyro1") -> String:
	if f.is_empty():
		return ""
	var t := "poids %d N" % int(f["poids"])
	if not (f["parts"] as Dictionary).is_empty():
		var l := PackedStringArray()
		for n in f["parts"]:
			l.append("%s %s" % [n, str(f["parts"][n])])
		t += " ; pour monter tout droit, part de la poussée : " + ", ".join(l)
	var r: Dictionary = f["rotations"]
	var l2 := PackedStringArray()
	for cle in ["x+", "x-", "y+", "y-", "z+", "z-"]:
		if r.has(cle):
			l2.append("%s_%s %s : %s" % [gyro, cle[0], "monte" if cle[1] == "+" else "descend", " + ".join(r[cle])])
	if not l2.is_empty():
		t += " ; rotations : " + ", ".join(l2)
	return t


func installer(fichier: String, texte: String, k := -1) -> Dictionary:
	var o := ordi(k)
	var r := _envoyer(fichier, texte, o)
	if bool(r["ok"]) and catalogue != null:
		var c: Dictionary = catalogue.ajouter(fichier, texte, String(o["nom"]))
		_etiqueter(fichier, String(c["v"]), o)
		r["etiquette"] = String(c["v"])
		if bool(c["nouvelle"]):
			_ecrire("info", "Catalogue : %s rangé comme v%s (%s du code changé)." % [fichier, c["v"], _pourcent(float(c["part"]))] if catalogue.versions(fichier).size() > 1 else "Catalogue : %s rangé comme v%s (première version)." % [fichier, c["v"]], ticks, fichier)
		else:
			_ecrire("info", "Catalogue : %s v%s inchangé (pas de nouvelle version)." % [fichier, c["v"]], ticks, fichier)
	return r


## Le moteur installe ce texte sur l'ordinateur de bord (et le lance). Rien dans le catalogue.
func _envoyer(fichier: String, texte: String, o: Dictionary) -> Dictionary:
	if moteur == null:
		return {"ok": false, "version": 0, "computers": PackedInt32Array(), "lines": [{"type": "err", "text": "HELIOS-9 indisponible : la partie C++ (extension « lumiere ») n'est pas chargée", "tick": 0}]}
	var r: Dictionary = moteur.upload(fichier, texte, false, int(o["machine"]))
	for l in r["lines"]:
		_ecrire(String(l["type"]), String(l["text"]), int(l["tick"]), fichier)
	if bool(r["ok"]) and (r["computers"] as PackedInt32Array).size() > 0:
		_noter_programme(fichier, (r["computers"] as PackedInt32Array)[0], int(r["version"]), String(o["nom"]))
		_etiqueter(fichier, str(int(r["version"])), o)
		_lire_sortie((r["computers"] as PackedInt32Array)[0])
	_mettre_a_jour_pilotes()
	return r


static func _pourcent(part: float) -> String:
	return "moins de 1 %" if part < 0.01 else "%d %%" % roundi(part * 100.0)


# ═══ Le catalogue des versions (Gwenaël, 02/12) ═══

## Branche le catalogue de ce vaisseau (un fichier par nom de vaisseau).
## Les ordinateurs ajoutés à ce vaisseau reviennent aussi (étape 4).
func brancher_catalogue(nom_vaisseau: String, dossier_catalogue := "") -> void:
	catalogue = Catalogue.new(nom_vaisseau, dossier_catalogue if dossier_catalogue != "" else dossier_catalogues)
	if moteur == null:
		return
	for o in catalogue.ordinateurs:
		if index_ordi(String(o.get("nom", ""))) < 0 and String(o.get("nom", "")) != "":
			_creer_machine(String(o["nom"]), String(o.get("ip", "")))


## Le numéro de version à montrer : « v1.25 » (catalogue) ; au hangar, la version choisie pour le prochain vol ;
## "" si ce fichier n'a jamais été installé.
func etiquette(fichier: String, k := -1) -> String:
	var p := programme(fichier, k)
	if not p.is_empty():
		return "v" + String(p.get("etiquette", str(int(p["version"]))))
	if catalogue != null and catalogue.installee(fichier, String(ordi(k)["nom"])) != "":
		return "v" + catalogue.installee(fichier, String(ordi(k)["nom"]))
	return ""


func _etiqueter(fichier: String, v: String, o: Dictionary) -> void:
	var p := programme(fichier, index_ordi(String(o["nom"])))
	if not p.is_empty():
		p["etiquette"] = v


## Réinstalle une ancienne version du catalogue. En vol : UPLOAD de ce texte tout de suite (elle tourne à la place
## de l'autre). Au hangar : elle devient la version installée au prochain vol. Renvoie {"ok", "text", "texte"}.
func reinstaller(fichier: String, v: String, k := -1) -> Dictionary:
	var o := ordi(k)
	if catalogue == null:
		return {"ok": false, "text": "Pas de catalogue pour ce vaisseau.", "texte": ""}
	var txt: String = catalogue.texte(fichier, v)
	if txt == "":
		return {"ok": false, "text": "%s n'a pas de version v%s dans le catalogue." % [fichier, v], "texte": ""}
	if not en_vol or moteur == null:
		catalogue.marquer_installee(fichier, v, String(o["nom"]))
		return {"ok": true, "texte": txt, "text": "%s v%s choisie pour l'%s : elle sera installée (arrêtée) au prochain vol." % [fichier, v, o["nom"]]}
	var r := _envoyer(fichier, txt, o)
	if not bool(r["ok"]):
		return {"ok": false, "texte": txt, "text": "%s v%s refusée par l'%s (voir les erreurs ci-dessus)." % [fichier, v, o["nom"]]}
	catalogue.marquer_installee(fichier, v, String(o["nom"]))
	_etiqueter(fichier, v, o)
	return {"ok": true, "texte": txt, "text": "%s v%s réinstallée depuis le catalogue sur l'%s : elle tourne maintenant." % [fichier, v, o["nom"]]}


## Début du vol : l'ordinateur de bord retrouve les versions installées la dernière fois (point 31), ARRÊTÉES
## (rien ne pousse tout seul au départ) : RUN dans l'écran HELIOS-9 (F7) ou F6 les lancent. "" si rien à retrouver.
func restaurer() -> String:
	if catalogue == null or moteur == null or not en_vol:
		return ""
	var retrouves := PackedStringArray()
	for f in catalogue.fichiers:
		var inst: Dictionary = catalogue.installees(String(f))
		for poste in inst:
			var k := index_ordi(String(poste))
			var v := String(inst[poste])
			var txt: String = catalogue.texte(String(f), v)
			if k < 0 or v == "" or txt == "":
				continue
			var o := ordi(k)
			var r: Dictionary = moteur.upload(String(f), txt, false, int(o["machine"]))   # (compte rendu pas recopié : rien de neuf)
			if not bool(r["ok"]) or (r["computers"] as PackedInt32Array).is_empty():
				_ecrire("warn", "Catalogue : %s v%s n'a pas pu être réinstallé sur l'%s (le vaisseau a changé ?)." % [f, v, poste], ticks, String(f))
				continue
			var id: int = (r["computers"] as PackedInt32Array)[0]
			moteur.stop(id)
			_lire_sortie(id)
			_noter_programme(String(f), id, int(r["version"]), String(poste))
			var p := programme(String(f), k)
			p["etiquette"] = v
			p["rendu"] = true
			retrouves.append(("%s v%s" % [f, v]) + ("" if k == 0 else " (%s)" % poste))
	_mettre_a_jour_pilotes()
	if retrouves.is_empty():
		return ""
	var txt2 := "HELIOS-9 : programmes retrouvés (arrêtés, F6 ou RUN pour les lancer) : " + ", ".join(retrouves)
	_ecrire("info", txt2, ticks, "")
	return txt2


## RUN : relance depuis le début la version INSTALLÉE de ce fichier (pas de nouvelle version).
## Renvoie un texte pour le terminal ; ok = false si rien n'est installé ou si le moteur refuse.
func relancer(fichier: String, k := -1) -> Dictionary:
	var p := programme(fichier, k)
	var nom := String(ordi(k)["nom"])
	if moteur == null or p.is_empty():
		return {"ok": false, "text": "RUN — %s n'est pas installé sur l'%s : UPLOAD d'abord." % [fichier, nom]}
	if not en_vol:
		return {"ok": false, "text": "RUN refusé — l'%s est hors ligne (le vaisseau est au hangar)." % nom}
	var id := int(p["ordinateur"])
	var s: String = moteur.status_name(id)
	if s == "en marche" or s == "en pause":
		return {"ok": false, "text": "RUN — %s %s tourne déjà (%s). STOP d'abord pour le relancer depuis le début." % [fichier, etiquette(fichier, k), s]}
	var ok: bool = moteur.start(id)
	p["rendu"] = false
	_lire_sortie(id)
	_mettre_a_jour_pilotes()
	if not ok:
		return {"ok": false, "text": "RUN refusé — %s %s ne peut pas démarrer (voir les erreurs ci-dessus)." % [fichier, etiquette(fichier, k)]}
	return {"ok": true, "text": "RUN — %s %s relancé depuis le début sur l'%s." % [fichier, etiquette(fichier, k), nom]}


## STOP d'un seul fichier : le programme s'arrête et ses propulseurs reviennent au calcul automatique.
func arreter_fichier(fichier: String, k := -1) -> String:
	var p := programme(fichier, k)
	if moteur == null or p.is_empty():
		return "STOP — %s ne tourne pas sur l'%s." % [fichier, ordi(k)["nom"]]
	var id := int(p["ordinateur"])
	var avant: String = moteur.status_name(id)
	moteur.stop(id)
	var deja := bool(p.get("rendu", false))
	p["rendu"] = true
	_lire_sortie(id)
	_mettre_a_jour_pilotes()
	if deja:
		return "STOP — %s %s était déjà arrêté." % [fichier, etiquette(fichier, k)]
	return "STOP — %s %s arrêté (%s avant) : ses propulseurs reviennent au calcul automatique." % [fichier, etiquette(fichier, k), avant]


## Le programme installé de ce fichier ({"fichier", "ordinateur", "version", "rendu"}), ou {} s'il n'est pas installé.
## k = l'ordinateur (−1 : celui choisi dans l'écran).
func programme(fichier: String, k := -1) -> Dictionary:
	var poste := String(ordi(k)["nom"])
	for p in programmes:
		if String(p["fichier"]) == fichier and String(p.get("poste", NOM_MACHINE)) == poste:
			return p
	return {}


## Le texte d'un programme par son nom (« r7 », « r7.program »…) : la version installée du catalogue d'abord,
## sinon le fichier du dossier des programmes. Renvoie {"fichier", "texte"} ou {} s'il n'existe pas.
func texte_programme(nom: String, k := -1) -> Dictionary:
	var f := nom.strip_edges().to_lower()
	if f == "":
		return {}
	if f.get_extension() != "program":
		f += ".program"
	if catalogue != null:
		var v := String(catalogue.installee(f, String(ordi(k)["nom"])))
		if v != "":
			var t := String(catalogue.texte(f, v))
			if t != "":
				return {"fichier": f, "texte": t}
	for g in _fichiers():
		if g.to_lower() == f:
			return {"fichier": g, "texte": FileAccess.get_file_as_string(dossier.path_join(g))}
	return {}


## Les noms des programmes connus (dossier des programmes), sans « .program ».
func noms_programmes() -> PackedStringArray:
	var out := PackedStringArray()
	for g in _fichiers():
		out.append(g.get_basename())
	return out


## État du programme installé de ce fichier, comme le moteur le dit (« en marche », « fini »…), « arrêté » après un
## STOP, ou "" s'il n'est pas installé.
func statut(fichier: String, k := -1) -> String:
	var p := programme(fichier, k)
	if moteur == null or p.is_empty():
		return ""
	if bool(p.get("rendu", false)):
		return "arrêté"
	return moteur.status_name(int(p["ordinateur"]))


## Les lignes du journal écrites après la n-ième (n = journal_total d'un appel précédent).
func journal_depuis(n: int) -> Array[Dictionary]:
	var nouvelles := journal_total - n
	if nouvelles <= 0:
		return []
	return journal.slice(maxi(0, journal.size() - nouvelles))


## F6 : lance si rien ne tourne, arrête sinon.
func basculer() -> String:
	return arreter() if actif() else lancer()


## Au moins un programme qui commande encore ses propulseurs (en marche, en pause, fini ou en erreur : seul STOP les rend).
func actif() -> bool:
	if moteur == null:
		return false
	for p in programmes:
		if bool(p.get("rendu", false)):
			continue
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
	var entrees_jeu := {"joystick": joystick, "keys": touches}
	if capteurs != null:
		# mesures du moment, avec leur bruit (le temps depuis la dernière mesure sert à l'accélération angulaire)
		valeurs_capteurs = capteurs.lire(vaisseau, temps - _t_capteurs if _t_capteurs >= 0.0 else 0.0)
		_t_capteurs = temps
		entrees_jeu["sensors"] = valeurs_capteurs
	moteur.update_inputs(0, entrees_jeu)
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
	if cede and priorite_pilote_auto:
		vaisseau.piloter_par_programme([])   # tout au pilote automatique ; les programmes tournent quand même
		return
	vaisseau.piloter_par_programme(_ids_pilotes)
	for id in niveaux:
		vaisseau.helios_niveaux[id] = niveaux[id]


## Le pilote automatique se met en marche (oui) ou s'arrête : les propulseurs passent à lui ou reviennent aux
## programmes tout de suite.
func ceder(oui: bool, vaisseau) -> void:
	if oui == cede:
		return
	cede = oui
	appliquer(vaisseau)


func _mettre_a_jour_pilotes() -> void:
	pilotes.clear()
	niveaux.clear()
	conflits.clear()
	for p in programmes:
		var id_ordi: int = int(p["ordinateur"])
		var s: String = moteur.status_name(id_ordi)
		if s == "arrêté" or s == "" or s == "refusé" or bool(p.get("rendu", false)):
			continue
		# les appareils du programme ne changent pas tant que sa version ne change pas
		var cache: Array = _noms_programme.get(id_ordi, [])
		if cache.is_empty() or int(cache[0]) != int(p["version"]):
			var garde := PackedStringArray()
			for nom in moteur.program_devices(id_ordi):
				if appareils.has(nom):
					garde.append(nom)
			cache = [int(p["version"]), garde]
			_noms_programme[id_ordi] = cache
		var noms: PackedStringArray = cache[1]
		var etats: PackedFloat64Array = moteur.device_states(id_ordi, noms)   # [allumé, puissance (−1 : pas réglée)] par nom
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


func _lire_sortie(id_ordi: int) -> void:
	var o: Dictionary = moteur.take_output(id_ordi, false, PackedStringArray())
	var lignes: Array = o["lines"]
	if lignes.is_empty():
		return
	var fichier := ""
	for p in programmes:
		if int(p["ordinateur"]) == id_ordi:
			fichier = String(p["fichier"])
	# beaucoup de lignes d'un coup (temps accéléré) : seules les dernières peuvent rester dans le journal
	var premiere := maxi(0, lignes.size() - JOURNAL_MAX)
	journal_total += premiere
	for i in range(premiere, lignes.size()):
		var l: Dictionary = lignes[i]
		_ecrire(String(l["type"]), String(l["text"]), int(l["tick"]), fichier)


func _ecrire(type: String, texte: String, tick := 0, fichier := "") -> void:
	journal.append({"type": type, "text": texte, "tick": tick, "fichier": fichier})
	journal_total += 1
	if journal.size() > JOURNAL_MAX + 100:
		journal = journal.slice(journal.size() - JOURNAL_MAX)
	if types_caches.has(type):
		return
	ecran.append(texte)
	if ecran.size() > LIGNES_ECRAN:
		ecran = ecran.slice(ecran.size() - LIGNES_ECRAN)


func _noter_programme(fichier: String, id: int, version: int, poste := NOM_MACHINE) -> void:
	for p in programmes:
		if int(p["ordinateur"]) == id:
			p["fichier"] = fichier
			p["version"] = version
			p["rendu"] = false
			p["poste"] = poste
			return
	programmes.append({"fichier": fichier, "ordinateur": id, "version": version, "rendu": false, "poste": poste})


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
	if capteurs != null:
		l.append("")
		l.append("Capteurs posés dans l'atelier (à lire avec ask <nom>, puis utiliser <nom>) :")
		for c in capteurs.liste:
			for k in c["canaux"]:
				l.append("  %s   (%s, %s · %s)" % [k["hel"], k["nom"], k["unite"], c["nom"]])
	if noms_refuses.size() > 0:
		l.append("Laissés de côté (nom impossible à écrire en HEL-Lang, ou déjà pris) : " + ", ".join(noms_refuses))
	return "\n".join(l) + "\n"


## Ce que le jeu affiche (quelques lignes courtes : un petit cadre à droite de l'écran).
const PROPULSEURS_HUD := 6           # au-delà : « … et N autres »
const LIGNES_HUD := 3                # dernières lignes écrites par les programmes

## Une ligne d'état dans les infos du vol (Gwenaël, 02/12 : plus de cadre en vol ; le détail est dans l'écran
## HELIOS-9, F7). Vide si aucun programme n'a été lancé.
func ligne_etat() -> String:
	if moteur == null or programmes.is_empty():
		return ""
	var l := PackedStringArray()
	for p in programmes:
		l.append("%s %s %s" % [_nom_programme(p), "v" + str(p.get("etiquette", p["version"])), _statut_programme(p)])
	var txt := ", ".join(l)
	if cede and priorite_pilote_auto and not pilotes.is_empty():
		txt += "  (propulseurs au pilote automatique)"
	elif conflits.size() > 0:
		txt += "  (ATTENTION : deux programmes sur " + ", ".join(conflits) + ")"
	return txt


## « tangage.program », ou « tangage.program @ ordinateur 2 » quand il y a plusieurs ordinateurs.
func _nom_programme(p: Dictionary) -> String:
	return String(p["fichier"]) + ("" if ordis.size() <= 1 else " @ " + String(p.get("poste", NOM_MACHINE)))


func _statut_programme(p: Dictionary) -> String:
	return "arrêté" if bool(p.get("rendu", false)) else String(moteur.status_name(int(p["ordinateur"])))


func texte_hud() -> String:
	if moteur == null or programmes.is_empty():   # (sans la partie C++, F6 le dit pendant 8 s)
		return ""
	var l := PackedStringArray(["HELIOS-9 · %s" % NOM_MACHINE])
	for p in programmes:
		l.append("%s %s : %s" % [_nom_programme(p), "v" + str(p.get("etiquette", p["version"])), _statut_programme(p)])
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
