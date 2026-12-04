extends RefCounted
## HELIOS-9 : le catalogue des programmes d'un vaisseau (Gwenaël, 02/12).
##
## Chaque UPLOAD réussi y est rangé tout de suite (en vol aussi) : le texte exact de chaque version, et la version
## installée sur chaque ordinateur du vaisseau (étape 4 : il peut y en avoir plusieurs ; la liste des ordinateurs
## ajoutés est gardée ici aussi). Le catalogue est un petit fichier par vaisseau :
##   user://helios9/catalogues/<nom du vaisseau>.json
## À la partie suivante, l'ordinateur de bord retrouve ses programmes installés (arrêtés : F6 ou RUN les lance).
##
## Numéro de version (« juste pour le style », Gwenaël) : selon la part du code qui a changé depuis la dernière
## version : moins d'un quart → + 0.25 (v1 → v1.25) ; jusqu'à la moitié → + 0.5 ; plus de la moitié → version
## entière suivante (v1.25 → v2). Un texte identique ne fait pas de nouvelle version.

const DOSSIER := "user://helios9/catalogues"
const POSTE := "ordinateur de bord"   # l'ordinateur par défaut (OrdinateursBord.NOM_MACHINE)

var chemin := ""
var fichiers := {}   # nom du fichier → {"versions": [{"v": "1.25", "texte": "...", "date": "..."}], "installees": {ordinateur: "1.25"}}
var ordinateurs: Array = []   # les ordinateurs ajoutés (pas l'ordinateur de bord) : [{"nom", "ip"}]


func _init(nom_vaisseau: String, dossier := DOSSIER) -> void:
	chemin = dossier.path_join(nom_fichier(nom_vaisseau))
	charger()


## Un nom de fichier sûr pour ce vaisseau (lettres, chiffres, tirets).
static func nom_fichier(nom_vaisseau: String) -> String:
	var n := nom_vaisseau.strip_edges()
	if n == "":
		n = "vaisseau"
	var out := ""
	for c in n:
		out += c if (c.is_valid_identifier() or c.is_valid_int() or c == "-") else "_"
	return out + ".json"


func charger() -> void:
	fichiers = {}
	if not FileAccess.file_exists(chemin):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if d is Dictionary and d.get("fichiers") is Dictionary:
		fichiers = d["fichiers"]
	if d is Dictionary and d.get("ordinateurs") is Array:
		ordinateurs = d["ordinateurs"]
	for f in fichiers:
		if not (fichiers[f].get("installees") is Dictionary):
			fichiers[f]["installees"] = {}


func sauvegarder() -> bool:
	DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"fichiers": fichiers, "ordinateurs": ordinateurs}, "\t"))
	f.close()
	return true


func versions(fichier: String) -> Array:
	return fichiers.get(fichier, {}).get("versions", [])


## La version installée de ce fichier sur cet ordinateur ("" = pas installé).
func installee(fichier: String, poste := POSTE) -> String:
	return String(fichiers.get(fichier, {}).get("installees", {}).get(poste, ""))


## Les ordinateurs où ce fichier est installé : {ordinateur: version}.
func installees(fichier: String) -> Dictionary:
	return fichiers.get(fichier, {}).get("installees", {})


func ajouter_ordinateur(nom: String, ip: String) -> void:
	ordinateurs.append({"nom": nom, "ip": ip})
	sauvegarder()


func texte(fichier: String, v: String) -> String:
	for e in versions(fichier):
		if String(e["v"]) == v:
			return String(e["texte"])
	return ""


## Range un UPLOAD réussi : renvoie {"v": numéro, "nouvelle": bool, "part": part du code changé (0..1)}.
## Le texte devient la version installée.
func ajouter(fichier: String, txt: String, poste := POSTE) -> Dictionary:
	var e: Dictionary = fichiers.get(fichier, {"versions": [], "installees": {}})
	var vs: Array = e["versions"]
	var res := {"v": "1", "nouvelle": true, "part": 1.0}
	if not vs.is_empty():
		var derniere: Dictionary = vs[vs.size() - 1]
		var part := part_changee(String(derniere["texte"]), txt)
		res["part"] = part
		if part == 0.0:
			res["v"] = String(derniere["v"])
			res["nouvelle"] = false
		else:
			res["v"] = suivante(String(derniere["v"]), part)
	if bool(res["nouvelle"]):
		vs.append({"v": res["v"], "texte": txt, "date": Time.get_datetime_string_from_system(false, true)})
	e["versions"] = vs
	e["installees"][poste] = res["v"]
	fichiers[fichier] = e
	sauvegarder()
	return res


## Une ancienne version est réinstallée (pas de nouvelle version).
func marquer_installee(fichier: String, v: String, poste := POSTE) -> void:
	if fichiers.has(fichier):
		fichiers[fichier]["installees"][poste] = v
		sauvegarder()


## Le numéro qui suit « v » quand la part « part » du code a changé.
static func suivante(v: String, part: float) -> String:
	var x := float(v)
	if part <= 0.25:
		x += 0.25
	elif part <= 0.5:
		x += 0.5
	else:
		x = floorf(x + 1e-6) + 1.0
	return format(x)


static func format(x: float) -> String:
	var t := String.num(snappedf(x, 0.01), 2)
	if t.contains("."):
		t = t.rstrip("0").trim_suffix(".")
	return t


## Part des lignes changées entre deux textes (0 = identiques, 1 = tout changé) : lignes qui ne font pas partie de la
## plus longue suite commune, rapportées au plus long des deux textes.
static func part_changee(a: String, b: String) -> float:
	if a == b:
		return 0.0
	var la := a.strip_edges(false, true).split("\n")
	var lb := b.strip_edges(false, true).split("\n")
	var n := la.size()
	var m := lb.size()
	var longueur := maxi(n, m)
	if longueur == 0:
		return 0.0
	# plus longue suite commune (programmes courts : quelques centaines de lignes au plus)
	var prec := PackedInt32Array()
	prec.resize(m + 1)
	var cour := PackedInt32Array()
	cour.resize(m + 1)
	for i in n:
		cour.fill(0)
		for j in m:
			cour[j + 1] = prec[j] + 1 if la[i] == lb[j] else maxi(prec[j + 1], cour[j])
		var t := prec
		prec = cour
		cour = t
	var commun := prec[m]
	var part := 1.0 - float(commun) / float(longueur)
	return maxf(part, 0.0001) if a != b else 0.0
