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
## 09/12/2026 (choix de Gwenaël : « les ordinateurs passent obligatoirement par des câbles ») : sur un vaisseau de
## plan version 6, un ordinateur ne voit que les propulseurs et les capteurs reliés à sa borne « bus » par des câbles
## de données (scripts/physique/circuits.gd, reseau_de), et ne marche que si sa borne « alim » a du courant. Sans
## courant, ses programmes sont mis en pause et ses propulseurs s'arrêtent. L'ordinateur de bord est la pièce posée
## « ordinateur de bord » (posée d'office : scripts/atelier/cablage.gd) ; ceux ajoutés dans l'écran HELIOS-9 sont des
## cartes de plus dans son boîtier : ils partagent ses câbles et son courant. Un vaisseau sans plan : sans câbles.
var cables := false
var circuits = null                  # scripts/physique/circuits.gd du vaisseau (null : aucun)
var _piece_bord := ""                # id de la pièce « ordinateur de bord » posée
var _id_vers_nom := {}               # id d'un propulseur → nom HEL
var _eteints := {}                   # nom d'un ordinateur sans courant → vrai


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
	_lire_cables(vaisseau)
	machine = _creer_machine(NOM_MACHINE, IP_MACHINE)
	_poser_ordinateurs(vaisseau)


## Les ordinateurs posés dans l'atelier (pièces du plan du vaisseau) rejoignent le réseau.
func _poser_ordinateurs(vaisseau) -> void:
	if vaisseau == null or not ("plan" in vaisseau) or vaisseau.plan == null:
		return
	for o in Pieces.ordinateurs_du_plan(vaisseau.plan.pieces):
		var nom := String(o["nom"]).strip_edges()
		if nom.to_lower() == NOM_MACHINE and index_ordi(NOM_MACHINE) >= 0:
			ordis[index_ordi(NOM_MACHINE)]["piece"] = String(o["id"])   # l'ordinateur de bord, posé pour de vrai
			continue
		if nom == "" or index_ordi(nom) >= 0:
			continue
		_creer_machine(nom, String(o["ip"]))
		ordis[ordis.size() - 1]["piece"] = String(o["id"])


## Vrai si cet ordinateur est une pièce posée dans l'atelier (k = −1 : celui choisi).
func pose_dans_atelier(k := -1) -> bool:
	return ordi(k).has("piece")


func _creer_machine(nom: String, ip: String) -> int:
	var m: int = moteur.add_machine({"name": nom, "ip": ip, "devices": appareils_de(nom), "nominal": nominales, "sensors": capteurs_de(nom)})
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


## Les noms des appareils de l'ordinateur choisi (ordre de la table) : ceux que ses câbles atteignent.
func noms_appareils() -> PackedStringArray:
	return appareils_de(String(ordi()["nom"]))


func _lire_cables(vaisseau) -> void:
	cables = false
	circuits = null
	_piece_bord = ""
	_id_vers_nom.clear()
	for nom in appareils:
		_id_vers_nom[String(appareils[nom])] = String(nom)
	if vaisseau == null or not ("plan" in vaisseau) or vaisseau.plan == null:
		return
	cables = int(vaisseau.plan.donnees.get("version", 0)) >= 6
	if "electricite" in vaisseau and not bool(vaisseau.electricite):
		cables = false   # paramètres : électricité coupée, les ordinateurs voient tout sans câbles (avant l'étape 9)
	if "circuits" in vaisseau:
		circuits = vaisseau.circuits
	for o in Pieces.ordinateurs_du_plan(vaisseau.plan.pieces):
		if String(o["nom"]).strip_edges().to_lower() == NOM_MACHINE:
			_piece_bord = String(o["id"])


## La pièce posée d'un ordinateur (son boîtier) : la sienne, ou celle de l'ordinateur de bord (cartes ajoutées).
func piece_de(nom: String) -> String:
	var k := index_ordi(nom)
	if k >= 0 and ordis[k].has("piece"):
		return String(ordis[k]["piece"])
	return _piece_bord


## Ce que les câbles de données d'un ordinateur atteignent : {"propulseurs", "capteurs"} ; null : pas de câbles à
## suivre (tout est vu).
func _reseau(nom: String) -> Variant:
	if not cables:
		return null
	var piece := piece_de(nom)
	if circuits == null or piece == "":
		return {"propulseurs": [], "capteurs": []}
	return circuits.reseau_de(piece)


## Les propulseurs (noms HEL) qu'un ordinateur peut commander.
func appareils_de(nom: String) -> PackedStringArray:
	var noms := PackedStringArray()
	var r = _reseau(nom)
	for n in appareils:
		if r == null or (r["propulseurs"] as Array).has(String(appareils[n])):
			noms.append(String(n))
	return noms


## Les mesures (nom HEL → valeur) qu'un ordinateur peut lire : celles des capteurs reliés à lui et qui ont du courant.
func capteurs_de(nom: String, valeurs := {}) -> Dictionary:
	var tout: Dictionary = valeurs if not valeurs.is_empty() else valeurs_capteurs
	var r = _reseau(nom)
	if r == null:
		return tout
	var out := {}
	for id in r["capteurs"]:
		if not circuits.alimente(String(id)):
			continue
		for hel in circuits.mesures_de(String(id)):
			if tout.has(hel):
				out[hel] = tout[hel]
	return out


## Un ordinateur a-t-il du courant ? (sans câbles à suivre : toujours)
func a_du_courant(nom: String) -> bool:
	if not cables:
		return true
	var piece := piece_de(nom)
	return circuits != null and piece != "" and circuits.alimente(piece)


## Pourquoi un ordinateur ne voit pas tout (pour l'écran HELIOS-9) : "" si rien à dire.
func etat_cables(nom: String) -> String:
	if not cables:
		return ""
	if piece_de(nom) == "":
		return "pas d'ordinateur de bord posé dans l'atelier : aucun câble (atelier, page Circuits : « Câbler d'office »)"
	if not a_du_courant(nom):
		return "sans courant (borne alim : relier la batterie, vérifier les fusibles)"
	var n := appareils_de(nom).size()
	if n < appareils.size():
		return "%d propulseurs sur %d reliés par câble" % [n, appareils.size()]
	return ""


## Allume ou éteint les ordinateurs selon leur courant : sans courant, leurs programmes sont en pause.
func _suivre_courant() -> void:
	if not cables:
		return
	var vus := {}
	for o in ordis:
		var nom := String(o["nom"])
		var on := a_du_courant(nom)
		vus[nom] = true
		if on == not _eteints.has(nom):
			continue
		if on:
			_eteints.erase(nom)
		else:
			_eteints[nom] = true
		moteur.set_machine_online(int(o["machine"]), on and en_vol)
		for p in programmes:
			if String(p.get("poste", NOM_MACHINE)) != nom or bool(p.get("rendu", false)):
				continue
			if on:
				moteur.resume(int(p["ordinateur"]))
			else:
				moteur.pause(int(p["ordinateur"]))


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
		nom = nom_hel(nom)
		if not nom_valide(nom) or appareils.has(nom):
			noms_refuses.append(nom)
			continue
		appareils[nom] = String(t["id"])
		nominales[nom] = float(t["poussee_n"])


## Le nom d'une pièce écrit pour HEL-Lang (05/12/2026) : l'apostrophe et le tiret ne s'écrivent pas dans le
## langage ; ils deviennent une espace (« Propulseur d'orientation 1 » → « Propulseur d orientation 1 »).
## Sans cela, tous les propulseurs d'orientation posés dans l'atelier étaient laissés de côté.
static func nom_hel(nom: String) -> String:
	var t := nom.replace("'", " ").replace("’", " ").replace("-", " ").replace("_", " ").strip_edges()
	while t.contains("  "):
		t = t.replace("  ", " ")
	return t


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
## 05/12/2026 (Gwenaël : « R-7 doit s'adapter à chaque vaisseau que je crée dans l'atelier ») : la fiche vaut pour
## n'importe quel vaisseau. Le poids est celui d'ICI (gravité du lieu ; 9,81 au hangar ou loin de tout) ; les
## moteurs qui poussent vers le haut se partagent le poids au prorata de leur taille (le plus petit effort
## possible pour chacun) ; avec un ou deux moteurs, le couple qui reste est laissé aux petits propulseurs s'ils
## peuvent le tenir ; sinon la fiche dit POURQUOI le vaisseau ne peut pas monter tout droit (« raison »).
const PART_RCS_MAX := 0.5    # part de la force des petits propulseurs qu'on peut prendre pour tenir le couple qui reste

func fiche_vol(vaisseau) -> Dictionary:
	var par_id := {}
	for t in vaisseau.moteurs + vaisseau.rcs:
		par_id[String(t["id"])] = t
	var cg: Vector3 = vaisseau.centre_gravite
	var g := G_HANGAR
	if float(vaisseau.gm) != 0.0 or not (vaisseau.autres_astres as Array).is_empty():
		var a: Array = vaisseau.gravite(float(vaisseau.px), float(vaisseau.py), float(vaisseau.pz))
		var gl := Vector3(float(a[0]), float(a[1]), float(a[2])).length()
		if gl > 0.05:
			g = gl
	var poids: float = float(vaisseau.masse) * g
	# moteurs qui poussent vers le haut (repère du vaisseau : +Y en haut)
	var levage := []
	for n in appareils:
		var t = par_id.get(String(appareils[n]))
		if t == null or vaisseau.rcs.has(t):
			continue
		if (t["direction"] as Vector3).dot(Vector3.UP) > 0.7:
			levage.append([String(n), t])
	# couple que les petits propulseurs peuvent donner sur chaque axe (le plus faible des deux sens)
	var cap_plus := Vector3.ZERO
	var cap_moins := Vector3.ZERO
	for t in vaisseau.rcs:
		var c0: Vector3 = (t["position"] as Vector3 - cg).cross(t["direction"]) * float(t["poussee_max"])
		for i in 3:
			if c0[i] > 0.0:
				cap_plus[i] += c0[i]
			else:
				cap_moins[i] -= c0[i]
	var cap_rcs := Vector3(minf(cap_plus.x, cap_moins.x), minf(cap_plus.y, cap_moins.y), minf(cap_plus.z, cap_moins.z)) * PART_RCS_MAX
	var parts := {}
	var raison := ""
	var reste_couple := Vector3.ZERO
	if levage.is_empty():
		raison = "aucun moteur ne pousse vers le haut" + (" (passe en vol vertical)" if _a_vol_vertical(vaisseau) else "")
	else:
		var total_max := 0.0
		for l in levage:
			total_max += float(l[1]["poussee_max"]) * (l[1]["direction"] as Vector3).y
		if total_max < poids:
			raison = "moteurs trop faibles : ils poussent %d N vers le haut, le vaisseau pèse %d N" % [int(total_max), int(poids)]
		else:
			# poussées f_i (N) : somme = poids, couples de tangage et de roulis nuls ; on cherche la solution qui
			# demande le moins d'effort à chaque moteur (f_i / max_i le plus petit possible) :
			# f = W Aᵀ (A W Aᵀ + ε)⁻¹ b, W = max² ; le petit ε donne la meilleure solution approchée quand il n'y a
			# qu'un ou deux moteurs (le couple qui reste est alors pour les petits propulseurs)
			var lignes := [[], [], []]
			var wk := []
			for l in levage:
				var t = l[1]
				var d: Vector3 = t["direction"]
				var c: Vector3 = (t["position"] as Vector3 - cg).cross(d)
				lignes[0].append(d.y)
				lignes[1].append(c.x)
				lignes[2].append(c.z)
				wk.append(pow(float(t["poussee_max"]) / 1000.0, 2.0))
			var m := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
			var trace := 0.0
			# les couples comptent 1 000 fois moins que le poids : quand tout ne peut pas être exact (un ou deux
			# moteurs), le poids est porté d'abord et le couple qui reste est le plus petit possible
			var echelle := [1.0, 1e-3, 1e-3]
			for i in 3:
				for j in 3:
					var s := 0.0
					for k in levage.size():
						s += float(lignes[i][k]) * float(lignes[j][k]) * float(wk[k]) * float(echelle[i]) * float(echelle[j])
					m[i][j] = s
				trace += float(m[i][i])
			for i in 3:
				m[i][i] = float(m[i][i]) + 1e-9 * trace
			var y: Array = _resoudre3(m, [poids, 0.0, 0.0])
			for i in 3:
				y[i] = float(y[i]) * float(echelle[i])
			var reste := Vector3(-poids, 0, 0)
			var ok := true
			for k in levage.size():
				var f := (float(lignes[0][k]) * float(y[0]) + float(lignes[1][k]) * float(y[1]) + float(lignes[2][k]) * float(y[2])) * float(wk[k])
				ok = ok and f >= 0.0 and f <= float(levage[k][1]["poussee_max"])
				reste += Vector3(float(lignes[0][k]), float(lignes[1][k]), float(lignes[2][k])) * f
				parts[levage[k][0]] = snappedf(f / poids, 0.0001)
			reste_couple = Vector3(reste.y, 0.0, reste.z)
			if not ok:
				raison = "moteurs mal placés : pour monter sans basculer, un moteur devrait tirer au lieu de pousser, ou pousser plus que son maximum (rapproche les moteurs du centre de gravité, ou mets-en de chaque côté)"
			elif absf(reste.x) > 0.02 * poids:
				raison = "moteurs mal placés : ils ne peuvent pas porter tout le poids sans basculer"
			elif absf(reste.y) > cap_rcs.x + 0.02 * poids or absf(reste.z) > cap_rcs.z + 0.02 * poids:
				raison = "moteurs mal placés : ils feraient basculer le vaisseau (couple de %d N·m) et les propulseurs d'orientation ne peuvent pas le retenir" % int(Vector2(reste.y, reste.z).length())
			if raison != "":
				parts.clear()
	# SE REDRESSER avec les moteurs de levage (comme un drone) : combien ajouter (ou enlever) à chaque moteur, en
	# newtons, pour une accélération de rotation de 1 °/s² autour de x (tangage) ou de z (roulis), sans changer
	# la poussée totale. Un programme demande par exemple 0 − (tangage + 2 × vitesse de rotation) °/s² : il revient
	# à plat en quelques secondes, même si le vaisseau est mal équilibré. Un axe que les moteurs ne peuvent pas
	# tourner (un seul moteur, ou deux sur une même ligne) est laissé aux propulseurs d'orientation.
	var redresser := {}
	var axes_moteurs := ""
	if raison == "" and levage.size() >= 2:
		var lg := [[], [], []]
		var wr := []
		for l in levage:
			var t = l[1]
			var c: Vector3 = (t["position"] as Vector3 - cg).cross(t["direction"])
			lg[0].append((t["direction"] as Vector3).y)
			lg[1].append(c.x)
			lg[2].append(c.z)
			wr.append(pow(float(t["poussee_max"]) / 1000.0, 2.0))
		var mm := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
		var tr := 0.0
		for i in 3:
			for j in 3:
				var s := 0.0
				for k in levage.size():
					s += float(lg[i][k]) * float(lg[j][k]) * float(wr[k])
				mm[i][j] = s
			tr += float(mm[i][i])
		for i in 3:
			mm[i][i] = float(mm[i][i]) + 1e-9 * tr
		var coef := {}
		for ax in [1, 2]:
			var e := [0.0, 0.0, 0.0]
			e[ax] = 1.0
			var y: Array = _resoudre3(mm, e)
			var obtenu := [0.0, 0.0, 0.0]
			var df := []
			for k in levage.size():
				var f := (float(lg[0][k]) * float(y[0]) + float(lg[1][k]) * float(y[1]) + float(lg[2][k]) * float(y[2])) * float(wr[k])
				df.append(f)
				for i in 3:
					obtenu[i] = float(obtenu[i]) + float(lg[i][k]) * f
			# l'axe est tenu par les moteurs si 1 N·m demandé donne bien 1 N·m, sans pousser ni tourner ailleurs
			if absf(float(obtenu[ax]) - 1.0) < 0.05 and absf(float(obtenu[3 - ax])) < 0.05 and absf(float(obtenu[0])) < 0.05:
				var inert: float = float(vaisseau.inertie[0 if ax == 1 else 2]) * PI / 180.0
				var plus_fort := 0.0
				for k in levage.size():
					plus_fort = maxf(plus_fort, absf(float(df[k])))
				for k in levage.size():
					if absf(float(df[k])) < 0.01 * plus_fort:
						continue    # (un moteur sur l'axe : il ne sert à rien pour cette rotation)
					var nom := String(levage[k][0])
					if not coef.has(nom):
						coef[nom] = {}
					coef[nom]["xz"[ax - 1]] = _chiffres(float(df[k]) * inert, 3)
				axes_moteurs += "xz"[ax - 1]
		redresser = coef
	# petits propulseurs : l'axe qu'ils font le plus tourner (x tangage, y lacet, z roulis) et le sens, comme le
	# calcul des rôles du vaisseau (bras de levier rapporté à sa taille : un petit vaisseau a de petits bras)
	var masse := maxf(float(vaisseau.masse), 1e-6)
	var inertie: Vector3 = vaisseau.inertie
	var giration := Vector3(maxf(sqrt(inertie.x / masse), 1e-6), maxf(sqrt(inertie.y / masse), 1e-6), maxf(sqrt(inertie.z / masse), 1e-6))
	var rotations := {}
	for n in appareils:
		var t = par_id.get(String(appareils[n]))
		if t == null or not vaisseau.rcs.has(t):
			continue
		var c: Vector3 = (t["position"] as Vector3 - cg).cross(t["direction"])
		var effet := Vector3(absf(c.x) / giration.x, absf(c.y) / giration.y, absf(c.z) / giration.z)
		var k := 0 if effet.x >= effet.y and effet.x >= effet.z else (1 if effet.y >= effet.z else 2)
		if effet[k] < 0.3 and absf(c[k]) < 0.5:
			continue
		var cle := "xyz"[k] + ("+" if c[k] > 0 else "-")
		if not rotations.has(cle):
			rotations[cle] = []
		rotations[cle].append([String(n), effet[k]])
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
	# un axe que les moteurs ne tournent pas : ses propulseurs d'orientation, en douceur (put power proportionnel :
	# ceux qui tournent dans le bon sens reçoivent coefficient × voulu, les autres un nombre négatif, donc 0)
	if raison == "":
		for ax in ["x", "z"]:
			if axes_moteurs.contains(ax) or not (rotations.has(ax + "+") and rotations.has(ax + "-")):
				continue
			var i_ax: int = 0 if ax == "x" else 2
			var inert2: float = float(vaisseau.inertie[i_ax]) * PI / 180.0
			for sens in ["+", "-"]:
				var bras_total := 0.0
				for n in rotations[ax + sens]:
					var t = par_id.get(String(appareils[n]))
					bras_total += absf(((t["position"] as Vector3 - cg).cross(t["direction"]))[i_ax])
				for n in rotations[ax + sens]:
					if not redresser.has(n):
						redresser[n] = {}
					redresser[n][ax] = _chiffres(inert2 / maxf(bras_total, 1e-6) * (1.0 if sens == "+" else -1.0), 3)
	# le couple qui reste (un ou deux moteurs de levage mal centrés) : des propulseurs d'orientation le tiennent
	# en permanence ; leur part est rapportée au poids, comme celle des moteurs (elle grandit avec la poussée)
	if raison == "":
		for ax in ["x", "z"]:
			var i_ax: int = 0 if ax == "x" else 2
			var c_reste: float = reste_couple[i_ax]     # couple que font les moteurs, à annuler
			if absf(c_reste) < 1e-3 * poids:
				continue
			var cle: String = ax + ("-" if c_reste > 0.0 else "+")
			if not rotations.has(cle):
				raison = "moteurs mal placés : ils feraient basculer le vaisseau et aucun propulseur d'orientation ne peut le retenir"
				break
			var bras_total := 0.0
			for n in rotations[cle]:
				var t = par_id.get(String(appareils[n]))
				bras_total += absf(((t["position"] as Vector3 - cg).cross(t["direction"]))[i_ax])
			for n in rotations[cle]:
				var t = par_id.get(String(appareils[n]))
				var f_rcs: float = absf(c_reste) / maxf(bras_total, 1e-6)
				if f_rcs > float(t["poussee_max"]) * 0.8:
					raison = "moteurs mal placés : ils feraient basculer le vaisseau (couple de %d N·m) et les propulseurs d'orientation sont trop faibles pour le retenir" % int(absf(c_reste))
				parts[n] = snappedf(float(parts.get(n, 0.0)) + f_rcs / poids, 0.0001)
	# un axe que ni les moteurs ni les propulseurs ne peuvent redresser : le vaisseau finira par se retourner
	if raison != "":
		pass
	elif not axes_moteurs.contains("x") and not (rotations.has("x+") and rotations.has("x-")):
		raison = "rien ne peut le redresser en tangage (il faudrait des moteurs de levage devant et derrière, ou des propulseurs d'orientation)"
	elif not axes_moteurs.contains("z") and not (rotations.has("z+") and rotations.has("z-")):
		raison = "rien ne peut le redresser en roulis (il faudrait des moteurs de levage à gauche et à droite, ou des propulseurs d'orientation)"
	if raison != "":
		parts.clear()
		redresser.clear()
	return {"poids": roundf(poids), "g": snappedf(g, 0.01), "parts": parts, "rotations": rotations, "raison": raison,
		"redresser": redresser, "axes_moteurs": axes_moteurs, "melange": melange(parts, redresser)}


## LE MÉLANGE (05/12/2026) : pour chaque appareil qui sert à voler, sa puissance en HEL-Lang, prête à recopier :
## « poussee * part + rx * coef_x − rz * coef_z » (poussee : poussée totale voulue, N ; rx, rz : rotations voulues,
## °/s²). C'est la table de mélange du vaisseau, comme celle d'un contrôleur de vol de drone : elle vient de la
## physique (parts et coefficients ci-dessus) ; le programme, lui, décide de poussee, rx et rz.
static func melange(parts: Dictionary, redresser: Dictionary) -> Dictionary:
	var tous: Array = parts.keys()
	for n in redresser:
		if not tous.has(n):
			tous.append(n)
	var out := {}
	for n in tous:
		var t := ("poussee * %s" % str(parts[n])) if parts.has(n) else ""
		var red: Dictionary = redresser.get(n, {})
		for ax in ["x", "z"]:
			if red.has(ax):
				var c := float(red[ax])
				if t == "":
					t = ("r%s * %s" % [ax, str(c)]) if c >= 0.0 else ("0 - r%s * %s" % [ax, str(-c)])
				else:
					t += (" + r%s * %s" % [ax, str(c)]) if c >= 0.0 else (" - r%s * %s" % [ax, str(-c)])
		out[n] = t
	return out


## x arrondi à n chiffres significatifs.
static func _chiffres(x: float, n: int) -> float:
	if x == 0.0:
		return 0.0
	var e := floori(log(absf(x)) / log(10.0)) - n + 1
	return snappedf(x, pow(10.0, e))


## Résout m · y = b (3 × 3, en nombres de 64 bits : Basis et Vector3 n'ont que 32 bits, trop peu ici).
static func _resoudre3(m: Array, b: Array) -> Array:
	var a := []
	for i in 3:
		a.append([float(m[i][0]), float(m[i][1]), float(m[i][2]), float(b[i])])
	for c in 3:
		var piv := c
		for i in range(c + 1, 3):
			if absf(float(a[i][c])) > absf(float(a[piv][c])):
				piv = i
		var t = a[c]
		a[c] = a[piv]
		a[piv] = t
		if absf(float(a[c][c])) < 1e-300:
			return [0.0, 0.0, 0.0]
		for i in 3:
			if i != c:
				var k: float = float(a[i][c]) / float(a[c][c])
				for j in range(c, 4):
					a[i][j] = float(a[i][j]) - k * float(a[c][j])
	return [float(a[0][3]) / float(a[0][0]), float(a[1][3]) / float(a[1][1]), float(a[2][3]) / float(a[2][2])]


static func _a_vol_vertical(vaisseau) -> bool:
	for a in vaisseau.articulations.values():
		if String((a as Dictionary).get("commande", "")) == "vertical":
			return float(vaisseau.vertical) < 0.99
	return false


## La même fiche en une phrase courte, pour la consigne du droïde (gyro = le gyroscope s'il y en a un).
static func texte_fiche(f: Dictionary, gyro := "gyro1") -> String:
	if f.is_empty():
		return ""
	var t := "poids %d N" % int(f["poids"])
	var mel: Dictionary = f.get("melange", {})
	if not mel.is_empty():
		var l := PackedStringArray()
		for n in mel:
			l.append("%s : %s" % [n, mel[n]])
		t += " ; pour voler (poussee = poussée totale voulue, rx et rz = rotations voulues), puissance de chaque appareil : " + ", ".join(l)
	elif not (f["parts"] as Dictionary).is_empty():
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
	if String(f.get("raison", "")) != "":
		t += " ; impossible de monter tout droit : " + String(f["raison"])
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
	_suivre_courant()
	var entrees_jeu := {"joystick": joystick, "keys": touches}
	if capteurs != null:
		# mesures du moment, avec leur bruit (le temps depuis la dernière mesure sert à l'accélération angulaire)
		valeurs_capteurs = capteurs.lire(vaisseau, temps - _t_capteurs if _t_capteurs >= 0.0 else 0.0)
		_t_capteurs = temps
		entrees_jeu["sensors"] = valeurs_capteurs
	if cables:
		# chaque programme ne lit que les capteurs reliés à son ordinateur (et qui ont du courant)
		for p in programmes:
			var e := entrees_jeu.duplicate()
			e["sensors"] = capteurs_de(String(p.get("poste", NOM_MACHINE)))
			moteur.update_inputs(int(p["ordinateur"]), e)
	else:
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
		var sans_courant := _eteints.has(String(p.get("poste", NOM_MACHINE)))
		var etats: PackedFloat64Array = moteur.device_states(id_ordi, noms)   # [allumé, puissance (−1 : pas réglée)] par nom
		for k in noms.size():
			var nom := noms[k]
			var id := String(appareils[nom])
			if pilotes.has(id) and not conflits.has(nom):
				conflits.append(nom)   # deux programmes : le dernier lancé l'emporte (règle provisoire, à trancher)
			pilotes[id] = nom
			var niveau := 0.0
			if etats[2 * k] > 0.5 and not sans_courant:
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
