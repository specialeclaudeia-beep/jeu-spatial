extends SyntaxHighlighter
## HELIOS-9 (étape F, 29/11/2026) : la coloration du langage HEL-Lang dans l'éditeur Godot.
## Les MOTS viennent de la table des commandes du moteur C++ (Helios9.commands_json : la seule source de vérité,
## règle de Gwenaël « ajouter une commande = ajouter une entrée à la table ») ; les noms d'appareils viennent du
## jeu (les propulseurs du vaisseau, avec leur nom de l'atelier). Les COULEURS et la façon de découper une ligne
## sont celles de l'éditeur web d'Arena (helios9/js/lang/highlighter.js, helios9/css/editor.css) :
##   commentaire « # … », chaîne « "…" » (rouge si elle n'est pas fermée), nombre, mot, opérateur ;
##   un mot qui finit par « ' » (x', y') = variable ; un nom d'appareil composé (« nez bas ») d'un seul bloc.
## Pour distinguer les fonctions (frequency(120), min(a, b)) des mots de commande sans écrire une 2e liste à la
## main : un mot de la table collé à une parenthèse, et qui ne commence aucune commande, est une fonction.

const Style = preload("res://scripts/helios9/style_helios9.gd")

var mots_commande := {}      # mot → true (commandes de la table)
var debuts := {}             # premier mot d'une commande (if, wait, start…) → true
var mots_calcul := {}        # and, or, not, btwn, min, max…
var sondes := {}             # temp, pressure… x, y
var appareils: PackedStringArray = PackedStringArray()   # noms du jeu, du plus long au plus court
var _re_jetons := RegEx.new()
var _re_appareils: RegEx = null


func _init() -> void:
	_re_jetons.compile("(#.*$)|(\"(?:[^\"\\\\]|\\\\.)*\"?)|(\\b\\d+(?:\\.\\d+)?\\b)|([A-Za-z_][A-Za-z0-9_]*'?)|(=>|>=|<=|=<|==|!=|[><=+\\-*/%()!,])")


## La table des commandes du moteur (texte JSON de Helios9.commands_json) et les appareils du vaisseau.
func preparer(table: Dictionary, noms_appareils: PackedStringArray) -> void:
	mots_commande.clear()
	debuts.clear()
	mots_calcul.clear()
	sondes.clear()
	for c in table.get("commands", []):
		var mots: Array = c.get("words", [])
		for m in mots:
			mots_commande[String(m)] = true
		var forme := String(c.get("syntax", "")).strip_edges()
		var premier := forme.get_slice(" ", 0)
		if premier != "":
			debuts[premier] = true
	for m in table.get("keywords", []):
		mots_calcul[String(m)] = true
	for s in table.get("sensors", []):
		sondes[String(s.get("name", ""))] = true
	var tries := Array(noms_appareils)
	tries.sort_custom(func(a, b): return String(a).length() > String(b).length())
	appareils = PackedStringArray(tries)
	_re_appareils = null
	if appareils.size() > 0:
		var morceaux := PackedStringArray()
		for n in appareils:
			morceaux.append(_echapper(n))
		_re_appareils = RegEx.new()
		_re_appareils.compile("(?<![A-Za-z0-9_])(" + "|".join(morceaux) + ")(?![A-Za-z0-9_'])")
	clear_highlighting_cache()


static func _echapper(texte: String) -> String:
	var out := ""
	for ch in texte:
		if "\\^$.|?*+()[]{}".contains(ch):
			out += "\\"
		out += ch
	return out


func _get_line_syntax_highlighting(ligne: int) -> Dictionary:
	var texte := get_text_edit().get_line(ligne)
	return colorer(texte)


## Couleurs d'une ligne : { colonne de départ : {"color": c} } (format des SyntaxHighlighter de Godot).
func colorer(texte: String) -> Dictionary:
	var out := {}
	if texte.is_empty():
		return out
	# 1. les noms d'appareils du vaisseau (hors commentaire et hors chaîne), d'un seul bloc
	var dans_bloc := PackedByteArray()
	dans_bloc.resize(texte.length())
	if _re_appareils != null:
		for m in _re_appareils.search_all(texte.substr(0, _fin_code(texte))):
			if not _dans_chaine(texte, m.get_start()):
				_poser(out, m.get_start(), m.get_end(), Style.TOK_MACHINE)
				for i in range(m.get_start(), m.get_end()):
					dans_bloc[i] = 1
	# 2. les jetons d'Arena, sauf ceux qui tombent dans un nom d'appareil
	for m in _re_jetons.search_all(texte):
		var d := m.get_start()
		var f := m.get_end()
		if dans_bloc[d] == 1:
			continue
		var couleur := Style.TEXT
		if m.get_string(1) != "":
			couleur = Style.TOK_COM
		elif m.get_string(2) != "":
			var s := m.get_string(2)
			couleur = Style.TOK_STR if s.length() >= 2 and s.ends_with("\"") and not s.ends_with("\\\"") else Style.TOK_STR_ERR
		elif m.get_string(3) != "":
			couleur = Style.TOK_NUM
		elif m.get_string(4) != "":
			couleur = _couleur_mot(m.get_string(4), texte, f)
		else:
			couleur = Style.TOK_OP
		_poser(out, d, f, couleur)
	return out


func _couleur_mot(mot: String, texte: String, fin: int) -> Color:
	if mot.ends_with("'"):
		return Style.TOK_VAR
	var colle := fin < texte.length() and texte[fin] == "("
	if mots_commande.has(mot):
		return Style.TOK_FN if colle and not debuts.has(mot) else Style.TOK_KW
	if mots_calcul.has(mot):
		return Style.TOK_FN if colle else Style.TOK_KW
	if sondes.has(mot):
		return Style.TOK_VAR
	return Style.TEXT


static func _poser(out: Dictionary, debut: int, fin: int, couleur: Color) -> void:
	out[debut] = {"color": couleur}
	if not out.has(fin):
		out[fin] = {"color": Style.TEXT}


## Fin de la partie « code » d'une ligne (avant un « # » qui n'est pas dans une chaîne).
static func _fin_code(texte: String) -> int:
	var dans := false
	var i := 0
	while i < texte.length():
		var c := texte[i]
		if c == "\\" and dans:
			i += 2
			continue
		if c == "\"":
			dans = not dans
		elif c == "#" and not dans:
			return i
		i += 1
	return texte.length()


static func _dans_chaine(texte: String, position: int) -> bool:
	var dans := false
	var i := 0
	while i < position and i < texte.length():
		var c := texte[i]
		if c == "\\" and dans:
			i += 2
			continue
		if c == "\"":
			dans = not dans
		i += 1
	return dans
