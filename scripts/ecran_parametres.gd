extends Control
## ÉCRAN DES PARAMÈTRES (11/12/2026) : à l'accueil (bouton « Paramètres ») et en vol (Échap → Paramètres).
## Une ligne par réglage de scripts/parametres.gd, rangées par groupes ; en haut, trois niveaux tout faits pour les
## graphismes (bas, moyen, haut). Chaque changement est gardé tout de suite (user://parametres.cfg).
## signal change(cle) : le jeu applique tout de suite ce qui peut changer en plein vol (nuages, ombres, image,
## texte de R-7) ; le reste vaut au prochain vol (c'est écrit sous la ligne).

signal ferme
signal change(cle: String)

const Parametres = preload("res://scripts/parametres.gd")
const Style = preload("res://scripts/atelier/style.gd")

var en_vol := false                  # ouvert depuis le vol : on dit ce qui attend le prochain vol
var _controles := {}                 # clé → OptionButton ou CheckButton
var _niveaux := {}                   # nom du niveau → Button
var info: Label
var _change_depuis_ouverture := {}   # clés changées (pour « au prochain vol »)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Style.theme()
	var fond := ColorRect.new()
	fond.color = Color(0.02, 0.03, 0.06, 0.9)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var panneau := PanelContainer.new()
	panneau.set_anchors_preset(Control.PRESET_CENTER)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.grow_vertical = Control.GROW_DIRECTION_BOTH
	panneau.custom_minimum_size = Vector2(760, 620)
	panneau.add_theme_stylebox_override("panel", Style.boite(Style.FOND_CLAIR, Style.ACCENT.darkened(0.4), 8, 16.0))
	add_child(panneau)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 8)
	panneau.add_child(colonne)
	colonne.add_child(Style.label("PARAMÈTRES", 22, Color.WHITE))
	# niveaux tout faits
	var ligne_n := HBoxContainer.new()
	ligne_n.add_theme_constant_override("separation", 8)
	ligne_n.add_child(Style.label("Graphismes tout faits :", 15, Style.TEXTE_DOUX))
	for nom in ["bas", "moyen", "haut"]:
		var b := Style.bouton(nom.capitalize(), 15)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(90, 0)
		b.pressed.connect(choisir_niveau.bind(nom))
		ligne_n.add_child(b)
		_niveaux[nom] = b
	colonne.add_child(ligne_n)
	var defilement := ScrollContainer.new()
	defilement.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.follow_focus = true
	colonne.add_child(defilement)
	var liste := VBoxContainer.new()
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	liste.add_theme_constant_override("separation", 4)
	defilement.add_child(liste)
	for l in Parametres.LISTE:
		if l.size() <= 3:
			var t := Style.label(String(l[1]).to_upper(), 13, Style.ACCENT)
			liste.add_child(_espace(6))
			liste.add_child(t)
			continue
		var cle := String(l[0])
		var rangee := HBoxContainer.new()
		rangee.add_theme_constant_override("separation", 12)
		var nom := Style.label(String(l[2]), 16)
		nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rangee.add_child(nom)
		var choix = l[4]
		if choix == null:
			var c := CheckButton.new()
			c.text = ""
			c.toggled.connect(func(oui: bool): _regler(cle, oui))
			rangee.add_child(c)
			_controles[cle] = c
		else:
			var o := OptionButton.new()
			o.custom_minimum_size = Vector2(260, 0)
			for k in (choix as Array).size():
				o.add_item(String(choix[k][1]), k)
			o.item_selected.connect(func(i: int): _regler(cle, String(choix[i][0])))
			rangee.add_child(o)
			_controles[cle] = o
		liste.add_child(rangee)
		var expl := Style.label(String(l[3]), 13, Style.TEXTE_DOUX)
		expl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		expl.custom_minimum_size = Vector2(680, 0)
		liste.add_child(expl)
	info = Style.label("", 14, Style.SELECTION)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colonne.add_child(info)
	var bas := HBoxContainer.new()
	bas.add_theme_constant_override("separation", 10)
	var defaut := Style.bouton("Remettre les réglages de départ", 14)
	defaut.pressed.connect(remettre_defauts)
	bas.add_child(defaut)
	var vide := Control.new()
	vide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bas.add_child(vide)
	var fermer := Style.bouton_principal("Fermer (Échap)", 16)
	fermer.pressed.connect(fermer_ecran)
	bas.add_child(fermer)
	colonne.add_child(bas)
	relire()


func _espace(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


## Met chaque case à la valeur gardée.
func relire() -> void:
	for l in Parametres.LISTE:
		if l.size() <= 3:
			continue
		var cle := String(l[0])
		var v = Parametres.valeur(cle)
		var c = _controles[cle]
		if c is CheckButton:
			(c as CheckButton).set_pressed_no_signal(bool(v))
		else:
			var choix: Array = l[4]
			for k in choix.size():
				if String(choix[k][0]) == String(v):
					(c as OptionButton).select(k)
	var n := Parametres.niveau_actuel()
	for nom in _niveaux:
		(_niveaux[nom] as Button).set_pressed_no_signal(nom == n)
	_maj_info()


func _regler(cle: String, v: Variant) -> void:
	Parametres.regler(cle, v)
	_change_depuis_ouverture[cle] = true
	relire()
	change.emit(cle)


func choisir_niveau(nom: String) -> void:
	Parametres.choisir_niveau(nom)
	for k in Parametres.NIVEAUX[nom]:
		_change_depuis_ouverture[k] = true
	relire()
	for k in Parametres.NIVEAUX[nom]:
		change.emit(k)


func remettre_defauts() -> void:
	Parametres.remettre_defauts()
	for k in Parametres.defauts():
		_change_depuis_ouverture[k] = true
	relire()
	for k in Parametres.defauts():
		change.emit(k)


func _maj_info() -> void:
	var attend := []
	if en_vol:
		for k in _change_depuis_ouverture:
			if k in Parametres.AU_PROCHAIN_VOL:
				attend.append(Parametres.titre(k))
	info.text = "" if attend.is_empty() else \
		"Au prochain vol (menu Échap → « Relancer le vol ») : %s." % ", ".join(attend)


func fermer_ecran() -> void:
	ferme.emit()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.is_pressed() and not e.is_echo() and (e as InputEventKey).keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		fermer_ecran()
